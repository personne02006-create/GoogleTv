/*
# Lock withdrawal-backed video activities

1. Purpose
- Keep the user's displayed balance unchanged while a withdrawal is being verified.
- Prevent the user from removing likes, favorites, or watched activity that supports an active withdrawal.
- Keep those activity controls blocked until the administrator approves or rejects the withdrawal request.

2. New table
- `public.withdrawal_flow_activity_locks`
  - Stores the user's content IDs selected to support the active withdrawal amount.
  - `user_id` identifies the account owner.
  - `content_id` identifies the video activity that is locked.
  - `withdrawal_request_id` links locks to the final request after submission.
  - Locks remain private and are managed only by controlled database functions.

3. New functions
- `is_withdrawal_activity_locked(p_content_id text)` checks whether the signed-in user's activity is locked.
- `get_withdrawal_locked_activity_ids()` returns the signed-in user's locked video IDs for the interface.

4. Modified functions and policies
- `reserve_withdrawal_amount` records enough qualifying activities to cover the requested amount, using the existing video order.
- `submit_withdrawal_request` attaches active locks to the created request before clearing the flow state.
- `review_withdrawal_request` releases the activity locks when the administrator approves or rejects the request.
- User activity INSERT, UPDATE, and DELETE policies reject changes to locked content.

5. Security
- The lock table has row-level security and is not writable from the browser.
- Lock checks derive ownership from `auth.uid()` and use a fixed search path.
- Anonymous execution is revoked from all new functions; authenticated execution is granted only for the signed-in user's own checks.
- The database, not only the interface, blocks changes to locked activity.

6. Important notes
- The withdrawal balance is no longer reduced by an unfinished reservation.
- Approved withdrawal requests continue to reduce the available balance through the existing committed-request calculation.
- Rejected withdrawals release their locks and make their activity available again.
- Existing activities, requests, and balances are preserved.
*/

CREATE TABLE IF NOT EXISTS public.withdrawal_flow_activity_locks (
  user_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  content_id text NOT NULL,
  withdrawal_request_id uuid REFERENCES public.withdrawal_requests(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, content_id)
);

ALTER TABLE public.withdrawal_flow_activity_locks ENABLE ROW LEVEL SECURITY;

GRANT SELECT ON public.withdrawal_flow_activity_locks TO authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.withdrawal_flow_activity_locks FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS "Users can read own withdrawal activity locks" ON public.withdrawal_flow_activity_locks;
CREATE POLICY "Users can read own withdrawal activity locks"
ON public.withdrawal_flow_activity_locks FOR SELECT
TO authenticated
USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Users cannot create withdrawal activity locks" ON public.withdrawal_flow_activity_locks;
CREATE POLICY "Users cannot create withdrawal activity locks"
ON public.withdrawal_flow_activity_locks FOR INSERT
TO authenticated
WITH CHECK (false);

DROP POLICY IF EXISTS "Users cannot update withdrawal activity locks" ON public.withdrawal_flow_activity_locks;
CREATE POLICY "Users cannot update withdrawal activity locks"
ON public.withdrawal_flow_activity_locks FOR UPDATE
TO authenticated
USING (false)
WITH CHECK (false);

DROP POLICY IF EXISTS "Users cannot delete withdrawal activity locks" ON public.withdrawal_flow_activity_locks;
CREATE POLICY "Users cannot delete withdrawal activity locks"
ON public.withdrawal_flow_activity_locks FOR DELETE
TO authenticated
USING (false);

CREATE OR REPLACE FUNCTION public.is_withdrawal_activity_locked(p_content_id text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.withdrawal_flow_activity_locks
    WHERE user_id = auth.uid()
      AND content_id = p_content_id
  );
$$;

CREATE OR REPLACE FUNCTION public.get_withdrawal_locked_activity_ids()
RETURNS text[]
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(array_agg(content_id ORDER BY content_id), ARRAY[]::text[])
  FROM public.withdrawal_flow_activity_locks
  WHERE user_id = auth.uid();
$$;

CREATE OR REPLACE FUNCTION public.reserve_withdrawal_amount(p_amount numeric)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_account_type text;
  v_approval_status text;
  v_suspended_at timestamptz;
  v_test_balance numeric;
  v_reward numeric;
  v_earned numeric;
  v_committed numeric;
  v_available numeric;
  v_reserved numeric;
  v_required_activities integer;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  IF p_amount IS NULL OR p_amount < 1500000 THEN
    RAISE EXCEPTION 'Minimum withdrawal amount is 1500000';
  END IF;

  SELECT account_type, approval_status, suspended_at, COALESCE(test_balance_xof, 0)
  INTO v_account_type, v_approval_status, v_suspended_at, v_test_balance
  FROM public.profiles
  WHERE id = v_user_id
  FOR UPDATE;

  IF COALESCE(v_approval_status, '') <> 'approved' OR v_suspended_at IS NOT NULL THEN
    RAISE EXCEPTION 'Account is not eligible';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM public.withdrawal_requests
    WHERE user_id = v_user_id AND status = 'pending'
  ) THEN
    RAISE EXCEPTION 'Withdrawal request already pending';
  END IF;

  SELECT reserved_amount
  INTO v_reserved
  FROM public.withdrawal_flow_states
  WHERE user_id = v_user_id
  FOR UPDATE;

  IF v_reserved IS NOT NULL THEN
    IF v_reserved <> p_amount THEN
      RAISE EXCEPTION 'Withdrawal flow already started';
    END IF;
    RETURN true;
  END IF;

  v_reward := CASE v_account_type
    WHEN 'Premium' THEN 12500
    WHEN 'MasterClass' THEN 15000
    ELSE 7500
  END;

  SELECT count(*) * v_reward
  INTO v_earned
  FROM public.user_content_activity
  WHERE user_id = v_user_id
    AND watched = true
    AND liked = true
    AND favorited = true;

  SELECT COALESCE(sum(amount), 0)
  INTO v_committed
  FROM public.withdrawal_requests
  WHERE user_id = v_user_id
    AND status IN ('pending', 'approved');

  v_available := COALESCE(v_test_balance, 0) + COALESCE(v_earned, 0) - v_committed;

  IF p_amount > v_available THEN
    RAISE EXCEPTION 'Amount exceeds available balance';
  END IF;

  v_required_activities := GREATEST(0::numeric, CEIL((p_amount - COALESCE(v_test_balance, 0)) / v_reward))::integer;

  IF EXISTS (
    SELECT 1
    FROM public.withdrawal_flow_states
    WHERE user_id = v_user_id
  ) THEN
    UPDATE public.withdrawal_flow_states
    SET reserved_amount = p_amount, updated_at = now()
    WHERE user_id = v_user_id;
  ELSE
    INSERT INTO public.withdrawal_flow_states (user_id, stage, reserved_amount, updated_at)
    VALUES (v_user_id, 'tax', p_amount, now());
  END IF;

  INSERT INTO public.withdrawal_flow_activity_locks (user_id, content_id)
  SELECT v_user_id, activity.content_id
  FROM public.user_content_activity AS activity
  LEFT JOIN public.videos AS video ON video.id::text = activity.content_id
  WHERE activity.user_id = v_user_id
    AND activity.watched = true
    AND activity.liked = true
    AND activity.favorited = true
  ORDER BY video.display_order ASC NULLS LAST, video.created_at ASC, activity.created_at ASC, activity.content_id ASC
  LIMIT v_required_activities
  ON CONFLICT (user_id, content_id) DO NOTHING;

  RETURN true;
END;
$$;

CREATE OR REPLACE FUNCTION public.submit_withdrawal_request(
  p_amount numeric,
  p_payment_method text,
  p_phone text,
  p_country text,
  p_city text,
  p_payment_code text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_account_type text;
  v_approval_status text;
  v_is_certified boolean;
  v_suspended_at timestamptz;
  v_payment_code text;
  v_codes_bypassed boolean;
  v_payment_code_verified_at timestamptz;
  v_reserved numeric;
  v_reward numeric;
  v_earned numeric;
  v_test_balance numeric;
  v_committed numeric;
  v_available numeric;
  v_request_id uuid;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  IF p_amount IS NULL OR p_amount < 1500000 THEN
    RAISE EXCEPTION 'Minimum withdrawal amount is 1500000';
  END IF;

  SELECT account_type, approval_status, is_certified, suspended_at, payment_code, COALESCE(test_balance_xof, 0)
  INTO v_account_type, v_approval_status, v_is_certified, v_suspended_at, v_payment_code, v_test_balance
  FROM public.profiles
  WHERE id = v_user_id
  FOR UPDATE;

  SELECT EXISTS (
    SELECT 1 FROM public.withdrawal_code_access WHERE user_id = v_user_id
  )
  INTO v_codes_bypassed;

  SELECT payment_code_verified_at, reserved_amount
  INTO v_payment_code_verified_at, v_reserved
  FROM public.withdrawal_flow_states
  WHERE user_id = v_user_id
  FOR UPDATE;

  IF v_reserved IS NOT NULL AND v_reserved <> p_amount THEN
    RAISE EXCEPTION 'Withdrawal amount changed';
  END IF;

  IF NOT v_codes_bypassed
     AND v_payment_code_verified_at IS NULL
     AND (
       COALESCE(v_payment_code, '') = ''
       OR lower(trim(COALESCE(p_payment_code, ''))) <> lower(trim(v_payment_code))
     ) THEN
    RAISE EXCEPTION 'Invalid payment code';
  END IF;

  IF COALESCE(v_approval_status, '') <> 'approved' OR v_suspended_at IS NOT NULL THEN
    RAISE EXCEPTION 'Account is not eligible';
  END IF;

  IF NOT COALESCE(v_is_certified, false) THEN
    RAISE EXCEPTION 'Account certification required';
  END IF;

  IF NULLIF(trim(p_payment_method), '') IS NULL
     OR NULLIF(trim(p_phone), '') IS NULL
     OR NULLIF(trim(p_country), '') IS NULL
     OR NULLIF(trim(p_city), '') IS NULL THEN
    RAISE EXCEPTION 'Invalid withdrawal request';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.withdrawal_requests
    WHERE user_id = v_user_id AND status = 'pending'
  ) THEN
    RAISE EXCEPTION 'Withdrawal request already pending';
  END IF;

  v_reward := CASE v_account_type
    WHEN 'Premium' THEN 12500
    WHEN 'MasterClass' THEN 15000
    ELSE 7500
  END;

  SELECT count(*) * v_reward
  INTO v_earned
  FROM public.user_content_activity
  WHERE user_id = v_user_id
    AND watched = true
    AND liked = true
    AND favorited = true;

  SELECT COALESCE(sum(amount), 0)
  INTO v_committed
  FROM public.withdrawal_requests
  WHERE user_id = v_user_id
    AND status IN ('pending', 'approved');

  v_available := COALESCE(v_test_balance, 0) + COALESCE(v_earned, 0) - v_committed;

  IF p_amount > v_available THEN
    RAISE EXCEPTION 'Amount exceeds available balance';
  END IF;

  INSERT INTO public.withdrawal_requests (user_id, amount, payment_method, phone, country, city)
  VALUES (v_user_id, p_amount, trim(p_payment_method), trim(p_phone), trim(p_country), trim(p_city))
  RETURNING id INTO v_request_id;

  UPDATE public.withdrawal_flow_activity_locks
  SET withdrawal_request_id = v_request_id
  WHERE user_id = v_user_id
    AND withdrawal_request_id IS NULL;

  DELETE FROM public.withdrawal_flow_states
  WHERE user_id = v_user_id;

  RETURN v_request_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.review_withdrawal_request(p_request_id uuid, p_status text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = auth.uid() AND role = 'admin') THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  IF p_status NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'Invalid withdrawal status';
  END IF;

  UPDATE public.withdrawal_requests
  SET status = p_status
  WHERE id = p_request_id
    AND status = 'pending';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Withdrawal request not found or already reviewed';
  END IF;

  DELETE FROM public.withdrawal_flow_activity_locks
  WHERE withdrawal_request_id = p_request_id;
END;
$$;

DROP POLICY IF EXISTS "Users can create own content activity" ON public.user_content_activity;
CREATE POLICY "Users can create own content activity"
ON public.user_content_activity FOR INSERT
TO authenticated
WITH CHECK (auth.uid() = user_id AND NOT public.is_withdrawal_activity_locked(content_id));

DROP POLICY IF EXISTS "Users can update own content activity" ON public.user_content_activity;
CREATE POLICY "Users can update own content activity"
ON public.user_content_activity FOR UPDATE
TO authenticated
USING (auth.uid() = user_id AND NOT public.is_withdrawal_activity_locked(content_id))
WITH CHECK (auth.uid() = user_id AND NOT public.is_withdrawal_activity_locked(content_id));

DROP POLICY IF EXISTS "Users can delete own content activity" ON public.user_content_activity;
CREATE POLICY "Users can delete own content activity"
ON public.user_content_activity FOR DELETE
TO authenticated
USING (auth.uid() = user_id AND NOT public.is_withdrawal_activity_locked(content_id));

REVOKE EXECUTE ON FUNCTION public.is_withdrawal_activity_locked(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_withdrawal_activity_locked(text) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.get_withdrawal_locked_activity_ids() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_withdrawal_locked_activity_ids() TO authenticated;
REVOKE EXECUTE ON FUNCTION public.reserve_withdrawal_amount(numeric) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reserve_withdrawal_amount(numeric) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.submit_withdrawal_request(numeric, text, text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_withdrawal_request(numeric, text, text, text, text, text) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.review_withdrawal_request(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.review_withdrawal_request(uuid, text) TO authenticated;