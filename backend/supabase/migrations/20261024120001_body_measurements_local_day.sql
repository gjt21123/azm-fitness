-- BEP1 M1 (RFC-0007 §C.1, P-01; accepted as D-049): one body_measurements row per user and local day.
--
--   1. `local_date date`, backfilled from `measured_at` in the owner's profile timezone (expected to touch
--      zero rows: no client has written this table).
--   2. A duplicate guard that raises instead of deleting: if a user already holds two rows on one local
--      day, the operator merges them by hand as a recorded forward fix (which value is right is the user's
--      data). The guard is a private function so pgTAP T-228 runs the same code.
--   3. `local_date` not null and the unique index `(user_id, local_date)`, the arbiter of the PostgREST
--      upsert `on_conflict=user_id,local_date` (data-access 1.5.0).
--   4. `private.set_body_measurement_local_date()`, a `security invoker` before insert/update trigger: it
--      derives `local_date` (the same day rule as `finished_local_date` and the streak, TM-27) and bounds
--      `measured_at` (not more than 10 minutes after now(), not before 2000-01-01). `local_date` is not
--      in the insert or update column grants, so a client value answers 42501.
--   5. The private revoke sweep (S06-D06).
--
-- Rollback/forward fix: if the unique key causes a problem, a corrective migration drops
-- `body_measurements_user_local_date_uidx` (the column can stay). Never drop rows to fix a duplicate; this
-- migration refuses instead. Reverting the trigger means clients would have to send the day, so the same
-- corrective migration drops `not null`. Seed/fixture impact: none.

-- 1. Column and backfill -----------------------------------------------------------------------------------
alter table public.body_measurements add column local_date date;

update public.body_measurements b
   set local_date = (b.measured_at at time zone coalesce(
         (select p.timezone from public.profiles p where p.user_id = b.user_id), 'Asia/Riyadh'))::date;

-- 2. Duplicate guard -----------------------------------------------------------------------------------------
create or replace function private.assert_one_body_measurement_per_day()
returns void
language plpgsql
set search_path = ''
as $$
begin
  if exists (
    select 1 from public.body_measurements b
    group by b.user_id, b.local_date
    having count(*) > 1) then
    raise exception 'BEP1: duplicate body_measurements per local day; merge before applying';
  end if;
end $$;

select private.assert_one_body_measurement_per_day();

-- 3. Not null and the day key --------------------------------------------------------------------------------
alter table public.body_measurements alter column local_date set not null;
create unique index body_measurements_user_local_date_uidx
  on public.body_measurements (user_id, local_date);

-- 4. Derived day and measured_at bounds ----------------------------------------------------------------------
-- Security invoker: the caller reads only their own profile (select-own RLS); a row for another user is
-- refused by the insert/update policies anyway. The error is raised inline with private.api_error()'s
-- exact shape, because a client role has no USAGE on `private` and so cannot call that helper by name.
-- It also fires on a change of user_id or local_date, so even a trusted role cannot store a day that
-- disagrees with measured_at.
create or replace function private.set_body_measurement_local_date()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_timezone text;
begin
  if new.measured_at > now() + interval '10 minutes' or new.measured_at < '2000-01-01T00:00:00Z'::timestamptz then
    raise exception using errcode = 'PT422', message = 'INVALID_ARGUMENT',
      detail = jsonb_build_object('field', 'measured_at')::text;
  end if;
  select p.timezone into v_timezone from public.profiles p where p.user_id = new.user_id;
  new.local_date := (new.measured_at at time zone coalesce(v_timezone, 'Asia/Riyadh'))::date;
  return new;
end $$;

create trigger trg_body_measurements_local_date
  before insert or update of measured_at, user_id, local_date on public.body_measurements
  for each row execute function private.set_body_measurement_local_date();

-- The column grants of 20260902190004 are unchanged: `local_date` is in neither list, so it is read-only
-- for `authenticated` (select is table-wide).

-- 5. Revoke the built-in PUBLIC EXECUTE from the new private functions (S06-D06).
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
