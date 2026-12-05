-- BEP2 M6 (RFC-0010 §F, §J; D-055 C45, D-057 Q-13): Workout settings -> Restart progress.
--
-- Forward-only; no applied migration is edited.
--   1. private.progress_resets: the caller's reset request ids and their recorded cutoff, a private table like
--      private.data_export_requests (RLS on, no policy, no client grant, cascade-deleted with the account, not
--      exported: it holds no user content, RFC-0005 §F.3's rule for rate-limit rows). Rows live at most 30 days.
--   2. public.reset_progress(p_client_request_id, p_confirm), the sixteenth `security definer` RPC (P-005 = sixteen).
--      It deletes the caller's workout sessions of every origin (set logs, snapshot rows and feedback by the cascades)
--      and programme enrolments (adjustments by the cascade) created at or before the cutoff recorded by the request's
--      first call, so a retry never deletes a workout started after the reset. It keeps body measurements, body goals
--      (M7), custom workout definitions, the profile, goals, equipment, consents and entitlements (§F.1); it does not
--      need the health notice (deleting one's own records is always allowed). One transaction; every statement is
--      predicated on auth.uid() (§F.3). The RFC-0005 `delete_training_history` keeps its meaning.
--
-- Rollback/forward fix: revoke execute on reset_progress (no data loss); dropping private.progress_resets loses only
-- the 30-day retry cutoffs. Seed/fixture impact: none.

-- 1. The request rows ------------------------------------------------------------------------------------------------------
create table private.progress_resets (
  user_id uuid not null references auth.users (id) on delete cascade,
  client_request_id uuid not null,
  reset_at timestamptz not null,
  primary key (user_id, client_request_id)
);
create index progress_resets_reset_at_idx on private.progress_resets (reset_at);

comment on table private.progress_resets is
  'RFC-0010 §F.2: the cutoff of each reset_progress request, so a retried request deletes nothing newer than its '
  'first call. reset_progress() purges the caller''s rows older than 30 days.';

alter table private.progress_resets enable row level security;
revoke all on table private.progress_resets from public, anon, authenticated;

-- 2. reset_progress --------------------------------------------------------------------------------------------------------
create or replace function public.reset_progress(p_client_request_id uuid, p_confirm text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_reset_at timestamptz;
  v_sessions integer;
  v_enrollments integer;
begin
  -- 1. As delete_training_history: the user must exist.
  if v_user is null or not exists (select 1 from auth.users u where u.id = v_user) then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  -- 2. The explicit token and the request id.
  if p_confirm is null or p_confirm <> 'RESET_PROGRESS' then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_confirm'));
  end if;
  if p_client_request_id is null then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_client_request_id'));
  end if;

  -- 3. The cutoff, recorded once: a retry uses the first call's.
  insert into private.progress_resets (user_id, client_request_id, reset_at)
  values (v_user, p_client_request_id, now())
  on conflict (user_id, client_request_id) do nothing;
  select r.reset_at into v_reset_at from private.progress_resets r
  where r.user_id = v_user and r.client_request_id = p_client_request_id;

  -- 4. Sessions of every origin, then enrolments; the cascades take their children (§F.1).
  delete from public.workout_sessions s where s.user_id = v_user and s.created_at <= v_reset_at;
  get diagnostics v_sessions = row_count;
  delete from public.program_enrollments e where e.user_id = v_user and e.created_at <= v_reset_at;
  get diagnostics v_enrollments = row_count;

  -- 5. No ledger beyond the 30-day request row (ADR-0010 §5).
  delete from private.progress_resets r where r.user_id = v_user and r.reset_at < now() - interval '30 days';

  -- 6. The counts and the cutoff.
  return jsonb_build_object(
    'deleted', jsonb_build_object('enrollments', v_enrollments, 'sessions', v_sessions),
    'reset_at', v_reset_at);
end $$;

comment on function public.reset_progress(uuid, text) is
  'RFC-0010 §F: deletes the caller''s workout sessions and programme enrolments created up to the request''s first '
  'call; keeps body data, body goals, custom workouts, profile and consents. Token RESET_PROGRESS.';

revoke all on function public.reset_progress(uuid, text) from public, anon;
grant execute on function public.reset_progress(uuid, text) to authenticated;
