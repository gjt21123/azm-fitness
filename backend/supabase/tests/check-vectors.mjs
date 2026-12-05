#!/usr/bin/env node
// FB1 (RFC-0004 §C.5, the S18 rule): the pgTAP copy of the scaling vectors in
// database/1500_session_feedback.sql (between the $fixture$ markers) must equal the contract fixture
// contracts/backend/prescription-adjustment-vectors.v1.json, which the frontend tests also consume.
// CW1a (RFC-0008 §G): the same rule for the custom snapshot vectors in database/2200_custom_workouts.sql
// (T-245) against contracts/backend/custom-snapshot-vectors.v1.json.
// Usage: node backend/supabase/tests/check-vectors.mjs
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { isDeepStrictEqual } from 'node:util';

const here = dirname(fileURLToPath(import.meta.url));
const contract = JSON.parse(readFileSync(join(here, '../../../contracts/backend/prescription-adjustment-vectors.v1.json'), 'utf8'));
const test = readFileSync(join(here, 'database/1500_session_feedback.sql'), 'utf8');
const match = /:= \$fixture\$([\s\S]*?)\$fixture\$::jsonb/.exec(test);
if (!match) {
  console.error('RESULT: FAIL (no $fixture$ block in 1500_session_feedback.sql)');
  process.exit(1);
}
const embedded = JSON.parse(match[1]);
if (!isDeepStrictEqual(embedded, contract)) {
  console.error('RESULT: FAIL (the pgTAP vectors differ from the contract fixture)');
  process.exit(1);
}
const custom = JSON.parse(readFileSync(join(here, '../../../contracts/backend/custom-snapshot-vectors.v1.json'), 'utf8'));
const customTest = readFileSync(join(here, 'database/2200_custom_workouts.sql'), 'utf8');
const customMatch = /:= \$fixture\$([\s\S]*?)\$fixture\$::jsonb/.exec(customTest);
if (!customMatch) {
  console.error('RESULT: FAIL (no $fixture$ block in 2200_custom_workouts.sql)');
  process.exit(1);
}
if (!isDeepStrictEqual(JSON.parse(customMatch[1]), custom)) {
  console.error('RESULT: FAIL (the pgTAP custom snapshot vectors differ from the contract fixture)');
  process.exit(1);
}
console.log(`RESULT: PASS (${contract.cases.length} vectors, rule version ${contract.rule_version}, fixture ${contract.version}; `
  + `${custom.cases.length} custom snapshot vectors, fixture ${custom.version})`);
