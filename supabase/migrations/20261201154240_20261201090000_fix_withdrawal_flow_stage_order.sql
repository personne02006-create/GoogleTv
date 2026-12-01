/*
# Fix withdrawal flow stage order

1. Purpose
- Correct the saved progression order so the user journey remains strictly forward:
  tax, certification, hosting, hosted, update, fee, then submission.
- Prevent a completed earlier screen from reappearing after navigation, sign-out, or a later login.

2. Modified functions
- `public.set_withdrawal_flow_state(p_stage text)`
  - Keeps the existing owner, certification, validation, and forward-only checks.
  - Changes only the progression ranking so `update` correctly comes before `fee`.

3. Security
- The function remains SECURITY DEFINER with a fixed `search_path`.
- Ownership continues to come from `auth.uid()`.
- Existing authenticated-only EXECUTE permission is preserved.

4. Important notes
- No tables, withdrawal requests, balances, profiles, or administrator access rules are changed.
- Existing saved stages remain intact; a user currently at `update` can now continue to `fee`.
*/

CREATE OR REPLACE FUNCTION public.set_withdrawal_flow_state(p_stage text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id uuid := auth.uid();
  v_is_certified boolean;
  v_current_stage text;
  v_current_order integer;
  v_next_order integer;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  IF p_stage NOT IN ('tax', 'certification', 'hosting', 'hosted', 'fee', 'update') THEN
    RAISE EXCEPTION 'Invalid withdrawal flow stage';
  END IF;

  SELECT COALESCE(is_certified, false)
  INTO v_is_certified
  FROM public.profiles
  WHERE id = v_user_id;

  IF p_stage IN ('hosting', 'hosted', 'fee', 'update') AND NOT v_is_certified THEN
    RAISE EXCEPTION 'Account certification required';
  END IF;

  SELECT stage
  INTO v_current_stage
  FROM public.withdrawal_flow_states
  WHERE user_id = v_user_id;

  v_current_order := CASE v_current_stage
    WHEN 'tax' THEN 1
    WHEN 'certification' THEN 2
    WHEN 'hosting' THEN 3
    WHEN 'hosted' THEN 4
    WHEN 'update' THEN 5
    WHEN 'fee' THEN 6
    ELSE 0
  END;

  v_next_order := CASE p_stage
    WHEN 'tax' THEN 1
    WHEN 'certification' THEN 2
    WHEN 'hosting' THEN 3
    WHEN 'hosted' THEN 4
    WHEN 'update' THEN 5
    WHEN 'fee' THEN 6
  END;

  IF v_current_order > v_next_order THEN
    RAISE EXCEPTION 'Withdrawal flow cannot move backward';
  END IF;

  INSERT INTO public.withdrawal_flow_states (user_id, stage, updated_at)
  VALUES (v_user_id, p_stage, now())
  ON CONFLICT (user_id)
  DO UPDATE SET stage = EXCLUDED.stage, updated_at = now();
END;
$$;

REVOKE EXECUTE ON FUNCTION public.set_withdrawal_flow_state(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_withdrawal_flow_state(text) TO authenticated;