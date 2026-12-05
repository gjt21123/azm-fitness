-- BEP2 M2 (RFC-0010 §C.2, §C.4, §J; D-057): the `partial` shape, the resume link and the progress helper.
--
-- Forward-only; no applied migration is edited.
--   1. The anonymous status check of 20260902190008_execution.sql (`workout_sessions_check1`) is replaced by the named
--      `workout_sessions_status_shape_ck`. The `active`, `completed` and `abandoned` shapes are unchanged; `partial`
--      carries `finished_at`, `finished_local_date` and `active_duration_seconds` like `completed` (§C.2). Every
--      existing row satisfies it (no row is `partial` yet), so it is added `not valid` and then validated.
--   2. `resumes_session_id` (self reference, `on delete set null`) and `resume_from_sort_order`, the pair check and
--      the unique index that allows one resumption per partial session (§C.4). The unique index also covers the new
--      foreign key.
--   3. private.session_progress(): `{done, total, percent}` of one session (§C.4), used by abandon_workout (M3) and
--      resume_workout (M4). History computes the same rule on the client (data-access embed).
--
-- Rollback/forward fix: restoring the old check needs every `partial` row converted first (RFC-0010 §J: a forward fix
-- `partial` -> `abandoned` nulls the local date and active time, losing counted days; it needs the owner's word).
-- The two columns are additive; dropping them loses only resume links. Seed/fixture impact: none.

-- 1. The status shape ---------------------------------------------------------------------------------------------------
alter table public.workout_sessions drop constraint workout_sessions_check1;
alter table public.workout_sessions add constraint workout_sessions_status_shape_ck check (
  (status = 'active' and finished_at is null and finished_local_date is null and active_duration_seconds is null)
  or (status = 'completed' and finished_at is not null and finished_local_date is not null and active_duration_seconds is not null)
  or (status = 'partial' and finished_at is not null and finished_local_date is not null and active_duration_seconds is not null)
  or (status = 'abandoned' and finished_at is not null and finished_local_date is null and active_duration_seconds is null)
) not valid;
alter table public.workout_sessions validate constraint workout_sessions_status_shape_ck;

-- 2. The resume link -----------------------------------------------------------------------------------------------------
alter table public.workout_sessions
  add column resumes_session_id uuid references public.workout_sessions (id) on delete set null,
  add column resume_from_sort_order smallint
    constraint workout_sessions_resume_from_sort_order_ck check (resume_from_sort_order is null or resume_from_sort_order >= 1),
  -- A link always carries its offset; the offset survives a `set null` of the link (a whole-user delete).
  add constraint workout_sessions_resume_pair_ck check (resumes_session_id is null or resume_from_sort_order is not null);

create unique index workout_sessions_resumes_uidx on public.workout_sessions (resumes_session_id)
  where resumes_session_id is not null;

comment on column public.workout_sessions.resumes_session_id is
  'RFC-0010 §C.4: the partial session this session resumes (one resumption per partial session). Written only by '
  'public.resume_workout().';
comment on column public.workout_sessions.resume_from_sort_order is
  'RFC-0010 §C.4: the snapshot position the resumption starts at (the source''s done + 1); earlier positions count '
  'as done in private.session_progress().';

-- 3. Progress of a session -----------------------------------------------------------------------------------------------
-- total = the session's snapshot rows; offset = resume_from_sort_order - 1 (0 for a first run); done = offset + the
-- leading positions from offset + 1 that hold at least one set log (completed or skipped), in sort order; the first
-- position with no log is the exercise the user was on and restarts. percent = round(100 * done / total), 0..100,
-- 0 when total is 0. Positions are ranks over `sort_order`, which a snapshot numbers 1..n.
create or replace function private.session_progress(p_session_id uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  with sess as (
    select coalesce(ws.resume_from_sort_order, 1) - 1 as off
    from public.workout_sessions ws where ws.id = p_session_id
  ),
  pos as (
    select row_number() over (order by e.sort_order, e.id) as p,
           exists (select 1 from public.set_logs l where l.session_exercise_id = e.id) as logged
    from public.session_exercises e where e.session_id = p_session_id
  ),
  agg as (
    select (select count(*)::int from pos) as total,
           (select min(pos.p)::int from pos, sess where pos.p > sess.off and not pos.logged) as first_gap,
           coalesce((select sess.off from sess), 0)::int as off
  ),
  done as (
    select total, least(greatest(coalesce(first_gap - 1, total), off), total) as done from agg
  )
  select jsonb_build_object(
    'done', done.done,
    'total', done.total,
    'percent', case when done.total = 0 then 0
                    else greatest(0, least(100, round(100.0 * done.done / done.total)))::int end)
  from done;
$$;

comment on function private.session_progress(uuid) is
  'RFC-0010 §C.4: {done, total, percent} of one session; the vector table of PRG1''s unit test uses the same rule.';

revoke all on function private.session_progress(uuid) from public, anon, authenticated;
