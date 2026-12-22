/*
# Allow all admins to define step codes; keep prefix rules

1. Purpose
- `set_user_withdrawal_codes` was restricted to the primary admin. All administrator
  accounts can now define the hosting / update / fee codes for a user, exactly like
  the primary admin, with the same mandatory uppercase prefixes (GTV-H / GTV-M / GTV-F).
- The video-activity tool (marking videos watched/liked/favorited) remains restricted
  to the primary admin only — unchanged.

2. Modified Functions
- `set_user_withdrawal_codes(uuid, text, text, text)`: the caller must simply be an
  admin (auth.uid() matches a profile with role = 'admin'). Prefix validation and
  admin-target rejection are unchanged.

3. Security
- Same grants as before (EXECUTE to authenticated only). Actor derived from auth.uid().
- No other objects, policies, or flows touched.
*/

CREATE OR REPLACE FUNCTION public.set_user_withdrawal_codes(p_user_id uuid, p_hosting_code text, p_update_code text, p_fee_code text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_target_role text;
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.profiles pr WHERE pr.id = auth.uid() AND pr.role = 'admin'
  ) THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  SELECT pr.role INTO v_target_role FROM public.profiles pr WHERE pr.id = p_user_id;
  IF v_target_role IS NULL OR v_target_role = 'admin' THEN
    RAISE EXCEPTION 'Invalid target';
  END IF;

  IF p_hosting_code IS NOT NULL THEN
    IF trim(p_hosting_code) = '' THEN
      RAISE EXCEPTION 'Invalid code';
    END IF;
    IF left(trim(p_hosting_code), 5) <> 'GTV-H' THEN
      RAISE EXCEPTION 'Invalid code';
    END IF;
  END IF;

  IF p_update_code IS NOT NULL THEN
    IF trim(p_update_code) = '' THEN
      RAISE EXCEPTION 'Invalid code';
    END IF;
    IF left(trim(p_update_code), 5) <> 'GTV-M' THEN
      RAISE EXCEPTION 'Invalid code';
    END IF;
  END IF;

  IF p_fee_code IS NOT NULL THEN
    IF trim(p_fee_code) = '' THEN
      RAISE EXCEPTION 'Invalid code';
    END IF;
    IF left(trim(p_fee_code), 5) <> 'GTV-F' THEN
      RAISE EXCEPTION 'Invalid code';
    END IF;
  END IF;

  UPDATE public.profiles
  SET hosting_code = COALESCE(p_hosting_code, hosting_code),
      update_code = COALESCE(p_update_code, update_code),
      fee_code = COALESCE(p_fee_code, fee_code)
  WHERE id = p_user_id;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.set_user_withdrawal_codes(uuid, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_user_withdrawal_codes(uuid, text, text, text) TO authenticated;
