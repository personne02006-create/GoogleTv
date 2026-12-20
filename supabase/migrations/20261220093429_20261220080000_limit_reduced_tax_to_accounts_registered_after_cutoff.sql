/*
# Restrict reduced network tax to accounts registered after today

1. Purpose
- The reduced network tax (24 845 XOF) for accounts approved by the primary admin
  (ihssaneassani4@gmail.com) must apply ONLY to accounts created (registered) from
  today onward.
- All existing accounts keep the standard 63 845 XOF:
  - accounts already approved (by anyone, including the primary admin),
  - accounts currently pending (even if the primary admin approves them later),
  - accounts approved by other admins.
- Only accounts whose registration date is on or after 2026-12-20 AND that are
  approved by the primary admin see the reduced 24 845 XOF.

2. Modified Functions
- `get_network_tax_amount()` (SECURITY DEFINER): adds a registration-date cutoff.
  - Caller profile must have `created_at >= '2026-12-20'` (timezone UTC, start of day).
  - AND `approved_by` must equal the primary admin's profile id.
  - Both conditions required; otherwise 63 845.

3. Security
- Same grants as before: EXECUTE revoked from PUBLIC and anon, granted to authenticated.
- Actor derived from `auth.uid()`; read-only; idempotent; no other objects touched.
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
  v_created_at timestamptz;
BEGIN
  SELECT p.id INTO v_primary_admin_id
  FROM public.profiles p
  WHERE lower(p.email) = 'ihssaneassani4@gmail.com'
  LIMIT 1;

  IF v_primary_admin_id IS NULL THEN
    RETURN 63845;
  END IF;

  SELECT p.approved_by, p.created_at INTO v_approved_by, v_created_at
  FROM public.profiles p
  WHERE p.id = auth.uid();

  IF v_approved_by IS NOT NULL
     AND v_approved_by = v_primary_admin_id
     AND v_created_at >= '2026-12-20 00:00:00+00'::timestamptz THEN
    RETURN 24845;
  END IF;

  RETURN 63845;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_network_tax_amount() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_network_tax_amount() TO authenticated;
