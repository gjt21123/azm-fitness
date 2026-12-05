#!/usr/bin/env node
// Docker-free pgTAP runner (ADR-0006). Applies backend/supabase/tests/database/*.sql inside one
// transaction, runs `runtests('tests', '^test_')`, prints the TAP output and rolls everything back.
//
// Usage: SUPABASE_DB_URL='postgresql://postgres:<password>@db.<ref>.supabase.co:5432/postgres' node backend/supabase/tests/run.mjs
// The connection string is read from the environment only; never commit it.

import { readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import pg from 'pg';

const here = dirname(fileURLToPath(import.meta.url));
const directory = join(here, 'database');
const url = process.env.SUPABASE_DB_URL;

if (!url) {
  console.error('SUPABASE_DB_URL is required. It is never stored in the repository.');
  process.exit(2);
}

const files = readdirSync(directory).filter((name) => name.endsWith('.sql')).sort();
const client = new pg.Client({
  connectionString: url,
  ssl: /localhost|127\.0\.0\.1/.test(url) ? false : { rejectUnauthorized: process.env.PGSSLROOTCERT ? true : false },
});

let exitCode = 1;
await client.connect();
try {
  await client.query('begin');
  for (const name of files) {
    await client.query(readFileSync(join(directory, name), 'utf8'));
  }
  const { rows } = await client.query("select * from runtests('tests'::name, '^test_')");
  const lines = rows.map((row) => row.runtests);
  console.log(lines.join('\n'));
  const failing = lines.filter((line) => /^\s*not ok/.test(line)).length;
  console.log(failing === 0 ? 'RESULT: PASS' : `RESULT: FAIL (${failing} failing assertions)`);
  exitCode = failing === 0 ? 0 : 1;
} catch (error) {
  console.error(error);
} finally {
  try {
    await client.query('rollback');
  } catch {
    // the transaction is already gone
  }
  await client.end();
}
process.exit(exitCode);
