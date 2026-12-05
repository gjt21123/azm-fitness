# Data model

Status: Accepted in S04 as the implementation-ready schema for S06. No migration, seed, generated code or remote change exists yet.
Accepted: 2026-09-02
Owner: data/backend owner

Conventions: `uuid` keys from `gen_random_uuid()`; UTC `timestamptz`; canonical units kg, metres and seconds; `numeric` for loads and distances; PostgreSQL enum types for closed sets; `snake_case` identifiers; every table has `created_at timestamptz not null default now()` and, when rows are updatable, `updated_at timestamptz not null default now()` maintained by `private.set_updated_at()`.

Companion documents: [Access matrix](ACCESS_MATRIX.md) (grants, RLS, Storage, tests), [Threat model](THREAT_MODEL.md), [S06 acceptance criteria](S06_ACCEPTANCE_CRITERIA.md), [Data access contract v1](../../contracts/backend/data-access.v1.md), [Program enrollment RPCs v1](../../contracts/backend/rpc-program-enrollment.v1.md), [Workout runtime RPCs v1](../../contracts/backend/rpc-workout-runtime.v1.md), [Error codes v1](../../contracts/backend/error-codes.v1.md) and [Progress metrics v1](../../contracts/backend/metrics.v1.md). Governing decisions: ADR-0002, ADR-0003, ADR-0004, ADR-0005, D-003, D-004, D-005, D-010, D-015 and D-018.

## Frozen schema decisions

| ID | Decision | Source / rationale |
|---|---|---|
| S04-D01 | Two application schemas: `public` is the only Data API-exposed schema and holds enum types, tables and the six RPCs; `private` holds helpers, guard triggers and internal tables and is never exposed (no Data API role has `USAGE`). | ADR-0002; the exposed surface stays enumerable. |
| S04-D02 | No `user_roles` table and no authenticated editor/admin path in MVP. "Trusted admin" means the `postgres` role (migrations, Supabase Studio, the reviewed import job) and `service_role` (server-side only; unused by MVP code). A future admin application needs an RFC that adds `private.user_roles`. | D-005 single editor through Studio/import; no unused privilege surface. |
| S04-D03 | Content tables receive no write grant for any Data API role. Draft editing, publishing and retiring happen as `postgres` and are validated by triggers, not by role. | D-005, ADR-0003. |
| S04-D04 | Release state machine `draft -> published -> retired`. `published` and `retired` rows and their children are immutable except the `published -> retired` transition. Publishing is `update ... set status = 'published'`, validated by trigger; there is no publish RPC. | ADR-0003; a trigger cannot be bypassed by convention. |
| S04-D05 | Exactly one `published` release per stable identity at any time (partial unique index). A correction is a new `release_number`; `retired` is terminal. | ADR-0003. |
| S04-D06 | Every user write with retry exposure is a `SECURITY DEFINER` RPC in `public` that scopes rows by `auth.uid()`: `enroll_in_program`, `leave_program`, `start_workout`, `record_set_logs`, `complete_workout` and `abandon_workout`. Enrollments, sessions, session exercises and set logs have no direct `INSERT`/`UPDATE`/`DELETE` grant. | ADR-0002, ADR-0004; the attack surface is RPC parameters only. |
| S04-D07 | Simple owner-scoped tables (`profiles`, `user_goals`, `user_equipment`, `user_consents`, `body_measurements`) use direct Data API access with column-level grants plus RLS. | ADR-0002. |
| S04-D08 | The client creates its own `profiles` row (upsert) during onboarding; there is no trigger on `auth.users`. A missing profile row means onboarding has not started. | Avoids coupling to the managed `auth` schema. |
| S04-D09 | Age eligibility is the versioned consent kind `age_eligibility`, not a birth date. Required kinds before onboarding completion: `terms`, `privacy`, `health_notice` and `age_eligibility`. Consent rows are append-only evidence with a server-stamped `accepted_at`. | D-004, data minimisation; the external legal review may add fields later. |
| S04-D10 | At most one `active` enrollment and at most one `active` workout session per user (partial unique indexes). | Single-program journey and single resumable workout. |
| S04-D11 | ~~Workouts start only from a `program_days` row of the user's active enrollment; standalone workouts are out of MVP.~~ **Superseded by D-036 / RFC-0003 (FW1, 2026-10-21):** a listed workout may also be started with no enrollment through `start_free_workout`; such a session has `enrollment_id` and `program_day_id` both null. | MVP journey; RFC-0003. |
| S04-D12 | Substitutions are chosen before start from the exercise release's published `exercise_alternatives` only and are frozen in the session snapshot. | UI-10; reproducible snapshots. |
| S04-D13 | Entitlement boundary: `entitlement_definitions`, `program_release_entitlements` (at most one per release) and `user_entitlement_grants`, plus helpers `private.has_effective_entitlement` and `private.can_access_program_release`. The MVP seed contains the `premium` definition, zero mappings and zero grants. | ADR-0005. |
| S04-D14 | Storage: one private bucket `exercise-media`. Objects are readable only when referenced by a non-draft exercise release; no Data API write policy exists. No user-media bucket exists in MVP. | D-003, security baseline. |
| S04-D15 | Development placeholder media is bundled in the app and represented as `media_assets.storage_provider = 'bundled_placeholder'`. Publishing a release that references a placeholder is allowed only when `private.environment()` returns `local` or `development`; the environment defaults to `production` (fail closed). | D-003 placeholder boundary. |
| S04-D16 | Progress metrics are derived by S17 from `workout_sessions` and `set_logs`; there is no editable progress table. `finished_local_date` is stamped at completion from the profile timezone so day-based metrics do not shift when the timezone changes later. | MVP scope. |
| S04-D17 | Every user-owned table cascades from `auth.users`. The deletion trigger path (support-operated in MVP) and consent-evidence retention wait for the external legal review; the schema supports both outcomes. | Security baseline. |
| S04-D18 | Reference lists (`goals`, `equipment`, `muscle_groups`) are tables with translation rows; codes are stable once shipped and the detailed list is frozen in S11. | D-010; translations are rows, never `name_ar`/`name_en` columns. |
| S04-D19 | Client-supplied instants are validated against the server clock: a session may start up to 14 days in the past (offline replay) and at most 5 minutes in the future; a session lasts at most 24 hours. | Offline recovery without unbounded backdating. |

## Schemas and roles

| Schema | Exposed | Contents |
|---|---|---|
| `public` | yes, the only exposed schema | 22 enum types, 40 tables, 9 `security definer` RPCs, 3 `security invoker` read views and 1 `security invoker` read function (S17 metrics). Counts as of migration `20261022130001`, corrected by S19 from 18/37/6; tables and RPCs match `P-004`/`P-005` |
| `private` | no | 42 functions (two of them overloads of `snapshot_session_exercises`), 10 of them trigger functions; tables `runtime_config`, `release_events`, `prescription_adjustment_rules`. Counted by S19 from the migration text (was "30 functions, 8 trigger"), not from a live catalog |
| `storage` | platform-managed | bucket `exercise-media` and its policies |

| Role | Use |
|---|---|
| `anon` | no object privilege on any application object |
| `authenticated` | explicit per-object grants from the access matrix |
| `service_role` | platform default privileges; server-side only; unused by MVP application code |
| `postgres` | migrations, Studio editing, the reviewed import job, publish/retire transitions |

## Object inventory

The [access matrix](ACCESS_MATRIX.md) lists exactly these exposed objects; the S04 consistency check compares both lists.

| Object | Kind | Group |
|---|---|---|
| `public.profiles` | table | identity |
| `public.user_goals` | table | identity |
| `public.user_equipment` | table | identity |
| `public.legal_document_versions` | table | identity |
| `public.user_consents` | table | identity |
| `public.body_measurements` | table | identity |
| `public.body_goals` | table | identity (BEP2) |
| `public.entitlement_definitions` | table | entitlement |
| `public.program_release_entitlements` | table | entitlement |
| `public.user_entitlement_grants` | table | entitlement |
| `public.free_access_state` | table | entitlement |
| `public.free_workout_listings` | table | programs |
| `public.goals` | table | reference |
| `public.goal_translations` | table | reference |
| `public.equipment` | table | reference |
| `public.equipment_translations` | table | reference |
| `public.muscle_groups` | table | reference |
| `public.muscle_group_translations` | table | reference |
| `public.exercises` | table | catalog |
| `public.exercise_releases` | table | catalog |
| `public.exercise_translations` | table | catalog |
| `public.exercise_equipment` | table | catalog |
| `public.exercise_muscles` | table | catalog |
| `public.exercise_alternatives` | table | catalog |
| `public.media_assets` | table | catalog |
| `public.exercise_media` | table | catalog |
| `public.programs` | table | programs |
| `public.program_releases` | table | programs |
| `public.program_translations` | table | programs |
| `public.program_days` | table | programs |
| `public.workouts` | table | programs |
| `public.workout_releases` | table | programs |
| `public.workout_release_translations` | table | programs |
| `public.workout_blocks` | table | programs |
| `public.workout_items` | table | programs |
| `public.program_enrollments` | table | execution |
| `public.workout_sessions` | table | execution |
| `public.session_exercises` | table | execution |
| `public.set_logs` | table | execution |
| `public.session_feedback` | table | execution (FB1) |
| `public.program_enrollment_adjustments` | table | execution (FB1) |
| `public.enroll_in_program` | function | rpc |
| `public.leave_program` | function | rpc |
| `public.start_workout` | function | rpc |
| `public.start_free_workout` | function | rpc |
| `public.adjust_program_difficulty` | function | rpc (FB1) |
| `public.record_set_logs` | function | rpc |
| `public.complete_workout` | function | rpc |
| `public.abandon_workout` | function | rpc |
| `public.resume_workout` | function | rpc (BEP2) |
| `public.reset_progress` | function | rpc (BEP2) |
| `public.metrics_totals` | view | metrics |
| `public.metrics_weekly_goal` | view | metrics |
| `public.metrics_program_progress` | view | metrics |
| `public.metrics_current_streak` | function | metrics |
| `private.runtime_config` | table | private |
| `private.release_events` | table | private |
| `private.prescription_adjustment_rules` | table | private (FB1) |
| `private.progress_resets` | table | private (BEP2) |
| `storage.buckets/exercise-media` | bucket | storage |

## Enum types (`public`)

| Type | Values |
|---|---|
| `locale_code` | `ar`, `en` |
| `unit_system` | `metric`, `imperial` |
| `fitness_level` | `beginner`, `intermediate`, `advanced` |
| `release_status` | `draft`, `published`, `retired` |
| `translation_source_kind` | `authored`, `translated`, `imported` |
| `media_kind` | `image`, `video` |
| `media_role` | `primary_image`, `primary_video`, `thumbnail` |
| `storage_provider` | `supabase_storage`, `bundled_placeholder` |
| `media_license_kind` | `azm_proprietary`, `development_placeholder` |
| `equipment_requirement` | `required`, `optional` |
| `muscle_role` | `primary`, `secondary` |
| `block_kind` | `warmup`, `straight`, `circuit`, `cooldown` |
| `target_kind` | `reps`, `duration`, `distance` |
| `enrollment_status` | `active`, `completed`, `abandoned` |
| `session_status` | `active`, `completed`, `abandoned`, `partial` (BEP2, RFC-0010 §C) |
| `set_completion_state` | `completed`, `skipped` |
| `legal_document_kind` | `terms`, `privacy`, `health_notice`, `age_eligibility` |
| `entitlement_source_type` | `manual_admin`, `promotion`, `billing_provider` |
| `workout_focus` | `full_body`, `upper_body`, `lower_body`, `core`, `conditioning` (FW1) |
| `session_feel` | `too_easy`, `just_right`, `too_hard` (FB1) |
| `session_quit_reason` | `just_looking`, `too_hard`, `dont_know_how`, `no_time`, `other` (FB1) |
| `adjustment_source` | `user_choice`, `undo`, `suggestion` (FB1) |

Enum values are append-only after release; renaming or removing a value needs a forward migration and an RFC note.

## Identity and private user data

### `profiles`

| Column | Type | Rules |
|---|---|---|
| `user_id` | `uuid` | PK; FK `auth.users(id) on delete cascade` |
| `display_name` | `text` | null or trimmed length 1-60 |
| `locale` | `locale_code` | not null, default `ar` |
| `timezone` | `text` | not null, default `Asia/Riyadh`; must exist in `pg_timezone_names` (trigger) |
| `unit_system` | `unit_system` | not null, default `metric`; display preference only, storage stays canonical |
| `fitness_level` | `fitness_level` | null until onboarding |
| `training_days_per_week` | `smallint` | null or 1-7 |
| `preferred_session_duration_seconds` | `integer` | null or 300-7200 |
| `onboarding_completed_at` | `timestamptz` | null; set to `now()` by trigger on the first transition; cannot be cleared |
| `created_at`, `updated_at` | `timestamptz` | defaults; trigger |

Trigger `private.validate_profile()` (`before insert or update`): validates the timezone (`PROFILE_TIMEZONE_INVALID`), trims `display_name`, rejects clearing `onboarding_completed_at` (`PROFILE_INVALID`), and on the first non-null `onboarding_completed_at` requires `private.has_required_consents(user_id)`, non-null `fitness_level` and `training_days_per_week`, and at least one `user_goals` row (`CONSENTS_MISSING` or `ONBOARDING_INCOMPLETE`), then overwrites the value with `now()`.

### `user_goals`

| Column | Type | Rules |
|---|---|---|
| `user_id` | `uuid` | FK `auth.users on delete cascade` |
| `goal_id` | `uuid` | FK `goals on delete restrict` |
| `created_at` | `timestamptz` | default |

PK `(user_id, goal_id)`.

### `user_equipment`

| Column | Type | Rules |
|---|---|---|
| `user_id` | `uuid` | FK `auth.users on delete cascade` |
| `equipment_id` | `uuid` | FK `equipment on delete restrict` |
| `created_at` | `timestamptz` | default |

PK `(user_id, equipment_id)`. Zero rows means "no equipment"; there is no `bodyweight` equipment code.

### `legal_document_versions`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `document_kind` | `legal_document_kind` | not null |
| `locale` | `locale_code` | not null |
| `version_label` | `text` | not null, 1-40 chars |
| `content_sha256` | `text` | not null, 64 lowercase hex chars |
| `source_url` | `text` | null; where the rendered document lives |
| `effective_from` | `timestamptz` | not null |
| `is_current` | `boolean` | not null default false |
| `created_at` | `timestamptz` | default |

Unique `(document_kind, locale, version_label)`; partial unique `(document_kind, locale) where is_current`. Rows are immutable except `is_current`; superseding a document inserts a new row and flips `is_current` in one transaction as `postgres`.

### `user_consents`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `user_id` | `uuid` | FK `auth.users on delete cascade` |
| `legal_document_version_id` | `uuid` | FK `legal_document_versions on delete restrict` |
| `accepted_at` | `timestamptz` | not null default `now()`; not client-writable |

SB3a: a grant is **in force** while its version is current and its latest `user_consent_changes` row (if any) is `renewed`; `private.has_required_consents()` and `private.validate_profile()` count in-force grants only (RFC-0005 §C.3).

Unique `(user_id, legal_document_version_id)`. Trigger `private.validate_consent()` (`before insert`) rejects a version whose `is_current` is false (`CONSENT_VERSION_NOT_CURRENT`). No `UPDATE`/`DELETE` grant exists for Data API roles; retention after account deletion is an open legal gate (S04-D17).

### `body_measurements`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `user_id` | `uuid` | FK `auth.users on delete cascade` |
| `client_measurement_id` | `uuid` | not null; idempotency key |
| `measured_at` | `timestamptz` | not null |
| `weight_kg` | `numeric(6,2)` | null or > 0 and < 500 |
| `height_m` | `numeric(4,3)` | null or 0.5-2.8 |
| `waist_m` | `numeric(4,3)` | null or 0.3-3.0 |
| `body_fat_percent` | `numeric(4,1)` | null or 1-75 |
| `created_at`, `updated_at` | `timestamptz` | defaults; trigger |
| `local_date` | `date` | BEP1: not null; derived from `measured_at` in the owner's `profiles.timezone` by `private.set_body_measurement_local_date()`; not client-writable; unique `(user_id, local_date)` (`body_measurements_user_local_date_uidx`) |

Unique `(user_id, client_measurement_id)`; check at least one value column is not null; index `(user_id, measured_at desc)`. D-011 may remove fields before S16; it cannot add photos without an RFC.

## Entitlement boundary

### `entitlement_definitions`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `key` | `text` | unique; matches `^[a-z][a-z0-9_]{1,63}$` |
| `description` | `text` | null; internal |
| `is_active` | `boolean` | not null default true |
| `created_at` | `timestamptz` | default |

### `program_release_entitlements`

| Column | Type | Rules |
|---|---|---|
| `program_release_id` | `uuid` | PK; FK `program_releases on delete restrict` |
| `entitlement_id` | `uuid` | FK `entitlement_definitions on delete restrict` |
| `created_at` | `timestamptz` | default |

The PK enforces at most one requirement per release. Absence means free. Rows are written only by the reviewed program import, on the draft before publishing, from the catalog's optional `entitlement` field (SE1b, ADR-0009 §1); since content 1.2.0 the four Premium programmes of ADR-0009 §3 carry `premium`. The effective date of gating is the gated release's publish time, and enrolments in the retired free release are grandfathered (ADR-0003, S14-D06).

### `user_entitlement_grants`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `user_id` | `uuid` | FK `auth.users on delete cascade` |
| `entitlement_id` | `uuid` | FK `entitlement_definitions on delete restrict` |
| `source_type` | `entitlement_source_type` | not null |
| `source_reference` | `text` | not null, 1-200 chars; ticket, promotion or provider reference |
| `valid_from` | `timestamptz` | not null default `now()` |
| `valid_until` | `timestamptz` | null or > `valid_from` |
| `revoked_at` | `timestamptz` | null |
| `revoke_reason` | `text` | null, <= 200 chars |
| `created_at` | `timestamptz` | default |

Unique `(source_type, source_reference, entitlement_id)` (idempotent trusted writes); index `(user_id, entitlement_id)`; partial index `(user_id, entitlement_id) where revoked_at is null`. Written only by `postgres`/`service_role`.

Helpers (`private`, `stable`, `security invoker`, `set search_path = ''`):

- `has_effective_entitlement(p_user uuid, p_entitlement uuid) returns boolean`: a non-revoked grant whose window contains `now()` exists and the definition `is_active`.
- `can_access_program_release(p_user uuid, p_release uuid) returns boolean`: the release exists with status `published` and either no `program_release_entitlements` row exists or `has_effective_entitlement` is true for its entitlement.

Founders' membership (SE1, D-030, ADR-0009 §2, migration `20261021120001`): the only writer of `promotion` grants. A permanent account (`auth.users.is_anonymous` false, `deleted_at` null) whose `created_at` lies in `[founders_window_start, founders_window_end)` receives `premium`, `source_reference = 'founders-v1:' || user_id`, `valid_from` = grant time, `valid_until = valid_from + founders_grant_months` calendar months (default 3). The three keys live in `private.runtime_config`, are present everywhere and empty until the launch date; an empty window grants nobody (runbook `docs/runbooks/founders-membership.md`). Expiry needs no job. Grandfathering needs no code: gating publishes release `n+1` with a requirement, and an enrolment pinned to the retired free release keeps starting workouts (`T-155`, S14-D06).

**Accepted residual risk until D-013 email confirmation exists (S19-F17, recorded by SEC2 on 2026-10-22):**

- Eligibility does not look at `auth.users.email_confirmed_at`. An account whose email is not confirmed still
  receives the grant.
- Deleting the account (ADR-0010) and signing up again inside the window gives a new account and a new grant.
- This is accepted because each loop needs a new email address and gives only time-limited `premium`. No code
  change is made.
- Revisit when D-013 (custom SMTP, confirmations enforced for every permanent sign-up) lands: require
  `email_confirmed_at is not null` then, in a forward migration and `T-150`..`T-157`.

## Reference data

`goals`, `equipment` and `muscle_groups` share one shape; each has a translation table keyed `(<entity>_id, locale)` with `name text` (1-80 chars) and, for goals, `description text` (<= 300 chars).

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `code` | `text` | unique; matches `^[a-z][a-z0-9_]{1,40}$`; stable once shipped |
| `sort_order` | `smallint` | not null, unique per table |
| `is_active` | `boolean` | not null default true |
| `created_at` | `timestamptz` | default |

Translation tables: `goal_translations(goal_id, locale, name, description)`, `equipment_translations(equipment_id, locale, name)`, `muscle_group_translations(muscle_group_id, locale, name)`; PK `(<entity>_id, locale)`; FK `on delete cascade`. Seed and import review require both locales for every active row (test `T-070`).

Initial codes (S11 may extend; codes never change meaning): goals `fat_loss`, `muscle_gain`, `general_fitness`, `endurance`; equipment `mat`, `dumbbells`, `resistance_band`, `kettlebell`, `pull_up_bar`, `bench`, `jump_rope`, `chair`; muscle groups `chest`, `back`, `shoulders`, `biceps`, `triceps`, `core`, `glutes`, `quadriceps`, `hamstrings`, `calves`, `full_body`.

## Catalog and media

### `exercises`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `slug` | `text` | unique; matches `^[a-z0-9]+(-[a-z0-9]+)*$`, <= 80 chars |
| `created_at`, `updated_at` | `timestamptz` | defaults; trigger |

### `exercise_releases`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `exercise_id` | `uuid` | FK `exercises on delete restrict` |
| `release_number` | `integer` | >= 1 |
| `status` | `release_status` | not null default `draft` |
| `difficulty` | `fitness_level` | not null |
| `published_at` | `timestamptz` | set by trigger |
| `retired_at` | `timestamptz` | set by trigger |
| `published_by` | `text` | null; stamped with `current_user` unless provided |
| `change_note` | `text` | null, <= 500 chars |
| `created_at`, `updated_at` | `timestamptz` | defaults; trigger |

Unique `(exercise_id, release_number)`; partial unique `(exercise_id) where status = 'published'`; index `(exercise_id, status)`; check that `published_at`/`retired_at` match `status` (`draft`: both null; `published`: only `published_at`; `retired`: both).

### `exercise_translations`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `exercise_release_id` | `uuid` | FK `exercise_releases on delete cascade` |
| `locale` | `locale_code` | not null |
| `name` | `text` | not null, 1-120 chars |
| `summary` | `text` | null, <= 300 chars |
| `instruction_steps` | `text[]` | not null, 1-20 ordered steps |
| `coaching_cues` | `text[]` | not null default `{}`, <= 10 |
| `source_kind` | `translation_source_kind` | not null |
| `source_reference` | `text` | null; where the text came from |
| `reviewed_by` | `text` | null; internal reviewer label, never an end user |
| `reviewed_at` | `timestamptz` | null |
| `approved_by` | `text` | null; product owner label |
| `approved_at` | `timestamptz` | null |
| `created_at`, `updated_at` | `timestamptz` | defaults; trigger |

Unique `(exercise_release_id, locale)`. Publishing requires both locales with `approved_at` and `approved_by` set (D-003 provenance and approval).

### `exercise_equipment`, `exercise_muscles`, `exercise_alternatives`

| Table | Columns | Rules |
|---|---|---|
| `exercise_equipment` | `exercise_release_id`, `equipment_id`, `requirement equipment_requirement` | PK `(exercise_release_id, equipment_id)`; FK release `on delete cascade`, equipment `restrict` |
| `exercise_muscles` | `exercise_release_id`, `muscle_group_id`, `role muscle_role` | PK `(exercise_release_id, muscle_group_id)`; publishing requires >= 1 `primary` |
| `exercise_alternatives` | `exercise_release_id`, `alternative_exercise_id`, `sort_order smallint` | PK `(exercise_release_id, alternative_exercise_id)`; FK `exercises on delete restrict`; trigger `private.validate_exercise_alternative()` rejects self-reference (`ALTERNATIVE_INVALID`); resolved at read time to the alternative's current published release |

### `media_assets`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `storage_provider` | `storage_provider` | not null |
| `bucket_id` | `text` | required and equal to `exercise-media` when provider is `supabase_storage`, else null |
| `object_path` | `text` | required when provider is `supabase_storage`, else null; matches `^[a-z0-9][a-z0-9/_.-]{0,254}$` and contains no `..` |
| `placeholder_key` | `text` | required when provider is `bundled_placeholder`, else null; matches `^[a-z0-9_]{1,80}$` |
| `media_kind` | `media_kind` | not null |
| `mime_type` | `text` | not null; one of `image/jpeg`, `image/png`, `image/webp`, `video/mp4` |
| `byte_size` | `bigint` | null or > 0 |
| `width_px`, `height_px` | `integer` | null or > 0 |
| `duration_seconds` | `numeric(8,2)` | null or > 0; videos only |
| `license_kind` | `media_license_kind` | not null; must be `development_placeholder` for placeholders and `azm_proprietary` for storage objects |
| `rights_reference` | `text` | null; AZM rights record for proprietary media |
| `checksum_sha256` | `text` | null or 64 hex chars |
| `created_at` | `timestamptz` | default |

Unique `(bucket_id, object_path)`; unique `placeholder_key`. Signed URLs are never stored.

### `exercise_media`

| Column | Type | Rules |
|---|---|---|
| `exercise_release_id` | `uuid` | FK `exercise_releases on delete cascade` |
| `media_asset_id` | `uuid` | FK `media_assets on delete restrict` |
| `media_role` | `media_role` | not null |

PK `(exercise_release_id, media_role)`; unique `(exercise_release_id, media_asset_id)`. Publishing requires a `primary_image` or `primary_video` row.

## Programs and workout prescriptions

### `programs` and `workouts`

Same shape as `exercises`: `id`, unique `slug`, `created_at`, `updated_at`.

### `program_releases`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `program_id` | `uuid` | FK `programs on delete restrict` |
| `release_number` | `integer` | >= 1 |
| `status` | `release_status` | not null default `draft` |
| `goal_id` | `uuid` | FK `goals on delete restrict` |
| `difficulty` | `fitness_level` | not null |
| `duration_weeks` | `smallint` | 1-52 |
| `sessions_per_week` | `smallint` | 1-7 |
| `published_at`, `retired_at`, `published_by`, `change_note` | | as in `exercise_releases` |
| `created_at`, `updated_at` | `timestamptz` | defaults; trigger |

Unique `(program_id, release_number)`; partial unique `(program_id) where status = 'published'`; index `(program_id, status)`; same status/timestamp check as exercise releases.

### `program_translations`

`id`, `program_release_id` (FK cascade), `locale`, `title` (1-120), `description` (<= 2000, not null), the same provenance columns as `exercise_translations`, timestamps. Unique `(program_release_id, locale)`.

### `program_days`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `program_release_id` | `uuid` | FK `program_releases on delete cascade` |
| `week_number` | `smallint` | >= 1 |
| `day_number` | `smallint` | 1-7 |
| `workout_release_id` | `uuid` | FK `workout_releases on delete restrict` |
| `created_at` | `timestamptz` | default |

Unique `(program_release_id, week_number, day_number)`; index `(workout_release_id)`. Rest days are absent rows. Publishing requires >= 1 day, every `week_number <= duration_weeks`, and every referenced workout release `published`.

### `workout_releases`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `workout_id` | `uuid` | FK `workouts on delete restrict` |
| `release_number` | `integer` | >= 1 |
| `status` | `release_status` | not null default `draft` |
| `estimated_duration_seconds` | `integer` | null or 60-14400 |
| `published_at`, `retired_at`, `published_by`, `change_note` | | as in `exercise_releases` |
| `created_at`, `updated_at` | `timestamptz` | defaults; trigger |

Unique `(workout_id, release_number)`; partial unique `(workout_id) where status = 'published'`; index `(workout_id, status)`.

### `workout_release_translations`

`id`, `workout_release_id` (FK cascade), `locale`, `title` (1-120), `notes` (null, <= 1000), provenance columns, timestamps. Unique `(workout_release_id, locale)`.

### `workout_blocks`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `workout_release_id` | `uuid` | FK `workout_releases on delete cascade` |
| `sort_order` | `smallint` | >= 1 |
| `block_kind` | `block_kind` | not null |
| `rounds` | `smallint` | >= 1, default 1; > 1 only when `block_kind = 'circuit'` |
| `rest_between_rounds_seconds` | `integer` | >= 0, default 0 |
| `created_at` | `timestamptz` | default |

Unique `(workout_release_id, sort_order)`.

### `workout_items`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `workout_block_id` | `uuid` | FK `workout_blocks on delete cascade` |
| `sort_order` | `smallint` | >= 1 |
| `exercise_release_id` | `uuid` | FK `exercise_releases on delete restrict` |
| `target_kind` | `target_kind` | not null |
| `target_min` | `numeric(8,2)` | >= 0; reps count, seconds or metres according to `target_kind` |
| `target_max` | `numeric(8,2)` | null or >= `target_min` |
| `sets` | `smallint` | >= 1, default 1 |
| `rest_seconds` | `integer` | >= 0, default 0 |
| `tempo` | `text` | null or matches `^[0-9X]{4}$` |
| `created_at` | `timestamptz` | default |

Unique `(workout_block_id, sort_order)`; index `(exercise_release_id)`. Publishing a workout release requires >= 1 block, >= 1 item per block, and every item's exercise release `published` at publish time.

## Execution and progress

### `program_enrollments`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `user_id` | `uuid` | FK `auth.users on delete cascade` |
| `client_enrollment_id` | `uuid` | not null; idempotency key |
| `program_release_id` | `uuid` | FK `program_releases on delete restrict` |
| `status` | `enrollment_status` | not null default `active` |
| `started_on` | `date` | not null; local date in the profile timezone at enrollment |
| `completed_at` | `timestamptz` | null; set when every program day has a completed session |
| `abandoned_at` | `timestamptz` | null |
| `restarted_from_enrollment_id` | `uuid` | null; FK `program_enrollments on delete set null`; the enrolment `restart_program` replaced (MED1, RFC-0011 §F.4) |
| `created_at`, `updated_at` | `timestamptz` | defaults; trigger |

Unique `(user_id, client_enrollment_id)`; partial unique `(user_id) where status = 'active'`; index `(user_id, status)`; check that `completed_at`/`abandoned_at` match `status`; since MED1 check `restarted_from_enrollment_id <> id` and index `(restarted_from_enrollment_id)`.

### `workout_sessions`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `user_id` | `uuid` | FK `auth.users on delete cascade` |
| `client_session_id` | `uuid` | not null; idempotency key |
| `enrollment_id` | `uuid` | FK `program_enrollments on delete cascade`; **null for a free session** (FW1) |
| `program_day_id` | `uuid` | FK `program_days on delete restrict`; **null for a free session** (FW1) |
| `workout_release_id` | `uuid` | FK `workout_releases on delete restrict`; copied from the program day for history, or the release the user previewed for a free session |
| `status` | `session_status` | not null default `active` |
| `started_at` | `timestamptz` | not null |
| `finished_at` | `timestamptz` | null or >= `started_at` and <= `started_at + interval '24 hours'` |
| `finished_local_date` | `date` | null; stamped at completion (S04-D16) |
| `active_duration_seconds` | `integer` | null or 0-86400 |
| `resumes_session_id` | `uuid` | BEP2: FK `workout_sessions on delete set null`; the partial session this one resumes; unique where not null (one resumption per partial session) |
| `resume_from_sort_order` | `smallint` | BEP2: null or >= 1; required when `resumes_session_id` is set; the position the resumption starts at |
| `created_at`, `updated_at` | `timestamptz` | defaults; trigger |

BEP2: the status shape is the named `workout_sessions_status_shape_ck` — `active` (no finish, day or time), `completed` and `partial` (finish, local day and active time), `abandoned` (finish only).

Unique `(user_id, client_session_id)`; partial unique `(user_id) where status = 'active'`; indexes `(user_id, started_at desc)`, `(enrollment_id, program_day_id, status)`; check that `finished_at`, `finished_local_date` and `active_duration_seconds` are null exactly when `status = 'active'`, and `finished_local_date` is non-null only when `completed`. `workout_sessions_plan_ck` (FW1): `(enrollment_id is null) = (program_day_id is null)`; both null is a free session. Free sessions cascade from `auth.users` like every other user row (ADR-0008 guest cleanup included); deleting an enrollment never touches them.

### `session_exercises`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `session_id` | `uuid` | FK `workout_sessions on delete cascade` |
| `sort_order` | `smallint` | >= 1; flattened block/item order |
| `workout_item_id` | `uuid` | FK `workout_items on delete restrict` |
| `prescribed_exercise_release_id` | `uuid` | FK `exercise_releases on delete restrict`; the item's exercise |
| `exercise_release_id` | `uuid` | FK `exercise_releases on delete restrict`; effective exercise after substitution |
| `substitution_reason` | `text` | null, <= 200 chars; required when the two release ids differ; since SEC2 (S19-F21) the start RPCs write only `user_choice` (`private.substitution_map`), so no free text lands here |
| `prescription` | `jsonb` | not null; snapshot v1 below |
| `created_at` | `timestamptz` | default |

Unique `(session_id, sort_order)`; index `(session_id)`.

Prescription snapshot v1 (`snapshot_version` is mandatory; S06 validates the shape with a check on the top-level keys):

```json
{
  "snapshot_version": 1,
  "block": {"sort_order": 2, "kind": "circuit", "rounds": 3, "rest_between_rounds_seconds": 60},
  "item": {"sort_order": 1, "target_kind": "reps", "target_min": 8, "target_max": 12, "sets": 3, "rest_seconds": 45, "tempo": null}
}
```

### `set_logs`

| Column | Type | Rules |
|---|---|---|
| `id` | `uuid` | PK |
| `session_id` | `uuid` | FK `workout_sessions on delete cascade` |
| `session_exercise_id` | `uuid` | FK `session_exercises on delete cascade` |
| `client_set_id` | `uuid` | not null; idempotency key |
| `round_number` | `smallint` | 1-50, default 1 |
| `set_number` | `smallint` | 1-99 |
| `completion_state` | `set_completion_state` | not null |
| `reps` | `smallint` | null or 0-1000 |
| `duration_seconds` | `integer` | null or 0-86400 |
| `distance_metres` | `numeric(9,2)` | null or 0-100000 |
| `load_kg` | `numeric(6,2)` | null or 0-1000 |
| `rpe` | `numeric(3,1)` | null or 1.0-10.0 in 0.5 steps |
| `performed_at` | `timestamptz` | not null |
| `created_at`, `updated_at` | `timestamptz` | defaults; trigger |

Unique `(session_id, client_set_id)`; unique `(session_exercise_id, round_number, set_number)`; check `completion_state = 'skipped' or (reps, duration_seconds, distance_metres) is not all null`; index `(session_id)`.

## Private schema objects

| Object | Purpose |
|---|---|
| `private.runtime_config(key text pk, value text not null, updated_at)` | environment marker; row `environment` is `local`/`development`/`staging`/`production`; absent means `production` |
| `private.release_events(id bigint identity pk, release_kind text, release_id uuid, from_status release_status, to_status release_status, actor text default current_user, note text, created_at)` | append-only review/publish log written by trigger (D-003 review record) |
| `private.set_updated_at()` | generic `before update` trigger |
| `private.environment() returns text` | `stable`; reads `runtime_config`, defaults to `production` |
| `private.current_local_date(p_instant timestamptz, p_timezone text) returns date` | `immutable`; `(p_instant at time zone p_timezone)::date` |
| `private.validate_profile()` | profile trigger (see `profiles`) |
| `private.validate_consent()` | consent trigger (see `user_consents`) |
| `private.has_required_consents(p_user uuid) returns boolean` | one consent per required kind whose version `is_current`; a kind without a current version fails closed |
| `private.has_effective_entitlement(p_user uuid, p_entitlement uuid) returns boolean` | see entitlement boundary |
| `private.can_access_program_release(p_user uuid, p_release uuid) returns boolean` | see entitlement boundary |
| `private.guard_release_transition()` | `before update or delete` on the three release tables; dispatches on `TG_TABLE_NAME` |
| `private.guard_release_child()` | `before insert or update or delete` on every release child table; parent must be `draft`; a missing parent (cascade of a draft delete) is allowed |
| `private.log_release_event()` | `after insert or update of status` on the three release tables |
| `private.validate_exercise_release_publish(p_release uuid)`, `private.validate_program_release_publish(p_release uuid)`, `private.validate_workout_release_publish(p_release uuid)` | publish preconditions; raise `RELEASE_PUBLISH_BLOCKED` with a JSON `DETAIL` naming the failed rule, or `PLACEHOLDER_MEDIA_FORBIDDEN` |
| `private.validate_exercise_alternative()` | rejects self-referencing alternatives |
| `private.import_exercise_catalog(p_manifest, p_payload, p_dry_run, p_allow_new_release)` | S11; the reviewed trusted-admin import of the frozen exercise list (`security invoker`, unreachable by any Data API role) |
| `private.import_program_catalog(p_manifest, p_payload, p_dry_run, p_allow_new_release)` | S14; the same import path for the frozen workouts and programs, planned workouts first, then programs |
| `private.workout_release_canonical(p_release uuid)`, `private.workout_payload_canonical(p_entry jsonb)`, `private.program_release_canonical(p_release uuid)`, `private.program_payload_canonical(p_entry jsonb, p_workout_fingerprints jsonb)` | S14; the canonical jsonb shapes whose `md5` is the content fingerprint the program import compares (S14-D03) |
| `private.free_access_until() returns timestamptz`, `private.free_access_active() returns boolean` | S17; read `runtime_config.free_access_until` (G-07, D-018) and answer whether the free-access window is active `now()`; called from `private.can_access_program_release()` and from `start_workout`'s own inline entitlement check, never from a client-reachable invoker object (S17-D01) |
| `private.grant_founders_membership(p_user uuid, p_now timestamptz default now()) returns boolean` | SE1; inserts the founders' grant when eligible (`on conflict do nothing` on the grant table's unique key) and answers whether this call inserted it; raises `22023` on an inverted window or a month count outside 1..24 and `22P02`/`22007` on an unparseable value |
| `private.founders_membership_on_auth_user()` | SE1; trigger function, `security definer` owned by `postgres` (GoTrue writes `auth.users` as `supabase_auth_admin`), bound to `auth.users` as `azm_founders_membership_on_insert` (`after insert ... when (new.is_anonymous is false)`) and `azm_founders_membership_on_link` (`after update of is_anonymous ... when (old.is_anonymous is true and new.is_anonymous is false)`); turns every error into a warning so a sign-up or a link never fails on the grant |
| `private.reconcile_founders_grants(p_now timestamptz default now(), p_limit integer default 1000) returns integer` | SE1; grants every eligible account still missing its founders' grant, oldest first, at most `p_limit` per run; pg_cron job `azm_reconcile_founders_grants` every 15 minutes as `postgres` (backstop and day-1 backfill) |
| `private.sync_free_access_state()` | S17; mirrors the `free_access_until` key into `public.free_access_state`. Bound twice on `private.runtime_config`: `after insert or update or delete ... for each row`, and `after truncate ... for each statement`. Clears the mirror on delete, on truncate, and when the key is renamed away, so the readable copy can never outlive the source value (S17-D01, S17-D07) |

Release transition rules enforced by `private.guard_release_transition()`:

| From | To | Result |
|---|---|---|
| `draft` | `draft` | any column change allowed |
| `draft` | `published` | run the publish validation; stamp `published_at = now()` and `published_by`; rely on the partial unique index for the single-published rule |
| `draft` | `retired` | `RELEASE_TRANSITION_INVALID`; delete the draft instead |
| `published` | `retired` | only `status`, `retired_at` (stamped `now()`) and `updated_at` may change; any other difference is `RELEASE_IMMUTABLE` |
| `published` | anything else | `RELEASE_IMMUTABLE` |
| `retired` | anything | `RELEASE_IMMUTABLE` |
| delete | non-draft | `RELEASE_IMMUTABLE`; deleting a draft cascades to its children |

Child tables covered by `private.guard_release_child()`: `exercise_translations`, `exercise_equipment`, `exercise_muscles`, `exercise_alternatives`, `exercise_media`, `exercise_joint_loads` and `exercise_relations` (CNT3a), `program_translations`, `program_days`, `program_release_entitlements`, `workout_release_translations`, `workout_blocks`, `workout_items` (parent resolved through `workout_blocks`). `program_release_entitlements` is guarded so the MVP invariant cannot change silently; the monetization RFC decides how a future requirement is attached without mutating content.

## RPC summary

All fourteen functions (six until FW1, seven until FB1, eight until SB2, nine until SB3a, twelve until CW1a; S19 correction): `language plpgsql`, `security definer`, `set search_path = ''`, owner `postgres`, `revoke execute from public, anon`, `grant execute to authenticated`, first statement resolves `auth.uid()` and raises `AUTH_REQUIRED` when null. Full signatures, validation, idempotency and JSON responses are in the versioned contracts.

| Function | Effect |
|---|---|
| `enroll_in_program(p_client_enrollment_id, p_program_release_id)` | creates the single active enrollment after access and onboarding checks; idempotent on the client id; `ONBOARDING_INCOMPLETE.details.missing` names the absent prerequisites (S14-D05) |
| `leave_program(p_enrollment_id)` | active -> abandoned; refuses while a session is active |
| `start_workout(p_client_session_id, p_enrollment_id, p_program_day_id, p_started_at, p_substitutions)` | creates the session and its immutable exercise snapshot atomically; idempotent on the client id; the pinned release may be `published` or `retired` and the entitlement is re-checked (S14-D06) |
| `start_free_workout(p_client_session_id, p_workout_release_id, p_started_at, p_substitutions)` | FW1, RFC-0003: starts a listed workout with no enrollment; the four consents are the only prerequisite; the listing's entitlement is judged at `now()`; a release retired or unlisted after `p_started_at` still lands; the same snapshot helper as `start_workout`; each start RPC refuses the other's ids |
| `adjust_program_difficulty(p_client_adjustment_id, p_enrollment_id, p_level, p_source)` | FB1, RFC-0004: appends the enrolment's new absolute difficulty level (`-2`..`2`) to `program_enrollment_adjustments` under a lock on the enrolment; idempotent on the client id; fails closed (`ADJUSTMENT_UNAVAILABLE`) without a usable rule version; at most 10 changes per enrolment per 24 hours. `start_workout` applies the level effective at `p_started_at` |
| `record_set_logs(p_client_session_id, p_sets)` | atomic idempotent upsert of up to 200 set logs for an active session |
| `complete_workout(p_client_session_id, p_finished_at, p_active_duration_seconds)` | completes exactly once, stamps `finished_local_date`, returns totals, auto-completes the enrollment |
| `abandon_workout(p_client_session_id, p_finished_at)` | active -> abandoned exactly once; the 24-hour cap applies here too (`SESSION_DURATION_INVALID`, S14-D07) |
| `delete_my_account(p_confirm)` | SB2, ADR-0010: deletes the caller's own `auth.users` row behind the fixed token `DELETE_MY_ACCOUNT` (otherwise `INVALID_ARGUMENT`); the cascades empty every user-owned table; a caller whose user row is already gone gets `AUTH_REQUIRED` (row added by S19) |

## Indexes and integrity checklist

- Every FK used in joins or policies has an index: `(exercise_id, status)`, `(program_id, status)`, `(workout_id, status)`, all child `*_release_id` columns, `workout_items(workout_block_id)`, `program_days(workout_release_id)`, `exercise_media(media_asset_id)`, `session_exercises(session_id)`, `set_logs(session_id)`, `set_logs(session_exercise_id)`.
- Hot paths: `workout_sessions(user_id, started_at desc)`, `program_enrollments(user_id, status)`, `body_measurements(user_id, measured_at desc)`, `user_entitlement_grants(user_id, entitlement_id) where revoked_at is null`, translation PKs on `(release_id, locale)`.
- All counts, durations, distances and loads reject negative values; RPE uses the 1-10 scale in 0.5 steps.
- Schedule and order values are positive and unique within their parent.
- Client-generated UUIDs make retried enrollment/session/set/measurement writes idempotent.
- State transitions are validated in RPCs and triggers; `completed` and `abandoned` are terminal for sessions and enrollments.
- JSONB appears only in `session_exercises.prescription`.

## Migration order for S06

Timestamps come from `supabase migration new`; the order is fixed:

1. `baseline_security`: corrective removal of `ensure_rls`/`public.rls_auto_enable()`, default-privilege opt-out, `private` schema, `runtime_config`, `release_events`, `set_updated_at`, `environment`, `current_local_date`.
2. `enum_types`.
3. `reference_data`: goals, equipment, muscle groups, translations, grants, RLS.
4. `identity`: profiles, user goals/equipment, legal document versions, consents, body measurements, triggers, grants, RLS.
5. `entitlements`: definitions, grants table, helpers, grants, RLS.
6. `catalog`: exercises, releases, translations, equipment/muscle relations, alternatives, media assets, exercise media, guards, grants, RLS.
7. `programs_workouts`: programs, workouts, releases, translations, blocks, items, days, release entitlements, guards, grants, RLS.
8. `execution`: enrollments, sessions, session exercises, set logs, grants, RLS.
9. `rpcs`: the six functions and their execute grants.
10. `storage`: bucket `exercise-media` and its policy.

`supabase/seed.sql` inserts synthetic reference codes with both locales, the four legal document kinds in both locales as current versions, the `premium` definition with no mappings or grants, at least three published exercises with placeholder media, one published workout and one published two-day program, plus `runtime_config.environment = 'development'` (the seed is applied only to the development project under ADR-0006). pgTAP test functions live under `supabase/tests/` and cover the [access matrix](ACCESS_MATRIX.md) test ids. The chain is valid only after a clean `supabase db reset --linked` replay on the development project and the multi-identity test run in [S06 acceptance criteria](S06_ACCEPTANCE_CRITERIA.md).

## S06 implementation notes

Corrections recorded while implementing the chain; none changes a grant, policy or RPC contract semantics.

| ID | Note |
|---|---|
| S06-D01 | pgTAP test functions live under `backend/supabase/tests/database/` (the existing layout) and run through `backend/supabase/tests/run.mjs` or the MCP `execute_sql` tool; the `tests` schema is never created by a migration. |
| S06-D02 | `private.release_events` is created in the `catalog` migration because it depends on `release_status` from `enum_types`, not in `baseline_security`. |
| S06-D03 | `private.validate_profile()` is `security definer` so the trigger, which fires as the authenticated user, can call `private.has_required_consents()` and read consent evidence; it validates only the row that RLS already pinned to `auth.uid()`. `P-005` still allows only the six RPCs to be `security definer` in `public`. |
| S06-D04 | Error code `INVALID_ARGUMENT` (`PT422`, detail `field`) covers null required RPC parameters; the error-codes contract is 1.1.0. |
| S06-D05 | Private helpers beyond the S04 list: `api_error`, `child_release_status`, `enrollment_json`, `session_json`, `session_totals` and `completion_json`; the chain creates 21 private functions and 6 public RPCs. |
| S06-D06 | Per-schema `alter default privileges` cannot remove PostgreSQL's built-in `EXECUTE` grant to `PUBLIC` on functions (per-schema entries only add to the global defaults; the dry run showed 21 private functions still executable). Every migration that creates functions therefore ends with an explicit revoke sweep over `private`, public RPCs revoke explicitly, and the baseline postcondition plus `P-005` assert that no `public`/`private` function is executable by `PUBLIC` or `anon`. |
| S06-D07 | `private.validate_consent()` raises its error inline instead of calling `private.api_error()`, because it runs as the inserting user, who has no `USAGE` on `private`. |
| S06-D08 | Migration 11 `rpc_lint_fixes` redefines `public.start_workout` (the plpgsql record variable clashed with the `r` table alias, reported by `supabase db lint --linked` as an error) and `public.record_set_logs` (loop index declared explicitly). Signatures, grants, `search_path` and behaviour are unchanged; lint is clean afterwards. |
| S06-D09 | `supabase db reset --linked` drops user-created entities but keeps policies on the platform-owned `storage.objects`, so the `storage` migration drops and recreates `exercise_media_select_released`; `db reset --linked` reloads `seed.sql` by default and `--include-seed` is not a CLI 2.116.0 flag (the scripts use `--yes` to skip the interactive confirmation). |
| S06-D10 | The drift-path proof (CM-04a) applied the baseline migration alone through the MCP `apply_migration` tool on the owner's instruction before the CLI was linked; the Security Advisor lints `0028`/`0029` disappeared with it. The subsequent `db reset --linked` replays from the committed files replaced that migration record, so the remote history is exactly the eleven files. This is a one-time exception to ADR-0006 item 3, recorded here and in the S06 apply handoff. |

## S08 implementation notes

Auth configuration and onboarding verification on the applied S06 schema; no migration was added because no schema gap was found.

| ID | Note |
|---|---|
| S08-D01 | Auth deep links use the custom scheme of the provisional D-008 bundle id: `site_url = com.azm.fit://auth`, allow-list `com.azm.fit://auth/confirm` and `com.azm.fit://auth/reset` (the two S07 router paths). GoTrue accepted the custom scheme through `supabase config push`. If D-008 changes or staging/production adopt `https` App Links, the allow-list gains entries and the paths stay. |
| S08-D02 | Email links are `{{ .ConfirmationURL }}` (GoTrue-hosted verify plus redirect to the allow-listed deep link), not `{{ .TokenHash }}` exchange. Reason: the free-tier development project with the default email provider cannot modify templates (platform rejection recorded on 2026-09-04), so the platform default templates, which use the hosted link, are what development sends; one client flow for every tier beats two. Consequence for S09: the S07 `verifyOTP(token:)` calls are replaced by deep-link session detection (`contracts/backend/auth-email.v1.md`). |
| S08-D03 | Password policy is length only, `minimum_password_length = 8`, `password_requirements = ""`, matching the S07 client rule; composition rules would need a same-wave client change. |
| S08-D04 | No schema change: the S06 grants, policies and triggers already cover the S07 onboarding sequence, including the `ON CONFLICT DO UPDATE` upsert path of `profiles`, the `PATCH`-style completion, and locale-independent required consents. Proven by new pgTAP `T-080` (S07 statement shapes and replay), `T-081` (mixed-locale consents; `CONSENTS_MISSING.details.missing_kinds`) and `T-082` (legal document visibility and consent ownership) in `backend/supabase/tests/database/210_onboarding_sequence.sql`; these ids are reserved here until `ACCESS_MATRIX.md` (outside the S08 lane) lists them. |
| S08-D05 | The S07 client's plain consent insert is not idempotent (`23505` on replay, `T-080`); the contract shape is `ignore-duplicates`, and on `user_consents` it only works with the explicit conflict target `on_conflict=user_id,legal_document_version_id`, because PostgREST otherwise resolves on the surrogate primary key `id` (proven over REST on 2026-09-04: `409 23505` without the target, `201 []` with it). Reported to S09 (client) and to the data-access contract owner (a 1.0.1 clarification of the "Writable resources" row); not patched here. |
| S08-D06 | The magic-link template is committed as a no-link, no-code message so `POST /otp` and `/magiclink` cannot sign anyone in once templates are pushed; until custom SMTP exists the platform default template stays functional on development and the client never calls those endpoints. |
## S11 implementation notes

The D-010 content freeze, the reviewed import path and the proprietary-media rules. Two forward
migrations were added (12 and 13); no S06 migration was edited and no grant, policy or RPC contract
semantics changed.

| ID | Note |
|---|---|
| S11-D01 | The D-010 launch list is frozen as `backend/content/exercise-catalog.v1.json` version 1.0.0: 30 exercises with both approved locales, muscles, equipment, alternatives and media metadata. It invents no reference code, so the S04-D18 lists of goals, equipment and muscle groups are frozen exactly as S06 shipped them. The first four entries keep the S06 ids and slugs, so the seeded workouts, the program and every pgTAP fixture that names them keep resolving. D-010 also mentions a program list; programs and workouts stay with S14, which owns program releases, and the development seed keeps the two synthetic S06 workouts and the one program. |
| S11-D02 | The import path is `private.import_exercise_catalog(p_manifest, p_payload, p_dry_run, p_allow_new_release)`, created by migration `20260905120002_content_import.sql`. A function, not a script, because D-005 requires a reviewable and repeatable editor workflow, S04-D02 restricts content writes to `postgres`, and a `private` function is reviewed once as a migration, is unreachable by any Data API role (S04-D01) and can be exercised by pgTAP with small synthetic payloads. It is `security invoker`, so it lends its privileges to nobody, and `P-005` still holds. |
| S11-D03 | The import never publishes directly. It inserts a `draft` release with all its children and then runs `update ... set status = 'published'`, so `private.guard_release_transition()` and `private.validate_exercise_release_publish()` decide whether a release may go live and `private.release_events` records `draft` then `published` (`T-092`). It never writes `published_at`, never touches a published or retired row, and supersedes a changed entry only by retiring the old release and creating the next `release_number` (`T-094`). |
| S11-D04 | Idempotency is a content fingerprint, not a timestamp: `md5` of a canonical JSONB of difficulty, both translations, muscles, equipment, alternatives and media, built identically from the payload and from the database rows. Equal fingerprint means `skipped`; a difference is `blocked` unless the caller passes `p_allow_new_release`. Provenance columns and ids are deliberately outside the fingerprint, so re-running the import after a reset is a no-op rather than a new release (`T-093`). |
| S11-D05 | The media variant follows `private.environment()`: `local`/`development` import the `bundled_placeholder` assets, every other environment the `supabase_storage` metadata. Development therefore holds 30 placeholder assets and zero Storage-backed assets, no proprietary file is uploaded anywhere, and the S04-D15 guard still refuses to publish placeholder media outside development (`T-091`, `T-099`). |
| S11-D06 | Migration `20260905120001_media_rights.sql` makes two accepted rules enforceable: an `azm_proprietary` asset must carry a `rights_reference` of 1-200 characters (D-003 makes the AZM rights record a release gate), and `object_path` must match `exercises/<slug>/<release_number>/<primary_image|primary_video|thumbnail>.<jpg|jpeg|png|webp|mp4>`, the naming the access matrix already fixed for the Storage policy. Both are trusted-admin write rules on a table no Data API role can write (S04-D03), so no client-visible constraint tightened and no contract changed. `tests.make_exercise_release()` now supplies a rights reference for its proprietary fixture. |
| S11-D07 | `placeholder_key` is derived, not authored: `placeholder_<slug with '-' replaced by '_'>`. The S06 seed had used `placeholder_squat` and `placeholder_pushup`; the frozen keys are `placeholder_bodyweight_squat` and `placeholder_push_up`. The rule and the `object_path` rule are published in `data-access.v1.md` 1.0.2 so S10 knows which bundled assets to add and never composes either string itself. |
| S11-D08 | The seed is split so the generated catalog can sit between the reference data and the schedule that consumes it: `seed.sql` (runtime config, reference data, legal documents, entitlement definition), `seed/010_exercise_catalog.sql` (generated, the import call) and `seed/020_programs_workouts.sql` (the S06 workouts and program, moved verbatim). The order is `config.toml` `[db.seed] sql_paths`. `supabase db reset --linked --yes` is therefore the real-mode import on development. |
| S11-D09 | Only `primary_image` is imported, for all 30 entries in both variants, so the two variants have the same row shape and one fingerprint rule. The `primary_video`/`thumbnail` roles and the `video/mp4` kind stay modelled and are proven by `T-098` against a real proprietary video asset, rather than by shipping placeholder videos that S10 would have to bundle without a source. |
| S11-D10 | Recorded exception to "never edit an applied migration": `20260905120002_content_import.sql` was corrected in place after `supabase db lint --linked` flagged `v_blocked text[] := '{}'` (`42804`, an untyped literal assigned to `text[]`). The migration had been applied only to the development project, only in this unmerged session, and `supabase db reset --linked --yes` replays the chain from the files, so no environment can hold the superseded definition; two clean replays afterwards produced identical catalog digests and a clean lint. The alternative, the S06-D08 pattern of a forward-fix file, would have duplicated a 250-line function body to add one cast. A migration that has been merged into `main` still gets a corrective file, never an edit. |

## S12 implementation notes

What the catalog integration found when the S10 client met the S11 data on the development project.
No schema, grant, policy, index, migration or RPC changed: every item below is a read-shape or a
client decision, and `data-access.v1.md` 1.0.3 records the ones that are contract.

| ID | Note |
|---|---|
| S12-D01 | `exercises` is reachable from `exercise_releases` through two relationships — `exercise_releases_exercise_id_fkey` and the many-to-many via `exercise_alternatives` — so an unqualified `exercises(slug)` embed answers `300 PGRST201`. The contract's own catalog example carried the unqualified form from S04 to 1.0.2 and was therefore never executable; it was not caught earlier because S05-S10 ran against mocks and S06/S11 exercised the tables through SQL, not PostgREST. The fix is naming the constraint in the embed. The lesson is that a contract query example is not evidence until something has run it. |
| S12-D02 | `fitness_level` is decoded by two different Dart enums on purpose. `profile.dart`'s `FitnessLevel` is a write enum and stays closed, because the app must never send the server a value it does not understand. `catalog.dart`'s `ExerciseDifficulty` is a read enum and carries an `unknown` member, because the contract makes adding an enum value a minor bump and a client that crashed on one would blank the whole catalog. Every client-visible read enum (`muscle_role`, `equipment_requirement`, `media_role`, `media_kind`, `storage_provider`) follows the read rule. |
| S12-D03 | `release_number` is not a usable sort key for the launch catalog: all 30 releases are number 1, so the ordering cannot distinguish them. Demonstrated on development in a rolled-back transaction — one `update` to a single row changed all 20 positions of page 1 and pushed one release off it, which under paging means a lost row and a duplicated one. `order=release_number.desc,id.asc` was stable across the same mutation. Ordering by the embedded `exercises(slug)` is not an option: PostgREST rejects it with `PGRST100`, so a locale-aware alphabetical catalog needs a server-side change (a sortable column or a view) and is deliberately not in v1. |
| S12-D04 | Muscle and equipment filters are carried by a **second** aliased `!inner` embed (`mfilter`, `efilter`) rather than by making the display embed inner. An inner display embed would return only the matched row, so an exercise filtered to `quadriceps` would render as if quadriceps were its only muscle. The duplicate embed costs one extra join on an indexed composite key and keeps the card honest. |
| S12-D05 | Has-more comes from `Prefer: count=exact` and the `Content-Range` total, not from "the page came back full", which is wrong whenever the result is an exact multiple of the page size. The exact count is affordable because D-010 bounds the catalog; if a catalog ever reaches thousands of releases this is the first thing to revisit. |
| S12-D06 | Search wildcards are **removed**, not escaped. PostgREST honours no escape for them: `name.ilike."*\%*"` and `name.ilike."*\_*"` were both sent to development and both still matched every published release, exactly like the unescaped forms. The strip happens in `CatalogQuery`, above the backend boundary, so a mock-backed test and a live call search for the same string. |
| S12-D07 | `exercise_translations.instruction_steps` and `coaching_cues` have existed since the S06 baseline and are covered by the same table grant and policy as `name`/`summary`; 1.0.2 simply did not list them, which is the whole of gap S10-02. Publishing them in 1.0.3 needed no migration. This is the second time in one session that a contract omission looked like a missing feature — both are read-shape documentation debt, not schema debt. |
| S12-D08 | Filter option lists and their labels come from `muscle_groups` and `equipment`, not from the loaded page and not from the app's ARB. Deriving them from the page breaks once the server applies the filter (the values being filtered away leave the page with them). Hard-coding them in ARB had already broken: the S10 `switch` covered 4 of the 11 muscle groups and none of the 8 equipment codes the real catalog uses, so it labelled the rest "Other". Reference rows carry approved `ar`/`en` names, so this also removes eight duplicated translations from the app. |
| S12-D09 | All 30 `bundled_placeholder` assets are generated from the frozen content list by `frontend/tool/generate_placeholder_media.dart` and resolved through a generated registry, never by composing a path from `placeholder_key` at the call site. A key with no bundled asset therefore renders the explicit localized missing-media state instead of an asset-not-found. A test reads the same frozen JSON the import reads, so adding an exercise without regenerating fails in the suite rather than shipping 1 of 31 exercises with no image. |

## S14 implementation notes

The D-010 program freeze, the program import path, and the RPC reconciliation against the
contracts, all proven on the development project. Two forward migrations were added (14 and 15);
no earlier migration was edited and no grant or policy changed.

| ID | Note |
|---|---|
| S14-D01 | The D-010 program list is frozen as `backend/content/program-catalog.v1.json` version 1.0.0: 11 workouts (33 blocks, 62 items) and 6 programs (53 days) covering all four goals and all three difficulties, each with both approved locales. Every item names an exercise by slug from the S11 list, so no exercise, reference code or media is invented. `full-body-a`, `full-body-b` and `home-start` keep every S06 id (releases, blocks, items, days), so `tests.program_release()`, `tests.day_1()`, `tests.item_squat()` and the S05 contract fixtures keep resolving. Block and item order is the array order and the generator emits `sort_order`, so a duplicate position cannot be authored. `backend/scripts/programs.mjs` validates the list offline against the exercise list and renders `backend/supabase/seed/020_programs_workouts.sql`, which is generated from S14 on (the S06 hand-written file is superseded byte-for-byte in content). |
| S14-D02 | The import is `private.import_program_catalog(p_manifest, p_payload, p_dry_run, p_allow_new_release)` (migration `20260905180001_program_import.sql`), the S11-D02 pattern applied to workouts and programs: `security invoker`, in `private`, preconditions that raise before any write and name the entry, a dry run that writes nothing, a `scope/item/action/detail` report, and publication only through `update ... set status = 'published'`. Workouts are planned and applied before programs, because a day resolves its workout to the published release that exists after phase 1. |
| S14-D03 | Idempotency is a content fingerprint built by four `private.*_canonical()` helpers: the same jsonb shape from the payload and from the rows, then `md5` of its text. A workout's shape carries the estimated duration, both translations and every block with its items (exercise **slug**, target kind, `numeric(8,2)` targets, sets, rest, tempo); a program's shape carries goal code, difficulty, duration, sessions per week, both translations and every day with its workout slug **and that workout's fingerprint**. A changed workout therefore changes every program that schedules it. Numbers are cast to the column type on both sides (`10` and `10.00` must fingerprint alike) and provenance columns and ids stay outside the fingerprint, so a replay after a reset is a no-op (`T-103`). |
| S14-D04 | Superseding rules. A changed entry is `blocked` unless `p_allow_new_release`; with it, the published release is retired and `release_number + 1` is created (`T-104`). A workout may be superseded only when every published program that schedules its current release is in the same payload, so the import never leaves a published program pointing at a retired workout release (`T-105`). Existing enrollments are untouched either way: they pin their program release, which stays readable and keeps serving them (S14-D06). |
| S14-D05 | `enroll_in_program` reported `ONBOARDING_INCOMPLETE` with `details.missing = ["onboarding"]`, a value outside the vocabulary `error-codes.v1.md` publishes. Migration `20260905180002_rpc_reconciliation.sql` computes the list with the same rules as `private.validate_profile()` (`consents`, `goal`, `fitness_level`, `training_days_per_week`) and reports `["onboarding_completed_at"]` when every prerequisite exists but the completion upsert was never sent (`T-108`; error-codes 1.1.1, rpc-program-enrollment 1.0.1). Found by running every documented error case for real; the S06 tests asserted the code, not the detail. |
| S14-D06 | A retired pinned release keeps serving its enrollment. `start_workout` called `private.can_access_program_release()`, which requires `published`, so a user enrolled in a release that was later retired (a content correction, S14-D04) got `RELEASE_NOT_AVAILABLE` on every start and was stranded with no way to finish or to re-enroll in the same release. `data-access.v1.md` has promised since S04 that retired releases stay readable "so history and an existing enrollment keep resolving", and MVP scope says a user enrolls in a *fixed* release. The re-check now accepts `published` or `retired` for the enrollment's own release and still re-checks the entitlement (`T-110`; rpc-workout-runtime 1.0.2). New enrollments into a retired release remain `RELEASE_NOT_AVAILABLE`. This is a behaviour change on an accepted RPC; the owner accepted it on 2026-09-06. |
| S14-D07 | The 24-hour session cap was enforced on `abandon_workout` (`SESSION_DURATION_INVALID`, the table check would refuse the row otherwise) but the runtime contract listed it only for `complete_workout`. Documented rather than changed: a stale session must be closed with a `finished_at` inside its own window, never with "now" (`T-109`; rpc-workout-runtime 1.0.2, error-codes 1.1.1). |
| S14-D08 | PostgREST returns `prescription.item.target_min`/`target_max` as `numeric(8,2)` decimals (`30.00`) and `totals.total_volume_kg` as a decimal (`240.00`), while the contract fixtures show integers. The client already decodes them as `num` (S05), so nothing broke, but the contract now says so (rpc-workout-runtime 1.0.2) because a client that decoded `int` would crash on the first real response. |
| S14-D09 | "Every week from 1 to `duration_weeks` carries exactly `sessions_per_week` days at distinct positions" is a content rule enforced by the generator and the import, not by a constraint. The schema keeps the S04 rule (a week inside the duration, unique `(week, day)`), because a future program may legitimately taper; the import is where launch content is reviewed. |
| S14-D10 | An exercise re-release (S11-D04 supersede) does not re-release the workouts that prescribe it: the workout fingerprint uses the exercise **slug**, and `workout_items.exercise_release_id` keeps pointing at the retired exercise release, which stays readable by id. Sessions snapshot the exercise release at start (S04-D19), so history is unaffected. Refreshing workouts after an exercise correction is a content decision (edit the workout list, or accept the pinned release); the import never does it silently. |
| S14-D11 | **Recorded exception to the CLI-only application path (ADR-0006 item 3).** During the session, host `YOUSEF` could not reach the pooler's session port (`aws-0-ap-northeast-2.pooler.supabase.com:5432`, "Connection timed out" on four `supabase db push` attempts over about an hour, while port 6543 and the REST/Auth endpoints answered), so migrations 14 and 15 were applied through the MCP `execute_sql` tool as `postgres`, byte-for-byte the committed files (md5 `916eef44170b3282d54d04aaa9c9c5b2` and `4c24f59c7039e591e7eba02e7fe2f8d0`), and recorded in `supabase_migrations.schema_migrations` under their file versions so `supabase migration list --linked` stays 15/15 and `db push` has nothing to replay. The generated seed was run the same way (the real import: 9 workouts and 5 programs created, the three S06 rows skipped by fingerprint), and the pgTAP suite through the S06 procedure (files loaded through MCP, `runtests()` in a rolled-back transaction, harness dropped afterwards). What could not run without the CLI is recorded `NOT_RUN` in the S14 handoff: the two clean `db reset --linked --yes` replays with snapshot digests and `db lint --linked`. The next session with connectivity runs them first; the files are authoritative and the replay is what makes the incremental state (S06 `home-start` rows still carry `published_by = 'seed'`, the one failing `T-100` assertion) identical to a fresh one. |
| S14-D12 | The paged reads S13 needs have a total order and are proven over PostgREST, not only in SQL: `program_days` on `(week_number, day_number)`, `workout_blocks` on `(workout_release_id, sort_order)`, `workout_items` on `(workout_block_id, sort_order)`, all unique constraints (`T-101`), and the program catalog on `difficulty.asc,id.asc`. Embedded rows are ordered with `<alias>.order=...`, nested as deep as the embed, and the parameter is honoured (a `desc` variant reversed the rows). Two more ambiguous embeds exist beyond the S12 one: `exercises` under `workout_items -> exercise_releases` (same hint as the catalog) and `exercise_releases` under `session_exercises` (two foreign keys, prescribed and effective); both answer `300 PGRST201` unhinted and are now written with their foreign-key names in `data-access.v1.md` 1.0.4. |

## S15 implementation notes

S15 (integration) put the S13 schedule and player on the 1.0.4 read shapes and the reconciled
RPCs and proved the vertical slice on the `azm_api35` emulator against the development project
with one synthetic user, deleted afterwards. **No migration, grant, policy, function or contract
changed**; every note below is a client-side finding or rule recorded so the backend lane can see
what the client now relies on. Evidence is in `docs/handoffs/S15-vertical-slice.md`.

| ID | Note |
|---|---|
| S15-D01 | The Dart PostgREST client (`postgrest` 2.9.1) defaults `order()` to **descending**, so the S13 nested orders on `days`, `blocks` and `blocks.items` went out as `.desc` while the client re-sorted locally on the unique keys and nothing failed. Every nested order now spells `ascending: true`, and a test captures the wire query of the four reads (`test/core/backend/supabase_read_shapes_test.dart`) instead of only the select string; the contract's `release.days.order=week_number.asc,day_number.asc` is what reaches the server. |
| S15-D02 | The schedule and catalog selects read one more column of the `program_releases` embed they already carry, `status`, so an enrollment pinned to a release retired after enrollment (S14-D06, owner-accepted 2026-09-06) is announced as "program updated" on Home and the schedule and keeps running unchanged; the client never asks the user to re-enroll and the catalog never lists the retired release. The column is covered by the existing table grant and policy, so the contract example was not changed; the fixtures carry `status` and default it to `published` when absent. |
| S15-D03 | The client closes a session inside its own window: `finished_at` is `min(now, started_at + 24 h)` and `active_duration_seconds` is capped at `min(accumulated, elapsed + 60, 86400)` for both `complete_workout` and `abandon_workout` (S14-D07). `SESSION_ACTIVE_EXISTS` on a conflicting session older than the cap is resolved by reading its `started_at` from the enrollment history and abandoning it at `started_at + 24 h`; the mock reproduces the cap (`field: finished_at`) so the rule is unit-tested. |
| S15-D04 | `SESSION_NOT_ACTIVE` on a `record_set_logs` batch while the user is still training converges immediately (history read by `client_session_id`, local status set to the server's `completed`/`abandoned`, the rejected sets kept as `failed`, the session flagged `closed_by_server`) instead of waiting for a completion that would never be sent; the summary says the workout was closed elsewhere and shows the server's record. |
| S15-D05 | A `start_workout` refused for a reason no retry can fix (`ENROLLMENT_NOT_FOUND`/`ENROLLMENT_NOT_ACTIVE`, `PROGRAM_DAY_NOT_FOUND`, `RELEASE_NOT_AVAILABLE`, `ENTITLEMENT_REQUIRED`, `IDEMPOTENCY_PAYLOAD_MISMATCH`, any 4xx-class kind except `SESSION_ACTIVE_EXISTS`) is surfaced in the player with its localized message and an explicit discard, and Home re-reads the enrollment; transport, server and expired-session failures keep retrying with the same client ids. `ONBOARDING_INCOMPLETE.details.missing` is reproduced by the mock in the T-108 vocabulary and order. |
| S15-D06 | Gap G-07 (`free_access_until` read path, SD1) is **left for the backend row** on purpose: no launch program carries an entitlement requirement (`T-070`), so the client has nothing to gate today, and the read path needs a `security definer` function or exposed view plus a helper change with pgTAP, which is backend-owned work (S17 or a small `SB1` row before it). |

## S17 implementation notes

S17 (backend) closed gap G-07 and defined the progress metrics (`contracts/backend/metrics.v1.md`
1.0.0). Three forward migrations were added (16, 17 and 18 by file order, `20260906090001`,
`20260906090002` and `20260906090003`); no earlier migration was edited, and no grant, policy or RPC
signature changed.

`20260906090003` is the independent review pass's correction migration and `20260906090004` the
coordinator's, both written before the merge gate: `S17-D01` to `S17-D05` record what S17 decided,
`S17-D06` to `S17-D08` what the review changed, and `S17-D09` what the coordinator changed after the
owner confirmed `S17-D06`. Where they disagree, `S17-D06`..`S17-D09` are current.

| ID | Note |
|---|---|
| S17-D01 | G-07's read path cannot be a plain view or a new `security invoker` object over `private.runtime_config`: `private` has no `USAGE` grant for `anon`/`authenticated` (S04-D01), enforced by `P-003` and the baseline migration's own postcondition, so an invoker object would fail for every real caller, and a plain (definer-by-default) view over it trips the Security Advisor's `0010` "security definer view" lint. A new `SECURITY DEFINER` public function was the SD1 handoff's other suggested option, but the session prompt keeps P-005 at exactly six. The resolution: `private.runtime_config` stays the sole writable source (Studio-managed, D-018, exactly like the existing `environment` row), and `public.free_access_state` is a read-only singleton table that a trigger (`private.sync_free_access_state()`) keeps in sync whenever the `free_access_until` key changes. `private.can_access_program_release()` (called by `enroll_in_program`) and `start_workout`'s own inline entitlement check (a separate code path since S14-D06) both gained one clause each, calling the new `private.free_access_active()` helper; both run inside their own `SECURITY DEFINER` RPC's execution context exactly as `private.has_effective_entitlement()` already does, so calling a `private` helper from them is unaffected by the schema boundary. `T-120`/`T-121` prove both call sites independently. |
| S17-D02 | `active_duration_seconds` is summed over `completed` sessions only in `metrics_totals`, not `completed` and `abandoned` as first drafted: `abandon_workout` (rpcs migration 9) never sets the column, and the table's own status check constraint requires it null for `abandoned` (and for `active`), non-null only for `completed`. Found by running the real RPC in the accuracy test (`complete_workout`'s own `active_duration_seconds <= elapsed + 60` check rejected an unrealistic value first, which is what surfaced the abandon-side fact); the formula and its comment were corrected before merge. |
| S17-D03 | `metrics_totals`/`metrics_weekly_goal`/`metrics_program_progress` are views with `security_invoker = true`, not `SECURITY DEFINER` functions: the invoking role's own privileges and RLS govern every underlying read exactly as if the client queried `workout_sessions`/`set_logs`/`program_enrollments`/`profiles`/`program_days` directly, so P-005 ("only the six RPCs are `security definer` in `public`") is unaffected — confirmed unchanged by the Security Advisor (still two INFO on the private tables and six WARN `0029` on the six RPCs) and by `P-005`'s own pgTAP assertion. `metrics_current_streak()` is a `plpgsql` function instead of a view because its walk is procedural (a day-by-day backward loop bounded by the caller's own history), but it is `security invoker` for the same reason and calls no `private.*` object — timezone conversion is inlined with `at time zone` rather than `private.current_local_date()`, since a `private` function call is privilege-checked against the *caller* in an invoker context, not the definer, and `authenticated` cannot reach `private` (S04-D01). |
| S17-D04 | Every metrics object is additive to `data-access.v1.md`'s existing owner-scoped and execution-table reads; none needed a schema change beyond the one new table (`free_access_state`) and the two helper additions. **No index was added, and — corrected by the S17 review pass — not every filter is covered by one.** `user_id`, `enrollment_id` and `program_release_id` are covered (`workout_sessions_user_started_idx`, `workout_sessions_enrollment_day_idx`, `program_enrollments_user_status_idx`, `set_logs_session_idx`). **`finished_local_date` is not indexed in any position**: `metrics_weekly_goal`'s week range and the streak's day lookups reach their rows through the `user_id` index and then filter, which is the planner's correct choice while a caller has tens of sessions and would stop being correct at thousands. The original note claimed this filter was already covered by an S04/S06 index; it is not, and the `EXPLAIN` evidence it cited could not have shown otherwise for `metrics_current_streak()` in any case, because explaining a `plpgsql` function yields a Function Scan and never its internal statements. The conclusion still stands on volume grounds alone — an index here would also add an `unused_index` advisor row for no present benefit — but it stands as "none is needed at today's volumes," not as "every filter is indexed." Revisit with a real `(user_id, finished_local_date)` index if per-user `workout_sessions` counts grow into the thousands (S19/S20, or S18 if it notices first). |
| S17-D05 | pgTAP tests build their synthetic histories through the real RPCs wherever the RPCs' own validation windows allow it (`start_workout`'s 14-day past / 5-minute future window, `complete_workout`/`abandon_workout`'s 24-hour cap), backdating only `program_enrollments.started_on` directly as `postgres` afterward — `enroll_in_program` always pins it to today, so there is no RPC parameter to control it. This keeps every set log, session and completion produced by the same code path the app uses, with only the *calendar placement* of the schedule under test control. `T-131` (cross-midnight) is the one scenario that also needs a specific `timestamptz`, not just a specific date, since the whole point is the UTC/Riyadh boundary. |
| S17-D06 | **Accepted (owner, 2026-09-07): the streak counts days trained, not calendar days elapsed** (review correction, `20260906090003`; the owner confirmed the changed meaning on 2026-09-07, so it is a settled product definition and not a review pass's unilateral choice). S17's first definition scored every calendar day that was not a scheduled training day, so that a planned rest day would not break a run. But a programme's schedule stops at its last `program_days` row, and every launch release spans at most 26 days, so once a caller passed that date *every* subsequent day was unscheduled and scored: the streak grew by one per day forever while the caller was inactive. A caller who finished the seeded two-day `home-start` programme and never returned read 91 after 90 idle days, and the original `T-129` asserted a streak of 7 for a caller whose most recent scheduled workout had been missed a week earlier — the number went *up* after a missed session. `streak_days` is now the count of distinct local days with a completed session since the most recent missed scheduled day (today excluded from that check, so a pending day still does not break the run). Rest days still never break a streak (RPT-01 holds); they simply no longer inflate one. The walk is also set-based now rather than a per-day `plpgsql` loop, which removes an O(days-since-first-enrollment) sequence of round trips that grew with account age. `T-133` is the regression test; `T-128`/`T-129`/`T-131` moved to the corrected numbers. |
| S17-D07 | **The G-07 mirror is kept honest on every path that can lose the source value** (review correction). `private.runtime_config` and `public.free_access_state` are two copies of one fact, so each way the source can stop holding a window must clear the mirror. The original trigger handled set, update and delete of the `free_access_until` key but not a key *renamed away* from it, and a row-level trigger never fires for `truncate` at all; either left the mirror serving a window `private.free_access_active()` no longer honoured, so the client would show "everything is free" while `enroll_in_program` answered `ENTITLEMENT_REQUIRED`. Both paths now clear it (`T-135`). Separately `private.free_access_until()` no longer raises on an unparseable stored value: it sits on `enroll_in_program`'s and `start_workout`'s critical path, where raising would have failed every enrolment and every workout start for every caller, including holders of a real entitlement grant. It returns null ("no window") instead, while the trigger still refuses to store a malformed value at the source. This is what `20260906090001`'s own comment already claimed the helper did. |
| S17-D08 | **`metrics_current_streak()` never returns a null `as_of_date`** (review correction). The pre-onboarding branch returned `0, null, false`, which the contract's documented shape did not allow for and which S16 would have decoded into a non-nullable Dart `DateTime`. `profiles.timezone` is `not null default 'Asia/Riyadh'`, so a null read means "no profiles row yet"; the function now falls back to that same column default and returns a real date in every branch (`T-136`). Related and *not* fixed, by decision: `as_of_date` and `metrics_weekly_goal.week_start` are still derived from the caller's *current* timezone, so TM-27's residual risk is that a caller who moves far enough east can turn a pending scheduled day into a missed one and break their own run by changing a setting. `T-134` proves the part that is mitigated — the stamped `finished_local_date` values and `streak_days` do not move across an 11-hour-east then 25-hour-west profile change. The residual half is documented in `contracts/backend/metrics.v1.md`, and the coordinator amended `THREAT_MODEL.md`'s TM-27 row on 2026-09-07 to cite `T-134` and to state the residual explicitly instead of `none`. A grace day on the break check would close it and is an open product decision, deliberately not taken here. |
| S17-D09 | **A scheduled day is missable only while the caller was enrolled** (coordinator correction, `20260906090004`, after the owner confirmed `S17-D06`). Both S17 and the review pass drew the streak's "scheduled day" universe from every `program_days` row of every enrollment the caller had **ever** held, with no bound on that enrollment's status or its `abandoned_at`/`completed_at` instant. A programme the caller left therefore kept scheduling training days for the rest of its span, and every such phantom day the caller's *current* programme did not also schedule was scored as a miss and broke the run. Measured on the real launch catalogue before the fix: enrol in `Bodyweight foundations` on D-20, abandon it two days later, enrol in `Dumbbell strength` and complete all nine of its scheduled days on time — the streak answered **3**, broken by a day the abandoned programme had scheduled. Launch releases span at most 26 days (offsets 0..25), so the window was bounded and self-healing, but it covered exactly the weeks after a programme switch, when the badge matters most. The break check now considers a scheduled day only up to and including the local date the enrollment ended, so a day the caller was enrolled for the whole of and did not train still breaks the run and a day after they left does not. The end instant is read in the same profile timezone the rest of the function uses, so the boundary can move by at most one day under TM-27's residual, and only for the single day the enrollment ended. `T-137` is the regression test and is discriminating in both directions: the pre-fix rule answers 1 on its fixture and an over-correction that dropped the pre-abandon miss would answer 3, while the fixture asserts 2. |

## SC1 implementation notes

SC1 (backend/content, 2026-10-16) applied the coach-audit corrections to the two frozen content
files. No migration, grant, policy, RPC or contract changed; only content, the two content tools,
the generated seeds, one seed label and one pgTAP assertion.

| ID | Note |
|---|---|
| SC1-D01 | **Edit in place with a version bump, not a new file.** ADR-0003 freezes *published database releases*; the JSON is the authoring source, and the content README already says "frozen means versioned": bump `content_version` and let the import supersede. Both files move from 1.0.0 to 1.1.0. No database outside development ever held 1.0.0 and development is rebuilt by `supabase db reset --linked`, which recreates release 1 from the corrected source. Any database that does hold 1.0.0 gets the correction as `release_number` 2 through `p_allow_new_release` (S11-D04, S14-D04), never as a rewrite. The file name `v1` is the format, not the content version, so it stays. |
| SC1-D02 | Every S06 id the fixtures name is kept: `full-body-a`'s three blocks, `tests.item_squat()` still prescribes the squat release, squat alternatives still list `glute-bridge` and not `plank` (`T-036`). Item `…0004` (glute bridge) moved from the `full-body-a` cool-down to its main block; new items take ids `…0063`–`…0087`. `T-100` now expects `published_by = 'program-import 1.1.0'`. |
| SC1-D03 | `estimated_duration_seconds` is derived, not authored: `programs.mjs check` walks the steps the way the player builds them and refuses any stated value that differs. On 1.0.0 it derived 11-22 minutes against 20-30 stated (full-body-a: 11 against 25). On 1.1.0 every workout states its derived value, 14-25 minutes. |
| SC1-D04 | `catalog.mjs check` refuses an exercise whose `ar` and `en` step or cue counts differ (coach audit 2.4 #6). |
| SC1-D05 | Interim limits recorded rather than invented: no reference code is added (dead bug loses its wrong `quadriceps` secondary and has no secondary until `hip_flexors`/`obliques` exist); four exercises have no same-pattern alternative in the 30-exercise list and now list none; `chair` and `bench` equipment codes stay in the reference data but no exercise requires them. Per-side, tags, typed relations and media variants are [RFC-0001](rfc/RFC-0001-content-schema-v2.md). |
| SC1-D06 | `seed.sql` labels the `glutes` muscle group "الأرداف" instead of "المؤخرة" (coach audit 2.4 #4). It is reference data in a seed file, not a migration, so it reaches development on the next reset. |
| SE1-D01 | **The `auth.users` trigger ships, because it was proven permitted and safe on the target project** (ADR-0009 §2 asked for that proof first). Permitted: `postgres` holds `TRIGGER` on `auth.users` (owner `supabase_auth_admin`) and can create and drop a trigger there, checked in a rolled-back transaction. Safe: the function is `security definer` owned by `postgres` with `search_path = ''`, revoked from every client role, and catches every error as a warning, so GoTrue's insert or update can never fail on it (`T-153` proves a malformed configuration leaves the sign-up intact and the reconciliation repairing it); `when` clauses keep every other `auth.users` update free of work. Proven live: a GoTrue admin create and a GoTrue guest-to-permanent update each produced exactly one grant, and an anonymous sign-up none. |
| SE1-D02 | **Eligibility is the account's `created_at` only**, as ADR-0009 §2 states; the time of becoming permanent is not bounded. A guest created inside the window who links after the window closes is granted at link time (`valid_from` = then). Idle guests are deleted after 30 days (ADR-0008 §3), which bounds how late that can happen for an inactive guest; an active guest can link later. Recorded rather than changed, because the alternative is a product choice ADR-0009 did not make. |
| SE1-D03 | **Gated Premium releases are split out of SE1** under the brief's split rule. The reviewed program import (`private.import_program_catalog`, `backend/scripts/programs.mjs` and its generated `seed/020_programs_workouts.sql`) has no requirement field today, and the generator and the generated seed are outside SE1's allowed paths. Publishing release `n+1` of the four Premium programmes therefore needs a follow-up session that owns those paths. The database behaviour the gating relies on is already proven here with fixtures: grandfathering (`T-155`) and the published-requirement guard (`T-156`). |
| SE1-D04 | The three window keys are inserted by the migration itself (empty, empty, `3`), not by `seed.sql`, so production has them without a seed and the launch-day runbook is a pure `update`. The pgTAP harness (`000_setup.sql`) empties the two window keys inside its rolled-back transaction so the startup fixtures never receive a grant on a project whose window is open. |

## SE1b implementation notes

Migration `20261021150001_program_import_entitlement.sql` (SE1b, 2026-10-21) completes SE1-D03.

| ID | Note |
|---|---|
| SE1b-D01 | **The requirement is part of the programme fingerprint only when present.** `private.program_release_canonical()` and `private.program_payload_canonical()` append `entitlement` (the definition key) when the release or the payload carries one, so every free programme keeps the exact fingerprint it had under 20260905180001 and stays `skipped`. Adding, changing or removing a requirement changes the fingerprint, and the existing S14 rule applies: `blocked` by default, release `n+1` with `p_allow_new_release`. A replay of the gated payload is `skipped`, so there is never a second `n+1` (`T-158`). |
| SE1b-D02 | **The import writes the requirement on the draft, after its days and before the guarded publish**, so `private.guard_release_child()` keeps refusing every change to a published or retired release's requirement (`T-156`) and the release events stay `none>draft`, `draft>published`. A new precondition refuses a non-string `entitlement` (`CONTENT_IMPORT_INVALID`) and a key that is not an active `entitlement_definitions` row (`CONTENT_REFERENCE_MISSING`, `T-159`); `programs.mjs check` refuses anything but absent, `null` or `premium`. |
| SE1b-D03 | **The `premium` definition is also inserted by the migration** (same id and key as `seed.sql`, `on conflict do nothing`). It existed only in `seed.sql`, so a production database built from migrations would have refused the gated content. Development already had the row and is unchanged. Because the migration runs first and the seed's insert then does nothing, a fresh database gets the migration's description; development keeps the seed's older text ("no MVP mapping or grant exists"), which is now stale. `seed.sql` is outside SE1b's paths. |
| SE1b-D04 | **Catalog 1.2.0 is an edit with a version bump** (SC1-D01): the four Premium programmes gain `"entitlement": "premium"`; no workout, schedule or copy changes, and the programme `release_id`s stay those of release 1. On development the import retired release 1 of each and published release 2 with a generated id; a database seeded fresh from 1.2.0 publishes release 1 already gated, with nobody to grandfather. |
| SE1b-D05 | **Three launch-content invariants written before gating were updated, not weakened:** `T-070` now requires that the only mappings are `premium` on the four Premium programmes; `T-100` allows a retired programme release only when a later published release of the same programme supersedes it, and accepts the `program-import 1.2.0` actor; `T-112` counts the 53 days of the published releases (retired releases stay readable to their enrolled users). `T-160` pins the exact free/Premium mapping. |

## FW1 implementation notes

Migrations `20261021180001_free_workouts.sql` and the lint forward-fix `20261021180002_substitution_map_volatile.sql`
(FW1, 2026-10-21) implement RFC-0003 (accepted as D-036 with the recommended answers 1-9). P-005 lists **seven**
`security definer` functions in `public`.

| ID | Note |
|---|---|
| FW1-D01 | **`public.free_workout_listings`** (`workout_id` PK → `workouts on delete restrict`, `focus workout_focus`, `difficulty fitness_level`, `sort_order smallint >= 1`, `entitlement_id` → `entitlement_definitions on delete restrict` (null = free), `unlisted_at` (null = listed), timestamps; unique `(focus, difficulty, sort_order)`, `deferrable initially immediate`; index `(entitlement_id)`; `set_updated_at` trigger). Catalog placement, keyed by the stable workout identity, not content (ADR-0003): re-levelling or unlisting changes no release and no history. A row is never deleted; unlisting sets `unlisted_at`, which is what lets an offline start from before the unlisting land. New enum `public.workout_focus` (`full_body`, `upper_body`, `lower_body`, `core`, `conditioning`; append-only). |
| FW1-D02 | **Whole-table `select` to `authenticated`, not the column-level grant RFC-0003 §3.1 sketched.** `P-002` asserts `authenticated` can select every public table (a whole-table privilege), every other catalog table is granted that way, and no column of the listing is sensitive. RLS `free_workout_listings_select_listed` (`using (unlisted_at is null)`) does the filtering; there is no write grant and nothing for `anon` (`T-161`). |
| FW1-D03 | **Writes go through `private.import_free_workout_listings(p_manifest, p_payload, p_dry_run)`** (S11-D02/S14-D02 pattern: `security invoker`, preconditions that raise and write nothing, `created`/`updated`/`skipped`/`unlisted` report, dry run). The source is `backend/content/free-workouts.v1.json` 1.0.0, checked and rendered by `backend/scripts/programs.mjs` into `backend/supabase/seed/030_free_workout_listings.sql` (fourth seed path). `check` enforces the RFC's level rule (highest main-block exercise difficulty unless a `level_reason` is recorded), known slugs, focus and entitlement keys, and unique positions. A listed row absent from the payload is unlisted, never deleted. |
| FW1-D04 | **The substitution rules and the snapshot insert moved into `private.substitution_map()` and `private.snapshot_session_exercises()`**, which both start RPCs call, so a free and a programme start of one release write identical rows (`T-162`). RFC-0003 named only the snapshot helper; the substitution loop was shared too because a copied validation drifts the same way a copied formula does (S16/S18). Bodies, errors, details and their order are verbatim; the pre-existing `start_workout` suites (`T-040`.., `T-100`..`T-112`) pass unchanged. |
| FW1-D05 | **`start_workout` step 2 compares with `is distinct from`** (also in its unique-violation race branch), so a free session's id is `IDEMPOTENCY_PAYLOAD_MISMATCH` instead of being returned as a programme session (`T-163`; the mutation back to `<>` fails it). `private.completion_json` answers `"enrollment": null` for a free session (`T-168`). `complete_workout`, `record_set_logs`, `abandon_workout` and `leave_program` are unchanged. |
| FW1-D06 | **Streak M2** (`metrics_current_streak()`, built from the 20260906090004 body): a day is covered when some enrollment has `started_on <= d <= least(its end local date, started_on + its last schedule offset)`; outside coverage, three consecutive untrained days break the run (`v_gap_break`, windows from `v_start + 2`). `T-128` and `T-133` case 1 moved from 2 to 0 with the reason; `T-134` moved its history from today-13/-10 to today-5/-2 so its timezone comparison stays meaningful; every other streak expectation was re-derived and is unchanged. |
| FW1-D07 | **Free-path entitlement and consents.** The listing's own `entitlement_id` gates the free path, with `private.has_effective_entitlement()` and `private.free_access_active()` exactly as `start_workout` (judged at `now()`, answer 9, `T-165`). The only prerequisite is `private.has_required_consents()` (answer 5): a guest with the four consents and no profile starts (`T-169`). |
| FW1-D08 | **`20261021180002` is a forward lint fix.** `private.substitution_map()` was declared `stable` but raises through the volatile `private.api_error()`; `db lint --level warning` reported it after `20261021180001` was already applied on development, so the fix is `alter function ... volatile` in a new migration rather than an edit. |

## FB1 implementation notes

Migration `20261021210001_session_feedback_adaptation.sql` (FB1, 2026-10-21) implements RFC-0004 (accepted
as D-035 with the recommended answers Q-1..Q-9). P-005 lists **eight** `security definer` functions in
`public`. RFC-0004's tests `T-170`..`T-180` are `T-173`..`T-183` (+3, because FW1 used `T-161`..`T-172`).

**`public.session_feedback`** — one row per finished session: `session_id` PK → `workout_sessions on delete
cascade`; `user_id` → `auth.users on delete cascade`, default `auth.uid()`; `feel session_feel`;
`quit_reason session_quit_reason`; `created_at`, `updated_at`; check `feel is not null or quit_reason is not
null`; index `(user_id, created_at desc)`. Trigger `private.validate_session_feedback()` (`before insert or
update`) raises `FEEDBACK_INVALID` (`PT422`, `field`); `private.set_updated_at()` runs only when an answer
changes. Owner RLS for select/insert/update; column grants `I/U(session_id, feel, quit_reason)`; no delete.
Training feedback, not health data (RFC-0004 §E.1); the *pain* answer is never stored.

**`public.program_enrollment_adjustments`** — append-only level history: `id`, `user_id` → `auth.users`,
`enrollment_id` → `program_enrollments` (both `on delete cascade`), `client_adjustment_id`,
`sequence_number >= 1`, `level` and `previous_level` in `[-2, 2]` with `level <> previous_level`,
`source adjustment_source`, `rule_version`, `created_at`; unique `(user_id, client_adjustment_id)` and
`(enrollment_id, sequence_number)`. The current level is the row with the highest `sequence_number`; none
means 0. Select-own RLS; no client write grant.

**`private.prescription_adjustment_rules`** — `(rule_version, level)` PK, `reps_factor_permille`,
`duration_factor_permille`, `approved_by`/`approved_at` (both or neither; null = not approved). Rule
version 1 (§C.5, Q-2): −2 600/600, −1 800/800, 0 1000/1000, +1 1200/1100, +2 1400/1200, shipped
**unapproved**. A version is usable when all five levels exist and are approved, or when
`private.environment() = 'development'`; `seed.sql` additionally stamps a development-only approval.
Approval elsewhere is the runbook [prescription-adjustment-rules.md](../runbooks/prescription-adjustment-rules.md).

| ID | Note |
|---|---|
| FB1-D01 | **Test ids shifted +3** (coordinator adjustment): RFC `T-170`..`T-180` → `T-173`..`T-183`, in `backend/supabase/tests/database/1500_session_feedback.sql`. |
| FB1-D02 | **A free workout is never scaled.** RFC-0004 makes the level a property of an enrolment (§C.2) and §G.3 says a session without one starts at level 0. `start_free_workout` is unchanged and keeps calling FW1's three-argument `private.snapshot_session_exercises()`, now a wrapper that passes no adjustment to the new four-argument helper; both start RPCs still share one snapshot body (`T-162` passes unchanged, `T-179` proves a level-2 user's free workout is unscaled). |
| FB1-D03 | **The S06 snapshot check is not replaced.** `session_exercises`' check is `prescription ? 'snapshot_version' and ? 'block' and ? 'item'`: it requires keys and has never rejected extra ones, so it already accepts `adjustment`. Replacing it (RFC §I.1 step 6 assumed a closed key set) would only churn a constraint on a populated table. |
| FB1-D04 | **Caps never lower a published value.** The RFC's reps cap (50) and duration cap (+15 s, 60 s) are applied as `clamp(scaled, floor, greatest(base, cap))`, so a coach-written value above a cap stays as written at a harder level instead of being cut, the same rule the RFC states for long holds. Rounding is `round()` on exact `numeric` (half away from zero, i.e. half up for these non-negative values), equal to the Dart `(base * permille + 500) ~/ 1000` for whole-number bases; the result is `numeric(8,2)` like the column. The function is monotone, so `target_max >= target_min` holds by construction and is still enforced. Vectors: `contracts/backend/prescription-adjustment-vectors.v1.json` (45 cases), embedded in `T-180` and checked equal by `backend/supabase/tests/check-vectors.mjs`. |
| FB1-D05 | **`start_workout` applies a level only while its row's rule version is usable.** Withdrawing approval outside development (the RFC's rollback) therefore stops scaling new starts as well as new adjustments; started sessions keep their snapshots. The client cannot see this state; FB2 treats the server snapshot as authoritative as for any divergence (ADR-0004). |
| FB1-D06 | **No separate `(enrollment_id, sequence_number desc)` index.** The unique key `(enrollment_id, sequence_number)` is the same btree and is scanned backwards for "the latest row"; a second identical index would raise the duplicate-index advisor and double the write cost. |
| FB1-D07 | **The enrolment row is locked at step 3, before the current level is read**, not at the RFC's step 7, so `no_change`, `previous_level` and the sequence number are read under the lock. Errors and their order are as the RFC lists them. A concurrent replay of one client id on two enrolments is caught by the unique key and answered like step 2. |
| FB1-D08 | **`updated_at` moves only on a changed answer** (a `when` clause on the trigger), because PostgREST's merge upsert always runs the `update` branch and the RFC requires that an identical replay change nothing a reader can see (`T-175`, and proven live). |
| FB1-D09 | **Every new snapshot is version 2**, level 0 and free workouts included, as RFC §C.4 states ("byte-identical apart from the version number"). FB1 takes snapshot version 2 ahead of RFC-0001 (coordinator sequencing): RFC-0001's later implementation must bump it to **3** as a strict superset and keep accepting 2 (recorded in the runtime contract 1.2.0). |
| FB1-D10 | **The feedback trigger raises directly** (no `private.api_error`), like `validate_consent`, because it runs as the writing user, who has no `USAGE` on `private`. A `postgres` write with no JWT skips only the `auth.uid()` ownership comparison; `user_id` must still equal the session's (`T-174`). |
| FB1-D11 | **Extra integrity checks** beyond the RFC sketch: `level <> previous_level` on the history, factor ranges `1..5000` and approval both-or-neither on the rules. |
| FB1-D12 | **Known timing edge (recorded, not changed):** the level effective at `p_started_at` compares a client clock with the server's `created_at`. In the live check the device clock ran about 1.6 s behind the server, and a start sent 1.5 s after the change was snapshotted at the previous level. RFC §C.4 chose start-time semantics for offline determinism; FB2 should say "applies from your next workout" and must not assume an immediate start is scaled. A server-side grace window is a possible later RFC change. |

## SB2 implementation notes

Migration `20261022130001_account_deletion.sql` (SB2, 2026-10-22) implements ADR-0010 (D-039). It adds no
table, column, grant on a table or policy. `public.delete_my_account(p_confirm text) returns jsonb` is the
**ninth** `security definer` function in `public` (P-005), `search_path = ''`, executable by `authenticated`
only. It deletes `auth.users where id = auth.uid()` after checking `p_confirm = 'DELETE_MY_ACCOUNT'`; the
cascades (twelve user-owned tables, asserted by `T-184`) remove the rest.

| ID | Note |
|---|---|
| SB2-D01 | **A retry after success is `AUTH_REQUIRED`, not a second success.** PostgREST keeps accepting the deleted user's access token until it expires, so `auth.uid()` still resolves; the function raises `AUTH_REQUIRED` when the delete removes no row, which makes ADR-0010 §2's "the session no longer resolves" literally true. The client treats it as done after a confirmed delete. |
| SB2-D02 | **`INVALID_ARGUMENT` with `field: p_confirm`** for a missing or wrong token rather than a new code: it is a client bug, never a user state (the client always sends the literal), so no new localized string is needed. |
| SB2-D03 | **No Edge Function.** The RPC, owned by `postgres`, deletes `auth.users` on the hosted project (proved over PostgREST), as `private.delete_idle_guests()` already does, so ADR-0010 §2's fallback is not needed. |
| SB2-D04 | **Storage: none to delete.** The only bucket is `exercise-media` (AZM content); `storage.objects` has one select policy and no write policy; 0 objects carry an owner on development (`T-189`). |

## SB3a implementation notes

Migrations `20261022210001_data_subject_rights.sql` and `20261022210002_free_listing_sort_order_required.sql`
(SB3a, 2026-10-22) implement RFC-0005 §I.1 (D-042) and RV1-F09.

- **`public.user_consent_changes`** (`id`, `user_id` → `auth.users` cascade, `consent_id` → `user_consents`
  cascade, `client_change_id`, `sequence_number >= 1`, `change public.consent_change_kind`
  (`withdrawn`, `renewed`), `changed_at`); unique `(user_id, client_change_id, consent_id)` and
  `(consent_id, sequence_number)`; index `(user_id, changed_at)`; RLS select own; no client write.
- **`private.data_export_requests`** (`user_id` → `auth.users` cascade, `client_request_id`, `requested_at`;
  PK `(user_id, client_request_id)`; index `requested_at`); RLS on, no grant; purged daily by pg_cron
  `azm_purge_export_requests` (03:29 UTC).
- **Functions:** `private.consent_in_force(uuid)`, `private.has_required_consents(uuid)` and
  `private.validate_profile()` (in-force), `private.destroy_training_records(uuid)`,
  `private.data_rights_limits()`, `private.purge_export_requests(timestamptz)`; the RPCs
  `change_consent`, `delete_training_history`, `export_my_data` (the tenth to twelfth `security definer`
  RPCs); `start_workout` and `enroll_in_program` redefined with the consent gate.
- The user-owned closure from `auth.users` is now **fourteen** tables (`T-184`).

| ID | Note |
|---|---|
| SB3a-D01 | **Test ids from `T-203`.** RFC-0005 §I.2's `T-190`..`T-200` are `T-203`..`T-213` (+13; SEC2 used `T-190`..`T-202`). RV1-F09's case is `T-214`. |
| SB3a-D02 | **The change key is `(user_id, client_change_id, consent_id)`**, not the RFC's `(user_id, client_change_id)`. RFC §C.4 step 5 writes one `withdrawn` row per in-force grant of the kind (a user may hold the `ar` and the `en` grant of the current version), so one call can write several rows under one client id; the RFC's key would make that call fail. The replay looks up `(user_id, client_change_id)` (the key's prefix) and refuses a mismatch if any row of that id differs in change or kind. |
| SB3a-D03 | **Replays and no-op renewals** answer the same object shape with `created: false` and `deleted: null`; a no-op renewal (already in force) has `change_id: null`; a renewal that inserts a new grant (version changed) has `change_id: null` too, because no change row is written. The rate limit (20 rows per 24 h) counts change rows only, so a no-op answer is never limited. |
| SB3a-D04 | **`enroll_in_program` needed the gate too.** Its existing consent check ran only while onboarding was incomplete, so a completed profile with a withdrawn health notice could still enrol (RFC §C.2 and `T-194` say it must not). The gate is added after the replay step, as in `start_workout`; `rpc-program-enrollment.v1.md` goes to 1.1.0, a contract RFC-0005 §G did not list. **`start_free_workout` is not redefined:** its step 4 already calls `has_required_consents()` after the replay, which is now in-force aware (`T-207` proves it). |
| SB3a-D05 | **The limits are one immutable function**, `private.data_rights_limits()` (`window_seconds` 86400, `exports_per_window` 3, `consent_changes_per_window` 20, `export_limit_bytes` 20971520), changed only by a forward migration (Q-11). |
| SB3a-D06 | **Export timestamps are UTC** by `set_config('TimeZone', 'UTC', true)` inside `export_my_data` (local to the transaction), so `proconfig` stays exactly `search_path=""` (`T-213`). |
| SB3a-D07 | **The export's `account.providers`** come from `auth.identities.provider`; the goal and equipment keys are their `code` columns (the RFC said "key"). |
| SB3a-D08 | **`destroy_training_records` deletes sessions first, then enrolments, then body measurements**, so `sessions` counts every session (free and programme) once. |
| SB3a-D09 | **The export reads a request id already in the window as a replay** (no slot). `PAYLOAD_TOO_LARGE` rolls the request row back with the call, so a refused export uses no slot. |
| SB3a-D10 | **RV1-F09:** `coalesce(jsonb_typeof(e -> 'sort_order'), 'null') <> 'number'`, as RV1 suggested, in a corrective migration with the rest of the 20261021180001 body unchanged. |

Rollback/forward fix: revoke `execute` on the three RPCs, or redefine `has_required_consents` to ignore
`user_consent_changes`; RV1-F09 by restoring the earlier body (not recommended). Destroyed records cannot be
restored by design. Seed/fixture impact: none (the seed writes no user rows).

## SB3c implementation notes

SB3c (2026-10-22, migration `20261022230001_export_pagination_body_consent_gate.sql`) closes SB3a-F01 and
SB3a-F02. No table, column, grant or index changes.

- **`public.export_my_data(p_client_request_id uuid, p_sections text[] default null, p_after_session_id uuid default null)`**
  replaces `export_my_data(uuid)` (data-export 1.1.0). Without `p_sections` it is the 1.0.0 call; with it,
  only the named sections and a `page` object are returned, and `workout_sessions` is one page of at most
  `export_session_page_size` sessions after the cursor.
- **`private.data_rights_limits()`** gains `export_session_page_size` = 100.
- **`body_measurements`** gains the restrictive policies `body_measurements_require_health_notice_insert` and
  `body_measurements_require_health_notice_update` (in-force current-version `health_notice` grant).

| ID | Note |
|---|---|
| SB3c-D01 | **The signature changes, so the old function is dropped** and the new one created and granted (`authenticated` only). Adding defaulted parameters with `create or replace` would leave two overloads that PostgREST cannot choose between. A 1.0.0 caller (`{"p_client_request_id": …}`, the runbook's `select public.export_my_data(gen_random_uuid())`) is unchanged. Still the twelfth definer RPC (`P-005`). |
| SB3c-D02 | **Sections alone do not fix the timeout:** SB3a measured the set logs as the cost (0.9 s without them, 4–16 s with them), all inside `workout_sessions`. So that section is also **paged by keyset** on `(started_at, id)` (the file's order, served by `workout_sessions_user_started_idx`), cursor = the last session id of the previous page. 100 sessions ≈ 1.97 MB per page; over PostgREST 30 of 30 calls answered `200` in 0.8–5.6 s client wall time. RFC §D.5's "by section" is kept as the outer unit; a date range was rejected because a range can hold any number of sessions. |
| SB3c-D03 | **One statement per call:** each section is a `case when '<name>' = any(v_sections) then (…) end` branch of the one `jsonb_build_object`, so an unrequested section is not read and each call keeps a single snapshot; the unrequested keys are removed afterwards. The page is a CTE limited to `page_size + 1` rows, so the cursor knows whether more follow without an extra query. |
| SB3c-D04 | **One export, one slot.** A paged export reuses its first call's request id, which SB3a's replay rule (SB3a-D09) already makes free, so the three-per-24-h limit counts exports, not calls (`T-216`, and over PostgREST three paged exports of ten calls each, then `429`). No per-request call cap was added: replays were already unbounded in SB3a, and each call is now bounded by the page size. Recorded as a residual risk. |
| SB3c-D05 | **A cursor must be one of the caller's sessions;** another user's id and a missing one both answer `INVALID_ARGUMENT` (`p_after_session_id`), so the cursor reveals nothing. A cursor is refused on the one-call form and without `workout_sessions`. |
| SB3c-D06 | **The body gate inlines `private.consent_in_force()`** in two command-specific restrictive policies, because client roles have no usage on `private` and a public helper would be a new RPC. It runs as the caller over select-own consents and changes. Select and delete stay open (read and erase own data after a withdrawal). Guests are already refused by SA1b's policy. |
| SB3c-D07 | **`T-142` changed in place:** it asserted exactly one restrictive policy in `public`. It now expects the three on `body_measurements` and still asserts that no other table has one, which is ADR-0008 §2's intent. |

Rollback/forward fix: restore the 20261022210001 body under the old signature (clients on the paged form
would then get `PGRST202`), or drop the two policies. Seed/fixture impact: none.

## BEP1 implementation notes

BEP1 (2026-10-24, RFC-0007 / D-049, migrations `20261024120001`..`20261024120004`) implements RFC-0007 §C.1–§C.4.
No table is added; no policy is added or changed.

- **M1 `body_measurements_local_day`:** `local_date date not null` (backfill touched zero rows on development), the
  duplicate guard `private.assert_one_body_measurement_per_day()` (raises, never deletes), the unique index
  `body_measurements_user_local_date_uidx (user_id, local_date)` and the `security invoker` trigger
  `trg_body_measurements_local_date` (`before insert or update of measured_at, user_id, local_date`) that derives
  the day and bounds `measured_at` to `[2000-01-01, now() + 10 minutes]`. The old `(user_id, measured_at desc)` index stays.
- **M2 `profile_week_start`:** `profiles.week_starts_on smallint not null default 1`, check `profiles_week_starts_on_ck`
  (1–7), insert/update column grants; `metrics_weekly_goal` recreated with the same columns, `week_start` from the column.
- **M3 `metrics_best_streak`:** `public.metrics_best_streak()`, `security invoker`, `stable`, empty `search_path`.
- **M4 `free_workout_area`:** enum `public.workout_area` (`abs`, `arm`, `chest`, `leg`, `shoulder_back`; append-only),
  `free_workout_listings.area` (nullable, no index), and `private.import_free_workout_listings()` replaced to validate,
  write and compare `area`.

| ID | Note |
|---|---|
| BEP1-D01 | **pgTAP runs with the free-access window closed inside the rolled-back run.** Development has `free_access_until = 2099-01-01` since the coordinator applied D-044 (runbook ENVIRONMENTS §11, 2026-10-23), and seven entitlement tests (`T-022`, `T-110`, `T-120`, `T-154`, `T-155`, `T-158`, `T-165`) assume no window. `000_setup.sql` clears the founders' window but not this key, so the INF0-D02 bundle adds `delete from private.runtime_config where key = 'free_access_until'` after `begin`; the outer `rollback` restores it. Without that line the same seven fail both before and after BEP1 (recorded in the evidence). Folding the line into `000_setup.sql` is a follow-up for the next backend session (not in BEP1's allowed paths). |
| BEP1-D02 | **The trigger raises `INVALID_ARGUMENT` inline** (`raise … using errcode = 'PT422', message = 'INVALID_ARGUMENT', detail = '{"field":"measured_at"}'`) instead of calling `private.api_error()`: the trigger is `security invoker` and a client role has no `USAGE` on `private`, so calling the helper by name would fail with `42501`. The answer is byte-identical to the helper's. |
| BEP1-D03 | **The trigger also fires on a change of `user_id` or `local_date`** (RFC-0007 said `update of measured_at`), so even a trusted role cannot store a day that disagrees with `measured_at`; a client cannot name either column in an update that would change the day anyway (`user_id` is pinned by RLS, `local_date` has no grant). |
| BEP1-D04 | **The duplicate guard is a private function** called once by M1, so `T-228` runs the same code against a rebuilt pre-M1 state (the unique index dropped inside the test's savepoint). |
| BEP1-D05 | **Best streak in one pass:** the break days (scheduled misses and M2 gap days, both untrained by definition) and the distinct trained days are put on one timeline; a running count of breaks numbers the runs. The predicates are copied from `metrics_current_streak()` (unchanged), and `T-230`/`T-231` assert `current_streak_days = metrics_current_streak().streak_days`. Q-3 measured: 7.7–11.9 ms for a 1 100-day user (`docs/handoffs/evidence/bep1/best-streak-cost.txt`), so no cache. |
| BEP1-D06 | **CNT2 imported content 1.3.0 in this session** (31 workouts, 2 programmes, 15 listings with areas), so the content-frozen tests `T-100`, `T-112` and `T-161` were updated in place to 42/8/93 and the 20 free listings, and `T-161`'s replay payload carries `area` (otherwise an area-only difference reports `updated`). `P-002` in `100_privileges.sql` names `metrics_best_streak`. |
| BEP1-D07 | **The import was run through `supabase db query --linked -f`** wrapping the generated seed files in `begin; set local azm.import_dry_run = …; …; rollback|commit`, because `programs.mjs import` needs `SUPABASE_DB_URL` (the database password), which this host does not have. The listing dry run ran after the programme import inside one rolled-back transaction, since every new listing names a workout the programme import publishes. No script change was needed. |
| BEP1-D08 | **`backend/content/free-workouts.v1.json`'s `rules.area` text** said the area was "documentation only and not imported"; it now says it is imported into `free_workout_listings.area`. The text is not part of the manifest, so the listings digest changes only because `area` is now in each listing payload (`fcd1fc11…` → `839d263c…`). |

Rollback/forward fix: per migration header (drop the unique index; set every `week_starts_on` to 1; drop
`metrics_best_streak()`; clear areas or restore 20261022210002's import body). Seed/fixture impact:
`seed/030_free_workout_listings.sql` carries `area`; pgTAP fixtures create measurements and profiles only inside
rolled-back tests.

## CW1a implementation notes

CW1a (2026-10-29, RFC-0008 / D-052, migrations `20261029120001_custom_workouts.sql`, `20261029120002_custom_item_volatile.sql`,
`20261029120003_custom_items_fk_index.sql`) implements RFC-0008 §C.1–§C.5 and §F. P-004 reads **44** public tables
(41 after BEP1 + 3), P-005 **fourteen** `security definer` RPCs, T-184 **sixteen** user-owned tables.

Inventory added:

| Object | Kind | Notes |
|---|---|---|
| `public.custom_library_kind` | enum | `training`, `warmup`, `stretch` (append-only) |
| `public.custom_library_entries` | table, catalog curation | PK `exercise_id` → `exercises` (restrict); `library_kind`, `default_target_kind`/`default_target` (reps 1–100, seconds 5–600), `recommended_rank` (unique, deferrable), `unlisted_at`; RLS select listed to `authenticated`; written only by `private.import_custom_library()` |
| `public.custom_workouts` | table, user-owned | PK `id` (client-generated), `user_id` → `auth.users` (cascade), `name` (1–50, trimmed, no control characters), `rest_seconds` (0–180), `revision`; unique `(id, user_id)`; index `(user_id, updated_at desc)`; RLS select/delete own; grants `select, delete` |
| `public.custom_workout_items` | table, user-owned | PK `(custom_workout_id, sort_order 1–30)`; FK `(custom_workout_id, user_id)` → `custom_workouts (id, user_id)` cascade; `exercise_id` → `exercises` (restrict); `target_kind`/`target_value` as the library; indexes `(user_id)`, `(exercise_id)`, `(custom_workout_id, user_id)`; RLS select own; grant `select` |
| `workout_sessions.custom_workout_id`, `.custom_title` | columns | FK `workout_sessions_custom_fk` → `custom_workouts` **on delete set null**; `custom_title` 1–50 trimmed; check `workout_sessions_kind_ck`; index `workout_sessions_custom_idx`; `workout_release_id` now nullable |
| `session_exercises.workout_item_id` | column | now nullable; check `session_exercises_origin_ck` (null exactly when `prescription.origin = 'custom'`) |
| `public.save_custom_workout(uuid, integer, text, smallint, jsonb)` | RPC, `security definer` (13th) | rpc-custom-workout 1.0.0 |
| `public.start_custom_workout(uuid, uuid, text, smallint, jsonb, timestamptz)` | RPC, `security definer` (14th) | rpc-workout-runtime 1.4.0 |
| `private.snapshot_custom_session_exercises`, `private.custom_workout_json`, `private.custom_item_canonical`, `private.custom_name_valid`, `private.custom_session_matches`, `private.import_custom_library` | private functions | `search_path = ''`, revoked from every client role (S06-D06) |
| redefined | functions | `private.session_json` (+ two keys), `public.start_free_workout` (`is distinct from`), `public.export_my_data` (left joins, `custom_workouts` section) |

| ID | Note |
|---|---|
| CW1a-D01 | **Whole-table `select` on `custom_library_entries`**, not the RFC's "column `grant select`": `P-002` asserts `authenticated` can select every public table (`has_table_privilege`), the FW1-D02 precedent for `free_workout_listings`, and no column is sensitive. |
| CW1a-D02 | **Another user's id answers `IDEMPOTENCY_PAYLOAD_MISMATCH` with empty `details` whatever `p_base_revision` is.** RFC §C.3 step 4 would answer `CUSTOM_WORKOUT_NOT_FOUND` when a base revision is sent, but its own `T-242` expects the mismatch; the check for a foreign id runs before the base-revision branch so both rows of `T-242` hold and nothing about the other row is revealed. |
| CW1a-D03 | **P-004 is 44, not the RFC's 43 ("40 + 3")**: BEP1 left 41 public tables (`P-004`/`T-237` asserted 41), so 41 + 3. Recorded as a source conflict; the code and tests follow the database. |
| CW1a-D04 | **The custom snapshot is `snapshot_version: 1`** as RFC-0008 §C.4 and Q-13 say, although every catalog start writes version 2 since FB1: version 2 only adds the optional `adjustment`, which a custom row never has; decoders accept 1 and 2 (rpc-workout-runtime 1.2.0). |
| CW1a-D05 | **Unlisting a library entry also clears its `recommended_rank`**, so the unique rank can be reused by a listed entry; an unlisted row is invisible to clients and never recommended. |
| CW1a-D06 | **Save takes the per-user advisory lock before the lookup** (the RFC put it before the count only), so every save of one user is serialized: the count and the replay comparison see committed rows, and a same-id race resolves as a replay or a mismatch instead of a primary-key error. |
| CW1a-D07 | **The `export_my_data` section order appends `custom_workouts` last** (after `export_requests`), so `page.sections` for older section lists is unchanged. |
| CW1a-D08 | **Two forward-fix migrations:** `db lint` flagged `custom_item_canonical` as `stable` calling the volatile `api_error` (the FW1 `substitution_map` lesson, `…120002`), and the performance advisor flagged the composite FK of `custom_workout_items` as uncovered (`…120003`). `…120001` was already applied and is not edited. |
| CW1a-D09 | **BEP1-D01 folded into `000_setup.sql`** (the coordinator's accepted follow-up): the harness deletes `free_access_until` inside the rolled-back run, so the bundle needs no prelude. |
| CW1a-D10 | **`backend/supabase/tests/check-vectors.mjs` also checks the custom vectors** (outside the RFC's path list; the S18 copy rule needs a checker, and this is the existing one). |

Rollback/forward fix: an import with every entry removed unlists the library (saves and new starts refused with
`CUSTOM_EXERCISE_UNAVAILABLE`; history and definitions kept); a broken RPC gets a corrective migration (revoke
`execute` or redefine); the nullability is never reverted once a custom session exists; dropping the tables deletes
user content and needs its own privacy decision. Seed/fixture impact: `seed/040_custom_library.sql` (29 entries,
content 1.0.0) after `030`; pgTAP fixtures create definitions and custom sessions only inside rolled-back tests.

## CNT3a implementation notes

CNT3a (2026-10-29, RFC-0001 as amended by RFC-0009 §C.1, both accepted as D-056; RFC-0009 migration **M1**) adds
four forward migrations: `20261029180001_rfc0001_types_and_muscle_codes.sql`,
`20261029180002_rfc0001_exercise_tags_relations.sql`, `20261029180003_rfc0001_item_per_side_rpe_snapshot.sql` and
`20261029180004_rfc0001_import_functions.sql`. P-004 reads **46** public tables (44 after CW1a + 2); P-005 is
unchanged (fourteen `security definer` RPCs; every new function is `private` and `security invoker`).

Inventory added:

| Object | Kind | Notes |
|---|---|---|
| `public.impact_level`, `noise_level`, `space_need`, `joint_area` | enums | RFC-0001 §A; append-only |
| `public.exercise_relation_kind` | enum | `regression`, `progression`, `no_equipment_swap`, `joint_friendly_swap`, `similar` (amendment 1); append-only |
| `exercise_releases.impact`, `.noise`, `.space`, `.per_side` | columns | not null, **no default** (backfilled, then the RFC's temporary default dropped); immutable with the release through `guard_release_transition()` |
| `exercise_releases.pregnancy_safe` | column | nullable boolean (RFC-0001 Q-2); null = not reviewed; the import accepts a value only with `review.physio_reviewed_by` |
| `public.exercise_joint_loads` | table, release child | PK `(exercise_release_id, joint)`, cascade from the release; index `(joint)`; `guard_release_child` trigger; RLS select non-draft to `authenticated`; no client write |
| `public.exercise_relations` | table, release child | PK `(exercise_release_id, relation_kind, related_exercise_id)`, unique `(exercise_release_id, relation_kind, sort_order)`; `related_exercise_id` → `exercises` (restrict), index `(related_exercise_id)`; guard trigger and `validate_exercise_relation()` (self-reference → `ALTERNATIVE_INVALID`); RLS as above |
| `exercise_translations.breathing_cue`, `.common_mistakes`, `.search_aliases` | columns | 1–200 characters or null (amendment 2); `text[]` not null default `'{}'`, at most 5 each |
| `exercise_translations.coach_reviewed_by/_at`, `.physio_reviewed_by/_at` | columns | review provenance (RFC-0001 §F); each pair both null or both set |
| `workout_items.per_side`, `.target_rpe` | columns | `boolean not null default false`; `smallint` 1–10 or null (RFC-0001 §D, Q-3) |
| `muscle_groups` rows 12–20 | reference data | `obliques`, `hip_flexors`, `adductors`, `glute_medius`, `lats`, `upper_back`, `lower_back`, `forearms`, `neck` (amendment 3), ids `30000000-…-000000000012`..`20`, ar/en labels; `back` stays active as the parent (Q-4) |
| `private.exercise_v1_tags(text)` | private function | the reviewed tag and joint-load mapping of the 30 content 1.1.0 slugs |
| `private.exercise_entry_normalized`, `exercise_payload_canonical`, `exercise_release_canonical`, `workout_item_per_side`, `jsonb_array_or_empty`, `jsonb_object_or_empty`, `validate_exercise_relation` | private functions | `search_path = ''`, revoked from every client role (S06-D06) |
| redefined | functions | `private.child_release_status` (+2 tables), `private.snapshot_session_exercises` (4-argument; snapshot version 3), `private.import_exercise_catalog`, `private.import_program_catalog`, `private.workout_release_canonical`, `private.workout_payload_canonical` (now `stable`) |

| ID | Note |
|---|---|
| CNT3a-D01 | **M1 is four files and excludes RFC-0001 §E.** RFC-0009 amendment 4 moves media variants to `exercise_media_slots` (M7, CNT3b), so `exercise_media`, the `poster` role, the object-path check and the "poster outside development" publish rule are unchanged here; RFC-0001's poster test moves to CNT3b. |
| CNT3a-D02 | **The nine muscle codes are inserted by the migration and repeated in `seed.sql`** with the same ids (`on conflict do nothing`). The brief forbids `db reset --linked`, and a migration is the only reviewed way to add them to development; seed.sql keeps a rebuild identical. Staging and production get them by the same migration. |
| CNT3a-D03 | **The 1.1.0 tag mapping is a function, kept after the backfill.** `private.exercise_v1_tags()` fills the backfill and also normalises any `content_version` 1.x import payload that does not state tags, so the seed 010 replay is `skipped` (30/30) instead of blocked. A function, not a private table, so no new RLS-without-policy advisor row. Any other version must state every tag. The tags are AI-drafted from the 1.1.0 text and equipment and are unreviewed; CNT6 replaces them with release 2. |
| CNT3a-D04 | **The untyped 1.1.0 alternatives became `similar` relations** at the same positions, and a v1 payload's `alternatives` is read as `relations.similar`. `exercise_alternatives` therefore equals the distinct union of relations for every release from the first row on (T-279), and the existing substitution rule and 1.0.x embed are unchanged. |
| CNT3a-D05 | **Locale parity covers `common_mistakes` (same count) and `breathing_cue` (both or neither), not `search_aliases`.** RFC-0001 §F says both arrays are "covered by the locale-parity check", but aliases are spellings of one language and RFC-0009 §D.1's own example has two Arabic and one English alias; the later accepted example wins. |
| CNT3a-D06 | **Joint loads are backfilled too**, although RFC-0001 rollout step 2 names only impact, noise, space and per_side: an empty set means "no notable joint stress", which would have marked jumping and lunging movements knee-friendly. |
| CNT3a-D07 | **Custom sessions are untouched.** `start_custom_workout` keeps its version-1 snapshot (RFC-0008); custom items carry no `per_side` (not in RFC-0001's scope). |
| CNT3a-D08 | **pgTAP numbers T-278..T-286**, after RFC-0009's reservation of T-256..T-277 for CNT3b. Updated invariants, each with its reason in the label: `P-004`/`T-237`/`T-254` (46 tables), `T-034` and `T-179` (snapshot version 3); the three test fixtures that insert an exercise release state the four tags; `tests.content_entry()` states v2 tags and a coach review. No negative was weakened. |
| CNT3a-D09 | **data-access is numbered 1.7.0 here; rpc-workout-runtime 1.5.0 as planned.** RFC-0009 §C.4 assigned data-access 1.7.0 to the whole RFC-0001 + RFC-0009 change set in CNT3b; because CNT3a ships the RFC-0001 half first, CNT3b's contract becomes **1.8.0** (source conflict recorded; the RFC's version numbers are planning labels). |
| CNT3a-D10 | **Relation targets resolve in the payload or among published exercises** (RFC-0001 §B), widening the 1.1.0 rule that alternatives resolve inside the payload; a self or dangling target is still refused with the same message prefix. The direction rule reads the target's difficulty, and the no-equipment rule its `required` equipment, from the payload first and then its published release. |
| CNT3a-D11 | **The coach-review and physiotherapist gates live in the import, not in the publish trigger**, as RFC-0001 §A/§F word them; the publish validator is unchanged, so hand-made test releases and the placeholder guard keep their behaviour. |
| CNT3a-D12 | **Reviewer names are part of the exercise fingerprint**, so a coach or physiotherapist sign-off with unchanged text is a new release; a published release is never stamped (T-281, T-282). |
| CNT3a-D13 | **An item's unstated `per_side` is its exercise's published `per_side`** (`private.workout_item_per_side()`, used by the canonical and the insert, which is why `workout_payload_canonical()` became `stable`). A stated value that differs needs `per_side_override: true`, which is not stored. The backfill set every existing item to its exercise's flag, so the seed 020 replay is `skipped` (42 workouts, 8 programmes). |
| CNT3a-D14 | **RLS grants `select` to `authenticated` only**, like every catalog table, although RFC-0001 "Security" says `anon`/`authenticated`: `anon` holds nothing in this project (P-001, T-008) and guests are `authenticated`. |
| CNT3a-D15 | **The backfill writes published rows inside the migration.** `trg_exercise_releases_guard`/`_updated_at` and `trg_workout_items_guard` are disabled only around the backfill statements and re-enabled in the same transaction; only the new columns change. A migration that finds an unmapped exercise aborts. |
| CNT3a-D16 | **Out of the row's paths, left to CNT3b:** deleting the interim `PER_SIDE` list in `backend/scripts/programs.mjs` (its duration rule should read `per_side`), the v2 renderers, and the `contracts/README.md` index rows. |

Rollback/forward fix: no applied migration is edited, and every change is additive apart from the dropped temporary
defaults. Enum values are never removed. A wrong 1.1.0 tag is corrected by a new release (CNT6), never by an update.
A broken import function gets a corrective migration that restores the previous body. A client that misreads a new
field stops reading it. Snapshots already stored keep their version. Seed/fixture impact: `seed.sql` gains the nine
reference rows; seeds 010 and 020 are unchanged and replay as `skipped`; pgTAP fixtures create v2 entries only inside
rolled-back tests.

## CNT3b implementation notes

CNT3b (2026-10-29, RFC-0009 accepted as D-056; migrations **M2–M9** and one corrective follow-up) adds
`20261029200001_workout_area_forearm_glute.sql` (M2), `…200002_exercise_library_area_targets.sql` (M3),
`…200003_free_workout_listing_topics.sql` (M4), `…200004_program_listings.sql` (M5), `…200005_content_sections.sql` (M6),
`…200006_exercise_media_keys_slots.sql` (M7), `…200007_import_exercise_release_in_fingerprint.sql` (M8),
`…200008_exercise_search_text.sql` (M9) and `…200009_media_assets_single_select_policy.sql`. P-004 reads **52** public
tables (46 + 6); P-005 is unchanged (fourteen `security definer` RPCs; every new function is `private` and
`security invoker`). No v2 content is imported (CNT6).

Inventory added:

| Object | Kind | Notes |
|---|---|---|
| `workout_area` `forearm`, `glute`; `media_role` `poster` | enum values | M2; append-only |
| `public.exercise_area` | enum | abs, chest, back, arm, shoulder, leg, glute, full_body (M3) |
| `custom_library_entries.library_area`, `.default_reps`, `.default_duration_seconds` | columns | area not null (backfilled); reps 1–100, seconds 5–600, at least one set, the one named by `default_target_kind` equals `default_target`; partial index `(library_area, library_kind) where unlisted_at is null` |
| `public.workout_topic`, `public.free_workout_listing_topics` | enum, curation table | M4; PK `(workout_id, topic)` → `free_workout_listings`; index `(topic, workout_id)`; RLS: topics of listed listings |
| `public.program_listings` | curation table | M5; PK `program_id`; unique `(family_key, level)` and `(sort_order)`, both deferrable; indexes `(family_key)`, `(focus)`; RLS listed. PI1a: the family key ignores personal-plan rows (PI1a notes below) |
| `public.section_surface`, `public.section_layout`, `public.content_sections`, `content_section_translations`, `content_section_items` | enums, curation tables | M6; `unique nulls not distinct (surface, parent_section_id, sort_order)` deferrable; one target per item; indexes on `parent_section_id`, `workout_id`, `program_id`; RLS: listed sections and their children |
| `exercises.media_key` | column | M7; `ex-NNNN`, not null, unique, immutable; derived from the id suffix on insert |
| `public.media_model_variant`, `public.exercise_media_slots` | enum, curation table | M7; PK `(exercise_id, model_variant, media_role)`; index `(media_asset_id)`; slot and poster triggers; RLS: the exercise has a published release |
| `media_assets_object_path_convention_ck` | check (replaced) | accepts the S11 path and `exercises/<media_key>/<variant>/<role>-vNN.<ext>` |
| `media_assets_select_visible`; `storage.objects` `exercise_media_select_slotted` | policies | the asset read admits slotted assets (one merged policy); Storage serves slotted files |
| `exercise_translations.search_text` | column | M9; `not null default ''`, written by a trigger from name, summary and aliases |
| `private.exercise_library_area_v1`, `import_program_listings`, `import_content_sections`, `import_media_slots`, `exercise_media_key`, `exercise_media_slot_check`, `exercise_media_poster_check`, `search_normalize`, `exercise_search_text`, `exercise_translation_search_text` | private functions | `search_path = ''`, revoked from every client role |
| redefined | functions | `private.import_custom_library` (M3), `private.import_free_workout_listings` (M4), `private.workout_release_canonical`, `private.workout_payload_canonical` (M8) |

| ID | Note |
|---|---|
| CNT3b-D01 | **M2 was pushed alone before the rolled-back pre-push run of M3–M9.** A new enum value cannot be used in the transaction that adds it, so the INF0-D02 bundle cannot test M2 together with its users. M2 is append-only and was dry-run first. M2 also appends `media_role` `poster` for M7, for the same reason. |
| CNT3b-D02 | **`exercise_media` keeps exactly one development placeholder per release** (RFC-0009 amendment 4); `poster` is used by slots only. |
| CNT3b-D03 | **The library keeps `default_target_kind`/`default_target`** (read by `start_custom_workout` and data-access 1.6.0) and adds both defaults beside them; a check keeps the named default equal to `default_target`. The backfill fills only the named default; a v2 library import fills both. A v1 payload is normalised like the backfill, so seed 040 replays `skipped`. |
| CNT3b-D04 | **Membership rows are replaced; identities are only unlisted.** Listings, programme listings and sections are never deleted (`unlisted_at`). A removed topic, a section's translations and items, and an unbound media slot are deleted by their import, because they are curation memberships that no release refers to. The media asset row of an unbound slot stays (RFC-0009 §H). |
| CNT3b-D05 | **The `content_sections` position key is `unique nulls not distinct`.** A plain unique key would let two top-level sections of one surface share a position, because their `parent_section_id` is null. |
| CNT3b-D06 | **`media_key` is derived from the stable id by a trigger.** The RFC-0009 §D.1 id rule makes the key the id's 4-digit suffix, so a `before insert` trigger writes it and the exercise import body stays as CNT3a left it. An id outside the pattern must state a key (`MEDIA_KEY_REQUIRED`). The renderer refuses a shard entry whose ids and key disagree. pgTAP fixtures take ids from a reserved suffix range 9000–9999 (`tests.fixture_exercise_id()`). |
| CNT3b-D07 | **The RFC-0001 §E poster rule (moved here by CNT3a-D01)** is enforced where posters exist: a deferred constraint trigger on `exercise_media_slots` and the slot import's precondition (`MEDIA_POSTER_MISSING`). The release publish guard is unchanged, because each release keeps its `primary_image` (the RFC's "during the transition" clause), and outside development that image is the proprietary one the import already requires. |
| CNT3b-D08 | **`search_text` is written by a trigger**, that is, by the import's insert of the draft translations. It is derived from fingerprinted fields, so it is not in the fingerprint, and the release-child guard makes it immutable once published. The backfill disabled the guard and the `updated_at` trigger only around its statement. |
| CNT3b-D09 | **New trigger messages are trusted-admin only.** `MEDIA_KEY_REQUIRED`, `MEDIA_KEY_IMMUTABLE`, `MEDIA_SLOT_INVALID` and `MEDIA_POSTER_MISSING` are raised only on writes no client role can make. The imports' own preconditions reuse `CONTENT_IMPORT_INVALID`/`CONTENT_REFERENCE_MISSING` (RFC-0009 §C.4), so error-codes is unchanged. |
| CNT3b-D10 | **`20261029200009` merges the two `media_assets` select policies** into `media_assets_select_visible` (same rows), after the performance advisor raised `0006_multiple_permissive_policies` for M7's second policy. `storage.objects` keeps two policies (platform table; P-008 names them). |
| CNT3b-D11 | **T-090 and T-238 read the payload's counts** from the generated `tests/database/001_content_counts.sql`. `catalog.mjs build` renders it from the same source as seeds 010 and 040, and `check` compares it; `build-v2` renders it with the v2 seeds (RFC-0009 §C.3). |
| CNT3b-D12 | **Renderers.** `backend/scripts/content-v2.mjs` holds the shared v2 rendering. It is a new module, so CNT4a's validator changes to `catalog.mjs` merge with a small conflict surface. `catalog.mjs build-v2` renders 010/040/001 from the exercise shards; `programs.mjs build-v2` renders 020/030 from the merged programme shards, plus 050/060 when `program-listings.v1.json`/`content-sections.v1.json` exist. The committed seeds stay content 1.1.0/1.3.0 until CNT6, which commits the v2 seeds and adds 050/060 to `config.toml` (outside this row's paths). |
| CNT3b-D13 | **v2 media and provenance in the payload.** A v2 release's placeholder is `placeholder_<area>_<library_kind>` (§F); its proprietary variant is `exercises/<media_key>/neutral/primary_image-v01.<ext>` with the rights reference `<prefix><NNNN>`. The manifest reuses the v1 editor/owner provenance labels; coach and physiotherapist names stay null until the import row writes the owner's signed list (§E). |
| CNT3b-D14 | **`programs.mjs` keeps no per-side list.** It reads an item's own `per_side`, else the exercise's from the v2 shards, else the reviewed 1.1.0 mapping in the CNT3a migration (`private.exercise_v1_tags()`, the one the database was backfilled from). The six slugs are the same, so every estimate and both digests are unchanged. |
| CNT3b-D15 | **No shard is on `main` yet.** CNT4a's two shards (`abs.v2.json` blob `a28e45cc`, `core-1-1.v2.json` blob `612b76cf`, unmerged branch `origin/codex/cnt4a-tooling-abs` at `3b49cf8`) were used as fixtures outside Git for `build-v2` and the dry run. |
| CNT3b-D16 | **The 1.1.0 → 2.0.0 dry run is one rolled-back transaction.** The v2 exercises are dry-run, then applied inside it, so the dependants' dry runs see the re-releases (M8's cascade); then everything is rolled back. Development was checked unchanged afterwards. |
| CNT3b-D17 | **A programme listing's `level` must equal its programme's difficulty** (RFC-0009 §D.2), and a section item must name a **listed** workout or programme. The import order is therefore listings, library, programme listings, sections (§D.4). |
| CNT3b-D18 | **ADR-0003 clarification (RFC-0009 Q-12):** media bound by `exercise_media_slots` are presentation, approved per file, and never part of a snapshot or a fingerprint. Binding them to the stable exercise follows ADR-0003's exception for what is not training content. Releases remain immutable. |
| CNT3b-D19 | **Catalog RLS stays `authenticated`-only** for the six new tables (CNT3a-D14, P-001), although RFC-0009 §C.3 says `anon`/`authenticated`. |
| CNT3b-D20 | **Contracts:** data-access **1.8.0** (CNT3a-D09); rpc-workout-runtime unchanged (M8 changes when releases are created, not the snapshot); error-codes unchanged (D09). |

Rollback/forward fix: no applied migration is edited, and enum values are never removed. Curation is corrected by
re-importing its file. A broken import function gets a corrective migration restoring the previous body. M8 is reverted
only by a migration restoring 20261029180004's canonical bodies, which re-opens DOC7-F01. Seed/fixture impact: the
committed seeds are unchanged and replay `skipped` (010 30/30, 020 42 + 8, 030 26, 040 29);
`tests/database/001_content_counts.sql` is new and generated; the v2 seeds are rendered by `build-v2` and committed by
CNT6.

## BEP2 implementation notes

RFC-0010 §C–§H server side (D-055, D-057 with DOC8-F02), migrations `20261029220001`..`20261029220007` (M1–M7), applied
on development 52/52 → 59/59; pgTAP `backend/supabase/tests/database/2500_progress_rules.sql` (`T-287`..`T-337`).

- **M1 `session_status_partial`:** `partial` added alone (an enum value cannot be used in the transaction that adds it),
  pushed before M2–M7 were tested (the CNT3b-D01 practice).
- **M2 `partial_sessions_shape`:** `workout_sessions_check1` replaced by `workout_sessions_status_shape_ck` (`partial`
  carries finish, day and active time); `resumes_session_id` (self FK, `on delete set null`), `resume_from_sort_order`,
  `workout_sessions_resume_pair_ck`, the unique partial index `workout_sessions_resumes_uidx` (it also covers the FK);
  `private.session_progress(uuid)`.
- **M3 `abandon_workout_partial`:** `abandon_workout(uuid, timestamptz)` dropped, `abandon_workout(uuid, timestamptz,
  integer default null)` created; `complete_workout` refuses `partial` and zero-set sessions.
- **M4 `resume_workout`:** the fifteenth `security definer` RPC.
- **M5 `sequential_unlock_streak_m3`:** `start_workout` lock step; both streak functions under M3; `metrics_weekly_goal`
  and `metrics_totals` replaced in place (columns kept, `sessions_partial` appended).
- **M6 `reset_progress`:** `private.progress_resets` and the sixteenth `security definer` RPC.
- **M7 `body_goals`:** `public.body_goals` with RLS and grants; `private.destroy_training_records` and `export_my_data`
  redefined; the private revoke sweep.

| ID | Decision |
|---|---|
| BEP2-D01 | **pgTAP numbering and file.** CNT3a holds `T-278`..`T-286` and the planned `2300` file name, so every RFC-0010 §K case moves by +9 (RFC `T-n` → `T-(n+9)`): partial `T-287`..`T-294`, resume `T-295`..`T-304`, streak and goal `T-305`..`T-314`, unlock `T-315`..`T-320`, reset `T-321`..`T-328`, body goals `T-329`..`T-336`; `T-337` is new (D-057's zero-set refusal). File `2500_progress_rules.sql`. |
| BEP2-D02 | **`SESSION_EMPTY`** (`PT409`, `session_id`, not retryable) is the new code for D-057's zero-set `complete_workout` refusal (none existed); a session with only skipped sets is refused too, matching §C.1's "completed set". It is checked after the time bounds, so a bad timestamp still answers its own code first. |
| BEP2-D03 | **Abandoned keeps no active time:** when the verdict is `abandoned`, `p_active_duration_seconds` is ignored, not validated (a zero-set quit never fails on a bad timer). The partial verdict validates it as `complete_workout` does. |
| BEP2-D04 | **Resume offset capped:** `resume_from_sort_order = least(done + 1, total)`. A partial that logged every exercise (quit on the last screen) resumes at its last exercise; `done + 1` would start past the end, and such a resumption could never be completed because `complete_workout` needs a completed set of its own. |
| BEP2-D05 | **Progress positions are ranks** over `(sort_order, id)` of the session's snapshot rows, which a snapshot numbers 1..n; `resume_from_sort_order` is such a position and the copy keeps `sort_order`, so a chain stays consistent. |
| BEP2-D06 | **Resume replay** requires the stored session to resume the named source; a missing source with an existing client id is `IDEMPOTENCY_PAYLOAD_MISMATCH` (never handed back as created). A `unique_violation` on `workout_sessions_resumes_uidx` answers `already_resumed`; one on the one-active index answers `SESSION_ACTIVE_EXISTS`. |
| BEP2-D07 | **Resume entitlement** re-checks the programme release's entitlements for a programme source and the listing's for a free source (the source start RPC's rule); `release_unavailable` judges the workout release only (S14-D06's `published`/`retired`). |
| BEP2-D08 | **Streak M3** uses `security invoker` gaps-and-islands; `completed_today` = "the latest counted day is today"; the current run is taken from the latest island, 0 when it ended before yesterday. `metrics_best_streak()` computes its current run the same way (asserted equal). |
| BEP2-D09 | **`body_goals` update grant includes `user_id`** (RFC §G.2 said `target_weight_kg` only): a PostgREST upsert (`merge-duplicates`) sets every sent column, the conflict key included, so without it the documented upsert fails with `42501`. The update policy pins `user_id` to the caller, as on `profiles`, `body_measurements` and `session_feedback` (P-002). |
| BEP2-D10 | **`private.progress_resets` is a user-owned table** reached from `auth.users`, so `T-184`'s closure counts eighteen tables (RFC §I said 17 with `body_goals` alone) and `T-204` names it as the one table the export does not read (it holds no user content, RFC-0005 §F.3's rule). Its `reset_at` index serves no query yet (the purge is per user through the primary key) and is the new advisor `0005` row; a global purge job may use it later. |
| BEP2-D11 | **History embed:** `resumed_by:workout_sessions!resumes_session_id(id,status)` (the RFC's form, the column hint) embeds the one-to-many side for this self-referencing key and works; the constraint-name hint answers `PGRST200`. data-access 1.9.0 names the column form. |
| BEP2-D12 | **Zero-set fixtures:** D-057 made every test that completed a session without a set fail with `SESSION_EMPTY`. `000_setup.sql` adds `tests.log_completed_set()` and `tests.log_active_set()` (a completed set with 0 reps in slot round 50/set 99, so reps, volume and every logged slot stay as before) and the affected fixtures call them, each line marked. This touches `500`, `900`, `1100`, `1500`, `1700`, `2000` besides RFC M.1's list (the list predates D-057's addition); only counts, vectors and fixture lines changed, each with its reason. |
| BEP2-D13 | **M2 vectors rewritten for M3** (`T-128`..`T-137`, `T-170`, `T-230`, `T-231`, `T-250`): each assertion states the M3 reason; `T-131` and `T-134` moved their days so they still discriminate (`T-134` compares the best run, because the current run depends on where "today" lands per timezone by design). `T-123` reads one partial instead of one abandoned session, and `T-035` targets day 1 because day 2 is now locked first. |
| BEP2-D14 | **Contract numbering:** rpc-workout-runtime 1.6.0, metrics 1.3.0, rpc-account 1.2.0, data-access 1.9.0, data-export 1.4.0, error-codes 1.8.0 (the next minor of each on main); the dropped two-argument `abandon_workout` and M3 are taken under the pre-launch exception (RFC-0003 Q-6). The `contracts/README.md` index is updated (path widening, as CNT3b did). |

Rollback/forward fix (RFC-0010 §J): each migration is reverted by a corrective one — restore the M2 streak bodies, the
previous views and `start_workout`, and the two-argument `abandon_workout`/old `complete_workout` (a `partial` row then
needs the owner's decision: converting it to `abandoned` loses counted days); `reset_progress` and `resume_workout` can
be revoked without data loss; `body_goals` is dropped only after an export notice; the enum value stays unused. Seed and
fixture impact: no seed changed; development held no partial, resume, reset or goal row before or after the run.

## PI1a implementation notes

RFC-0010 §G.1 (D-057) on RFC-0009 §C.3.3 (M5, D-056), migration `20261029230001_program_listing_personal_markers.sql`,
applied on development 59/59 → 60/60; pgTAP `backend/supabase/tests/database/2600_personal_listings.sql` (`T-338`..`T-342`).

| Object | Kind | Notes |
|---|---|---|
| `program_listings.personal_level` (`fitness_level`), `.personal_focus` (`workout_focus`) | columns | nullable; `program_listings_personal_pair_ck`: both or neither; a marked row is a "Customised for you" template |
| `program_listings_personal_key` | unique constraint | `(personal_level, personal_focus)`, deferrable initially immediate; nulls are distinct, so unmarked rows are unaffected; its index serves PLN1's lookup |
| `program_listings_family_level_key` | constraint (replaced) | M5's `unique (family_key, level)` → `exclude using btree (family_key with =, level with =) where (personal_level is null)`, deferrable initially immediate; same name |
| `private.import_program_listings` | function (redefined) | optional `personal_level`/`personal_focus` per entry (both or neither, enum values); duplicate pairs refused; the family-level duplicate check applies to unmarked entries only; the markers take part in `skipped`/`updated` |

| ID | Decision |
|---|---|
| PI1a-D01 | **Exclusion constraint, not a partial unique index** (CNT5d-F04; the brief's "for example"). A partial unique index cannot be deferrable, and the import defers the family key by name so that a level reshuffle inside one family applies in one run. The exclusion constraint keeps the name, the deferral and the rule for unmarked rows; a violation reports `23P01` instead of `23505` (`T-265` updated; no client writes the table). |
| PI1a-D02 | **The catalog and search exclusion is a read rule, not RLS.** The challenge catalog and PLN1's lookup read listed rows of one public catalog table as the same role; RLS cannot tell the two reads apart, and RFC-0010 §G.1 asks for no new role, view or RPC. data-access 1.10.0 states the filters: `personal_level=is.null` for the catalog, the same through `program_listings!inner` for the programme search, and `personal_level=eq.…&personal_focus=eq.…` for the lookup. No privacy impact: the templates are published catalog content. |
| PI1a-D03 | **The markers are not tied to `level`/`focus`.** RFC-0010 §G.1 states no such rule, so no check binds `personal_level = level` or `personal_focus = focus` (the authored 12 are equal; finding PI1a-F02). `level` still equals the programme's difficulty (M5). |

Rollback/forward fix: forward only (ADR-0006). A corrective migration may drop the two columns and restore M5's
`unique (family_key, level)` only after the marked rows are deleted or re-keyed (four templates share each family level).
Seed and fixture impact: seed `050_program_listings.sql` is re-rendered from `program-listings.v1.json` 2.1.0 (38
listings, 12 marked); seeds 010–040 and 060 are unchanged; pgTAP fixtures create marked rows only inside rolled-back tests.

## CNT7 implementation notes

Migration `20261030120001_program_listing_report_text.sql`, applied on development 60/60 → 61/61; pgTAP
`backend/supabase/tests/database/2700_listing_report_text.sql` (`T-343`). No table, column, constraint, grant or policy
changes.

| Object | Kind | Notes |
|---|---|---|
| `private.import_program_listings` | function (redefined) | PI1a-F04: the listing row's `detail` appends ` personal <level>/<focus>` only when the entry is marked (`format()` never returns null, so the old `coalesce` printed ` personal /` on every unmarked row); every rule, write and message is `20261029230001`'s |

| ID | Decision |
|---|---|
| CNT7-D01 | **No `hold` column (CL1a-F01, PF1-F02).** RFC-0009 §C (C.1–C.4, M1–M9) and §D.1 (the format-v2 entry and its field rules), and RFC-0001 §A–§F, never name a stored `hold`; the shards' `hold` is a validator-only field added by CNT4a (`catalog.mjs` rules 1 and 7). AGENTS.md requires an accepted RFC for a schema change, so this row writes no migration, import mapping or contract bump for it. Recommended answer (an RFC-0009 amendment, for the coordinator): `exercise_releases.hold boolean not null default false`, written by `private.import_exercise_catalog()` from the shard and covered by the release fingerprint and the release-child guard (it is a property of the movement, which the player and RX2's replacement read, not of the library curation), exposed in the data-access catalog select as a minor bump (1.11.0); then the client drops `interimHoldSlugs`. |
| CNT7-D02 | **The report text is fixed by a corrective migration**, not an edit of `20261029230001` (applied and merged). The function body is copied unchanged except one expression; `T-343` is red without the migration and green with it. |
| CNT7-D03 | **PI1a-F02/F03 are tooling checks only.** `programs.mjs check`/`build-v2` refuse a marked programme listing whose `personal_level`/`personal_focus` differs from its `level`/`focus`, and a section item that names a marked programme. No database rule (coordinator, PI1a merge note); the import still accepts both. |
| CNT7-D04 | **`pelvic-floor-contraction` (ex-1051, CNT5c-F01)** is authored in `abs.v2.json` (the abs/core shard, block 1001–1999, next free id), `training`, `beginner`, `hold: false` (counted repetitions of a five-second squeeze and a full release), `physio_required: true`, unapproved. The shard keeps content version 2.0.0 (`catalog.mjs` rule 1 pins it; RFC-0009 §D.3 bumps only on a format change), and the import creates one new exercise release while the other 345 replay `skipped`. Rule 6 now warns "51 entries; the plan says 50" for abs (a planning number). |

Rollback/forward fix: forward only (ADR-0006). Re-applying `20261029230001`'s body restores the old text. The new
exercise is never deleted: a correction is a new release through `azm.import_allow_new_release`, and withdrawing it from
the library is a `library_exclusion` in the shard (the library import unlists it). Seed and fixture impact: seeds 010 and
040 and `001_content_counts.sql` are re-rendered (346 exercises, 345 library entries); 020–060 are unchanged.

## CNT8 implementation notes

Migration `20261030140001_exercise_release_hold.sql` (D-058, an RFC-0009 amendment from CNT7-D01), applied on
development 61/61 → 62/62; pgTAP `backend/supabase/tests/database/2800_exercise_hold.sql` (`T-344`..`T-346`). No new
table, grant or policy.

| Object | Kind | Notes |
|---|---|---|
| `exercise_releases.hold` | column | boolean not null default false; `true` = a static hold (seconds, never a warm-up); immutable with the release through `guard_release_transition()` |
| `private.exercise_payload_canonical`, `private.exercise_release_canonical` | functions (redefined) | `tags.hold` added (payload side `coalesce(hold, false)`), so the flag is in the release fingerprint and, through `20261029200007`, in the workout and programme fingerprints |
| `private.import_exercise_catalog` | function (redefined) | the `20261029180004` body; the tag check refuses a `hold` that is not absent, null or boolean; the release insert writes `coalesce(hold, false)` |

| ID | Decision |
|---|---|
| CNT8-D01 | **Backfill instead of re-release.** The migration sets `hold = true` on the published release of the 84 slugs whose shard says so (list generated from the shards on 2026-10-30), with the release guard and `updated_at` trigger disabled for that statement only (the CNT3a `20261029180002` method). The flag was already authored in the shard each release came from, so this records a fact rather than changing content, and it avoids re-releasing 84 exercises and, through M8, most workouts and programmes. Proof: the development seed 010 dry run with `hold` in the fingerprint is 346 `skipped`, and the PostgREST pass compares all 346 published flags with the shards. |
| CNT8-D02 | **Retired releases keep `false`.** No import compares them, and the 1.1.0 ones came from v1 payloads that state no hold, so `T-284` (each 1.1.0 release equals its normalised v1 form) stays true. A first rehearsal that also updated retired rows failed `T-284` on four 1.1.0 releases. |
| CNT8-D03 | **An absent `hold` means `false`** in the import and the fingerprint, so v1 payloads and test fixtures stay valid; `catalog.mjs` still requires the field in every v2 shard (rule 1). |
| CNT8-D04 | **`tests.expected_hold_exercises()`** joins the generated `001_content_counts.sql` (84), so `T-344` and `T-346` assert what seed 010 publishes rather than a typed number. |
| CNT8-D05 | **Family 5 release 2 (CNT7-F02).** `pelvic-floor-14` and its four workouts are re-released from `cnt5c.v2.json` with `pelvic-floor-contraction` (ex-1051) first in every circuit (8–10 reps, rest 20 s, RPE 6) and AZM's own note and description text. Release, block and day ids use `0005c0000901`+ and item ids `0005c0009001`+, so a Git-seeded database publishes them as release 1 and an upgraded one as release 2 without an id clash. Still `physio_required` and unapproved (RFC-0009 §E). |

Rollback/forward fix: forward only (ADR-0006). A wrong flag is corrected by a new release from the shard, never by an
update. Removing the column needs a corrective migration that first restores the `20261029180004` canonical bodies,
and a data-access major version. Seed and fixture impact: seed 010 carries `hold` (digest changed, 346 entries); seed
020 carries family 5 release 2; `001_content_counts.sql` gains `expected_hold_exercises()`; 030–060 unchanged.

## MED1 implementation notes

Migrations `20261105120001_content_media_slots.sql` (RFC-0011 MED-M1, §C.3) and `20261105120002_restart_program.sql`
(MED-M2, §F.3–§F.4; DR7's server half), D-061; applied on development 62/62 → 64/64. pgTAP
`backend/supabase/tests/database/2900_restart_program.sql` (`T-347`..`T-360`, RFC-0011 §F.6 cases 1–14) and
`2950_content_media_slots.sql` (`T-361`..`T-366`). Manifest `backend/content/media-slots.v1.json` 1.0.0, empty payload.

| Object | Kind | Notes |
|---|---|---|
| `public.content_media_role` | enum | `hero`, `card_figure`, `row_image`, `banner` |
| `public.content_media_slots` | table (content, curation) | `id`, exactly one of `workout_id`/`program_id`/`section_id` (FKs `on delete restrict`; check `content_media_slots_one_subject_ck`), `media_role`, `model_variant` (default `neutral`), `media_asset_id` (FK restrict), `approved_at` not null, `created_at`, `updated_at` (trigger); partial unique `(subject, media_role, model_variant)` per subject kind, index `(media_asset_id)`; RLS select for `authenticated` when the subject is visible |
| `private.content_media_slot_check()` | trigger function | `MEDIA_SLOT_INVALID` unless the asset is an `azm_proprietary` image with a rights reference at `content/<kind>/<slug, key or family_key>/<variant>/<role>-vNN.webp` |
| `media_assets_object_path_convention_ck` | check (widened) | adds the `content/...` pattern; the S11 and RFC-0009 §F patterns stay |
| `media_assets_select_visible`, `storage.objects` `exercise_media_select_slotted` | policies (recreated) | one more branch each: bound by a readable content slot |
| `private.import_content_media_slots(manifest, payload, dry_run)` | function, invoker | the manifest's `content` block: created / updated / skipped / unbound; creates asset rows, keeps unbound ones |
| `program_enrollments.restarted_from_enrollment_id` | column | see the table above |
| `public.restart_program(uuid, uuid)` | RPC, definer (the seventeenth) | rpc-program-enrollment 1.2.0 |
| `private.restart_json(program_enrollments, boolean)` | function | `enrollment_json` plus the link, the release and `release_changed` |

| ID | Decision |
|---|---|
| MED1-D01 | **The trigger leaves the subject count to the check.** A row with no or two subjects passes the trigger untouched so the check constraint answers `23514`, the code `T-361` and the client mapping expect. |
| MED1-D02 | **A programme path may use its family key.** RFC-0011 §C.3 binds one family hero to every level ("an asset may be bound by several slots") and also requires the subject's slug in the path; both hold only if a programme's path segment may be its own slug **or** its listing's `family_key`. A workout or section path must name it exactly. |
| MED1-D03 | **Slot visibility relies on the subject tables' RLS.** The slot policy's subqueries and the asset/Storage branches (which read `content_media_slots` itself) run under the caller's RLS, so they admit exactly the listed and non-draft rows; no `private` helper is used because no Data API role has `USAGE` on `private` (S04-D01). The one-policy rule on `media_assets` (advisor `0006`) is kept by recreating the existing policies, not adding new ones. |
| MED1-D04 | **Content assets live in the existing `exercise-media` bucket** (the `media_assets` Storage check names that bucket only); the prefix `content/` separates them. A new bucket would need a Storage policy change and a P-008 change for no gain. |
| MED1-D05 | **`restart_program` repeats the replay check after the lock** (§F.3 step 2 is kept first): a same-key retry racing the first call waits on the row lock and is then answered with the first call's enrolment instead of `ENROLLMENT_NOT_ACTIVE`. |
| MED1-D06 | **The new enrolment's local date** uses the profile timezone, `UTC` when the profile has none (a restart needs an existing enrolment, so a profile exists in practice). |
| MED1-D07 | **T-numbers:** §F.6's cases are `T-347`..`T-360` in order (the RFC already began at CNT8's next free id); the MED-M1 cases follow as `T-361`..`T-366`. |

Rollback/forward fix: forward only (ADR-0006). Unbinding is a re-import without the slot; hiding Restart plan is
`revoke execute on function public.restart_program(uuid, uuid) from authenticated` (no data loss); the column, enum and
table stay unless a corrective migration drops them while unused. Seed and fixture impact: none (no seed renders the
manifest yet; the first bound batch adds one, ART4-up).
