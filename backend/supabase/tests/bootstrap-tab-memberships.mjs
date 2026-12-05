#!/usr/bin/env node
// Test-only platform adapter. Never a migration or a linked-project setup tool.
import assert from 'node:assert/strict';
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import pg from 'pg';
const root = fileURLToPath(new URL('../', import.meta.url));
const repository = fileURLToPath(new URL('../../../', import.meta.url));
const url = process.env.SUPABASE_DB_URL;
assert.ok(url && ['127.0.0.1','localhost'].includes(new URL(url).hostname), 'disposable loopback DB required');
assert.ok(process.env.PGTAP_SQL_IN && process.env.PG_EXTENSION_DIR, 'provide upstream pgTAP SQL input and disposable PostgreSQL extension directory');
const c = new pg.Client({ connectionString: url }); await c.connect();
try {
  assert.equal((await c.query("select current_setting('server_encoding') encoding")).rows[0].encoding,'UTF8');
  assert.equal((await c.query("select count(*)::int n from pg_tables where schemaname='public'")).rows[0].n,0,'empty database required; never reset an existing database');
  await c.query(`do $$ begin if not exists(select 1 from pg_roles where rolname='anon') then create role anon;
end if;
if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated;
end if;
if not exists(select 1 from pg_roles where rolname='service_role') then create role service_role bypassrls;
end if;
if not exists(select 1 from pg_roles where rolname='supabase_auth_admin') then create role supabase_auth_admin;
end if;
end $$;
create schema extensions;
create extension btree_gist with schema extensions;
create extension pgcrypto with schema extensions;
create schema auth;
create table auth.users(id uuid primary key, instance_id uuid, aud text, role text, email text, raw_app_meta_data jsonb, raw_user_meta_data jsonb, created_at timestamptz, updated_at timestamptz, last_sign_in_at timestamptz, is_anonymous boolean default false);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb $$;
grant usage on schema auth,extensions,public to anon,authenticated;
grant execute on all functions in schema auth to anon,authenticated;
create schema storage;
create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
create table storage.objects(id uuid primary key default gen_random_uuid(),bucket_id text,name text,owner uuid);
alter table storage.objects enable row level security;
grant usage on schema storage to authenticated;
grant select on storage.objects,storage.buckets to authenticated;
create schema cron;
create function cron.schedule(text,text,text) returns bigint language sql as $$ select 1::bigint $$;
create schema vault;
create table vault.decrypted_secrets(name text,decrypted_secret text);
insert into vault.decrypted_secrets values ('azm_environment','development');
set search_path = public,extensions;`);

  for (const file of readdirSync(join(root,'migrations')).filter(f => f.endsWith('.sql') && !f.includes('_program_tab_membership')).sort()) {
    const sql = readFileSync(join(root,'migrations',file),'utf8');
    // No scheduler is installed/run: only the function signature needed to create AZM functions.
    await c.query(sql.replace('create extension if not exists pg_cron with schema pg_catalog;','-- isolated adapter: cron.schedule stub'));
  }
  const seeds = ['seed.sql','seed/010_exercise_catalog.sql','legacy-programs','seed/030_free_workout_listings.sql','seed/040_custom_library.sql','seed/050_program_listings.sql','seed/060_content_sections.sql','seed/020_programs_workouts.sql'];
  await c.query("set azm.import_allow_new_release='on'");
  for (const file of seeds) {
    // DR13's fresh-seed circular dependency is pre-existing: import the published equal-week baseline,
    // then listings, then current re-releases through the real importer. Never bypass publication guards.
    const sql = file === 'legacy-programs' ? execFileSync('git',['show','d65888f6336658714bda0866fc64034f25ad507f:backend/supabase/seed/020_programs_workouts.sql'],{cwd:repository,encoding:'utf8',maxBuffer:20000000}) : readFileSync(join(root,file),'utf8');
    await c.query(sql);
  }
  const snapshot = (await c.query("select jsonb_build_object('listings',(select jsonb_agg(to_jsonb(l) order by program_id) from public.program_listings l),'releases',(select jsonb_agg(to_jsonb(r) order by id) from public.program_releases r)) snapshot")).rows[0].snapshot;
  const snapshotPath = join(tmpdir(),`azm-ct24-legacy-${Date.now()}.json`);
  writeFileSync(snapshotPath,JSON.stringify(snapshot),{mode:0o600});
  const membershipMigrations = readdirSync(join(root,'migrations')).filter(f => f.endsWith('.sql') && f.includes('_program_tab_membership')).sort();
  await c.query('begin');
  for (const migration of membershipMigrations) await c.query(readFileSync(join(root,'migrations',migration),'utf8'));
  await c.query('commit');
  const after = (await c.query("select jsonb_build_object('listings',(select jsonb_agg(to_jsonb(l)-'tab_membership_version' order by program_id) from public.program_listings l),'releases',(select jsonb_agg(to_jsonb(r) order by id) from public.program_releases r)) snapshot")).rows[0].snapshot;
  assert.deepEqual(after,snapshot,'additive migration preserves legacy data byte for byte');
  // pgTAP 1.3.4 SQL-only build substitutions from upstream Makefile; no repository files generated.
  writeFileSync(join(process.env.PG_EXTENSION_DIR,'pgtap.control'),"default_version = '1.3.4'\nrelocatable = true\n");
  writeFileSync(join(process.env.PG_EXTENSION_DIR,'pgtap--1.3.4.sql'),readFileSync(process.env.PGTAP_SQL_IN,'utf8').replaceAll('__OS__','linux').replaceAll('__VERSION__','1.3'));
  await c.query('create extension pgtap with schema extensions');
  console.log(`PASS: legacy data unchanged across migration; snapshot ${snapshotPath}`);
  console.log('Test adapters only: auth/storage tables and cron.schedule signature; no GoTrue, Storage service or scheduler proof.');
} finally { await c.end(); }
