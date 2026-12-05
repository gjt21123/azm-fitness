-- Covers: P-001, P-002, P-003, P-004, P-005, P-006, P-007, P-008 (docs/architecture/ACCESS_MATRIX.md).
-- Catalog names are compared as `collate "C"` strings because `name` columns carry the C collation.

create or replace function tests.test_p001_anon_has_no_object_privileges() returns setof text language plpgsql as $$
begin
  return next is((
    select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('public', 'private') and c.relkind in ('r', 'v', 'm', 'p')
      and (has_table_privilege('anon', c.oid, 'SELECT') or has_table_privilege('anon', c.oid, 'INSERT')
        or has_table_privilege('anon', c.oid, 'UPDATE') or has_table_privilege('anon', c.oid, 'DELETE')
        or has_any_column_privilege('anon', c.oid, 'SELECT') or has_any_column_privilege('anon', c.oid, 'INSERT')
        or has_any_column_privilege('anon', c.oid, 'UPDATE'))),
    0::bigint, 'P-001 anon holds no table or column privilege in public/private');
  return next is((
    select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private') and has_function_privilege('anon', p.oid, 'EXECUTE')),
    0::bigint, 'P-001 anon can execute no function in public/private');
end $$;

create or replace function tests.test_p002_authenticated_grants_match_matrix() returns setof text language plpgsql as $$
begin
  return next is((
    select count(*) from pg_tables t where t.schemaname = 'public'
      and not has_table_privilege('authenticated', format('%I.%I', t.schemaname, t.tablename), 'SELECT')),
    0::bigint, 'P-002 authenticated can select every public table');
  return next is((
    select count(*) from pg_tables t where t.schemaname = 'public'
      and (has_table_privilege('authenticated', format('%I.%I', t.schemaname, t.tablename), 'INSERT')
        or has_table_privilege('authenticated', format('%I.%I', t.schemaname, t.tablename), 'UPDATE')
        or has_table_privilege('authenticated', format('%I.%I', t.schemaname, t.tablename), 'TRUNCATE')
        or has_table_privilege('authenticated', format('%I.%I', t.schemaname, t.tablename), 'REFERENCES')
        or has_table_privilege('authenticated', format('%I.%I', t.schemaname, t.tablename), 'TRIGGER'))),
    0::bigint, 'P-002 no whole-table insert/update/truncate/references/trigger grant exists');
  return next is((
    select string_agg(t.tablename::text, ',' order by t.tablename::text) from pg_tables t where t.schemaname = 'public'
      and has_table_privilege('authenticated', format('%I.%I', t.schemaname, t.tablename), 'DELETE')) collate "C",
    'body_goals,body_measurements,custom_workouts,user_equipment,user_goals',
    'P-002 delete is granted exactly on body_goals (BEP2), body_measurements, custom_workouts (CW1a), user_equipment and user_goals');
  return next is((
    select string_agg(t.tablename::text, ',' order by t.tablename::text) from pg_tables t where t.schemaname = 'public'
      and has_any_column_privilege('authenticated', format('%I.%I', t.schemaname, t.tablename)::regclass, 'INSERT')) collate "C",
    'body_goals,body_measurements,profiles,session_feedback,user_consents,user_equipment,user_goals',
    'P-002 column-level insert exists exactly on the seven owner tables (FB1: session_feedback; BEP2: body_goals)');
  return next is((
    select string_agg(t.tablename::text, ',' order by t.tablename::text) from pg_tables t where t.schemaname = 'public'
      and has_any_column_privilege('authenticated', format('%I.%I', t.schemaname, t.tablename)::regclass, 'UPDATE')) collate "C",
    'body_goals,body_measurements,profiles,session_feedback',
    'P-002 column-level update exists exactly on profiles, body_measurements, session_feedback (FB1) and body_goals (BEP2)');
  return next ok(not has_column_privilege('authenticated', 'public.body_goals', 'updated_at', 'UPDATE')
    and not has_column_privilege('authenticated', 'public.body_goals', 'created_at', 'INSERT'), 'P-002 body_goals timestamps are server-stamped (BEP2)');
  return next ok(not has_column_privilege('authenticated', 'public.profiles', 'created_at', 'INSERT'), 'P-002 profiles.created_at is not client-writable');
  return next ok(not has_column_privilege('authenticated', 'public.profiles', 'updated_at', 'UPDATE'), 'P-002 profiles.updated_at is not client-writable');
  return next ok(has_column_privilege('authenticated', 'public.profiles', 'user_id', 'UPDATE'), 'P-002 profiles.user_id stays in the update list for upserts');
  return next ok(not has_column_privilege('authenticated', 'public.user_consents', 'accepted_at', 'INSERT'), 'P-002 user_consents.accepted_at is server-stamped');
  return next ok(not has_column_privilege('authenticated', 'public.body_measurements', 'id', 'INSERT'), 'P-002 body_measurements.id is not client-writable');
  return next ok(not has_column_privilege('authenticated', 'public.session_feedback', 'user_id', 'INSERT')
    and not has_column_privilege('authenticated', 'public.session_feedback', 'user_id', 'UPDATE'), 'P-002 session_feedback.user_id is server-stamped (FB1)');
  return next ok(has_column_privilege('authenticated', 'public.session_feedback', 'session_id', 'UPDATE'), 'P-002 session_feedback.session_id stays in the update list for upserts (FB1)');
  return next is((
    select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'private' and c.relkind = 'r'
      and (has_table_privilege('authenticated', c.oid, 'SELECT') or has_any_column_privilege('authenticated', c.oid, 'SELECT'))),
    0::bigint, 'P-002 authenticated cannot read private tables');
  return next is((
    select string_agg(p.proname::text, ',' order by p.proname::text) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private') and has_function_privilege('authenticated', p.oid, 'EXECUTE')) collate "C",
    'abandon_workout,adjust_program_difficulty,change_consent,complete_workout,delete_my_account,delete_training_history,enroll_in_program,export_my_data,leave_program,metrics_best_streak,metrics_current_streak,record_set_logs,reset_progress,restart_program,resume_workout,save_custom_workout,start_custom_workout,start_free_workout,start_workout',
    'P-002 authenticated can execute exactly the seventeen RPCs (FW1 added start_free_workout, FB1 adjust_program_difficulty, SB2 delete_my_account, SB3a change_consent, delete_training_history and export_my_data, CW1a save_custom_workout and start_custom_workout, BEP2 resume_workout and reset_progress, MED1 restart_program) plus the S17 metrics_current_streak and BEP1 metrics_best_streak reads (security invoker)');
end $$;

create or replace function tests.test_p003_private_schema_unreachable() returns setof text language plpgsql as $$
begin
  return next ok(not has_schema_privilege('anon', 'private', 'USAGE'), 'P-003 anon has no USAGE on private');
  return next ok(not has_schema_privilege('authenticated', 'private', 'USAGE'), 'P-003 authenticated has no USAGE on private');
end $$;

create or replace function tests.test_p004_rls_enabled_everywhere() returns setof text language plpgsql as $$
begin
  return next is((
    select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('public', 'private') and c.relkind in ('r', 'p') and not c.relrowsecurity),
    0::bigint, 'P-004 every public/private table has RLS enabled');
  return next is((select count(*) from pg_tables where schemaname = 'public'), 55::bigint,
    'P-004 public holds the 36 S04 tables, the S17 free_access_state mirror, the FW1 free_workout_listings, the FB1 session_feedback and program_enrollment_adjustments, the SB3a user_consent_changes, the CW1a custom_library_entries, custom_workouts and custom_workout_items and the CNT3a exercise_joint_loads and exercise_relations and the CNT3b free_workout_listing_topics, program_listings, content_sections, content_section_translations, content_section_items and exercise_media_slots and the BEP2 body_goals and the MED1 content_media_slots and CT24 program_listing_tab_memberships (the three metrics views are not base tables)');
end $$;

create or replace function tests.test_p005_function_hardening() returns setof text language plpgsql as $$
begin
  return next is((
    select string_agg(p.proname::text, ',' order by p.proname::text) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.prosecdef) collate "C",
    'abandon_workout,adjust_program_difficulty,change_consent,complete_workout,delete_my_account,delete_training_history,enroll_in_program,export_my_data,leave_program,record_set_logs,reset_progress,restart_program,resume_workout,save_custom_workout,start_custom_workout,start_free_workout,start_workout',
    'P-005 only the seventeen RPCs are security definer in public (FW1: start_free_workout; FB1: adjust_program_difficulty; SB2: delete_my_account; SB3a: change_consent, delete_training_history, export_my_data; CW1a: save_custom_workout, start_custom_workout; BEP2: resume_workout, reset_progress; abandon_workout replaced, not added; MED1: restart_program, RFC-0011 §F.6)');
  return next is((
    select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private')
      and coalesce(array_to_string(p.proconfig, ','), '') not like '%search_path=%'),
    0::bigint, 'P-005 every public/private function pins search_path');
  return next is((
    select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private')
      and (p.proacl is null or exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0))),
    0::bigint, 'P-005 no public/private function is executable by PUBLIC');
  return next is((
    select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private') and has_function_privilege('anon', p.oid, 'EXECUTE')),
    0::bigint, 'P-005 no public/private function is executable by anon');
end $$;

create or replace function tests.test_p006_default_privileges_opted_out() returns setof text language plpgsql as $$
begin
  return next is((
    select count(*)
    from pg_default_acl d
    join pg_namespace n on n.oid = d.defaclnamespace
    join pg_roles owner on owner.oid = d.defaclrole
    cross join lateral aclexplode(d.defaclacl) a
    join pg_roles grantee on grantee.oid = a.grantee
    where n.nspname = 'public' and owner.rolname = 'postgres' and grantee.rolname in ('anon', 'authenticated')),
    0::bigint, 'P-006 default privileges for postgres in public grant nothing to anon/authenticated');
end $$;

create or replace function tests.test_p007_drift_objects_absent() returns setof text language plpgsql as $$
begin
  return next is((select count(*) from pg_event_trigger where evtname = 'ensure_rls'), 0::bigint, 'P-007 ensure_rls is gone');
  return next is((
    select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'rls_auto_enable'), 0::bigint, 'P-007 rls_auto_enable is gone');
  return next is((
    select count(*) from pg_event_trigger e join pg_roles r on r.oid = e.evtowner where r.rolname = 'postgres'),
    0::bigint, 'P-007 no event trigger is owned by postgres');
end $$;

create or replace function tests.test_p008_storage_bucket_and_policies() returns setof text language plpgsql as $$
begin
  return next is((
    select count(*) from storage.buckets b
    where b.id = 'exercise-media' and b.public = false and b.file_size_limit = 52428800
      and b.allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp', 'video/mp4']),
    1::bigint, 'P-008 exercise-media bucket is private with the designed limits');
  return next is((
    select string_agg((policyname::text collate "C") || ':' || cmd::text, ',' order by policyname::text)
    from pg_policies where schemaname = 'storage' and tablename = 'objects') collate "C",
    'exercise_media_select_released:SELECT,exercise_media_select_slotted:SELECT',
    'P-008 storage.objects carries the release and the CNT3b slot select policies and no write policy');
end $$;
