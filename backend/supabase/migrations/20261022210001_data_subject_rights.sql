-- SB3a: PDPL data-subject rights (RFC-0005 §I.1, accepted 2026-10-22 as D-042).
--
--   1. Enum public.consent_change_kind and the append-only table public.user_consent_changes (select-own
--      only; no client write grant). Unique per (user_id, client_change_id, consent_id), because one
--      withdrawal writes one row per in-force grant of the kind (SB3a-D02).
--   2. private.consent_in_force(), private.has_required_consents() redefined to require an in-force grant,
--      and private.validate_profile() redefined to use it (body otherwise identical to 20260902190004).
--   3. private.destroy_training_records(): the caller's enrolments, sessions and body measurements.
--   4. private.data_rights_limits(), the configurable constants (RFC-0005 Q-11; change them by a forward
--      migration): 3 exports and 20 consent changes per rolling 24 hours, a 20 MB export cap.
--   5. private.data_export_requests (no grant), private.purge_export_requests() and the pg_cron job
--      azm_purge_export_requests (named, so a replay replaces it).
--   6. public.change_consent(), public.delete_training_history(), public.export_my_data(): security
--      definer, search_path '', executable by authenticated only (P-005 goes from nine to twelve).
--   7. public.start_workout() and public.enroll_in_program() redefined with the in-force consent gate after
--      their idempotent replay step (RFC-0005 §C.3; SB3a-D04). start_free_workout already has the gate
--      (its step 4 calls has_required_consents) and is not redefined.
--   8. The private revoke sweep (S06-D06).
--
-- Rollback is a forward fix (RFC-0005 §I.1): revoke execute on the three RPCs, or redefine
-- has_required_consents to ignore user_consent_changes. Destroyed training records cannot be restored.

-- 1. The change log ------------------------------------------------------------------------------------------
create type public.consent_change_kind as enum ('withdrawn', 'renewed');

create table public.user_consent_changes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  consent_id uuid not null references public.user_consents (id) on delete cascade,
  client_change_id uuid not null,
  sequence_number integer not null check (sequence_number >= 1),
  change public.consent_change_kind not null,
  changed_at timestamptz not null default now(),
  constraint user_consent_changes_client_key unique (user_id, client_change_id, consent_id),
  constraint user_consent_changes_sequence_key unique (consent_id, sequence_number)
);
create index user_consent_changes_user_idx on public.user_consent_changes (user_id, changed_at);

comment on table public.user_consent_changes is
  'RFC-0005 §C.3: append-only withdrawals and renewals of a user_consents grant. Written only by '
  'public.change_consent(); kept while the account exists and cascaded away with it (D-039).';

alter table public.user_consent_changes enable row level security;
revoke all on table public.user_consent_changes from public, anon, authenticated;
grant select on table public.user_consent_changes to authenticated;
create policy user_consent_changes_select_own on public.user_consent_changes
  for select to authenticated using (user_id = (select auth.uid()));

-- 2. Consent in force ----------------------------------------------------------------------------------------
-- A grant is in force when its version is current and it has no change row, or its latest change is `renewed`.
create or replace function private.consent_in_force(p_consent_id uuid)
returns boolean
language sql
stable
set search_path = ''
as $$
  select exists (
    select 1
    from public.user_consents uc
    join public.legal_document_versions v on v.id = uc.legal_document_version_id
    where uc.id = p_consent_id
      and v.is_current
      and coalesce((
        select c.change from public.user_consent_changes c
        where c.consent_id = uc.id
        order by c.sequence_number desc
        limit 1), 'renewed') = 'renewed');
$$;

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
      where uc.user_id = p_user and v.document_kind = k.kind and v.is_current
        and private.consent_in_force(uc.id)));
$$;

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
      where uc.user_id = new.user_id and v.document_kind = k.kind and v.is_current
        and private.consent_in_force(uc.id));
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

-- 3. Destruction of training and body records (RFC-0005 §B.3) -----------------------------------------------
-- Sessions first (cascading session_exercises, set_logs, session_feedback), then enrolments (cascading the
-- adjustments), then body measurements. Keeps profiles, goals, equipment, consents and their changes, and
-- entitlement grants. Called by change_consent() and delete_training_history() only.
create or replace function private.destroy_training_records(p_user uuid)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_sessions integer;
  v_enrollments integer;
  v_body integer;
begin
  delete from public.workout_sessions s where s.user_id = p_user;
  get diagnostics v_sessions = row_count;
  delete from public.program_enrollments e where e.user_id = p_user;
  get diagnostics v_enrollments = row_count;
  delete from public.body_measurements b where b.user_id = p_user;
  get diagnostics v_body = row_count;
  return jsonb_build_object('enrollments', v_enrollments, 'sessions', v_sessions, 'body_measurements', v_body);
end $$;

-- 4. Configurable limits (RFC-0005 §D.5, §F.4, Q-11) ---------------------------------------------------------
create or replace function private.data_rights_limits()
returns jsonb
language sql
immutable
set search_path = ''
as $$
  select jsonb_build_object(
    'window_seconds', 86400,
    'exports_per_window', 3,
    'consent_changes_per_window', 20,
    'export_limit_bytes', 20971520);
$$;

-- 5. Export requests and their purge -------------------------------------------------------------------------
create table private.data_export_requests (
  user_id uuid not null references auth.users (id) on delete cascade,
  client_request_id uuid not null,
  requested_at timestamptz not null default now(),
  primary key (user_id, client_request_id)
);
create index data_export_requests_requested_idx on private.data_export_requests (requested_at);

comment on table private.data_export_requests is
  'RFC-0005 §D.5: the caller''s export request times for the per-user rate limit. Holds at most one '
  'window: export_my_data() purges the caller''s older rows and azm_purge_export_requests everyone''s.';

alter table private.data_export_requests enable row level security;
revoke all on table private.data_export_requests from public, anon, authenticated;

create or replace function private.purge_export_requests(p_now timestamptz default now())
returns integer
language plpgsql
set search_path = ''
as $$
declare
  v_deleted integer;
begin
  delete from private.data_export_requests r
  where r.requested_at <= p_now - make_interval(secs => (private.data_rights_limits() ->> 'window_seconds')::integer);
  get diagnostics v_deleted = row_count;
  return v_deleted;
end $$;

-- `cron.schedule` with a name replaces an existing job of that name, so a replay is a no-op.
select cron.schedule('azm_purge_export_requests', '29 3 * * *', 'select private.purge_export_requests()');

-- 6a. change_consent (RFC-0005 §C.4) -------------------------------------------------------------------------
create or replace function public.change_consent(
  p_client_change_id uuid,
  p_document_kind public.legal_document_kind,
  p_change public.consent_change_kind,
  p_confirm text default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_limits jsonb := private.data_rights_limits();
  v_window interval := make_interval(secs => (private.data_rights_limits() ->> 'window_seconds')::integer);
  v_row public.user_consent_changes%rowtype;
  v_mismatch boolean;
  v_kind public.legal_document_kind;
  v_count integer;
  v_oldest timestamptz;
  v_consent uuid;
  v_version uuid;
  v_locale public.locale_code;
  v_deleted jsonb;
  v_ids uuid[];
begin
  -- 1. Caller.
  if v_user is null or not exists (select 1 from auth.users u where u.id = v_user) then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  -- 2. Arguments.
  if p_client_change_id is null or p_document_kind is null or p_change is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field',
      case when p_client_change_id is null then 'p_client_change_id'
           when p_document_kind is null then 'p_document_kind' else 'p_change' end));
  end if;

  -- Serialise the caller's changes (two devices): lock every consent row the caller holds.
  perform 1 from public.user_consents uc where uc.user_id = v_user order by uc.id for update;

  -- 3. Replay on (user_id, client_change_id).
  select c.* into v_row from public.user_consent_changes c
  where c.user_id = v_user and c.client_change_id = p_client_change_id
  order by c.changed_at, c.id limit 1;
  if found then
    select bool_or(c.change <> p_change or v.document_kind <> p_document_kind) into v_mismatch
    from public.user_consent_changes c
    join public.user_consents uc on uc.id = c.consent_id
    join public.legal_document_versions v on v.id = uc.legal_document_version_id
    where c.user_id = v_user and c.client_change_id = p_client_change_id;
    if v_mismatch then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_row.id));
    end if;
    return jsonb_build_object('change_id', v_row.id, 'client_change_id', v_row.client_change_id,
      'consent_id', v_row.consent_id, 'document_kind', p_document_kind, 'change', v_row.change,
      'changed_at', v_row.changed_at, 'created', false, 'deleted', null);
  end if;

  -- 4. Only the health notice is withdrawable without deleting the account (RFC-0005 §C.2).
  if p_document_kind <> 'health_notice' then
    perform private.api_error('CONSENT_STATE_INVALID', 'PT422',
      jsonb_build_object('document_kind', p_document_kind, 'reason', 'not_withdrawable'));
  end if;
  v_kind := p_document_kind;

  if p_change = 'withdrawn' then
    -- 5. Withdrawal.
    if p_confirm is null or p_confirm <> 'WITHDRAW_HEALTH_NOTICE' then
      perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_confirm'));
    end if;
    select array_agg(uc.id order by uc.id) into v_ids
    from public.user_consents uc
    join public.legal_document_versions v on v.id = uc.legal_document_version_id
    where uc.user_id = v_user and v.document_kind = v_kind and private.consent_in_force(uc.id);
    if v_ids is null then
      perform private.api_error('CONSENT_STATE_INVALID', 'PT422',
        jsonb_build_object('document_kind', v_kind, 'reason', 'not_in_force'));
    end if;
  else
    -- 6. Renewal: nothing to do while a current grant of the kind is in force.
    select uc.id into v_consent
    from public.user_consents uc
    join public.legal_document_versions v on v.id = uc.legal_document_version_id
    where uc.user_id = v_user and v.document_kind = v_kind and private.consent_in_force(uc.id)
    order by uc.accepted_at desc limit 1;
    if found then
      return jsonb_build_object('change_id', null, 'client_change_id', p_client_change_id,
        'consent_id', v_consent, 'document_kind', v_kind, 'change', 'renewed',
        'changed_at', null, 'created', false, 'deleted', null);
    end if;
  end if;

  -- Rate limit (RFC-0005 §F.4): change rows written by the caller in the rolling window.
  select count(*), min(c.changed_at) into v_count, v_oldest
  from public.user_consent_changes c where c.user_id = v_user and c.changed_at > now() - v_window;
  if v_count >= (v_limits ->> 'consent_changes_per_window')::integer then
    perform private.api_error('RATE_LIMITED', 'PT429', jsonb_build_object('retry_after_seconds',
      greatest(1, ceil(extract(epoch from (v_oldest + v_window - now())))::integer)));
  end if;

  if p_change = 'withdrawn' then
    insert into public.user_consent_changes (user_id, consent_id, client_change_id, sequence_number, change)
    select v_user, x.id, p_client_change_id,
           coalesce((select max(c.sequence_number) from public.user_consent_changes c where c.consent_id = x.id), 0) + 1,
           'withdrawn'
    from unnest(v_ids) as x (id);
    v_deleted := private.destroy_training_records(v_user);
    select c.* into v_row from public.user_consent_changes c
    where c.user_id = v_user and c.client_change_id = p_client_change_id
    order by c.changed_at, c.id limit 1;
    return jsonb_build_object('change_id', v_row.id, 'client_change_id', p_client_change_id,
      'consent_id', v_row.consent_id, 'document_kind', v_kind, 'change', 'withdrawn',
      'changed_at', v_row.changed_at, 'created', true, 'deleted', v_deleted);
  end if;

  -- 6. Renewal of a withdrawn grant of a current version: the profile locale's first, then any locale.
  select p.locale into v_locale from public.profiles p where p.user_id = v_user;
  select uc.id into v_consent
  from public.user_consents uc
  join public.legal_document_versions v on v.id = uc.legal_document_version_id
  where uc.user_id = v_user and v.document_kind = v_kind and v.is_current
  order by (v.locale = v_locale) desc nulls last, uc.accepted_at desc
  limit 1;
  if found then
    insert into public.user_consent_changes (user_id, consent_id, client_change_id, sequence_number, change)
    values (v_user, v_consent, p_client_change_id,
            coalesce((select max(c.sequence_number) from public.user_consent_changes c where c.consent_id = v_consent), 0) + 1,
            'renewed')
    returning * into v_row;
    return jsonb_build_object('change_id', v_row.id, 'client_change_id', p_client_change_id,
      'consent_id', v_consent, 'document_kind', v_kind, 'change', 'renewed',
      'changed_at', v_row.changed_at, 'created', true, 'deleted', null);
  end if;

  -- No grant of a current version: accept the current version (the onboarding insert's row; the consent
  -- trigger still checks that it is current).
  select v.id into v_version
  from public.legal_document_versions v
  where v.document_kind = v_kind and v.is_current
  order by (v.locale = v_locale) desc nulls last, v.locale
  limit 1;
  if not found then
    perform private.api_error('CONSENT_STATE_INVALID', 'PT422',
      jsonb_build_object('document_kind', v_kind, 'reason', 'version_not_current'));
  end if;
  insert into public.user_consents (user_id, legal_document_version_id)
  values (v_user, v_version)
  on conflict (user_id, legal_document_version_id) do nothing
  returning id into v_consent;
  if v_consent is null then
    select uc.id into v_consent from public.user_consents uc where uc.user_id = v_user and uc.legal_document_version_id = v_version;
  end if;
  return jsonb_build_object('change_id', null, 'client_change_id', p_client_change_id,
    'consent_id', v_consent, 'document_kind', v_kind, 'change', 'renewed',
    'changed_at', null, 'created', true, 'deleted', null);
end $$;

revoke all on function public.change_consent(uuid, public.legal_document_kind, public.consent_change_kind, text) from public, anon;
grant execute on function public.change_consent(uuid, public.legal_document_kind, public.consent_change_kind, text) to authenticated;

-- 6b. delete_training_history (RFC-0005 §B.3) ----------------------------------------------------------------
create or replace function public.delete_training_history(p_confirm text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null or not exists (select 1 from auth.users u where u.id = v_user) then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_confirm is null or p_confirm <> 'DELETE_TRAINING_HISTORY' then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_confirm'));
  end if;
  return jsonb_build_object('deleted', private.destroy_training_records(v_user));
end $$;

revoke all on function public.delete_training_history(text) from public, anon;
grant execute on function public.delete_training_history(text) to authenticated;

-- 6c. export_my_data (RFC-0005 §D; contracts/backend/data-export.v1.md) -------------------------------------
-- Every read is predicated on v_user. Adding a user-owned table without reading it here fails T-204.
create or replace function public.export_my_data(p_client_request_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_limits jsonb := private.data_rights_limits();
  v_window interval := make_interval(secs => (private.data_rights_limits() ->> 'window_seconds')::integer);
  v_count integer;
  v_oldest timestamptz;
  v_locale public.locale_code;
  v_export jsonb;
  v_bytes integer;
begin
  if v_user is null or not exists (select 1 from auth.users u where u.id = v_user) then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_request_id is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_client_request_id'));
  end if;

  -- Timestamps in the file are UTC (data-export.v1.md); local to this transaction.
  perform set_config('TimeZone', 'UTC', true);

  -- Rate limit (RFC-0005 §D.5): purge the caller's expired rows; a replayed request id is free.
  delete from private.data_export_requests r where r.user_id = v_user and r.requested_at <= now() - v_window;
  if not exists (select 1 from private.data_export_requests r
                 where r.user_id = v_user and r.client_request_id = p_client_request_id) then
    select count(*), min(r.requested_at) into v_count, v_oldest
    from private.data_export_requests r where r.user_id = v_user;
    if v_count >= (v_limits ->> 'exports_per_window')::integer then
      perform private.api_error('RATE_LIMITED', 'PT429', jsonb_build_object('retry_after_seconds',
        greatest(1, ceil(extract(epoch from (v_oldest + v_window - now())))::integer)));
    end if;
    insert into private.data_export_requests (user_id, client_request_id) values (v_user, p_client_request_id)
    on conflict (user_id, client_request_id) do nothing;
  end if;

  select coalesce((select p.locale from public.profiles p where p.user_id = v_user), 'ar') into v_locale;

  select jsonb_build_object(
    'format', 'azm-data-export',
    'format_version', 1,
    'generated_at', now(),
    'user_id', v_user,
    'locale', v_locale,
    'account', (
      select jsonb_build_object('id', u.id, 'email', u.email, 'is_anonymous', u.is_anonymous,
        'created_at', u.created_at, 'last_sign_in_at', u.last_sign_in_at,
        'providers', coalesce((select jsonb_agg(distinct i.provider order by i.provider) from auth.identities i
                               where i.user_id = v_user), '[]'::jsonb))
      from auth.users u where u.id = v_user),
    'profile', (select to_jsonb(p) from public.profiles p where p.user_id = v_user),
    'goals', coalesce((
      select jsonb_agg(jsonb_build_object('code', g.code,
               'name', (select t.name from public.goal_translations t where t.goal_id = g.id
                        order by (t.locale = v_locale) desc, t.locale limit 1),
               'created_at', ug.created_at) order by g.code)
      from public.user_goals ug join public.goals g on g.id = ug.goal_id
      where ug.user_id = v_user), '[]'::jsonb),
    'equipment', coalesce((
      select jsonb_agg(jsonb_build_object('code', e.code,
               'name', (select t.name from public.equipment_translations t where t.equipment_id = e.id
                        order by (t.locale = v_locale) desc, t.locale limit 1),
               'created_at', ue.created_at) order by e.code)
      from public.user_equipment ue join public.equipment e on e.id = ue.equipment_id
      where ue.user_id = v_user), '[]'::jsonb),
    'consents', coalesce((
      select jsonb_agg(jsonb_build_object('consent_id', uc.id, 'document_kind', v.document_kind,
               'locale', v.locale, 'version_label', v.version_label, 'content_sha256', v.content_sha256,
               'source_url', v.source_url, 'accepted_at', uc.accepted_at, 'is_current_version', v.is_current,
               'in_force', private.consent_in_force(uc.id),
               'changes', coalesce((
                 select jsonb_agg(jsonb_build_object('change_id', c.id, 'client_change_id', c.client_change_id,
                          'sequence_number', c.sequence_number, 'change', c.change, 'changed_at', c.changed_at)
                        order by c.sequence_number)
                 from public.user_consent_changes c where c.consent_id = uc.id and c.user_id = v_user), '[]'::jsonb))
             order by uc.accepted_at, uc.id)
      from public.user_consents uc join public.legal_document_versions v on v.id = uc.legal_document_version_id
      where uc.user_id = v_user), '[]'::jsonb),
    'body_measurements', coalesce((
      select jsonb_agg(to_jsonb(b) order by b.measured_at, b.id)
      from public.body_measurements b where b.user_id = v_user), '[]'::jsonb),
    -- The grant's source reference column is excluded: it may hold a store purchase token (RFC-0005 §D.2).
    'entitlements', coalesce((
      select jsonb_agg(jsonb_build_object('grant_id', ug.id, 'entitlement_key', d.key, 'source_type', ug.source_type,
               'valid_from', ug.valid_from, 'valid_until', ug.valid_until, 'revoked_at', ug.revoked_at,
               'revoke_reason', ug.revoke_reason, 'created_at', ug.created_at) order by ug.created_at, ug.id)
      from public.user_entitlement_grants ug join public.entitlement_definitions d on d.id = ug.entitlement_id
      where ug.user_id = v_user), '[]'::jsonb),
    'enrollments', coalesce((
      select jsonb_agg(to_jsonb(e) || jsonb_build_object(
               'program_key', pg.slug,
               'program_title', (select t.title from public.program_translations t where t.program_release_id = e.program_release_id
                                 order by (t.locale = v_locale) desc, t.locale limit 1),
               'adjustments', coalesce((
                 select jsonb_agg(to_jsonb(a) order by a.sequence_number)
                 from public.program_enrollment_adjustments a where a.enrollment_id = e.id and a.user_id = v_user), '[]'::jsonb))
             order by e.created_at, e.id)
      from public.program_enrollments e
      join public.program_releases pr on pr.id = e.program_release_id
      join public.programs pg on pg.id = pr.program_id
      where e.user_id = v_user), '[]'::jsonb),
    'workout_sessions', coalesce((
      select jsonb_agg(to_jsonb(s) || jsonb_build_object(
               'workout_key', w.slug,
               'workout_title', (select t.title from public.workout_release_translations t where t.workout_release_id = s.workout_release_id
                                 order by (t.locale = v_locale) desc, t.locale limit 1),
               'feedback', (select to_jsonb(f) from public.session_feedback f where f.session_id = s.id and f.user_id = v_user),
               'exercises', coalesce((
                 select jsonb_agg(to_jsonb(x) || jsonb_build_object(
                          'exercise_key', (select ex.slug from public.exercise_releases er join public.exercises ex on ex.id = er.exercise_id
                                           where er.id = x.exercise_release_id),
                          'exercise_name', (select t.name from public.exercise_translations t where t.exercise_release_id = x.exercise_release_id
                                            order by (t.locale = v_locale) desc, t.locale limit 1),
                          'set_logs', coalesce((
                            select jsonb_agg(to_jsonb(l) order by l.round_number, l.set_number, l.id)
                            from public.set_logs l where l.session_exercise_id = x.id and l.session_id = s.id), '[]'::jsonb))
                        order by x.sort_order)
                 from public.session_exercises x where x.session_id = s.id), '[]'::jsonb))
             order by s.started_at, s.id)
      from public.workout_sessions s
      join public.workout_releases wr on wr.id = s.workout_release_id
      join public.workouts w on w.id = wr.workout_id
      where s.user_id = v_user), '[]'::jsonb),
    'export_requests', coalesce((
      select jsonb_agg(jsonb_build_object('client_request_id', r.client_request_id, 'requested_at', r.requested_at)
             order by r.requested_at, r.client_request_id)
      from private.data_export_requests r where r.user_id = v_user), '[]'::jsonb))
  into v_export;

  v_bytes := octet_length(v_export::text);
  if v_bytes > (v_limits ->> 'export_limit_bytes')::integer then
    perform private.api_error('PAYLOAD_TOO_LARGE', 'PT413', jsonb_build_object(
      'limit_bytes', (v_limits ->> 'export_limit_bytes')::integer, 'received_bytes', v_bytes));
  end if;
  return v_export;
end $$;

revoke all on function public.export_my_data(uuid) from public, anon;
grant execute on function public.export_my_data(uuid) to authenticated;

-- 7a. start_workout: the 20261021210001 body with the consent gate after the replay step ---------------------
create or replace function public.start_workout(
  p_client_session_id uuid,
  p_enrollment_id uuid,
  p_program_day_id uuid,
  p_started_at timestamptz,
  p_substitutions jsonb default '[]'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_sess public.workout_sessions%rowtype;
  v_active public.workout_sessions%rowtype;
  v_enr public.program_enrollments%rowtype;
  v_day public.program_days%rowtype;
  v_release public.program_releases%rowtype;
  v_adj public.program_enrollment_adjustments%rowtype;
  v_adjustment_id uuid;
  v_map jsonb;
  v_key text;
begin
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_session_id is null or p_enrollment_id is null or p_program_day_id is null or p_started_at is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'required_parameters'));
  end if;

  select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
  if found then
    -- FW1: `is distinct from`, because a free session's enrolment and day are null and `<>` would
    -- answer null, returning a free session as if it were this programme's (RFC-0003 §2.2, T-162).
    if v_sess.enrollment_id is distinct from p_enrollment_id or v_sess.program_day_id is distinct from p_program_day_id then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_sess.id));
    end if;
    return private.session_json(v_sess, false);
  end if;

  -- SB3a (RFC-0005 §C.3): the four consents must be in force; a withdrawn health notice stops new sessions.
  if not private.has_required_consents(v_user) then
    perform private.api_error('ONBOARDING_INCOMPLETE', 'PT412', jsonb_build_object('missing', jsonb_build_array('consents')));
  end if;

  select * into v_enr from public.program_enrollments e where e.id = p_enrollment_id and e.user_id = v_user;
  if not found then
    perform private.api_error('ENROLLMENT_NOT_FOUND', 'PT404', jsonb_build_object('enrollment_id', p_enrollment_id));
  end if;
  if v_enr.status <> 'active' then
    perform private.api_error('ENROLLMENT_NOT_ACTIVE', 'PT409', jsonb_build_object('enrollment_id', v_enr.id, 'status', v_enr.status));
  end if;

  select * into v_day from public.program_days d where d.id = p_program_day_id and d.program_release_id = v_enr.program_release_id;
  if not found then
    perform private.api_error('PROGRAM_DAY_NOT_FOUND', 'PT404', jsonb_build_object('program_day_id', p_program_day_id));
  end if;

  -- Access re-check on the pinned release (S14-D06): a retired release keeps serving the enrollment
  -- that pinned it; a draft cannot be enrolled, so RELEASE_NOT_AVAILABLE stays as a defensive guard.
  select * into v_release from public.program_releases pr where pr.id = v_enr.program_release_id;
  if not found or v_release.status not in ('published', 'retired') then
    perform private.api_error('RELEASE_NOT_AVAILABLE', 'PT404', jsonb_build_object('program_release_id', v_enr.program_release_id));
  end if;
  if exists (
      select 1 from public.program_release_entitlements pre
      where pre.program_release_id = v_enr.program_release_id
        and not private.has_effective_entitlement(v_user, pre.entitlement_id))
     and not private.free_access_active() then
    select d.key into v_key
    from public.program_release_entitlements pre
    join public.entitlement_definitions d on d.id = pre.entitlement_id
    where pre.program_release_id = v_enr.program_release_id;
    perform private.api_error('ENTITLEMENT_REQUIRED', 'PT403',
      jsonb_build_object('program_release_id', v_enr.program_release_id, 'entitlement_key', v_key));
  end if;

  select * into v_active from public.workout_sessions s where s.user_id = v_user and s.status = 'active';
  if found then
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_active.id, 'client_session_id', v_active.client_session_id));
  end if;

  if p_started_at < now() - interval '14 days' or p_started_at > now() + interval '5 minutes' then
    perform private.api_error('TIMESTAMP_OUT_OF_RANGE', 'PT422', jsonb_build_object('field', 'started_at'));
  end if;

  v_map := private.substitution_map(p_substitutions, v_day.workout_release_id);

  begin
    insert into public.workout_sessions (user_id, client_session_id, enrollment_id, program_day_id, workout_release_id, status, started_at)
    values (v_user, p_client_session_id, v_enr.id, v_day.id, v_day.workout_release_id, 'active', p_started_at)
    returning * into v_sess;
  exception when unique_violation then
    select * into v_sess from public.workout_sessions s where s.user_id = v_user and s.client_session_id = p_client_session_id;
    if found then
      if v_sess.enrollment_id is distinct from p_enrollment_id or v_sess.program_day_id is distinct from p_program_day_id then
        perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_sess.id));
      end if;
      return private.session_json(v_sess, false);
    end if;
    select * into v_active from public.workout_sessions s where s.user_id = v_user and s.status = 'active';
    perform private.api_error('SESSION_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('session_id', v_active.id, 'client_session_id', v_active.client_session_id));
  end;

  -- FB1 step 9: the level effective at p_started_at (RFC-0004 §C.4).
  select * into v_adj
  from public.program_enrollment_adjustments a
  where a.enrollment_id = v_enr.id and a.created_at <= p_started_at
  order by a.sequence_number desc
  limit 1;
  if found and v_adj.level <> 0 and private.adjustment_rule_usable(v_adj.rule_version) then
    v_adjustment_id := v_adj.id;
  end if;

  perform private.snapshot_session_exercises(v_sess.id, v_day.workout_release_id, v_map, v_adjustment_id);

  return private.session_json(v_sess, true);
end $$;

revoke all on function public.start_workout(uuid, uuid, uuid, timestamptz, jsonb) from public, anon;
grant execute on function public.start_workout(uuid, uuid, uuid, timestamptz, jsonb) to authenticated;

-- 7b. enroll_in_program: the 20260905180002 body with the consent gate after the replay step ---------------
-- Its onboarding check only looks at consents while onboarding is incomplete; a completed profile with a
-- withdrawn health notice is refused here (SB3a-D04).
create or replace function public.enroll_in_program(p_client_enrollment_id uuid, p_program_release_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_profile public.profiles%rowtype;
  v_enr public.program_enrollments%rowtype;
  v_active public.program_enrollments%rowtype;
  v_key text;
  v_missing text[] := '{}'::text[];
begin
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_client_enrollment_id is null or p_program_release_id is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field',
      case when p_client_enrollment_id is null then 'p_client_enrollment_id' else 'p_program_release_id' end));
  end if;

  select * into v_profile from public.profiles p where p.user_id = v_user;
  if not found or v_profile.onboarding_completed_at is null then
    if not private.has_required_consents(v_user) then
      v_missing := array_append(v_missing, 'consents');
    end if;
    if not exists (select 1 from public.user_goals g where g.user_id = v_user) then
      v_missing := array_append(v_missing, 'goal');
    end if;
    if v_profile.fitness_level is null then
      v_missing := array_append(v_missing, 'fitness_level');
    end if;
    if v_profile.training_days_per_week is null then
      v_missing := array_append(v_missing, 'training_days_per_week');
    end if;
    if cardinality(v_missing) = 0 then
      v_missing := array['onboarding_completed_at'];
    end if;
    perform private.api_error('ONBOARDING_INCOMPLETE', 'PT412', jsonb_build_object('missing', to_jsonb(v_missing)));
  end if;

  select * into v_enr from public.program_enrollments e
  where e.user_id = v_user and e.client_enrollment_id = p_client_enrollment_id;
  if found then
    if v_enr.program_release_id <> p_program_release_id then
      perform private.api_error('IDEMPOTENCY_PAYLOAD_MISMATCH', 'PT409', jsonb_build_object('existing_id', v_enr.id));
    end if;
    return private.enrollment_json(v_enr, false);
  end if;

  -- SB3a (RFC-0005 §C.3): the four consents must be in force, also after onboarding was completed.
  if not private.has_required_consents(v_user) then
    perform private.api_error('ONBOARDING_INCOMPLETE', 'PT412', jsonb_build_object('missing', jsonb_build_array('consents')));
  end if;

  if not exists (select 1 from public.program_releases r where r.id = p_program_release_id and r.status = 'published') then
    perform private.api_error('RELEASE_NOT_AVAILABLE', 'PT404', jsonb_build_object('program_release_id', p_program_release_id));
  end if;
  if not private.can_access_program_release(v_user, p_program_release_id) then
    select d.key into v_key
    from public.program_release_entitlements pre
    join public.entitlement_definitions d on d.id = pre.entitlement_id
    where pre.program_release_id = p_program_release_id;
    perform private.api_error('ENTITLEMENT_REQUIRED', 'PT403',
      jsonb_build_object('program_release_id', p_program_release_id, 'entitlement_key', v_key));
  end if;

  select * into v_active from public.program_enrollments e where e.user_id = v_user and e.status = 'active';
  if found then
    perform private.api_error('ENROLLMENT_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('active_enrollment_id', v_active.id, 'active_client_enrollment_id', v_active.client_enrollment_id));
  end if;

  begin
    insert into public.program_enrollments (user_id, client_enrollment_id, program_release_id, status, started_on)
    values (v_user, p_client_enrollment_id, p_program_release_id, 'active', private.current_local_date(now(), v_profile.timezone))
    returning * into v_enr;
  exception when unique_violation then
    select * into v_enr from public.program_enrollments e
    where e.user_id = v_user and e.client_enrollment_id = p_client_enrollment_id;
    if found then
      return private.enrollment_json(v_enr, false);
    end if;
    select * into v_active from public.program_enrollments e where e.user_id = v_user and e.status = 'active';
    perform private.api_error('ENROLLMENT_ACTIVE_EXISTS', 'PT409',
      jsonb_build_object('active_enrollment_id', v_active.id, 'active_client_enrollment_id', v_active.client_enrollment_id));
  end;

  return private.enrollment_json(v_enr, true);
end $$;

revoke all on function public.enroll_in_program(uuid, uuid) from public, anon;
grant execute on function public.enroll_in_program(uuid, uuid) to authenticated;

-- 8. Revoke the built-in PUBLIC EXECUTE from every private function (S06-D06).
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
