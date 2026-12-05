# Data access contract v1

Status: Accepted by S04; backend-owned; the frontend consumes it and may build fixtures from it before S06 lands.
Version: `1.12.0` (MED1, RFC-0011 §C.3 and §F.4 / D-061: a new readable table **`content_media_slots`** (approved images bound to a workout, a programme or a section outside the releases; select for `authenticated` when the subject is visible; no client write) with its `media_assets` read and the `content/...` object path rule, and the readable column **`program_enrollments.restarted_from_enrollment_id`** written by `restart_program` (rpc-program-enrollment 1.2.0). Additive; frontend review in MEDIA1 and DR7's client row. See "Content media slots and the restart link (MED1, RFC-0011)" below). 1.11.0 (CNT8, D-058, an RFC-0009 amendment: `exercise_releases` gains the release column **`hold`** (boolean, not null; `true` = a static hold, timed in seconds), written by the import from the shard and part of the release, so it never changes after publication. The catalog list and detail selects add `hold`, and the workout read's item embed can read it through its exercise release; a client drops its interim hold list (CL1a-F01, PF1-F02). Additive. Executed against development with a synthetic guest's JWT by CNT8; see "Stored hold flag (CNT8, D-058)" below. 1.10.0 (PI1a, RFC-0010 §G.1 on RFC-0009 §C.3.3 / D-057, D-056: `program_listings` gains the nullable personal-plan markers **`personal_level`** (`fitness_level`) and **`personal_focus`** (`workout_focus`), set together or not at all and unique as a pair; a marked row is a "Customised for you" template. The **challenge catalog read adds `personal_level=is.null`** and the **programme search read is restricted to listed, unmarked programmes** through `program:programs!inner(…,listing:program_listings!inner(personal_level))&program.listing.personal_level=is.null`; the new **lookup** `personal_level=eq.<level>&personal_focus=eq.<focus>` returns at most one row (PLN1-F01). Additive for a reader that ignores unknown columns, but a 1.9.0 catalog or search read without the new filter now also shows the 12 templates on development; CL1b adopts it. Executed against development with a synthetic guest's JWT by PI1a; see "Personal-plan listing markers (PI1a, RFC-0010)" below. 1.9.0 (BEP2, RFC-0010 §C, §G / D-057: `workout_sessions.status` may be **`partial`** and the rows carry the readable `resumes_session_id` and `resume_from_sort_order`; the History select embeds `exercises:session_exercises(sort_order,logs:set_logs(count))` for "x %" and `resumed_by:workout_sessions!resumes_session_id(id,status)` for Continue; the new owner table **`body_goals`** (the target weight: select own, upsert on `user_id`, delete own; permanent users only; insert and update need an in-force health notice); `body_measurements.body_fat_percent` is now **client-written** (the self-selected visual estimate). Additive except that a client older than PRG1 decodes `partial` as unknown (RFC-0010 §I). Every read and write executed against development with synthetic users' JWTs by BEP2; see "Progress rules (BEP2, RFC-0010)" below. 1.8.0 (CNT3b, RFC-0009 M2–M9, D-056: the library's stored `library_area` with `default_reps` and `default_duration_seconds`; the new readable `free_workout_listing_topics`, `program_listings`, `content_sections`, `content_section_translations`, `content_section_items` and `exercise_media_slots`; `exercises.media_key`; `exercise_translations.search_text` and the normalisation rule a client applies to the query; `workout_area` gains `forearm` and `glute`, `media_role` gains `poster`; six new enums. Additive, except that the library area becomes stored (the 1.6.0 derivation stays only as a fallback). Every new table is empty on development until CNT6; the reads were executed with a synthetic guest's JWT by CNT3b; see "Content parity at scale (CNT3b, RFC-0009)" below. 1.7.0 (CNT3a, RFC-0001 as amended by RFC-0009 §C.1, D-056: the exercise read gains the release tags `impact`, `noise`, `space`, `per_side`, `pregnancy_safe` and the embeds `exercise_joint_loads(joint)` and `exercise_relations(relation_kind, sort_order, related_exercise_id)`; `exercise_translations` gains `breathing_cue`, `common_mistakes`, `search_aliases` and the review provenance `coach_reviewed_by/at`, `physio_reviewed_by/at`; `workout_items` gains `per_side` and `target_rpe`; nine muscle codes (`obliques` … `neck`); five enums; filter examples `impact=neq.high`, `noise=eq.quiet` and the knee anti-join. `exercise_alternatives` stays, now the distinct union of the relations (the 1.1.0 alternatives became `similar` relations). Additive; `exercise_media` is unchanged (RFC-0001 §E moved to RFC-0009 M7). Every example executed against development with a synthetic guest's JWT by CNT3a; see "Content schema v2 (CNT3a, RFC-0001)" below. 1.6.0 (CW1a, RFC-0008 / D-052: the new readable `custom_library_entries` (the custom-workout library, listed rows only) and its query; the owner's `custom_workouts` with embedded `custom_workout_items` (select own; **delete own definition** directly, items by the cascade; no insert or update: writes go through `save_custom_workout`, [rpc-custom-workout.v1.md](rpc-custom-workout.v1.md)); the library's area table (derived in the client); `workout_sessions` gains `custom_workout_id` and `custom_title`, and **`workout_release` is null for a custom session** — a semantics change for a 1.5.x reader that assumed a release whenever the enrolment is null, bumped in place under the recorded pre-launch exception (RFC-0003 Q-6; no released client exists before S21). Every example executed against development with synthetic users' JWTs by CW1a; see "Custom workouts (CW1a, RFC-0008)" below. 1.5.0 (BEP1, RFC-0007 / D-049: `body_measurements` holds **one row per user and local day** — a server-derived, read-only `local_date` (the owner's profile timezone, the streak's day rule) with a unique key `(user_id, local_date)`, written by the PostgREST upsert `on_conflict=user_id,local_date` that merges a weight and a height of one day; `measured_at` is bounded (`422 INVALID_ARGUMENT`, `field: measured_at`); a second same-day insert **without** `on_conflict` now answers `409 23505`. `profiles.week_starts_on` (ISO 1–7, default 1) is owner-readable and writable. `free_workout_listings.area` (`workout_area`, nullable) with the `area=eq.<value>` filter and the listing's exercise-count embed; the whole-history read names `active_duration_seconds` and `workout_release.workout_id`. Additive; every example executed against development with synthetic users' JWTs by BEP1; see "Parity server support (BEP1)" below. 1.4.0 (SB3c, RFC-0005 Q-1 / SB3a-F02: a `body_measurements` insert or update needs an in-force `health_notice` grant of the current version; otherwise `403` `42501` (`new row violates row-level security policy "body_measurements_require_health_notice_insert"`, or `…_update`), mapped to client kind `forbidden`. Select and delete are unchanged, so a user can still read and erase their own measurements after a withdrawal. See "Body measurements and the health notice (SB3c)" below. 1.3.0, SB3a, RFC-0005 / D-042: the new owner-readable `user_consent_changes` (select own; no client write; written only by `change_consent`) and the **consent status read** (`user_consents` embedding `legal_document_versions` and `user_consent_changes`), see "Consent status (SB3a)" below. The onboarding consent insert is unchanged. Additive; frontend review at SB3b. 1.2.4, SF3-A3, frontend session: the workout read's item embed gains `exercise_equipment`
on the **prescribed** exercise — it already carried that embed on a named alternative through
1.2.3's `_alternativesEmbed`, but not on the item's own exercise, so a non-substituted real-backend
item decoded `equipment: []`, indistinguishable from a true bodyweight move. The player uses it to
decide whether a set can carry a load (`ExerciseReleaseSummary.hasExternalLoad`). Additive read of an
existing column, table, grant and policy (the same `exercise_equipment` the catalog detail already
reads); no schema, grant, RLS or error change. See "Bodyweight load (SF3-A3)" below). 1.2.3 (SF2c,
integration session, frontend and backend lanes both reviewed in the same
session: the exercise detail read and the workout read's item embed **name each alternative** —
`exercise_alternatives` embeds the alternative exercise and its published release in the locale
(DEF-07), so the client lists alternatives by name and offers them as preview substitutions for
`start_workout`/`start_free_workout`. Additive reads of existing columns and tables only; no schema,
grant, RLS or error change; executed over PostgREST on the development project with a synthetic
guest, see "Named alternatives" below). 1.2.2 (SF2b, integration session, frontend and backend lanes both reviewed in the same
session: the program `days` embed gains each day's **workout summary** — title in the locale,
`estimated_duration_seconds` and an exercise count — on the catalog and schedule reads (DEF-13), and
the D-028 read **"published workout releases containing an exercise release"** is specified (DEF-08).
Additive reads of existing columns and tables only; no schema, grant, RLS or error change; every
query was executed over PostgREST on the development project with a synthetic guest's JWT, see
"Programme-day workout summary and workouts containing an exercise" below). 1.2.1 (SE1c: the client's query for a program release's entitlement requirement is specified
— `GET /rest/v1/program_release_entitlements?select=program_release_id`, which SP1 already reads
undocumented (SP1 handoff, backend follow-up). RLS, ordering and an example response are stated; no
schema, grant, RLS or error change; proved over PostgREST HTTP with a synthetic guest and a synthetic
permanent user, see "Program release entitlement requirements" below). 1.2.0 (FB1, RFC-0004 / D-035: new owner-writable resource `session_feedback` (the select read
and the idempotent upsert on `session_id`); new readable resource `program_enrollment_adjustments` (the
current difficulty level and its history); the whole-history read may embed `session_feedback(feel,
quit_reason)`; `session_exercises.prescription` may be `snapshot_version` 2 with an `adjustment` object
([runtime RPCs](rpc-workout-runtime.v1.md) 1.2.0). Additive; every new query was executed against the
development project with a synthetic user's JWT, see "Session feedback and difficulty level" below).
1.1.0 (FW1, RFC-0003 / D-036: new readable resource `free_workout_listings` and its Discover query; the whole-history read gains a `workout_release` embed so a free session is labelled by its workout; a new read of one session by `client_session_id`; **`workout_sessions.enrollment_id` and `program_day_id` are nullable in every read** (a free session has both null). The last change alters the meaning of the resume and whole-history reads for a 1.0.x reader, which this file's compatibility rule calls breaking: it is bumped in place under the recorded **pre-launch exception** (RFC-0003 answer 6; no client is released before S21, and FW3 is the integration session the rule requires). Every new query was executed against the development project with a synthetic user's JWT, see "Free workouts" below). 1.0.6 (SE1, **frontend review required** before SP1 relies on it: the client's own effective `premium` state is specified as a read of the existing `user_entitlement_grants` resource — see "Own premium state" below; executed against the development project through GoTrue and PostgREST with synthetic users. Additive only, no schema, grant, RLS or error change). 1.0.5 (S18: the **cross-enrollment** session-history read is specified — the same `workout_sessions` resource with no `enrollment_id` filter, carrying `enrollment_id`, `finished_local_date` and a `program_days` embed so a session of a program the caller has already left can still be dated and labelled; executed against the development project with a synthetic user, including from the Flutter client on an API 35 emulator. Additive only, no schema, grant, RLS or error change). 1.0.4 (S14: the program catalog list, the workout detail, the active-enrollment schedule and the history read are specified with their total order, their embed foreign-key hints and their nested `order` parameters, every shape executed against the development project with a synthetic user; additive only, no schema, grant, RLS or error change). 1.0.3 (S12: the catalog list query is corrected for an ambiguous embed that made the 1.0.2 example unexecutable, and its previously unstated search, filter, ordering and total/has-more semantics are specified; the exercise detail query publishes `instruction_steps`, `coaching_cues` and the alternatives embed, which the schema has carried since S06. Additive and corrective only; no schema, grant, RLS or error change)
Owner: data/backend owner. The 1.0.3 change was written by the S12 integration session and reviewed by both lanes; the review is recorded in `docs/handoffs/S12-catalog-integration.md`.
Schema authority: [Data model](../../docs/architecture/DATA_MODEL.md). Grants and policies: [Access matrix](../../docs/architecture/ACCESS_MATRIX.md). This file lists only what the client may read or write directly through the Data API; workflow writes use the [enrollment](rpc-program-enrollment.v1.md) and [workout runtime](rpc-workout-runtime.v1.md) RPC contracts and errors follow [Error codes v1](error-codes.v1.md).

Compatibility: adding a nullable column, a table or an enum value is a minor bump. Renaming, removing, changing semantics or tightening a client-visible constraint is breaking and needs an RFC plus an integration session.

## Conventions

- Client: `supabase_flutter 2.17.2` with the project URL and publishable key plus the signed-in user's session; `service_role` never exists in the app.
- Every read and write requires an authenticated session. Signed-out calls fail with `401`/`403`; the app never renders catalog data without a session (D-015).
- Translations are embedded rows filtered by the active locale (`ar` or `en`); published content always carries both.
- Pagination uses `range` with a page size of at most 50; the server cap is 1000 rows.
- An embed whose target table is reachable by more than one relationship must name the foreign key, or PostgREST answers `300` with `PGRST201` and refuses to guess. `exercises` is reachable from `exercise_releases` both directly and through `exercise_alternatives`, so the catalog embed is always written `exercises!exercise_releases_exercise_id_fkey`.
- A filter written on a plain embed narrows the embedded rows only; the parent row is still returned. To make a filter select the parent rows, the embed must be `!inner`. Both forms are used deliberately below.
- Embedded rows are ordered with `<alias>.order=<column>.asc[,...]`, nested as deep as the embed (`blocks.items.order=sort_order.asc`); a filter on an embed may use the alias (`translations.locale=eq.ar`) or the table path (`program_releases.program_translations.locale=eq.ar`), both proven on the development project (S14).
- `session_exercises` references `exercise_releases` twice (the prescribed and the effective exercise), so an embed of `exercise_releases` from it must name the foreign key exactly like the catalog embed of `exercises`: `exercise_releases!session_exercises_exercise_release_id_fkey` or `...!session_exercises_prescribed_exercise_release_id_fkey`. The unhinted form answers `300 PGRST201` (S14).
- Timestamps are ISO 8601 UTC; the app converts for display using `profiles.timezone`.
- Stored values are canonical (kg, metres, seconds); the app converts when `unit_system = 'imperial'`.
- Media: `media_assets.storage_provider = 'supabase_storage'` means request a signed URL for `object_path` in bucket `exercise-media` (60-minute default); `bundled_placeholder` means load the bundled asset named by `placeholder_key`. Signed URLs are never stored.
- Media naming (frozen by S11, enforced by database constraints): `placeholder_key` is `placeholder_<slug with '-' replaced by '_'>` and `object_path` is `exercises/<slug>/<release_number>/<media_role>.<ext>`. Resolve media from the row, never by composing either string in the client; the rules are published so a missing bundled asset is a recognisable gap rather than a mystery.
- Development carries `bundled_placeholder` media only, so a build pointed at the development project never needs a signed URL. Staging and production carry `supabase_storage` media only; `private.environment()` refuses to publish placeholder media outside development.

## Readable resources

| Resource | Client filter | Typical embeds |
|---|---|---|
| `goals`, `equipment`, `muscle_groups` | `is_active=eq.true`, order by `sort_order` | `<entity>_translations(name)` with `locale=eq.<l>` |
| `legal_document_versions` | `is_current=eq.true`, `locale=eq.<l>` | none |
| `entitlement_definitions`, `program_release_entitlements`, `user_entitlement_grants` | own grants only are returned | `entitlement_definitions(key)` |
| `exercise_releases` | `status=eq.published` for browsing; a specific `id` for history | `exercises!exercise_releases_exercise_id_fkey(slug)`, `exercise_translations(name, summary, instruction_steps, coaching_cues)`, `exercise_muscles(role, muscle_groups(code))`, `exercise_equipment(requirement, equipment(code))`, `exercise_media(media_role, media_assets(...))`, `exercise_alternatives(sort_order, alternative_exercise_id)`; since 1.7.0 the release columns `impact`, `noise`, `space`, `per_side`, `pregnancy_safe` and the embeds `exercise_joint_loads(joint)`, `exercise_relations(relation_kind, sort_order, related_exercise_id)` (CNT3a); since 1.11.0 the release column `hold` (CNT8) |
| `program_releases` | `status=eq.published` for browsing, `order=difficulty.asc,id.asc`; the enrolled `id` for the schedule | `programs(slug)`, `program_translations(...)`, `goals(code)`, `program_days(week_number, day_number, workout_release_id)` with `days.order=week_number.asc,day_number.asc`; since 1.2.2 each day may embed `workout:workout_releases!program_days_workout_release_id_fkey(estimated_duration_seconds, translations:workout_release_translations(title), blocks:workout_blocks(items:workout_items(count)))` |
| `free_workout_listings` | listed rows only are returned (`unlisted_at is null`, RLS); `order=focus.asc,difficulty.asc,sort_order.asc` (a total order, the unique key); since 1.5.0 `area=eq.<workout_area>` for an area tab (`area` is null for a workout in no area) | `workouts(slug, workout_releases(...))` with the published release filtered; `entitlement_definitions(key)` (null = free) |
| `workout_releases` | by `id` from a program day, or from a free-workout listing (FW1); since 1.2.2 `status=eq.published` with `blocks.items.exercise_release_id=eq.<id>` through two `!inner` embeds for D-028, `order=id.asc` | `workout_release_translations(...)`, `workout_blocks(..., workout_items(..., exercise_releases(..., exercises!exercise_releases_exercise_id_fkey(slug), exercise_translations(name), exercise_media(...), exercise_equipment(requirement, equipment(code)))))` with `blocks.order=sort_order.asc&blocks.items.order=sort_order.asc`; since 1.2.4 the item's exercise embed also carries `exercise_equipment` (SF3-A3) |
| `profiles`, `user_goals`, `user_equipment`, `user_consents`, `body_measurements` | own rows only are returned | none; since 1.3.0 `user_consents` may embed `legal_document_versions(...)` and `user_consent_changes(...)` (the consent status read) |
| `body_goals` (BEP2) | own row only (RLS); one row per user, by `user_id` | none |
| `user_consent_changes` (SB3a) | own rows only are returned (RLS); `order=consent_id.asc,sequence_number.asc` (a total order, the unique key); **read only**: no client insert, update or delete grant | none |
| `program_enrollments` | `status=eq.active` for Home; all for history | `program_releases(...)` |
| `session_feedback` (FB1) | own rows only are returned (RLS); by `session_id=eq.<uuid>`, or embedded in the history read | none |
| `program_enrollment_adjustments` (FB1) | own rows only are returned (RLS); `enrollment_id=eq.<id>&order=sequence_number.desc` (a total order, the unique key); `limit=1` for the current level, where no row means level 0 | none |
| `custom_library_entries` (CW1a) | listed rows only are returned (`unlisted_at is null`, RLS); `order=recommended_rank.asc.nullslast,exercise_id.asc`; about 30 rows, not paged; **read only** | `exercise:exercises(slug, releases:exercise_releases!exercise_releases_exercise_id_fkey(<catalog row>))` with `exercise.releases.status=eq.published` |
| `free_workout_listing_topics` (CNT3b) | the topics of **listed** listings only (RLS); `topic=eq.<workout_topic>` for a topic page, or embedded in the listing read as `topics:free_workout_listing_topics(topic)`; **read only** | none |
| `program_listings` (CNT3b) | listed rows only (RLS); `order=sort_order.asc` (a total order, the unique key); `family_key=eq.<key>` for a level selector; since 1.10.0 **`personal_level=is.null`** on every catalog read, and `personal_level=eq.<level>&personal_focus=eq.<focus>` for the "Customised for you" lookup (PI1a) | `program:programs(slug, releases:program_releases(...))` |
| `content_sections`, `content_section_translations`, `content_section_items` (CNT3b) | listed sections only, and the translations and items of listed sections (RLS); `surface=eq.<surface>&order=sort_order.asc` | `translations:content_section_translations(locale,title,subtitle)`, `items:content_section_items(sort_order,workout_id,program_id,workout_area)` |
| `exercise_media_slots` (CNT3b) | slots of exercises with a published release (RLS); by `exercise_id` | `asset:media_assets(object_path, media_kind, mime_type)` |
| `custom_workouts`, `custom_workout_items` (CW1a) | own rows only are returned (RLS); `order=updated_at.desc,id.asc`; **no client insert or update** (`save_custom_workout`); `custom_workouts` may be **deleted** by `id` (items go by the cascade) | `items:custom_workout_items(sort_order, exercise_id, target_kind, target_value)` with `items.order=sort_order.asc` |
| `workout_sessions` | `status=eq.active` for resume; `enrollment_id=eq.<id>` for one enrollment's runtime history; **unfiltered** for the caller's whole history (S18); `client_session_id=eq.<uuid>` for one session by its client id (FW1); `order=started_at.desc,id.asc` throughout. Since 1.1.0 `enrollment_id` and `program_day_id` are **both null for a free session** (never only one: `workout_sessions_plan_ck`) | `session_exercises(...)` with `exercises.order=sort_order.asc`, `set_logs(...)`; the exercise of a session row is `exercise_releases!session_exercises_exercise_release_id_fkey(...)` |

Retired releases remain readable by `id` so history and an existing enrollment keep resolving; the app never lists them in the catalog.

## Writable resources

| Resource | Operation | Client-writable columns | Idempotency |
|---|---|---|---|
| `profiles` | upsert on `user_id` | `user_id`, `display_name`, `locale`, `timezone`, `unit_system`, `fitness_level`, `training_days_per_week`, `preferred_session_duration_seconds`, `onboarding_completed_at`, `week_starts_on` (1.5.0; ISO day 1–7, default 1 = Monday; `23514` outside) | last write wins; `onboarding_completed_at` is replaced by the server time on the first transition and cannot be cleared |
| `user_goals` | insert with `ignore-duplicates`; delete by `goal_id` | `user_id`, `goal_id` | composite key |
| `user_equipment` | insert with `ignore-duplicates`; delete by `equipment_id` | `user_id`, `equipment_id` | composite key |
| `user_consents` | insert with `ignore-duplicates` **and** `on_conflict=user_id,legal_document_version_id` | `user_id`, `legal_document_version_id` | unique per version; superseded versions are rejected |
| `body_measurements` | since 1.5.0 upsert with `on_conflict=user_id,local_date`, `columns=` naming the sent columns and `Prefer: resolution=merge-duplicates,return=representation`; patch by `id`; delete own rows; insert and update only while the `health_notice` is in force (1.4.0) | `user_id`, `client_measurement_id`, `measured_at`, `weight_kg`, `height_m`, `waist_m`, `body_fat_percent`; **not** `local_date` (server-derived, read-only: `403 42501`) | one row per local day: a retry or a second value that day merges into the same row |
| `session_feedback` (FB1) | upsert with `on_conflict=session_id` and `Prefer: resolution=merge-duplicates,return=minimal`; no delete | `session_id`, `feel`, `quit_reason` (`user_id` is server-stamped from `auth.uid()`) | one row per session; an identical replay changes nothing, a changed answer overwrites it |
| `body_goals` (BEP2, 1.9.0) | upsert with `on_conflict=user_id` and `Prefer: resolution=merge-duplicates,return=representation`; delete own row (clearing the target, allowed without the notice) | `user_id`, `target_weight_kg` (20–300, `numeric(5,2)`; `created_at`/`updated_at` are server-stamped) | one row per user; a repeat is the same row. Guests: `403`. Insert or update without an in-force health notice: `403 42501`. Out of range: `400 23514` |

`user_id` must equal the caller's `auth.uid()`; anything else fails the policy. Sending a column outside the list fails with permission denied.

Onboarding completion sequence: upsert the profile with preferences, insert goals and equipment, insert one consent per current `terms`, `privacy`, `health_notice` and `age_eligibility` document, then upsert `onboarding_completed_at`. The final step fails with `CONSENTS_MISSING` or `ONBOARDING_INCOMPLETE` when a prerequisite is missing.

## Query examples

Catalog list (Arabic, unfiltered first page):

```text
GET /rest/v1/exercise_releases
  ?select=id,exercise_id,release_number,difficulty,hold,
    exercise:exercises!exercise_releases_exercise_id_fkey(slug),
    translations:exercise_translations(name,summary),
    muscles:exercise_muscles(role,muscle_group:muscle_groups(code)),
    equipment:exercise_equipment(requirement,equipment:equipment(code)),
    media:exercise_media(media_role,asset:media_assets(storage_provider,object_path,placeholder_key,media_kind,mime_type))
  &status=eq.published
  &exercise_translations.locale=eq.ar
  &order=release_number.desc,id.asc
  &offset=0&limit=20
Prefer: count=exact
```

Answers `206` with `Content-Range: 0-19/30` while a further page exists and `200` with
`Content-Range: 0-29/30` when the page completes the result.

Exercise detail by id (Arabic). Same row shape plus the fields only the detail screen needs:

```text
GET /rest/v1/exercise_releases
  ?select=<the list select above>,
    translations:exercise_translations(name,summary,instruction_steps,coaching_cues),
    alternatives:exercise_alternatives(sort_order,alternative_exercise_id)
  &id=eq.<exercise release id>
  &exercise_translations.locale=eq.ar
```

`instruction_steps` (1-20 ordered strings) and `coaching_cues` (0-10 strings) are columns of
`exercise_translations` since the S06 baseline and are covered by the same table grant and policy as
`name`/`summary`; 1.0.2 simply never listed them, which is why S10 had to render an
"unavailable in this release" state. There is no separate instructions resource and no schema change.
`alternative_exercise_id` names an **exercise**, not a release. Since 1.2.3 the embed also names it
and resolves it to the exercise's published release in the same read; see "Named alternatives".

## Catalog list query semantics

1.0.2 exposed a `search` parameter without defining it and defined no filter, ordering or has-more
semantics, so S10 filtered the loaded page in the client (gap S10-01). This section is the decision.
Every shape below was executed against the development project with an authenticated synthetic user.

**Ordering.** `order=release_number.desc,id.asc`. `release_number` alone is not a total order: all 30
published launch releases carry `release_number = 1`, so the sort cannot distinguish them and their
relative order is whatever the scan produces. That is not stable. S12 demonstrated it on the
development project inside a rolled-back transaction: updating a single row moved it in the heap and
changed **all 20** positions of page 1 under the 1.0.2 ordering, dropping one release out of page 1
entirely — under paging, that row is then missing from the result and another is returned twice. With
`id.asc` appended, the same two updates left all 20 positions unchanged. `id.asc` is therefore a
requirement, not a refinement. Ordering by an embedded to-one column
(`order=exercises!...(slug).asc`) is **not** available: PostgREST answers `400 PGRST100`. A
locale-aware alphabetical order therefore needs a server-side change and is not in v1.

**Search.** Optional, case-insensitive substring over the localized `name` and `summary` of the
active locale:

```text
&select=…,translations:exercise_translations!inner(name,summary),…
&translations.locale=eq.<locale>
&translations.or=(name.ilike.*<q>*,summary.ilike.*<q>*)
```

The translations embed becomes `!inner` **only when a search term is present**, so a release without
a matching translation drops out of the result rather than returning with an empty embed. The
embedded row is still the active locale's, so the rendered name is unchanged. `slug` is not searched:
it is an internal identifier, not localized, and matching it would make Arabic search behave
differently from English.

The term is normalized before it is sent, and the rule is part of the contract because it changes
what a user gets back:

- a blank or whitespace-only term omits the filter entirely;
- `%`, `_`, `*` and `\` are **removed**, not escaped. `%` and `_` reach SQL `LIKE` unchanged and `*`
  is PostgREST's spelling of `%`, so a user typing one would select the whole catalog. There is no
  escape for them: S12 sent `name.ilike."*\%*"` and `name.ilike."*\_*"` to the development project
  and both still matched every published release, exactly as the unescaped forms did. Removing them
  is predictable; pretending an escape works is not. A term that is nothing but these characters
  therefore becomes no search at all;
- the whole value is then double-quoted (`name.ilike."*<term>*"`), because a comma or a parenthesis
  in the term would otherwise close the `or=(…)` group early and change the query's shape. `"` inside
  the value is escaped as `\"`.

**Filters.** All three are server-side and combine with `AND`, and with search:

| Filter | Shape |
|---|---|
| difficulty | `&difficulty=eq.<fitness_level>` (a plain column on `exercise_releases`) |
| muscle group | `&select=…,mfilter:exercise_muscles!inner(muscle_groups!inner(code))&mfilter.muscle_groups.code=eq.<code>` |
| equipment | `&select=…,efilter:exercise_equipment!inner(equipment!inner(code))&efilter.equipment.code=eq.<code>` |

The muscle and equipment predicates are carried by a **second, aliased `!inner` embed** whose only
job is to select parent rows. The display embeds (`muscles:`, `equipment:`) stay plain, so a card
filtered to `quadriceps` still renders every muscle of that exercise instead of only the matched one.
The client discards `mfilter`/`efilter` after decoding. An exercise appears once per result even when
several of its rows match, because both join tables have a composite primary key on
`(exercise_release_id, <ref>_id)`.

Filter option lists come from the reference tables (`muscle_groups`, `equipment`, both
`is_active=eq.true` and ordered by `sort_order`) and from the `fitness_level` enum, never from the
rows of the current page: under server-side filtering the current page no longer contains the values
that are being filtered away.

**Total and has-more.** Send `Prefer: count=exact`. PostgREST answers
`Content-Range: <from>-<to>/<total>`, and `has_more` is `to + 1 < total`; an empty result answers
`Content-Range: */0`. Inferring has-more from "the page came back full" is wrong on an exact multiple
of the page size, and the client also needs the total to say how many results a filter matched.
`count=exact` is affordable here because the catalog is bounded by design (D-010) and every filtered
count runs on an indexed join; revisit it if a catalog ever grows past a few thousand releases.

**Page size and the server cap.** `limit` is at most 50 and the client sends 20. The 1000-row
`max_rows` server cap is therefore never approached; no development table holds enough rows to
observe the cap being applied, so it is stated here as configuration, not as measured behaviour.

**Locale.** Publication requires both locales (`private` publish guard, S06), so a published release
always carries the requested translation and the embed is never empty. A client may keep a
last-resort fallback for an unexpected empty embed, but it is unreachable for published content and
must not be presented as a supported degraded mode.

Program schedule for the active enrollment. The `days` embed carries an explicit order so the
schedule arrives in reading order; without it PostgREST returns the days in heap order:

```text
GET /rest/v1/program_enrollments
  ?select=id,status,started_on,
    release:program_releases(id,duration_weeks,sessions_per_week,difficulty,
      translations:program_translations(title,description),
      days:program_days(id,week_number,day_number,workout_release_id))
  &status=eq.active
  &release.translations.locale=eq.en
  &release.days.order=week_number.asc,day_number.asc
```

(The table-path spelling `program_releases.program_translations.locale=eq.en`, which the S05 client
sends, works as well; S14 executed both.)

Own history. The embed of the session exercise's release must name its foreign key (see
Conventions), and the tie-breaker keeps the page order total:

```text
GET /rest/v1/workout_sessions
  ?select=id,client_session_id,status,started_at,finished_at,finished_local_date,active_duration_seconds,
    exercises:session_exercises(id,sort_order,exercise_release_id,substitution_reason,prescription,
      exercise_release:exercise_releases!session_exercises_exercise_release_id_fkey(id,
        exercise:exercises!exercise_releases_exercise_id_fkey(slug),translations:exercise_translations(name))),
    sets:set_logs(client_set_id,round_number,set_number,completion_state,reps,duration_seconds,distance_metres,load_kg,rpe,performed_at)
  &order=started_at.desc,id.asc
  &exercises.order=sort_order.asc
  &exercises.exercise_release.translations.locale=eq.ar
Range: 0-19
Prefer: count=exact
```

**Whole-history read (S18).** UI-13 shows the caller's history, not one enrollment's, so it drops
the `enrollment_id` filter the runtime read uses and asks for three more columns instead of the
session's exercises and sets, which it does not render:

```text
GET /rest/v1/workout_sessions
  ?select=id,client_session_id,enrollment_id,program_day_id,status,started_at,finished_at,
    finished_local_date,day:program_days(id,week_number,day_number,workout_release_id)
  &order=started_at.desc,id.asc
Range: 0-49
Prefer: count=exact
```

`program_days` is reachable from `workout_sessions` by exactly one foreign key
(`workout_sessions.program_day_id`), so unlike the `exercise_releases` and `exercises` embeds above
this one needs no foreign-key hint — executed, not assumed (S12-D01). The embed is what makes the
read work for a program the caller has left: the client cannot resolve that program's days from the
active enrollment's release, because there is no active enrollment. `finished_local_date` is
selected because every server-side metric counts days by it; converting `finished_at` on the device
disagrees whenever the device timezone is not `profiles.timezone`.

Proven on the development project on 2026-09-09 with one synthetic user holding six sessions over
two enrollments, one of them abandoned: `200` with `Content-Range: 0-5/6`, every row carrying its
embedded day, `finished_local_date` present on the four completed rows and null on the `active` and
`abandoned` ones exactly as the status check constrains it.

## Free workouts (FW1, RFC-0003)

A free session is a `workout_sessions` row with `enrollment_id` and `program_day_id` both null, started
by `start_free_workout` ([runtime RPCs](rpc-workout-runtime.v1.md) 1.1.0). Decode both columns, and the
`day` embed below, as nullable in **every** read: resume, runtime history, whole history and the read by
client id. `workout_release_id` is never null.

**Discover list.** One call, not paged (11 rows at content 1.0.0; well under one page). `focus` and
`difficulty` order by their enum declaration, so the order is total by the unique key. A row whose
`entitlement` is not null is Premium: show the lock and the paywall instead of "Start" (ADR-0009 §5).

```text
GET /rest/v1/free_workout_listings
  ?select=workout_id,focus,difficulty,sort_order,entitlement:entitlement_definitions(key),
    workout:workouts(slug,releases:workout_releases(id,estimated_duration_seconds,
      translations:workout_release_translations(locale,title)))
  &workout.releases.status=eq.published
  &workout.releases.translations.locale=eq.ar
  &order=focus.asc,difficulty.asc,sort_order.asc
```

The tapped row opens the existing workout detail read by `workout.releases[0].id`, and the start sends that
release id. An unlisted row is never returned; a row unlisted while the device was offline still accepts
a start whose `started_at` is before the unlisting (step 5 of `start_free_workout`).

**Whole-history read with the workout label.** The S18 read gains a direct embed of the session's
workout release, through the single foreign key `workout_sessions_workout_release_id_fkey`, so a free row
is labelled by its workout title (and a "Free workout / تمرين حر" chip) instead of a programme name:

```text
GET /rest/v1/workout_sessions
  ?select=id,client_session_id,enrollment_id,program_day_id,status,started_at,finished_at,
    finished_local_date,day:program_days(id,week_number,day_number,workout_release_id),
    workout_release:workout_releases(id,translations:workout_release_translations(locale,title))
  &workout_release.translations.locale=eq.ar
  &order=started_at.desc,id.asc
Range: 0-49
Prefer: count=exact
```

**One session by its client id.** Serves both kinds; the runtime controller uses it to converge after
`SESSION_NOT_ACTIVE` or `SESSION_ACTIVE_EXISTS` (the enrollment-scoped read cannot find a free session).
`(user_id, client_session_id)` is unique and RLS adds `user_id = auth.uid()`, so the answer is zero or one row:

```text
GET /rest/v1/workout_sessions
  ?select=id,client_session_id,enrollment_id,program_day_id,workout_release_id,status,started_at,
    finished_at,finished_local_date
  &client_session_id=eq.<uuid>
```

Proven on the development project on 2026-10-21 (FW1) with one synthetic guest (an anonymous GoTrue
sign-up with the four consents and no profile), deleted afterwards: the Discover list answered `200` with
the 11 launch rows in the order `full_body`, `upper_body`, `lower_body`, `core`, `conditioning` × level ×
position, each with exactly one published release, its duration and one `ar` title, the five free rows with
a null `entitlement` and six with `premium`; `start_free_workout` of `full-body-a` answered `200` with
`created = true`, `enrollment_id`/`program_day_id` null and 8 exercises, a replay `created = false`, the same
id through `start_workout` `409 IDEMPOTENCY_PAYLOAD_MISMATCH`, and `cardio-circuit` `403
ENTITLEMENT_REQUIRED` with `workout_id` and `entitlement_key`; `complete_workout` answered `"enrollment":
null`; the whole-history read answered `200` (`Content-Range: 0-0/1`) with `"day": null` and the
`workout_release` embed carrying the title, unhinted; the read by client id answered one row; a direct
insert into `free_workout_listings` answered `403 42501` and an `anon` read `401 42501`.

## Session feedback and difficulty level (FB1, RFC-0004)

**Feedback write.** One row per finished session of the caller, sent **after** the closing RPC, as the last
step of the replay order ([runtime RPCs](rpc-workout-runtime.v1.md) 1.2.0). Send only the answered columns;
PostgREST merges the payload's columns, so a later `feel` keeps an earlier `quit_reason`:

```text
POST /rest/v1/session_feedback?on_conflict=session_id
Prefer: resolution=merge-duplicates,return=minimal
{"session_id": "<server session id>", "feel": "too_hard"}
```

- `201` on the first write and `200` on every later write of the same session, both with an empty body.
  An identical replay keeps the row byte-identical; `updated_at` moves only when an answer changes. Treat
  both statuses as success.
- `feel` (`too_easy`, `just_right`, `too_hard`) only for a `completed` session; `quit_reason`
  (`just_looking`, `too_hard`, `dont_know_how`, `no_time`, `other`) for any finished session. At least one
  of the two (`400` with `23514` otherwise, a client bug). The *pain* option is never sent (RFC-0004 §E.2).
- `422` with `code: PT422`, `message: FEEDBACK_INVALID` and `details.field` (`session_id`: unknown, not
  the caller's or still `active`; `feel`: the session is not `completed`; `user_id`: a mismatch): the
  device's session state differs from the server's. Drop the answer, never retry it, log nothing personal.
- Guests may answer (ADR-0008); the row is deleted with its session or account.

**Feedback read.** `GET /rest/v1/session_feedback?select=session_id,feel,quit_reason,created_at&order=created_at.desc,session_id.asc`
(the suggestion card of §D.4 reads the caller's latest rows), or embedded in the whole-history read:
`workout_sessions?select=id,...,feedback:session_feedback(feel,quit_reason)` (one object or `null`).

**Current level and history.**

```text
GET /rest/v1/program_enrollment_adjustments
  ?select=id,sequence_number,level,previous_level,source,rule_version,created_at
  &enrollment_id=eq.<enrollment id>
  &order=sequence_number.desc
  &limit=1
```

An empty array means level 0 ("as designed"). Drop `limit` for the history; the undo of the last change
sends `adjust_program_difficulty` with that row's `previous_level`. The table has no client write grant:
every change goes through the RPC.

**Snapshot.** Sessions started after FB1 carry `prescription.snapshot_version = 2`; a row of a session started
at a non-zero level also carries `prescription.adjustment` (shape and meaning in the runtime contract). The
history detail shows "Adjusted: …" from it; `item` already holds the targets the user was given.

Proven on the development project on 2026-10-21 (FB1) with one synthetic guest (an anonymous GoTrue sign-up,
onboarded, enrolled in `home-start`), deleted afterwards: the level read answered `200 []` and then one row;
`adjust_program_difficulty` `200` (`created` true, then false on replay), `409 IDEMPOTENCY_PAYLOAD_MISMATCH`,
`422 ADJUSTMENT_INVALID` (`out_of_range`, `no_change`), `404 ENROLLMENT_NOT_FOUND`, and the undo row
(`source: undo`, sequence 2); a direct adjustment insert `403 42501`; a start after the change carried
`adjustment` with circuit reps 12 → 14 and 8–10 → 10–12 and the warm-up exempt; the feedback upsert `201`,
an identical replay `200` with an unchanged row, a quit-reason-only write merged beside `feel`, a changed
answer moving `updated_at`; `422 FEEDBACK_INVALID` for an unknown session, an active session (`session_id`)
and `feel` on an abandoned one (`feel`); `400 23514` for no answer; `403 42501` for a delete and for a
payload naming `user_id`; the history embed answered `feedback` objects; `anon` got `401 42501` on the
table and the RPC. Transcript: [FB1 evidence](../../docs/handoffs/evidence/fb1/postgrest-live.txt).

## Consent status (SB3a, RFC-0005)

A grant (`user_consents` row) is **in force** when its version is current and it has no change, or its
highest-`sequence_number` change is `renewed`. Settings → Privacy & your data shows each document's status
from one read:

```
GET /rest/v1/user_consents?select=id,accepted_at,version:legal_document_versions(document_kind,locale,version_label,is_current),changes:user_consent_changes(change,sequence_number,changed_at)&changes.order=sequence_number.desc&order=accepted_at.asc
-> 200 [{"id": "…", "accepted_at": "…", "version": {"document_kind": "health_notice", "locale": "ar", "version_label": "…", "is_current": true},
         "changes": [{"change": "withdrawn", "sequence_number": 1, "changed_at": "…"}]}, …]
```

The client derives "Accepted <accepted_at>" or "Withdrawn <changed_at>" from `changes[0]` (latest first)
and ignores grants whose version is not current. Writes go only through `change_consent`
([rpc-account.v1.md](rpc-account.v1.md) 1.1.0); a direct insert into `user_consent_changes` is refused
(`403` `42501`, no grant). Executed on development by SB3a
([transcript](../../docs/handoffs/evidence/sb3a/postgrest-live.txt)).

## Body measurements and the health notice (SB3c, RFC-0005 Q-1)

The `health_notice` consent covers training **and body** records (RFC-0005 §C.1). Two restrictive RLS
policies (`body_measurements_require_health_notice_insert`, `…_update`, migration `20261022230001`) refuse
a `body_measurements` insert or update unless the caller holds a current-version `health_notice` grant
whose latest change, if any, is `renewed` (the "in force" rule above). Guests stay refused for every command
(SA1b). Executed on development by SB3c ([transcript](../../docs/handoffs/evidence/sb3c/postgrest-live.txt)):

```
POST /rest/v1/body_measurements  (health notice in force)            -> 201
POST /rest/v1/body_measurements  (after change_consent 'withdrawn')  -> 403 {"code":"42501","details":null,"hint":null,"message":"new row violates row-level security policy \"body_measurements_require_health_notice_insert\" for table \"body_measurements\""}
POST /rest/v1/body_measurements  (after change_consent 'renewed')    -> 201
```

A client that gets `403` here offers the same re-consent sheet as for `ONBOARDING_INCOMPLETE`
`["consents"]` (RFC-0005 §C.5). The client writes no measurement today.

## Program and workout query semantics

Added in 1.0.4 from the S14 run on the development project (six published programs, eleven
workouts, 53 days). Every shape below was executed as an authenticated synthetic user; the
"contract example is not evidence until something runs it" rule (S12-D01) applies.

**Program catalog list.** `GET /rest/v1/program_releases` with the embeds of the readable-resources
table, `status=eq.published`, `translations.locale=eq.<l>`, `order=difficulty.asc,id.asc` and
`days.order=week_number.asc,day_number.asc`, `Prefer: count=exact`, `offset`/`limit` at most 50.
`difficulty` orders by the enum's declared order (`beginner`, `intermediate`, `advanced`) and `id.asc`
makes the order total (S12-D03 applies: every launch release is `release_number = 1`). Six programs
answered `200` with `Content-Range: 0-5/6`; a page of two answered `206` with `0-1/6` and the last
page `4-5/6`. The `days` embed is complete on every row (53 days over six programs), so the catalog
card can show the schedule without a second read; the detail by `id` uses the same select.

**Goal filter.** A filter on the plain `goal:goals(code)` embed does **not** narrow the result (six
rows came back for `goals.code=eq.fat_loss`). To filter by goal, make the embed inner:
`goal:goals!inner(code)&goal.code=eq.fat_loss` (two rows). The same rule as the catalog's
`mfilter`/`efilter` (S12-D04).

**Workout detail.** `GET /rest/v1/workout_releases?id=eq.<workout_release_id>` with the select of the
readable-resources table, `translations.locale=eq.<l>`,
`blocks.items.exercise_release.translations.locale=eq.<l>`, `blocks.order=sort_order.asc` and
`blocks.items.order=sort_order.asc`. Blocks and items carry `(workout_release_id, sort_order)` and
`(workout_block_id, sort_order)` unique keys, so the order is total. `blocks.order=sort_order.desc`
was honoured too, which proves the parameter reaches the embed rather than being ignored. The nested
`exercises` embed under `exercise_releases` needs the same `!exercise_releases_exercise_id_fkey`
hint as the catalog; the unhinted form answered `300 PGRST201` here as well. `target_min`/`target_max`
are `numeric(8,2)`: decode them as `num`.

**Schedule for the active enrollment.** As shown above; `release.days.order=...desc` was honoured as
well. The enrollment read answers one row or none (`status=eq.active` plus the partial unique index),
so `maybeSingle` is safe.

**History.** As shown above; `Content-Range: 0-1/2` for two sessions. `set_logs` numbers arrive as
`numeric` (`rpe: 7.5`, `load_kg: null`); `exercises` in a completed session keep the substituted
release in `exercise_release_id` and the prescribed one in `prescribed_exercise_release_id`.

**Status codes seen through PostgREST for the RPC contracts.** `enroll_in_program`,
`start_workout`, `record_set_logs`, `complete_workout`, `abandon_workout`, `leave_program` answered
`200` with the documented JSON; `PT409` arrived as `409`, `PT404` as `404`, `PT422` as `422`; an anon
call answered `401 42501`; a direct insert into `workout_sessions` as the user answered `403 42501`;
an anon read of `program_releases` answered `401 42501`. The `details` string is the JSON the
contracts show.

Consent insert. `on_conflict` is required and must name the natural key:
PostgREST otherwise resolves duplicates on the surrogate primary key `id`, so a
retried insert still violates
`user_consents_user_id_legal_document_version_id_key` with `23505`. Proven on
the development project (S08 by REST, S09 again in the app's own write
sequence): with the conflict target the first call answers `201` with the
inserted rows and the replay answers `201 []`; without it the replay answers
`409 23505`. `user_goals` and `user_equipment` have composite primary keys, so
`resolution=ignore-duplicates` alone is enough there.

```text
POST /rest/v1/user_consents?on_conflict=user_id,legal_document_version_id
Prefer: resolution=ignore-duplicates
[{"user_id": "<auth.uid()>", "legal_document_version_id": "<current version id>"}]
```

In `supabase_flutter` that is
`upsert(rows, onConflict: 'user_id,legal_document_version_id', ignoreDuplicates: true)`.

## Programme-day workout summary and workouts containing an exercise (SF2b)

Added in 1.2.2 (DEF-13 and DEF-08 of the field audit; D-028). Both reads were executed over PostgREST
on the development project (27 migrations, six published programmes, 53 days) as an onboarded
synthetic guest, exactly as `SupabaseBackend` sends them, and the guest was deleted afterwards
(`docs/handoffs/evidence/sf2b/`).

**Day workout summary.** The `days` embed of the catalog and schedule reads names each day's workout
release, with its title, duration and an item count, so a schedule row reads "Full body A · 17 min
· 8 exercises" instead of "Week 1 · Day 1". `program_days` reaches `workout_releases` by one foreign
key, but the embed names it anyway (`program_days_workout_release_id_fkey`), per the Conventions
rule for embeds of release tables. The locale filter on the nested translations follows the alias
path:

```text
GET /rest/v1/program_enrollments
  ?select=id,status,started_on,
    release:program_releases(id,status,duration_weeks,sessions_per_week,difficulty,
      translations:program_translations(title,description),
      days:program_days(id,week_number,day_number,workout_release_id,
        workout:workout_releases!program_days_workout_release_id_fkey(estimated_duration_seconds,
          translations:workout_release_translations(title),
          blocks:workout_blocks(items:workout_items(count)))))
  &status=eq.active
  &program_releases.program_translations.locale=eq.en
  &release.days.workout.translations.locale=eq.en
  &release.days.order=week_number.asc,day_number.asc
```

The catalog list adds the same `workout:...` embed to `days:program_days(...)` with
`days.workout.translations.locale=eq.<l>`. One day of the answer (`en`):

```json
{"id": "82000000-0000-4000-8000-000000000001", "week_number": 1, "day_number": 1,
 "workout_release_id": "71000000-0000-4000-8000-000000000001",
 "workout": {"estimated_duration_seconds": 1020,
             "translations": [{"title": "Full body A"}],
             "blocks": [{"items": [{"count": 3}]}, {"items": [{"count": 4}]}, {"items": [{"count": 1}]}]}}
```

`workout_items(count)` is PostgREST's embedded count: one `[{"count": n}]` per block, which the client
sums (here 8, equal to the items of the full workout read of the same release). The exercise count
is the number of workout items, not of distinct exercises. `estimated_duration_seconds` is nullable
in the schema; the client omits the duration when it is null. All 53 development days carried a
title, a duration and a count in both locales. The whole-history `day:program_days(...)` embed does
**not** gain the summary; a reader must treat `workout` as optional.

**Workouts containing an exercise release (D-028).** The exercise detail's one action lists the
published workout releases whose items use the exercise release. Both embeds on the path to the
item are `!inner`, so the item filter selects the parent workout releases (the goal-filter rule of
1.0.4); the `days` embed names the published programme releases that schedule each workout, its own
`!inner` filter narrowing the days only:

```text
GET /rest/v1/workout_releases
  ?select=id,estimated_duration_seconds,
    translations:workout_release_translations(title),
    blocks:workout_blocks!inner(items:workout_items!inner(id)),
    days:program_days(program_release_id,program:program_releases!inner(status))
  &status=eq.published
  &blocks.items.exercise_release_id=eq.<exercise release id>
  &translations.locale=eq.en
  &days.program.status=eq.published
  &order=id.asc
  &offset=0&limit=50
Prefer: count=exact
```

`id.asc` is a total order (the page is at most 50 rows; the development catalog has 11 workouts).
Answers seen: `200` with `Content-Range: 0-8/9` for an exercise used by nine workouts, `0-0/1` for one
used once, `*/0` and `[]` for an unknown id; an anon call answers `401 42501`. Example row:

```json
{"id": "71000000-0000-4000-8000-000000000002", "estimated_duration_seconds": 960,
 "translations": [{"title": "Full body B"}],
 "blocks": [{"items": [{"id": "73000000-0000-4000-8000-000000000007"}]}],
 "days": [{"program_release_id": "81000000-0000-4000-8000-000000000001", "program": {"status": "published"}},
          {"program_release_id": "81000000-0000-4000-8000-000000000002", "program": {"status": "published"}}]}
```

A workout that is also a free workout is not marked here: the client matches the row against its
own `free_workout_listings` read (and the active schedule) to decide where the row leads. The read
never states entitlement; `start_workout`/`start_free_workout` stay the authority.

## Named alternatives (SF2c)

Added in 1.2.3 (DEF-07 of the field audit). **Decision SF2c-D01: one embed, not a second read.** The
alternative exercise is reached through `exercise_alternatives_alternative_exercise_id_fkey`, and its
release through `exercise_releases_exercise_id_fkey`: `exercise_alternatives` makes `exercises` and
`exercise_releases` a many-to-many as well as the direct foreign key, so both hints are required. The
nested release selects the catalog row plus the detail translations, so it decodes as the same
release model and can replace the prescribed exercise in the player. Only a `published` release is
kept — the only kind `start_workout` step 8 accepts — and an exercise has at most one
(`exercise_releases_one_published_uidx`). The existing grants and policies cover every table
(`exercises`, `exercise_releases`, `exercise_translations` and the catalog embeds are readable when
the release is not a draft); no grant or policy change.

```text
GET /rest/v1/exercise_releases
  ?select=id,exercise_id,release_number,difficulty,
    translations:exercise_translations(name,summary,instruction_steps,coaching_cues),
    alternatives:exercise_alternatives(sort_order,alternative_exercise_id,
      alternative:exercises!exercise_alternatives_alternative_exercise_id_fkey(slug,
        releases:exercise_releases!exercise_releases_exercise_id_fkey(id,exercise_id,release_number,difficulty,
          translations:exercise_translations(name,summary,instruction_steps,coaching_cues),
          <the catalog embeds: exercise, muscles, equipment, media>))),
    <the catalog embeds>
  &id=eq.<exercise release id>
  &exercise_translations.locale=eq.en
  &alternatives.alternative.releases.status=eq.published
  &alternatives.alternative.releases.translations.locale=eq.en
  &alternatives.order=sort_order.asc
```

The workout read (`workout_releases` by id) carries the same `alternatives:...` embed inside each
item's `exercise:exercise_releases(...)` embed, with the filters and order on the path
`blocks.items.exercise.alternatives.…` (`…alternative.releases.status=eq.published`,
`…alternative.releases.translations.locale=eq.<l>`, `blocks.items.exercise.alternatives.order=sort_order.asc`).
One alternative of the answer (`en`, bodyweight squat `61000000-…-0001`; catalog embeds shortened):

```json
{"sort_order": 1, "alternative_exercise_id": "60000000-0000-4000-8000-000000000003",
 "alternative": {"slug": "glute-bridge",
   "releases": [{"id": "61000000-0000-4000-8000-000000000003",
                 "exercise_id": "60000000-0000-4000-8000-000000000003", "release_number": 1,
                 "difficulty": "beginner", "exercise": {"slug": "glute-bridge"},
                 "translations": [{"name": "Glute bridge", "summary": "…", "instruction_steps": ["…"], "coaching_cues": ["…"]}],
                 "muscles": ["…"], "equipment": [], "media": ["…"]}]}}
```

Semantics: an alternative whose exercise has no published release arrives with `releases: []` (or,
if the exercise has only drafts, without the row at all) and the client neither names nor offers it.
The substitution payload is `{"workout_item_id": <item>, "exercise_id": <alternative_exercise_id>,
"reason": "user_choice"}`; the server answers the item's `exercise_release_id` as the published
release above (seen live: item `73000000-…-0064`, prescribed `61000000-…-0001`, effective
`61000000-…-0003`, `substitution_reason` `user_choice`, the same on a replay of the client id and on
`start_free_workout`); a non-alternative answered `422 SUBSTITUTION_INVALID` with `{"index": 1,
"reason": "not_a_published_alternative"}`. Answers seen: `200` with `Content-Range: 0-0/1` for both
reads in both locales; anon `401 42501`. Transcript and the decoded comparison with the mock:
`docs/handoffs/evidence/sf2c/`.

## Bodyweight load (SF3-A3)

Added in 1.2.4. The player hides its load (kg/lb) input, and sends no `load_kg`, for a set of an
exercise with no external load. The rule is a **client display decision**, not a server one:
`record_set_logs.load_kg` stays optional 0-1000 either way (`rpc-workout-runtime.v1.md`), and this
session confirmed on development that a bodyweight set (no `load_kg`) and a loaded set (with one) are
both accepted and stored exactly as sent (`docs/handoffs/evidence/sf3-a3/`).

`ExerciseReleaseSummary.hasExternalLoad` reads the item's own `equipment` embed: an exercise with no
equipment, or only equipment from a fixed no-load set (`mat`, `chair`, `bench`, `pull_up_bar`,
`resistance_band`, `jump_rope` — none of these carries a selectable kg/lb value), is bodyweight; any
other code (for example `dumbbells`, `kettlebell`) implies a load. A substituted item (SF2c) follows
the **substitute's** equipment, because the player replaces the whole `ExerciseReleaseSummary` on
substitution and the rule reads whichever one is currently effective.

## Program release entitlement requirements (SE1c)

Added in 1.2.1, closing a backend follow-up from the SP1 handoff: the client decides which programme
**release** needs Premium by reading this table directly; `program_releases` itself carries no
requirement column (schema: [data model](../../docs/architecture/DATA_MODEL.md)
`program_release_entitlements`). SP1 already sends this exact read, undocumented
(`SupabaseBackend.fetchGatedProgramReleaseIds`); this section specifies it.

```text
GET /rest/v1/program_release_entitlements
  ?select=program_release_id
```

- RLS: `program_release_entitlements_select_authenticated` grants `SELECT` to role `authenticated`
  with no owner filter — every signed-in session reads every row, a guest included (ADR-0008 §2: a
  guest runs as `authenticated`). `anon` (no session) has no grant on the table at all and gets
  `401 42501`. The table has no client write grant on any Data API role (`T-021`); a direct insert as
  an authenticated caller gets `403 42501` too — the read is the only client-visible operation.
- **Ordering / total order:** none is sent and none is needed. `program_release_id` is the table's
  primary key (at most one requirement row per release, data model `S04-D13`), and the client reduces
  the result to a membership set (a release id present means gated; absent means free, ADR-0009 §1),
  so row order is irrelevant to the caller. `range(0, 49)` (the same page size the other unpaged reads
  use, e.g. the Discover list in 1.1.0) is enough while the catalog stays small; revisit only if the
  number of gated releases ever approaches 50.
- The definition key (`entitlement_definitions.key`) is **not** read: the only entitlement in use is
  `premium` (content 1.2.0, ADR-0009 §3), so presence in the set already answers "gated or free". A
  future client that must distinguish entitlement types can add
  `entitlement:entitlement_definitions(key)` with the same filtered-embed shape `free_workout_listings`
  already uses (1.1.0); that shape is not exercised here because nothing needs it yet.
- Example response (the four Premium programme releases of content 1.2.0, ADR-0009 §3):

```json
[
  {"program_release_id": "81000000-0000-4000-8000-000000000003"},
  {"program_release_id": "81000000-0000-4000-8000-000000000004"},
  {"program_release_id": "81000000-0000-4000-8000-000000000005"},
  {"program_release_id": "81000000-0000-4000-8000-000000000006"}
]
```

- Proven on the development project `<dev-project-ref>` on 2026-10-21 (SE1c) with a synthetic
  anonymous guest and a synthetic permanent user (both deleted afterwards): both read `200` with the
  same four rows; a call with no session (`anon`) got `401 42501`; a guest's direct insert got
  `403 42501` (read-only reaffirmed). No migration, grant, policy or seed row changed — the policy and
  the four rows already existed (SE1b). Evidence:
  [postgrest-live.txt](../../docs/handoffs/evidence/se1c/postgrest-live.txt).

## Own premium state (SE1, frontend review required)

Added in 1.0.6 for ADR-0009 (D-030) and the `SP1` paywall. **Status: proposed by the backend lane;
frontend review required** at SP1's start, recorded in its handoff. The client reads, it never grants
(ADR-0005): no Data API role can insert, update or delete a grant (`T-020`, `T-144`, `T-157`).

```text
GET /rest/v1/user_entitlement_grants
  ?select=source_type,source_reference,valid_from,valid_until,revoked_at,entitlement_definitions!inner(key)
  &entitlement_definitions.key=eq.premium
  &revoked_at=is.null
  &order=valid_until.desc.nullsfirst
```

- RLS returns the caller's own rows only (`user_entitlement_grants_select_own`); a guest is
  `authenticated` and reads the same way, but no grant is ever issued to a guest, so it reads `[]`.
  An anon call answers `401 42501`.
- **Effective premium** = at least one returned row with `valid_from <= now` and
  (`valid_until` null or `valid_until > now`). This is the same predicate as
  `private.has_effective_entitlement`, which the RPCs enforce; the client result is display state
  only, and `enroll_in_program`/`start_workout` still answer `PT403 ENTITLEMENT_REQUIRED` when the
  server disagrees (for example a stale device clock). Evaluate `now` with the server-trusted time the
  app already uses for other windows when one is available; otherwise the device clock, and treat an
  `ENTITLEMENT_REQUIRED` answer as authoritative and re-read.
- **Founders' membership** = the effective row with `source_type = 'promotion'` and
  `source_reference = 'founders-v1:' || <auth.uid()>`. Its `valid_until` is the end date for the
  status card and the 7-day pre-expiry notice (ADR-0009 §5 rule 5). `valid_until - valid_from` is
  3 calendar months unless the operator changed `founders_grant_months`; never hard-code the length.
- A guest that links an identity inside the window is granted by a trigger in the same transaction as
  the link, so the read after the link already returns the row; the scheduled reconciliation
  (every 15 minutes) repairs a missed grant, so a re-read on resume is enough — no polling loop.
- `free_access_state.free_access_until` (S17) is a separate, global switch and stays null at launch
  (ADR-0009 §1). Premium access is "effective premium **or** an active free-access period".
- Proven on the development project on 2026-10-21 (SE1): a permanent account created through the
  GoTrue admin API inside a test window received one `promotion` grant spanning 92 days and read it
  back by this query (`200`, one row, `key = premium`, `revoked_at` null); its direct insert into
  `user_entitlement_grants` answered `403 42501`; an anonymous sign-up read `200 []` and was not
  granted; the same guest, made permanent through GoTrue, was granted at once. Evidence:
  `docs/handoffs/evidence/se1/`.

## Parity server support (BEP1, RFC-0007)

Migrations `20261024120001`..`20261024120004` (RFC-0007 §C, D-049). Every example below was executed on
development on 2026-10-23 (UTC) with synthetic users' own JWTs, all deleted afterwards through
`delete_my_account` ([transcript](../../docs/handoffs/evidence/bep1/postgrest-live.txt), 39/39 checks).

**Weight and height, one row per local day.** `local_date` is derived by a trigger from `measured_at` in the
owner's `profiles.timezone` (`Asia/Riyadh` when there is no profile), the same rule as
`finished_local_date` and the streak. It is readable but in neither write grant. The log is an upsert on the
day key; PostgREST updates only the columns named in `columns`, so a weight and a height of one day merge:

```text
POST /rest/v1/body_measurements?on_conflict=user_id,local_date&columns=user_id,client_measurement_id,measured_at,weight_kg
Prefer: resolution=merge-duplicates,return=representation
[{"user_id":"<uid>","client_measurement_id":"<uuid>","measured_at":"2026-10-23T23:12:09Z","weight_kg":72.5}]
-> 201 [{"id":"…","local_date":"2026-10-24","weight_kg":72.50,"height_m":null,…}]      (first value of the day)

POST /rest/v1/body_measurements?on_conflict=user_id,local_date&columns=user_id,client_measurement_id,measured_at,height_m
Prefer: resolution=merge-duplicates,return=representation
[{"user_id":"<uid>","client_measurement_id":"<uuid>","measured_at":"2026-10-23T23:13:09Z","height_m":1.78}]
-> 200 [{"id":"<same id>","local_date":"2026-10-24","weight_kg":72.50,"height_m":1.780,…}]  (merged into the day)
```

An identical replay answers `200` with the same row and values (idempotent). The status is `201` when the
upsert inserted and `200` when it merged; treat both as success. The conflict update carries the sent
`client_measurement_id` and `measured_at`, so the row keeps the latest write's id and instant.

Reads (owner rows only): the weight series, then the current height. BMI stays client-side (`weight_kg / height_m²`).

```text
GET /rest/v1/body_measurements?select=id,local_date,measured_at,weight_kg,height_m&weight_kg=not.is.null&order=local_date.asc,id.asc
GET /rest/v1/body_measurements?select=height_m,local_date&height_m=not.is.null&order=local_date.desc,id.asc&limit=1
```

Clearing one value: `PATCH /rest/v1/body_measurements?id=eq.<id>` with `{"weight_kg": null}` (`200`); when the
row would hold no measurement the check answers `400 23514` and the client **deletes** the row instead
(`DELETE …?id=eq.<id>`, allowed without the health notice). Waist and body fat keep their columns; no client
writes them.

| Case | Answer |
|---|---|
| guest (ADR-0008 §2), no in-force health notice (1.4.0), `user_id` of another user, a client `local_date` in an insert or a patch | `403 42501` |
| `measured_at` more than 10 minutes after the server's `now()`, or before `2000-01-01` | `422` `INVALID_ARGUMENT`, `details` `{"field":"measured_at"}` |
| a patch leaving no measurement in the row | `400 23514` |
| a second same-day insert **without** `on_conflict` (the one behaviour change, RFC-0007 §D.6) | `409 23505` |

**First day of the week.** `profiles.week_starts_on` (ISO 1–7, default 1) is written in the onboarding profile
upsert and edited in Settings (`PATCH /rest/v1/profiles?user_id=eq.<uid>` `{"week_starts_on": 6}`); it moves
`metrics_weekly_goal.week_start` ([metrics](metrics.v1.md) 1.2.0). `0` or `8` answers `400 23514`.

**Listings: area and exercise count.** The Discover list gains `area` and, per release, the 1.2.2 count embed;
the client sums the item counts (the reference's "N exercises" counts list rows). An area tab adds
`area=eq.<value>`:

```text
GET /rest/v1/free_workout_listings
  ?select=workout_id,focus,difficulty,sort_order,area,entitlement:entitlement_definitions(key),
    workout:workouts(slug,releases:workout_releases(id,estimated_duration_seconds,
      translations:workout_release_translations(locale,title),blocks:workout_blocks(items:workout_items(count))))
  &workout.releases.status=eq.published
  &workout.releases.translations.locale=eq.ar
  &order=focus.asc,difficulty.asc,sort_order.asc
  [&area=eq.abs]
```

On development after CNT2: 26 listed rows, 11 with `area` null and three in each of the five areas; `area=eq.abs`
answers the three abs workouts, each with one published release and a positive count. `anon` is `401 42501`;
clients still cannot write the table.

**Whole-history read (RFC-0007 §D.3).** The 1.1.0 read names `active_duration_seconds` (for time and the
RFC-0006 §B.4 calorie estimate) and the release's `workout_id` (to match a listing for "Last time"):

```text
GET /rest/v1/workout_sessions
  ?select=id,client_session_id,enrollment_id,program_day_id,status,started_at,finished_at,
    finished_local_date,active_duration_seconds,
    day:program_days(id,week_number,day_number,workout_release_id),
    workout_release:workout_releases(id,workout_id,translations:workout_release_translations(locale,title))
  &workout_release.translations.locale=eq.ar
  &order=started_at.desc,id.asc
```

No grant, policy or schema change: both columns were already readable by the owner.

Fixture (synthetic ids):

```json
{"id": "d1000000-0000-4000-8000-000000000001", "local_date": "2026-10-24", "measured_at": "2026-10-23T23:12:09+00:00",
 "weight_kg": 72.5, "height_m": 1.78}
```

## Custom workouts (CW1a, RFC-0008)

Migrations `20261029120001_custom_workouts.sql` (+ `…120002` lint fix, `…120003` index); library content
`backend/content/custom-library.v1.json` 1.0.0 (29 entries: content 1.1.0 minus `kettlebell-swing`; unapproved
until the coach signs, CNT1). Every example below was executed on development on 2026-10-29 (UTC) with synthetic
users' own JWTs, all deleted afterwards ([transcript](../../docs/handoffs/evidence/cw1a/postgrest-live.txt), 39/39
checks).

**The library** (`custom_library_entries`, RLS: listed rows to `authenticated`, guests included; `anon` `401`).
Keyed by the stable exercise id; the embed resolves the exercise's published release with the catalog row shape of
"Catalog list" above:

```text
GET /rest/v1/custom_library_entries
  ?select=exercise_id,library_kind,default_target_kind,default_target,recommended_rank,
    exercise:exercises(slug,releases:exercise_releases!exercise_releases_exercise_id_fkey(id,difficulty,
      translations:exercise_translations(name,summary),
      muscles:exercise_muscles(role,muscle_group:muscle_groups(code,sort_order)),
      equipment:exercise_equipment(requirement,equipment:equipment(code)),
      media:exercise_media(media_role,asset:media_assets(storage_provider,object_path,placeholder_key,media_kind,mime_type))))
  &exercise.releases.status=eq.published
  &exercise.releases.translations.locale=eq.ar
  &order=recommended_rank.asc.nullslast,exercise_id.asc
-> 200, 29 rows: the six ranked entries first (1..6), then the rest; each embeds exactly one published release
```

- `library_kind` is `training`, `warmup` or `stretch` (enum `custom_library_kind`); content 1.0.0 lists two
  warm-ups (`jumping-jack`, `high-knees`) and no stretch, so the client hides type chips with no entry.
- `default_target_kind` is `reps` (1–100) or `duration` (5–600 s); `default_target` is the row's `x10` /
  `00:20`. `recommended_rank` (unique, nullable) orders the «مستحسن» section; null = only under «الكل».
- An unlisted entry is invisible here but kept, so an offline run started before the unlisting still lands.
- **Area** is derived by the client from the release's first primary muscle (role `primary`, lowest
  `muscle_group.sort_order`); a code missing from the table lands under "all" only; only areas with an entry
  show a tile (RFC-0008 §B.4):

  | Area | Primary muscle codes |
  |---|---|
  | `abs` | `core`, `obliques` |
  | `chest` | `chest` |
  | `arm` | `biceps`, `triceps` |
  | `back` | `back`, `lats`, `upper_back`, `lower_back` |
  | `shoulder` | `shoulders` |
  | `legs` | `quadriceps`, `hamstrings`, `calves`, `adductors`, `hip_flexors` |
  | `glutes` | `glutes`, `glute_medius` |
  | (none; "all" only) | `full_body` and any other code |

  `obliques`, `lats`, `upper_back`, `lower_back`, `adductors`, `hip_flexors` and `glute_medius` are RFC-0001's
  proposed codes, not yet in the database; mapping them now means a later content release needs no client change.

**Definitions** (`custom_workouts` + `custom_workout_items`, owner-only):

```text
GET /rest/v1/custom_workouts
  ?select=id,name,rest_seconds,revision,updated_at,
    items:custom_workout_items(sort_order,exercise_id,target_kind,target_value)
  &order=updated_at.desc,id.asc&items.order=sort_order.asc
-> 200 [{"id":"466da4ad-…","name":"تمريني الصباحي","rest_seconds":20,"revision":2,"updated_at":"…",
         "items":[{"sort_order":1,"exercise_id":"60000000-…-0004","target_kind":"duration","target_value":20},
                  {"sort_order":2,"exercise_id":"60000000-…-0011","target_kind":"duration","target_value":45}]}]

DELETE /rest/v1/custom_workouts?id=eq.<id>
Prefer: return=minimal
-> 204 (and 204 again: a second delete removes zero rows; another user's id removes zero rows)
```

Another user's definitions read as zero rows; a direct insert answers `403 42501`. Create and edit with
`save_custom_workout` only. Deleting a definition keeps its history: the session's `custom_workout_id` becomes
null (`on delete set null`), its `custom_title` and snapshot stay.

**History and resume.** The `workout_sessions` selects gain `custom_workout_id,custom_title`; for a custom session
`workout_release` (and `enrollment_id`, `program_day_id`) are null:

```text
GET /rest/v1/workout_sessions?select=id,status,started_at,active_duration_seconds,enrollment_id,custom_workout_id,custom_title,
    workout_release:workout_releases(id,workout_id,translations:workout_release_translations(locale,title))
  &workout_release.translations.locale=eq.ar&order=started_at.desc,id.asc
-> 200 [{"status":"completed","enrollment_id":null,"custom_workout_id":"466da4ad-…","custom_title":"تمريني الصباحي",
         "workout_release":null, …}]
```

A session is **custom** exactly when `custom_title` is not null (`workout_sessions_kind_ck`: a release and no custom
columns, or no release, a title and no enrolment). Its `session_exercises` rows have `workout_item_id` null and
`prescription.origin = "custom"` ([rpc-workout-runtime.v1.md](rpc-workout-runtime.v1.md) 1.4.0).

## Content schema v2 (CNT3a, RFC-0001)

Migrations `20261029180001`..`20261029180004` (RFC-0001 §A–§D and §F with the RFC-0009 §C.1 amendments 1–3,
accepted as D-056). All of it is published catalog data, with the same RLS as the other exercise children: rows of
a non-draft release to `authenticated` (guests included), `anon` `401`, and no client write (`403` `42501`). Every
field belongs to the release, so it never changes after publication; a correction is a new release. Every example
below was executed on development on 2026-10-29 (UTC) with a synthetic guest's own JWT, deleted afterwards
([transcript](../../docs/handoffs/evidence/cnt3a/postgrest-live.txt), 13/13 checks).

| Field | Where | Meaning |
|---|---|---|
| `impact` | `exercise_releases` | `none`, `low`, `high`; `high` = both feet leave the floor |
| `noise` | `exercise_releases` | `quiet`, `moderate`, `loud`; `loud` = audible to a downstairs neighbour |
| `space` | `exercise_releases` | `mat`, `two_metres`, `large` |
| `per_side` | `exercise_releases`, `workout_items` | the target is done on each side; on an item it is authoritative for the prescription |
| `pregnancy_safe` | `exercise_releases` | `null` = **not reviewed** (every 1.1.0 release); only a physiotherapist review sets `true`/`false`. It describes the exercise, never a user; a client must never present `null` as safe |
| `joint` | `exercise_joint_loads` | `knee`, `hip`, `ankle`, `lower_back`, `shoulder`, `wrist`, `neck`; no row = no notable joint stress |
| `relation_kind` | `exercise_relations` | `regression` (easier), `progression` (harder), `no_equipment_swap`, `joint_friendly_swap`, `similar`; a pair may carry several kinds; `sort_order` orders within a kind |
| `breathing_cue` | `exercise_translations` | one line, at most 200 characters, or null |
| `common_mistakes`, `search_aliases` | `exercise_translations` | text arrays, at most 5 each, `[]` when absent |
| `coach_reviewed_by`/`_at`, `physio_reviewed_by`/`_at` | `exercise_translations` | review provenance; null = not reviewed (AI-drafted content on development) |
| `target_rpe` | `workout_items` | effort ceiling 1–10, null = none |

The 1.1.0 releases on development were backfilled from a mapping in the migration (DATA_MODEL "CNT3a
implementation notes"). Their tags and joint loads are AI-drafted and unreviewed until CNT6 re-releases them as
release 2, and their untyped alternatives became `similar` relations in the same order. `exercise_alternatives`
keeps working unchanged for 1.0.x readers and for `start_workout`'s substitution rule: the import writes it as the
distinct union of the release's relations, ordered by kind and then `sort_order`. Only a later major version drops
it, after the client reads `exercise_relations`.

**The exercise read with the new embeds** (one release shown, ids shortened):

```text
GET /rest/v1/exercise_releases?select=id,difficulty,impact,noise,space,per_side,pregnancy_safe,
    exercises!exercise_releases_exercise_id_fkey(slug),
    exercise_translations(locale,name,breathing_cue,common_mistakes,search_aliases,coach_reviewed_by,physio_reviewed_by),
    exercise_joint_loads(joint),exercise_relations(relation_kind,sort_order,related_exercise_id)
  &status=eq.published&exercises.slug=eq.forward-lunge&exercises=not.is.null
-> 200 [{"difficulty": "beginner", "impact": "low", "noise": "quiet", "space": "two_metres", "per_side": true,
         "pregnancy_safe": null, "exercises": {"slug": "forward-lunge"},
         "exercise_translations": [{"locale": "ar", "breathing_cue": null, "common_mistakes": [], "search_aliases": [],
                                    "coach_reviewed_by": null, "physio_reviewed_by": null, ...}, ...],
         "exercise_joint_loads": [{"joint": "knee"}],
         "exercise_relations": [{"relation_kind": "similar", "sort_order": 1, "related_exercise_id": "…"}, ...]}]
```

**Filters** (the home filters RFC-0001 exists for):

```text
no jumping, quiet:  GET /rest/v1/exercise_releases?select=id&status=eq.published&impact=neq.high&noise=eq.quiet
knee-friendly:      GET /rest/v1/exercise_releases?select=id,exercise_joint_loads(joint)&status=eq.published
                        &exercise_joint_loads.joint=eq.knee&exercise_joint_loads=is.null
small space:        ...&space=eq.mat
```

The knee anti-join returns every published release without a `knee` row (21 of 30 on development). Development
has three `high` releases: jumping-jack, high-knees and jump-rope-basic-bounce.

**Items.** `per_side` and `target_rpe` are plain `workout_items` columns, so adding them to the existing workout
read's item embed is enough. A started session carries both in `prescription.item` (snapshot version 3,
[rpc-workout-runtime](rpc-workout-runtime.v1.md) 1.5.0).

**Muscle codes.** `obliques`, `hip_flexors`, `adductors`, `glute_medius`, `lats`, `upper_back`, `lower_back`,
`forearms` and `neck` follow the eleven launch codes (`sort_order` 12–20, with Arabic and English labels). `back`
stays active as the parent code (RFC-0001 Q-4).

## Content parity at scale (CNT3b, RFC-0009)

Migrations `20261029200001`..`20261029200009` (RFC-0009 M2–M9 and a policy merge, accepted as D-056). Every new
table is published catalog or curation: `authenticated` (guests included) reads the listed rows, `anon` gets `401`,
and no client role writes (`403` `42501`). Curation rows change without a release; content releases stay immutable.
On development every new table is **empty until CNT6** imports the v2 content; a client must render an empty read
with its built-in fallback (RFC-0009 §C.3.4). The reads below were executed on 2026-10-29 (UTC) with a synthetic
guest's own JWT, deleted afterwards ([transcript](../../docs/handoffs/evidence/cnt3b/postgrest-live.txt), 24/24).

**Library area and both defaults** (M3). The 1.6.0 area table becomes a fallback for a row without `library_area`
(none after M3). A tile filter is `library_area=eq.<exercise_area>`; the reps/time switch reads `default_reps` or
`default_duration_seconds`, and `default_target_kind`/`default_target` keep naming the default mode:

```text
GET /rest/v1/custom_library_entries
  ?select=library_kind,library_area,default_target_kind,default_target,default_reps,default_duration_seconds,
    exercise:exercises(slug,media_key)
  &library_area=eq.chest&order=recommended_rank.asc.nullslast,exercise_id.asc
-> 200 [{"library_kind":"training","library_area":"chest","default_target_kind":"reps","default_target":10,
         "default_reps":10,"default_duration_seconds":null,"exercise":{"slug":"push-up","media_key":"ex-0002"}}, ...]
```

`exercise_area` is `abs`, `chest`, `back`, `arm`, `shoulder`, `leg`, `glute` (the seven tiles) and `full_body` (shown
under "all" only). A null default means "not authored yet"; the client then derives the other mode as before.

**Search** (M9). `exercise_translations.search_text` is the normalised name, summary and search aliases. The client
normalises the query with the **same rule** and filters with `ilike` (the 1.0.3 escaping rule applies):

1. lower-case;
2. remove tashkīl (U+064B–U+065F, U+0670) and tatweel (U+0640);
3. أ, إ, آ → ا; ى → ي; ة → ه;
4. collapse runs of whitespace to one space and trim.

```text
GET /rest/v1/exercise_translations?select=name,search_text,exercise_release_id&locale=eq.ar
  &search_text=ilike.*<normalised query>*
-> 200 [{"name":"سكوات بوزن الجسم","search_text":"سكوات بوزن الجسم تمرين اساسي للجزء السفلي يبني قوه الفخذين والارداف بلا معدات."}, ...]
   (content 1.1.0 has no aliases; from v2 the aliases follow the summary)
```

Workouts and programmes keep `title.ilike` on their translations; the client merges the three lists (RFC-0009 §C.3.5).

**Topics** (M4). `free_workout_listing_topics(workout_id, topic)`; `workout_topic` is `fat_burn`,
`muscle_building`, `keep_fit`, `hiit`, `warm_up`, `stretch`, `mobility`. "With equipment" (an item's exercise has
`required` equipment) and "quick" (`estimated_duration_seconds <= 600`) are derived by the client, never stored.

```text
GET /rest/v1/free_workout_listings?select=workout_id,focus,difficulty,sort_order,area,topics:free_workout_listing_topics(topic)
  &order=focus.asc,difficulty.asc,sort_order.asc
GET /rest/v1/free_workout_listing_topics?select=workout_id&topic=eq.fat_burn
```

**Programme families** (M5). `program_listings(program_id, family_key, level, focus, map_style, sort_order)`: one
programme per `(family_key, level)`; `level` equals the programme's difficulty; `map_style` is `week_grid` or
`day_list`. The list order is `sort_order`; the goal tabs read the programme release's `goal`; the "full body" tab is
`focus=eq.full_body`. A family with one level shows no selector. Switching level uses `leave_program` then
`enroll_in_program` with the sibling's published release (RFC-0009 §C.3.3; no new RPC).

```text
GET /rest/v1/program_listings?select=family_key,level,focus,map_style,sort_order,
    program:programs(slug,releases:program_releases(id,difficulty,goal:goals(code),translations:program_translations(locale,title)))
  &program.releases.status=eq.published&order=sort_order.asc
```

**Sections** (M6). `content_sections(id, key, surface, layout, sort_order, parent_section_id)`, with
`content_section_translations(locale, title, subtitle)` and `content_section_items(sort_order, workout_id | program_id |
workout_area)`. `section_surface` is `home`, `discover`, `search`, `topic`; `section_layout` is `banner`, `carousel`,
`rows`, `grid`, `tiles`, `tabs`, `card`. A child section (one level) sits under a `tabs` parent. The client renders
by `layout` in `sort_order`, hides an item whose workout or programme is not listed, hides a section with no
visible item, and falls back to its built-in sections when the read is empty or fails.

```text
GET /rest/v1/content_sections?select=id,key,layout,sort_order,parent_section_id,
    translations:content_section_translations(locale,title,subtitle),
    items:content_section_items(sort_order,workout_id,program_id,workout_area)
  &surface=eq.discover&order=sort_order.asc&items.order=sort_order.asc
```

**Media keys and slots** (M7). `exercises.media_key` (`ex-NNNN`) never changes. `exercise_media_slots(exercise_id,
model_variant, media_role, media_asset_id, approved_at)` binds an approved proprietary file to the **stable
exercise**, not a release, so a new video creates no release; `model_variant` is `neutral`, `male`, `female`. The
client resolves media in this order: an approved slot for the viewer's variant (kept on the device), then the
`neutral` slot, then the release's `exercise_media` placeholder. A variant with a `primary_video` always has a
`poster`. The Storage path of a slotted file is `exercises/<media_key>/<variant>/<media_role>-vNN.<ext>`, readable
while the exercise has a published release.

```text
GET /rest/v1/exercise_media_slots?select=model_variant,media_role,asset:media_assets(object_path,media_kind,mime_type)
  &exercise_id=eq.<id>
-> 200 [] on development (no slot is bound before ART2/SF4i)
```

Placeholders: a v2 release's single placeholder is keyed `placeholder_<library_area>_<library_kind>` (24 generic
figures); the 30 per-slug keys keep resolving until their release 2. Map any unknown key to one neutral figure.

## Personal-plan listing markers (PI1a, RFC-0010)

Migration `20261029230001` (RFC-0010 §G.1 on RFC-0009 §C.3.3; D-057). `program_listings.personal_level` (`fitness_level`)
and `personal_focus` (`workout_focus`: `full_body`, `core`, `upper_body`, `lower_body` in content 2.1.0) are both
null on a programme of the challenge list and both set on a **personal-plan template**; each pair occurs at most once.
The 12 templates of the `personal-plan` family (3 levels × 4 focus groups) share one `family_key`, four per level,
so the "one programme per `(family_key, level)`" rule of 1.8.0 now holds for **unmarked** rows only. RLS, grants and
errors are unchanged: `authenticated` (guests included) reads listed rows, `anon` gets `401`, no client writes (`403`).

**The challenge catalog** (and every level selector or tab built from it) adds `personal_level=is.null`:

```text
GET /rest/v1/program_listings?select=family_key,level,focus,map_style,sort_order,
    program:programs(slug,releases:program_releases(id,difficulty,goal:goals(code),translations:program_translations(locale,title)))
  &personal_level=is.null&program.releases.status=eq.published&order=sort_order.asc
-> 200, 26 rows on development, none in the family personal-plan
```

**Programme search** (RFC-0009 §C.3.5, `title.ilike` on the translations) reads only listed, unmarked programmes. The
`!inner` listing embed drops a programme with no listed row (an unlisted or a never-listed programme) and a template:

```text
GET /rest/v1/program_releases?select=id,program:programs!inner(slug,listing:program_listings!inner(personal_level)),
    translations:program_translations!inner(title)
  &status=eq.published&program.listing.personal_level=is.null
  &translations.locale=eq.<l>&translations.title=ilike.*<q>*
```

**The "Customised for you" lookup** (PLN1's rule output `(level, focus)`, RFC-0010 §G.1) reads one row by its pair; an
empty answer means "no listed template", and PLN1 applies its fallbacks (same level at `full_body`, then beginner
`full_body`, then the Q-8 challenge). A section item or a deep link never names a template; the client shows one only
as the selected card.

```text
GET /rest/v1/program_listings?select=personal_level,personal_focus,map_style,
    program:programs(slug,releases:program_releases(id,difficulty))
  &program.releases.status=eq.published&personal_level=eq.intermediate&personal_focus=eq.lower_body
-> 200 [{"personal_level":"intermediate","personal_focus":"lower_body","map_style":"week_grid",
         "program":{"slug":"personal-plan-intermediate-lower-body","releases":[{"id":"…","difficulty":"intermediate"}]}}]
```

Enrolment is the existing `enroll_in_program` with that published release (RFC-0010 §G.1; nothing new is stored).
Executed on 2026-10-29 (UTC) with a synthetic guest's own JWT, deleted afterwards
([transcript](../../docs/handoffs/evidence/pi1a/postgrest-live.txt), 15/15): 38 listed rows, 26 in the catalog read,
12 distinct pairs, one row for the lookup, a template title reached by the 1.9.0 search and not by the 1.10.0 search,
`anon` `401`, a guest's `PATCH` `403`.

## Stored hold flag (CNT8, D-058)

Migration `20261030140001` (D-058, an RFC-0009 amendment accepted 2026-10-30 from CNT7-D01). `exercise_releases.hold`
is `boolean not null default false`: `true` marks a static hold, which the player times in seconds and never uses as a
warm-up. It is written by `private.import_exercise_catalog()` from the shard's `hold` and is part of the release
fingerprint, so changing it is a new release. Same table grant and RLS as the other release columns: rows of a
non-draft release to `authenticated` (guests included), `anon` `401`, no client write (`403` `42501`). The published
releases on development were backfilled from the shards in the migration, so no release changed (the seed 010 replay
is all `skipped`); retired releases keep `false`.

```text
catalog list:  add hold to the select (see "Query examples"); filter: &hold=eq.true / &hold=eq.false
workout read:  ...items:workout_items(...,exercise:exercise_releases(hold,...))
-> 200 [{"id":"…","release_number":1,"difficulty":"beginner","hold":true,"exercise":{"slug":"wall-sit"},...}]
```

Executed on 2026-10-29 (UTC) with a synthetic guest's own JWT, deleted afterwards
([transcript](../../docs/handoffs/evidence/cnt8/postgrest-live.txt), 14/14): 84 published releases with `hold=true` and
262 with `false`, every one equal to its shard's flag; `wall-sit` and `plank` `true`, `bodyweight-squat` and
`pelvic-floor-contraction` `false`; the item embed of `pelvic-floor-14` reads `glute-bridge-hold` as `true`; `anon`
`401`; a guest's `PATCH` `403`.

## Progress rules (BEP2, RFC-0010)

### History: partial sessions, "x %" and Continue (1.9.0)

```text
GET /rest/v1/workout_sessions?select=id,status,started_at,finished_at,finished_local_date,active_duration_seconds,
    resumes_session_id,resume_from_sort_order,
    exercises:session_exercises(sort_order,logs:set_logs(count)),
    resumed_by:workout_sessions!resumes_session_id(id,status)
  &order=started_at.desc
```

- `status` is `active`, `completed`, **`partial`** or `abandoned`. A partial row has `finished_local_date` and
  `active_duration_seconds` (for its calorie estimate, RFC-0006 §B.4) like a completed one; an abandoned row has neither.
- **x %** is computed on the client from the embed with the server's rule (`private.session_progress`, the vector
  table PRG1 tests): `total` = the number of `exercises`; `offset` = `resume_from_sort_order - 1` for a resumption, else
  0; `done` = `offset` + the number of leading exercises in `sort_order` after `offset` whose `logs[0].count > 0`;
  `percent = round(100 × done ÷ total)`, 0 when `total` is 0. `abandon_workout` and `resume_workout` answer the same
  numbers.
- **Continue** shows only for a `partial` row whose `resumed_by` is empty and, for a programme row, whose enrolment is
  still active. For this self-referencing key the column hint `!resumes_session_id` embeds the **one-to-many** side
  (the rows that resume this one); the constraint-name hint `!workout_sessions_resumes_session_id_fkey` answers
  `400 PGRST200` (observed by BEP2) and must not be used. A resumption row names its source in `resumes_session_id`.
- Continue calls `resume_workout`, Restart calls the ordinary start RPC ([rpc-workout-runtime.v1.md](rpc-workout-runtime.v1.md) 1.6.0).
- Executed by BEP2 (`docs/handoffs/evidence/bep2/postgrest-live.txt`): the partial row embedded its exercises with one
  logged and `resumed_by: [{"status": "completed"}]`; its resumption had `resume_from_sort_order: 2` and `resumed_by: []`.

### Body goals and the body-fat estimate (1.9.0)

```text
POST /rest/v1/body_goals?on_conflict=user_id
Prefer: resolution=merge-duplicates,return=representation
{"user_id": "<auth.uid()>", "target_weight_kg": 70}
-> 201 [{"user_id": "…", "target_weight_kg": 70, "created_at": "…", "updated_at": "…"}]

DELETE /rest/v1/body_goals?user_id=eq.<auth.uid()>          (clears the target)
GET    /rest/v1/body_goals?select=target_weight_kg           ([] when none)
```

- RLS mirrors `body_measurements`: select, insert, update and delete own; restrictive `body_goals_permanent_users_only`
  (a guest reads `[]` and any write is `403`; guests keep the target on the device, `azm.body_metrics.v1.targetKg`,
  ADR-0008 §2); restrictive `…_require_health_notice_insert`/`_update` (`403 42501` without an in-force notice; delete
  stays allowed). Kept by `reset_progress`; destroyed by `delete_training_history` and a withdrawal; exported in
  `body_goals` ([data-export.v1.md](data-export.v1.md) 1.4.0).
- `body_measurements.body_fat_percent` (1–75, `numeric(4,1)`, existing column, check and grants) is written by the client from the body-shape
  picker through the existing `on_conflict=user_id,local_date` upsert; it is a **self-selected visual estimate**, not a
  measurement, and the UI and export say so (RFC-0010 §G.4, Q-11).

## Content media slots and the restart link (MED1, RFC-0011)

Migrations `20261105120001_content_media_slots.sql` (MED-M1) and `20261105120002_restart_program.sql` (MED-M2), D-061.

**`content_media_slots`** binds one approved image to exactly one subject (`workout_id`, `program_id` or `section_id`;
the other two null) for a `media_role` (`hero`, `card_figure`, `row_image`, `banner`) and a `model_variant` (`neutral`,
`male`, `female`; default `neutral`). One slot per subject, role and variant. Binding is curation, not content: it never
creates a release, and an approved file can be replaced (`updated`) or removed (`unbound`) by re-importing
`backend/content/media-slots.v1.json`, so a client must not cache a slot row as immutable; the file at a path never
changes (paths carry `-vNN`). The committed manifest has an empty payload: until ART4 batches are bound every read
returns `[]` and the client shows DR2's placeholder.

- **RLS:** `authenticated` (guests included) reads a slot whose workout has a listed `free_workout_listings` row or is
  scheduled by a published programme release, whose programme has a listed `program_listings` row, or whose section is
  listed. `anon` `401`; any client write `403` (`42501`).
- **Asset:** the bound `media_assets` row becomes readable through the existing `media_assets_select_visible` policy and
  its Storage object through `exercise_media_select_slotted`; an unbound asset stays unreadable. Every content asset is
  an `image/webp` in bucket `exercise-media` at `content/<workout|program|section>/<slug or key>/<variant>/<role>-vNN.webp`
  (a programme may use its listing's `family_key`, so one family hero serves every level). Downloads use the user's
  JWT, as for exercise media.
- **Resolver (RFC-0011 §C.5):** the viewer's variant, then `neutral`, then the placeholder.

```text
GET /rest/v1/content_media_slots?select=id,workout_id,program_id,section_id,media_role,model_variant,approved_at,asset:media_assets(object_path,media_kind,mime_type,width_px,height_px)
    &workout_id=in.(<ids>)          (or program_id=in.(...) / section_id=in.(...))
-> 200 []                            (development, 2026-11-05: nothing bound yet)
-> 200 [{"id":"…","workout_id":"…","program_id":null,"section_id":null,"media_role":"hero","model_variant":"neutral",
         "approved_at":"2026-11-20T10:00:00+00:00","asset":{"object_path":"content/workout/abs-beginner/neutral/hero-v01.webp",
         "media_kind":"image","mime_type":"image/webp","width_px":1024,"height_px":640}}]   (shape after a bind; synthetic)
```

**`program_enrollments.restarted_from_enrollment_id`** (uuid, nullable) names the enrolment that `restart_program`
replaced with this one; it is null for a plain enrolment and becomes null if the old row is later deleted
(`reset_progress`, `delete_training_history`). Same grant and `program_enrollments_select_own` policy; add it to the
enrolment selects that need it (`...program_enrollments?select=id,status,started_on,restarted_from_enrollment_id,...`).
No client write.

Executed on 2026-11-05 with a synthetic guest's own JWT, deleted afterwards
([transcript](../../docs/handoffs/evidence/med1/postgrest-live.txt), 18/18): the slot read `200 []`, `anon` `401`, a
guest insert `403`, no `content/` asset readable; the column `null` on a plain enrolment and set after a restart; a
guest `PATCH` of it `403`.

## Fixtures

Published exercise release item (Arabic embed):

```json
{
  "id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01",
  "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e10",
  "release_number": 1,
  "difficulty": "beginner",
  "exercise": {"slug": "bodyweight-squat"},
  "translations": [{"name": "سكوات بوزن الجسم", "summary": "تمرين أساسي للجزء السفلي"}],
  "muscles": [{"role": "primary", "muscle_group": {"code": "quadriceps"}}, {"role": "secondary", "muscle_group": {"code": "glutes"}}],
  "equipment": [],
  "media": [{"media_role": "primary_image", "asset": {"storage_provider": "bundled_placeholder", "object_path": null, "placeholder_key": "placeholder_bodyweight_squat", "media_kind": "image", "mime_type": "image/png"}}]
}
```

The same release as the detail query returns it. Only the translation embed grows and the
alternatives embed is added; every other field is identical, so one client model serves both reads:

```json
{
  "id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01",
  "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e10",
  "release_number": 1,
  "difficulty": "beginner",
  "exercise": {"slug": "bodyweight-squat"},
  "translations": [{"name": "سكوات بوزن الجسم", "summary": "تمرين أساسي للجزء السفلي", "instruction_steps": ["قف وقدماك بعرض الكتفين.", "انزل بالحوض للخلف والأسفل.", "ادفع بالكعبين للعودة إلى الوقوف."], "coaching_cues": ["أبقِ الصدر مرفوعاً"]}],
  "muscles": [{"role": "primary", "muscle_group": {"code": "quadriceps"}}, {"role": "secondary", "muscle_group": {"code": "glutes"}}],
  "equipment": [],
  "media": [{"media_role": "primary_image", "asset": {"storage_provider": "bundled_placeholder", "object_path": null, "placeholder_key": "placeholder_bodyweight_squat", "media_kind": "image", "mime_type": "image/png"}}],
  "alternatives": [{"sort_order": 1, "alternative_exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e13",
                    "alternative": {"slug": "glute-bridge", "releases": [{"id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a03", "exercise_id": "0c4a2a6e-7a8e-4d3f-9c1e-3b1d5a2f4e13", "release_number": 1, "difficulty": "beginner", "exercise": {"slug": "glute-bridge"}, "translations": [{"name": "جسر الأرداف", "summary": "…", "instruction_steps": ["…"], "coaching_cues": []}], "muscles": [], "equipment": [], "media": []}]}}]
}
```

Active enrollment with schedule (English embed):

```json
{
  "id": "b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d",
  "status": "active",
  "started_on": "2026-09-02",
  "release": {
    "id": "9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d",
    "duration_weeks": 1,
    "sessions_per_week": 2,
    "difficulty": "beginner",
    "translations": [{"title": "Home Start", "description": "Two short sessions to build the habit."}],
    "days": [
      {"id": "d1000000-0000-4000-8000-000000000001", "week_number": 1, "day_number": 1, "workout_release_id": "b1000000-0000-4000-8000-000000000001"},
      {"id": "d1000000-0000-4000-8000-000000000002", "week_number": 1, "day_number": 4, "workout_release_id": "b1000000-0000-4000-8000-000000000002"}
    ]
  }
}
```

Profile row after onboarding:

```json
{
  "user_id": "a1b2c3d4-0000-4000-8000-000000000001",
  "display_name": "Sara",
  "locale": "ar",
  "timezone": "Asia/Riyadh",
  "unit_system": "metric",
  "fitness_level": "beginner",
  "training_days_per_week": 3,
  "preferred_session_duration_seconds": 1800,
  "onboarding_completed_at": "2026-09-02T18:30:00Z",
  "created_at": "2026-09-02T18:25:10Z",
  "updated_at": "2026-09-02T18:30:00Z"
}
```

Fixture ids are synthetic; S05 mocks may reuse them and the seed may differ. Every id here is a
parseable UUID as of 1.0.2: `w1000000-…` and `i1000000-…` were not (S05 gap 1), and are now
`b1000000-…` and `c1000000-…`.

## Client-visible enum values

Published here so a client can switch exhaustively instead of reading the data model (S05 gap 2).
The database is still the authority ([data model](../../docs/architecture/DATA_MODEL.md)); this table
mirrors it. Adding a value is a minor bump, so treat an unknown value as data you cannot render yet
rather than as an error, and never assume the list is closed forever.

| Field | Type | Values |
|---|---|---|
| `profiles.locale`, `*_translations.locale`, `legal_document_versions.locale` | `locale_code` | `ar`, `en` |
| `profiles.unit_system` | `unit_system` | `metric`, `imperial` |
| `profiles.fitness_level`, `exercise_releases.difficulty`, `program_releases.difficulty` | `fitness_level` | `beginner`, `intermediate`, `advanced` |
| `*_releases.status` | `release_status` | `draft`, `published`, `retired` (a client never sees `draft`) |
| `exercise_muscles.role` | `muscle_role` | `primary`, `secondary` |
| `exercise_equipment.requirement` | `equipment_requirement` | `required`, `optional` |
| `exercise_media.media_role`, `exercise_media_slots.media_role` | `media_role` | `primary_image`, `primary_video`, `thumbnail`; since 1.8.0 `poster` (slots only) |
| `exercise_media_slots.model_variant`, `content_media_slots.model_variant` | `media_model_variant` | `neutral`, `male`, `female` (1.8.0; content slots 1.12.0) |
| `content_media_slots.media_role` | `content_media_role` | `hero`, `card_figure`, `row_image`, `banner` (1.12.0; append-only) |
| `custom_library_entries.library_area` | `exercise_area` | `abs`, `chest`, `back`, `arm`, `shoulder`, `leg`, `glute`, `full_body` (1.8.0; append-only) |
| `free_workout_listing_topics.topic` | `workout_topic` | `fat_burn`, `muscle_building`, `keep_fit`, `hiit`, `warm_up`, `stretch`, `mobility` (1.8.0; append-only) |
| `program_listings.map_style` | `text` | `week_grid`, `day_list` (1.8.0) |
| `program_listings.personal_level`, `program_listings.personal_focus` | `fitness_level`, `workout_focus` | as those enums; both null or both set (1.10.0) |
| `content_sections.surface` | `section_surface` | `home`, `discover`, `search`, `topic` (1.8.0; append-only) |
| `content_sections.layout` | `section_layout` | `banner`, `carousel`, `rows`, `grid`, `tiles`, `tabs`, `card` (1.8.0; append-only) |
| `exercise_releases.impact` | `impact_level` | `none`, `low`, `high` (1.7.0, CNT3a) |
| `exercise_releases.noise` | `noise_level` | `quiet`, `moderate`, `loud` (1.7.0) |
| `exercise_releases.space` | `space_need` | `mat`, `two_metres`, `large` (1.7.0) |
| `exercise_joint_loads.joint` | `joint_area` | `knee`, `hip`, `ankle`, `lower_back`, `shoulder`, `wrist`, `neck` (1.7.0) |
| `exercise_relations.relation_kind` | `exercise_relation_kind` | `regression`, `progression`, `no_equipment_swap`, `joint_friendly_swap`, `similar` (1.7.0; append-only) |
| `muscle_groups.code` | `text` | `chest`, `back`, `shoulders`, `biceps`, `triceps`, `core`, `glutes`, `quadriceps`, `hamstrings`, `calves`, `full_body`; since 1.7.0 also `obliques`, `hip_flexors`, `adductors`, `glute_medius`, `lats`, `upper_back`, `lower_back`, `forearms`, `neck` |
| `media_assets.media_kind` | `media_kind` | `image`, `video` |
| `media_assets.storage_provider` | `storage_provider` | `supabase_storage`, `bundled_placeholder` |
| `media_assets.license_kind` | `media_license_kind` | `azm_proprietary`, `development_placeholder` |
| `media_assets.mime_type` | `text` | `image/jpeg`, `image/png`, `image/webp`, `video/mp4` |
| `workout_blocks.block_kind`, `prescription.block.kind` | `block_kind` | `warmup`, `straight`, `circuit`, `cooldown` |
| `workout_items.target_kind`, `prescription.item.target_kind` | `target_kind` | `reps`, `duration`, `distance` |
| `program_enrollments.status` | `enrollment_status` | `active`, `completed`, `abandoned` |
| `workout_sessions.status` | `session_status` | `active`, `completed`, `abandoned`, `partial` (1.9.0, BEP2; a client older than PRG1 maps it to unknown) |
| `free_workout_listings.focus` | `workout_focus` | `full_body`, `upper_body`, `lower_body`, `core`, `conditioning` (append-only; decode an unknown value as `unknown`, S12-D02) |
| `free_workout_listings.difficulty` | `fitness_level` | `beginner`, `intermediate`, `advanced` |
| `free_workout_listings.area` | `workout_area` \| null | `abs`, `arm`, `chest`, `leg`, `shoulder_back` (1.5.0, BEP1); `forearm`, `glute` (1.8.0, CNT3b; no listing uses them before CNT6); append-only; null = no area tab; also `content_section_items.workout_area` |
| `profiles.week_starts_on` | `smallint` | `1`..`7` (ISO: 1 = Monday … 7 = Sunday; Dart's `DateTime.weekday` uses the same numbering) |
| `set_logs.completion_state` | `set_completion_state` | `completed`, `skipped` |
| `session_feedback.feel` | `session_feel` | `too_easy`, `just_right`, `too_hard` (FB1) |
| `session_feedback.quit_reason` | `session_quit_reason` | `just_looking`, `too_hard`, `dont_know_how`, `no_time`, `other` (FB1) |
| `program_enrollment_adjustments.source` | `adjustment_source` | `user_choice`, `undo`, `suggestion` (FB1) |
| `program_enrollment_adjustments.level`, `prescription.adjustment.level` | `smallint` | `-2`..`2` (much easier .. much harder; 0 = as designed) |
| `prescription.adjustment.exempt` | `text` | `warmup`, `cooldown`, `kind` (`exercise` reserved for rule version 2) |
| `legal_document_versions.document_kind` | `legal_document_kind` | `terms`, `privacy`, `health_notice`, `age_eligibility` |
| `*_translations.source_kind` | `translation_source_kind` | `authored`, `translated`, `imported` (provenance; not a label to render) |
| `user_entitlement_grants.source_type` | `entitlement_source_type` | `manual_admin`, `promotion`, `billing_provider` (`promotion` is the founders' membership since SE1, ADR-0009 §2; `billing_provider` waits for the billing session) |

Units follow the conventions above: `target_kind = 'reps'` counts repetitions, `duration` is seconds
and `distance` is metres, so one `target_min`/`target_max` pair means three different things and the
unit comes from `target_kind`, never from the number.

## CT24 additive listing contract (accepted for implementation)

[Programme tab membership v1](program-tab-membership.v1.md) specifies a separately versioned
read extension. After frontend/backend acceptance and implementation, it overrides goal/focus-derived
tab matching for rows with `tab_membership_version=1`. Unversioned listings retain the existing
behavior above. This cross-reference changes no current endpoint, contract version or deployment.
