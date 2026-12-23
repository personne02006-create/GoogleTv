/*
# Per-account minimum withdrawal amount (existing approved accounts keep 1 500 500)

1. Requirement
- Accounts ALREADY APPROVED keep the previous minimum withdrawal of 1 500 500 XOF.
- Every other account (accounts still pending approval, and all future
  registrations) uses the new minimum of 1 500 000 XOF.
- The rule must be enforced server-side so it cannot be bypassed.

2. What changes
- New function `get_withdrawal_minimum_amount()` (SECURITY DEFINER): returns
  1 500 500 for the caller if their profile is approved, otherwise 1 500 000.
  The interface calls it to show and enforce the right minimum per account.
- `reserve_withdrawal_amount(numeric)`: the profile row is now read BEFORE the
  minimum check, and the minimum is derived from the caller's approval status
  (approved → 1 500 500, otherwise 1 500 000) instead of the previous fixed
  1 500 000. The error message reports the actual minimum for that account.
- `submit_withdrawal_request(...)`: same change — the profile row is read
  before the minimum check and the minimum depends on approval status.
  Everything else in both functions is unchanged.

3. Security
- The new function is SECURITY DEFINER with a fixed search path, derives the
  caller from auth.uid(), and EXECUTE is revoked from PUBLIC/anon and granted
  to authenticated only.
- No table or column is added, removed, or altered. No data is touched.

4. Notes
- Fully idempotent: one new function plus two function replacements.
*/

CREATE OR REPLACE FUNCTION public.get_withdrawal_minimum_amount()
RETURNS numeric
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $function$
SELECT CASE
  WHEN EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = auth.uid() AND COALESCE(approval_status, '') = 'approved'
  ) THEN 1500500::numeric
  ELSE 1500000::numeric
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.get_withdrawal_minimum_amount() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_withdrawal_minimum_amount() TO authenticated;

CREATE OR REPLACE FUNCTION public.reserve_withdrawal_amount(p_amount numeric)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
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
v_minimum numeric;
v_required_activities integer;
BEGIN
IF v_user_id IS NULL THEN
RAISE EXCEPTION 'Not authorized';
END IF;

SELECT account_type, approval_status, suspended_at, COALESCE(test_balance_xof, 0)
INTO v_account_type, v_approval_status, v_suspended_at, v_test_balance
FROM public.profiles
WHERE id = v_user_id
FOR UPDATE;

v_minimum := CASE WHEN COALESCE(v_approval_status, '') = 'approved' THEN 1500500::numeric ELSE 1500000::numeric END;

IF p_amount IS NULL OR p_amount < v_minimum THEN
RAISE EXCEPTION 'Minimum withdrawal amount is %', v_minimum;
END IF;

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
$function$;

CREATE OR REPLACE FUNCTION public.submit_withdrawal_request(p_amount numeric, p_payment_method text, p_phone text, p_country text, p_city text, p_payment_code text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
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
v_minimum numeric;
v_request_id uuid;
BEGIN
IF v_user_id IS NULL THEN
RAISE EXCEPTION 'Not authorized';
END IF;

SELECT account_type, approval_status, is_certified, suspended_at, payment_code, COALESCE(test_balance_xof, 0)
INTO v_account_type, v_approval_status, v_is_certified, v_suspended_at, v_payment_code, v_test_balance
FROM public.profiles
WHERE id = v_user_id
FOR UPDATE;

v_minimum := CASE WHEN COALESCE(v_approval_status, '') = 'approved' THEN 1500500::numeric ELSE 1500000::numeric END;

IF p_amount IS NULL OR p_amount < v_minimum THEN
RAISE EXCEPTION 'Minimum withdrawal amount is %', v_minimum;
END IF;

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
$function$;
