-- Covers: T-343 (CNT7, PI1a-F04, migration 20261030120001). Runs as postgres.
-- Access matrix ids: docs/architecture/ACCESS_MATRIX.md. Uses 2400's `tests.cp_*` and 2600's `tests.pl_*` (loaded earlier).
-- The programme-listing import report names the personal-plan markers on marked rows only.

-- T-343: report text of marked and unmarked rows ----------------------------------------------------------------------
create or replace function tests.test_t343_listing_report_text() returns setof text language plpgsql as $$
begin
  perform tests.cp_clear_curation();
  return next is((select detail from private.import_program_listings(tests.cp_manifest(), tests.pl_payload(), true)
                  where scope = 'listing' and item = 'full-body-challenge'),
    'full-body-challenge/beginner full_body week_grid #1', 'T-343 an unmarked row''s detail names no personal marker');
  return next is((select detail from private.import_program_listings(tests.cp_manifest(), tests.pl_payload(), true)
                  where scope = 'listing' and item = 'personal-plan-beginner-core'),
    'personal-plan/beginner core week_grid #28 personal beginner/core', 'T-343 a marked row''s detail names its pair');
  return next is((select count(*) from private.import_program_listings(tests.cp_manifest(), tests.pl_payload(), true)
                  where scope = 'listing' and detail like '%personal /%'),
    0::bigint, 'T-343 no row ends with an empty "personal /" pair');
  return next is((select count(*) from public.program_listings), 0::bigint, 'T-343 the dry runs wrote nothing');
end $$;
