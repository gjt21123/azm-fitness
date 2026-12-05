-- SB2: in-app account deletion (ADR-0010, accepted as D-039).
--
-- Forward-only; no applied migration is edited. One new `security definer` RPC,
-- `public.delete_my_account(p_confirm text)`, the ninth in `public` (P-005 = nine; FB1's
-- `adjust_program_difficulty` was the eighth). It deletes the caller's own `auth.users` row; the existing
-- `on delete cascade` foreign keys remove every user-owned row (TM-26, T-071): profiles, consents, goals,
-- equipment, body measurements, entitlement grants (SE1), enrolments, adjustments and session feedback
-- (FB1), workout sessions, session exercises and set logs. GoTrue's own `auth.*` rows (identities,
-- sessions, refresh tokens) cascade from the same row. Nothing that identifies the person is kept
-- (ADR-0010 §1).
--
-- Callable by `authenticated` only (permanent users and guests alike, ADR-0008); never by `anon` or
-- PUBLIC. The confirmation token is fixed by `contracts/backend/rpc-account.v1.md`; any other value,
-- including null, raises `INVALID_ARGUMENT` with `field: p_confirm` and deletes nothing.
--
-- Idempotent from the client's view (ADR-0010 §2): PostgREST still accepts the deleted user's unexpired
-- access token, so `auth.uid()` keeps resolving to the old id; the function therefore treats a caller
-- without an `auth.users` row exactly like a caller without a session and raises `AUTH_REQUIRED`, which the
-- client handles as "already deleted".
--
-- Storage (ADR-0010 §3): the only bucket, `exercise-media`, holds AZM-owned content; `storage.objects` has a
-- single released-media select policy and no write policy (P-008), so no user can own an object and
-- nothing is deleted there. SB2 recorded the live proof (0 objects with an owner) in its handoff.
--
-- Rollback/forward fix: `drop function public.delete_my_account(text);` in a corrective migration (P-005
-- returns to eight). A pseudonymous consent ledger, if the legal review requires one, is added by a forward
-- migration that writes it inside this function before the delete (ADR-0010, Consequences).

create or replace function public.delete_my_account(p_confirm text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_deleted integer;
begin
  if v_user is null then
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;
  if p_confirm is null or p_confirm <> 'DELETE_MY_ACCOUNT' then
    perform private.api_error('INVALID_ARGUMENT', 'PT422', jsonb_build_object('field', 'p_confirm'));
  end if;

  delete from auth.users u where u.id = v_user;
  get diagnostics v_deleted = row_count;
  if v_deleted = 0 then
    -- Already deleted: the access token outlived its user (a retry after success).
    perform private.api_error('AUTH_REQUIRED', 'PT401');
  end if;

  return jsonb_build_object('deleted', true);
end $$;

comment on function public.delete_my_account(text) is
  'SB2/ADR-0010: deletes the caller''s auth.users row after the fixed confirmation token; cascades remove every user-owned row.';

revoke all on function public.delete_my_account(text) from public, anon;
grant execute on function public.delete_my_account(text) to authenticated;
