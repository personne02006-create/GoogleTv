/*
# Lock videos for every active or pending withdrawal (including existing accounts)

1. Problem fixed
- Until now, video locks were only read from the `withdrawal_flow_activity_locks`
  table, which is filled when a NEW withdrawal is started. Accounts that had
  already reached the tax-code step, or that already had a withdrawal request
  pending BEFORE this system existed, had no rows in that table, so their
  videos were never locked. Users could still un-like / un-favorite videos
  that supported a withdrawal already in progress.

2. What changes
- `get_withdrawal_locked_activity_ids()` and `is_withdrawal_activity_locked(text)`
  no longer rely only on the locks table. They now DERIVE the locked videos:
  a. If the user has a withdrawal request pending, the videos supporting that
     amount are locked (same rule as new withdrawals: the first N videos that
     are watched + liked + favorited, where
     N = ceil((request amount - test balance) / plan reward), ordered by video
     display order).
  b. Else, if the user has an active withdrawal flow (already reached the tax
     code step or beyond) with a reserved amount, the same rule is applied
     using the reserved amount.
  c. Else, if the user has an active withdrawal flow without a reserved amount
     (legacy accounts that reached the tax step before reservations existed),
     ALL their watched + liked + favorited videos are locked.
  d. Rows in the locks table (new reservations) are still honored.
- The locks disappear automatically as soon as the admin approves or rejects
  the request, or the flow is cleared. Nothing else changes: the displayed
  balance is never reduced by a pending withdrawal.

3. Security
- Both functions stay SECURITY DEFINER with a fixed search path, derive the
  caller from auth.uid(), and keep EXECUTE reserved to authenticated users.
- The RLS policies on `user_content_activity` keep calling these functions,
  so the blocking remains enforced server-side and cannot be bypassed from
  the browser.

4. Notes
- No table or column is added, removed, or altered. No data is touched.
- Fully idempotent: only the two functions are replaced.
*/

CREATE OR REPLACE FUNCTION public.get_withdrawal_locked_activity_ids()
RETURNS text[]
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $function$
WITH actor AS (
  SELECT auth.uid() AS uid
),
actor_profile AS (
  SELECT p.test_balance_xof, p.account_type
  FROM public.profiles p, actor
  WHERE p.id = actor.uid
),
reward AS (
  SELECT CASE actor_profile.account_type
    WHEN 'Premium' THEN 12500::numeric
    WHEN 'MasterClass' THEN 15000::numeric
    ELSE 7500::numeric
  END AS amount
  FROM actor_profile
),
pending_request AS (
  SELECT wr.amount
  FROM public.withdrawal_requests wr, actor
  WHERE wr.user_id = actor.uid
  AND wr.status = 'pending'
  ORDER BY wr.created_at DESC
  LIMIT 1
),
active_flow AS (
  SELECT wfs.reserved_amount
  FROM public.withdrawal_flow_states wfs, actor
  WHERE wfs.user_id = actor.uid
  AND wfs.stage IS NOT NULL
  LIMIT 1
),
qualifying AS (
  SELECT activity.content_id
  FROM public.user_content_activity activity
  LEFT JOIN public.videos video ON video.id::text = activity.content_id, actor
  WHERE activity.user_id = actor.uid
  AND activity.watched = true
  AND activity.liked = true
  AND activity.favorited = true
  ORDER BY video.display_order ASC NULLS LAST, video.created_at ASC, activity.created_at ASC, activity.content_id ASC
),
amount_based_locks AS (
  SELECT qualifying.content_id
  FROM qualifying
  WHERE (
    SELECT COALESCE(pending_request.amount, active_flow.reserved_amount)
    FROM pending_request
    FULL OUTER JOIN active_flow ON true
  ) IS NOT NULL
  AND (
    SELECT GREATEST(0::numeric, CEIL((
      COALESCE(pending_request.amount, active_flow.reserved_amount)
      - COALESCE(actor_profile.test_balance_xof, 0)
    ) / reward.amount))::integer
    FROM pending_request
    FULL OUTER JOIN active_flow ON true, actor_profile, reward
  ) > 0
  LIMIT (
    SELECT GREATEST(0::numeric, CEIL((
      COALESCE(pending_request.amount, active_flow.reserved_amount)
      - COALESCE(actor_profile.test_balance_xof, 0)
    ) / reward.amount))::integer
    FROM pending_request
    FULL OUTER JOIN active_flow ON true, actor_profile, reward
  )
),
legacy_flow_locks AS (
  SELECT qualifying.content_id
  FROM qualifying
  WHERE (SELECT amount FROM pending_request) IS NULL
  AND (SELECT reserved_amount FROM active_flow) IS NULL
  AND (SELECT reserved_amount FROM active_flow) IS NOT NULL IS NOT DISTINCT FROM false
  AND EXISTS (SELECT 1 FROM active_flow)
)
SELECT COALESCE(
  array_agg(DISTINCT content_id ORDER BY content_id),
  ARRAY[]::text[]
)
FROM (
  SELECT content_id FROM public.withdrawal_flow_activity_locks, actor
  WHERE user_id = actor.uid
  UNION
  SELECT content_id FROM amount_based_locks
  UNION
  SELECT content_id FROM legacy_flow_locks
) all_locks;
$function$;

CREATE OR REPLACE FUNCTION public.is_withdrawal_activity_locked(p_content_id text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $function$
SELECT p_content_id = ANY(public.get_withdrawal_locked_activity_ids());
$function$;

REVOKE EXECUTE ON FUNCTION public.get_withdrawal_locked_activity_ids() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_withdrawal_locked_activity_ids() TO authenticated;
REVOKE EXECUTE ON FUNCTION public.is_withdrawal_activity_locked(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_withdrawal_activity_locked(text) TO authenticated;
