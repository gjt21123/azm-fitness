-- BEP1 M2 (RFC-0007 §C.2, P-13; accepted as D-049): the first day of the user's week.
--
--   1. `profiles.week_starts_on smallint not null default 1` (ISO day: 1 = Monday ... 7 = Sunday), with a
--      check, readable and writable by the owner through the existing profile upsert (column grants).
--   2. `public.metrics_weekly_goal` recreated with `create or replace view`: the same columns in the same
--      order (metrics 1.2.0); only `week_start` changes, to the latest day on or before today whose ISO
--      weekday is `week_starts_on`. With the default 1 it equals 20260906090002's
--      `date_trunc('week', local_today)`, so existing users see the same numbers (Q-9).
--
-- Rollback/forward fix: setting every `week_starts_on` back to 1 restores metrics 1.1.0's numbers with no
-- schema change; the column is never dropped once clients write it. Seed/fixture impact: none.

-- 1. Column and grants ------------------------------------------------------------------------------------
alter table public.profiles
  add column week_starts_on smallint not null default 1
    constraint profiles_week_starts_on_ck check (week_starts_on between 1 and 7);

grant insert (week_starts_on), update (week_starts_on) on table public.profiles to authenticated;

-- 2. Weekly goal from the user's first day -----------------------------------------------------------------
create or replace view public.metrics_weekly_goal
  with (security_invoker = true) as
with me as (
  select user_id, timezone, training_days_per_week, week_starts_on
  from public.profiles
  where user_id = (select auth.uid())
),
today as (
  select user_id, training_days_per_week, week_starts_on, ((now() at time zone timezone)::date) as local_today
  from me
),
week as (
  select user_id, training_days_per_week, local_today,
    (local_today - ((extract(isodow from local_today)::int - week_starts_on + 7) % 7))::date as week_start
  from today
)
select
  week.user_id,
  week.training_days_per_week as weekly_goal_target,
  week.week_start,
  (week.week_start + 6) as week_end,
  (
    select count(distinct s.finished_local_date)
    from public.workout_sessions s
    where s.user_id = week.user_id
      and s.status = 'completed'
      and s.finished_local_date >= week.week_start
      and s.finished_local_date <= week.week_start + 6
  )::bigint as completed_days_this_week
from week;

revoke all on table public.metrics_weekly_goal from public, anon, authenticated;
grant select on table public.metrics_weekly_goal to authenticated;
