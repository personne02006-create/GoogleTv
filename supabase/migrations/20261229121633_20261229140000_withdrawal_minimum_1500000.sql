/*
# Set withdrawal minimum to 1 500 000 XOF for all accounts

1. Modified Functions
- `get_withdrawal_minimum_amount`: now always returns 1 500 000 XOF, removing the
  previous 1 500 500 value for approved accounts.
2. Security
- Function behavior unchanged otherwise; same EXECUTE grants (recreated via CREATE OR
  REPLACE, no grant changes needed).
*/

CREATE OR REPLACE FUNCTION public.get_withdrawal_minimum_amount()
RETURNS numeric
LANGUAGE sql
STABLE
SET search_path = public
AS $$
  SELECT 1500000::numeric;
$$;
