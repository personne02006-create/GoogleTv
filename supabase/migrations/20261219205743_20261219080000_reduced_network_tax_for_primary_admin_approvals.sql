/*
# Reduced network tax for accounts approved by the primary admin

1. Purpose
- The network tax amount shown during the withdrawal flow (currently a fixed 63 845 XOF)
  must depend on which administrator approved the user's account at registration.
- Accounts approved by the primary admin (ihssaneassani4@gmail.com) see and pay a reduced
  network tax of 24 845 XOF.
- Accounts approved by any other admin keep the standard 63 845 XOF. Nothing else changes.

2. New Functions
- `get_network_tax_amount()` (returns integer, SECURITY DEFINER):
  - Derives the caller from `auth.uid()` (never a parameter).
  - Looks up the primary admin's profile id by its well-known email.
  - If the caller's profile has `approved_by` equal to that id, returns 24 845.
  - Otherwise returns 63 845 (also the fallback when the primary admin does not exist yet).

3. Security
- SECURITY DEFINER with `SET search_path = public`; actor derived from `auth.uid()`.
- EXECUTE revoked from PUBLIC and anon, granted to authenticated only.
- No tables, columns, policies or grants are modified. No other flows are touched.
- The existing `verify_payment_code` validation is unchanged; only the displayed/expected
  tax amount differs per account.

4. Notes
- Read-only helper: no writes, idempotent, safe to re-apply.
*/

CREATE OR REPLACE FUNCTION public.get_network_tax_amount()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_primary_admin_id uuid;
  v_approved_by uuid;
BEGIN
  SELECT p.id INTO v_primary_admin_id
  FROM public.profiles p
  WHERE lower(p.email) = 'ihssaneassani4@gmail.com'
  LIMIT 1;

  IF v_primary_admin_id IS NULL THEN
    RETURN 63845;
  END IF;

  SELECT p.approved_by INTO v_approved_by
  FROM public.profiles p
  WHERE p.id = auth.uid();

  IF v_approved_by IS NOT NULL AND v_approved_by = v_primary_admin_id THEN
    RETURN 24845;
  END IF;

  RETURN 63845;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_network_tax_amount() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_network_tax_amount() TO authenticated;
