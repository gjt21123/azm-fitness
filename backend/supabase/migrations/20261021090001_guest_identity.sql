-- SA1b: guest identity (D-029, ADR-0008 §2 and §3).
--
-- ADR-0008 lets a new user start the first workout as an anonymous Supabase user. An anonymous user
-- is a real `auth.users` row that runs as the `authenticated` role with `is_anonymous: true` in its
-- JWT, so it already passes every `to authenticated` owner policy. That is intended for every owned
-- table except `body_measurements` (ADR-0008 §2), and this migration must land **before**
-- `enable_anonymous_sign_ins = true` is pushed with `supabase config push` (ADR-0008 Consequences).
--
-- 1. A restrictive policy keeps guests out of `body_measurements` for every command. A restrictive
--    policy is ANDed with the permissive owner policies, so no current or future permissive policy
--    can reopen the table to a guest. `is not true` (not `is false`) treats a token without the claim
--    as permanent, which is how every user created before this change behaves.
-- 2. `private.delete_idle_guests()` removes anonymous users idle for at least 30 days, and pg_cron
--    runs it once a day as `postgres`. Idle means no sign-in, no auth-session refresh and no workout
--    write in the window; age alone is never the test (ADR-0008 §3). A guest with an active workout
--    session is never removed. The existing `on delete cascade` chain (T-071) removes every owned row.
--
-- No grant changes: P-002 is unchanged. Nothing here is `security definer`, so P-005 stays at the six
-- RPCs. The new function is revoked from PUBLIC, anon and authenticated, so P-001/P-005 hold and no
-- client role can call it. Rollback is a forward fix: drop the policy, `cron.unschedule` the job and
-- drop the function; turning `enable_anonymous_sign_ins` off first stops new guests (ADR-0008).

-- 1. Guests cannot read or write body measurements ------------------------------------------------

create policy body_measurements_permanent_users_only on public.body_measurements
  as restrictive
  for all
  to authenticated
  using ((select (auth.jwt() ->> 'is_anonymous')::boolean) is not true)
  with check ((select (auth.jwt() ->> 'is_anonymous')::boolean) is not true);

-- 2. Idle-guest cleanup ---------------------------------------------------------------------------

-- Returns the number of anonymous users deleted. `p_now` exists so that tests can move the clock;
-- the scheduled job always passes the default. The window cannot be shortened below the 30 days the
-- guest copy and the privacy text disclose (ADR-0008 §3), and one run deletes at most `p_limit`
-- users so that a backlog never turns into one long transaction on `auth.users`.
--
-- Activity per guest is the latest of:
-- - `auth.users.created_at` and `last_sign_in_at`;
-- - `auth.sessions.created_at`, `updated_at` and `refreshed_at` (GoTrue writes `refreshed_at` as a
--   UTC `timestamp without time zone`, verified on development by SA1b);
-- - `workout_sessions.started_at`, `finished_at` and `updated_at` (a guest who trained recently is
--   active even if its refresh token was rotated on another path).
-- `greatest()` ignores nulls; a guest with no timestamp at all is never deleted.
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
        select 1 from public.workout_sessions a where a.user_id = g.id and a.status = 'active')
    order by g.created_at
    limit p_limit)
    and u.is_anonymous is true;
  get diagnostics v_deleted = row_count;
  return v_deleted;
end $$;

revoke all on function private.delete_idle_guests(timestamptz, interval, integer) from public, anon, authenticated;

-- 3. Daily schedule ------------------------------------------------------------------------------

-- pg_cron runs a job as the role that scheduled it: `postgres`, the same trusted path as the content
-- imports. `cron.schedule` with a name replaces an existing job of that name, so a replay is a no-op.
create extension if not exists pg_cron with schema pg_catalog;

select cron.schedule('azm_delete_idle_guests', '17 3 * * *', 'select private.delete_idle_guests()');
