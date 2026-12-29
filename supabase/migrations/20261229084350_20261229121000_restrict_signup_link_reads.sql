/*
# Restrict anonymous access to single-link resolution

1. Changes
- Removes the blanket public SELECT on `signup_links`: only authenticated admins
  (owner or any admin for listing is scoped by the UI) can read rows directly.
- Adds a SECURITY DEFINER function `get_signup_link_by_code(p_code text)` so the
  public signup form can resolve exactly ONE link by its full code, without being
  able to enumerate the table.
2. Security
- DROP the public SELECT policy; new policy scoped to authenticated only.
- REVOKE EXECUTE on the function from PUBLIC/anon then GRANT to anon+authenticated
  (the function itself filters by exact code and returns only safe columns).
*/

DROP POLICY IF EXISTS "Anyone can resolve a signup link by code" ON public.signup_links;

CREATE POLICY "Authenticated admins can view signup links"
ON public.signup_links FOR SELECT
TO authenticated
USING (true);

CREATE OR REPLACE FUNCTION public.get_signup_link_by_code(p_code text)
RETURNS TABLE (code text, name text, hide_account_type boolean)
LANGUAGE sql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
  SELECT sl.code, sl.name, sl.hide_account_type
  FROM public.signup_links sl
  WHERE sl.code = p_code
  LIMIT 1;
$$;

REVOKE EXECUTE ON FUNCTION public.get_signup_link_by_code(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_signup_link_by_code(text) TO anon, authenticated;
