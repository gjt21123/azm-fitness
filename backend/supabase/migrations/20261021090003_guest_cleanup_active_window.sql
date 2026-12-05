-- SA1c forward fix of 20261021090001_guest_identity.sql (already applied on development; never
-- edited). SA1b-D01 (accepted 2026-10-21 under the owner's delegation) narrows the exemption it
-- flagged as a known issue: an `active` workout session protected a guest from cleanup
-- indefinitely, so a guest who uninstalled mid-workout was never cleaned up even though the
-- runtime contract caps a session's completion at `started_at + 24 h` (`complete_workout`/
-- `abandon_workout` both raise past that point, S14 "the prescription numbers arrive as decimals"
-- note aside; see `SESSION_DURATION_INVALID` in `abandon_workout`). `private.delete_idle_guests()`
-- now exempts an `active` session only while `started_at + 24 h` is still after the run's own
-- clock (`p_now`, so the exemption moves with the test clock exactly like every other activity
-- check in this function), not merely because its status has not yet transitioned.
--
-- Same signature, same `language plpgsql volatile`, same `search_path = ''`, not `security
-- definer`: only the one `exists` predicate inside the `delete` changes. The revoke from `PUBLIC`,
-- `anon` and `authenticated` is reasserted for the unchanged signature, defensive and idempotent
-- (`create or replace function` keeps the existing ACL on its own; T-147 covers both).
--
-- Rollback is a forward fix: `create or replace` the prior predicate (`not exists (... and
-- a.status = 'active')`, no 24 h bound) from 20261021090001. Nothing here changes a grant, a
-- policy or the pg_cron schedule, so P-001/P-005 and the daily job are unaffected either way.

create or replace function private.delete_idle_guests(
  p_now timestamptz default now(),
  p_idle interval default interval '30 days',
  p_limit integer default 500)
returns integer
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_deleted integer;
begin
  if p_now is null or p_idle is null or p_idle < interval '30 days' then
    raise exception 'GUEST_CLEANUP_WINDOW_INVALID'
      using errcode = '22023', detail = 'the idle window must be at least 30 days (ADR-0008 §3)';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 10000 then
    raise exception 'GUEST_CLEANUP_LIMIT_INVALID'
      using errcode = '22023', detail = 'the batch limit must be between 1 and 10000';
  end if;

  delete from auth.users u
  where u.id in (
    select g.id
    from auth.users g
    cross join lateral (
      select max(greatest(s.created_at, s.updated_at, s.refreshed_at at time zone 'UTC')) as last_at
      from auth.sessions s
      where s.user_id = g.id) auth_activity
    cross join lateral (
      select max(greatest(w.started_at, w.finished_at, w.updated_at)) as last_at
      from public.workout_sessions w
      where w.user_id = g.id) workout_activity
    where g.is_anonymous is true
      and greatest(g.created_at, g.last_sign_in_at, auth_activity.last_at, workout_activity.last_at) < p_now - p_idle
      and not exists (
        select 1 from public.workout_sessions a
        where a.user_id = g.id and a.status = 'active' and a.started_at + interval '24 hours' > p_now)
    order by g.created_at
    limit p_limit)
    and u.is_anonymous is true;
  get diagnostics v_deleted = row_count;
  return v_deleted;
end $$;

revoke all on function private.delete_idle_guests(timestamptz, interval, integer) from public, anon, authenticated;
