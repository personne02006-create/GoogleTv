/*
# Step codes: uppercase-only prefixes (case-sensitive)

1. Purpose
- The prefix rule for admin-defined step codes is now case-sensitive: lowercase
  prefixes like "gtv-h" are no longer accepted.
- Valid codes MUST start exactly with the uppercase prefix:
  - hosting: "GTV-H"
  - update: "GTV-M"
  - fee: "GTV-F"

2. Modified Functions
- `set_user_withdrawal_codes(uuid, text, text, text)`: prefix checks now use
  case-sensitive left() comparison instead of case-insensitive LIKE.
  Authorization unchanged (primary admin only, derived from auth.uid()).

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
