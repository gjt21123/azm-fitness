-- GENERATED FILE. Do not edit by hand.
-- Source:    backend/content/exercises/{abs.v2.json,arm.v2.json,back.v2.json,chest.v2.json,core-1-1.v2.json,glute-fullbody.v2.json,leg.v2.json,shoulder.v2.json} (format v2)
-- Generator: node backend/scripts/catalog.mjs build (the v2 shards; CNT6 retired the v1 render)
-- Verify:    node backend/scripts/catalog.mjs check
--
-- The payload counts of the generated seeds 010 and 040, so T-090 and T-238 assert what the seed publishes
-- instead of a typed number (CNT3b, RFC-0009 §C.3), and the static holds of seed 010, which T-344 asserts (CNT8,
-- D-058). Loaded by the pgTAP harness after 000_setup.sql.

create or replace function tests.expected_published_exercises() returns bigint language sql immutable as $$ select 346::bigint $$;
create or replace function tests.expected_library_entries() returns bigint language sql immutable as $$ select 345::bigint $$;
create or replace function tests.expected_hold_exercises() returns bigint language sql immutable as $$ select 84::bigint $$;
