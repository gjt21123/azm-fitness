# Data export format v1

Status: **Accepted for implementation** by SB3a (2026-10-22) under RFC-0005 (D-042). Backend-owned; the
frontend reviews it at SB3b, which renders the readable summary from it.
Version: `1.5.0` (MED1, RFC-0011 §F.4 / D-061: each `enrollments` entry carries `restarted_from_enrollment_id` (uuid or `null`; from `to_jsonb` of the row), the enrolment that Restart plan replaced. `format_version` stays 1). 1.4.0 (BEP2, RFC-0010 §C.6, §G.2 / D-057: a new section `body_goals` (the target weight, an object or `null`; also accepted in `p_sections`; last in the section order); `workout_sessions` entries may be **`partial`** and carry `resumes_session_id` and `resume_from_sort_order` (from `to_jsonb` of the row); `body_measurements.body_fat_percent` may now hold a client-written, self-selected visual estimate (RFC-0010 §G.4). `format_version` stays 1. Additive. 1.3.0 (CW1a, RFC-0008 §B.6 / D-052: a new section `custom_workouts` (the user's definitions with their items, also accepted in `p_sections`; last in the section order); `workout_sessions` entries may be **custom** sessions: `workout_release_id` and `workout_key` null, `workout_title` = `custom_title`, plus the two new columns `custom_workout_id` (null once the definition is deleted) and `custom_title`, and the custom prescription snapshot (`origin: "custom"`). Before 1.3.0 a session without a release would have been dropped by an inner join; the producer now left-joins. Additive. 1.2.0 (BEP1, RFC-0007 §D.5: `body_measurements` entries carry `local_date` and `profile` carries `week_starts_on`; both come from `to_jsonb` of the row, so `export_my_data` is unchanged and the new fields appear automatically. Additive. 1.1.0 (SB3c, SB3a-F01: the **paged export**, RFC-0005 §D.5's additive `p_sections`, plus a
session cursor; see "Paged export (1.1.0)" below. The file's shape and `format_version: 1` are unchanged;
a call without `p_sections` is exactly the 1.0.0 call. Frontend review at SB3b.)
Owner: data/backend owner
Design: [RFC-0005 §D](../../docs/architecture/rfc/RFC-0005-data-subject-rights.md). Producer:
`public.export_my_data(p_client_request_id uuid, p_sections text[] default null, p_after_session_id uuid default null)`,
migration `20261022230001_export_pagination_body_consent_gate.sql` (1.0.0: `20261022210001_data_subject_rights.sql`
with only `p_client_request_id`), specified in [rpc-account.v1.md](rpc-account.v1.md) 1.1.0 for the
one-call form and below for the paged form. Tests: `T-204`..`T-206`, `T-211`, `T-215`, `T-216`
([Access matrix](../../docs/architecture/ACCESS_MATRIX.md)).

Compatibility: adding a section or a key is a minor bump; renaming or removing one, or changing a unit, is
major (a new file). A reader must ignore keys it does not know.

## What the file is

The JSON object `export_my_data` returns: **what AZM's server holds about the caller**, in one consistent
read (a paged export assembles it from several reads, below). The client writes it to `azm-data-<yyyy-mm-dd>.json` in its cache directory and renders
`azm-data-<yyyy-mm-dd>.html` from it on the device (RFC-0005 §D.3–D.4). Nothing is stored server-side
apart from the request time used by the rate limit.

Conventions:

- UTF-8 JSON. Timestamps are ISO 8601 in UTC with an explicit offset (`2026-10-22T19:00:00.123456+00:00`);
  dates (`started_on`, `finished_local_date`) are `yyyy-mm-dd` in the user's profile timezone, as stored.
- Units are canonical and named in the key: kilograms (`load_kg`, `weight_kg`), metres (`height_m`,
  `waist_m`, `distance_metres`), seconds (`duration_seconds`, `active_duration_seconds`), percent
  (`body_fat_percent`). Numbers stored as `numeric` may arrive as decimals (`20.00`); decode as numbers.
- Arrays are always present (`[]` when empty). `profile` is `null` for a user who never wrote one.
- Ordering is stable: by time, then id.
- Names of AZM content (`program_title`, `workout_title`, `exercise_name`, goal and equipment `name`) are in
  the export `locale`: the profile locale, `ar` when there is no profile (RFC-0005 Q-7); a title missing
  in that locale falls back to the other one.

## Top level

| Key | Type | Meaning |
|---|---|---|
| `format` | string | always `azm-data-export` |
| `format_version` | integer | `1` |
| `generated_at` | timestamp | when the read ran |
| `user_id` | uuid | the caller |
| `locale` | `ar` \| `en` | the export locale |
| `account` | object | below |
| `profile` | object \| null | every column of `profiles` (since 1.2.0 including `week_starts_on`) |
| `goals`, `equipment` | array | `{code, name, created_at}` |
| `consents` | array | below |
| `body_measurements` | array | every column of `body_measurements` (since 1.2.0 including `local_date`, one row per local day; since 1.4.0 `body_fat_percent` may be the user's self-selected visual estimate from the body-shape picker, never a measurement) |
| `entitlements` | array | below |
| `enrollments` | array | below |
| `workout_sessions` | array | below |
| `export_requests` | array | `{client_request_id, requested_at}` of the requests in the current 24-hour window, this one included |
| `custom_workouts` | array | below (1.3.0) |
| `body_goals` | object \| null | below (1.4.0) |

### `account`

`{id, email, is_anonymous, created_at, last_sign_in_at, providers}`. `email` is `null` for a guest;
`providers` lists the identity provider names (`email`, `google`), never a token. **Excluded:** the password
hash, sessions, refresh tokens, MFA factors, `raw_app_meta_data`, provider tokens and the Auth audit log
(RFC-0005 §F.3).

### `consents`

One object per grant (`user_consents` row), ordered by `accepted_at`:
`{consent_id, document_kind, locale, version_label, content_sha256, source_url, accepted_at,
is_current_version, in_force, changes}`. `changes` is the grant's `user_consent_changes` history:
`{change_id, client_change_id, sequence_number, change, changed_at}` with `change` in
`withdrawn | renewed`. The documents' text is not copied; `source_url` points to it.

### `entitlements`

`{grant_id, entitlement_key, source_type, valid_from, valid_until, revoked_at, revoke_reason, created_at}`.
**Excluded:** the grant's source reference, which may later hold a store purchase token (ADR-0009).

### `enrollments`

Every column of `program_enrollments`, plus `program_key` (the programme slug), `program_title`, and
`adjustments`: every column of its `program_enrollment_adjustments`, by `sequence_number`. Programme
content is not copied. Since 1.5.0 the columns include `restarted_from_enrollment_id` (`restart_program`; `null` for a
plain enrolment or once the replaced row is gone).

### `workout_sessions`

Every column of `workout_sessions` (`enrollment_id` and `program_day_id` are `null` for a free workout;
since 1.3.0 a custom workout also has `workout_release_id` null and carries `custom_workout_id` and `custom_title`;
since 1.4.0 `status` may be `partial` — a session left after at least one completed set, with its `finished_local_date`
and `active_duration_seconds` — and every entry carries `resumes_session_id` (the partial session it resumes, or `null`)
and `resume_from_sort_order`),
plus `workout_key` (`null` for a custom session), `workout_title` (the release title in the export locale, or
`custom_title` for a custom session), `feedback` (every column of its `session_feedback` row, or `null`) and
`exercises`: every column of each `session_exercises` row by `sort_order`, including the `prescription`
snapshot of what the user was asked to do, plus `exercise_key`, `exercise_name` and `set_logs` (every
column of `set_logs`, by `round_number`, `set_number`). **Excluded:** exercise instructions, coaching cues,
media and other catalog content (Implementing Regulations Art. 6; AZM's intellectual property).

### `custom_workouts` (1.3.0)

The user's own workout definitions (RFC-0008; a preference under `privacy`, kept by `delete_training_history`
and by a health-notice withdrawal), ordered by `created_at`, `id`:
`{id, name, rest_seconds, revision, created_at, updated_at, items}`; `items` by `sort_order`:
`{sort_order, exercise_key, exercise_name, target_kind, target_value}`. `exercise_key` is the exercise slug;
`exercise_name` is in the export locale from the exercise's newest published release. Live example (CW1a, ids
shortened):

```json
"custom_workouts": [{"id": "466da4ad-…", "name": "تمريني الصباحي", "rest_seconds": 20, "revision": 2,
  "created_at": "…", "updated_at": "…",
  "items": [{"sort_order": 1, "exercise_key": "plank", "exercise_name": "…", "target_kind": "duration", "target_value": 20},
            {"sort_order": 2, "exercise_key": "jumping-jack", "exercise_name": "…", "target_kind": "duration", "target_value": 45}]}]
```

### `body_goals` (1.4.0)

The user's target weight (RFC-0010 §G.2; body data under the health notice): `{target_weight_kg, created_at,
updated_at}`, or `null` when there is none. Destroyed with the body data by `delete_training_history` and a
health-notice withdrawal; kept by `reset_progress`. BMR is derived on the phone and never exported.

## Example (shortened; synthetic values)

```json
{
  "format": "azm-data-export",
  "format_version": 1,
  "generated_at": "2026-10-22T20:15:03.120934+00:00",
  "user_id": "5b0d2c9e-0f4e-4a7b-9a51-2f7d0c3e8a11",
  "locale": "ar",
  "account": {"id": "5b0d2c9e-0f4e-4a7b-9a51-2f7d0c3e8a11", "email": "user@example.test", "is_anonymous": false,
              "created_at": "2026-10-22T20:10:00+00:00", "last_sign_in_at": "2026-10-22T20:10:01+00:00", "providers": ["email"]},
  "profile": {"user_id": "5b0d2c9e-…", "display_name": null, "locale": "ar", "timezone": "Asia/Riyadh", "unit_system": "metric",
              "fitness_level": "beginner", "training_days_per_week": 3, "preferred_session_duration_seconds": 1200,
              "onboarding_completed_at": "2026-10-22T20:10:05+00:00", "created_at": "…", "updated_at": "…", "week_starts_on": 1},
  "goals": [{"code": "general_fitness", "name": "…", "created_at": "…"}],
  "equipment": [],
  "consents": [{"consent_id": "…", "document_kind": "health_notice", "locale": "ar", "version_label": "…",
                "content_sha256": "…", "source_url": null, "accepted_at": "…", "is_current_version": true,
                "in_force": true, "changes": []}],
  "body_measurements": [{"id": "…", "user_id": "…", "client_measurement_id": "…", "measured_at": "…", "weight_kg": 81.5,
                         "height_m": 1.78, "waist_m": null, "body_fat_percent": null, "created_at": "…", "updated_at": "…",
                         "local_date": "2026-10-22"}],
  "entitlements": [],
  "enrollments": [{"id": "…", "status": "active", "started_on": "2026-10-22", "program_key": "home-start",
                   "program_title": "…", "adjustments": [], "…": "…"}],
  "workout_sessions": [{"id": "…", "client_session_id": "…", "enrollment_id": null, "program_day_id": null, "status": "completed",
                        "started_at": "…", "finished_at": "…", "finished_local_date": "2026-10-22", "active_duration_seconds": 1100,
                        "workout_key": "full-body-a", "workout_title": "…",
                        "feedback": {"session_id": "…", "user_id": "…", "feel": "just_right", "quit_reason": null, "created_at": "…", "updated_at": "…"},
                        "exercises": [{"id": "…", "sort_order": 1, "exercise_key": "…", "exercise_name": "…", "prescription": {"…": "…"},
                                       "set_logs": [{"id": "…", "client_set_id": "…", "round_number": 1, "set_number": 1,
                                                     "completion_state": "completed", "reps": 12, "load_kg": 10,
                                                     "duration_seconds": null, "distance_metres": null, "rpe": null,
                                                     "performed_at": "…", "created_at": "…", "updated_at": "…"}]}]}],
  "export_requests": [{"client_request_id": "…", "requested_at": "…"}]
}
```

A real response from development is in
[`docs/handoffs/evidence/sb3a/postgrest-live.txt`](../../docs/handoffs/evidence/sb3a/postgrest-live.txt).

## Size

RFC-0005 §D.5 estimated about 15 KB per completed workout. SB3a measured about **19.7 KB** for a workout
of 8 exercises × 3 sets (set logs are 65 % of it, the prescription snapshots 10 %): a 1 000-session user's
file is 19.7 MB. One call refuses a response above **20 MB** (`PAYLOAD_TOO_LARGE`, `details.limit_bytes`).
Building the whole file in one call took 6–16 s on development, around the 8 s `authenticated` statement
timeout (SB3a-F01, `500` `57014` on 2 of 3 PostgREST calls). The paged export (1.1.0) fixes that: SB3c's
three paged runs of the same 1 000-session user answered **30 of 30 calls `200`**, each page about 1.97 MB,
0.8–5.6 s client wall time per call including the transfer
([transcript](../../docs/handoffs/evidence/sb3c/postgrest-live.txt)).

## Paged export (1.1.0)

The client **always** uses the paged form (SB3b); the one-call form stays for small accounts, the support
runbook's SQL and 1.0.0 readers, and may time out for a very large account.

```
POST /rest/v1/rpc/export_my_data
{"p_client_request_id": "<uuid v4>", "p_sections": ["account","profile","goals","equipment","consents",
 "body_measurements","entitlements","enrollments","workout_sessions","export_requests","custom_workouts"]}
-> 200 {format, format_version, generated_at, user_id, locale, <the requested sections>, "page": {
         "sections": [...], "session_page_size": 100, "after_session_id": null, "next_after_session_id": "<uuid>|null"}}

(while next_after_session_id is not null)
POST /rest/v1/rpc/export_my_data
{"p_client_request_id": "<the same uuid>", "p_sections": ["workout_sessions"], "p_after_session_id": "<next_after_session_id>"}
-> 200 {format, format_version, generated_at, user_id, locale, "workout_sessions": [...], "page": {...}}
```

- **Sections:** `p_sections` names any non-empty subset of the eleven sections above (ten before 1.3.0) (contract names, any
  order, duplicates harmless). Only those keys and the five top-level envelope keys are returned, plus
  `page`. `page.sections` lists them in contract order.
- **Session pages:** when `workout_sessions` is requested, it holds at most `session_page_size` (100)
  sessions in the file's order (`started_at`, then `id`), starting after `p_after_session_id` (none: from
  the first). `page.next_after_session_id` is the last session of a full page when more follow, otherwise
  `null`. Every other section is returned whole in one call.
- **Assembly:** the client takes the envelope and sections of the first call, appends each later page's
  `workout_sessions` in order, drops `page`, and writes the result to `azm-data-<yyyy-mm-dd>.json`. That is
  the 1.0.0 file; `T-215` proves it equals the one-call export section by section (apart from
  `generated_at`). An account with up to 100 sessions needs one call.
- **One export, one slot:** every call of a paged export reuses the first call's `p_client_request_id`, so
  only the first takes one of the three daily slots; later calls are replays (RFC-0005 §D.5). A new id is a
  new export. A retry of a failed page is free.
- **Consistency:** each call is one statement (one snapshot). Pages are read at different moments, so a
  session written while the export runs may be missing; keyset paging never repeats or skips a session
  that existed throughout.
- **Refusals** (all `422 INVALID_ARGUMENT`, none takes a slot): an empty `p_sections`, an unknown or null
  section name (`field: p_sections`); a `p_after_session_id` without `workout_sessions` in `p_sections`, on
  the one-call form, or not one of the caller's sessions (another user's and a missing id answer the same)
  (`field: p_after_session_id`, for example after `delete_training_history` between pages: restart the
  export with the same request id). A page above 20 MB is `413 PAYLOAD_TOO_LARGE` and takes no slot.
- **Errors** as for the one-call form: `AUTH_REQUIRED`, `INVALID_ARGUMENT`, `RATE_LIMITED`,
  `PAYLOAD_TOO_LARGE`; a `5xx` is retryable with the same request id.

## Completeness rule

Every table that reaches `auth.users` through a foreign key (the sixteen of `T-184` since CW1a: `custom_workouts` and `custom_workout_items` are the section `custom_workouts`) is either a section
here or nested in one; `T-204` fails the build when a migration adds a user-owned table that
`export_my_data` does not read. `private.data_export_requests` appears as `export_requests`.
