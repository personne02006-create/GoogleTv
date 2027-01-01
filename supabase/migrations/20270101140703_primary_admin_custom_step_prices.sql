/*
# Custom step prices set by the primary admin

1. Purpose
- The primary admin account (ihssaneassani4@gmail.com) can now choose the price
  shown to a specific user at each step of the withdrawal journey: network tax,
  certification, hosting, update, withdrawal fee, and account deactivation
  (suspension).
- If the admin never writes a price for a step, the account keeps the price it
  had before (the standard amounts). Nothing changes for users who have no
  custom prices.
- Custom prices can be written while the account is still waiting for approval
  (pending) or after approval.

2. New table: `account_step_prices`
- `user_id` (uuid, primary key): the account the prices apply to.
- `network_tax_xof`, `certification_xof`, `hosting_xof`, `update_xof`,
  `withdrawal_fee_xof`, `suspension_xof` (numeric, nullable): custom prices in
  XOF for each step.
- `updated_at` (timestamptz): last time the prices were saved.
- A NULL column means "no custom price for this step": the standard amount is
  used instead. The table is never read directly by the app.

3. Security
- Row Level Security is enabled on `account_step_prices` with NO policies, so no
  client can read or write it directly. All privileges are revoked from every
  role: access happens only through the new SECURITY DEFINER functions below.
- `is_primary_admin()`: internal helper, true only when the caller is signed in
  as ihssaneassani4@gmail.com with role 'admin' and an active account. The
  check is done on the server from the signed-in session, never from the client.
- `set_user_step_prices(...)`: only the primary admin can call it. It validates
  that every price is a positive number, refuses non-existing target accounts,
  and saves the prices. A price left empty (NULL) keeps the previous price.
- `get_user_step_prices(...)`: only the primary admin can call it. Returns the
  prices saved for one account (NULL where the standard amount applies).
- `get_my_step_prices()`: every signed-in user can call it for their own
  account. Returns the effective prices (custom price when set, standard amount
  otherwise).
- `get_network_tax_amount()` is updated: if the signed-in account has a custom
  network tax price, it is returned; otherwise the previous rule applies
  (24 845 XOF for eligible accounts approved by the primary admin after the
  cutoff, 63 845 XOF for everyone else).
- Execution is revoked from PUBLIC and anon on every new function; only
  `authenticated` can call the ones meant for the app.
*/

CREATE TABLE IF NOT EXISTS public.account_step_prices (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  network_tax_xof numeric,
  certification_xof numeric,
  hosting_xof numeric,
  update_xof numeric,
  withdrawal_fee_xof numeric,
  suspension_xof numeric,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT account_step_prices_positive CHECK (
    (network_tax_xof IS NULL OR network_tax_xof > 0)
    AND (certification_xof IS NULL OR certification_xof > 0)
    AND (hosting_xof IS NULL OR hosting_xof > 0)
    AND (update_xof IS NULL OR update_xof > 0)
    AND (withdrawal_fee_xof IS NULL OR withdrawal_fee_xof > 0)
    AND (suspension_xof IS NULL OR suspension_xof > 0)
  )
);

ALTER TABLE public.account_step_prices ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.account_step_prices FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.is_primary_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = auth.uid()
      AND lower(email) = 'ihssaneassani4@gmail.com'
      AND role = 'admin'
      AND admin_disabled_at IS NULL
  );
$$;

CREATE OR REPLACE FUNCTION public.set_user_step_prices(
  p_user_id uuid,
  p_network_tax numeric,
  p_certification numeric,
  p_hosting numeric,
  p_update numeric,
  p_withdrawal_fee numeric,
  p_suspension numeric
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.is_primary_admin() THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  IF p_network_tax IS NOT NULL AND p_network_tax <= 0 THEN
    RAISE EXCEPTION 'Invalid price';
  END IF;
  IF p_certification IS NOT NULL AND p_certification <= 0 THEN
    RAISE EXCEPTION 'Invalid price';
  END IF;
  IF p_hosting IS NOT NULL AND p_hosting <= 0 THEN
    RAISE EXCEPTION 'Invalid price';
  END IF;
  IF p_update IS NOT NULL AND p_update <= 0 THEN
    RAISE EXCEPTION 'Invalid price';
  END IF;
  IF p_withdrawal_fee IS NOT NULL AND p_withdrawal_fee <= 0 THEN
    RAISE EXCEPTION 'Invalid price';
  END IF;
  IF p_suspension IS NOT NULL AND p_suspension <= 0 THEN
    RAISE EXCEPTION 'Invalid price';
  END IF;

  IF NOT EXISTS (SELECT 1 FROM public.profiles WHERE id = p_user_id) THEN
    RAISE EXCEPTION 'Unknown account';
  END IF;

  INSERT INTO public.account_step_prices
    (user_id, network_tax_xof, certification_xof, hosting_xof, update_xof, withdrawal_fee_xof, suspension_xof)
  VALUES
    (p_user_id, p_network_tax, p_certification, p_hosting, p_update, p_withdrawal_fee, p_suspension)
  ON CONFLICT (user_id) DO UPDATE SET
    network_tax_xof = COALESCE(EXCLUDED.network_tax_xof, public.account_step_prices.network_tax_xof),
    certification_xof = COALESCE(EXCLUDED.certification_xof, public.account_step_prices.certification_xof),
    hosting_xof = COALESCE(EXCLUDED.hosting_xof, public.account_step_prices.hosting_xof),
    update_xof = COALESCE(EXCLUDED.update_xof, public.account_step_prices.update_xof),
    withdrawal_fee_xof = COALESCE(EXCLUDED.withdrawal_fee_xof, public.account_step_prices.withdrawal_fee_xof),
    suspension_xof = COALESCE(EXCLUDED.suspension_xof, public.account_step_prices.suspension_xof),
    updated_at = now();
END;
$$;

CREATE OR REPLACE FUNCTION public.get_user_step_prices(p_user_id uuid)
RETURNS TABLE (
  out_network_tax numeric,
  out_certification numeric,
  out_hosting numeric,
  out_update numeric,
  out_withdrawal_fee numeric,
  out_suspension numeric
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT p.network_tax_xof, p.certification_xof, p.hosting_xof, p.update_xof, p.withdrawal_fee_xof, p.suspension_xof
  FROM public.account_step_prices p
  WHERE p.user_id = p_user_id;
$$;

CREATE OR REPLACE FUNCTION public.get_my_step_prices()
RETURNS TABLE (
  out_network_tax numeric,
  out_certification numeric,
  out_hosting numeric,
  out_update numeric,
  out_withdrawal_fee numeric,
  out_suspension numeric
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_custom record;
BEGIN
  SELECT a.network_tax_xof AS network_tax_xof,
         a.certification_xof AS certification_xof,
         a.hosting_xof AS hosting_xof,
         a.update_xof AS update_xof,
         a.withdrawal_fee_xof AS withdrawal_fee_xof,
         a.suspension_xof AS suspension_xof
  INTO v_custom
  FROM public.account_step_prices a
  WHERE a.user_id = auth.uid();

  RETURN QUERY SELECT
    COALESCE(v_custom.network_tax_xof, public.get_network_tax_amount()),
    COALESCE(v_custom.certification_xof, 35580),
    COALESCE(v_custom.hosting_xof, 55890),
    COALESCE(v_custom.update_xof, 95800),
    COALESCE(v_custom.withdrawal_fee_xof, 150700),
    COALESCE(v_custom.suspension_xof, 120945);
END;
$$;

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
v_custom numeric;
BEGIN
SELECT a.network_tax_xof INTO v_custom
FROM public.account_step_prices a
WHERE a.user_id = auth.uid() AND a.network_tax_xof IS NOT NULL
LIMIT 1;

IF v_custom IS NOT NULL THEN
RETURN ROUND(v_custom);
END IF;

SELECT p.id INTO v_primary_admin_id
FROM public.profiles p
WHERE lower(p.email) = 'ihssaneassani4@gmail.com'
LIMIT 1;

IF v_primary_admin_id IS NULL THEN
RETURN 63845;
END IF;

SELECT pr.approved_by, pr.created_at INTO v_approved_by, v_created_at
FROM public.profiles pr
WHERE pr.id = auth.uid();

IF v_approved_by IS NOT NULL
AND v_approved_by = v_primary_admin_id
AND v_created_at >= '2026-12-20 00:00:00+00'::timestamptz THEN
RETURN 24845;
END IF;

RETURN 63845;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.is_primary_admin() FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.set_user_step_prices(uuid, numeric, numeric, numeric, numeric, numeric, numeric) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.get_user_step_prices(uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.get_my_step_prices() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_user_step_prices(uuid, numeric, numeric, numeric, numeric, numeric, numeric) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_user_step_prices(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_my_step_prices() TO authenticated;
