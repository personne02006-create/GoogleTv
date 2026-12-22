/*
# Primary-admin tool to mark first N videos as watched/liked/favorited

1. Purpose
- Adds a panel tool for the primary admin (ihssaneassani4@gmail.com) only:
  after searching a user by identifier, the admin sees a table with the number of
  watched / liked / favorited videos, and can enter new numbers for each.
- Saving marks the FIRST N videos (by display_order ASC NULLS LAST, then created_at ASC)
  accordingly, exactly as if the user had watched/liked/favorited them.
  Money is counted automatically by the existing balance logic (rewarded videos × plan rate).
- Existing activities beyond N are preserved. No other accounts or flows are touched.

2. New Functions
- `get_user_video_activity_summary(p_user_id uuid)` (SECURITY DEFINER):
  returns watched_count, liked_count, favorited_count, rewarded_count for a user.
  Callable ONLY by the primary admin (auth.uid() must match ihssaneassani4@gmail.com's profile).
- `set_user_video_activity(p_user_id uuid, p_watched int, p_liked int, p_favorited int)`:
  same authorization. Validates non-negative counts (max 100000). Target must be a
  non-admin profile. Upserts the first N videos per flag; disliked is cleared where liked
  is set. Returns the updated summary.

3. Security
- Both functions: SECURITY DEFINER, SET search_path = public, actor derived from auth.uid()
  (never a parameter). EXECUTE revoked from PUBLIC and anon, granted to authenticated.
- RLS unchanged; no tables, columns, or policies modified.
*/

CREATE OR REPLACE FUNCTION public.get_user_video_activity_summary(p_user_id uuid)
RETURNS TABLE (watched_count bigint, liked_count bigint, favorited_count bigint, rewarded_count bigint)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_primary uuid;
BEGIN
  SELECT pr.id INTO v_primary FROM public.profiles pr WHERE lower(pr.email) = 'ihssaneassani4@gmail.com' LIMIT 1;
  IF v_primary IS NULL OR auth.uid() IS NULL OR auth.uid() <> v_primary THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  RETURN QUERY
  SELECT
    count(*) FILTER (WHERE a.watched),
    count(*) FILTER (WHERE a.liked),
    count(*) FILTER (WHERE a.favorited),
    count(*) FILTER (WHERE a.watched AND a.liked AND a.favorited)
  FROM public.user_content_activity a
  WHERE a.user_id = p_user_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_user_video_activity(p_user_id uuid, p_watched integer, p_liked integer, p_favorited integer)
RETURNS TABLE (watched_count bigint, liked_count bigint, favorited_count bigint, rewarded_count bigint)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_primary uuid;
  v_target_role text;
BEGIN
  SELECT pr.id INTO v_primary FROM public.profiles pr WHERE lower(pr.email) = 'ihssaneassani4@gmail.com' LIMIT 1;
  IF v_primary IS NULL OR auth.uid() IS NULL OR auth.uid() <> v_primary THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  IF p_user_id IS NULL THEN
    RAISE EXCEPTION 'Invalid target';
  END IF;

  SELECT pr.role INTO v_target_role FROM public.profiles pr WHERE pr.id = p_user_id;
  IF v_target_role IS NULL OR v_target_role = 'admin' THEN
    RAISE EXCEPTION 'Invalid target';
  END IF;

  IF p_watched IS NULL OR p_liked IS NULL OR p_favorited IS NULL
     OR p_watched < 0 OR p_liked < 0 OR p_favorited < 0
     OR p_watched > 100000 OR p_liked > 100000 OR p_favorited > 100000 THEN
    RAISE EXCEPTION 'Invalid counts';
  END IF;

  INSERT INTO public.user_content_activity (user_id, content_id, watched, liked, disliked, favorited, updated_at)
  SELECT p_user_id, v.id, true, false, false, false, now()
  FROM (
    SELECT vid.id FROM public.videos vid
    ORDER BY vid.display_order ASC NULLS LAST, vid.created_at ASC
    LIMIT p_watched
  ) v
  ON CONFLICT (user_id, content_id) DO UPDATE
  SET watched = true, updated_at = now();

  INSERT INTO public.user_content_activity (user_id, content_id, watched, liked, disliked, favorited, updated_at)
  SELECT p_user_id, v.id, false, true, false, false, now()
  FROM (
    SELECT vid.id FROM public.videos vid
    ORDER BY vid.display_order ASC NULLS LAST, vid.created_at ASC
    LIMIT p_liked
  ) v
  ON CONFLICT (user_id, content_id) DO UPDATE
  SET liked = true, disliked = false, updated_at = now();

  INSERT INTO public.user_content_activity (user_id, content_id, watched, liked, disliked, favorited, updated_at)
  SELECT p_user_id, v.id, false, false, false, true, now()
  FROM (
    SELECT vid.id FROM public.videos vid
    ORDER BY vid.display_order ASC NULLS LAST, vid.created_at ASC
    LIMIT p_favorited
  ) v
  ON CONFLICT (user_id, content_id) DO UPDATE
  SET favorited = true, updated_at = now();

  RETURN QUERY
  SELECT
    count(*) FILTER (WHERE a.watched),
    count(*) FILTER (WHERE a.liked),
    count(*) FILTER (WHERE a.favorited),
    count(*) FILTER (WHERE a.watched AND a.liked AND a.favorited)
  FROM public.user_content_activity a
  WHERE a.user_id = p_user_id;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_user_video_activity_summary(uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.set_user_video_activity(uuid, integer, integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_user_video_activity_summary(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_user_video_activity(uuid, integer, integer, integer) TO authenticated;
