-- SEC2: the substitution `reason` becomes a closed set (S19-F21).
--
-- Forward-only; 20261021180001 (which moved the rules into private.substitution_map()) and its lint
-- forward-fix 20261021180002 are applied on development and are not edited. Until now the helper accepted
-- any `reason` of up to 200 characters, although the client only ever sends `user_choice`
-- (frontend `previewSubstitutionReason`, rpc-workout-runtime 1.2.1 "reason defaults to user_choice"). A
-- modified client could therefore store free text in `session_exercises.substitution_reason`, the one
-- server field where health text ("knee", "back pain") could land.
--
-- Change: after the existing default (a missing or blank `reason` is `user_choice`), any value outside the
-- closed set is refused with the existing `SUBSTITUTION_INVALID` (`PT422`) and `reason: malformed` at its
-- index, the same answer as any other malformed entry; the session is not created. The closed set is
-- exactly the values the client sends: `user_choice`. No new error code, SQLSTATE, status or detail value,
-- so no client change (rpc-workout-runtime 1.2.2, wording only).
--
-- Scope: both start RPCs (`start_workout`, `start_free_workout`) call this one helper, so both are covered.
-- A replay of a session the server already holds returns at the start RPC's idempotency step, before this
-- helper, so a session stored earlier with a free-text reason still replays unchanged. Existing rows are not
-- rewritten (development holds no user data; the column check, <= 200 characters, is unchanged).
--
-- Body: 20261021180001's text with one added condition; `volatile`, as 20261021180002 left it.
--
-- Rollback/forward fix: a corrective migration restoring 20261021180001's body (the `char_length(v_reason) >
-- 200` condition alone), or widening the array below when the product adds a reason the client sends.

create or replace function private.substitution_map(p_substitutions jsonb, p_workout_release uuid)
returns jsonb
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_subs jsonb := coalesce(p_substitutions, '[]'::jsonb);
  v_sub jsonb;
  v_item_id uuid;
  v_alt_exercise uuid;
  v_alt_release uuid;
  v_reason text;
  v_map jsonb := '{}'::jsonb;
begin
  if jsonb_typeof(v_subs) <> 'array' then
    perform private.api_error('SUBSTITUTION_INVALID', 'PT422', jsonb_build_object('index', -1, 'reason', 'not_an_array'));
  end if;
  if jsonb_array_length(v_subs) > 50 then
    perform private.api_error('PAYLOAD_TOO_LARGE', 'PT413', jsonb_build_object('limit', 50, 'received', jsonb_array_length(v_subs)));
  end if;

  for v_idx in 0 .. jsonb_array_length(v_subs) - 1 loop
    v_sub := v_subs -> v_idx;
    v_item_id := null;
    v_alt_exercise := null;
    v_alt_release := null;
    if jsonb_typeof(v_sub) = 'object' then
      begin
        v_item_id := (v_sub ->> 'workout_item_id')::uuid;
        v_alt_exercise := (v_sub ->> 'exercise_id')::uuid;
      exception when invalid_text_representation then
        v_item_id := null;
        v_alt_exercise := null;
      end;
    end if;
    v_reason := coalesce(nullif(btrim(v_sub ->> 'reason'), ''), 'user_choice');
    -- SEC2 (S19-F21): the closed set the client sends; anything else is malformed.
    if v_item_id is null or v_alt_exercise is null or v_reason <> all (array['user_choice']) then
      perform private.api_error('SUBSTITUTION_INVALID', 'PT422', jsonb_build_object('index', v_idx, 'reason', 'malformed'));
    end if;
    select er.id into v_alt_release
    from public.workout_items i
    join public.workout_blocks b on b.id = i.workout_block_id
    join public.exercise_alternatives a on a.exercise_release_id = i.exercise_release_id and a.alternative_exercise_id = v_alt_exercise
    join public.exercise_releases er on er.exercise_id = a.alternative_exercise_id and er.status = 'published'
    where i.id = v_item_id and b.workout_release_id = p_workout_release;
    if v_alt_release is null then
      perform private.api_error('SUBSTITUTION_INVALID', 'PT422',
        jsonb_build_object('index', v_idx, 'reason', 'not_a_published_alternative'));
    end if;
    v_map := v_map || jsonb_build_object(v_item_id::text, jsonb_build_object('release', v_alt_release, 'reason', v_reason));
  end loop;
  return v_map;
end $$;

comment on function private.substitution_map(jsonb, uuid) is
  'FW1/SEC2: the start RPCs'' substitution rules; reason is the closed set {user_choice} (S19-F21).';

-- Revoke the built-in PUBLIC EXECUTE from every private function (the per-migration sweep).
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
