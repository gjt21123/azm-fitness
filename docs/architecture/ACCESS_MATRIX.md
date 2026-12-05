# Data API access matrix

Status: Accepted in S04; S06 implements it in migrations and proves it on a clean replay; S11 adds the
content-import and media-rights test rows (`T-090` to `T-099`) and records the S08 rows (`T-080` to `T-082`);
S12 adds the client-side confirmation below without changing a grant, a policy or a test id; S14 adds the
program-import, RPC-reconciliation and paged-read rows (`T-100` to `T-112`) and the runtime read-path
confirmation, again without changing a grant or a policy; S17 adds the `free_access_state` table, three
`security invoker` metrics views, one `security invoker` metrics function, the G-07 free-access rows
(`T-120` to `T-122`) and the metrics accuracy/RLS rows (`T-123` to `T-132`), and updates `P-002`/`P-004`'s
expected counts for the one new table and the one new `authenticated`-executable function; the S17
review pass adds `T-133` to `T-136` for the corrections in migration `20260906090003` and the coordinator adds `T-137` for `20260906090004` (the streak
definition, the TM-27 timezone-change case, the free-access mirror's integrity, and a non-null
`as_of_date`) and moves `T-128`/`T-129`/`T-131`'s expected streaks onto the corrected formula, again
without changing a grant, a policy or an object. S18 adds `T-138`, the evidence that
`metrics_weekly_goal` reads `profiles.timezone` at all — the gap `T-125` left open and both the
review pass and the coordinator gate recorded — with no new object, grant, policy or migration.
SA1b (D-029, ADR-0008) adds guests: one restrictive policy on `body_measurements` (migrations
`20261021090001`/`20261021090002`), the trusted `private.delete_idle_guests()` cleanup and its daily
pg_cron job, and the guest rows `T-140` to `T-148`; no grant changes and `P-001`..`P-008` keep their
expected values.
SE1 (D-030, ADR-0009 §2, migration `20261021120001`) adds the founders' membership: three `private`
functions (the grant, the `auth.users` trigger function and the reconciliation), two `after` triggers on
`auth.users`, the pg_cron job `azm_reconcile_founders_grants` and rows `T-150` to `T-157`. No table,
grant or policy changes; the client reads its own `premium` state through the unchanged
`user_entitlement_grants_select_own` (data-access 1.0.6). Accepted residual risk until D-013 email confirmation exists (S19-F17, SEC2):
an account with an unconfirmed email is granted, and delete-then-sign-up inside the window grants again; see DATA_MODEL
"Founders' membership". `P-001`..`P-008` keep their expected values:
the trigger function is the only new `security definer` function, and it is in `private`, revoked from
every client role and returns `trigger`, so it is neither reachable nor counted by `P-005`.
SE1b (migration `20261021150001`) adds no object, grant or policy; its rows `T-158` to `T-160` (the program
import gating a release, its entitlement preconditions, the launch Premium mapping) are recorded by FW1.
FW1 (D-036, RFC-0003, migrations `20261021180001`/`20261021180002`) adds a free workout outside a programme:
the table `public.free_workout_listings` (select-only, listed rows only), the enum `workout_focus`, the
seventh `security definer` RPC `public.start_free_workout`, the private import and two private helpers
shared by both start RPCs, nullable `workout_sessions.enrollment_id`/`program_day_id` with a
both-or-neither check, and rows `T-161` to `T-172` (RFC-0003's `T-160`..`T-171`, renumbered +1 because
SE1b had used `T-158`..`T-160`). `P-002` (one more executable function), `P-004` (38 tables) and `P-005`
(seven `security definer` RPCs) move with it; the policies of every existing table are unchanged. SB2 (ADR-0010 / D-039,
2026-10-22) adds the ninth `security definer` RPC `public.delete_my_account(p_confirm)` and rows `T-184` to
`T-189` (in-app account deletion: the cascade graph, a permanent user and a guest deleting themselves, a
wrong token, the caller checks and the absence of user-owned storage). `P-002` (one more executable
function) and `P-005` (nine `security definer` RPCs) move with it; no table, grant on a table or policy
changes.
SEC2 (S19-F07/F21, 2026-10-22) adds rows `T-190` to `T-202` and extends `T-008` to the three RPCs added after S06. The new rows
cover: user B cannot log into, complete, abandon or end user A's session or enrolment (the documented
`SESSION_NOT_FOUND`/`ENROLLMENT_NOT_FOUND` paths, a foreign `session_exercise_id`, the same client id held by
both users); `AUTH_REQUIRED` without a subject for seven more RPCs and the streak read; cross-user writes on
`body_measurements`, `user_equipment` and `user_goals`; draft-hidden workouts and programmes; catalog reads as
`authenticated`; the metrics A against B; the two private definer trigger functions; and the closed substitution
`reason` (migration `20261022190001`, a helper body change: no table, grant or policy changes).
SB3a (RFC-0005 / D-042, 2026-10-22, migrations `20261022210001` and `20261022210002`) adds the PDPL data-subject
rights: the select-own table `public.user_consent_changes` (no client write), the grant-less
`private.data_export_requests`, the tenth to twelfth `security definer` RPCs `change_consent`,
`delete_training_history` and `export_my_data`, the in-force consent gate in `start_workout` and in
`enroll_in_program` with a completed profile, and the RV1-F09 listing-import fix. Rows `T-203` to `T-214`
(RFC-0005 §I.2's `T-190`..`T-200` renumbered +13 because SEC2 used `T-190`..`T-202`; `T-214` is RV1-F09).
`P-002` (twelve RPCs), `P-004` (41 public tables), `P-005` (twelve) and `T-184` (fourteen user-owned tables)
move with it; `T-008` covers the three new RPCs.
SB3c (2026-10-22, migration `20261022230001`) pages the export (SB3a-F01: `export_my_data(uuid, text[], uuid)`,
data-export 1.1.0, still the twelfth definer RPC, so `P-002`/`P-005` keep twelve) and gates `body_measurements`
writes on an in-force `health_notice` (SB3a-F02, RFC-0005 Q-1) with two restrictive policies. Rows `T-215` to
`T-217`; `T-142` now expects three restrictive policies, all on `body_measurements`; no grant changes.
BEP1 (2026-10-24, RFC-0007 / D-049, migrations `20261024120001`..`20261024120004`) adds `body_measurements.local_date`
(derived by the `security invoker` trigger `private.set_body_measurement_local_date`, in neither write grant, unique per
user with `body_measurements_user_local_date_uidx`), `profiles.week_starts_on` (insert/update column grants), the
`security invoker` read `public.metrics_best_streak()` (`X` for `authenticated`), the enum `workout_area` and the
nullable `free_workout_listings.area` (covered by the existing select grant and policy). No table and no policy is
added. `P-002` gains one executable function (`metrics_best_streak`); `P-004` (41 public tables), `P-005` (twelve
`security definer` RPCs) and `T-184` (fourteen user-owned tables) are unchanged (`T-237`). Rows `T-218` to `T-237`;
`T-161` replays listings with their `area`, and `T-100`, `T-112` and `T-161` expect the CNT1 content 1.3.0 that CNT2
imported in the same session (42 workouts, 8 programmes, 93 days, 20 free listings).
CW1a (D-052, RFC-0008, migrations `20261029120001`..`20261029120003`) adds user-built custom workouts: the catalog
curation table `custom_library_entries` (select listed rows, no write grant; written only by
`private.import_custom_library`), the user-owned `custom_workouts` (select and **delete** own) and
`custom_workout_items` (select own), the `security definer` RPCs `save_custom_workout` and `start_custom_workout`,
and the nullable `workout_sessions.workout_release_id`/`session_exercises.workout_item_id` with two checks. `P-002`
gains two executable functions and `custom_workouts` in the delete list; `P-004` reads **44** public tables (RFC-0008
said 43: CW1a-D03); `P-005` **fourteen**; `T-184` **sixteen** user-owned tables with one named `on delete set null`
edge (`workout_sessions_custom_fk`). Rows `T-238` to `T-255`.
CNT3a (D-056, RFC-0001 as amended, migrations `20261029180001`..`20261029180004`) adds the release children
`exercise_joint_loads` and `exercise_relations` (select via a non-draft release, no write grant), the tag columns and
translation fields (covered by the existing grants and policies) and item `per_side`/`target_rpe`. `P-004` reads **46**
public tables. Rows `T-278` to `T-286` (after RFC-0009's reservation of `T-256`..`T-277`, CNT3a-D08).
CNT3b (D-056, RFC-0009 M2–M9, migrations `20261029200001`..`20261029200009`) adds six catalog/curation tables, all
select-only for `authenticated` with no write grant and written only by `security invoker` private imports:
`free_workout_listing_topics`, `program_listings`, `content_sections`, `content_section_translations`,
`content_section_items` and `exercise_media_slots`. It adds `exercises.media_key`, `exercise_translations.search_text`
and the library's `library_area`/`default_reps`/`default_duration_seconds` (covered by the existing grants), replaces the
`media_assets` select policy with one equivalent policy that also admits slotted assets (`media_assets_select_visible`),
and adds a second `storage.objects` select policy (`exercise_media_select_slotted`). `P-004` reads **52** public tables;
`P-005` (fourteen definer RPCs) and `T-184` are unchanged; `P-008` expects the two Storage policies. Rows `T-256` to
`T-277`.
BEP2 (D-055, D-057, RFC-0010 §C–§H, migrations `20261029220001`..`20261029220007`) adds the session status `partial`,
`workout_sessions.resumes_session_id` (a self foreign key, `on delete set null`) and `resume_from_sort_order` (covered by
the existing select grant and policy), the user-owned `body_goals` (select, insert, update and delete own; restrictive
`body_goals_permanent_users_only` and `body_goals_require_health_notice_insert`/`_update`, the `body_measurements`
gates; insert `(user_id, target_weight_kg)`, update `(user_id, target_weight_kg)`, BEP2-D09), the private
`progress_resets` (RLS on, no policy, no grant), and the `security definer` RPCs `resume_workout` and
`reset_progress`; `abandon_workout` is replaced by its three-argument form (not added). `P-002` gains two executable
functions and `body_goals` in the delete, insert and update lists; `P-004` reads **53** public tables (RFC-0010 said
44 → 45 at `c38fe31`); `P-005` **sixteen**; `T-184` **eighteen** user-owned tables (RFC-0010 said 17:
`private.progress_resets` also cascades from `auth.users`, BEP2-D10) with the second named `set null` edge
`workout_sessions_resumes_session_id_fkey`; `T-142` allows the three `body_goals` restrictive policies; `T-204`
names `private.progress_resets` as the one user-owned table the export does not read. Rows `T-287` to `T-337`.
PI1a (D-057, RFC-0010 §G.1 on RFC-0009 §C.3.3, migration `20261029230001`) adds the personal-plan markers
`personal_level`/`personal_focus` to `public.program_listings` (both or neither; `unique (personal_level, personal_focus)`);
the M5 key `(family_key, level)` becomes an exclusion constraint that ignores marked rows (CNT5d-F04), so `T-265`'s
duplicate reports `23P01`. Grants, policies and the `P-004` table count are unchanged: the markers are columns of a
table `authenticated` already reads (listed rows) and no client role writes. The catalog and search exclusion is a read
rule of data-access 1.10.0 (`personal_level=is.null`), proved by `T-342` and over PostgREST. Rows `T-338` to `T-342`.
CNT7 (PI1a-F04, migration `20261030120001`) replaces `private.import_program_listings()` so that the report names the
markers on marked rows only; grants, policies and every rule are unchanged. Row `T-343`.
CNT8 (D-058, migration `20261030140001`) adds the release column `public.exercise_releases.hold` under the table's
existing grant and `exercise_releases_select_released` policy (no new grant, policy or table; `P-004` unchanged) and
teaches `private.import_exercise_catalog()` and the release fingerprint the flag. Rows `T-344` to `T-346`.
MED1 (RFC-0011 §C.3, §F; D-061; migrations `20261105120001` and `20261105120002`) adds the table
`public.content_media_slots` (select for `authenticated` when its workout, programme or section is visible; no write
grant), so `P-004` reads **54** public tables; widens `media_assets_select_visible` and the `storage.objects` policy
`exercise_media_select_slotted` with a content-slot branch (no new policy); adds `program_enrollments.restarted_from_enrollment_id`
under the existing select-own policy; and adds `public.restart_program`, the seventeenth `security definer` RPC
(`P-002`, `P-005`). Rows `T-347` to `T-366`.
DR13 (DR12-F01, RFC-0011 §E.3 rule 3; migration `20261105200001`) changes only `private.import_program_catalog()`'s
schedule precondition: a programme listed as `day_list` may end on a short week. No table, policy, grant or RPC
changes; the counts stay. Rows `T-367` to `T-369`; `T-100`'s week invariant follows the same rule.
CNT6 (RFC-0009 §I and §D.4, D-056, no migration) imported content 2.0.0 into development. The import
re-released the 1.x content (M8): release 1 of the re-released identities was retired, and release 2 now carries
a generated id. It changed no grant, policy or rule. It did change what these tests count and how their fixtures
find a release (CNT6-D05..D08, accepted at the CNT6 merge; recorded here by DOC9 for CNT6-F3/F05):

- the fixture ids of `000_setup.sql` and `1500` resolve to the **published** release of the same identity
  through `tests.current_*()`; on a database seeded from Git they are still the S06 ids (`T-110` reads them before it
  retires the release; `T-179` resolves two item ids the same way);
- `T-052` publishes the next free release number, since development holds release 2;
- the frozen-catalog rows count content 2.0.0 and accept a retired release only when a later published release
  of the same identity supersedes it;
- the import replays send the v2 payload shapes (listings with topics, the library as v2);
- the 1.1.0 backfill rows are scoped to the `content-import 1.1.0` releases;
- the curation rows start clean inside their savepoint: `T-262`..`T-270` clear programme listings and sections,
  `T-260` deletes the imported topics first, and `T-261` compares with the topic count before its dry run.

Every changed test carries a `CNT6:` comment. The rows below say what each test checks now. The Git-seeded path of
the helpers is checked the next time a fresh database is seeded (INF2/CI).

FB1 (D-035, RFC-0004, migration `20261021210001`) adds session feedback and difficulty adaptation: the
owner-writable table `public.session_feedback` (column grants, three own-row policies, a validation
trigger, no delete), the select-only history `public.program_enrollment_adjustments`, the private rule
table `private.prescription_adjustment_rules` (rule version 1 unapproved outside development), the eighth
`security definer` RPC `public.adjust_program_difficulty`, the enums `session_feel`,
`session_quit_reason` and `adjustment_source`, and rows `T-173` to `T-183` (RFC-0004's `T-170`..`T-180`,
renumbered +3 because FW1 had used `T-161`..`T-172`). `P-002` (six column-insert tables, three
column-update tables, one more executable function), `P-004` (40 tables) and `P-005` (eight `security
definer` RPCs) move with it; the policies of every existing table are unchanged.
Accepted: 2026-09-02
Owner: data/backend owner
Applies to: every object in the [data model inventory](DATA_MODEL.md#object-inventory), bucket `exercise-media`, and the roles `anon`, `authenticated`, `service_role` and `postgres`.

## Principles

1. Object privileges (`GRANT`) and row-level security are independent controls. A role reaches an object only with an explicit grant; it reads or writes a row only with a matching policy. A missing grant fails closed and is never repaired by a broad grant or a weaker policy (ADR-0002).
2. `anon` holds no privilege on any application object (D-015). Disabling anonymous sign-in does not remove the role, so tests still exercise it. **Guests are not `anon`** (D-029, ADR-0008 §2): an anonymous Supabase user runs as `authenticated` with `is_anonymous: true` in its JWT, owns its rows like any user, and is told apart only by the restrictive policy below. "Signed out" means no session at all, which stays denied everywhere.
3. `authenticated` receives exactly the grants listed below. Writable tables use column lists so defaults and server-stamped columns cannot be supplied by the client.
4. Every policy is command-specific and role-specific (`to authenticated`), uses `(select auth.uid())`, and `UPDATE` policies carry both `using` and `with check`. The one exception to "command-specific" is the restrictive `body_measurements_permanent_users_only` (SA1b), which is `for all` with both `using` and `with check` (S19 correction). Operations without a policy are denied even when a grant exists.
5. The twelve RPCs (six at acceptance; nine after S19's correction; twelve since SB3a) are `security definer`, owned by `postgres`, with `set search_path = ''`, fully qualified references, `revoke execute ... from public, anon` and `grant execute ... to authenticated`. No other `security definer` function is exposed.
6. The baseline migration revokes `postgres`'s default privileges in `public` for `anon` and `authenticated` on tables, sequences and functions, and revokes `EXECUTE` from `PUBLIC` on future functions. Existing-object grants are inventoried per environment (test `P-002`).
7. `service_role` keeps platform defaults for server-side use only; MVP application code never uses it. `postgres` is the trusted editor/migration role and bypasses RLS as table owner (residual risk `TM-25`).

## Schema privileges

| Schema | `anon` | `authenticated` | `service_role` | `postgres` |
|---|---|---|---|---|
| `public` | platform `USAGE` only; no object privilege | `USAGE` plus the object grants below | platform defaults | owner |
| `private` | none | none | platform defaults | owner |
| `storage` | none on `exercise-media` | `SELECT` on released objects via policy | platform defaults | policy author |

## Object privilege inventory

`S` = `SELECT`, `I(cols)` = `INSERT` on listed columns, `U(cols)` = `UPDATE` on listed columns, `D` = `DELETE`, `X` = `EXECUTE`. `anon` is omitted from the table because it is `none` for every row.

| Object | `authenticated` grant | Policies | Notes |
|---|---|---|---|
| `public.profiles` | `S`; `I(user_id, display_name, locale, timezone, unit_system, fitness_level, training_days_per_week, preferred_session_duration_seconds, onboarding_completed_at, week_starts_on)`; `U(same columns)` (`week_starts_on` since BEP1, `T-234`) | `profiles_select_own`, `profiles_insert_own`, `profiles_update_own` | `user_id` stays in the update list so PostgREST upsert works; `with check` pins it to the caller |
| `public.user_goals` | `S`; `I(user_id, goal_id)`; `D` | `user_goals_select_own`, `user_goals_insert_own`, `user_goals_delete_own` | replace by delete + insert; no `UPDATE` |
| `public.user_equipment` | `S`; `I(user_id, equipment_id)`; `D` | `user_equipment_select_own`, `user_equipment_insert_own`, `user_equipment_delete_own` | as above |
| `public.legal_document_versions` | `S` | `legal_document_versions_select_authenticated` | all versions readable so a user can see what they accepted |
| `public.user_consents` | `S`; `I(user_id, legal_document_version_id)` | `user_consents_select_own`, `user_consents_insert_own` | append-only; `accepted_at` is server-stamped; in force unless its latest `user_consent_changes` row is `withdrawn` (SB3a) |
| `public.user_consent_changes` | `S` | `user_consent_changes_select_own` | SB3a (RFC-0005 §C.3); append-only withdrawals and renewals; no insert, update or delete grant for any Data API role, written only by `change_consent`; cascades with the account and the consent row; `T-203`, `T-212` |
| `public.session_feedback` | `S`; `I(session_id, feel, quit_reason)`; `U(session_id, feel, quit_reason)` | `session_feedback_select_own`, `session_feedback_insert_own`, `session_feedback_update_own` | FB1; `user_id` defaults to `auth.uid()` and is not client-writable; `session_id` stays in the update list for the PostgREST merge upsert and the trigger `private.validate_session_feedback` refuses a changed key; no `DELETE` (rows leave by cascade); guests may answer; `T-173`..`T-176` |
| `public.body_measurements` | `S`; `I(user_id, client_measurement_id, measured_at, weight_kg, height_m, waist_m, body_fat_percent)`; `U(same columns)`; `D` | `body_measurements_select_own`, `body_measurements_insert_own`, `body_measurements_update_own`, `body_measurements_delete_own`; restrictive `body_measurements_permanent_users_only` (SA1b); restrictive `body_measurements_require_health_notice_insert` and `…_update` (SB3c) | own data only, permanent users only: a guest is denied every command (`T-142`); insert and update need an in-force current-version `health_notice` grant, select and delete do not (`T-217`); BEP1: `local_date` is readable but in neither write list (`T-222`), set by the trigger `private.set_body_measurement_local_date`, unique per user (`T-218`..`T-228`) |
| `public.body_goals` | `S`; `I(user_id, target_weight_kg)`; `U(user_id, target_weight_kg)`; `D` | `body_goals_select_own`, `body_goals_insert_own`, `body_goals_update_own`, `body_goals_delete_own`; restrictive `body_goals_permanent_users_only`; restrictive `body_goals_require_health_notice_insert`, `body_goals_require_health_notice_update` | BEP2 (RFC-0010 §G.2); one row per user; `user_id` stays in the update list for the PostgREST merge upsert (BEP2-D09); `updated_at` by trigger; destroyed by withdrawal and `delete_training_history`, kept by `reset_progress`, exported; `T-329`..`T-336` |
| `public.entitlement_definitions` | `S` | `entitlement_definitions_select_authenticated` | read-only |
| `public.program_release_entitlements` | `S` | `program_release_entitlements_select_authenticated` | read-only; four rows since SE1b (the Premium programmes' releases); read by the client per data-access 1.2.1 (SE1c) |
| `public.user_entitlement_grants` | `S` | `user_entitlement_grants_select_own` | no write grant for any Data API role |
| `public.custom_library_entries` | `S` | `custom_library_entries_select_listed` | CW1a; `using (unlisted_at is null)`; whole-table select (CW1a-D01); no write grant for any Data API role; written only by `private.import_custom_library` as `postgres`; `T-238`, `T-255` |
| `public.free_workout_listing_topics` | `S` | `free_workout_listing_topics_select_listed` | CNT3b (M4); topics of a listing with `unlisted_at is null`; no write grant; written only by `private.import_free_workout_listings` (`T-260`, `T-261`) |
| `public.program_listings` | `S` | `program_listings_select_listed` | CNT3b (M5); `using (unlisted_at is null)`; no write grant; written only by `private.import_program_listings` (`T-262`..`T-265`); PI1a markers `personal_level`/`personal_focus` under the same policy and grant (`T-338`..`T-342`) |
| `public.content_sections` | `S` | `content_sections_select_listed` | CNT3b (M6); `using (unlisted_at is null)`; no write grant; written only by `private.import_content_sections` (`T-266`..`T-270`) |
| `public.content_section_translations`, `public.content_section_items` | `S` | `content_section_translations_select_listed`, `content_section_items_select_listed` | CNT3b (M6); rows of a listed section only; no write grant (`T-267`) |
| `public.content_media_slots` | `S` | `content_media_slots_select_visible` | MED1 (RFC-0011 §C.3); slots whose workout has a listed `free_workout_listings` row or is scheduled by a published programme release, whose programme has a listed `program_listings` row, or whose section is listed; no write grant; written only by `private.import_content_media_slots` (`T-361`..`T-366`) |
| `public.exercise_media_slots` | `S` | `exercise_media_slots_select_published` | CNT3b (M7); slots of an exercise with a published release; no write grant; written only by `private.import_media_slots` (`T-272`..`T-274`) |
| `public.custom_workouts` | `S`; `D` | `custom_workouts_select_own`, `custom_workouts_delete_own` | CW1a; own rows only (`user_id = (select auth.uid())`), guests included; no insert or update grant: writes through `save_custom_workout`; a delete cascades to the items and sets `workout_sessions.custom_workout_id` null (`T-239`, `T-240`, `T-251`) |
| `public.custom_workout_items` | `S` | `custom_workout_items_select_own` | CW1a; own rows only (a plain `user_id` check: the composite FK pins the item's owner to its workout's); no write grant (`T-239`) |
| `public.free_workout_listings` | `S` | `free_workout_listings_select_listed` | FW1; `using (unlisted_at is null)`: an unlisted row is invisible; no write grant for any Data API role; written only by `private.import_free_workout_listings` as `postgres`; `T-161`; the nullable `area` (BEP1) is covered by the same grant and policy (`T-235`, `T-236`) |
| `public.free_access_state` | `S` | `free_access_state_select_authenticated` | S17, G-07; global singleton row, `using (true)`; no write grant for any Data API role; kept in sync with `private.runtime_config.free_access_until` by a trigger |
| `public.goals` | `S` | `goals_select_authenticated` | read-only |
| `public.goal_translations` | `S` | `goal_translations_select_authenticated` | read-only |
| `public.equipment` | `S` | `equipment_select_authenticated` | read-only |
| `public.equipment_translations` | `S` | `equipment_translations_select_authenticated` | read-only |
| `public.muscle_groups` | `S` | `muscle_groups_select_authenticated` | read-only |
| `public.muscle_group_translations` | `S` | `muscle_group_translations_select_authenticated` | read-only |
| `public.exercises` | `S` | `exercises_select_released` | visible only with a non-draft release |
| `public.exercise_releases` | `S` | `exercise_releases_select_released` | `status <> 'draft'`; CNT8 `hold` under the same policy and grant (`T-344`..`T-346`) |
| `public.exercise_translations` | `S` | `exercise_translations_select_released` | via parent release |
| `public.exercise_equipment` | `S` | `exercise_equipment_select_released` | via parent release |
| `public.exercise_muscles` | `S` | `exercise_muscles_select_released` | via parent release |
| `public.exercise_alternatives` | `S` | `exercise_alternatives_select_released` | via parent release |
| `public.exercise_joint_loads`, `public.exercise_relations` | `S` | `exercise_joint_loads_select_released`, `exercise_relations_select_released` | CNT3a; via parent release; no write grant (`T-280`, `T-281`) |
| `public.media_assets` | `S` | `media_assets_select_visible` | via `exercise_media` and a non-draft release, **or** (CNT3b M7) via a slot of an exercise with a published release, **or** (MED1) via a readable `content_media_slots` row; one policy since `20261029200009` (was `media_assets_select_released`), so the advisor's `0006` stays clear (`T-060`, `T-273`) |
| `public.exercise_media` | `S` | `exercise_media_select_released` | via parent release |
| `public.programs` | `S` | `programs_select_released` | visible only with a non-draft release |
| `public.program_releases` | `S` | `program_releases_select_released` | `status <> 'draft'` |
| `public.program_translations` | `S` | `program_translations_select_released` | via parent release |
| `public.program_days` | `S` | `program_days_select_released` | via parent release |
| `public.workouts` | `S` | `workouts_select_released` | visible only with a non-draft release |
| `public.workout_releases` | `S` | `workout_releases_select_released` | `status <> 'draft'` |
| `public.workout_release_translations` | `S` | `workout_release_translations_select_released` | via parent release |
| `public.workout_blocks` | `S` | `workout_blocks_select_released` | via parent release |
| `public.workout_items` | `S` | `workout_items_select_released` | via `workout_blocks` and a non-draft release |
| `public.program_enrollments` | `S` | `program_enrollments_select_own` | writes only through RPCs; MED1 `restarted_from_enrollment_id` under the same policy, `on delete set null` (`T-358`, `T-359`) |
| `public.workout_sessions` | `S` | `workout_sessions_select_own` | writes only through RPCs; a free session (FW1) has `enrollment_id`/`program_day_id` both null and the same owner policy (`T-172`) |
| `public.program_enrollment_adjustments` | `S` | `program_enrollment_adjustments_select_own` | FB1; append-only level history, written only by `adjust_program_difficulty`; `T-177` |
| `public.session_exercises` | `S` | `session_exercises_select_own` | via owning session |
| `public.set_logs` | `S` | `set_logs_select_own` | via owning session |
| `public.enroll_in_program` | `X` | n/a | `security definer` |
| `public.leave_program` | `X` | n/a | `security definer` |
| `public.start_workout` | `X` | n/a | `security definer` |
| `public.start_free_workout` | `X` | n/a | `security definer` (FW1, the seventh); `T-161`..`T-172` |
| `public.adjust_program_difficulty` | `X` | n/a | `security definer` (FB1, the eighth); `T-178`, `T-179` |
| `public.record_set_logs` | `X` | n/a | `security definer` |
| `public.complete_workout` | `X` | n/a | `security definer` |
| `public.abandon_workout` | `X` | n/a | `security definer`; since BEP2 `abandon_workout(uuid, timestamptz, integer default null)` decides `partial` or `abandoned` (RFC-0010 §C.3); `T-287`..`T-294` |
| `public.delete_my_account` | `X` | n/a | `security definer` (SB2, the ninth); deletes only the caller's `auth.users` row behind the token `DELETE_MY_ACCOUNT`; `T-184`..`T-189` (row added by S19) |
| `public.change_consent` | `X` | n/a | `security definer` (SB3a, the tenth); withdraws or renews the caller's `health_notice` grant only; a withdrawal destroys the caller's training and body records (`WITHDRAW_HEALTH_NOTICE`); 20 changes per 24 h; `T-207`..`T-209`, `T-213` |
| `public.delete_training_history` | `X` | n/a | `security definer` (SB3a, the eleventh); destroys the caller's sessions, enrolments and body measurements behind the token `DELETE_TRAINING_HISTORY`; `T-210`, `T-213` |
| `public.export_my_data` | `X` | n/a | `security definer` (SB3a, the twelfth); reads every user-owned table predicated on the caller, plus three `auth.users` columns and the provider names; 3 exports per 24 h; SB3c: optional `p_sections` and `p_after_session_id`, at most 100 sessions per paged call, every call of one export reuses its request id (one slot); `T-204`..`T-206`, `T-211`, `T-213`, `T-215`, `T-216` |
| `public.save_custom_workout` | `X` | n/a | `security definer` (CW1a, the thirteenth); writes only the caller's definition by `(id, user_id)`; another user's id is a mismatch without detail; per-user advisory lock (`T-241`..`T-244`, `T-254`) |
| `public.start_custom_workout` | `X` | n/a | `security definer` (CW1a, the fourteenth); inserts only the caller's session; links only the caller's own definition (`T-245`..`T-249`, `T-254`) |
| `public.resume_workout` | `X` | n/a | `security definer` (BEP2, the fifteenth); resumes only the caller's own `partial` session (another user's id is `SESSION_NOT_FOUND` without detail), one resumption per source, copying the source's snapshot; `T-295`..`T-304`, `T-328` |
| `public.restart_program` | `X` | n/a | `security definer` (MED1, RFC-0011 §F.3, the seventeenth); abandons the caller's active enrolment (a completed one stays) and starts a new one at day 1 on the programme's published release, deleting nothing; idempotent on `p_client_enrollment_id`; `T-347`..`T-360` |
| `public.reset_progress` | `X` | n/a | `security definer` (BEP2, the sixteenth); deletes only the caller's sessions and enrolments created up to the request's recorded cutoff behind the token `RESET_PROGRESS`; keeps body data, goals, custom workouts and consents; `T-321`..`T-328` |
| `public.metrics_totals` | `S` | n/a (view, `security_invoker`) | S17; RLS of `workout_sessions`/`set_logs` applies through the invoker role |
| `public.metrics_weekly_goal` | `S` | n/a (view, `security_invoker`) | S17; RLS of `profiles`/`workout_sessions` applies through the invoker role |
| `public.metrics_program_progress` | `S` | n/a (view, `security_invoker`) | S17; RLS of `program_enrollments`/`workout_sessions`/`program_days` applies through the invoker role |
| `public.metrics_current_streak` | `X` | n/a | S17; `security invoker`, not `security definer`; redefined by FW1 for streak rule M2 (`T-170`) |
| `public.metrics_best_streak` | `X` | n/a | BEP1 (RFC-0007 §C.3); `security invoker`, no `private` reference; the longest run under M2 and the current run (`T-229`..`T-232`, `T-237`) |
| `private.import_exercise_catalog`, `private.import_program_catalog` and the four `private.*_canonical` helpers | none (`security invoker`, `private` has no `USAGE`) | n/a | trusted-admin content imports (S11, S14); `T-097`, `T-107` |
| `private.import_free_workout_listings`, `private.substitution_map`, `private.snapshot_session_exercises` | none (`security invoker`, revoked from `PUBLIC`/`anon`/`authenticated`, `private` has no `USAGE`) | n/a | FW1; the listing import (trusted admin, `T-161`; replaced by BEP1 to accept and compare `area`, `T-236`) and the substitution rules and snapshot shared by `start_workout` and `start_free_workout` (`T-162`) |
| `private.snapshot_custom_session_exercises`, `private.custom_workout_json`, `private.custom_item_canonical`, `private.custom_name_valid`, `private.custom_session_matches`, `private.import_custom_library` | none (`security invoker`, revoked from `PUBLIC`/`anon`/`authenticated`) | n/a | CW1a; called only inside the two definer RPCs or by `postgres` for the import (`T-254`) |
| `private.exercise_library_area_v1`, `private.import_program_listings`, `private.import_content_sections`, `private.import_media_slots`, `private.exercise_media_key`, `private.exercise_media_slot_check`, `private.exercise_media_poster_check`, `private.search_normalize`, `private.exercise_search_text`, `private.exercise_translation_search_text` | none (`security invoker`/trigger, revoked from `PUBLIC`/`anon`/`authenticated`, `private` has no `USAGE`) | n/a | CNT3b (RFC-0009 M3–M9); the imports run as the trusted admin only (S04-D02); `import_custom_library` and `import_free_workout_listings` were replaced with the same signatures; the canonical helpers gained the exercise release number (M8, DOC7-F01) |
| `private.set_body_measurement_local_date`, `private.assert_one_body_measurement_per_day` | none (`security invoker`, revoked from `PUBLIC`/`anon`/`authenticated`) | n/a | BEP1; the `body_measurements` before insert/update trigger (derived day, `measured_at` bounds) and the M1 duplicate guard (`T-228`); not counted by `P-005` (`T-237`) |
| `private.adjusted_target`, `private.adjustment_rule_usable`, `private.adjustment_json`, `private.validate_session_feedback` | none (`security invoker`/trigger, revoked from `PUBLIC`/`anon`/`authenticated`, `private` has no `USAGE`) | n/a | FB1; the scaling rule (`T-180`), the approval gate, the RPC answer and the feedback validation trigger (it raises directly and calls no private helper, so it runs as the writing user) |
| `private.free_access_until`, `private.free_access_active`, `private.sync_free_access_state` | none (`security invoker`/trigger, `private` has no `USAGE`) | n/a | S17; called only from inside the `security definer` RPCs `enroll_in_program` (through `private.can_access_program_release`), `start_workout` and `start_free_workout` (S19 correction), or by the `runtime_config` trigger itself, all already running as `postgres` |
| `private.grant_founders_membership`, `private.reconcile_founders_grants` | none (`security invoker`, revoked from `PUBLIC`/`anon`/`authenticated`, `private` has no `USAGE`) | n/a | SE1; issues the founders' `promotion` grant (`founders-v1:<user_id>`, idempotent on the grant table's unique key) to permanent accounts created inside the configured window; the reconciliation runs every 15 minutes by pg_cron job `azm_reconcile_founders_grants` as `postgres`; `T-150`..`T-153` |
| `private.founders_membership_on_auth_user` | none (trigger function, revoked from `PUBLIC`/`anon`/`authenticated`) | n/a | SE1; `security definer` owned by `postgres` with `search_path = ''`, because GoTrue writes `auth.users` as `supabase_auth_admin`; fired by `azm_founders_membership_on_insert` (permanent sign-up) and `azm_founders_membership_on_link` (`is_anonymous` true → false); catches every error as a warning so auth never fails; `T-153` |
| `private.delete_idle_guests` | none (`security invoker`, revoked from `PUBLIC`/`anon`/`authenticated`, `private` has no `USAGE`) | n/a | SA1b; deletes anonymous users idle for at least 30 days (ADR-0008 §3); run daily at 03:17 UTC by pg_cron job `azm_delete_idle_guests` as `postgres`; `T-145`..`T-148` |
| `private.runtime_config` | none | RLS enabled, no policy | `postgres` only |
| `private.release_events` | none | RLS enabled, no policy | `postgres` only |
| `private.prescription_adjustment_rules` | none | RLS enabled, no policy | FB1; `postgres` only; approval is a reviewed update (runbook `prescription-adjustment-rules.md`) |
| `private.data_export_requests` | none | RLS enabled, no policy | SB3a; the export rate limit's request times; written only by `export_my_data`; purged daily by pg_cron job `azm_purge_export_requests` (03:29 UTC, `private.purge_export_requests()`); `T-211` |
| `private.progress_resets` | none | RLS enabled, no policy | BEP2 (RFC-0010 §F.2); the cutoff of each `reset_progress` request; written only by `reset_progress`, which purges the caller's rows older than 30 days; cascades with the account; not exported (BEP2-D10); `T-324`, `T-327`, `T-328` |
| `private.consent_in_force`, `private.destroy_training_records`, `private.data_rights_limits`, `private.purge_export_requests` | none (`security invoker`, revoked from `PUBLIC`/`anon`/`authenticated`, `private` has no `USAGE`) | n/a | SB3a; called only from the `security definer` RPCs, the profile trigger or pg_cron, all running as `postgres`; `T-213` |
| `storage.buckets/exercise-media` | `S` on objects via policy | `exercise_media_select_released`, `exercise_media_select_slotted` | private bucket; no insert/update/delete policy; the second policy (CNT3b M7) admits a file bound by a slot of an exercise with a published release (`T-273`) |

Every `public` and `private` table runs `alter table ... enable row level security` in the migration that creates it. No table uses `force row level security`; `postgres` and `service_role` are trusted server-side roles by design.

## Policy definitions

Owner scope (`profiles` shown; `user_goals`, `user_equipment`, `user_consents`, `body_measurements` and `user_entitlement_grants` use the same predicate on `user_id` for the commands they are granted):

```sql
create policy profiles_select_own on public.profiles
  for select to authenticated using (user_id = (select auth.uid()));
create policy profiles_insert_own on public.profiles
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy profiles_update_own on public.profiles
  for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
```

Guests and body data (SA1b, ADR-0008 §2). A restrictive policy is ANDed with the permissive owner
policies above, so no permissive policy can reopen the table to a guest. `is not true` treats a token
without the claim as permanent, which is how every user created before D-029 behaves. The JWT is read
in a sub-select so that it is evaluated once per statement (advisor lint `0003`):

```sql
create policy body_measurements_permanent_users_only on public.body_measurements
  as restrictive for all to authenticated
  using (((select auth.jwt()) ->> 'is_anonymous')::boolean is not true)
  with check (((select auth.jwt()) ->> 'is_anonymous')::boolean is not true);
```

It was the only restrictive policy in `public` until SB3c (`T-142`). Future billing or purchase objects (ADR-0009)
use the same predicate.

Body data and the health notice (SB3c, RFC-0005 Q-1). Two more restrictive policies on the same table refuse
an insert or update unless the caller's current-version `health_notice` grant is in force (no change, or the
latest change `renewed`). The predicate inlines `private.consent_in_force()` because client roles have no usage
on `private`; it runs as the caller, whose consents and changes are select-own. Select and delete stay open to
the owner, so a user can still read and erase their own rows after a withdrawal (`T-217`):

```sql
create policy body_measurements_require_health_notice_insert on public.body_measurements
  as restrictive for insert to authenticated
  with check (exists (select 1 from public.user_consents uc
    join public.legal_document_versions v on v.id = uc.legal_document_version_id
    where uc.user_id = (select auth.uid()) and v.document_kind = 'health_notice' and v.is_current
      and coalesce((select c.change from public.user_consent_changes c where c.consent_id = uc.id
                    order by c.sequence_number desc limit 1), 'renewed') = 'renewed'));
-- body_measurements_require_health_notice_update: the same with check, for update, using (true).
```

Read-only reference, legal and entitlement lookups:

```sql
create policy goals_select_authenticated on public.goals
  for select to authenticated using (true);
```

Catalog releases and identities:

```sql
create policy exercise_releases_select_released on public.exercise_releases
  for select to authenticated using (status <> 'draft');

create policy exercises_select_released on public.exercises
  for select to authenticated using (exists (
    select 1 from public.exercise_releases r
    where r.exercise_id = exercises.id and r.status <> 'draft'));
```

Release children (`exercise_translations` shown; every child table uses its own parent column, and `workout_items` joins through `workout_blocks`):

```sql
create policy exercise_translations_select_released on public.exercise_translations
  for select to authenticated using (exists (
    select 1 from public.exercise_releases r
    where r.id = exercise_translations.exercise_release_id and r.status <> 'draft'));

-- 20261029200009 (CNT3b): the S06 `media_assets_select_released` and M7's slot policy merged into one.
create policy media_assets_select_visible on public.media_assets
  for select to authenticated using (
    exists (
      select 1 from public.exercise_media em
      join public.exercise_releases r on r.id = em.exercise_release_id
      where em.media_asset_id = media_assets.id and r.status <> 'draft')
    or exists (
      select 1 from public.exercise_media_slots s
      join public.exercise_releases r on r.exercise_id = s.exercise_id and r.status = 'published'
      where s.media_asset_id = media_assets.id));

create policy workout_items_select_released on public.workout_items
  for select to authenticated using (exists (
    select 1 from public.workout_blocks b
    join public.workout_releases r on r.id = b.workout_release_id
    where b.id = workout_items.workout_block_id and r.status <> 'draft'));
```

Execution rows:

```sql
create policy workout_sessions_select_own on public.workout_sessions
  for select to authenticated using (user_id = (select auth.uid()));

create policy set_logs_select_own on public.set_logs
  for select to authenticated using (exists (
    select 1 from public.workout_sessions s
    where s.id = set_logs.session_id and s.user_id = (select auth.uid())));
```

`session_exercises_select_own` and `program_enrollments_select_own` follow the same two shapes.

## Storage

| Setting | Value |
|---|---|
| Bucket | `exercise-media`, `public = false` |
| `file_size_limit` | 52428800 (50 MiB) |
| `allowed_mime_types` | `image/jpeg`, `image/png`, `image/webp`, `video/mp4` |
| Object naming | `exercises/<exercise-slug>/<release_number>/<role>.<ext>`; since S11 a check constraint on `media_assets.object_path` enforces it (`<role>` is `primary_image`, `primary_video` or `thumbnail`; `<ext>` is `jpg`, `jpeg`, `png`, `webp` or `mp4`) |
| Uploads | only the reviewed import (S11) as a trusted admin; never the app. Development uploads nothing at all: it carries `bundled_placeholder` media only, so the bucket is empty there |
| Rights | since S11 an `azm_proprietary` asset must carry `rights_reference` (1-200 chars), so a Storage-backed asset cannot exist without its AZM rights record (D-003) |

```sql
create policy exercise_media_select_released on storage.objects
  for select to authenticated using (
    bucket_id = 'exercise-media'
    and exists (
      select 1
      from public.media_assets ma
      join public.exercise_media em on em.media_asset_id = ma.id
      join public.exercise_releases r on r.id = em.exercise_release_id
      where ma.storage_provider = 'supabase_storage'
        and ma.bucket_id = storage.objects.bucket_id
        and ma.object_path = storage.objects.name
        and r.status <> 'draft'));
```

CNT3b (RFC-0009 §F, M7) widens the object naming: `exercises/<media_key>/<variant>/<role>-vNN.<ext>` (`<variant>` is
`neutral`, `male` or `female`; `<role>` adds `poster`) is accepted beside the S11 pattern, and a second policy serves a
file bound by `exercise_media_slots` (MED1, `20261105120001`, recreates it with a second branch: or a file bound by a
readable `content_media_slots` row at `content/<workout|program|section>/<slug or key>/<variant>/<role>-vNN.webp`):

```sql
create policy exercise_media_select_slotted on storage.objects
  for select to authenticated using (
    bucket_id = 'exercise-media'
    and exists (
      select 1
      from public.media_assets ma
      join public.exercise_media_slots s on s.media_asset_id = ma.id
      join public.exercise_releases r on r.exercise_id = s.exercise_id and r.status = 'published'
      where ma.storage_provider = 'supabase_storage'
        and ma.bucket_id = storage.objects.bucket_id
        and ma.object_path = storage.objects.name));
```

The client requests a short-lived signed URL for a referenced `object_path`; the policy is what makes signing succeed or fail. Bundled placeholders never touch Storage.

## Allow/deny test matrix

Identities: `ANON` (role `anon`), `A` and `B` (two `authenticated` users with distinct `auth.uid()`), `G` and `H` (two guests: `authenticated`, `auth.users.is_anonymous = true` and `is_anonymous: true` in the claims, SA1b), `PG` (`postgres`). Every test runs after a clean reset against the synthetic seed; entitlement fixtures are created inside the test transaction because the seed must contain no mapping or grant.

Privilege and configuration tests:

| ID | Check | Expected |
|---|---|---|
| `P-001` | `information_schema.role_table_grants` and `role_routine_grants` for `anon` on `public`/`private` | zero rows |
| `P-002` | grants for `authenticated` compared with the inventory above, including column lists | exact match, nothing extra |
| `P-003` | `has_schema_privilege('anon'/'authenticated', 'private', 'USAGE')` | false |
| `P-004` | `pg_class.relrowsecurity` for every `public` and `private` table | true |
| `P-005` | every `public` function: `prosecdef` true only for the seventeen RPCs (sixteen until MED1 added `restart_program`; fourteen until BEP2 added `resume_workout` and `reset_progress`; twelve until CW1a added `save_custom_workout` and `start_custom_workout`; six until FW1 added `start_free_workout`, seven until FB1 added `adjust_program_difficulty`, eight until SB2 added `delete_my_account`, nine until SB3a added `change_consent`, `delete_training_history` and `export_my_data`); `proconfig` contains `search_path=`; no `EXECUTE` for `PUBLIC` or `anon` | pass |
| `P-006` | `pg_default_acl` for role `postgres` in `public` | no entry granting `anon` or `authenticated` |
| `P-007` | `pg_event_trigger` name `ensure_rls`; `pg_proc` `public.rls_auto_enable`; event triggers owned by `postgres` | none |
| `P-008` | bucket `exercise-media` settings and `storage.objects` policies | private, limits as above, exactly one `select` policy, no write policy |

Row and workflow tests:

| ID | Identity | Action | Expected |
|---|---|---|---|
| `T-001` | `A`, `B`, `ANON` | select `profiles` | `A` sees only own row; `B` sees zero rows for `A`; `ANON` permission denied |
| `T-002` | `A` | insert `profiles` with `user_id = B` | denied by `with check` |
| `T-003` | `A` | update own `locale`; update `B`'s row | own: 1 row; other: 0 rows |
| `T-004` | `A` | set `onboarding_completed_at` before consents; then after four current consents, goal, level and days | `CONSENTS_MISSING`/`ONBOARDING_INCOMPLETE`; then success with server-stamped value |
| `T-005` | `A` | insert current consent; duplicate; superseded version; update/delete a consent | ok; unique violation; `CONSENT_VERSION_NOT_CURRENT`; permission denied |
| `T-006` | `A`, `B` | insert/delete own `user_goals`/`user_equipment`; insert for `B`; `B` selects `A`'s rows | ok; denied; zero rows |
| `T-007` | `A`, `B` | insert/update/delete own `body_measurements`; negative weight; `B` selects | ok; check violation; zero rows |
| `T-008` | `ANON` | select every `public` table; call every RPC | permission denied everywhere |
| `T-010` | `A` | select `exercise_releases` | published and retired rows only, never draft |
| `T-011` | `A` | select translations, equipment, muscles, alternatives, media and `media_assets` of a draft release | zero rows |
| `T-012` | `A` | insert/update/delete any catalog or reference row | permission denied |
| `T-013` | `A` | select `exercises`/`programs`/`workouts` with only draft releases | zero rows |
| `T-014` | `A` | select `program_days`, `workout_blocks`, `workout_items` of draft and published releases | draft hidden; published visible |
| `T-020` | `A`, `B` | select `user_entitlement_grants`; `A` inserts/updates/deletes a grant | own rows only; permission denied |
| `T-021` | `A` | select `program_release_entitlements`; insert one | readable; permission denied |
| `T-022` | `A` | enroll into a release with a requirement: no grant; effective grant; expired grant; revoked grant | `ENTITLEMENT_REQUIRED`; ok; `ENTITLEMENT_REQUIRED`; `ENTITLEMENT_REQUIRED` |
| `T-030` | `A` | `enroll_in_program` twice with the same client id | one row; second call `created = false` |
| `T-031` | `A` | enroll into a second program while active | `ENROLLMENT_ACTIVE_EXISTS` |
| `T-032` | `A` | enroll before onboarding completion | `ONBOARDING_INCOMPLETE` |
| `T-033` | `A` | `start_workout` with `B`'s enrollment id or a draft release's day | `ENROLLMENT_NOT_FOUND` / `PROGRAM_DAY_NOT_FOUND` |
| `T-034` | `A` | `start_workout` replay with same client id; replay with different day | same session, `created = false`; `IDEMPOTENCY_PAYLOAD_MISMATCH` |
| `T-035` | `A` | second `start_workout` with a new client id while one is active | `SESSION_ACTIVE_EXISTS` |
| `T-036` | `A` | substitution outside `exercise_alternatives` or to an unpublished exercise | `SUBSTITUTION_INVALID` |
| `T-037` | `A` | `record_set_logs` identical replay; changed payload; replay after completion (identical / changed) | `unchanged`; `updated`; `unchanged` / `SESSION_NOT_ACTIVE` |
| `T-038` | `A` | same slot with a different client id; RPE 7.3; reps -1; 201 items | `SET_SLOT_CONFLICT`; `SET_LOG_INVALID`; `SET_LOG_INVALID`; `PAYLOAD_TOO_LARGE` |
| `T-039` | `A` | `complete_workout` twice | one completed row; second `already_completed = true`; totals equal the set logs |
| `T-040` | `A` | `abandon_workout` after completion; `complete_workout` after abandonment | `SESSION_NOT_ACTIVE` both ways |
| `T-041` | `A`, `B` | `B` selects `A`'s enrollments, sessions, session exercises, set logs; `A` inserts/updates/deletes them directly | zero rows; permission denied |
| `T-042` | `A` | complete the last remaining program day | enrollment `completed` with `completed_at` |
| `T-043` | `A` | `started_at` 15 days ago or 10 minutes ahead; `finished_at` before `started_at`; 25-hour session | `TIMESTAMP_OUT_OF_RANGE`; `TIMESTAMP_OUT_OF_RANGE`; `SESSION_DURATION_INVALID` |
| `T-044` | `A` | `leave_program` with an active session; after abandoning it; replay | `SESSION_ACTIVE_EXISTS`; ok; `already_abandoned = true` |
| `T-050` | `PG` | update a published release column; publish -> retire; retire -> publish; delete published; delete draft | `RELEASE_IMMUTABLE`; ok; `RELEASE_IMMUTABLE`; `RELEASE_IMMUTABLE`; ok with cascade |
| `T-051` | `PG` | insert/update/delete a child of a published release | `RELEASE_IMMUTABLE` |
| `T-052` | `PG` | publish without both approved locales; without a primary muscle; without media; program with an unpublished workout; second published release for one identity | `RELEASE_PUBLISH_BLOCKED` x4; unique violation |
| `T-053` | `PG` | publish placeholder media with `runtime_config.environment = 'production'`; with `local` | `PLACEHOLDER_MEDIA_FORBIDDEN`; ok |
| `T-054` | `PG` | every transition | one `private.release_events` row per transition |
| `T-060` | `A`, `ANON` | select `storage.objects` for an object of a published release; of a draft release; unreferenced; as `ANON`; insert/delete as `A` | visible; hidden; hidden; denied; denied |
| `T-070` | `PG` | seed invariants | `program_release_entitlements` and `user_entitlement_grants` empty; `premium` exists; every active reference row and published release has approved `ar` and `en`; `environment = 'development'` |
| `T-071` | `PG` | delete a synthetic `auth.users` row | every owned row in the 36 tables disappears; no orphan |
| `T-080` | `A` | the S07 onboarding statement sequence and its replay: profile upsert, goal replace, four consents with `on_conflict=user_id,legal_document_version_id`, then the completion update | every statement reaches only the caller's rows; the ignore-duplicates replay inserts nothing; a plain consent re-insert is `23505`; the server stamps and keeps `onboarding_completed_at` |
| `T-081` | `A` | consents recorded in one locale while the profile is in the other; then one required kind missing | locale-independent completion; `CONSENTS_MISSING` with `details.missing_kinds` naming exactly the missing kind |
| `T-082` | `A`, `B`, `ANON` | read `legal_document_versions`; record a consent for `B`; read `B`'s consents | current version of every kind in both locales; consent for another user denied; other users' evidence invisible; `ANON` denied |
| `T-090` | `PG` | frozen D-010 catalog invariants after a clean replay | exactly the seed payload's count of published exercise releases (`tests.expected_published_exercises()`, rendered with seed 010 into `001_content_counts.sql` since CNT3b; 30 for content 1.1.0, the v2 shards' count since CNT6), one per identity, no draft release and no retired release unless a later published release of the same identity supersedes it (CNT6, ADR-0003), both approved locales, a primary muscle and exactly one `primary_image` each, authored provenance, the four S06 identities intact, every alternative published, all three difficulties present |
| `T-091` | `PG` | development media boundary; publish placeholder media with `environment = 'production'` then `development` | every asset is a `bundled_placeholder` under `development_placeholder` with a frozen key and no Storage object; `PLACEHOLDER_MEDIA_FORBIDDEN`; then ok |
| `T-092` | `PG` | import two entries and inspect the result | both `created`; `published` with `published_at` stamped by the trigger and `published_by` from the manifest; `release_number` 1; `private.release_events` shows `draft` then `published`; both locales, primary media and primary muscle attached |
| `T-093` | `PG` | import dry run, then the real run, then the same payload again | the dry run plans two creations and writes no exercise, release or media asset; the real run creates two; the replay reports `skipped` for both and duplicates nothing |
| `T-094` | `PG` | re-import a changed entry without and then with `p_allow_new_release` | `CONTENT_IMPORT_BLOCKED` and the published release untouched; then one `updated`: the old release is `retired` with its original content, the new one is `release_number` 2, and exactly one release stays published |
| `T-095` | `PG` | import an entry whose exercise already has a draft release | `CONTENT_IMPORT_BLOCKED`; nothing is written next to the draft |
| `T-096` | `PG` | import payloads that are empty, hold duplicate slugs, invent a muscle code, self-reference or dangle an alternative, carry no primary muscle, carry one locale, or carry no primary media | `CONTENT_IMPORT_INVALID` or `CONTENT_REFERENCE_MISSING` each time, and no failed precondition writes a row |
| `T-097` | `A`, `PG` | function privileges on `private.import_exercise_catalog`; call it as `A` | no `EXECUTE` for `anon` or `authenticated`; `security invoker` with a pinned `search_path`; `A` is denied at the schema boundary (`42501`) |
| `T-098` | `PG` | `media_assets` rows: a complete proprietary video; then no rights reference, an object path off the convention, an unknown role in the path, a Storage row that also claims a placeholder key, a placeholder claiming the proprietary licence, and an over-long rights reference | the first is accepted; every other insert or update fails the check constraints (`23514`) |
| `T-099` | `PG` | set `environment = 'staging'`, then import | the report names the `proprietary` variant; proprietary media without a rights reference or with no primary media is refused; the applied row is the `supabase_storage` asset with the frozen object path |
| `T-100` | `PG` | frozen D-010 program invariants after a clean replay | exactly 366 published workout and 38 published program releases (content 2.0.0 since CNT6; 42 and 8 for 1.3.0, 11 and 6 before CNT2), none draft, a retired release only when a later published release supersedes it (CNT6), both approved locales, every day schedules a published workout and every item a published exercise, every grid week carries `sessions_per_week` days and every day list ends on a day with `sessions_per_week` = days ÷ weeks rounded (DR13), block/item positions contiguous from 1, all four goals and three difficulties covered, `published_by` from a manifest actor (`program-import` 1.1.0, 1.2.0, 1.3.0 or 2.0.0), the S06 `home-start`/`full-body-a`/item ids intact as the fixtures resolve them (the published release since CNT6) |
| `T-101` | `PG`, `A` | the unique keys behind the paged reads; duplicate positions; the ordered reads as a user | `(program_release_id, week_number, day_number)`, `(workout_release_id, sort_order)` and `(workout_block_id, sort_order)` are unique constraints and a duplicate position is `23505`; the 12 days of the 4-week program read in `(week, day)` order with distinct positions; blocks and items read in `sort_order`; draft rows stay invisible |
| `T-102` | `PG` | import one workout and one program, inspect the result | both `created`; published with `published_at` stamped by the trigger and `published_by` from the manifest; `private.release_events` shows `draft` then `published` for both; both locales; the day points at the workout release published in the same run and the item at the published exercise release |
| `T-103` | `PG` | program import dry run, then the real run, then the same payload again | the dry run plans the creations and writes no release, identity or day; the real run creates them; the replay reports `skipped` for every entry and duplicates nothing |
| `T-104` | `PG` | re-import a changed workout without and then with `p_allow_new_release` | `CONTENT_IMPORT_BLOCKED` with the published workout untouched; then the workout **and** the program that schedules it are `updated`: both old releases `retired` with their original content, both new ones are `release_number` 2, the new program day points at the new workout release, exactly one release of each stays published, and a further replay is a no-op |
| `T-105` | `PG` | re-import a changed workout with `p_allow_new_release` while a published program that schedules it is absent from the payload | the dry run names the dependent program; the real run is `CONTENT_IMPORT_BLOCKED` and nothing is written |
| `T-106` | `PG` | program payloads that are empty, hold duplicate slugs, name an unknown exercise, an exercise with only a draft release, `rounds > 1` on a straight block, one locale, an invented goal, a day outside the payload, a week beyond the duration, or too few days for `sessions_per_week` | `CONTENT_IMPORT_INVALID` or `CONTENT_REFERENCE_MISSING` each time, and no failed precondition writes a row |
| `T-107` | `A`, `PG` | function privileges on `private.import_program_catalog` and its canonical helpers; call it as `A` | no `EXECUTE` for `anon` or `authenticated`; `security invoker` with a pinned `search_path` on all five; `A` is denied at the schema boundary (`42501`) |
| `T-108` | `A` | `enroll_in_program` with no profile; a partial profile; every prerequisite present but the completion never sent | `ONBOARDING_INCOMPLETE` (`PT412`) with `details.missing` exactly `[consents, goal, fitness_level, training_days_per_week]`, `[consents, goal, training_days_per_week]` and `[onboarding_completed_at]` |
| `T-109` | `A` | a session started 26 hours ago: abandon now; complete now; abandon at `started_at + 24h`; replay an identical set on the abandoned session; add a set | `SESSION_DURATION_INVALID`; `SESSION_DURATION_INVALID`; ok; `unchanged`; `SESSION_NOT_ACTIVE` |
| `T-110` | `A`, `B`, `PG` | retire the release `A` is enrolled in, then start and complete a workout; `B` enrolls into it; `A` leaves; an entitlement grant revoked after enrollment | the pinned retired release serves `A`'s start (8-exercise snapshot, content 1.1.0) and completion; `RELEASE_NOT_AVAILABLE` for `B`; leave ok; `ENTITLEMENT_REQUIRED` on start |
| `T-111` | `A` | enroll in the 4-week launch program and start and complete all 12 days through the RPCs | week 1 day 1 snapshots eight exercises (content 1.1.0) in block-then-item order with a duration warm-up; the enrollment stays `active` through day 11 and is `completed` with day 12; twelve completed sessions on twelve distinct days |
| `T-112` | `A` | read the launch content the way S13 will | 38 published programs with Arabic titles, 366 workouts, the items of a launch workout with their published exercises and translations, the circuit's `rounds`, and all 891 days of the published releases (823 at CNT6, 891 after the DR12I import; 8, 42 and 93 for 1.3.0; six, eleven and 53 before CNT2, BEP1) |
| `T-120` | `A`, `B` | `enroll_in_program` into a release requiring an entitlement, with `private.runtime_config.free_access_until` unset, then set in the future, then set in the past | `ENTITLEMENT_REQUIRED`; the mirror `public.free_access_state` reflects the write; an active window enrolls with no grant; an expired window is `ENTITLEMENT_REQUIRED` again |
| `T-121` | `A` | `start_workout` on a gated release enrolled during an active free period, then the period expires before starting, then is reactivated | `ENTITLEMENT_REQUIRED` on the expired attempt (proving `start_workout`'s own inline check, independent of `enroll_in_program`'s); succeeds once reactivated |
| `T-122` | `A`, `B`, `ANON` | read `public.free_access_state`; write it; delete the `runtime_config` key | both users read the same global value, not a per-user one; `authenticated` write denied (`42501`); `ANON` denied; deleting the key clears the mirror to `null` |
| `T-123` | `A` | `metrics_totals` over a completed session (two completed sets, one replayed, one skipped), an abandoned session (one completed set) and a still-active session (one completed set, no load) | a fresh user reads an all-zero row, not `[]`; totals match the hand-computed formula exactly, including that a replay does not double count and abandoned sessions contribute no `active_duration_seconds` |
| `T-124` | `A`, `B` | `metrics_totals` as two different users after only `A` has history | `B` reads `B`'s own zero row, never `A`'s counts |
| `T-125` | `A` | `metrics_weekly_goal` after completing the same program day twice on the same local day | `completed_days_this_week = 1`, not 2; `week_start`/`week_end` match `date_trunc('week', ...)` in `Asia/Riyadh`; `weekly_goal_target` mirrors the profile |
| `T-126` | new user, no profile | `metrics_weekly_goal` | zero rows |
| `T-127` | `A`, `B` | `metrics_program_progress` after completing the same program day twice in two sessions | `completed_days` counts the distinct day once; `program_total_days` matches the release's day count; `B` sees none of `A`'s enrollments |
| `T-128` | `A` | `metrics_current_streak()` with both of `home-start`'s scheduled days completed, `started_on` moved ten days into the past | `streak_days = 2` — the two days trained; the rest days between and after them neither count nor break; `completed_today` false |
| `T-129` | `A` | `metrics_current_streak()` with only the earlier scheduled day completed, the later one missed | `streak_days = 0` — a missed scheduled day breaks the run outright; the earlier completion is unreachable |
| `T-130` | new user; `A` | `metrics_current_streak()` with no profile at all; with a profile and a schedule whose only day is today, not completed | `streak_days = 0` both times; `completed_today = false` for the pending-today case, and nothing is retroactively broken |
| `T-131` | `A` | `metrics_current_streak()` and `finished_local_date` after completing a scheduled day at 23:30 UTC (02:30 the next day in `Asia/Riyadh`) | `finished_local_date` is the Riyadh date, not the UTC date; `streak_days = 2`, agreeing with the Riyadh-dated completion (a UTC stamp would read 1) |
| `T-132` | `ANON` | select every S17 object; call `metrics_current_streak()` | denied (`42501`) on all five |
| `T-133` | `A` | `metrics_current_streak()` after the schedule ended ten idle days ago with both scheduled days completed; then with an enrollment whose first scheduled day is still in the future | `streak_days = 2`, unchanged by the idle days (the original definition read 14 and climbed by one a day); `streak_days = 0` for the future schedule (the original read 1); `as_of_date` a real date in both |
| `T-134` | `A` | `metrics_current_streak()` before and after moving `profiles.timezone` 11 hours east (`Pacific/Kiritimati`) and then 25 hours west (`Pacific/Midway`) | `streak_days` and the stamped `finished_local_date` values are identical in all three reads — the TM-27 mitigation that S17 claimed but never exercised |
| `T-135` | `PG` | rename the `free_access_until` key away; truncate `private.runtime_config`; stage an unparseable value past the trigger; then try to store one through it | the mirror clears on both the rename and the truncate and `private.free_access_active()` agrees; an unparseable stored value reads as no window without raising; the trigger still rejects a malformed write (`22007`) |
| `T-136` | new user; `A` | `metrics_current_streak()` with no profile; then after completing today's scheduled day | a profile-less caller reads `streak_days = 0` with a real, non-null `as_of_date`; completing today sets `completed_today = true` and `streak_days = 1` |
| `T-138` | `A` | `metrics_weekly_goal` for a profile whose timezone is chosen at run time so its local date always differs from the `Asia/Riyadh` default (Kiritimati from 13:00 Riyadh, Midway before 14:00), with one completed day inside that timezone's week and one the day before it; plus the view's own column dependency | `week_start`/`week_end` are that profile timezone's Monday..Sunday and only the day inside it counts; and `pg_depend` records the view's dependency on `public.profiles.timezone`. Closes the gap `T-125` left open (S17R/S17C): `T-125` could not tell "reads the profile timezone" from "uses the server default", and no behavioural assertion can on every day — the whole tz database spans 26 hours, so the local date moves by at most one day and `date_trunc('week', ...)` only crosses a Monday two days in seven. The dependency assertion discriminates on all seven |
| `T-140` | `G` | the `T-080` onboarding writes as a guest; read the published catalog and programmes; enrol, start, log and complete a workout through the RPCs; read `metrics_totals` | every write succeeds; four consents and a completed profile; `metrics_totals.sessions_completed = 1` from `G`'s own history |
| `T-141` | `G`, `H`, `A`, `ANON` | `G` reads `H`'s and `A`'s profiles, consents, sessions and set logs, and writes a profile for `H`; `A` reads the guests' rows; `ANON` reads profiles | zero rows for every cross-user read; `42501` on the forged profile and for `ANON` |
| `T-142` | `G`, `A`, `PG` | `G` selects, inserts, updates and deletes `body_measurements`, including a row it owns; `A` with an explicit `is_anonymous: false` inserts; the catalog of restrictive policies | `G` sees zero rows, the insert fails `42501` although the permissive owner policy allows it, update and delete affect zero rows and the row is untouched; `A` succeeds; the restrictive policies in `public` are exactly the three on `body_measurements` (`ALL` for guests; SB3c's `INSERT` and `UPDATE` consent gate) and the guest predicate reads `select auth.jwt()` |
| `T-143` | `G` → permanent | complete a workout as `G`, then set `is_anonymous = false` on the same `auth.users` row and drop the claim | profile, the four consents, the completed session and the metrics are readable under the same uid with no copy; `body_measurements` becomes writable |
| `T-144` | `G` | read, insert and update `user_entitlement_grants` | zero rows; `42501` on both writes (`T-020` for a guest) |
| `T-145` | `PG` | `private.delete_idle_guests(now() + 31 days)` for a guest with a completed workout and an auth session; then a second run | the guest, its auth sessions and every owned row (profile, consents, goals, enrolment, session, session exercises, set logs) are gone; the second run deletes nothing |
| `T-146` | `PG` | `private.delete_idle_guests(now() + 60 days)` over a permanent user, a guest whose `auth.sessions.refreshed_at` is one day before the clock, a guest with an active workout session started under 24 h before the clock, a guest with an active workout session started over 24 h before the clock, and an idle control guest | the control guest and the over-24-h active guest are deleted; the permanent user, the refreshed guest and the under-24-h active guest stay (SA1b-D01, SA1c) |
| `T-147` | `PG`, `authenticated`, `anon` | the cleanup's privileges, definer flag and argument guards; `cron.job` | neither client role can execute it; it is not `security definer`; a window under 30 days or a batch limit of 0 raises `22023`; job `azm_delete_idle_guests` runs `select private.delete_idle_guests()` at `17 3 * * *` as `postgres` |
| `T-148` | `PG` | `private.delete_idle_guests()` on the real clock over a guest whose account is 90 days old but who completed a workout today, a guest created today and a guest idle for 31 days | only the 31-day guest is deleted; the trained guest keeps its history |
| `T-150` | `PG` | open the founders' window; create a permanent account (insert trigger); replay the grant and the reconciliation; then an account created while no window was configured, followed by the reconciliation twice | exactly one `premium` `promotion` grant `founders-v1:<id>`, effective now, `valid_until = valid_from + 3 months`; replays insert nothing; the backfill grants the missed account once |
| `T-151` | `PG`, `G` | a guest created inside the window; the grant function and the reconciliation; then the guest links an identity (`is_anonymous` → false) | no grant while a guest (`is_anonymous` true); the link trigger grants exactly one at once |
| `T-152` | `PG` | permanent accounts created before the window, after it, and exactly at its end (half-open), each with the reconciliation under its own window | no grant for any of them |
| `T-153` | `PG`, `authenticated`, `anon` | a malformed `founders_grant_months` during a sign-up; the reconciliation before and after fixing it; an inverted window; the triggers, the definer flag and owner, the three functions' privileges; `cron.job` | the sign-up succeeds with no grant; the job raises `22P02`, then repairs the grant; `22023 FOUNDERS_WINDOW_INVALID`; both triggers enabled; the trigger function is `security definer` owned by `postgres`; no client role executes any of the three; job `azm_reconcile_founders_grants` runs every 15 minutes as `postgres` |
| `T-154` | founder `F`, `E` | `F` enrols in and starts a gated release; `F`'s grant then lies in the past and `F` starts again; `E`'s grant was issued four months ago and `E` enrols | enrol and start succeed; an expired founders grant is `PT403 ENTITLEMENT_REQUIRED` on `start_workout` and on new enrolment |
| `T-155` | `A`, `B`, `PG` | `A` enrols in a free release; the program then gets release 2 with a `premium` requirement, release 1 retired (what the reviewed import does with `p_allow_new_release`); `A` starts a workout; `B` enrols in each release | grandfathering: `A` starts on the retired free release with no grant; `B` gets `ENTITLEMENT_REQUIRED` on release 2 and `RELEASE_NOT_AVAILABLE` on release 1 |
| `T-156` | `PG` | insert a requirement on a published free release; delete and update a published release's requirement; insert one on a retired release | `P0001 RELEASE_IMMUTABLE` every time (`T-051` for `program_release_entitlements`) |
| `T-157` | founder `F`, `B`, `G`, `ANON` | `F` reads its effective `premium` grant (the data-access 1.0.6 read), tries to extend and delete it; `B` and a guest read; `ANON` reads | `F` reads one effective grant with its `founders-v1` reference and an end date ≥ 89 days away; `42501` on both writes; `B` and `G` read zero rows; `ANON` gets `42501` |
| `T-158` | `PG`, `A`, `B` | SE1b: the reviewed program import with a `premium` requirement on a free programme: dry run, without `p_allow_new_release`, with it; then a replay (also with it); `A` enrolled before gating starts; `B` enrols in the new release; a programme created gated | dry run writes nothing; `blocked` without the flag; release `n+1` published with the requirement written by the import, release 1 retired with none, the free sibling untouched, events `none>draft`, `draft>published`; replay `skipped` with no third release; `A` starts on the retired release with no grant; `B` gets `ENTITLEMENT_REQUIRED`; a programme created gated has the requirement on release 1 |
| `T-159` | `PG` | SE1b: import payloads whose programme `entitlement` is `"gold"`, an inactive key, a number, and `null` | `CONTENT_REFERENCE_MISSING` for the unknown and the inactive key, `CONTENT_IMPORT_INVALID` for the number, `null` accepted (dry run); no refused payload writes a workout release, a program release or a requirement |
| `T-160` | `PG`, `A` | SE1b: the launch content after catalog 1.2.0 | exactly `fat-loss-circuits`, `dumbbell-strength`, `endurance-builder` and `advanced-conditioning` require `premium` on their published release, the two free programmes require nothing, no programme has two gated releases except a content re-release (`program-import 2.x`, CNT6), which carries a gated release's requirement to release `n+1`, and no gated release is retired except by such a re-release that stays gated; where the free release 1 was retired (development before a reset), an enrolment pinned to it starts with no grant and a new enrolment needs `premium` (reported as 3 `skip` on a database seeded fresh from 1.2.0, SE1b-D04; the grandfathering part is also skipped when release 1 was already gated, as on development since CNT6) |
| `T-161` | `A`, `ANON`, `PG` | FW1: read `free_workout_listings`, insert/update/delete it, read an unlisted row; call the listing import as `A`; as `PG` replay the current listings, dry-run a payload missing one row, import an unknown workout | the launch listings: the twenty launch workouts (the five of the free programmes and CNT1's fifteen area workouts) free as a set, every listing except the six Premium-only workouts free and those six `premium` (content 2.0.0 lists 44 more free workouts, CNT6); `A` reads every listed row and no unlisted one; `42501` on every write and on the import; `ANON` `42501`; replay (the payload carries each listing's topics since CNT6) all `skipped`; the dry run reports the missing row `unlisted` and writes nothing; `CONTENT_REFERENCE_MISSING` |
| `T-162` | `A` | FW1: `start_free_workout` of full-body-a, then `start_workout` of the home-start day scheduling the same release | identical `session_exercises` order, release ids, substitution reasons and `prescription` snapshots; the free row has a null enrolment and day; the response has the `start_workout` shape with null `enrollment_id`/`program_day_id` |
| `T-163` | `A` | FW1: replay a free id; the same id with another release; a free id through `start_workout`; a programme id through `start_free_workout` | `created = false` and the same session; `IDEMPOTENCY_PAYLOAD_MISMATCH` three times (the `start_workout` case is the regression for the `<>`-on-NULL defect) |
| `T-164` | `A`, `PG` | FW1: an unknown release; a draft; a published workout with no listing; retire, then unlist, a listed release and start before and after that instant | `RELEASE_NOT_AVAILABLE` with `not_found`, `not_published` (and the release id), `not_listed`; the starts from before land; the starts after are `not_published`/`not_listed` |
| `T-165` | `A`, `B`, `PG` | FW1: a Premium listing with no grant (also the launch `cardio-circuit`); with a grant; with an expired grant and a start inside its window; with `free_access_until` in the future | `ENTITLEMENT_REQUIRED` with `workout_id` and `entitlement_key = premium`; ok; refused (judged at `now()`); ok |
| `T-166` | `A` | FW1: a free session active, then a programme start; the reverse; `leave_program` while a free session is active | `SESSION_ACTIVE_EXISTS` both ways (naming the other session); the programme is left and the free session stays active |
| `T-167` | `A` | FW1: `p_started_at` 15 days ago or 10 minutes ahead; 51 substitutions; a substitution outside the item's alternatives at index 1; a valid substitution | `TIMESTAMP_OUT_OF_RANGE` twice; `PAYLOAD_TOO_LARGE`; `SUBSTITUTION_INVALID` `index = 1`, `not_a_published_alternative`; the valid one is applied to the free snapshot |
| `T-168` | `A` | FW1: log sets, complete, replay the completion; abandon another free session after 26 h | totals equal `private.session_totals`; `"enrollment": null` both times; `finished_local_date` stamped; `already_completed = true`; no enrolment row created or touched; `SESSION_DURATION_INVALID` |
| `T-169` | new user, `G` | FW1: no consents; a guest with the four consents and no profile | `ONBOARDING_INCOMPLETE` `missing = ["consents"]`; the guest starts |
| `T-170` | `A`, `PG` | FW1: a completed free session for each metric; a scheduled day trained freely; free-only training with 2- and 3-day gaps and today-8/-4/-1; a programme with four rest days inside its span | included in `metrics_totals` and `metrics_weekly_goal`, absent from `metrics_program_progress`, a trained day for the streak; keeps the scheduled day alive (control: 0, then 1); M2: 1, 0 and 2; inside the span 2 |
| `T-171` | `PG`, `A` | FW1: insert a session with only a day, then only an enrolment; inspect `pg_proc` | `23514` from `workout_sessions_plan_ck` twice; exactly seven `security definer` functions in `public`; `start_free_workout` pins `search_path=""` and is executable by `authenticated` only |
| `T-172` | `A`, `B` | FW1: `B` reads `A`'s free session and its snapshot; `B` starts with `A`'s `client_session_id` | zero rows; `B` gets its own new session (the key is per user) |
| `T-173` | `A`, `B`, `ANON` | FB1 (RFC T-170): `A` inserts, reads and updates feedback on their completed session, deletes it, names `user_id`; `B` reads, inserts for and updates `A`'s row; `ANON` reads and writes | `A` succeeds and `user_id` defaults to `A`; delete and the `user_id` column `42501`; `B` sees zero rows, its insert is `FEEDBACK_INVALID` and its update touches nothing; `ANON` `42501` |
| `T-174` | `A`, `PG` | FB1 (RFC T-171): `feel` on an abandoned session, a quit reason on it, both on a completed session, any answer on an active one, another user's or an unknown session, no answer, a moved key; as `PG` a mismatched or changed `user_id` | `FEEDBACK_INVALID` with `field` `feel`, `session_id` or `user_id` as applicable; the quit reason and the completed-session answers are accepted; `23514` for no answer |
| `T-175` | `A` | FB1 (RFC T-172): the merge upsert twice with the same answer, then a changed one | one row, unchanged values on replay, last write wins; `updated_at` moves only on a changed answer |
| `T-176` | `PG`, `G` | FB1 (RFC T-173): delete a session with feedback; delete an account with feedback and an adjustment (`T-071` extended); a guest answers and adjusts, then the idle-guest cleanup runs | every feedback and adjustment row is removed with no orphan |
| `T-177` | `A`, `B`, `ANON` | FB1 (RFC T-174): `A` reads `program_enrollment_adjustments` with `B`'s row present; inserts, updates and deletes it; `ANON` reads it and calls the RPC | only `A`'s row; `42501` on every write and for `ANON` |
| `T-178` | `A`, `B`, `PG` | FB1 (RFC T-175): `adjust_program_difficulty` happy path, replay, payload mismatch (level, enrolment), another user's and an unknown enrolment, levels 3/-3, the current level, a null level, no caller, ten changes in 24 hours, rows older than 24 hours, an unapproved then approved rule outside development, a left enrolment | sequence 1/previous 0/rule 1 then sequence 2/previous 1; `created = false`; `IDEMPOTENCY_PAYLOAD_MISMATCH`; `ENROLLMENT_NOT_FOUND`; `ADJUSTMENT_INVALID` `out_of_range`/`no_change`/`rate_limit`; `INVALID_ARGUMENT`; `AUTH_REQUIRED`; `ADJUSTMENT_UNAVAILABLE` then success; `ENROLLMENT_NOT_ACTIVE`; rule version 1 approved only on development |
| `T-179` | `A`, `B`, `PG` | FB1 (RFC T-176): levels +1 (before the start) and +2 (after it), an offline start replayed now, its replay, a later start, `B` at level 0, a free workout at level 2, a start after the approval is withdrawn outside development | the start uses +1 with base values recorded and the warm-up exempt; sets, rest, tempo, rounds and exercises unchanged; the replay is byte-identical; the later start uses +2; level 0 has no `adjustment` and equals the published prescription with `snapshot_version` 2; the free workout and the unusable rule are not scaled |
| `T-180` | `PG` | FB1 (RFC T-177): `private.adjusted_target` over the 45 vectors of `contracts/backend/prescription-adjustment-vectors.v1.json` (embedded, proven equal by `tests/check-vectors.mjs`) and over every content item at every level | every vector matches; the rule-1 factors equal the fixture; floors, caps, exemptions and `target_max >= target_min` hold for all content |
| `T-181` | `A` | FB1 (RFC T-178): adjustments and adjusted starts | every workout and programme release fingerprint, every item row and `release_events` are unchanged (ADR-0003) |
| `T-182` | `A` | FB1 (RFC T-179): a -1 start, then an undo (`p_source = 'undo'`), then a start | the undo is a new row (level 0, previous -1, sequence 2); the next start is unscaled; the earlier snapshot is byte-identical; nothing is deleted |
| `T-183` | `A` | FB1 (RFC T-180): `metrics_totals`, `metrics_weekly_goal`, `metrics_program_progress`, `metrics_current_streak()` and session statuses before and after feedback rows | identical |
| `T-184` | `PG` | SB2: the foreign-key closure from `auth.users` over `public`/`private`; `delete_my_account`'s `prosecdef`, `proconfig` and ACL | exactly the user-owned tables (twelve at SB2; fourteen since SB3a added `user_consent_changes` and `private.data_export_requests`), every edge `on delete cascade`; `security definer`, `search_path=""`, executable by `authenticated`, not by `anon` or `PUBLIC` |
| `T-185` | `A`, `B` | SB2: permanent user X (a row in every user-owned table) calls `delete_my_account('DELETE_MY_ACCOUNT')`; user Y and fixture A hold rows too | `{"deleted": true}`; X's `auth.users` row and all twelve tables' rows (consents included) are gone; Y's and A's counts are unchanged |
| `T-186` | `G` | SB2: guest G deletes itself; guest H holds rows | G and all its rows are gone; H is unchanged |
| `T-187` | `A` | SB2: tokens `delete_my_account`, `''`, ` DELETE_MY_ACCOUNT`, `DELETE`, an Arabic word and null | each `INVALID_ARGUMENT` (`PT422`, `field: p_confirm`); nothing deleted |
| `T-188` | `anon`, `A` | SB2: `anon` calls it; `authenticated` without a subject calls it; X deletes, then retries with the same claims | `42501`; `AUTH_REQUIRED` with nothing deleted; the retry is `AUTH_REQUIRED`; exactly one `auth.users` row deleted |
| `T-189` | `PG` | SB2 (ADR-0010 §3): buckets, `storage.objects` policies and owners | the only bucket is `exercise-media`; no non-select policy; no object has an owner |
| `T-190` | `A`, `B` | SEC2 (S19-F07): B calls `record_set_logs` with A's client session id (new set and A's `client_set_id`), with B's session and A's `session_exercise_id`, and with an unknown id | `SESSION_NOT_FOUND` with `client_session_id`; `SET_LOG_INVALID`/`session_exercise_id`; `SESSION_NOT_FOUND`; A's sessions and sets unchanged; B's session holds no set |
| `T-191` | `A`, `B` | SEC2: B calls `complete_workout` with A's and an unknown client session id; then B holds a session with the same client id and completes it | `SESSION_NOT_FOUND` twice; only B's session completes; A's stays `active` and unchanged |
| `T-192` | `A`, `B` | SEC2: the same as `T-191` for `abandon_workout` | `SESSION_NOT_FOUND` twice; only B's session is abandoned; A's unchanged |
| `T-193` | `A`, `B` | SEC2: B calls `leave_program` on A's and an unknown enrolment, then on its own | `ENROLLMENT_NOT_FOUND` with `enrollment_id` twice; B's is `abandoned`; A's stays `active` and unchanged |
| `T-194` | `A`, `B` | SEC2: B calls `start_workout` and `adjust_program_difficulty` (+1 and -1) on A's enrolment, and `start_workout` on an unknown one | `ENROLLMENT_NOT_FOUND` each time; A's enrolment, level and sessions unchanged; B holds no session |
| `T-195` | `authenticated` without `sub` | SEC2: `enroll_in_program`, `leave_program`, `start_workout`, `record_set_logs`, `complete_workout`, `abandon_workout`, `start_free_workout`, `metrics_current_streak()` | `AUTH_REQUIRED` (`PT401`) each; nothing written |
| `T-196` | `A`, `B` | SEC2: B inserts a measurement for A, updates and deletes A's, and moves its own row to A | `42501`; 0 rows; 0 rows; `42501`; A's rows unchanged |
| `T-197` | `A`, `B` | SEC2: B inserts equipment and a goal for A, deletes A's equipment and goals, reads them | `42501` twice; 0 rows twice; reads none; A keeps both |
| `T-198` | `A` | SEC2: a draft workout release and a draft programme release on it | `workouts`, `workout_releases`, `workout_release_translations`, `workout_blocks`, `programs`, `program_releases`, `program_translations`, `program_days` show none of the draft rows; published releases stay visible |
| `T-199` | `A`, `PG` | SEC2: counts of the six reference tables and of `exercise_equipment`, `exercise_muscles`, `exercise_alternatives`, `exercise_media`, `media_assets` as A, against the released rows as postgres; plus a draft exercise | A reads every released row of each (more than zero); the draft exercise's muscles, media and asset stay hidden |
| `T-200` | `A`, `B` | SEC2: A completes a session today; both read `metrics_current_streak()` and `metrics_weekly_goal` | A: completed today, streak >= 1, one day this week; B: not completed, streak 0, B's own single row with 0 days |
| `T-201` | `PG` | SEC2: the `security definer` functions in `private` | exactly `founders_membership_on_auth_user()` and `validate_profile()`; both pin `search_path` to empty; neither is executable by `anon` or `authenticated` |
| `T-202` | `A` | SEC2 (S19-F21): substitutions with `reason` `knee`, `back pain`, `USER_CHOICE`, `user_choice_x`, 201 characters, in both start RPCs; a bad entry after a valid one; `user_choice`, missing and blank; the replay of a session stored with free text | `SUBSTITUTION_INVALID` `{index, reason: malformed}` and no session; the bad index reported; all three accepted and stored as `user_choice`; the replay answers `created = false` |
| `T-203` | `A`, `B`, `anon` | SB3a: `user_consent_changes` privileges; X and Y each withdraw | RLS on; `authenticated` select only, no insert/update/delete; `anon` nothing; `private.data_export_requests` has no client grant; X reads its own row only and cannot insert, update or delete one |
| `T-204` | `PG` | SB3a (RFC `T-191`): export completeness, structural | the FK closure from `auth.users` is the fourteen tables of `T-184`; every one of them is named in `export_my_data`'s body (a new user-owned table it does not read fails here); the body names `auth.users` and `auth.identities` and never `source_reference`, `encrypted_password` or `raw_app_meta_data` |
| `T-205` | `A`, `B` | SB3a (RFC `T-192`): X and Y each own a row in every user-owned table; X exports | X's export carries every id of X's rows and none of Y's; no grant source reference, password hash or app metadata appears |
| `T-206` | `A`, guest, `anon` | SB3a (RFC `T-193`): export shape | the data-export.v1 sections; format and version; UTC; nested set logs, feedback and adjustments; canonical units; no catalog instructions; a guest exports an anonymous account with no body data; `anon` `42501`; no subject `AUTH_REQUIRED`; null id `INVALID_ARGUMENT` |
| `T-207` | `A`, `B` | SB3a (RFC `T-194`): X withdraws the health notice | one `withdrawn` row; training and body records destroyed with their counts; account, profile, consents, goals, equipment and grants kept; `enroll_in_program`, `start_workout` and `start_free_workout` answer `ONBOARDING_INCOMPLETE ["consents"]`; metrics empty; profile edits still work; Y untouched |
| `T-208` | `A` | SB3a (RFC `T-195`): `change_consent` negatives | `terms`/`privacy`/`age_eligibility` `not_withdrawable`; wrong or missing token `INVALID_ARGUMENT p_confirm`; null arguments; replay `created false`; same id another change `IDEMPOTENCY_PAYLOAD_MISMATCH`; twice `not_in_force`; no subject `AUTH_REQUIRED`; the 21st change in 24 h `RATE_LIMITED` with `retry_after_seconds` |
| `T-209` | `A` | SB3a (RFC `T-196`): renewal | in force → `created false`, no write; withdrawn → `renewed` row, work starts again; after a version change a superseded-only grant is never in force and renewal inserts the current version in the profile locale |
| `T-210` | `A`, `B`, `anon` | SB3a (RFC `T-197`): `delete_training_history` | wrong/null token deletes nothing; counts include an active session; retry zero counts; a replay against the destroyed session `SESSION_NOT_FOUND`; everything else kept; consents stay in force; Y untouched; `anon` `42501`; no subject `AUTH_REQUIRED` |
| `T-211` | `A`, `B` | SB3a (RFC `T-198`): export rate limit | three exports succeed, the fourth `RATE_LIMITED`; a replayed id is free and writes nothing; the limit is per user; rows older than 24 h are purged by the call and by `purge_export_requests()`; the job `azm_purge_export_requests` calls it |
| `T-212` | `A`, guest | SB3a (RFC `T-199`): cascades | deleting a consent row removes its changes; `delete_my_account` removes changes and export requests; `delete_idle_guests()` removes a guest's; no orphan |
| `T-213` | `PG` | SB3a (RFC `T-200`): the three RPCs' hardening | `security definer` owned by `postgres`, `search_path=""`, `authenticated` only; twelve definer RPCs in `public` (P-005); the new private helpers are not executable by a client role |
| `T-214` | `PG` | SB3a (RV1-F09): the listing import with an entry missing `sort_order` (dry run and real run) or with `"sort_order": null` | `CONTENT_IMPORT_INVALID: malformed listing entries` in both runs (not `23502`); nothing written |
| `T-215` | `A`, `B`, `PG` | SB3c (SB3a-F01): the paged export of a user with 205 sessions and a row in every user-owned table | a call with every section carries the 1.0.0 keys plus `page`; pages of 100, 100 and 5 sessions with the cursor on the last session of a full page and `null` at the end; a sessions-only and a subset call return only those sections; the assembled export equals the one-call export section by section (apart from `generated_at`), each session once, every one of A's ids and none of B's; the whole export uses one slot |
| `T-216` | `A`, `B`, `PG` | SB3c: paged-export refusals | empty, unknown or null section, a cursor without `workout_sessions`, on the one-call form, B's session or a missing one: `INVALID_ARGUMENT` (`p_sections` / `p_after_session_id`), no slot; a page above a lowered byte limit is `PAYLOAD_TOO_LARGE` with no slot while a small section still fits; a fourth new export is `RATE_LIMITED` while further calls of an export in the window are answered |
| `T-217` | `A`, `PG` | SB3c (SB3a-F02, RFC-0005 Q-1): `body_measurements` writes need an in-force `health_notice` | in force: insert and update succeed; after a withdrawal: insert and update fail `42501`, select and delete still work; after a renewal: insert succeeds; a user with no `health_notice` grant fails `42501`; the two policies are restrictive `INSERT`/`UPDATE` for `authenticated` and read `select auth.uid()` |
| `T-218` | `A` | BEP1 (RFC-0007 §G): upsert today's weight with `on conflict (user_id, local_date)` | one row; `local_date` is today in A's profile timezone |
| `T-219` | `A` | a height the same day, naming only `height_m` | still one row, the same id; weight kept, height set |
| `T-220` | `A` | identical replay of the weight upsert | one row, same id and values (idempotent) |
| `T-221` | `A`, `L` (`Europe/London`) | `measured_at` 22:30 UTC; then move `measured_at` | Riyadh: next local date; London: same date; a moved `measured_at` recomputes the day |
| `T-222` | `A` | send `local_date` in an insert and in an update | `42501` both; the column is selectable and in neither write grant |
| `T-223` | `G` | insert, select (an own row written by `PG`), update | insert `42501`; zero rows read; zero rows updated |
| `T-224` | `A`, `PG` | withdraw the health notice; insert and conflict update; renew | the withdrawal reports the destroyed row; both writes `42501`; after renewal the upsert merges into the day |
| `T-225` | `A`, `B` | B reads, updates, deletes A's rows; inserts with `user_id = A` | zero rows each; insert `42501`; A's row unchanged |
| `T-226` | `A` | `measured_at` 11 minutes ahead and before 2000; 9 minutes ahead; both measurements patched to null; delete after a withdrawal | `INVALID_ARGUMENT` `measured_at` twice; accepted; `23514`; the delete succeeds |
| `T-227` | `A`, `B` | `export_my_data`; `delete_training_history` | A's two rows with `local_date`, none of B's; the reset reports 2 and deletes them; B's row stays |
| `T-228` | `PG` | the M1 duplicate guard on unique days, then with two same-day rows (unique index dropped inside the test) | passes; then raises and deletes nothing |
| `T-229` | new user | `metrics_best_streak()` with no history | one row `0, null, 0, today` |
| `T-230` | new user | a programme scheduling offsets 0,1,3..6,8..10 from ten days ago: five trained, a scheduled miss, three trained to today; then the miss trained | best 5 (ended the day before the miss), current 3 = `metrics_current_streak()`; then one run of nine (rest days neither count nor break) |
| `T-231` | new user | free-only vectors: three idle days, two idle days, a tie, a broken current run, a first workout today | best/ended/current as hand-computed; current equals `metrics_current_streak()` for every vector |
| `T-232` | `authenticated` without `sub`, `ANON`, `A`, `B` | call `metrics_best_streak()`; add B's seven-day run | `AUTH_REQUIRED`; `42501`; A's result unchanged; B reads best 7 |
| `T-233` | new user | `metrics_weekly_goal` with the default, each `week_starts_on` 1..7, and 6 with sessions on Saturday and the Friday before | the default equals the S17 Monday week; the week starts on the chosen weekday and holds today; Saturday counts, the Friday before does not; columns and order unchanged |
| `T-234` | `A`, `B` | `week_starts_on` 0, 8, 6; B updates A's value | `23514`, `23514`, accepted; zero rows |
| `T-235` | `A`, `ANON` | read and filter `area`; update it; insert a listing with an area; `anon` read | read and filter work; `42501` on writes and for `anon`; the enum holds the five values |
| `T-236` | `PG` | the listing import with each area, explicit and absent null, `"glutes"`, a number, an area-only change (dry run, real run, replay) | accepted; `CONTENT_IMPORT_INVALID` twice; the dry run reports one `updated` and writes nothing; the real run updates one row; the replay skips every row |
| `T-237` | `PG` | invariants | `metrics_best_streak` executable by `authenticated`, not `anon`, invoker with an empty `search_path`; the two new private functions invoker and revoked; 41 public tables; twelve `security definer` functions; fourteen user-owned tables |
| `T-238` | `A`, `ANON` | CW1a: read `custom_library_entries`; an unlisted row; insert/update/delete | the library payload's count of listed rows (`tests.expected_library_entries()` since CNT3b; 29 for library 1.0.0, no `kettlebell-swing`); unlisted hidden; writes `42501`; `ANON` `42501` |
| `T-239` | `A`, `B`, `ANON` | own definitions and items; B reads A's; direct insert/update of either table, item delete | A sees its own; B zero rows; writes `42501`; `ANON` denied |
| `T-240` | `A`, `B` | A deletes its definition twice; B deletes A's | 1 then 0 rows, items gone by the cascade; B 0 rows, A's other row intact |
| `T-241` | `A` | `save_custom_workout` create; the same call again; same id with other content and base null | revision 1, trimmed name, ordered items; `replayed: true`; `IDEMPOTENCY_PAYLOAD_MISMATCH` with `existing_id` |
| `T-242` | `A`, `B` | update on base 1 (reorder, change, remove); retry; stale base; base for a missing id; B with A's id (base null and 2) | revision 2, items replaced; replay; `CUSTOM_WORKOUT_CONFLICT` (`current_revision`); `CUSTOM_WORKOUT_NOT_FOUND`; `IDEMPOTENCY_PAYLOAD_MISMATCH` with `{}` twice, A's row unchanged |
| `T-243` | `A`, no subject, `ANON` | name empty/blank/51/control character; 50 Arabic characters; rest 181/-1; empty and non-array items; 31 items; a null name; nine malformed items; `kettlebell-swing`; an unlisted exercise | `INVALID_ARGUMENT` with `field`/`index`; accepted; `PAYLOAD_TOO_LARGE` first; `CUSTOM_EXERCISE_UNAVAILABLE` `not_in_library` with `index`; nothing written; `AUTH_REQUIRED`; `42501` |
| `T-244` | `A` | the 50th and 51st create; an update at 50; a create after a delete; the advisory lock before the count | ok; `CUSTOM_WORKOUT_LIMIT_REACHED` (`limit: 50`); ok; ok; the lock precedes the count (the live run proves two parallel creates at 49 give one success) |
| `T-245` | new users | `start_custom_workout` for the three shared vectors | snapshot rows equal `custom-snapshot-vectors.v1.json`; every row runs the sent release unsubstituted; session active with enrolment/day/release null, the definition id and title; response keys |
| `T-246` | `A` | replay same items, another title/definition, other items; a custom id through `start_free_workout` and `start_workout`; a completed custom replay; free and programme ids through `start_custom_workout` | `created: false`; `created: false`; `IDEMPOTENCY_PAYLOAD_MISMATCH` five times (the `start_free_workout` case failed on the `<>` body); `completed` answered |
| `T-247` | `A`, `B`, `PG` | a draft release; an unknown id; a library-less release; retire and unlist before/after `p_started_at`; a missing definition; B's definition id | `not_published`, `not_found`, `not_in_library`; the "after" cases land; `custom_workout_id` null in the last two, no error |
| `T-248` | new user, `A`, `G` | no consents; health notice withdrawn (and a save still allowed); a guest; free/custom/programme active both ways; window ±; blank title; rest; 31 items; distance; null; no subject | `ONBOARDING_INCOMPLETE` (`["consents"]`) twice; save ok; the guest starts; `SESSION_ACTIVE_EXISTS`; `TIMESTAMP_OUT_OF_RANGE`; `INVALID_ARGUMENT`s; `PAYLOAD_TOO_LARGE`; `AUTH_REQUIRED` |
| `T-249` | `A` | log two sets, complete, replay completion; abandon another custom session | totals 2 sets / 10 reps / 30 s, `"enrollment": null`, local date stamped; `already_completed`; abandoned without a local date |
| `T-250` | `A`, new users | metrics with a completed and an abandoned custom session; M2 vectors (custom-only) | totals, weekly goal, current and best streak count it; program progress has no row; two idle days keep (2), three break (1) |
| `T-251` | `PG`, `A` | a release and a title; a custom session with an enrolment; neither; a null item without `origin`; an item with `origin: custom`; delete the definition of a completed session | `23514` five times; the session keeps title, status and snapshot, `custom_workout_id` null |
| `T-252` | `A`, `B` | `export_my_data` one-call and paged `[custom_workouts, workout_sessions]` | the definition with items, keys and Arabic names; the custom session with `workout_key` null and the title; nothing of B; paged sections in contract order |
| `T-253` | `A`, `G` | `delete_training_history`; health-notice withdrawal; `delete_my_account`; the idle-guest cleanup | custom sessions destroyed and definitions kept (twice); definitions gone with the account; the guest and its definitions removed |
| `T-254` | `PG` | invariants | 44 public tables; RLS and exactly four policies on the three tables; both RPCs definer, owned by `postgres`, `search_path=""`, `authenticated` only; fourteen definer RPCs; the new private functions revoked; sixteen user-owned tables; `custom_workout_items_workout_fk` cascade, `workout_sessions_custom_fk` set null; no client insert/update, delete on `custom_workouts` only |
| `T-255` | `PG` | `import_custom_library` with the v1 payload contract (since CNT6 the test first brings the live v2 library to its v1 normal form with that payload, rolled back per test): replay dry run; create (dry, real); a changed default, a rank swap, a missing entry; restore; unknown slug; no published release; target out of range; duplicate rank; unknown kind; no entries array | every entry `skipped` (the seed's library count, `tests.expected_library_entries()`; 29 for content 1.x); dry run writes nothing; created 1; updated 3 / unlisted 1 (rank cleared); updated 4 / unlisted 1; `CONTENT_REFERENCE_MISSING` twice; `CONTENT_IMPORT_INVALID` four times |
| `T-256` | `PG` | CNT3b M2: `workout_area`, `media_role`; a listing import with `glute` and with `forearms` (dry run) | seven area values, `poster` appended; `glute` accepted (`updated=1`); `forearms` `CONTENT_IMPORT_INVALID` |
| `T-257` | `PG` | M3: `exercise_area`; `library_area` not null and backfilled; the default checks; the partial index | the data-access 1.6.0 derivation on every row that no format-v2 import placed (since CNT6 the v2 import stores the shard's coach-chosen area, RFC-0009 Q-3); both defaults null, reps 101, duration 4, a kind naming a null default: `23514`; a second default accepted |
| `T-258` | `PG` | M3: the live library replayed as a v2 payload (seed 040 is v2 since CNT6; the v1 shape is `T-255`'s); a v2 payload (an area and a second default), dry run, real, replay | the replay `skipped`; v2 dry run reports the changed entries against the stored values and writes nothing; real run writes area and both defaults; replay `skipped` |
| `T-259` | `PG`, `A` | M3 import refusals; `A` reads and updates the area | unknown area, missing named default, reps 0, duration 601, `default_target` mismatch: `CONTENT_IMPORT_INVALID`; `A` reads; update `42501` |
| `T-260` | `PG`, `A`, `ANON` | M4: topics of a listed and an unlisted listing; an unknown topic; writes | `A` sees the listed listing's topics only; `22P02`; insert `42501`; `ANON` `42501` |
| `T-261` | `PG` | M4: listing import with topics: replay, dry run, real, replay, change, duplicate, `quick`, a non-array | `skipped`; dry run writes nothing; written; `skipped`; removed topics deleted; three `CONTENT_IMPORT_INVALID` |
| `T-262` | `PG`, `A`, `ANON` | M5: `program_listings` listed and unlisted; writes | `A` reads three listed rows in order; update/insert `42501`; `ANON` `42501` |
| `T-263` | `PG` | M5 import: dry run, real, replay, a position swap and a missing programme | four planned, nothing written; four created; `skipped`; two `updated`, one `unlisted` (kept) |
| `T-264` | `PG` | M5 import refusals | level ≠ difficulty; unknown programme (`CONTENT_REFERENCE_MISSING`); duplicate family level; duplicate position; map style; family key; focus |
| `T-265` | `PG` | M5 constraints | `(family_key, level)` `23P01` (an exclusion constraint since PI1a) and unique `sort_order` `23505`; `sort_order` 0 and an unknown map style `23514` |
| `T-266` | `PG` | M6 constraints | two top-level sections at one position `23505` (nulls not distinct); another surface accepted; key slug, one target per item, title length `23514` |
| `T-267` | `PG`, `A`, `ANON` | M6 RLS: listed and unlisted sections, their items and translations; writes | listed only; delete/update `42501`; `ANON` `42501` |
| `T-343` | `PG` | CNT7 import report text (PI1a-F04) | the dry-run `detail` of an unmarked row names no marker (`full-body-challenge/beginner full_body week_grid #1`); a marked row ends with ` personal beginner/core`; no row carries an empty `personal /`; nothing written |
| `T-344` | `PG` | CNT8 `hold` column and backfill | boolean not null default false; published holds equal seed 010's hold entries (84); named holds, stretches and repetitions (ex-1051 false); the release fingerprint carries it; a published release's `hold` update `RELEASE_IMMUTABLE` |
| `T-345` | `PG` | CNT8 import and fingerprint | `hold: true` stored, an absent `hold` stored false; replay `skipped` (absent equals false); a changed `hold` `CONTENT_IMPORT_BLOCKED`; a non-boolean `CONTENT_IMPORT_INVALID`; `allow_new_release` gives release 2 with the new flag, the retired release keeps its own |
| `T-346` | `A`, `ANON` | CNT8 read | `A` reads `hold` on every published release (84 true) and plank `true`; `A` update `42501`; `ANON` `42501` |
| `T-347` | `PG` | MED1 `restart_program` (RFC-0011 §F.6 case 1) | the old enrolment `abandoned`, a new `active` one in the same programme, `started_on` the local today, the link and client id set; the answer is `enrollment_json` plus the link, the release and `release_changed: false` |
| `T-348` | `PG` | case 2 | sessions, snapshot rows, set logs, feedback and adjustments survive; `metrics_current_streak` and `metrics_weekly_goal` unchanged; the new enrolment has no adjustment |
| `T-349` | `PG` | case 3 | a replay answers the same enrolment with `created: false` and adds no row |
| `T-350` | `PG` | case 4 | the same client id with another enrolment, or a plain enrolment's client id: `IDEMPOTENCY_PAYLOAD_MISMATCH` (`existing_id`) |
| `T-351` | `A`, `B` | case 5 | X restarting Y's enrolment: `ENROLLMENT_NOT_FOUND`; Y's row unchanged, no row added |
| `T-352` | `PG` | case 6 | an abandoned enrolment: `ENROLLMENT_NOT_ACTIVE` (`enrollment_id`, `status`) |
| `T-353` | `PG` | case 7 | a completed enrolment with another active one: `ENROLLMENT_ACTIVE_EXISTS` naming it; without one: restarted, the old stays `completed` |
| `T-354` | `PG` | case 8 | an active session in it: `SESSION_ACTIVE_EXISTS`; the enrolment and the workout stay active |
| `T-355` | `PG` | case 9 | a re-released programme: the new published release, `release_changed: true`; the old row keeps release 1 |
| `T-356` | `PG` | case 10 | no published release: `RELEASE_NOT_AVAILABLE` |
| `T-357` | `PG` | case 11 | a consent not in force: `ONBOARDING_INCOMPLETE` `["consents"]` |
| `T-358` | `ANON`, `A`, `PG` | case 12 | `ANON` `42501`; no subject `AUTH_REQUIRED`; null arguments `INVALID_ARGUMENT`; definer, owner `postgres`, empty `search_path`; the helper not executable; the link readable, not writable; no self link `23514` (P-005 = 17 in `100_privileges.sql`) |
| `T-359` | `PG` | case 13 | deleting the replaced row sets the link null; `reset_progress` and `delete_training_history` succeed with a link present |
| `T-360` | `PG` | case 14 | day 2 of the new enrolment `PROGRAM_DAY_LOCKED` though day 1 was done in the old one; day 1 starts |
| `T-361` | `PG` | MED1 `content_media_slots` constraints | no subject or two subjects `23514`; `approved_at` required; one slot per subject, role and variant `23505`; another variant binds; a bound asset cannot be deleted |
| `T-362` | `PG` | MED1 slot check and path rule | placeholder (wrong licence), another workout's, role's, variant's or kind's path, an exercise path and a video asset: `MEDIA_SLOT_INVALID`; a proprietary asset without rights cannot exist; non-webp and malformed versions `23514`; own path and a programme's family key bind |
| `T-363` | `A`, `ANON` | MED1 slot RLS | `A` reads the slots of a listed workout, a workout of a published programme, a listed programme and a listed section only; unlisting hides them; no insert or delete; `ANON` `42501` |
| `T-364` | `A`, `ANON` | MED1 assets and Storage | `A` reads the asset and the Storage object of a visible slot only (hidden-bound and unbound stay unreadable); `ANON` nothing; one `media_assets` select policy; the Storage slotted policy widened, not added |
| `T-365` | `PG` | MED1 import | the empty payload binds nothing; dry run four planned, nothing written; four bound with one family hero shared by two levels (three assets); replay `skipped`; re-approval and `v02` `updated`, absent slots `unbound`, the asset row kept |
| `T-366` | `PG`, `A` | MED1 import refusals | no `content` array, two subjects, no rights, a video, an exercise role, no approval date, a duplicate, an unknown or draft-only workout, an unknown section, a path naming another subject; `A` cannot run it; the trigger function not executable |
| `T-367` | `PG` | DR13 day list with a short last week | a `day_list` programme's release 2 over weeks 6/6/6/6/2 with `sessions_per_week` 5: the schedule precondition `ok`, dry run plans it and writes nothing, the import publishes it (26 days, last ordinal 30), release 1 retired, replay `skipped`; equal weeks and 6/6/6/6/3 still pass |
| `T-368` | `PG` | DR13 schedule refusals | a `week_grid` programme with 7/7/7/5 (real and dry run), the 30-day shape under a grid listing or with no listing, a day list with `sessions_per_week` 6 or 4, an empty last week, a day beyond `duration_weeks`, two days on one position: `CONTENT_IMPORT_INVALID`; nothing written |
| `T-369` | `PG` | DR13 style from the listing | an unlisted `day_list` row still makes a day list; after the listing becomes `week_grid` the replay of the short-week release is refused and names it, writing nothing |
| `T-268` | `PG` | M6 import: dry run, real, parent link, item order, replay | three planned, nothing written; created; child under its tabs parent; payload order; `skipped` |
| `T-269` | `PG` | M6 import: a changed section and absent sections; re-import | `updated=1 unlisted=2`; items and title replaced; unlisted rows kept; re-listed `updated=3` |
| `T-270` | `PG` | M6 import refusals | a child without its tabs parent; an unlisted programme; an unknown workout; an unknown area; two targets; a missing locale; a duplicate key |
| `T-271` | `PG`, `A` | M7 media keys | `ex-0001..ex-0030` from the ids; immutable (`MEDIA_KEY_IMMUTABLE`); a random id without a key `MEDIA_KEY_REQUIRED`; a pattern id derives; unique `23505`; format `23514`; `A` reads |
| `T-272` | `PG` | M7 slot rules | a placeholder, another exercise's path, a video role on an image: `MEDIA_SLOT_INVALID`; no approval `23502`; a video without a poster `MEDIA_POSTER_MISSING` at commit; a poster and video pair accepted; the widened path check |
| `T-273` | `PG`, `A`, `ANON` | M7 visibility: slots and assets of a published, a draft-only and no exercise; Storage objects | only the published exercise's slot, asset and file; bind `42501`; `ANON` `42501` |
| `T-274` | `PG` | M7 `import_media_slots`: dry run, real, replay, re-approval, unbind; refusals | nothing written; two bound with proprietary assets; `skipped`; `updated=1 unbound=1`, asset kept; no poster, wrong path, no rights, no approval, no published release refused |
| `T-275` | `PG` | M8 (DOC7-F01): an exercise re-released; the programme import without and with the flag | `skipped` before; `blocked` without the flag; with it the workout and its programme re-released, an unrelated workout `skipped`; the new release points at exercise release 2; replay `skipped` |
| `T-276` | `PG` | M8 invariants on the seeded catalog | no published workout on a retired exercise release; every fingerprint carries the release number; the payload shape is `stable` |
| `T-277` | `PG`, `A` | M9 `search_text` | normalisation vectors; every row equals the function; no empty value; the import writes it with aliases; published rows immutable (`RELEASE_IMMUTABLE`); `A` filters with a normalised query |
| `T-278`..`T-286` | `PG`, `A`, `ANON` | CNT3a, RFC-0001 as amended (`2300_content_schema_v2.sql`) | the closed sets and codes; the 1.1.0 backfill (`T-279`, and `T-284`'s canonical-tags check, scoped since CNT6 to the `content-import 1.1.0` releases, retired on development after the v2 re-release); RLS of joint loads and relations (`T-280` counts the relations of every non-draft release, since retired releases stay readable for pinned enrolments, S14-D06); guards; the v2 exercise import and its refusals; v1 normalisation; item `per_side`/`target_rpe`; snapshot version 3 (see the CNT3a handoff) |
| `T-287`..`T-294` | `A`, `B`, `ANON` | BEP2 partial sessions (`2500_progress_rules.sql`; RFC-0010 §K `T-278`..`T-285` + 9) | one completed set → `partial` with the Riyadh day, active seconds and progress; skipped only or no set → `abandoned`; replays keep the stored verdict; a partial session refuses `complete_workout` and new sets; the legacy call stores floor(elapsed); active seconds bounded; another user's id `SESSION_NOT_FOUND`, no subject `AUTH_REQUIRED`, `ANON` `42501` |
| `T-295`..`T-304` | `A`, `B`, `ANON` | BEP2 `resume_workout` (RFC `T-286`..`T-295` + 9) | the snapshot copied, no set log; offset = done + 1 (leading logs only; capped, BEP2-D04); replay and `IDEMPOTENCY_PAYLOAD_MISMATCH`; `already_resumed` (and the unique index, the pair check); `not_partial`; another user's source `SESSION_NOT_FOUND`; `enrollment_not_active`; `SESSION_ACTIVE_EXISTS` and the window; a withdrawn notice `ONBOARDING_INCOMPLETE`; a completed resumption satisfies the day, unlocks the next and completes the enrolment; a deleted custom definition still resumes; chain progress |
| `T-305`..`T-314` | `A` | BEP2 streak rule M3 and the weekly goal (RFC `T-296`..`T-305` + 9) | empty; today only; yesterday only; one missed day breaks; a programme rest day breaks; one count per day; partial counts; abandoned does not; best ≥ current and equal on the current run, invoker bodies with no private reference or calendar series; partial days in the weekly goal, the fallback 4, `sessions_partial` appended |
| `T-315`..`T-320` | `A` | BEP2 sequential unlock (RFC `T-306`..`T-311` + 9) | day 1 startable; day 2 `PROGRAM_DAY_LOCKED` naming day 1 until day 1 is completed; a partial day 1 keeps the lock; a done day repeatable; two days on one calendar day complete the enrolment; a replay of a held session answers before the lock |
| `T-321`..`T-328` | `A`, `B`, `ANON` | BEP2 `reset_progress` (RFC `T-312`..`T-319` + 9) | every origin's sessions and the enrolment with feedback, adjustments and set logs deleted; body measurements, goals, custom workouts, consents and profile kept; wrong token or null request id refused, nothing deleted; a retry uses the first cutoff and keeps a later workout; per user; `ANON` `42501`, no subject or a missing user `AUTH_REQUIRED`; old request rows purged; the active session deleted and its replay `SESSION_NOT_FOUND`; hardening |
| `T-329`..`T-336` | `A`, `B`, guest, `ANON` | BEP2 `body_goals` (RFC `T-320`..`T-327` + 9) | the owner's upsert with the notice and the trigger-stamped `updated_at`; a guest refused on every command; without the notice insert/update `42501`, delete allowed; another user invisible and unwritable; 20–300; withdrawal and `delete_training_history` destroy it; reset keeps it and account deletion cascades it; the export section, `p_sections`, and partial sessions with resume columns in the export |
| `T-337` | `A` | BEP2 (D-057, DOC8-F02) | `complete_workout` on a session with no set or skipped sets only is `SESSION_EMPTY` and leaves it active; `abandon_workout` then answers `abandoned`; one completed set completes |
| `T-338` | `PG` | PI1a markers: schema | `personal_level` `fitness_level`, `personal_focus` `workout_focus`, both nullable; `unique (personal_level, personal_focus)` deferrable; the M5 family key is `exclude (family_key =, level =) where (personal_level is null)`, deferrable |
| `T-339` | `PG` | PI1a markers: constraints | one marker alone `23514` (both directions); two templates share a family level; a shared pair `23505`; one unmarked row beside them allowed; two unmarked in one family level `23P01` |
| `T-340` | `PG` | PI1a import of marked entries | four templates in one family level and a challenge: dry run plans five, writes nothing; five created with the markers; replay `skipped`; a pair swap (deferred key) and a marker removal are `updated` |
| `T-341` | `PG` | PI1a import refusals | a lone level marker, a null level beside a focus, an unknown focus, an unknown level `malformed`; a shared pair and an unmarked shared family level `duplicate`; nothing written |
| `T-342` | `PG`, `A`, `ANON` | PI1a reads | `A` reads every listed row; the catalog read (`personal_level is null`) and the search read exclude templates; the lookup finds one; an absent pair and an unlisted template find none; update `42501`; `ANON` `42501` |
| `T-137` | `A` | `metrics_current_streak()` after abandoning a programme mid-way (one of its days trained, one missed while still enrolled, one scheduled after leaving) and following a second programme on time | the run breaks on the day missed while enrolled, not on the abandoned programme's later scheduled day: `streak_days = 2` of three completed sessions (S17-D09); since BEP2 (rule M3) `0` and best 1 — schedules no longer enter the rule (BEP2-D13) |

## Advisor and lint expectations

After the chain applies to the development project, the Supabase Security Advisor must show none of: `0002` auth users exposed, `0010` security definer views, `0011` mutable function `search_path`, `0013` RLS disabled in public, `0015` RLS enabled without policy on an exposed table, `0028`/`0029` `security definer` function executable by `anon`/`authenticated` other than the nine RPCs (S19 correction; which are intentionally executable by `authenticated` only and documented here; FW1 added `start_free_workout`, the expected seventh `0029`; FB1 added `adjust_program_difficulty`, the eighth; SB2 added `delete_my_account`, the ninth). Since FB1 the `0008` INFO also lists `private.prescription_adjustment_rules` (RLS enabled without a policy, `postgres` only, like `runtime_config` and `release_events`), and the `0012` WARN lists every authenticated-readable table while anonymous sign-ins are enabled, including `session_feedback` and `program_enrollment_adjustments` (ADR-0008 accepts guests on them). On the development project, `supabase db lint --linked` must be clean and the `runtests()` run over the `tests` schema must pass every `P-` and `T-` test (ADR-0006: no Docker, no `supabase test db`).

## S12 client confirmation of the catalog read path

S12 exercised the whole catalog read surface over PostgREST as a real `authenticated` user (one
synthetic account on the development project, publishable key only, deleted afterwards), which is
the first time these grants and policies were used the way the app uses them rather than through
SQL as `postgres`. Nothing here changes the matrix; it records what was confirmed.

| Objects | What was exercised | Result |
|---|---|---|
| `exercise_releases`, `exercises`, `exercise_translations`, `exercise_muscles`, `exercise_equipment`, `exercise_media`, `media_assets` | the catalog list with every embed, paged 0-19 then 20-29, in `ar` and `en`, and the detail read by id | `200`/`206` throughout; the table grants and the `status <> 'draft'` policies are sufficient for the client, and the `EXPLAIN` plan under `set local role authenticated` shows the policy predicate applied |
| `exercise_translations.instruction_steps`, `.coaching_cues` | newly published by `data-access.v1.md` 1.0.3 | readable: the S06 grant is table-level, so no grant change was needed. Confirmed rather than assumed |
| `exercise_alternatives` | the detail read's alternatives embed | readable under the existing policy |
| `muscle_groups`, `muscle_group_translations`, `equipment`, `equipment_translations` | the catalog filter option lists (a new consumer of an existing S06 grant) | readable, both locales, `is_active` and `sort_order` honoured |
| `media_assets` on development | the `storage_provider` rule | 30 of 30 assets are `bundled_placeholder` with a null `object_path`, so the client never requested a signed URL and the `exercise-media` bucket was never touched. The Storage half of the rule stays unexercised on development by design (S11) and is proven by `T-099` instead |

## S14 confirmation of the runtime read and write path

S14 exercised the program, workout and runtime surface over PostgREST as a real `authenticated`
user (one synthetic account created by SQL on the development project, publishable key only, deleted
afterwards with the cascade verified: enrollments, sessions, session exercises, set logs, profile,
goals, consents, auth sessions and refresh tokens all at zero). Nothing here changes the matrix.

| Objects | What was exercised | Result |
|---|---|---|
| `program_releases`, `programs`, `goals`, `program_translations`, `program_days` | the program catalog list paged with `count=exact`, ordered `difficulty.asc,id.asc`, days ordered `(week_number, day_number)`; the goal filter via `!inner`; the detail by id | `200`/`206` with the expected `Content-Range`; six published programs and all 53 days readable; the table grants and `status <> 'draft'` policies are sufficient |
| `workout_releases`, `workout_release_translations`, `workout_blocks`, `workout_items`, `exercise_releases`, `exercises`, `exercise_translations`, `exercise_media`, `media_assets` | the workout detail with nested ordered blocks and items and the exercise embed with its foreign-key hint | `200`; the unhinted `exercises` embed answers `300 PGRST201` as in S12 |
| `program_enrollments`, `workout_sessions`, `session_exercises`, `set_logs` | the active-enrollment schedule read (both filter spellings), the resume read, the history read with `count=exact` and the hinted `session_exercises` embed; a direct insert into `workout_sessions` as the user | own rows only; `403 42501` on the direct insert; the unhinted `session_exercises` embed answers `300 PGRST201` |
| the six RPCs | every call through `/rest/v1/rpc/` with the documented success and error cases (idempotent replays, `ENROLLMENT_ACTIVE_EXISTS`, `SESSION_ACTIVE_EXISTS`, `SET_SLOT_CONFLICT`, `SET_LOG_INVALID`, `SESSION_NOT_ACTIVE`, `SESSION_NOT_FOUND`, `RELEASE_NOT_AVAILABLE`, `INVALID_ARGUMENT`); an anon call | `200` with the contracted JSON; `PT409`/`PT404`/`PT422` as `409`/`404`/`422`; anon `401 42501` |

## S17 confirmation of the metrics read models and the G-07 free-access path

S17 exercised all five new objects over PostgREST as a real `authenticated` user (one synthetic
account created by SQL on the development project, publishable key only, signed in through
`/auth/v1/token?grant_type=password` for a real JWT, onboarded with the minimum consents/goal/profile,
deleted afterward with the cascade verified: `auth.users`, `profiles`, `user_consents`, `user_goals`
all at zero). Nothing here changes the matrix; it records what was confirmed live, beyond the pgTAP
suite.

| Objects | What was exercised | Result |
|---|---|---|
| `free_access_state` | `GET /rest/v1/free_access_state` with `private.runtime_config.free_access_until` set one day in the future | `200` with the singleton row reflecting the trigger-synced value |
| `metrics_totals`, `metrics_weekly_goal`, `metrics_program_progress` | `GET` on each with a fresh onboarded user (no history) | `200` on all three: an all-zero totals row, a weekly-goal row with the profile's target and zero completed days, and an empty array (no enrollments yet) |
| `metrics_current_streak` | `POST /rest/v1/rpc/metrics_current_streak` `{}` | `200` `{"streak_days": 0, "as_of_date": "<today>", "completed_today": false}` |
| `free_access_state` as `ANON` | `GET /rest/v1/free_access_state` with the publishable key only | `401 42501`, matching every other S17 object (`T-132`) |

## SA1b confirmation of the guest path

SA1b exercised the guest path on the development project as a real anonymous user: GoTrue
`POST /auth/v1/signup {}` with the publishable key only, then PostgREST with that user's own JWT. Two
real guests and one SQL-created permanent account were used; the replays removed them. Nothing here
changes the matrix beyond the SA1b rows above.

| Objects | What was exercised | Result |
|---|---|---|
| GoTrue anonymous sign-in | `POST /auth/v1/signup` with an empty body | `200`; `user.is_anonymous = true`, JWT `role = authenticated` and `is_anonymous = true`, no email, empty `app_metadata`, no identity |
| `user_consents`, `profiles`, `user_goals` | the S09 onboarding writes (consents with `on_conflict` and `ignore-duplicates`, twice; profile upsert; goal insert; completion `PATCH`) | `201`, `201` (replay), `201`, `201`, `200` with `onboarding_completed_at` stamped |
| `body_measurements` | `GET`; `POST` of the guest's own row | `200 []`; `403 42501` naming `body_measurements_permanent_users_only` |
| `user_entitlement_grants` | `POST` of a grant | `403 42501` (no insert grant, unchanged) |
| catalog and the RPCs | published exercise releases; `enroll_in_program`, `start_workout`, `record_set_logs`, `complete_workout`; `metrics_totals` | 30 releases; `200` on every RPC with `created: true`, `["created"]` and `already_completed: false`; `sessions_completed = 1` |
| `auth.sessions` | one `refresh_token` grant, then a read of the row | `refreshed_at` (a `timestamp without time zone`) equals `updated_at` in UTC to the microsecond and is null until the first refresh; the cleanup reads both |
| `private.delete_idle_guests` | inside a rolled-back transaction over the real rows: today, day 29 + 23 h, day 31 | `0`, `0`, `2`; the permanent account stays |
| no session (`anon`) | `GET /rest/v1/profiles` | `401 42501` |

## SE1 confirmation of the founders' grant through GoTrue

SE1 proved on the development project (2026-10-21) that the `auth.users` triggers fire when GoTrue
itself writes the row as `supabase_auth_admin`, which a `PG` pgTAP insert cannot show. The window keys
were set to `[now - 1 h, now + 1 h)` for the check and emptied again; both synthetic users were deleted.
Transcript: `docs/handoffs/evidence/se1/founders-live.txt`.

| Objects | What was exercised | Result |
|---|---|---|
| GoTrue admin create (permanent, `email_confirm`) | insert trigger | `200`, `is_anonymous = false`; one `promotion` grant `founders-v1:<id>`, `valid_until - valid_from = 92 days` |
| `user_entitlement_grants` as that user (password sign-in) | the data-access 1.0.6 read; a `POST` of a grant | `200`, one row, `key = premium`, `revoked_at` null; `403 42501` |
| GoTrue anonymous sign-up | insert trigger (guest) and the read | `200`, `is_anonymous = true`; no grant; `200 []` |
| GoTrue admin update of the guest with an email | link trigger | `200`, `is_anonymous = false`; one grant at once |
