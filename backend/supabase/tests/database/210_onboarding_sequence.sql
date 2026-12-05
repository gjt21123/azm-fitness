-- Covers: T-080, T-081, T-082 (S08; docs/architecture/DATA_MODEL.md S08 notes, pending ACCESS_MATRIX rows).
-- Proves the exact statement shapes the S07 client issues through PostgREST for onboarding
-- (frontend/lib/core/backend/supabase_backend.dart) against the applied S06 grants, policies and triggers:
-- profile upsert with `Prefer: resolution=merge-duplicates`, goal/equipment delete+insert, consent
-- inserts, and completion as a PATCH of `onboarding_completed_at`; plus replay (idempotency) behaviour.

create or replace function tests.test_t080_s07_onboarding_sequence() returns setof text language plpgsql as $$
declare
  v_f uuid := gen_random_uuid();
  v_count integer;
  v_stamp timestamptz;
  v_replay timestamptz;
  v_upsert constant text := $u$insert into public.profiles
      (user_id, locale, timezone, unit_system, fitness_level, training_days_per_week, preferred_session_duration_seconds, display_name)
    values (%L, 'ar', 'Asia/Riyadh', 'metric', 'beginner', %s, 1800, 'Synthetic F')
    on conflict (user_id) do update set
      locale = excluded.locale, timezone = excluded.timezone, unit_system = excluded.unit_system,
      fitness_level = excluded.fitness_level, training_days_per_week = excluded.training_days_per_week,
      preferred_session_duration_seconds = excluded.preferred_session_duration_seconds, display_name = excluded.display_name$u$;
begin
  perform tests.create_user(v_f, 'f@example.test');
  perform tests.as_user(v_f);

  -- Step 1: profile upsert (PostgREST merge-duplicates), first call and a replayed call.
  return next lives_ok(format(v_upsert, v_f, 3), 'T-080 profile upsert creates the row');
  return next lives_ok(format(v_upsert, v_f, 4), 'T-080 replayed profile upsert takes the ON CONFLICT DO UPDATE path');
  return next is((select training_days_per_week from public.profiles where user_id = v_f), 4::smallint, 'T-080 the replay is last-write-wins');
  return next is((select onboarding_completed_at from public.profiles where user_id = v_f), null::timestamptz, 'T-080 preferences alone do not complete onboarding');

  -- Step 2: goals and equipment are replaced with delete + insert (S07 replaceUserGoals/replaceUserEquipment).
  delete from public.user_goals where user_id = v_f;
  insert into public.user_goals (user_id, goal_id) values (v_f, '10000000-0000-4000-8000-000000000001');
  delete from public.user_goals where user_id = v_f;
  get diagnostics v_count = row_count;
  return next is(v_count, 1, 'T-080 the replay deletes the previous goal set');
  insert into public.user_goals (user_id, goal_id) values (v_f, '10000000-0000-4000-8000-000000000001');
  delete from public.user_equipment where user_id = v_f;
  insert into public.user_equipment (user_id, equipment_id) values (v_f, '20000000-0000-4000-8000-000000000001');

  -- Step 3: consents in the contract shape (`Prefer: resolution=ignore-duplicates`), twice.
  insert into public.user_consents (user_id, legal_document_version_id)
  select v_f, v.id from public.legal_document_versions v where v.is_current and v.locale = 'ar'
  on conflict do nothing;
  get diagnostics v_count = row_count;
  return next is(v_count, 4, 'T-080 four current consents are inserted');
  insert into public.user_consents (user_id, legal_document_version_id)
  select v_f, v.id from public.legal_document_versions v where v.is_current and v.locale = 'ar'
  on conflict do nothing;
  get diagnostics v_count = row_count;
  return next is(v_count, 0, 'T-080 the ignore-duplicates replay inserts nothing and does not fail');
  -- The plain insert S07 currently issues (no ignore-duplicates) is a unique violation on replay (S09 must fix the client).
  return next throws_ok(
    format($q$insert into public.user_consents (user_id, legal_document_version_id)
      select %L, v.id from public.legal_document_versions v where v.is_current and v.locale = 'ar'$q$, v_f),
    '23505', null, 'T-080 a plain consent re-insert is a unique violation');

  -- Step 4: completion as a PATCH of onboarding_completed_at (S07 completeOnboarding).
  update public.profiles set onboarding_completed_at = '2000-01-01T00:00:00Z' where user_id = v_f;
  get diagnostics v_count = row_count;
  return next is(v_count, 1, 'T-080 the completion update reaches the own row');
  select onboarding_completed_at into v_stamp from public.profiles where user_id = v_f;
  return next ok(v_stamp > now() - interval '1 minute', 'T-080 the server replaces the client value with now()');
  update public.profiles set onboarding_completed_at = now() where user_id = v_f;
  select onboarding_completed_at into v_replay from public.profiles where user_id = v_f;
  return next is(v_replay, v_stamp, 'T-080 a replayed completion keeps the first server stamp');
  return next is((select count(*) from public.profiles where user_id = v_f and onboarding_completed_at is not null), 1::bigint,
    'T-080 the completed profile is readable by its owner');

  perform tests.as_postgres();
  return next ok(private.has_required_consents(v_f), 'T-080 has_required_consents is true after the sequence');
end $$;

create or replace function tests.test_t081_consent_locale_independence() returns setof text language plpgsql as $$
declare
  v_g uuid := gen_random_uuid();
  v_h uuid := gen_random_uuid();
  v_detail text;
begin
  -- G consents to the English versions while the profile locale is Arabic: the required-kind check is locale-independent.
  perform tests.create_user(v_g, 'g@example.test');
  perform tests.as_user(v_g);
  insert into public.user_consents (user_id, legal_document_version_id)
  select v_g, v.id from public.legal_document_versions v where v.is_current and v.locale = 'en'
  on conflict do nothing;
  insert into public.user_goals (user_id, goal_id) values (v_g, '10000000-0000-4000-8000-000000000001');
  return next lives_ok(
    format($q$insert into public.profiles (user_id, locale, fitness_level, training_days_per_week, onboarding_completed_at)
      values (%L, 'ar', 'beginner', 3, now())$q$, v_g),
    'T-081 English consents complete an Arabic profile');
  perform tests.as_postgres();

  -- H consents to a mixed set covering only three kinds: the error names the missing kind in details.
  perform tests.create_user(v_h, 'h@example.test');
  perform tests.as_user(v_h);
  insert into public.user_consents (user_id, legal_document_version_id)
  select v_h, v.id from public.legal_document_versions v
  where v.is_current and ((v.locale = 'ar' and v.document_kind in ('terms', 'health_notice')) or (v.locale = 'en' and v.document_kind = 'privacy'))
  on conflict do nothing;
  insert into public.user_goals (user_id, goal_id) values (v_h, '10000000-0000-4000-8000-000000000001');
  begin
    insert into public.profiles (user_id, fitness_level, training_days_per_week, onboarding_completed_at)
    values (v_h, 'beginner', 3, now());
    return next fail('T-081 completion without age_eligibility must be rejected');
  exception when sqlstate 'PT412' then
    get stacked diagnostics v_detail = pg_exception_detail;
    return next is(sqlerrm, 'CONSENTS_MISSING', 'T-081 the missing kind raises CONSENTS_MISSING');
    return next is(v_detail::jsonb -> 'missing_kinds', '["age_eligibility"]'::jsonb, 'T-081 details.missing_kinds names exactly the missing kind');
  end;
  return next is((select count(*) from public.profiles where user_id = v_h), 0::bigint, 'T-081 the rejected profile row was not created');
  perform tests.as_postgres();
end $$;

create or replace function tests.test_t082_legal_documents_and_consent_scope() returns setof text language plpgsql as $$
declare
  v_current uuid;
begin
  perform tests.as_user(tests.user_a());
  return next is((select count(*) from public.legal_document_versions where is_current), 8::bigint,
    'T-082 an authenticated user sees the current version of every kind in both locales');
  return next is((select count(distinct document_kind) from public.legal_document_versions where is_current and locale = 'en'), 4::bigint,
    'T-082 every required kind has a current English version');
  select id into v_current from public.legal_document_versions where document_kind = 'terms' and locale = 'ar' and is_current;
  return next throws_ok(
    format('insert into public.user_consents (user_id, legal_document_version_id) values (%L, %L)', tests.user_b(), v_current),
    '42501', null, 'T-082 A cannot record a consent for B');
  return next is((select count(*) from public.user_consents where user_id = tests.user_b()), 0::bigint, 'T-082 A cannot read B consents');
  return next is((select count(*) from public.user_consents where user_id = tests.user_a()), 4::bigint, 'T-082 A reads own consent evidence');
  perform tests.as_anon();
  return next throws_ok('select count(*) from public.legal_document_versions', '42501', null, 'T-082 anon cannot read legal document versions');
  perform tests.as_postgres();
end $$;
