-- Covers: T-202 (SEC2, S19-F21; docs/architecture/ACCESS_MATRIX.md). The substitution `reason` both start RPCs
-- accept is the closed set the client sends, `user_choice` (20261022190001_substitution_reason_closed_set.sql);
-- anything else, free text included, is SUBSTITUTION_INVALID/malformed and creates nothing. Uses
-- tests.fb_error() from 1500_session_feedback.sql.

create or replace function tests.test_t202_substitution_reason_closed_set() returns setof text language plpgsql as $$
declare
  v_enr uuid := tests.fb_enrollment(tests.user_a());
  v_item uuid;
  v_alt uuid;
  v_cid uuid := gen_random_uuid();
  v_res jsonb;
  v_sessions bigint;
  r record;
begin
  -- One item of full-body-a with a published alternative (as T-167).
  select i.id, a.alternative_exercise_id into v_item, v_alt
  from public.workout_items i
  join public.workout_blocks b on b.id = i.workout_block_id
  join public.exercise_alternatives a on a.exercise_release_id = i.exercise_release_id
  join public.exercise_releases er on er.exercise_id = a.alternative_exercise_id and er.status = 'published'
  where b.workout_release_id = tests.workout_release_a()
  order by b.sort_order, i.sort_order limit 1;
  v_sessions := (select count(*) from public.workout_sessions);

  perform tests.as_user(tests.user_a());
  for r in select * from (values
      ('free text', 'knee'),
      ('free text with a space', 'back pain'),
      ('another case', 'USER_CHOICE'),
      ('a padded neighbour', 'user_choice_x'),
      ('201 characters', repeat('a', 201))) as t(label, reason) loop
    return next is(
      tests.fb_error(format('select public.start_workout(gen_random_uuid(), %L, %L, now(), %L::jsonb)', v_enr, tests.day_1(),
        jsonb_build_array(jsonb_build_object('workout_item_id', tests.item_squat(), 'exercise_id', tests.exercise_glute_bridge(), 'reason', r.reason)))),
      '{"sqlstate":"PT422","code":"SUBSTITUTION_INVALID","detail":{"index":0,"reason":"malformed"}}'::jsonb,
      'T-202 start_workout refuses the reason ' || r.label);
    return next is(
      tests.fb_error(format('select public.start_free_workout(gen_random_uuid(), %L, now(), %L::jsonb)', tests.workout_release_a(),
        jsonb_build_array(jsonb_build_object('workout_item_id', v_item, 'exercise_id', v_alt, 'reason', r.reason)))),
      '{"sqlstate":"PT422","code":"SUBSTITUTION_INVALID","detail":{"index":0,"reason":"malformed"}}'::jsonb,
      'T-202 start_free_workout refuses the reason ' || r.label);
  end loop;
  -- The bad entry is found at its index after a valid one.
  return next is(
    tests.fb_error(format('select public.start_free_workout(gen_random_uuid(), %L, now(), %L::jsonb)', tests.workout_release_a(),
      jsonb_build_array(jsonb_build_object('workout_item_id', v_item, 'exercise_id', v_alt, 'reason', 'user_choice'),
                        jsonb_build_object('workout_item_id', v_item, 'exercise_id', v_alt, 'reason', 'knee')))) -> 'detail',
    '{"index":1,"reason":"malformed"}'::jsonb, 'T-202 the refused reason is reported at its index');
  perform tests.as_postgres();
  return next is((select count(*) from public.workout_sessions), v_sessions, 'T-202 no refused start created a session');

  -- Accepted: user_choice, a missing reason and a blank one (the contract's default), all stored as user_choice.
  for r in select * from (values
      ('user_choice', jsonb_build_object('workout_item_id', tests.item_squat(), 'exercise_id', tests.exercise_glute_bridge(), 'reason', 'user_choice')),
      ('a missing reason', jsonb_build_object('workout_item_id', tests.item_squat(), 'exercise_id', tests.exercise_glute_bridge())),
      ('a blank reason', jsonb_build_object('workout_item_id', tests.item_squat(), 'exercise_id', tests.exercise_glute_bridge(), 'reason', '  '))) as t(label, sub) loop
    perform tests.as_user(tests.user_a());
    v_res := public.start_workout(gen_random_uuid(), v_enr, tests.day_1(), now(), jsonb_build_array(r.sub));
    perform public.abandon_workout((v_res ->> 'client_session_id')::uuid, now());
    perform tests.as_postgres();
    return next is((select e ->> 'substitution_reason' from jsonb_array_elements(v_res -> 'exercises') e
                    where e ->> 'workout_item_id' = tests.item_squat()::text),
      'user_choice', 'T-202 start_workout accepts ' || r.label || ' and stores user_choice');
  end loop;
  perform tests.as_user(tests.user_a());
  v_res := public.start_free_workout(gen_random_uuid(), tests.workout_release_a(), now(),
    jsonb_build_array(jsonb_build_object('workout_item_id', v_item, 'exercise_id', v_alt)));
  perform public.abandon_workout((v_res ->> 'client_session_id')::uuid, now());
  perform tests.as_postgres();
  return next is((select e ->> 'substitution_reason' from jsonb_array_elements(v_res -> 'exercises') e where e ->> 'workout_item_id' = v_item::text),
    'user_choice', 'T-202 start_free_workout accepts a missing reason and stores user_choice');

  -- A session stored before the closed set (simulated) still replays: the replay returns before the helper.
  perform tests.as_user(tests.user_a());
  perform public.start_workout(v_cid, v_enr, tests.day_1(), now(),
    jsonb_build_array(jsonb_build_object('workout_item_id', tests.item_squat(), 'exercise_id', tests.exercise_glute_bridge())));
  perform tests.as_postgres();
  update public.session_exercises e set substitution_reason = 'knee'
  from public.workout_sessions s where s.id = e.session_id and s.client_session_id = v_cid and e.workout_item_id = tests.item_squat();
  perform tests.as_user(tests.user_a());
  v_res := public.start_workout(v_cid, v_enr, tests.day_1(), now(),
    jsonb_build_array(jsonb_build_object('workout_item_id', tests.item_squat(), 'exercise_id', tests.exercise_glute_bridge(), 'reason', 'knee')));
  perform tests.as_postgres();
  return next is((v_res ->> 'created')::boolean, false, 'T-202 a replay of a stored session is answered before the reason check');
end $$;
