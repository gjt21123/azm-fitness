-- AZM identity and private user data: profiles, goals/equipment selections, legal document
-- versions, append-only consents and optional body measurements (S04-D07, S04-D08, S04-D09, S04-D17).

create table public.legal_document_versions (
  id uuid primary key default gen_random_uuid(),
  document_kind public.legal_document_kind not null,
  locale public.locale_code not null,
  version_label text not null check (char_length(version_label) between 1 and 40),
  content_sha256 text not null check (content_sha256 ~ '^[0-9a-f]{64}$'),
  source_url text,
  effective_from timestamptz not null,
  is_current boolean not null default false,
  created_at timestamptz not null default now(),
  unique (document_kind, locale, version_label)
);
create unique index legal_document_versions_current_uidx
  on public.legal_document_versions (document_kind, locale) where is_current;

create table public.profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  display_name text check (display_name is null or char_length(display_name) between 1 and 60),
  locale public.locale_code not null default 'ar',
  timezone text not null default 'Asia/Riyadh',
  unit_system public.unit_system not null default 'metric',
  fitness_level public.fitness_level,
  training_days_per_week smallint check (training_days_per_week is null or training_days_per_week between 1 and 7),
  preferred_session_duration_seconds integer
    check (preferred_session_duration_seconds is null or preferred_session_duration_seconds between 300 and 7200),
  onboarding_completed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.user_goals (
  user_id uuid not null references auth.users (id) on delete cascade,
  goal_id uuid not null references public.goals (id) on delete restrict,
  created_at timestamptz not null default now(),
  primary key (user_id, goal_id)
);
create index user_goals_goal_idx on public.user_goals (goal_id);

create table public.user_equipment (
  user_id uuid not null references auth.users (id) on delete cascade,
  equipment_id uuid not null references public.equipment (id) on delete restrict,
  created_at timestamptz not null default now(),
  primary key (user_id, equipment_id)
);
create index user_equipment_equipment_idx on public.user_equipment (equipment_id);

create table public.user_consents (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  legal_document_version_id uuid not null references public.legal_document_versions (id) on delete restrict,
  accepted_at timestamptz not null default now(),
  unique (user_id, legal_document_version_id)
);
create index user_consents_version_idx on public.user_consents (legal_document_version_id);

create table public.body_measurements (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  client_measurement_id uuid not null,
  measured_at timestamptz not null,
  weight_kg numeric(6, 2) check (weight_kg is null or (weight_kg > 0 and weight_kg < 500)),
  height_m numeric(4, 3) check (height_m is null or height_m between 0.5 and 2.8),
  waist_m numeric(4, 3) check (waist_m is null or waist_m between 0.3 and 3.0),
  body_fat_percent numeric(4, 1) check (body_fat_percent is null or body_fat_percent between 1 and 75),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, client_measurement_id),
  check (weight_kg is not null or height_m is not null or waist_m is not null or body_fat_percent is not null)
);
create index body_measurements_user_measured_idx on public.body_measurements (user_id, measured_at desc);

-- Helpers and triggers.
create or replace function private.has_required_consents(p_user uuid)
returns boolean
language sql
stable
set search_path = ''
as $$
  select not exists (
    select 1
    from unnest(array['terms', 'privacy', 'health_notice', 'age_eligibility']::public.legal_document_kind[]) as k (kind)
    where not exists (
      select 1
      from public.user_consents uc
      join public.legal_document_versions v on v.id = uc.legal_document_version_id
      where uc.user_id = p_user and v.document_kind = k.kind and v.is_current));
$$;

-- SECURITY DEFINER so that the trigger, which fires as the authenticated user, may call
-- private helpers and read consent evidence; it validates only the row of the caller,
-- which RLS already pins to auth.uid() (S06-D03).
create or replace function private.validate_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_missing text[] := '{}'::text[];
  v_missing_kinds text[];
begin
  if new.timezone is null or not exists (select 1 from pg_catalog.pg_timezone_names z where z.name = new.timezone) then
    perform private.api_error('PROFILE_TIMEZONE_INVALID', 'PT422', jsonb_build_object('timezone', new.timezone));
  end if;

  new.display_name := nullif(btrim(new.display_name), '');

  if tg_op = 'UPDATE' and old.onboarding_completed_at is not null then
    if new.onboarding_completed_at is null then
      perform private.api_error('PROFILE_INVALID', 'PT422', jsonb_build_object('field', 'onboarding_completed_at'));
    end if;
    new.onboarding_completed_at := old.onboarding_completed_at;
  elsif new.onboarding_completed_at is not null then
    select array_agg(k.kind::text order by k.kind)
      into v_missing_kinds
    from unnest(array['terms', 'privacy', 'health_notice', 'age_eligibility']::public.legal_document_kind[]) as k (kind)
    where not exists (
      select 1
      from public.user_consents uc
      join public.legal_document_versions v on v.id = uc.legal_document_version_id
      where uc.user_id = new.user_id and v.document_kind = k.kind and v.is_current);
    if v_missing_kinds is not null then
      perform private.api_error('CONSENTS_MISSING', 'PT412', jsonb_build_object('missing_kinds', to_jsonb(v_missing_kinds)));
    end if;
    if new.fitness_level is null then
      v_missing := array_append(v_missing, 'fitness_level');
    end if;
    if new.training_days_per_week is null then
      v_missing := array_append(v_missing, 'training_days_per_week');
    end if;
    if not exists (select 1 from public.user_goals g where g.user_id = new.user_id) then
      v_missing := array_append(v_missing, 'goal');
    end if;
    if cardinality(v_missing) > 0 then
      perform private.api_error('ONBOARDING_INCOMPLETE', 'PT412', jsonb_build_object('missing', to_jsonb(v_missing)));
    end if;
    new.onboarding_completed_at := now();
  end if;

  return new;
end $$;

-- Runs as the inserting user (no private helper call, so no USAGE on private is needed).
create or replace function private.validate_consent()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if not exists (
    select 1 from public.legal_document_versions v
    where v.id = new.legal_document_version_id and v.is_current) then
    raise exception using errcode = 'PT422', message = 'CONSENT_VERSION_NOT_CURRENT',
      detail = jsonb_build_object('legal_document_version_id', new.legal_document_version_id)::text;
  end if;
  return new;
end $$;

create trigger trg_profiles_validate
  before insert or update on public.profiles
  for each row execute function private.validate_profile();
create trigger trg_profiles_updated_at
  before update on public.profiles
  for each row execute function private.set_updated_at();
create trigger trg_user_consents_validate
  before insert on public.user_consents
  for each row execute function private.validate_consent();
create trigger trg_body_measurements_updated_at
  before update on public.body_measurements
  for each row execute function private.set_updated_at();

-- RLS, grants and policies (docs/architecture/ACCESS_MATRIX.md).
alter table public.legal_document_versions enable row level security;
alter table public.profiles enable row level security;
alter table public.user_goals enable row level security;
alter table public.user_equipment enable row level security;
alter table public.user_consents enable row level security;
alter table public.body_measurements enable row level security;

revoke all on table public.legal_document_versions, public.profiles, public.user_goals, public.user_equipment,
  public.user_consents, public.body_measurements from public, anon, authenticated;

grant select on table public.legal_document_versions to authenticated;
create policy legal_document_versions_select_authenticated on public.legal_document_versions
  for select to authenticated using (true);

grant select on table public.profiles to authenticated;
grant insert (user_id, display_name, locale, timezone, unit_system, fitness_level, training_days_per_week,
  preferred_session_duration_seconds, onboarding_completed_at) on table public.profiles to authenticated;
grant update (user_id, display_name, locale, timezone, unit_system, fitness_level, training_days_per_week,
  preferred_session_duration_seconds, onboarding_completed_at) on table public.profiles to authenticated;
create policy profiles_select_own on public.profiles
  for select to authenticated using (user_id = (select auth.uid()));
create policy profiles_insert_own on public.profiles
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy profiles_update_own on public.profiles
  for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

grant select, delete on table public.user_goals to authenticated;
grant insert (user_id, goal_id) on table public.user_goals to authenticated;
create policy user_goals_select_own on public.user_goals
  for select to authenticated using (user_id = (select auth.uid()));
create policy user_goals_insert_own on public.user_goals
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy user_goals_delete_own on public.user_goals
  for delete to authenticated using (user_id = (select auth.uid()));

grant select, delete on table public.user_equipment to authenticated;
grant insert (user_id, equipment_id) on table public.user_equipment to authenticated;
create policy user_equipment_select_own on public.user_equipment
  for select to authenticated using (user_id = (select auth.uid()));
create policy user_equipment_insert_own on public.user_equipment
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy user_equipment_delete_own on public.user_equipment
  for delete to authenticated using (user_id = (select auth.uid()));

grant select on table public.user_consents to authenticated;
grant insert (user_id, legal_document_version_id) on table public.user_consents to authenticated;
create policy user_consents_select_own on public.user_consents
  for select to authenticated using (user_id = (select auth.uid()));
create policy user_consents_insert_own on public.user_consents
  for insert to authenticated with check (user_id = (select auth.uid()));

grant select, delete on table public.body_measurements to authenticated;
grant insert (user_id, client_measurement_id, measured_at, weight_kg, height_m, waist_m, body_fat_percent)
  on table public.body_measurements to authenticated;
grant update (user_id, client_measurement_id, measured_at, weight_kg, height_m, waist_m, body_fat_percent)
  on table public.body_measurements to authenticated;
create policy body_measurements_select_own on public.body_measurements
  for select to authenticated using (user_id = (select auth.uid()));
create policy body_measurements_insert_own on public.body_measurements
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy body_measurements_update_own on public.body_measurements
  for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy body_measurements_delete_own on public.body_measurements
  for delete to authenticated using (user_id = (select auth.uid()));

-- Revoke the built-in PUBLIC EXECUTE from every private function (per-schema default privileges cannot do this).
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
