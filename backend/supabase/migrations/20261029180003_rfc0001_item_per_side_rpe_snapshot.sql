-- CNT3a, migration M1 part 3 of 4: RFC-0001 §D, per-side and effort on workout items, and snapshot version 3.
--
--   * `workout_items.per_side` (not null, default false) is authoritative for the prescription; the program import
--     (part 4) refuses an item whose stated `per_side` differs from its exercise's unless the item names
--     `per_side_override`, and fills an unstated one from the exercise.
--   * `workout_items.target_rpe` (1..10, null = no ceiling) is the effort ceiling ("stop at 8/10"; RFC-0001 Q-3).
--   * Backfill: every existing item takes its exercise release's `per_side` (part 2), so the 1.1.0/1.3.0 items of
--     forward-lunge, reverse-lunge, step-up, side-plank, bird-dog and dead-bug, written "per leg/side" in their
--     text, now say so in data. `target_rpe` stays null. The item guard is disabled only for that statement.
--   * The snapshot written by `private.snapshot_session_exercises()` becomes `snapshot_version` 3, a strict
--     superset of 2: `item` gains `per_side` and `target_rpe`. Versions 1 and 2 stay valid and read as
--     `per_side = false`, `target_rpe = null` (rpc-workout-runtime 1.5.0). The S06 shape check only requires
--     keys, so it is not replaced (FB1-D03). Custom sessions keep their own version-1 snapshot (RFC-0008),
--     untouched here (CNT3a-D07).
--
-- Rollback/forward fix: additive. Sessions already started keep their stored snapshots; a decoder that does not
-- know version 3 must accept it as 2 plus two keys. A wrong item flag is corrected by a new workout release.

alter table public.workout_items
  add column per_side boolean not null default false,
  add column target_rpe smallint check (target_rpe is null or target_rpe between 1 and 10);

comment on column public.workout_items.per_side is 'RFC-0001 §D: the target is done on each side; authoritative for the prescription.';
comment on column public.workout_items.target_rpe is 'RFC-0001 §D: effort ceiling on a 1-10 RPE scale; null = none.';

alter table public.workout_items disable trigger trg_workout_items_guard;
update public.workout_items i
set per_side = true
from public.exercise_releases er
where er.id = i.exercise_release_id and er.per_side;
alter table public.workout_items enable trigger trg_workout_items_guard;

-- The 20261021210001 (FB1) body; only the version number and the two item keys change.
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
           i.target_kind, i.target_min, i.target_max, i.sets, i.rest_seconds, i.tempo, i.per_side, i.target_rpe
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
        'snapshot_version', 3,
        'block', jsonb_build_object(
          'sort_order', r.block_sort_order, 'kind', r.block_kind, 'rounds', r.rounds,
          'rest_between_rounds_seconds', r.rest_between_rounds_seconds),
        'item', jsonb_build_object(
          'sort_order', r.item_sort_order, 'target_kind', r.target_kind, 'target_min', v_min,
          'target_max', v_max, 'sets', r.sets, 'rest_seconds', r.rest_seconds, 'tempo', r.tempo,
          'per_side', r.per_side, 'target_rpe', r.target_rpe))
      || case when v_adjustment is null then '{}'::jsonb else jsonb_build_object('adjustment', v_adjustment) end);
  end loop;
end $$;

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
