/*
# Reserve withdrawal amount before verification codes

1. Purpose
- Reserve the requested withdrawal amount as soon as the user starts the withdrawal flow and reaches the first code screen.
- Prevent the same balance from being used to start a second withdrawal while the first flow is still incomplete.
- Correct the minimum withdrawal amount to exactly 1,500,000 XOF.

2. Modified tables and columns
- `public.withdrawal_flow_states`
  - Adds `reserved_amount`, the XOF amount held for the user's active withdrawal flow.
  - Existing flow rows remain intact; the new column is nullable so older flows can finish normally.

3. New functions
- `reserve_withdrawal_amount(p_amount numeric)`
  - Validates the minimum amount and current available balance on the server.
  - Locks the user's profile row while checking the balance, preventing concurrent withdrawals from using the same funds.
  - Creates or fills the user's active flow reservation without creating an administrator-visible withdrawal request.
- `get_withdrawal_reserved_amount()`
  - Returns only the signed-in user's active reserved amount for display in the balance.

4. Modified functions
- `submit_withdrawal_request`
  - Enforces the 1,500,000 XOF minimum on the server.
  - Locks the user's profile and active flow before final validation.
  - Requires the final amount to match the amount reserved when the flow started.
  - Keeps the existing account, certification, code, balance, and pending-request checks.
  - Converts the reservation into the final withdrawal request and clears it only after insertion.

5. Security
- All new and modified functions are SECURITY DEFINER with `search_path = public`.
- The acting user is always derived from `auth.uid()`.
- Anonymous and public function execution is revoked; only authenticated users can call these functions.
- The flow-state table remains inaccessible directly from the browser; controlled functions are the write path.

6. Important notes
- A rejected withdrawal request still releases its committed amount through the existing status logic.
- An unfinished code flow keeps its reservation so the user cannot spend the same funds twice.
- Existing withdrawal requests and user balances are preserved.
*/

ALTER TABLE public.withdrawal_flow_states
  ADD COLUMN IF NOT EXISTS reserved_amount numeric(12,2);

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

  RETURN true;
END;
$$;

CREATE OR REPLACE FUNCTION public.get_withdrawal_reserved_amount()
RETURNS numeric
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT COALESCE(
    (
      SELECT reserved_amount
      FROM public.withdrawal_flow_states
      WHERE user_id = auth.uid()
    ),
    0::numeric
  );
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

  SELECT payment_code_verified_at
  INTO v_payment_code_verified_at
  FROM public.withdrawal_flow_states
  WHERE user_id = v_user_id
  FOR UPDATE;

  SELECT reserved_amount
  INTO v_reserved
  FROM public.withdrawal_flow_states
  WHERE user_id = v_user_id;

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

  DELETE FROM public.withdrawal_flow_states
  WHERE user_id = v_user_id;

  RETURN v_request_id;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.reserve_withdrawal_amount(numeric) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reserve_withdrawal_amount(numeric) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.get_withdrawal_reserved_amount() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_withdrawal_reserved_amount() TO authenticated;
REVOKE EXECUTE ON FUNCTION public.submit_withdrawal_request(numeric, text, text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_withdrawal_request(numeric, text, text, text, text, text) TO authenticated;