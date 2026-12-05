-- S17 review corrections (independent Opus-tier review of S17 before the merge gate).
--
-- Migrations 20260906090001 and 20260906090002 are already applied on development, so per AGENTS.md
-- they are not edited; every correction below is a forward redefinition in this migration.
--
-- 1. public.metrics_current_streak(): the streak no longer counts unscheduled calendar days, so it
--    stops growing while the caller is inactive (F1) and no longer reports a phantom 1 for a caller
--    who has never trained (F2). The walk is also set-based now instead of a per-day plpgsql loop.
-- 2. public.metrics_current_streak(): `as_of_date` is never null again (F5).
-- 3. private.sync_free_access_state(): a `free_access_until` key renamed away, and a TRUNCATE of
--    private.runtime_config, now clear the public mirror instead of leaving it stale (F7).
-- 4. private.free_access_until(): an unparseable stored value is treated as "no window" instead of
--    raising, which is what migration 20260906090001's own comment already claimed (F8). That
--    helper sits on enroll_in_program's and start_workout's critical path.
--
-- No grant, policy, RLS rule or RPC signature changes here, and P-005 still holds: nothing below is
-- `security definer`, so `public` keeps exactly the six `security definer` RPCs.

-- 1. Free-access helper: never raise on a malformed stored value -------------------------------

create or replace function private.free_access_until()
returns timestamptz
language plpgsql
stable
set search_path = ''
as $$
declare
  v_raw text;
  v_until timestamptz;
begin
  select c.value into v_raw from private.runtime_config c where c.key = 'free_access_until';
  if v_raw is null or btrim(v_raw) = '' then
    return null;
  end if;
  begin
    v_until := v_raw::timestamptz;
  exception when others then
    -- "Not parseable" means "no configured window", never an error. This helper is called from
    -- private.can_access_program_release() (enroll_in_program) and from start_workout's own inline
    -- entitlement check, so raising here would fail every enrolment and every workout start for
    -- every user, including users who hold a real entitlement grant. The sync trigger below still
    -- rejects a malformed write at the source, so this is defence in depth, not the only guard.
    return null;
  end;
  return v_until;
end $$;

-- 2. Mirror trigger: handle a renamed key and a truncate ---------------------------------------

create or replace function private.sync_free_access_state()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Statement-level TRUNCATE: every key is gone, so the mirror must be cleared too. A row-level
  -- trigger never fires for TRUNCATE, which is why the separate statement trigger below exists.
  if tg_op = 'TRUNCATE' then
    update public.free_access_state set free_access_until = null, updated_at = now() where id = true;
    return null;
  end if;

  if tg_op = 'DELETE' then
    if old.key = 'free_access_until' then
      update public.free_access_state set free_access_until = null, updated_at = now() where id = true;
    end if;
    return old;
  end if;

  if new.key = 'free_access_until' then
    update public.free_access_state
    set free_access_until = nullif(new.value, '')::timestamptz, updated_at = now()
    where id = true;
  elsif tg_op = 'UPDATE' and old.key = 'free_access_until' then
    -- The key was renamed away from `free_access_until`. The source no longer holds a window, so
    -- the mirror may not keep serving one: without this branch the client would show an active free
    -- period that private.free_access_active() no longer honours, and a caller would be told every
    -- programme is free while enroll_in_program answered ENTITLEMENT_REQUIRED.
    update public.free_access_state set free_access_until = null, updated_at = now() where id = true;
  end if;
  return new;
end $$;

create trigger trg_runtime_config_sync_free_access_truncate
  after truncate on private.runtime_config
  for each statement execute function private.sync_free_access_state();

-- 3. The streak ---------------------------------------------------------------------------------
--
-- Corrected definition (S17-D06). A day counts toward the streak only when the caller actually
-- completed a session on it. A day with no scheduled training neither counts nor breaks the run,
-- so a planned rest day still never breaks a streak (RPT-01, unchanged), but it no longer inflates
-- one either. The run ends at the most recent *scheduled* day before today with no completed
-- session on it; today is deliberately excluded from that check, so a scheduled day still pending
-- does not break the run (unchanged).
--
-- The previous definition counted every unscheduled calendar day as a streak day. Because a
-- programme's schedule stops at its last `program_days` row, every day after it was unscheduled and
-- scored, so the number grew by one per day forever once a caller stopped training: a caller who
-- finished the seeded two-day `home-start` programme and never returned read a streak of 91 after
-- 90 idle days, and the old `T-129` asserted a streak of 7 for a caller who had missed a scheduled
-- day 7 days earlier. Every launch release spans at most 26 days, so that was the steady state for
-- every caller, not an edge case.
--
-- `streak_days` is therefore the number of distinct local days the caller trained in the current
-- unbroken run: bounded by the workouts actually done, stable while the caller is inactive, and
-- zero once a scheduled day is missed.
create or replace function public.metrics_current_streak()
returns table (streak_days integer, as_of_date date, completed_today boolean)
language plpgsql
security invoker
stable
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_timezone text;
  v_today date;
  v_start date;
  v_break date;
  v_streak integer;
  v_completed_today boolean;
begin
  if v_user is null then
    raise exception using errcode = 'PT401', message = 'AUTH_REQUIRED';
  end if;

  -- `profiles.timezone` is `not null default 'Asia/Riyadh'`, so this is null only when the caller
  -- has no profiles row yet (pre-onboarding). Falling back to the column's own default keeps
  -- `as_of_date` a real date in every branch; it used to be returned as null here, which the
  -- contract's stated shape never allowed for (S17-D08).
  select p.timezone into v_timezone from public.profiles p where p.user_id = v_user;
  v_timezone := coalesce(v_timezone, 'Asia/Riyadh');
  v_today := (now() at time zone v_timezone)::date;

  v_completed_today := exists (
    select 1 from public.workout_sessions s
    where s.user_id = v_user and s.status = 'completed' and s.finished_local_date = v_today);

  -- The universe the streak is measured over: every scheduled day of every enrollment the caller
  -- has ever had (`started_on + (week_number - 1) * 7 + (day_number - 1)`, the same formula the
  -- frontend schedule uses) and every day they completed a session.
  select min(d) into v_start
  from (
    select (e.started_on + ((pd.week_number::int - 1) * 7 + (pd.day_number::int - 1)))::date as d
    from public.program_enrollments e
    join public.program_days pd on pd.program_release_id = e.program_release_id
    where e.user_id = v_user
    union all
    select s.finished_local_date as d
    from public.workout_sessions s
    where s.user_id = v_user and s.status = 'completed'
  ) all_dates;

  -- No history at all, or a schedule that has not started yet: nothing has been earned. The second
  -- case used to be truncated to today and then scored as one unscheduled day, so a caller who had
  -- never completed a workout read a streak of 1.
  if v_start is null or v_start > v_today then
    return query select 0, v_today, v_completed_today;
    return;
  end if;

  select max(g.day::date) into v_break
  from pg_catalog.generate_series(v_start::timestamp, (v_today - 1)::timestamp, interval '1 day') g(day)
  where exists (
      select 1
      from public.program_enrollments e
      join public.program_days pd on pd.program_release_id = e.program_release_id
      where e.user_id = v_user
        and (e.started_on + ((pd.week_number::int - 1) * 7 + (pd.day_number::int - 1))) = g.day::date)
    and not exists (
      select 1 from public.workout_sessions s
      where s.user_id = v_user and s.status = 'completed' and s.finished_local_date = g.day::date);

  select count(distinct s.finished_local_date)::int into v_streak
  from public.workout_sessions s
  where s.user_id = v_user
    and s.status = 'completed'
    and s.finished_local_date > coalesce(v_break, v_start - 1)
    and s.finished_local_date <= v_today;

  return query select coalesce(v_streak, 0), v_today, v_completed_today;
end $$;

revoke all on function public.metrics_current_streak() from public, anon;
grant execute on function public.metrics_current_streak() to authenticated;

-- Revoke the built-in PUBLIC EXECUTE from the redefined private functions (per-schema default
-- privileges cannot do this; every migration that creates or replaces private functions ends with
-- this sweep, S06-D06).
do $$
declare
  r record;
begin
  for r in
    select p.oid::regprocedure::text as signature
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private'
  loop
    execute format('revoke all on function %s from public, anon, authenticated', r.signature);
  end loop;
end $$;
