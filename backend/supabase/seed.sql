-- Synthetic development seed (ADR-0006): applied only to the development project with
-- `supabase db reset --linked --yes`. Never production data, real user information or licensed media.
-- Deterministic ids let fixtures and tests reference rows. Since S11 the exercise catalog is no longer
-- written here: it is generated from the frozen D-010 list into ./seed/010_exercise_catalog.sql, and the
-- workouts and the program that consume it live in ./seed/020_programs_workouts.sql. The ordered list is
-- in config.toml under [db.seed] sql_paths; this file must stay first because it creates the reference
-- rows and the runtime environment marker the catalog import depends on.

-- SEC2 (S19-F18): refuse to run on any database an operator has not marked as development. The marker is
-- one Supabase Vault entry named `azm_environment` whose value is `development`, created once per development
-- project by an operator, outside every migration and seed (docs/runbooks/ENVIRONMENT_GUARDS.md):
--   select vault.create_secret('development', 'azm_environment', 'AZM development marker (seed guard)');
-- `db reset --linked` keeps it: the CLI 2.116.0 reset script excludes the `vault` schema and the
-- `supabase_vault` extension from what it drops and truncates only `auth`, `supabase_functions` and
-- `supabase_migrations`. A staging or production project never carries the entry, so a reset or a `db.seed` run
-- there stops here, before anything is marked `development` (which would approve the unreviewed scaling rule
-- and permit placeholder media). Fails closed: a missing entry, any other value or an unreadable Vault refuses.
-- (A database-level setting was the first choice; PostgreSQL 17 refuses `alter database ... set app.*` to the
-- non-superuser `postgres` role on Supabase, 42501.)
do $$
declare
  v_marker text;
begin
  begin
    select s.decrypted_secret into v_marker from vault.decrypted_secrets s where s.name = 'azm_environment';
  exception when others then
    v_marker := null;
  end;
  if v_marker is distinct from 'development' then
    raise exception 'AZM_SEED_REFUSED: this project is not marked as development (Vault entry azm_environment = %)',
      coalesce(v_marker, '<missing>')
      using hint = 'Only on the development project, see docs/runbooks/ENVIRONMENT_GUARDS.md.';
  end if;
end $$;

insert into private.runtime_config (key, value)
values ('environment', 'development')
on conflict (key) do update set value = excluded.value, updated_at = now();

-- Reference data ---------------------------------------------------------------------------
insert into public.goals (id, code, sort_order) values
  ('10000000-0000-4000-8000-000000000001', 'fat_loss', 1),
  ('10000000-0000-4000-8000-000000000002', 'muscle_gain', 2),
  ('10000000-0000-4000-8000-000000000003', 'general_fitness', 3),
  ('10000000-0000-4000-8000-000000000004', 'endurance', 4)
on conflict (id) do nothing;

insert into public.goal_translations (goal_id, locale, name, description) values
  ('10000000-0000-4000-8000-000000000001', 'ar', 'خسارة الدهون', 'برامج تركز على حرق السعرات والحركة المستمرة'),
  ('10000000-0000-4000-8000-000000000001', 'en', 'Fat loss', 'Programs focused on calorie burn and continuous movement'),
  ('10000000-0000-4000-8000-000000000002', 'ar', 'بناء العضلات', 'برامج قوة تدريجية بمعدات منزلية'),
  ('10000000-0000-4000-8000-000000000002', 'en', 'Muscle gain', 'Progressive strength programs with home equipment'),
  ('10000000-0000-4000-8000-000000000003', 'ar', 'لياقة عامة', 'توازن بين القوة والتحمل والحركة'),
  ('10000000-0000-4000-8000-000000000003', 'en', 'General fitness', 'A balance of strength, endurance and mobility'),
  ('10000000-0000-4000-8000-000000000004', 'ar', 'تحمل', 'جلسات أطول بشدة معتدلة'),
  ('10000000-0000-4000-8000-000000000004', 'en', 'Endurance', 'Longer sessions at moderate intensity')
on conflict do nothing;

insert into public.equipment (id, code, sort_order) values
  ('20000000-0000-4000-8000-000000000001', 'mat', 1),
  ('20000000-0000-4000-8000-000000000002', 'dumbbells', 2),
  ('20000000-0000-4000-8000-000000000003', 'resistance_band', 3),
  ('20000000-0000-4000-8000-000000000004', 'kettlebell', 4),
  ('20000000-0000-4000-8000-000000000005', 'pull_up_bar', 5),
  ('20000000-0000-4000-8000-000000000006', 'bench', 6),
  ('20000000-0000-4000-8000-000000000007', 'jump_rope', 7),
  ('20000000-0000-4000-8000-000000000008', 'chair', 8)
on conflict (id) do nothing;

insert into public.equipment_translations (equipment_id, locale, name) values
  ('20000000-0000-4000-8000-000000000001', 'ar', 'سجادة'), ('20000000-0000-4000-8000-000000000001', 'en', 'Mat'),
  ('20000000-0000-4000-8000-000000000002', 'ar', 'دمبل'), ('20000000-0000-4000-8000-000000000002', 'en', 'Dumbbells'),
  ('20000000-0000-4000-8000-000000000003', 'ar', 'حبل مقاومة'), ('20000000-0000-4000-8000-000000000003', 'en', 'Resistance band'),
  ('20000000-0000-4000-8000-000000000004', 'ar', 'كيتل بل'), ('20000000-0000-4000-8000-000000000004', 'en', 'Kettlebell'),
  ('20000000-0000-4000-8000-000000000005', 'ar', 'عقلة'), ('20000000-0000-4000-8000-000000000005', 'en', 'Pull-up bar'),
  ('20000000-0000-4000-8000-000000000006', 'ar', 'مقعد تمرين'), ('20000000-0000-4000-8000-000000000006', 'en', 'Bench'),
  ('20000000-0000-4000-8000-000000000007', 'ar', 'حبل قفز'), ('20000000-0000-4000-8000-000000000007', 'en', 'Jump rope'),
  ('20000000-0000-4000-8000-000000000008', 'ar', 'كرسي'), ('20000000-0000-4000-8000-000000000008', 'en', 'Chair')
on conflict do nothing;

insert into public.muscle_groups (id, code, sort_order) values
  ('30000000-0000-4000-8000-000000000001', 'chest', 1),
  ('30000000-0000-4000-8000-000000000002', 'back', 2),
  ('30000000-0000-4000-8000-000000000003', 'shoulders', 3),
  ('30000000-0000-4000-8000-000000000004', 'biceps', 4),
  ('30000000-0000-4000-8000-000000000005', 'triceps', 5),
  ('30000000-0000-4000-8000-000000000006', 'core', 6),
  ('30000000-0000-4000-8000-000000000007', 'glutes', 7),
  ('30000000-0000-4000-8000-000000000008', 'quadriceps', 8),
  ('30000000-0000-4000-8000-000000000009', 'hamstrings', 9),
  ('30000000-0000-4000-8000-000000000010', 'calves', 10),
  ('30000000-0000-4000-8000-000000000011', 'full_body', 11),
  -- CNT3a (RFC-0001 §C and RFC-0009 amendment 3); migration 20261029180001 inserts the same rows.
  ('30000000-0000-4000-8000-000000000012', 'obliques', 12),
  ('30000000-0000-4000-8000-000000000013', 'hip_flexors', 13),
  ('30000000-0000-4000-8000-000000000014', 'adductors', 14),
  ('30000000-0000-4000-8000-000000000015', 'glute_medius', 15),
  ('30000000-0000-4000-8000-000000000016', 'lats', 16),
  ('30000000-0000-4000-8000-000000000017', 'upper_back', 17),
  ('30000000-0000-4000-8000-000000000018', 'lower_back', 18),
  ('30000000-0000-4000-8000-000000000019', 'forearms', 19),
  ('30000000-0000-4000-8000-000000000020', 'neck', 20)
on conflict (id) do nothing;

insert into public.muscle_group_translations (muscle_group_id, locale, name) values
  ('30000000-0000-4000-8000-000000000001', 'ar', 'الصدر'), ('30000000-0000-4000-8000-000000000001', 'en', 'Chest'),
  ('30000000-0000-4000-8000-000000000002', 'ar', 'الظهر'), ('30000000-0000-4000-8000-000000000002', 'en', 'Back'),
  ('30000000-0000-4000-8000-000000000003', 'ar', 'الكتفان'), ('30000000-0000-4000-8000-000000000003', 'en', 'Shoulders'),
  ('30000000-0000-4000-8000-000000000004', 'ar', 'العضلة ذات الرأسين'), ('30000000-0000-4000-8000-000000000004', 'en', 'Biceps'),
  ('30000000-0000-4000-8000-000000000005', 'ar', 'العضلة ثلاثية الرؤوس'), ('30000000-0000-4000-8000-000000000005', 'en', 'Triceps'),
  ('30000000-0000-4000-8000-000000000006', 'ar', 'الجذع'), ('30000000-0000-4000-8000-000000000006', 'en', 'Core'),
  ('30000000-0000-4000-8000-000000000007', 'ar', 'الأرداف'), ('30000000-0000-4000-8000-000000000007', 'en', 'Glutes'),
  ('30000000-0000-4000-8000-000000000008', 'ar', 'الفخذ الأمامي'), ('30000000-0000-4000-8000-000000000008', 'en', 'Quadriceps'),
  ('30000000-0000-4000-8000-000000000009', 'ar', 'الفخذ الخلفي'), ('30000000-0000-4000-8000-000000000009', 'en', 'Hamstrings'),
  ('30000000-0000-4000-8000-000000000010', 'ar', 'السمانة'), ('30000000-0000-4000-8000-000000000010', 'en', 'Calves'),
  ('30000000-0000-4000-8000-000000000011', 'ar', 'الجسم كاملاً'), ('30000000-0000-4000-8000-000000000011', 'en', 'Full body'),
  ('30000000-0000-4000-8000-000000000012', 'ar', 'عضلات الخصر الجانبية'), ('30000000-0000-4000-8000-000000000012', 'en', 'Obliques'),
  ('30000000-0000-4000-8000-000000000013', 'ar', 'عضلات ثني الورك'), ('30000000-0000-4000-8000-000000000013', 'en', 'Hip flexors'),
  ('30000000-0000-4000-8000-000000000014', 'ar', 'العضلات المقرّبة'), ('30000000-0000-4000-8000-000000000014', 'en', 'Adductors'),
  ('30000000-0000-4000-8000-000000000015', 'ar', 'الألوية الوسطى'), ('30000000-0000-4000-8000-000000000015', 'en', 'Glute medius'),
  ('30000000-0000-4000-8000-000000000016', 'ar', 'العضلة الظهرية العريضة'), ('30000000-0000-4000-8000-000000000016', 'en', 'Lats'),
  ('30000000-0000-4000-8000-000000000017', 'ar', 'أعلى الظهر'), ('30000000-0000-4000-8000-000000000017', 'en', 'Upper back'),
  ('30000000-0000-4000-8000-000000000018', 'ar', 'أسفل الظهر'), ('30000000-0000-4000-8000-000000000018', 'en', 'Lower back'),
  ('30000000-0000-4000-8000-000000000019', 'ar', 'عضلات الساعد'), ('30000000-0000-4000-8000-000000000019', 'en', 'Forearms'),
  ('30000000-0000-4000-8000-000000000020', 'ar', 'الرقبة'), ('30000000-0000-4000-8000-000000000020', 'en', 'Neck')
on conflict do nothing;

-- Legal documents (placeholder texts; digests computed from the placeholder strings) ---------
insert into public.legal_document_versions (id, document_kind, locale, version_label, content_sha256, effective_from, is_current) values
  ('40000000-0000-4000-8000-000000000001', 'terms', 'ar', '2026-09-draft', encode(sha256(convert_to('AZM terms placeholder ar 2026-09', 'UTF8')), 'hex'), now(), true),
  ('40000000-0000-4000-8000-000000000002', 'terms', 'en', '2026-09-draft', encode(sha256(convert_to('AZM terms placeholder en 2026-09', 'UTF8')), 'hex'), now(), true),
  ('40000000-0000-4000-8000-000000000003', 'privacy', 'ar', '2026-09-draft', encode(sha256(convert_to('AZM privacy placeholder ar 2026-09', 'UTF8')), 'hex'), now(), true),
  ('40000000-0000-4000-8000-000000000004', 'privacy', 'en', '2026-09-draft', encode(sha256(convert_to('AZM privacy placeholder en 2026-09', 'UTF8')), 'hex'), now(), true),
  ('40000000-0000-4000-8000-000000000005', 'health_notice', 'ar', '2026-09-draft', encode(sha256(convert_to('AZM health notice placeholder ar 2026-09', 'UTF8')), 'hex'), now(), true),
  ('40000000-0000-4000-8000-000000000006', 'health_notice', 'en', '2026-09-draft', encode(sha256(convert_to('AZM health notice placeholder en 2026-09', 'UTF8')), 'hex'), now(), true),
  ('40000000-0000-4000-8000-000000000007', 'age_eligibility', 'ar', '2026-09-draft', encode(sha256(convert_to('AZM age eligibility placeholder ar 2026-09', 'UTF8')), 'hex'), now(), true),
  ('40000000-0000-4000-8000-000000000008', 'age_eligibility', 'en', '2026-09-draft', encode(sha256(convert_to('AZM age eligibility placeholder en 2026-09', 'UTF8')), 'hex'), now(), true)
on conflict (id) do nothing;

-- Entitlement boundary: one definition, zero mappings, zero grants (ADR-0005) ----------------
insert into public.entitlement_definitions (id, key, description)
values ('50000000-0000-4000-8000-000000000001', 'premium', 'Premium: gates the programmes ADR-0009 §3 lists, through program_release_entitlements')
on conflict (id) do nothing;

-- FB1 (RFC-0004 §I.1): approve difficulty rule version 1 for development only. The migration ships it
-- unapproved; any other environment needs the coach's reviewed approval (docs/runbooks/prescription-adjustment-rules.md).
update private.prescription_adjustment_rules
set approved_by = 'development seed (not a coach approval)', approved_at = now()
where rule_version = 1 and private.environment() = 'development' and approved_by is null;
