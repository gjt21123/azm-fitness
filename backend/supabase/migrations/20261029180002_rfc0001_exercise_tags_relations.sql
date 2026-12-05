-- CNT3a, migration M1 part 2 of 4: RFC-0001 §A (exercise tags and joint loads), §B (typed relations, with
-- amendment 1 `similar`) and §F (translation fields and review provenance, with amendment 2 `breathing_cue`).
--
-- Every new field lives on the release or one of its children, so changing a tag is a new release (ADR-0003):
--   * the tag columns sit on `exercise_releases`, whose `guard_release_transition()` already compares the whole
--     row of a published release, so they are immutable without a new guard;
--   * the translation columns sit on `exercise_translations`, already guarded by `guard_release_child()`;
--   * `exercise_joint_loads` and `exercise_relations` are new children: they join
--     `private.child_release_status()` and get the `guard_release_child` trigger (RFC-0001 "Security").
--
-- Backfill of the content 1.1.0 rows (RFC-0001 rollout step 2). The tag columns are added nullable, filled from
-- `private.exercise_v1_tags()`, the reviewed mapping for the 30 D-010 slugs (per_side from the interim
-- `PER_SIDE` list of backend/scripts/programs.mjs), then made `not null` with no default, so new content must
-- state them. The function stays, because the v1 import path (seed 010 replays and every v1 payload) reads the
-- same mapping, which keeps a replay `skipped` (CNT3a-D03). The untyped alternatives become `similar` relations
-- in the same order (CNT3a-D04), so `exercise_alternatives` equals the distinct union of relations from the first
-- row on. Published rows are written only here, by the migration owner, with the release guards disabled for
-- the length of the backfill statements and re-enabled in the same transaction; no content field changes.
--
-- RLS and grants mirror `exercise_alternatives`: `authenticated` (which includes guests) reads rows of a
-- non-draft release; no client role writes (S04-D03). `anon` holds nothing, as for every catalog table (P-001).
--
-- Rollback/forward fix: no applied migration is edited. The change is additive; a client that misreads a new
-- field stops reading it. A wrong backfilled tag is corrected by a new release (CNT6 re-releases all 30 with
-- reviewed v2 tags), never by an update. Dropping a table or column needs a corrective migration and a
-- data-access major version.

-- 1. The reviewed 1.1.0 mapping ------------------------------------------------------------------------------
-- AI-drafted from the 1.1.0 instructions and equipment, unreviewed (coach and physiotherapist sign-off pending,
-- CONTENT_PLAN_V2). Joint loads are listed too, although RFC-0001 step 2 names only the four columns: an empty
-- set means "no notable joint stress", which would wrongly mark jumping and lunging movements knee-friendly.
create or replace function private.exercise_v1_tags(p_slug text)
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object('impact', t.impact, 'noise', t.noise, 'space', t.space, 'per_side', t.per_side,
                            'pregnancy_safe', null, 'joint_loads', to_jsonb(t.joints))
  from (values
    ('bodyweight-squat',              'none', 'quiet',    'mat',        false, array['knee']),
    ('push-up',                       'none', 'quiet',    'mat',        false, array['shoulder', 'wrist']),
    ('glute-bridge',                  'none', 'quiet',    'mat',        false, array[]::text[]),
    ('plank',                         'none', 'quiet',    'mat',        false, array['shoulder']),
    ('forward-lunge',                 'low',  'quiet',    'two_metres', true,  array['knee']),
    ('reverse-lunge',                 'low',  'quiet',    'two_metres', true,  array['knee']),
    ('wall-sit',                      'none', 'quiet',    'mat',        false, array['knee']),
    ('incline-push-up',               'none', 'quiet',    'mat',        false, array['wrist']),
    ('knee-push-up',                  'none', 'quiet',    'mat',        false, array['wrist']),
    ('mountain-climber',              'low',  'moderate', 'mat',        false, array['shoulder', 'wrist']),
    ('jumping-jack',                  'high', 'loud',     'two_metres', false, array['ankle', 'knee']),
    ('high-knees',                    'high', 'loud',     'mat',        false, array['ankle', 'knee']),
    ('bird-dog',                      'none', 'quiet',    'mat',        true,  array[]::text[]),
    ('dead-bug',                      'none', 'quiet',    'mat',        true,  array[]::text[]),
    ('side-plank',                    'none', 'quiet',    'mat',        true,  array['shoulder']),
    ('superman-hold',                 'none', 'quiet',    'mat',        false, array['lower_back']),
    ('calf-raise',                    'none', 'quiet',    'mat',        false, array['ankle']),
    ('step-up',                       'low',  'moderate', 'mat',        true,  array['knee']),
    ('hip-thrust',                    'none', 'quiet',    'mat',        false, array[]::text[]),
    ('dumbbell-romanian-deadlift',    'none', 'quiet',    'mat',        false, array['lower_back']),
    ('dumbbell-goblet-squat',         'none', 'quiet',    'mat',        false, array['knee']),
    ('dumbbell-shoulder-press',       'none', 'quiet',    'mat',        false, array['shoulder']),
    ('dumbbell-bent-over-row',        'none', 'quiet',    'mat',        false, array['lower_back']),
    ('dumbbell-biceps-curl',          'none', 'quiet',    'mat',        false, array[]::text[]),
    ('dumbbell-triceps-kickback',     'none', 'quiet',    'mat',        false, array[]::text[]),
    ('resistance-band-row',           'none', 'quiet',    'mat',        false, array[]::text[]),
    ('resistance-band-lateral-raise', 'none', 'quiet',    'mat',        false, array['shoulder']),
    ('kettlebell-swing',              'low',  'moderate', 'two_metres', false, array['lower_back']),
    ('pull-up',                       'none', 'quiet',    'mat',        false, array['shoulder']),
    ('jump-rope-basic-bounce',        'high', 'loud',     'large',      false, array['ankle', 'knee'])
  ) as t(slug, impact, noise, space, per_side, joints)
  where t.slug = p_slug
$$;

-- 2. §A tags on the release ------------------------------------------------------------------------------------
alter table public.exercise_releases
  add column impact public.impact_level,
  add column noise public.noise_level,
  add column space public.space_need,
  add column per_side boolean,
  add column pregnancy_safe boolean;

comment on column public.exercise_releases.impact is 'RFC-0001 §A: high = both feet leave the floor.';
comment on column public.exercise_releases.noise is 'RFC-0001 §A: loud = audible to a downstairs neighbour.';
comment on column public.exercise_releases.per_side is 'RFC-0001 §A: the target is done on each side.';
comment on column public.exercise_releases.pregnancy_safe is
  'RFC-0001 §A: null = not reviewed; only a physiotherapist review sets true/false (the import refuses a value without physio_reviewed_by). Describes the exercise, never a user.';

alter table public.exercise_releases disable trigger trg_exercise_releases_guard;
alter table public.exercise_releases disable trigger trg_exercise_releases_updated_at;
update public.exercise_releases r
set impact = (m.tags ->> 'impact')::public.impact_level,
    noise = (m.tags ->> 'noise')::public.noise_level,
    space = (m.tags ->> 'space')::public.space_need,
    per_side = (m.tags ->> 'per_side')::boolean
from (select x.id as exercise_id, private.exercise_v1_tags(x.slug) as tags from public.exercises x) m
where m.exercise_id = r.exercise_id and m.tags is not null;
alter table public.exercise_releases enable trigger trg_exercise_releases_guard;
alter table public.exercise_releases enable trigger trg_exercise_releases_updated_at;

do $$
declare
  v_bad text;
begin
  select string_agg(distinct x.slug, ', ') into v_bad
  from public.exercise_releases r join public.exercises x on x.id = r.exercise_id
  where r.impact is null or r.noise is null or r.space is null or r.per_side is null;
  if v_bad is not null then
    raise exception 'CNT3a backfill: exercise releases without a reviewed tag mapping: %', v_bad;
  end if;
end $$;

alter table public.exercise_releases
  alter column impact set not null,
  alter column noise set not null,
  alter column space set not null,
  alter column per_side set not null;

-- 3. §A joint loads ------------------------------------------------------------------------------------------
create table public.exercise_joint_loads (
  exercise_release_id uuid not null references public.exercise_releases (id) on delete cascade,
  joint public.joint_area not null,
  primary key (exercise_release_id, joint)
);
create index exercise_joint_loads_joint_idx on public.exercise_joint_loads (joint);

insert into public.exercise_joint_loads (exercise_release_id, joint)
select r.id, j.joint::public.joint_area
from public.exercise_releases r
join public.exercises x on x.id = r.exercise_id
cross join lateral jsonb_array_elements_text(private.exercise_v1_tags(x.slug) -> 'joint_loads') as j(joint);

-- 4. §B typed relations ----------------------------------------------------------------------------------------
create table public.exercise_relations (
  exercise_release_id uuid not null references public.exercise_releases (id) on delete cascade,
  relation_kind public.exercise_relation_kind not null,
  related_exercise_id uuid not null references public.exercises (id) on delete restrict,
  sort_order smallint not null check (sort_order >= 1),
  primary key (exercise_release_id, relation_kind, related_exercise_id),
  unique (exercise_release_id, relation_kind, sort_order)
);
create index exercise_relations_related_idx on public.exercise_relations (related_exercise_id);

insert into public.exercise_relations (exercise_release_id, relation_kind, related_exercise_id, sort_order)
select a.exercise_release_id, 'similar', a.alternative_exercise_id, a.sort_order
from public.exercise_alternatives a;

-- 5. §F translation fields and review provenance (amendment 2: breathing_cue) ---------------------------------
alter table public.exercise_translations
  add column breathing_cue text check (breathing_cue is null or char_length(breathing_cue) between 1 and 200),
  add column common_mistakes text[] not null default '{}'::text[] check (cardinality(common_mistakes) <= 5),
  add column search_aliases text[] not null default '{}'::text[] check (cardinality(search_aliases) <= 5),
  add column coach_reviewed_by text check (coach_reviewed_by is null or char_length(coach_reviewed_by) between 1 and 120),
  add column coach_reviewed_at timestamptz,
  add column physio_reviewed_by text check (physio_reviewed_by is null or char_length(physio_reviewed_by) between 1 and 120),
  add column physio_reviewed_at timestamptz,
  add constraint exercise_translations_coach_review_pair_ck
    check ((coach_reviewed_by is null) = (coach_reviewed_at is null)),
  add constraint exercise_translations_physio_review_pair_ck
    check ((physio_reviewed_by is null) = (physio_reviewed_at is null));

-- 6. Guards ------------------------------------------------------------------------------------------------
-- The 20260902190006 body plus the two new children.
create or replace function private.child_release_status(p_table text, p_row jsonb)
returns public.release_status
language plpgsql
stable
set search_path = ''
as $$
declare
  v_status public.release_status;
begin
  if p_table in ('exercise_translations', 'exercise_equipment', 'exercise_muscles', 'exercise_alternatives', 'exercise_media',
                 'exercise_joint_loads', 'exercise_relations') then
    select r.status into v_status from public.exercise_releases r where r.id = (p_row ->> 'exercise_release_id')::uuid;
  elsif p_table in ('program_translations', 'program_days', 'program_release_entitlements') then
    select r.status into v_status from public.program_releases r where r.id = (p_row ->> 'program_release_id')::uuid;
  elsif p_table in ('workout_release_translations', 'workout_blocks') then
    select r.status into v_status from public.workout_releases r where r.id = (p_row ->> 'workout_release_id')::uuid;
  elsif p_table = 'workout_items' then
    select r.status into v_status
    from public.workout_blocks b
    join public.workout_releases r on r.id = b.workout_release_id
    where b.id = (p_row ->> 'workout_block_id')::uuid;
  else
    raise exception 'guard_release_child: unsupported table %', p_table;
  end if;
  return v_status;
end $$;

-- No self-reference, as for alternatives (ALTERNATIVE_INVALID, RFC-0001 §B).
create or replace function private.validate_exercise_relation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.related_exercise_id = (select r.exercise_id from public.exercise_releases r where r.id = new.exercise_release_id) then
    perform private.api_error('ALTERNATIVE_INVALID', 'P0001',
      jsonb_build_object('exercise_release_id', new.exercise_release_id, 'related_exercise_id', new.related_exercise_id,
                         'relation_kind', new.relation_kind));
  end if;
  return new;
end $$;

create trigger trg_exercise_joint_loads_guard
  before insert or update or delete on public.exercise_joint_loads
  for each row execute function private.guard_release_child();
create trigger trg_exercise_relations_guard
  before insert or update or delete on public.exercise_relations
  for each row execute function private.guard_release_child();
create trigger trg_exercise_relations_validate
  before insert or update on public.exercise_relations
  for each row execute function private.validate_exercise_relation();

-- 7. RLS, grants and policies (ACCESS_MATRIX: read-only, non-draft only) -------------------------------------
alter table public.exercise_joint_loads enable row level security;
alter table public.exercise_relations enable row level security;

revoke all on table public.exercise_joint_loads, public.exercise_relations from public, anon, authenticated;
grant select on table public.exercise_joint_loads, public.exercise_relations to authenticated;

create policy exercise_joint_loads_select_released on public.exercise_joint_loads
  for select to authenticated using (exists (
    select 1 from public.exercise_releases r
    where r.id = exercise_joint_loads.exercise_release_id and r.status <> 'draft'));
create policy exercise_relations_select_released on public.exercise_relations
  for select to authenticated using (exists (
    select 1 from public.exercise_releases r
    where r.id = exercise_relations.exercise_release_id and r.status <> 'draft'));

-- 8. Per-schema default privileges cannot remove the built-in PUBLIC EXECUTE grant (S06-D06).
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
