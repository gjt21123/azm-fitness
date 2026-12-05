-- AZM execution and progress source data: enrollments, sessions, snapshots and set logs
-- (ADR-0004; S04-D06, S04-D10, S04-D11, S04-D16, S04-D19). Writes happen only through RPCs.

create table public.program_enrollments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  client_enrollment_id uuid not null,
  program_release_id uuid not null references public.program_releases (id) on delete restrict,
  status public.enrollment_status not null default 'active',
  started_on date not null,
  completed_at timestamptz,
  abandoned_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, client_enrollment_id),
  check (
    (status = 'active' and completed_at is null and abandoned_at is null)
    or (status = 'completed' and completed_at is not null and abandoned_at is null)
    or (status = 'abandoned' and abandoned_at is not null and completed_at is null))
);
create unique index program_enrollments_one_active_uidx
  on public.program_enrollments (user_id) where status = 'active';
create index program_enrollments_user_status_idx on public.program_enrollments (user_id, status);
create index program_enrollments_release_idx on public.program_enrollments (program_release_id);

create table public.workout_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  client_session_id uuid not null,
  enrollment_id uuid not null references public.program_enrollments (id) on delete cascade,
  program_day_id uuid not null references public.program_days (id) on delete restrict,
  workout_release_id uuid not null references public.workout_releases (id) on delete restrict,
  status public.session_status not null default 'active',
  started_at timestamptz not null,
  finished_at timestamptz,
  finished_local_date date,
  active_duration_seconds integer check (active_duration_seconds is null or active_duration_seconds between 0 and 86400),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, client_session_id),
  check (finished_at is null or (finished_at >= started_at and finished_at <= started_at + interval '24 hours')),
  check (
    (status = 'active' and finished_at is null and finished_local_date is null and active_duration_seconds is null)
    or (status = 'completed' and finished_at is not null and finished_local_date is not null and active_duration_seconds is not null)
    or (status = 'abandoned' and finished_at is not null and finished_local_date is null and active_duration_seconds is null))
);
create unique index workout_sessions_one_active_uidx
  on public.workout_sessions (user_id) where status = 'active';
create index workout_sessions_user_started_idx on public.workout_sessions (user_id, started_at desc);
create index workout_sessions_enrollment_day_idx on public.workout_sessions (enrollment_id, program_day_id, status);
create index workout_sessions_day_idx on public.workout_sessions (program_day_id);
create index workout_sessions_release_idx on public.workout_sessions (workout_release_id);

create table public.session_exercises (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.workout_sessions (id) on delete cascade,
  sort_order smallint not null check (sort_order >= 1),
  workout_item_id uuid not null references public.workout_items (id) on delete restrict,
  prescribed_exercise_release_id uuid not null references public.exercise_releases (id) on delete restrict,
  exercise_release_id uuid not null references public.exercise_releases (id) on delete restrict,
  substitution_reason text check (substitution_reason is null or char_length(substitution_reason) <= 200),
  prescription jsonb not null,
  created_at timestamptz not null default now(),
  unique (session_id, sort_order),
  check (exercise_release_id = prescribed_exercise_release_id or substitution_reason is not null),
  check (prescription ? 'snapshot_version' and prescription ? 'block' and prescription ? 'item')
);
create index session_exercises_session_idx on public.session_exercises (session_id);
create index session_exercises_item_idx on public.session_exercises (workout_item_id);
create index session_exercises_release_idx on public.session_exercises (exercise_release_id);
create index session_exercises_prescribed_idx on public.session_exercises (prescribed_exercise_release_id);

create table public.set_logs (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.workout_sessions (id) on delete cascade,
  session_exercise_id uuid not null references public.session_exercises (id) on delete cascade,
  client_set_id uuid not null,
  round_number smallint not null default 1 check (round_number between 1 and 50),
  set_number smallint not null check (set_number between 1 and 99),
  completion_state public.set_completion_state not null,
  reps smallint check (reps is null or reps between 0 and 1000),
  duration_seconds integer check (duration_seconds is null or duration_seconds between 0 and 86400),
  distance_metres numeric(9, 2) check (distance_metres is null or distance_metres between 0 and 100000),
  load_kg numeric(6, 2) check (load_kg is null or load_kg between 0 and 1000),
  rpe numeric(3, 1) check (rpe is null or (rpe between 1 and 10 and (rpe * 2) = floor(rpe * 2))),
  performed_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (session_id, client_set_id),
  unique (session_exercise_id, round_number, set_number),
  check (completion_state = 'skipped' or reps is not null or duration_seconds is not null or distance_metres is not null)
);
create index set_logs_session_idx on public.set_logs (session_id);
create index set_logs_session_exercise_idx on public.set_logs (session_exercise_id);

create trigger trg_program_enrollments_updated_at
  before update on public.program_enrollments
  for each row execute function private.set_updated_at();
create trigger trg_workout_sessions_updated_at
  before update on public.workout_sessions
  for each row execute function private.set_updated_at();
create trigger trg_set_logs_updated_at
  before update on public.set_logs
  for each row execute function private.set_updated_at();

-- RLS, grants and policies (docs/architecture/ACCESS_MATRIX.md): read own rows; no direct writes.
alter table public.program_enrollments enable row level security;
alter table public.workout_sessions enable row level security;
alter table public.session_exercises enable row level security;
alter table public.set_logs enable row level security;

revoke all on table public.program_enrollments, public.workout_sessions, public.session_exercises, public.set_logs
  from public, anon, authenticated;
grant select on table public.program_enrollments, public.workout_sessions, public.session_exercises, public.set_logs
  to authenticated;

create policy program_enrollments_select_own on public.program_enrollments
  for select to authenticated using (user_id = (select auth.uid()));
create policy workout_sessions_select_own on public.workout_sessions
  for select to authenticated using (user_id = (select auth.uid()));
create policy session_exercises_select_own on public.session_exercises
  for select to authenticated using (exists (
    select 1 from public.workout_sessions s
    where s.id = session_exercises.session_id and s.user_id = (select auth.uid())));
create policy set_logs_select_own on public.set_logs
  for select to authenticated using (exists (
    select 1 from public.workout_sessions s
    where s.id = set_logs.session_id and s.user_id = (select auth.uid())));
