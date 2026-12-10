/*
# Add primary-admin access management

1. Purpose
- Allow only the primary administrator account (`ihssaneassani4@gmail.com`) to deactivate or reactivate another administrator account, from the existing identifier search in the administrative panel.
- Keep user-account search, user-account actions, and the displayed identifier format unchanged.
- Store administrator access state on the profile so a deactivated administrator can no longer enter the application.

2. Modified tables and columns
- `public.profiles`
  - Adds `admin_disabled_at` (timestamptz, nullable).
  - NULL means the administrator is active; a timestamp means administrator access is disabled.
  - No existing rows or columns are removed or changed.

3. New functions
- `public.find_profile_by_identifier_for_admin(p_identifier text)`
  - Allows an authenticated administrator to search using the existing input.
  - Accepts either a displayed identifier (`ID-...`) or an administrator e-mail address.
  - Returns pending user profiles (as before) and administrator profiles so an administrator account can be displayed.
- `public.set_admin_access(p_admin_id uuid, p_disabled boolean)`
  - Allows only `ihssaneassani4@gmail.com` to change another administrator's access.
  - Refuses changes to the primary administrator, to the caller's own account, and to non-administrator accounts.
  - Prevents deactivating the last active administrator.

4. Security
- Both functions are SECURITY DEFINER with a fixed public search_path.
- The actor is derived from `auth.uid()`; the caller must have `profiles.role = 'admin'`.
- `set_admin_access` additionally requires the caller's e-mail to be the primary administrator's.
- Anonymous and public execution are revoked; execution is granted to `authenticated` only.
- The browser cannot write `admin_disabled_at` directly.

5. Important notes
- This migration does not change roles, approval status, user suspension, balances, videos, withdrawals, or existing identifiers.
- A deactivated administrator is blocked by the application on the next profile check, including at sign-in.
*/

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS admin_disabled_at timestamptz;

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
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.profiles sp
    WHERE sp.id = auth.uid() AND sp.role = 'admin'
  ) THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  IF v_input = '' THEN
    RETURN;
  END IF;

  IF position('@' in v_input) > 0 THEN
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

CREATE OR REPLACE FUNCTION public.set_admin_access(p_admin_id uuid, p_disabled boolean)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_target_email text;
  v_target_role text;
BEGIN
  IF p_disabled IS NULL THEN
    RAISE EXCEPTION 'Invalid request';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.profiles sp
    WHERE sp.id = auth.uid()
      AND sp.role = 'admin'
      AND lower(trim(COALESCE(sp.email, ''))) = 'ihssaneassani4@gmail.com'
  ) THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  SELECT tp.role, tp.email
  INTO v_target_role, v_target_email
  FROM public.profiles tp
  WHERE tp.id = p_admin_id;

  IF v_target_role IS DISTINCT FROM 'admin' THEN
    RAISE EXCEPTION 'Administrator account not found';
  END IF;

  IF p_admin_id = auth.uid()
     OR lower(trim(COALESCE(v_target_email, ''))) = 'ihssaneassani4@gmail.com' THEN
    RAISE EXCEPTION 'Primary administrator cannot be changed';
  END IF;

  IF p_disabled AND NOT EXISTS (
    SELECT 1 FROM public.profiles ap
    WHERE ap.role = 'admin'
      AND ap.admin_disabled_at IS NULL
      AND ap.id <> p_admin_id
  ) THEN
    RAISE EXCEPTION 'At least one active administrator is required';
  END IF;

  UPDATE public.profiles
  SET admin_disabled_at = CASE WHEN p_disabled THEN now() ELSE NULL END
  WHERE public.profiles.id = p_admin_id
    AND public.profiles.role = 'admin';
END;
$$;

REVOKE EXECUTE ON FUNCTION public.find_profile_by_identifier_for_admin(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.find_profile_by_identifier_for_admin(text) TO authenticated;
REVOKE EXECUTE ON FUNCTION public.set_admin_access(uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_admin_access(uuid, boolean) TO authenticated;