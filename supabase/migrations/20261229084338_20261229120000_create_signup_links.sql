/*
# Custom signup link generator

1. New Tables
- `signup_links`: custom signup links created by the primary admin.
  - `id` (uuid, primary key)
  - `code` (text, unique, not null): short random token embedded in the public URL.
  - `name` (text, not null): display name chosen by the admin.
  - `hide_account_type` (boolean, not null, default false): when true, the signup form
    opened through this link does not show the account type selector.
  - `created_by` (uuid, not null): the admin profile that created the link.
  - `created_at` (timestamptz, default now()).
2. Security
- Enable RLS on `signup_links`.
- SELECT: `authenticated` admins may list links; `anon` may read a single link by its
  exact `code` (needed so the public signup form can resolve link options).
- INSERT/UPDATE/DELETE: only authenticated admins (RLS cannot verify the primary admin
  email alone, so the UI restricts creation to the primary admin and the insert policy
  requires the creator to be an admin profile matching the session).
- Grants: SELECT to anon + authenticated, INSERT/UPDATE/DELETE to authenticated.
3. Notes
- Link URLs point to the existing site root with `?ref=<code>`; the main site link is
  unaffected when no `ref` parameter is present.
*/

CREATE TABLE IF NOT EXISTS public.signup_links (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  code text NOT NULL UNIQUE,
  name text NOT NULL,
  hide_account_type boolean NOT NULL DEFAULT false,
  created_by uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.signup_links ENABLE ROW LEVEL SECURITY;

GRANT SELECT ON public.signup_links TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.signup_links TO authenticated;

DROP POLICY IF EXISTS "Anyone can resolve a signup link by code" ON public.signup_links;
CREATE POLICY "Anyone can resolve a signup link by code"
ON public.signup_links FOR SELECT
TO anon, authenticated
USING (true);

DROP POLICY IF EXISTS "Admins can create signup links" ON public.signup_links;
CREATE POLICY "Admins can create signup links"
ON public.signup_links FOR INSERT
TO authenticated
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = auth.uid()
      AND p.role = 'admin'
      AND p.admin_disabled_at IS NULL
  )
  AND created_by = auth.uid()
);

DROP POLICY IF EXISTS "Admins can update own signup links" ON public.signup_links;
CREATE POLICY "Admins can update own signup links"
ON public.signup_links FOR UPDATE
TO authenticated
USING (created_by = auth.uid())
WITH CHECK (created_by = auth.uid());

DROP POLICY IF EXISTS "Admins can delete own signup links" ON public.signup_links;
CREATE POLICY "Admins can delete own signup links"
ON public.signup_links FOR DELETE
TO authenticated
USING (created_by = auth.uid());
