-- Catalog snapshot digest for criterion BC-11 (two consecutive `db reset --linked --yes` runs must match).
-- Run through MCP execute_sql or psql; read-only.
with lines as (
  select 'table:' || n.nspname || '.' || c.relname || ':' || c.relrowsecurity::text as line
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  where n.nspname in ('public', 'private') and c.relkind = 'r'
  union all
  select 'column:' || table_schema || '.' || table_name || '.' || column_name || ':' || data_type || ':' || is_nullable || ':' || coalesce(column_default, '')
  from information_schema.columns where table_schema in ('public', 'private')
  union all
  select 'constraint:' || n.nspname || '.' || r.relname || '.' || con.conname || ':' || pg_get_constraintdef(con.oid)
  from pg_constraint con join pg_class r on r.oid = con.conrelid join pg_namespace n on n.oid = r.relnamespace
  where n.nspname in ('public', 'private')
  union all
  select 'index:' || schemaname || '.' || indexname || ':' || indexdef from pg_indexes where schemaname in ('public', 'private')
  union all
  select 'policy:' || schemaname || '.' || tablename || '.' || policyname || ':' || cmd || ':' || coalesce(array_to_string(roles, ','), '') || ':' || coalesce(qual, '') || ':' || coalesce(with_check, '')
  from pg_policies where schemaname in ('public', 'private', 'storage')
  union all
  select 'grant:' || table_schema || '.' || table_name || ':' || grantee || ':' || privilege_type
  from information_schema.role_table_grants where table_schema in ('public', 'private') and grantee in ('anon', 'authenticated')
  union all
  select 'colgrant:' || table_schema || '.' || table_name || '.' || column_name || ':' || grantee || ':' || privilege_type
  from information_schema.role_column_grants where table_schema in ('public', 'private') and grantee in ('anon', 'authenticated')
  union all
  select 'function:' || n.nspname || '.' || p.proname || '(' || pg_get_function_identity_arguments(p.oid) || '):' || p.prosecdef::text || ':' || coalesce(array_to_string(p.proconfig, ','), '') || ':' || md5(p.prosrc)
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname in ('public', 'private')
  union all
  select 'enum:' || t.typname || ':' || string_agg(e.enumlabel, ',' order by e.enumsortorder)
  from pg_type t join pg_enum e on e.enumtypid = t.oid join pg_namespace n on n.oid = t.typnamespace
  where n.nspname = 'public' group by t.typname
  union all
  select 'trigger:' || c.relname || '.' || t.tgname || ':' || pg_get_triggerdef(t.oid)
  from pg_trigger t join pg_class c on c.oid = t.tgrelid join pg_namespace n on n.oid = c.relnamespace
  where n.nspname = 'public' and not t.tgisinternal
  union all
  select 'bucket:' || id || ':' || public::text || ':' || coalesce(file_size_limit::text, '') || ':' || coalesce(array_to_string(allowed_mime_types, ','), '')
  from storage.buckets
  union all
  select 'rows:goals:' || (select count(*) from public.goals)
  union all
  select 'rows:equipment:' || (select count(*) from public.equipment)
  union all
  select 'rows:muscle_groups:' || (select count(*) from public.muscle_groups)
  union all
  select 'rows:legal_document_versions:' || (select count(*) from public.legal_document_versions)
  union all
  select 'rows:entitlement_definitions:' || (select count(*) from public.entitlement_definitions)
  union all
  select 'rows:exercise_releases:' || (select count(*) from public.exercise_releases) || ':' || (select count(*) from public.exercise_releases where status = 'published')
  union all
  select 'rows:workout_releases:' || (select count(*) from public.workout_releases) || ':' || (select count(*) from public.workout_releases where status = 'published')
  union all
  select 'rows:program_releases:' || (select count(*) from public.program_releases) || ':' || (select count(*) from public.program_releases where status = 'published')
  union all
  select 'rows:program_days:' || (select count(*) from public.program_days)
  union all
  select 'rows:runtime_config:' || (select string_agg(key || '=' || value, ',' order by key) from private.runtime_config)
)
select md5(string_agg(line, E'\n' order by line)) as snapshot_digest, count(*) as line_count from lines;
