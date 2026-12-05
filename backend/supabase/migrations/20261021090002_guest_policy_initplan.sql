-- SA1b forward fix of 20261021090001_guest_identity.sql, which is already applied on development.
--
-- `supabase db advisors` reported performance lint 0003 (`auth_rls_initplan`) on
-- `body_measurements_permanent_users_only`: the predicate was written in the form the Supabase
-- anonymous-sign-in guide shows, `(select (auth.jwt() ->> 'is_anonymous')::boolean)`, which deparses
-- to `( SELECT ((auth.jwt() ->> ...))::boolean)`. The linter only accepts `select auth.jwt()` as the
-- cached form. Selecting the JWT itself and reading the claim outside the sub-select evaluates
-- `auth.jwt()` once per statement and satisfies the lint. Behaviour is unchanged: `is not true` still
-- treats a missing claim as a permanent user (ADR-0008 §2), and T-142 covers both forms.

drop policy body_measurements_permanent_users_only on public.body_measurements;

create policy body_measurements_permanent_users_only on public.body_measurements
  as restrictive
  for all
  to authenticated
  using (((select auth.jwt()) ->> 'is_anonymous')::boolean is not true)
  with check (((select auth.jwt()) ->> 'is_anonymous')::boolean is not true);
