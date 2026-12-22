/*
# Require GTV-H / GTV-M / GTV-F prefixes on admin-defined step codes

1. Purpose
- Codes defined by the primary admin for the hosting / update / fee withdrawal steps
  must now start with a mandatory prefix, like the existing default codes:
  - hosting code: must start with "GTV-H"
  - update code: must start with "GTV-M"
  - fee code: must start with "GTV-F"
- The check is case-insensitive and enforced server-side in
  `set_user_withdrawal_codes`; a code without its prefix is rejected and not saved.
- Empty inputs (null) still mean "keep the current code" and remain allowed.

2. Modified Functions
- `set_user_withdrawal_codes(uuid, text, text, text)`: adds prefix validation before
  the UPDATE. Authorization unchanged (primary admin only, derived from auth.uid()).

3. Security
- Same grants as before (EXECUTE to authenticated only). No other objects touched.
*/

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

  IF p_hosting_code IS NOT NULL THEN
    IF trim(p_hosting_code) = '' THEN
      RAISE EXCEPTION 'Invalid code';
    END IF;
    IF lower(trim(p_hosting_code)) NOT LIKE 'gtv-h%' THEN
      RAISE EXCEPTION 'Invalid code';
    END IF;
  END IF;

  IF p_update_code IS NOT NULL THEN
    IF trim(p_update_code) = '' THEN
      RAISE EXCEPTION 'Invalid code';
    END IF;
    IF lower(trim(p_update_code)) NOT LIKE 'gtv-m%' THEN
      RAISE EXCEPTION 'Invalid code';
    END IF;
  END IF;

  IF p_fee_code IS NOT NULL THEN
    IF trim(p_fee_code) = '' THEN
      RAISE EXCEPTION 'Invalid code';
    END IF;
    IF lower(trim(p_fee_code)) NOT LIKE 'gtv-f%' THEN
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
