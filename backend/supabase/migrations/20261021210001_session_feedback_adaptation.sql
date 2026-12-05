-- FB1: post-session feedback and difficulty adaptation (RFC-0004, accepted as D-035 with the recommended
-- answers Q-1..Q-9).
--
-- Forward-only; no applied migration is edited. In RFC-0004 §I.1 order:
--   1. Enums `session_feel`, `session_quit_reason`, `adjustment_source`.
--   2. `public.session_feedback`: one owner-scoped row per finished session, written directly through the
--      Data API (column grants, RLS, trigger validation; the S04-D07 `user_consents` pattern). P-005 is
--      unchanged by this half.
--   3. `private.prescription_adjustment_rules` with rule version 1 **unapproved** (the coach signs it off
--      before any environment other than development may use it; seed.sql approves it for development
--      only), `private.adjustment_rule_usable()` and `private.adjusted_target()`.
--   4. `public.program_enrollment_adjustments`: the append-only level history, select-own only.
--   5. `public.adjust_program_difficulty()`, the eighth `security definer` RPC (P-005 = eight; FW1's
--      `start_free_workout` was the seventh).
--   6. `private.snapshot_session_exercises()` gains the adjustment argument and writes snapshot version 2;
--      `public.start_workout` is redefined from the FW1 body with only the step-9 change (§C.4). A free
--      session (`start_free_workout`) has no enrolment and therefore no level: it keeps calling the
--      three-argument helper, which snapshots at level 0 (FB1-D02). The S06 snapshot check
--      (`prescription ? 'snapshot_version' and ? 'block' and ? 'item'`) only requires keys and already
--      accepts `adjustment`, so it is not replaced (FB1-D03).
--   7. The `private` revoke sweep (S06-D06).
--
-- Rollback/forward fix (RFC-0004 §I.1): clearing `approved_by` outside development stops new adjustments
-- (ADJUSTMENT_UNAVAILABLE) and new scaled starts (start_workout snapshots level 0 while the row's rule
-- version is not usable, FB1-D05); sessions already started keep their snapshots. Dropping the tables needs
-- a corrective migration and a data-access major version.

-- 1. Enums -------------------------------------------------------------------------------------------------
create type public.session_feel as enum ('too_easy', 'just_right', 'too_hard');
create type public.session_quit_reason as enum ('just_looking', 'too_hard', 'dont_know_how', 'no_time', 'other');
create type public.adjustment_source as enum ('user_choice', 'undo', 'suggestion');

-- 2. Session feedback --------------------------------------------------------------------------------------
create table public.session_feedback (
  session_id uuid primary key references public.workout_sessions (id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  feel public.session_feel,
  quit_reason public.session_quit_reason,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint session_feedback_answer_ck check (feel is not null or quit_reason is not null)
);
create index session_feedback_user_idx on public.session_feedback (user_id, created_at desc);

-- Runs as the writing user, like private.validate_consent(): no private helper call, so no USAGE on
-- private is needed, and the session lookup goes through workout_sessions' select-own RLS. Every refusal is
-- FEEDBACK_INVALID (PT422) with `details.field`.
create or replace function private.validate_session_feedback()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_owner uuid;
  v_status public.session_status;
begin
  if tg_op = 'UPDATE' and new.session_id is distinct from old.session_id then
    raise exception using errcode = 'PT422', message = 'FEEDBACK_INVALID', detail = '{"field": "session_id"}';
  end if;
  if tg_op = 'UPDATE' and new.user_id is distinct from old.user_id then
    raise exception using errcode = 'PT422', message = 'FEEDBACK_INVALID', detail = '{"field": "user_id"}';
  end if;

  select s.user_id, s.status into v_owner, v_status from public.workout_sessions s where s.id = new.session_id;
  if not found or (auth.uid() is not null and v_owner <> auth.uid()) then
    raise exception using errcode = 'PT422', message = 'FEEDBACK_INVALID', detail = '{"field": "session_id"}';
  end if;
  if new.user_id is distinct from v_owner then
    raise exception using errcode = 'PT422', message = 'FEEDBACK_INVALID', detail = '{"field": "user_id"}';
  end if;
  if v_status = 'active' then
    raise exception using errcode = 'PT422', message = 'FEEDBACK_INVALID', detail = '{"field": "session_id"}';
  end if;
  if new.feel is not null and v_status <> 'completed' then
    raise exception using errcode = 'PT422', message = 'FEEDBACK_INVALID', detail = '{"field": "feel"}';
  end if;
  return new;
end $$;

create trigger trg_session_feedback_validate
  before insert or update on public.session_feedback
  for each row execute function private.validate_session_feedback();
-- Only a changed answer moves updated_at, so an identical upsert replay changes nothing a reader can see
-- (§B.4, FB1-D08).
create trigger trg_session_feedback_updated_at
  before update on public.session_feedback
  for each row
  when (old.feel is distinct from new.feel or old.quit_reason is distinct from new.quit_reason)
  execute function private.set_updated_at();

alter table public.session_feedback enable row level security;
revoke all on table public.session_feedback from public, anon, authenticated;
grant select on table public.session_feedback to authenticated;
-- session_id is in the update list because PostgREST's merge upsert sets the conflict key too (§B.3); the
-- trigger refuses a changed key. No delete grant: rows leave only by cascade.
grant insert (session_id, feel, quit_reason) on table public.session_feedback to authenticated;
grant update (session_id, feel, quit_reason) on table public.session_feedback to authenticated;

create policy session_feedback_select_own on public.session_feedback
  for select to authenticated using (user_id = (select auth.uid()));
create policy session_feedback_insert_own on public.session_feedback
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy session_feedback_update_own on public.session_feedback
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- 3. Scaling rules -------------------------------------------------------------------------------------------
create table private.prescription_adjustment_rules (
  rule_version smallint not null check (rule_version >= 1),
  level smallint not null check (level between -2 and 2),
  reps_factor_permille integer not null check (reps_factor_permille between 1 and 5000),
  duration_factor_permille integer not null check (duration_factor_permille between 1 and 5000),
  approved_by text check (approved_by is null or char_length(approved_by) between 1 and 200), -- null = not approved
  approved_at timestamptz,
  primary key (rule_version, level),
  check ((approved_by is null) = (approved_at is null))
);
alter table private.prescription_adjustment_rules enable row level security;
revoke all on table private.prescription_adjustment_rules from public, anon, authenticated;

-- Rule version 1, RFC-0004 §C.5 (Q-2: the conservative table), shipped unapproved.
insert into private.prescription_adjustment_rules (rule_version, level, reps_factor_permille, duration_factor_permille) values
  (1, -2, 600, 600),
  (1, -1, 800, 800),
  (1, 0, 1000, 1000),
  (1, 1, 1200, 1100),
  (1, 2, 1400, 1200);

-- A rule version is usable when all five levels exist and are approved, or in development.
create or replace function private.adjustment_rule_usable(p_rule_version smallint)
returns boolean
language sql
stable
set search_path = ''
as $$
  select count(*) = 5
     and (private.environment() = 'development' or bool_and(r.approved_by is not null and r.approved_at is not null))
  from private.prescription_adjustment_rules r
  where r.rule_version = p_rule_version;
$$;

-- The deterministic scaling rule (RFC-0004 §C.5; vectors in contracts/backend/prescription-adjustment-vectors.v1.json):
--   warmup/cooldown blocks and distance targets are unchanged;
--   scaled = round_half_up(base × factor / 1000) in whole units;
--   reps:      clamp(scaled, least(base, 3),  greatest(base, 50));
--   durations: clamp(scaled, least(base, 10), greatest(base, least(base + 15, 60))).
-- A published value already above a cap is never lowered by a harder level (FB1-D04).
create or replace function private.adjusted_target(
  p_rule_version smallint,
  p_level smallint,
  p_block_kind public.block_kind,
  p_target_kind public.target_kind,
  p_value numeric)
returns numeric
language plpgsql
stable
set search_path = ''
as $$
declare
  v_rule private.prescription_adjustment_rules%rowtype;
  v_scaled numeric;
begin
  if p_value is null or p_level = 0
     or p_block_kind not in ('straight', 'circuit') or p_target_kind not in ('reps', 'duration') then
    return p_value;
  end if;
  select * into v_rule from private.prescription_adjustment_rules r where r.rule_version = p_rule_version and r.level = p_level;
  if not found then
    raise exception using errcode = 'PT412', message = 'ADJUSTMENT_UNAVAILABLE',
      detail = jsonb_build_object('precondition', 'rule_version', 'rule_version', p_rule_version, 'level', p_level)::text;
  end if;
  if p_target_kind = 'reps' then
    v_scaled := round(p_value * v_rule.reps_factor_permille / 1000.0);
    return least(greatest(v_scaled, least(p_value, 3)), greatest(p_value, 50))::numeric(8, 2);
  end if;
  v_scaled := round(p_value * v_rule.duration_factor_permille / 1000.0);
  return least(greatest(v_scaled, least(p_value, 10)), greatest(p_value, least(p_value + 15, 60)))::numeric(8, 2);
end $$;

-- 4. Adjustment history ----------------------------------------------------------------------------------------
-- RFC-0004 §C.2. The RFC's separate (enrollment_id, sequence_number desc) index is not created: the unique
-- key below is the same btree, scanned backwards for "the latest row" (FB1-D06).
create table public.program_enrollment_adjustments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  enrollment_id uuid not null references public.program_enrollments (id) on delete cascade,
  client_adjustment_id uuid not null,
  sequence_number integer not null check (sequence_number >= 1),
  level smallint not null check (level between -2 and 2),
  previous_level smallint not null check (previous_level between -2 and 2),
  source public.adjustment_source not null,
  rule_version smallint not null,
  created_at timestamptz not null default now(),
  constraint program_enrollment_adjustments_client_key unique (user_id, client_adjustment_id),
  constraint program_enrollment_adjustments_sequence_key unique (enrollment_id, sequence_number),
  constraint program_enrollment_adjustments_change_ck check (level <> previous_level)
);

alter table public.program_enrollment_adjustments enable row level security;
revoke all on table public.program_enrollment_adjustments from public, anon, authenticated;
grant select on table public.program_enrollment_adjustments to authenticated;
create policy program_enrollment_adjustments_select_own on public.program_enrollment_adjustments
  for select to authenticated using (user_id = (select auth.uid()));

-- 5. adjust_program_difficulty ------------------------------------------------------------------------------
-- Ordered behaviour: RFC-0004 §C.3 steps 1-7 (contracts/backend/rpc-workout-runtime.v1.md 1.2.0). The
-- enrolment row is locked before the current level is read (FB1-D07), so two devices serialise on it and
-- the sequence number never races.
create or replace function private.adjustment_json(p_row public.program_enrollment_adjustments, p_created boolean)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select jsonb_build_object(
    'adjustment_id', p_row.id,
    'client_adjustment_id', p_row.client_adjustment_id,
    'enrollment_id', p_row.enrollment_id,
    'sequence_number', p_row.sequence_number,
    'level', p_row.level,
    'previous_level', p_row.previous_level,
    'source', p_row.source,
    'rule_version', p_row.rule_version,
    'created_at', p_row.created_at,
    'created', p_created);
$$;

create or replace function public.adjust_program_difficulty(
  p_client_adjustment_id uuid,
  p_enrollment_id uuid,
  p_level smallint,
  p_source public.adjustment_source default 'user_choice')
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_row public.program_enrollment_adjustments%rowtype;
  v_enr public.program_enrollments%rowtype;
  v_current smallint;
  v_sequence integer;
  v_rule smallint;
begin
  -- 1. Caller and arguments.
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_adjustment_id is null or p_enrollment_id is null or p_level is null or p_source is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'required_parameters'));
  end if;

  -- 2. Idempotent replay on (user_id, client_adjustment_id).
  select * into v_row from public.program_enrollment_adjustments a
  where a.user_id = v_user and a.client_adjustment_id = p_client_adjustment_id;
  if found then
    if v_row.enrollment_id <> p_enrollment_id or v_row.level <> p_level then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_row.id));
    end if;
    return private.adjustment_json(v_row, false);
  end if;

  -- 3. The caller's active enrolment, locked.
  select * into v_enr from public.program_enrollments e where e.id = p_enrollment_id and e.user_id = v_user for update;
  if not found then
    perform private.api_error('ENROLLMENT_NOT_FOUND', 'PT404', jsonb_build_object('enrollment_id', p_enrollment_id));
  end if;
  if v_enr.status <> 'active' then
    perform private.api_error('ENROLLMENT_NOT_ACTIVE', 'PT409', jsonb_build_object('enrollment_id', v_enr.id, 'status', v_enr.status));
  end if;

  -- 4. Range and change, against the current level (the highest sequence number; none = 0).
  select a.level, a.sequence_number into v_current, v_sequence
  from public.program_enrollment_adjustments a
  where a.enrollment_id = v_enr.id
  order by a.sequence_number desc
  limit 1;
  v_current := coalesce(v_current, 0);
  v_sequence := coalesce(v_sequence, 0);
  if p_level not between -2 and 2 then
    perform private.api_error('ADJUSTMENT_INVALID', 'PT422', jsonb_build_object('rule', 'out_of_range'));
  end if;
  if p_level = v_current then
    perform private.api_error('ADJUSTMENT_INVALID', 'PT422', jsonb_build_object('rule', 'no_change'));
  end if;

  -- 5. The newest usable rule version; none fails closed outside development.
  select max(r.rule_version) into v_rule
  from (select distinct rule_version from private.prescription_adjustment_rules) r
  where private.adjustment_rule_usable(r.rule_version);
  if v_rule is null then
    perform private.api_error('ADJUSTMENT_UNAVAILABLE', 'PT412', jsonb_build_object('precondition', 'rule_approved'));
  end if;

  -- 6. At most 10 adjustments per enrolment in 24 hours (bounds the rows; not a product rule).
  if (select count(*) from public.program_enrollment_adjustments a
      where a.enrollment_id = v_enr.id and a.created_at > now() - interval '24 hours') >= 10 then
    perform private.api_error('ADJUSTMENT_INVALID', 'PT422', jsonb_build_object('rule', 'rate_limit'));
  end if;

  -- 7. Append the row.
  begin
    insert into public.program_enrollment_adjustments (
      user_id, enrollment_id, client_adjustment_id, sequence_number, level, previous_level, source, rule_version)
    values (v_user, v_enr.id, p_client_adjustment_id, v_sequence + 1, p_level, v_current, p_source, v_rule)
    returning * into v_row;
  exception when unique_violation then
    -- The same client id raced on another enrolment (the enrolment lock serialises everything else).
    select * into v_row from public.program_enrollment_adjustments a
    where a.user_id = v_user and a.client_adjustment_id = p_client_adjustment_id;
    if not found or v_row.enrollment_id <> p_enrollment_id or v_row.level <> p_level then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_row.id));
    end if;
    return private.adjustment_json(v_row, false);
  end;
  return private.adjustment_json(v_row, true);
end $$;

revoke all on function public.adjust_program_difficulty(uuid, uuid, smallint, public.adjustment_source) from public, anon;
grant execute on function public.adjust_program_difficulty(uuid, uuid, smallint, public.adjustment_source) to authenticated;

-- 6. The snapshot and start_workout step 9 ------------------------------------------------------------------
-- Snapshot version 2 (RFC-0004 §C.4; RFC-0001's later implementation takes 3 as a strict superset). `item`
-- carries the effective targets; `adjustment` is absent at level 0, so a level-0 row equals version 1 apart
-- from the version number. At a non-zero level every row carries it: scaled rows with the published base
-- values, exempt rows with `applied: false` and `exempt` (`warmup`, `cooldown` or `kind`).
create or replace function private.snapshot_session_exercises(p_session uuid, p_workout_release uuid, p_map jsonb, p_adjustment_id uuid)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_sort integer := 0;
  v_adj public.program_enrollment_adjustments%rowtype;
  v_level smallint := 0;
  v_exempt text;
  v_min numeric;
  v_max numeric;
  v_adjustment jsonb;
  r record;
begin
  if p_adjustment_id is not null then
    select * into v_adj from public.program_enrollment_adjustments a where a.id = p_adjustment_id;
    v_level := coalesce(v_adj.level, 0);
  end if;

  for r in
    select b.sort_order as block_sort_order, b.block_kind, b.rounds, b.rest_between_rounds_seconds,
           i.id as item_id, i.sort_order as item_sort_order, i.exercise_release_id,
           i.target_kind, i.target_min, i.target_max, i.sets, i.rest_seconds, i.tempo
    from public.workout_blocks b
    join public.workout_items i on i.workout_block_id = b.id
    where b.workout_release_id = p_workout_release
    order by b.sort_order, i.sort_order
  loop
    v_sort := v_sort + 1;
    v_min := r.target_min;
    v_max := r.target_max;
    v_adjustment := null;
    if v_level <> 0 then
      v_exempt := case
        when r.block_kind in ('warmup', 'cooldown') then r.block_kind::text
        when r.target_kind not in ('reps', 'duration') then 'kind'
        else null end;
      if v_exempt is null then
        v_min := private.adjusted_target(v_adj.rule_version, v_level, r.block_kind, r.target_kind, r.target_min);
        v_max := private.adjusted_target(v_adj.rule_version, v_level, r.block_kind, r.target_kind, r.target_max);
        if v_max is not null then
          v_max := greatest(v_max, v_min);
        end if;
        v_adjustment := jsonb_build_object(
          'level', v_level, 'rule_version', v_adj.rule_version, 'adjustment_id', v_adj.id, 'applied', true,
          'base_target_min', r.target_min, 'base_target_max', r.target_max);
      else
        v_adjustment := jsonb_build_object(
          'level', v_level, 'rule_version', v_adj.rule_version, 'adjustment_id', v_adj.id, 'applied', false,
          'exempt', v_exempt);
      end if;
    end if;

    insert into public.session_exercises (
      session_id, sort_order, workout_item_id, prescribed_exercise_release_id, exercise_release_id, substitution_reason, prescription)
    values (
      p_session,
      v_sort,
      r.item_id,
      r.exercise_release_id,
      coalesce((p_map -> r.item_id::text ->> 'release')::uuid, r.exercise_release_id),
      case when p_map ? r.item_id::text then p_map -> r.item_id::text ->> 'reason' else null end,
      jsonb_build_object(
        'snapshot_version', 2,
        'block', jsonb_build_object(
          'sort_order', r.block_sort_order, 'kind', r.block_kind, 'rounds', r.rounds,
          'rest_between_rounds_seconds', r.rest_between_rounds_seconds),
        'item', jsonb_build_object(
          'sort_order', r.item_sort_order, 'target_kind', r.target_kind, 'target_min', v_min,
          'target_max', v_max, 'sets', r.sets, 'rest_seconds', r.rest_seconds, 'tempo', r.tempo))
      || case when v_adjustment is null then '{}'::jsonb else jsonb_build_object('adjustment', v_adjustment) end);
  end loop;
end $$;

-- The FW1 signature, kept for start_free_workout: a free session has no enrolment, hence level 0 (FB1-D02).
create or replace function private.snapshot_session_exercises(p_session uuid, p_workout_release uuid, p_map jsonb)
returns void
language plpgsql
set search_path = ''
as $$
begin
  perform private.snapshot_session_exercises(p_session, p_workout_release, p_map, null::uuid);
end $$;

-- start_workout: the 20261021180001 (FW1) body; only step 9 changes. It reads the enrolment's level
-- effective at p_started_at (the highest sequence number created at or before it), so an offline start
-- replayed later is deterministic, and scales only while that row's rule version is usable (FB1-D05).
-- Idempotent replays return at step 2 and never re-scale.
create or replace function public.start_workout(
  p_client_session_id uuid,
  p_enrollment_id uuid,
  p_program_day_id uuid,
  p_started_at timestamptz,
  p_substitutions jsonb default '[]'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_sess public.workout_sessions%rowtype;
  v_active public.workout_sessions%rowtype;
  v_enr public.program_enrollments%rowtype;
  v_day public.program_days%rowtype;
  v_release public.program_releases%rowtype;
  v_adj public.program_enrollment_adjustments%rowtype;
  v_adjustment_id uuid;
  v_map jsonb;
  v_key text;
begin
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_session_id is null or p_enrollment_id is null or p_program_day_id is null or p_started_at is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'required_parameters'));
  end if;

  select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
  if found then
    -- FW1: `is distinct from`, because a free session's enrolment and day are null and `<>` would
    -- answer null, returning a free session as if it were this programme's (RFC-0003 §2.2, T-162).
    if v_sess.enrollment_id is distinct from p_enrollment_id or v_sess.program_day_id is distinct from p_program_day_id then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_sess.id));
    end if;
    return private.session_json(v_sess, false);
  end if;

  select * into v_enr from public.program_enrollments e where e.id = p_enrollment_id and e.user_id = v_user;
  if not found then
    perform private.api_error('ENROLLMENT_NOT_FOUND', 'PT404', jsonb_build_object('enrollment_id', p_enrollment_id));
  end if;
  if v_enr.status <> 'active' then
    perform private.api_error('ENROLLMENT_NOT_ACTIVE', 'PT409', jsonb_build_object('enrollment_id', v_enr.id, 'status', v_enr.status));
  end if;

  select * into v_day from public.program_days d where d.id = p_program_day_id and d.program_release_id = v_enr.program_release_id;
  if not found then
    perform private.api_error('PROGRAM_DAY_NOT_FOUND', 'PT404', jsonb_build_object('program_day_id', p_program_day_id));
  end if;

  -- Access re-check on the pinned release (S14-D06): a retired release keeps serving the enrollment
  -- that pinned it; a draft cannot be enrolled, so RELEASE_NOT_AVAILABLE stays as a defensive guard.
  select * into v_release from public.program_releases pr where pr.id = v_enr.program_release_id;
  if not found or v_release.status not in ('published', 'retired') then
    perform private.api_error('RELEASE_NOT_AVAILABLE', 'PT404', jsonb_build_object('program_release_id', v_enr.program_release_id));
  end if;
  if exists (
      select 1 from public.program_release_entitlements pre
      where pre.program_release_id = v_enr.program_release_id
        and not private.has_effective_entitlement(v_user, pre.entitlement_id))
     and not private.free_access_active() then
    select d.key into v_key
    from public.program_release_entitlements pre
    join public.entitlement_definitions d on d.id = pre.entitlement_id
    where pre.program_release_id = v_enr.program_release_id;
    perform private.api_error('ENTITLEMENT_REQUIRED', 'PT403',
      jsonb_build_object('program_release_id', v_enr.program_release_id, 'entitlement_key', v_key));
  end if;

  select * into v_active from public.workout_sessions s where s.user_id = v_user and s.status = 'active';
  if found then
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_active.id, 'client_session_id', v_active.client_session_id));
  end if;

  if p_started_at < now() - interval '14 days' or p_started_at > now() + interval '5 minutes' then
    perform private.api_error('TIMESTAMP_OUT_OF_RANGE', 'PT422', jsonb_build_object('field', 'started_at'));
  end if;

  v_map := private.substitution_map(p_substitutions, v_day.workout_release_id);

  begin
    insert into public.workout_sessions (user_id, client_session_id, enrollment_id, program_day_id, workout_release_id, status, started_at)
    values (v_user, p_client_session_id, v_enr.id, v_day.id, v_day.workout_release_id, 'active', p_started_at)
    returning * into v_sess;
  exception when unique_violation then
    select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
    if found then
      if v_sess.enrollment_id is distinct from p_enrollment_id or v_sess.program_day_id is distinct from p_program_day_id then
        perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_sess.id));
      end if;
      return private.session_json(v_sess, false);
    end if;
    select * into v_active from public.workout_sessions s where s.user_id = v_user and s.status = 'active';
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_active.id, 'client_session_id', v_active.client_session_id));
  end;

  -- FB1 step 9: the level effective at p_started_at (RFC-0004 §C.4).
  select * into v_adj
  from public.program_enrollment_adjustments a
  where a.enrollment_id = v_enr.id and a.created_at <= p_started_at
  order by a.sequence_number desc
  limit 1;
  if found and v_adj.level <> 0 and private.adjustment_rule_usable(v_adj.rule_version) then
    v_adjustment_id := v_adj.id;
  end if;

  perform private.snapshot_session_exercises(v_sess.id, v_day.workout_release_id, v_map, v_adjustment_id);

  return private.session_json(v_sess, true);
end $$;

revoke all on function public.start_workout(uuid, uuid, uuid, timestamptz, jsonb) from public, anon;
grant execute on function public.start_workout(uuid, uuid, uuid, timestamptz, jsonb) to authenticated;

-- 7. Revoke the built-in PUBLIC EXECUTE from the new private functions (S06-D06).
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
