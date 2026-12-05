-- CNT3a, migration M1 part 1 of 4: RFC-0001 (content schema v2) as amended by RFC-0009 §C.1, both accepted as
-- D-056. This file holds the closed sets and the reference rows only:
--   §A  `impact_level`, `noise_level`, `space_need`, `joint_area`;
--   §B  `exercise_relation_kind` with amendment 1 (`similar`);
--   §C  seven muscle codes, plus amendment 3 (`forearms`, `neck`).
-- §E (media variants) is not here: amendment 4 moves it to RFC-0009 M7 (`exercise_media_slots`, CNT3b).
--
-- `back` stays active as the parent code (RFC-0001 Q-4, recommended answer accepted by D-056), so no existing
-- reference row changes. The new rows are inserted here rather than only in seed.sql because the development
-- project is never reset by this row (brief) and a migration is the only reviewed write path; seed.sql repeats
-- them with the same ids so `db reset --linked --include-seed` produces the same state (CNT3a-D02).
--
-- Rollback/forward fix: enum values are append-only and never removed (RFC-0009 §H). A wrong label is fixed by a
-- corrective migration that updates `muscle_group_translations`; a code that should not be used is set
-- `is_active = false`, which the import already refuses (S04-D18). Rows are never deleted (`on delete restrict`
-- from `exercise_muscles`).

create type public.impact_level as enum ('none', 'low', 'high');
create type public.noise_level as enum ('quiet', 'moderate', 'loud');
create type public.space_need as enum ('mat', 'two_metres', 'large');
create type public.joint_area as enum ('knee', 'hip', 'ankle', 'lower_back', 'shoulder', 'wrist', 'neck');
create type public.exercise_relation_kind as enum
  ('regression', 'progression', 'no_equipment_swap', 'joint_friendly_swap', 'similar');

insert into public.muscle_groups (id, code, sort_order) values
  ('30000000-0000-4000-8000-000000000012', 'obliques', 12),
  ('30000000-0000-4000-8000-000000000013', 'hip_flexors', 13),
  ('30000000-0000-4000-8000-000000000014', 'adductors', 14),
  ('30000000-0000-4000-8000-000000000015', 'glute_medius', 15),
  ('30000000-0000-4000-8000-000000000016', 'lats', 16),
  ('30000000-0000-4000-8000-000000000017', 'upper_back', 17),
  ('30000000-0000-4000-8000-000000000018', 'lower_back', 18),
  ('30000000-0000-4000-8000-000000000019', 'forearms', 19),
  ('30000000-0000-4000-8000-000000000020', 'neck', 20)
on conflict (code) do nothing;

insert into public.muscle_group_translations (muscle_group_id, locale, name)
select g.id, v.locale::public.locale_code, v.name
from (values
  ('obliques', 'ar', 'عضلات الخصر الجانبية'), ('obliques', 'en', 'Obliques'),
  ('hip_flexors', 'ar', 'عضلات ثني الورك'), ('hip_flexors', 'en', 'Hip flexors'),
  ('adductors', 'ar', 'العضلات المقرّبة'), ('adductors', 'en', 'Adductors'),
  ('glute_medius', 'ar', 'الألوية الوسطى'), ('glute_medius', 'en', 'Glute medius'),
  ('lats', 'ar', 'العضلة الظهرية العريضة'), ('lats', 'en', 'Lats'),
  ('upper_back', 'ar', 'أعلى الظهر'), ('upper_back', 'en', 'Upper back'),
  ('lower_back', 'ar', 'أسفل الظهر'), ('lower_back', 'en', 'Lower back'),
  ('forearms', 'ar', 'عضلات الساعد'), ('forearms', 'en', 'Forearms'),
  ('neck', 'ar', 'الرقبة'), ('neck', 'en', 'Neck')
) as v(code, locale, name)
join public.muscle_groups g on g.code = v.code
on conflict (muscle_group_id, locale) do nothing;
