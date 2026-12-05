-- SE1: the founders' membership (D-030, ADR-0009 §1–§2).
--
-- A permanent account (`auth.users.is_anonymous` false) created inside the founders' window
-- `[founders_window_start, founders_window_end)` gets one `premium` grant through the existing trusted
-- entitlement boundary (ADR-0005): `source_type = 'promotion'`, `source_reference = 'founders-v1:<user_id>'`,
-- `valid_from` = grant time, `valid_until` = `valid_from + founders_grant_months` calendar months. The
-- unique key `(source_type, source_reference, entitlement_id)` makes every retry a no-op, so the trigger,
-- the scheduled reconciliation and a manual backfill can all run the same function safely. A guest never
-- gets the grant; a guest who links an identity gets it at that moment, because eligibility is the
-- account's `created_at` (ADR-0008: the guest's creation is the first launch).
--
-- Expiry needs no job: `private.has_effective_entitlement` stops counting the grant at `valid_until`.
-- Grants are never mutated; an extension is a later, separate `promotion` grant.
--
-- 1. Three `private.runtime_config` keys, present everywhere and empty until the launch date
--    (docs/runbooks/founders-membership.md). An empty or missing window means nobody is eligible.
-- 2. `private.grant_founders_membership(user, now)`: the single place the rule lives.
-- 3. `private.founders_membership_on_auth_user()`: `after insert` and `after update of is_anonymous`
--    triggers on `auth.users`. GoTrue writes `auth.users` as `supabase_auth_admin`, so the trigger
--    function is `security definer` (owned by `postgres`, `search_path = ''`, revoked from every client
--    role, not callable through the Data API: it is in `private` and returns `trigger`). Every error
--    inside it is caught and turned into a warning, so a grant failure can never fail a sign-up or an
--    identity link; the reconciliation below repairs a missed grant.
-- 4. `private.reconcile_founders_grants(now, limit)` and a pg_cron job every 15 minutes: the backstop
--    for missed events and the day-1 backfill.
--
-- P-005 is unchanged: `public` still holds exactly the six `security definer` RPCs, and no new function
-- is executable by `anon` or `authenticated`. No table, column, policy or grant changes: the client keeps
-- reading its own grants through `user_entitlement_grants_select_own` (data-access contract 1.0.x note).
-- Rollback is a forward fix: `cron.unschedule('azm_reconcile_founders_grants')`, drop both triggers and the
-- three functions; existing grants stay valid until they expire, or are revoked with `revoked_at`.

-- 1. Configuration -----------------------------------------------------------------------------------

insert into private.runtime_config (key, value) values
  ('founders_window_start', ''),
  ('founders_window_end', ''),
  ('founders_grant_months', '3')
on conflict (key) do nothing;

-- 2. The grant -------------------------------------------------------------------------------------------

-- Returns true when this call inserted the grant, false when the user is not eligible, the window is not
-- configured, or the grant already exists. `p_now` exists so that tests can move the clock; the trigger
-- and the scheduled job always use the default. A malformed configuration value raises (22023/22007),
-- which the trigger turns into a warning and the scheduled job records as a failed run.
create or replace function private.grant_founders_membership(p_user uuid, p_now timestamptz default now())
returns boolean
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_start timestamptz;
  v_end timestamptz;
  v_months integer;
  v_premium uuid;
  v_inserted integer;
begin
  if p_user is null or p_now is null then
    return false;
  end if;

  select nullif(btrim(c.value), '')::timestamptz into v_start from private.runtime_config c where c.key = 'founders_window_start';
  select nullif(btrim(c.value), '')::timestamptz into v_end from private.runtime_config c where c.key = 'founders_window_end';
  if v_start is null or v_end is null then
    return false;
  end if;
  if v_end <= v_start then
    raise exception 'FOUNDERS_WINDOW_INVALID'
      using errcode = '22023', detail = 'founders_window_end must be after founders_window_start';
  end if;

  select coalesce(nullif(btrim(c.value), '')::integer, 3) into v_months from private.runtime_config c where c.key = 'founders_grant_months';
  v_months := coalesce(v_months, 3);
  if v_months < 1 or v_months > 24 then
    raise exception 'FOUNDERS_GRANT_MONTHS_INVALID'
      using errcode = '22023', detail = 'founders_grant_months must be between 1 and 24';
  end if;

  select d.id into v_premium from public.entitlement_definitions d where d.key = 'premium' and d.is_active;
  if v_premium is null then
    return false;
  end if;

  insert into public.user_entitlement_grants (user_id, entitlement_id, source_type, source_reference, valid_from, valid_until)
  select u.id, v_premium, 'promotion', 'founders-v1:' || u.id::text, p_now, p_now + make_interval(months => v_months)
  from auth.users u
  where u.id = p_user
    and u.is_anonymous is false
    and u.deleted_at is null
    and u.created_at >= v_start
    and u.created_at < v_end
  on conflict (source_type, source_reference, entitlement_id) do nothing;
  get diagnostics v_inserted = row_count;
  return v_inserted = 1;
end $$;

revoke all on function private.grant_founders_membership(uuid, timestamptz) from public, anon, authenticated;

-- 3. The auth.users trigger ----------------------------------------------------------------------------

create or replace function private.founders_membership_on_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  begin
    perform private.grant_founders_membership(new.id);
  exception when others then
    raise warning 'FOUNDERS_GRANT_DEFERRED: % (%); the scheduled reconciliation retries', sqlerrm, sqlstate;
  end;
  return null;
end $$;

revoke all on function private.founders_membership_on_auth_user() from public, anon, authenticated;

-- A permanent sign-up (email or Google straight away) and a guest that links an identity. `update of
-- is_anonymous` fires only when the statement names the column; the `when` clause keeps every other
-- auth.users update (sign-in timestamps, token refresh bookkeeping) free of any work.
drop trigger if exists azm_founders_membership_on_insert on auth.users;
create trigger azm_founders_membership_on_insert
  after insert on auth.users
  for each row
  when (new.is_anonymous is false)
  execute function private.founders_membership_on_auth_user();

drop trigger if exists azm_founders_membership_on_link on auth.users;
create trigger azm_founders_membership_on_link
  after update of is_anonymous on auth.users
  for each row
  when (old.is_anonymous is true and new.is_anonymous is false)
  execute function private.founders_membership_on_auth_user();

-- 4. Reconciliation and backfill ------------------------------------------------------------------------

-- Returns the number of grants inserted. One run handles at most `p_limit` candidates, oldest first, so a
-- day-1 backfill is spread over a few runs instead of one long transaction.
create or replace function private.reconcile_founders_grants(p_now timestamptz default now(), p_limit integer default 1000)
returns integer
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_start timestamptz;
  v_end timestamptz;
  v_granted integer := 0;
  r record;
begin
  if p_limit is null or p_limit < 1 or p_limit > 10000 then
    raise exception 'FOUNDERS_RECONCILE_LIMIT_INVALID'
      using errcode = '22023', detail = 'the batch limit must be between 1 and 10000';
  end if;
  select nullif(btrim(c.value), '')::timestamptz into v_start from private.runtime_config c where c.key = 'founders_window_start';
  select nullif(btrim(c.value), '')::timestamptz into v_end from private.runtime_config c where c.key = 'founders_window_end';
  if v_start is null or v_end is null then
    return 0;
  end if;

  for r in
    select u.id
    from auth.users u
    where u.is_anonymous is false
      and u.deleted_at is null
      and u.created_at >= v_start
      and u.created_at < v_end
      and not exists (
        select 1 from public.user_entitlement_grants g
        where g.source_type = 'promotion' and g.source_reference = 'founders-v1:' || u.id::text)
    order by u.created_at
    limit p_limit
  loop
    if private.grant_founders_membership(r.id, p_now) then
      v_granted := v_granted + 1;
    end if;
  end loop;
  return v_granted;
end $$;

revoke all on function private.reconcile_founders_grants(timestamptz, integer) from public, anon, authenticated;

-- pg_cron runs the job as `postgres`, like `azm_delete_idle_guests`; a replay replaces the job by name.
select cron.schedule('azm_reconcile_founders_grants', '*/15 * * * *', 'select private.reconcile_founders_grants()');
