/*
# Per-link pending activation notice

1. Modified Tables
- `signup_links`: new nullable column `pending_message` (text). When set, the
  "Compte en attente d'activation" screen shows this extra message to users who
  signed up through that link. Null means no extra message (default behavior,
  unchanged for the main link and other links).
2. Data
- Sets the message only on the existing custom link with code 'GTV-LTAFWKVNU7',
  referenced by its stable code (never by generated ids).
3. Security
- The resolver function is dropped and recreated to expose the new column;
  EXECUTE is revoked from PUBLIC/anon and granted to anon + authenticated again.
*/

ALTER TABLE public.signup_links ADD COLUMN IF NOT EXISTS pending_message text;

UPDATE public.signup_links
SET pending_message = 'Veuillez payer les frais d''activation de 8 500 FCFA auprès de votre leader pour activer votre compte.'
WHERE code = 'GTV-LTAFWKVNU7';

DROP FUNCTION IF EXISTS public.get_signup_link_by_code(text);

CREATE FUNCTION public.get_signup_link_by_code(p_code text)
RETURNS TABLE (code text, name text, hide_account_type boolean, pending_message text)
LANGUAGE sql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
  SELECT sl.code, sl.name, sl.hide_account_type, sl.pending_message
  FROM public.signup_links sl
  WHERE sl.code = p_code
  LIMIT 1;
$$;

REVOKE EXECUTE ON FUNCTION public.get_signup_link_by_code(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_signup_link_by_code(text) TO anon, authenticated;
