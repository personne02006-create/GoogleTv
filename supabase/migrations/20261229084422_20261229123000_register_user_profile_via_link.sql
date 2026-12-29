/*
# Register user profile through a custom signup link

1. New Functions
- `register_user_profile_via_link(...)`: same fields as `register_user_profile` plus
  `p_link_code`. Resolves the signup link by its exact code; if the link hides the
  account type, a null account type is accepted (stored as NULL). If the link does not
  hide it, a non-empty account type is required. The link code must be valid.
2. Security
- SECURITY DEFINER, search_path pinned. REVOKE from PUBLIC/anon, GRANT to authenticated
  (the caller has just completed supabase.auth.signUp, so they are authenticated).
- Profile is created with the account type resolved from the link rules; other columns
  mirror `register_user_profile` (pending approval status, referral code stored).
*/

CREATE OR REPLACE FUNCTION public.register_user_profile_via_link(
  p_first_name text,
  p_last_name text,
  p_email text,
  p_phone text,
  p_country text,
  p_city text,
  p_account_type text,
  p_birth_date date,
  p_gender text,
  p_referral_code text,
  p_link_code text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_link public.signup_links;
  v_account_type text;
BEGIN
  IF auth.uid() IS NULL OR upper(trim(p_referral_code)) <> 'GTV-Q27102' THEN
    RAISE EXCEPTION 'Invalid registration';
  END IF;

  SELECT * INTO v_link
  FROM public.signup_links
  WHERE code = trim(p_link_code)
  LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invalid registration';
  END IF;

  IF v_link.hide_account_type THEN
    v_account_type := NULL;
  ELSE
    v_account_type := NULLIF(trim(p_account_type), '');
    IF v_account_type IS NULL THEN
      RAISE EXCEPTION 'Invalid registration';
    END IF;
  END IF;

  IF EXISTS (SELECT 1 FROM profiles WHERE profiles.id = auth.uid()) THEN
    RAISE EXCEPTION 'Profile already exists';
  END IF;

  INSERT INTO profiles (id, first_name, last_name, email, phone, country, city, account_type, birth_date, gender, referral_code, approval_status, role)
  VALUES (
    auth.uid(),
    trim(p_first_name),
    trim(p_last_name),
    trim(p_email),
    trim(p_phone),
    trim(p_country),
    trim(p_city),
    v_account_type,
    p_birth_date,
    COALESCE(p_gender, 'Non spécifié'),
    upper(trim(p_referral_code)),
    'pending',
    'user'
  );
END;
$$;

REVOKE EXECUTE ON FUNCTION public.register_user_profile_via_link(text, text, text, text, text, text, text, date, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.register_user_profile_via_link(text, text, text, text, text, text, text, date, text, text, text) TO authenticated;
