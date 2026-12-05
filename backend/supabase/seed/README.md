# Seed and fixtures

Synthetic development/test data only. Production exercise/media ingestion uses an explicit reviewed import process and licensed assets.

## Order (config.toml `[db.seed] sql_paths`)

1. `../seed.sql` — first the SEC2 guard (it refuses unless the Vault entry `azm_environment = development` exists, see `docs/runbooks/ENVIRONMENT_GUARDS.md`), then the runtime environment marker, reference data, legal documents, the `premium` entitlement definition.
2. `010_exercise_catalog.sql` — **generated**, do not edit by hand. It stages the frozen D-010 payload and calls
   `private.import_exercise_catalog()`. Regenerate with `node backend/scripts/catalog.mjs build` after editing
   `backend/content/exercise-catalog.v1.json`; `catalog.mjs check` fails if the two have drifted.
3. `020_programs_workouts.sql` — **generated**, do not edit by hand (S14). It stages the frozen D-010 workouts and
   programs and calls `private.import_program_catalog()`; every item names a published exercise release file 2
   creates, so it must stay last. Regenerate with `node backend/scripts/programs.mjs build` after editing
   `backend/content/program-catalog.v1.json`; `programs.mjs check` fails if the two have drifted.

4. `030_free_workout_listings.sql` — **generated**, do not edit by hand (FW1). It stages `backend/content/free-workouts.v1.json`
   and calls the reviewed free-workout listing import; it needs the published workouts file 3 creates, so it stays last.
   Regenerate with `node backend/scripts/programs.mjs build`; `programs.mjs check` fails if the two have drifted.
5. `040_custom_library.sql` — **generated**, do not edit by hand (CW1a, RFC-0008). It stages
   `backend/content/custom-library.v1.json` (the custom-workout library allow-list) and calls
   `private.import_custom_library()`; every entry names an exercise with a published release (file 2). Regenerate with
   `node backend/scripts/catalog.mjs build`; `catalog.mjs check` fails if the two have drifted. On development CW1a ran
   it through `supabase db query --linked -f` (dry run, then real; 29 created).
6. `050_program_listings.sql` — **generated** (CNT6). It stages `backend/content/program-listings.v1.json` and calls
   `private.import_program_listings()` (migrations 20261029200004, 20261029230001); every listing names a published programme
   (file 3). Since PI1a (content 2.1.0) it holds 38 listings: the 26 programmes and the 12 personal-plan templates with
   their `personal_level`/`personal_focus` markers.
7. `060_content_sections.sql` — **generated** (CNT6). It stages `backend/content/content-sections.v1.json` and calls
   `private.import_content_sections()` (migration 20261029200005); every item names a listed workout or programme
   (files 4 and 6), so it stays last.

**Since CNT6 every generated file is rendered from the format-v2 sources** (RFC-0009 §D.3–§D.4, Q-13): 010 and 040 and
`../tests/database/001_content_counts.sql` from `backend/content/exercises/*.v2.json` (`node backend/scripts/catalog.mjs
build`), 020, 030, 050 and 060 from `program-catalog.v1.json` merged with `backend/content/programs/*.v2.json` and the
listing and section files (`node backend/scripts/programs.mjs build`). The descriptions of files 2–5 above that name the
v1 JSON as the source are history; `catalog.mjs check` and `programs.mjs check` fail when a committed file differs
from the v2 render. Content 2.0.0 is `unapproved` (RFC-0009 §E): development only. 010 and 020 re-release the 1.x
entries, so on a database that holds 1.x they need `azm.import_allow_new_release` (RFC-0009 §D.4); CNT6 imported them on
development in that order, each with a dry run, the real run and a replay (`docs/handoffs/evidence/cnt6/`).

`supabase db reset --linked --yes` runs all seven in this order, which is how the development project gets the
frozen catalog and the frozen programs. Synthetic data only; production media and content go through the same import with the
proprietary media variant and licensed assets.
