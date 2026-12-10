/*
# Restrict administrator e-mail search to the primary administrator

1. Purpose
- Only the primary administrator account (`ihssaneassani4@gmail.com`) may search using an e-mail address.
- Any other administrator's search works with a displayed identifier (ID number) only, exactly as before.
- User-account search and user-account actions are unchanged.

2. Modified functions
- `public.find_profile_by_identifier_for_admin(p_identifier text)`
  - When the input is an e-mail address, the caller must be the primary administrator; otherwise the function returns no row.
  - Identifier-based search still requires only an administrator account.

3. Security
- The restriction is enforced inside the SECURITY DEFINER function itself, derived from `auth.uid()`.
- No new grants; execution remains revoked from `PUBLIC` and `anon`, granted to `authenticated`.

4. Important notes
- No tables, columns, rows, or other functions are changed.
- User accounts, approvals, certifications, suspensions, balances, and withdrawals are untouched.
*/

CREATE OR REPLACE FUNCTION public.find_profile_by_identifier_for_admin(p_identifier text)
RETURNS TABLE (
  id uuid,
  first_name text,
  last_name text,
  email text,
  phone text,
  country text,
  city text,
  account_type text,
  approval_status text,
  role text,
  is_certified boolean,
  suspended_at timestamptz,
  admin_disabled_at timestamptz,
  created_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_input text := trim(COALESCE(p_identifier, ''));
  v_identifier text;
  v_is_primary boolean;
BEGIN
  SELECT EXISTS (
    SELECT 1 FROM public.profiles sp
    WHERE sp.id = auth.uid() AND sp.role = 'admin'
  )
  INTO v_is_primary;

  IF NOT v_is_primary THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  IF v_input = '' THEN
    RETURN;
  END IF;

  IF position('@' in v_input) > 0 THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.profiles pp
      WHERE pp.id = auth.uid()
        AND pp.role = 'admin'
        AND lower(trim(COALESCE(pp.email, ''))) = 'ihssaneassani4@gmail.com'
    ) THEN
      RETURN;
    END IF;

    RETURN QUERY
    SELECT p.id, p.first_name, p.last_name, p.email, p.phone, p.country, p.city,
           p.account_type, p.approval_status, p.role, p.is_certified, p.suspended_at,
           p.admin_disabled_at, p.created_at
    FROM public.profiles p
    WHERE p.role = 'admin'
      AND lower(COALESCE(p.email, '')) = lower(v_input)
    ORDER BY p.created_at ASC
    LIMIT 1;
    RETURN;
  END IF;

  v_identifier := upper(regexp_replace(v_input, '^ID-', ''));
  IF v_identifier !~ '^[0-9A-F]{1,32}$' THEN
    RETURN;
  END IF;

  RETURN QUERY
  SELECT p.id, p.first_name, p.last_name, p.email, p.phone, p.country, p.city,
         p.account_type, p.approval_status, p.role, p.is_certified, p.suspended_at,
         p.admin_disabled_at, p.created_at
  FROM public.profiles p
  WHERE upper(replace(p.id::text, '-', '')) LIKE v_identifier || '%'
    AND (p.approval_status = 'pending' OR p.role = 'admin')
  ORDER BY CASE WHEN p.role = 'admin' THEN 0 ELSE 1 END, p.created_at ASC
  LIMIT 1;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.find_profile_by_identifier_for_admin(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.find_profile_by_identifier_for_admin(text) TO authenticated;