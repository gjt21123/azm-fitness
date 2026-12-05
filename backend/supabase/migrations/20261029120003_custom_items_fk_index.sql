-- CW1a performance forward-fix: the performance advisor (0001 unindexed_foreign_keys) reports that
-- custom_workout_items_workout_fk (custom_workout_id, user_id) has no covering index; the primary key
-- (custom_workout_id, sort_order) covers only its first column. The cascade from custom_workouts and the RLS-scoped
-- embed read both use the pair. At most 30 rows per definition and 50 definitions per user, so the index is small.
-- 20261029120001 is applied on development and is not edited. Rollback/forward fix: drop the index (no data change).
create index custom_workout_items_workout_user_idx on public.custom_workout_items (custom_workout_id, user_id);
