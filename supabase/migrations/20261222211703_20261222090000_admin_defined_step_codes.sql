/*
# Admin-defined codes for hosting, update and fee withdrawal steps

1. Purpose
- Today the hosting / update / fee codes are hardcoded in the app. The primary admin
  (ihssaneassani4@gmail.com) must be able to define them per user from the admin panel,
  like the existing withdrawal (tax) code.
- New nullable columns on profiles store the per-user codes: hosting_code, update_code,
  fee_code. When a column is empty, the app keeps its current default code, so existing
  users are unaffected.

2. Schema changes
- `profiles`: ADD COLUMN IF NOT EXISTS hosting_code text, update_code text, fee_code text.
  No existing column or data is modified.

3. New Functions (both SECURITY DEFINER, SET search_path = public)
- `set_user_withdrawal_codes(p_user_id uuid, p_hosting_code text, p_update_code text, p_fee_code text)`:
  callable ONLY by the primary admin (derived from auth.uid(), never a parameter).
  Updates only the codes that are provided (non-empty). Rejects admin targets.
- `verify_user_step_code(p_step text, p_code text)` returns boolean:
  called by the user's own session (auth.uid()); compares the entered code against the
  stored per-user code for the step ('hosting' | 'update' | 'fee'), falling back to the
  current default codes when none is stored. Server-side so it cannot be bypassed.

4. Security
- EXECUTE revoked from PUBLIC and anon, granted to authenticated only.
- No RLS/policy changes; no other flows touched. Tax step verification unchanged.
*/

ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS hosting_code text;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS update_code text;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS fee_code text;

CREATE OR REPLACE FUNCTION public.set_user_withdrawal_codes(p_user_id uuid, p_hosting_code text, p_update_code text, p_fee_code text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_primary uuid;
  v_target_role text;
BEGIN
  SELECT pr.id INTO v_primary FROM public.profiles pr WHERE lower(pr.email) = 'ihssaneassani4@gmail.com' LIMIT 1;
  IF v_primary IS NULL OR auth.uid() IS NULL OR auth.uid() <> v_primary THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  SELECT pr.role INTO v_target_role FROM public.profiles pr WHERE pr.id = p_user_id;
  IF v_target_role IS NULL OR v_target_role = 'admin' THEN
    RAISE EXCEPTION 'Invalid target';
  END IF;

  IF p_hosting_code IS NOT NULL AND trim(p_hosting_code) = '' THEN
    RAISE EXCEPTION 'Invalid code';
  END IF;
  IF p_update_code IS NOT NULL AND trim(p_update_code) = '' THEN
    RAISE EXCEPTION 'Invalid code';
  END IF;
  IF p_fee_code IS NOT NULL AND trim(p_fee_code) = '' THEN
    RAISE EXCEPTION 'Invalid code';
  END IF;

  UPDATE public.profiles
  SET hosting_code = COALESCE(p_hosting_code, hosting_code),
      update_code = COALESCE(p_update_code, update_code),
      fee_code = COALESCE(p_fee_code, fee_code)
  WHERE id = p_user_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.verify_user_step_code(p_step text, p_code text)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_stored text;
  v_user_id uuid := auth.uid();
BEGIN
  IF v_user_id IS NULL THEN
    RETURN false;
  END IF;

  IF p_step NOT IN ('hosting', 'update', 'fee') THEN
    RETURN false;
  END IF;

  IF p_code IS NULL OR trim(p_code) = '' THEN
    RETURN false;
  END IF;

  SELECT CASE p_step
    WHEN 'hosting' THEN hosting_code
    WHEN 'update' THEN update_code
    WHEN 'fee' THEN fee_code
  END
  INTO v_stored
  FROM public.profiles
  WHERE id = v_user_id;

  IF v_stored IS NULL OR trim(v_stored) = '' THEN
    v_stored := CASE p_step
      WHEN 'hosting' THEN 'GTV-H88401'
      WHEN 'update' THEN 'GTV-M75100'
      WHEN 'fee' THEN 'GTV-F95207'
    END;
  END IF;

  RETURN lower(trim(p_code)) = lower(trim(v_stored));
END;
$$;

REVOKE EXECUTE ON FUNCTION public.set_user_withdrawal_codes(uuid, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_user_withdrawal_codes(uuid, text, text, text) TO authenticated;

REVOKE EXECUTE ON FUNCTION public.verify_user_step_code(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.verify_user_step_code(text, text) TO authenticated;
