# Workout runtime RPCs v1

Status: Accepted by S04; backend-owned; implemented by S06; reconciled against the development project by S14; consumed by S13/S15 and mocked by S05.
Version: `1.6.0` (BEP2, RFC-0010 §C–§E / D-055, D-057: **`abandon_workout` decides** — a session holding a `completed` set log ends `partial` (with `finished_local_date` and `active_duration_seconds`), otherwise `abandoned`; its signature is now `abandon_workout(uuid, timestamptz, integer default null)`; the dropped two-argument form is a breaking change taken under the recorded **pre-launch exception** (RFC-0003 Q-6), and a two-argument call still resolves through the default (the null form is **deprecated**: the server stores the elapsed time); the response gains `finished_local_date`, `active_duration_seconds` and `progress {done, total, percent}`. New **`resume_workout`** (Continue x %, the fifteenth `security definer` RPC; with `reset_progress` in [rpc-account](rpc-account.v1.md) there are sixteen). `start_workout` gains step 4a, the sequential lock **`PROGRAM_DAY_LOCKED`**. `complete_workout` refuses a `partial` session (`SESSION_NOT_ACTIVE`) and, D-057 for DOC8-F02, a session with no completed set (**`SESSION_EMPTY`**). A client older than PRG1/PRG2 decodes `partial` as unknown and shows the two new codes as generic errors; PRG1 and PRG2 follow BEP2 in one batch (RFC-0010 Q-16). pgTAP `T-287`..`T-304`, `T-315`..`T-320`, `T-337`. 1.5.0 (CNT3a, RFC-0001 §D as accepted by D-056: every new catalog snapshot (`start_workout`, `start_free_workout`) is **`snapshot_version` 3**, a strict superset of 2: `prescription.item` gains `per_side` (boolean, the item's authoritative "each side" flag) and `target_rpe` (integer 1..10 or null, the effort ceiling). Stored versions 1 and 2 stay valid and read as `per_side = false`, `target_rpe = null`; the custom snapshot is unchanged (version 1 with `origin: "custom"`). **A decoder that refuses an unknown `snapshot_version` breaks: accept 1, 2 and 3.** No signature, error or replay change; pgTAP `T-034`, `T-179`, `T-286`. 1.4.0 (CW1a, RFC-0008 / D-052: new `start_custom_workout` (steps 1–12 below), the fourteenth `security definer` RPC, which runs a user-built custom workout from the items the device played; a custom session has `workout_release_id`, `enrollment_id` and `program_day_id` null and carries `custom_workout_id` and `custom_title`; its `session_exercises` rows have `workout_item_id` null and the custom snapshot (`origin: "custom"`, version 1 shape). `start_free_workout` step 3 now compares the release null-safely, so a custom session's id answers `IDEMPOTENCY_PAYLOAD_MISMATCH` (it was answered as a free session by the `<>` body, T-246). Every start response gains `custom_workout_id` and `custom_title` (null for programme and free sessions). Recovery notes: replay a stored document by `custom_title`. Additive for every existing caller; no signature change. 1.3.0 (SB3a, RFC-0005 / D-042: `start_workout` gains the consent gate after its replay step (new step 2a): when one of the four consents is not in force, for example after the health notice was withdrawn through `change_consent`, a new start answers `ONBOARDING_INCOMPLETE` with `missing: ["consents"]`; a replay of a session the server holds is still answered. `start_free_workout` step 4 is unchanged in text but now means "in force". A new raise of an existing code; no signature change. 1.2.2, SEC2, S19-F21: the substitution `reason` is the closed set `user_choice`, the only value the client sends; any other value is `SUBSTITUTION_INVALID` with `reason: malformed`; a replay of a stored session is unaffected. Same code, SQLSTATE, status and detail values; no client change. 1.2.1, FW3: `start_free_workout` step 6 now states that a replay of an id the server already holds is answered by step 3 before the entitlement check, as the deployed function and `start_workout` both behave; wording correction only, no behaviour change. 1.2.0, FB1, RFC-0004 / D-035: new `adjust_program_difficulty`, the eighth `security definer`
RPC; `start_workout` step 9 applies the enrolment's difficulty level effective at `p_started_at`; every new
snapshot is `snapshot_version` **2**, with the optional `adjustment` object; the replay order gains the
session-feedback upsert. Additive for the RPC surface, no signature change. **A decoder that refuses an
unknown `snapshot_version` breaks: accept 1 and 2** and treat a missing `adjustment` as level 0. RFC-0001's
later implementation (sequenced after FB1 by the coordinator) must bump the snapshot to 3 as a strict
superset and keep accepting 2. 1.1.0, FW1, RFC-0003 / D-036: new `start_free_workout` for a free workout outside a programme;
`start_workout` step 2 now refuses a free session's id with `IDEMPOTENCY_PAYLOAD_MISMATCH`; `complete_workout`
answers `"enrollment": null` for a free session; the recovery notes gain the read by `client_session_id`.
Additive for the RPC surface; the read-semantics change of nullable `enrollment_id`/`program_day_id` is
recorded in [Data access v1](data-access.v1.md) 1.1.0 under the pre-launch exception, RFC-0003 answer 6.
1.0.2, S14: every documented example and error case was executed on the development project.
Documents the 24-hour cap on `abandon_workout`, the retired-pinned-release rule on `start_workout`,
the decimal shape of `target_min`/`target_max`/`total_volume_kg`, and the `required_parameters`
detail of `INVALID_ARGUMENT`. Additive; no signature change. 1.0.1 (S11) corrected two fixture ids
and cross-referenced the prescription enum values)
Owner: data/backend owner
Schema: [Data model](../../docs/architecture/DATA_MODEL.md). Errors: [Error codes v1](error-codes.v1.md). Recovery policy: ADR-0004.
Enum values the responses carry, including `prescription.block.kind` and `prescription.item.target_kind`,
are listed in [Data access v1](data-access.v1.md#client-visible-enum-values).

## Common rules

- Transport, security and error conventions are the same as the [enrollment RPCs](rpc-program-enrollment.v1.md).
- All instants are ISO 8601 UTC. Server windows: `started_at` within `[now() - 14 days, now() + 5 minutes]`; `finished_at` and `performed_at` within `[started_at - 5 minutes, now() + 5 minutes]`; a session lasts at most 24 hours. The 24-hour cap is enforced on **both** `complete_workout` and `abandon_workout` as `SESSION_DURATION_INVALID` (`field: finished_at`); `finished_at = started_at + 24 hours` exactly is accepted. A session that was started up to 14 days ago and never finished can therefore be closed only with a `finished_at` inside its own 24-hour window, never with "now" (S14, proven on the development project).
- Client replay order after reconnect: `start_workout`, then `record_set_logs` batches, then `complete_workout` or `abandon_workout`, then (1.2.0) the `session_feedback` upsert ([Data access v1](data-access.v1.md) 1.2.0) when the stored document holds a `pendingFeedback`. Each call is safe to repeat with the same parameters. Feedback never blocks or delays the completion sync; `FEEDBACK_INVALID` drops the answer and is never retried.
- Number shapes, as PostgREST actually returns them (S14): `prescription.item.target_min` and `target_max` are `numeric(8,2)` and arrive as decimals such as `30.00` (reps, seconds or metres according to `target_kind`); `totals.total_volume_kg` is a decimal such as `240.00`; `total_reps`, `total_duration_seconds` and the set counts are integers. Decode every number as a `num`, never as an `int`, and never assume a value without a fractional part.
- `INVALID_ARGUMENT` is raised before any lookup when a required parameter is null. `details.field` names the parameter for the single-parameter functions and is the literal `required_parameters` for `start_workout`, `complete_workout` and `abandon_workout`, which check their required parameters together.

## `start_workout`

```sql
public.start_workout(
  p_client_session_id uuid,
  p_enrollment_id uuid,
  p_program_day_id uuid,
  p_started_at timestamptz,
  p_substitutions jsonb default '[]'::jsonb) returns jsonb
```

| Parameter | Rules |
|---|---|
| `p_client_session_id` | client UUID v4; idempotency key |
| `p_enrollment_id` | the caller's `active` enrollment |
| `p_program_day_id` | a day of that enrollment's pinned program release |
| `p_started_at` | when the user started, inside the start window |
| `p_substitutions` | array of at most 50 `{"workout_item_id": uuid, "exercise_id": uuid, "reason": "user_choice"}`; `reason` defaults to `user_choice` and is the closed set `user_choice` (1.2.2) |

Ordered behaviour:

1. `AUTH_REQUIRED` when the user is null.
2. Existing `(user_id, p_client_session_id)`: return the existing session and snapshot with `created = false`, whatever its status; a different enrollment or day: `IDEMPOTENCY_PAYLOAD_MISMATCH`. Since 1.1.0 the comparison is null-safe, so a free session's id (null enrollment and day) replayed here is also `IDEMPOTENCY_PAYLOAD_MISMATCH`; before it answered `created = false` and handed the free session back (T-163).
2a. (1.3.0) One of the four required consents is not in force (none accepted of the current version, or the latest change of the grant is `withdrawn`, [rpc-account.v1.md](rpc-account.v1.md) `change_consent`): `ONBOARDING_INCOMPLETE` with `details.missing = ["consents"]`.
3. Enrollment missing or not owned: `ENROLLMENT_NOT_FOUND`; not `active`: `ENROLLMENT_NOT_ACTIVE`.
4. Day not in the enrollment's program release: `PROGRAM_DAY_NOT_FOUND`.
4a. (1.6.0, RFC-0010 §E) Sequential unlock: the days of the release are ordered by `(week_number, day_number)`; the **frontier** is the first day without a `completed` session in this enrollment (a completed resumption counts; a `partial` session does not). A day after the frontier answers `PROGRAM_DAY_LOCKED` (`PT409`) with `program_day_id` (the requested day) and `next_program_day_id` (the frontier); not retryable. Every done day stays startable (repeatable) and the frontier itself is startable; calendar dates and `started_on` gate nothing, so two days can be done on one calendar day. Step 2 answers a replay first, so a session the server already holds is returned even for a day that is now locked.
5. Access re-check on the enrollment's **pinned** program release. The release may be `published` or `retired`: an enrollment pins its release (ADR-0003) and a release retired after enrollment keeps serving it, which is what "retired releases remain readable so an existing enrollment keeps resolving" in [Data access v1](data-access.v1.md) promises (S14; before 1.0.2 a retired pinned release answered `RELEASE_NOT_AVAILABLE` and stranded the enrollment). `RELEASE_NOT_AVAILABLE` remains for the defensive case of a release in another status. The entitlement requirement is re-checked on every start: a grant revoked or expired since enrollment answers `ENTITLEMENT_REQUIRED`.
6. Another `active` session for the user: `SESSION_ACTIVE_EXISTS` with `session_id` and `client_session_id` in details (also on a concurrent race).
7. `p_started_at` outside the window: `TIMESTAMP_OUT_OF_RANGE`.
8. More than 50 substitutions: `PAYLOAD_TOO_LARGE`. Each substitution must name an item of the day's workout release and an `exercise_id` listed in that item's `exercise_alternatives` with a `published` release; otherwise `SUBSTITUTION_INVALID` with the offending `index`. A missing or blank `reason` is `user_choice`; any other value (free text, another case, more than the set) is `SUBSTITUTION_INVALID` with `reason: malformed` at its index (1.2.2, S19-F21). Step 2 answers a replay of an id the server holds first, so a session stored before 1.2.2 replays unchanged.
9. Insert the session (`status = 'active'`, `workout_release_id` copied from the day) and one `session_exercises` row per workout item ordered by block then item, with the effective exercise release and the prescription snapshot (version 2 since 1.2.0, see [Prescription snapshot](#prescription-snapshot)). The targets are scaled by the enrolment's difficulty level **effective at `p_started_at`**: the `program_enrollment_adjustments` row with the highest `sequence_number` whose `created_at <= p_started_at`; none, or level 0, means the published targets. A level changed after an offline start therefore never rewrites that workout, and an idempotent replay (step 2) never re-scales. The level is applied only while its row's rule version is usable (approved, or the development environment); otherwise the snapshot is level 0 (FB1-D05).
10. Return `created = true`.

Response:

```json
{
  "session_id": "e4d3c2b1-0000-4000-8000-000000000011",
  "client_session_id": "7d6c5b4a-0000-4000-8000-000000000012",
  "enrollment_id": "b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d",
  "program_day_id": "d1000000-0000-4000-8000-000000000001",
  "workout_release_id": "b1000000-0000-4000-8000-000000000001",
  "status": "active",
  "started_at": "2026-09-02T18:40:00Z",
  "created": true,
  "exercises": [
    {
      "session_exercise_id": "f1000000-0000-4000-8000-000000000021",
      "sort_order": 1,
      "workout_item_id": "c1000000-0000-4000-8000-000000000031",
      "prescribed_exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01",
      "exercise_release_id": "5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a01",
      "substitution_reason": null,
      "prescription": {
        "snapshot_version": 3,
        "block": {"sort_order": 1, "kind": "warmup", "rounds": 1, "rest_between_rounds_seconds": 0},
        "item": {"sort_order": 1, "target_kind": "duration", "target_min": 60, "target_max": null, "sets": 1, "rest_seconds": 0, "tempo": null, "per_side": false, "target_rpe": null}
      }
    }
  ]
}
```

Errors: `AUTH_REQUIRED`, `IDEMPOTENCY_PAYLOAD_MISMATCH`, `ENROLLMENT_NOT_FOUND`, `ENROLLMENT_NOT_ACTIVE`, `PROGRAM_DAY_NOT_FOUND`, `PROGRAM_DAY_LOCKED` (1.6.0), `RELEASE_NOT_AVAILABLE`, `ENTITLEMENT_REQUIRED`, `SESSION_ACTIVE_EXISTS`, `TIMESTAMP_OUT_OF_RANGE`, `PAYLOAD_TOO_LARGE`, `SUBSTITUTION_INVALID`.

## `start_free_workout`

Since 1.1.0 (FW1, RFC-0003). Starts a listed workout with no enrollment. The session has `enrollment_id`
and `program_day_id` null; it counts in history, totals, the weekly goal and the streak, never in
programme progress ([Metrics v1](metrics.v1.md) 1.1.0). Guests are `authenticated` and may call it (ADR-0008).

```sql
public.start_free_workout(
  p_client_session_id uuid,
  p_workout_release_id uuid,
  p_started_at timestamptz,
  p_substitutions jsonb default '[]'::jsonb) returns jsonb
```

| Parameter | Rules |
|---|---|
| `p_client_session_id` | client UUID v4; the same idempotency key space as `start_workout` |
| `p_workout_release_id` | the **release** the client previewed (not the stable workout id), so the device and the server snapshot the same items |
| `p_started_at` | when the user started, inside the start window |
| `p_substitutions` | as for `start_workout`, against the items of `p_workout_release_id` |

Ordered behaviour:

1. `AUTH_REQUIRED` when the user is null.
2. `INVALID_ARGUMENT` (`field: required_parameters`) when any of the three required parameters is null.
3. Existing `(user_id, p_client_session_id)`: a programme session, or a different `workout_release_id`: `IDEMPOTENCY_PAYLOAD_MISMATCH`; otherwise return it with `created = false`, whatever its status. Since 1.4.0 the release is compared with `is distinct from`, so a **custom** session (release null) is a different release and answers `IDEMPOTENCY_PAYLOAD_MISMATCH` (T-246); the same applies on the unique-violation race.
4. The caller lacks one of the four current required consents **in force** (1.3.0: a withdrawn health notice counts as missing): `ONBOARDING_INCOMPLETE` with `details.missing = ["consents"]`. Goal, level and training days are **not** required (RFC-0003 answer 5).
5. Availability, otherwise `RELEASE_NOT_AVAILABLE` with `workout_release_id` and `reason`:
   - `not_found`: no such release;
   - `not_published`: the release is a draft, or it is `retired` and `p_started_at` is not before its `retired_at`;
   - `not_listed`: its workout has no `free_workout_listings` row, or the row's `unlisted_at` is not later than `p_started_at`.
   The two "started before" instants let an offline start that was valid when it happened land after a retirement or an unlisting (at most 14 days later); a new start is refused.
6. The listing names an entitlement, the caller has no effective grant of it and the free-access window is closed: `ENTITLEMENT_REQUIRED` with `workout_id` and `entitlement_key`. Judged at `now()` for every start the server has not recorded yet, including an offline start that reaches it late (RFC-0003 answer 9), exactly like `start_workout`. An id the server already holds is answered by step 3 before this step, so a grant that lapses after an accepted start never refuses its replay, and that session's `record_set_logs` and `complete_workout` still land (1.2.1, measured by FW3 on development; `start_workout` has the same order).
7. Another `active` session of either kind: `SESSION_ACTIVE_EXISTS` with `session_id` and `client_session_id` (also on a concurrent race).
8. `p_started_at` outside the window: `TIMESTAMP_OUT_OF_RANGE`.
9. Substitutions: the same rules and errors as `start_workout` step 8 (`PAYLOAD_TOO_LARGE`, `SUBSTITUTION_INVALID` with `index`).
10. Insert the session and its `session_exercises` snapshot. Both start RPCs use one server helper, so a free start and a programme start of the same release at level 0 produce identical rows (T-162). A free session has no enrolment and therefore no difficulty level: it is always snapshotted at level 0, with no `adjustment` key (1.2.0, FB1-D02, T-179).
11. Return the `start_workout` response shape with `"enrollment_id": null` and `"program_day_id": null`, and `created = true`.

Errors: `AUTH_REQUIRED`, `INVALID_ARGUMENT`, `IDEMPOTENCY_PAYLOAD_MISMATCH`, `ONBOARDING_INCOMPLETE`, `RELEASE_NOT_AVAILABLE`, `ENTITLEMENT_REQUIRED`, `SESSION_ACTIVE_EXISTS`, `TIMESTAMP_OUT_OF_RANGE`, `PAYLOAD_TOO_LARGE`, `SUBSTITUTION_INVALID`.

`record_set_logs`, `complete_workout` and `abandon_workout` resolve a free session by `(user_id, client_session_id)` exactly like a programme session. `leave_program` ignores a free session, so a programme can be left while a free workout is active (T-166).

## `start_custom_workout`

Since 1.4.0 (CW1a, RFC-0008 §C.4). Runs a user-built custom workout ([Custom workout RPC v1](rpc-custom-workout.v1.md)).
The server snapshots **the items the device played**, not the stored definition, so a definition edited or deleted
on another phone while this one ran offline can neither change nor refuse the run. Counted like a free workout
(history, totals, weekly goal, current and best streak), never in programme progress ([Metrics v1](metrics.v1.md)
1.2.1). Guests may call it. No entitlement (D-044; RFC-0008 Q-9).

```sql
public.start_custom_workout(
  p_client_session_id uuid,
  p_custom_workout_id uuid,
  p_title text,
  p_rest_seconds smallint,
  p_items jsonb,            -- [{"exercise_release_id": uuid, "target_kind": "reps"|"duration", "target_value": int}, ...]
  p_started_at timestamptz) returns jsonb
```

| Parameter | Rules |
|---|---|
| `p_client_session_id` | client UUID v4; the same idempotency key space as the other start RPCs |
| `p_custom_workout_id` | the definition the run came from; kept only when it is the caller's existing row (step 10) |
| `p_title` | the definition's name at start: 1–50 characters after trimming, no control characters; stored trimmed as `custom_title` |
| `p_rest_seconds` | 0–180; becomes every row's `item.rest_seconds` |
| `p_items` | 1–30 items in play order; each the **published release** of a library exercise the device resolved from its cached library read, with `reps` 1–100 or `duration` 5–600 |
| `p_started_at` | when the user started, inside the start window |

Ordered behaviour:

1. `AUTH_REQUIRED` when the user is null.
2. `INVALID_ARGUMENT` (`field: required_parameters`) when any parameter is null.
3. Existing `(user_id, p_client_session_id)`: not a custom session (`custom_title` null), or its ordered
   `(exercise_release_id, target_kind, target)` list differs from `p_items` → `IDEMPOTENCY_PAYLOAD_MISMATCH`
   (`existing_id`); otherwise return it with `created = false`, whatever its status. `p_custom_workout_id`, the
   title and the rest are **not** compared (the definition may have been deleted since the first arrival, which
   stored null).
4. One of the four consents not in force → `ONBOARDING_INCOMPLETE` (`missing: ["consents"]`). No full onboarding.
5. Payload: `p_items` not an array or empty → `INVALID_ARGUMENT` (`field: p_items`); more than 30 →
   `PAYLOAD_TOO_LARGE` (`limit: 30`, `received`); title → `INVALID_ARGUMENT` (`field: p_title`); rest →
   `INVALID_ARGUMENT` (`field: p_rest_seconds`); an item's id, kind or target → `INVALID_ARGUMENT`
   (`field: p_items`, `index`).
6. Availability per item → `CUSTOM_EXERCISE_UNAVAILABLE` (`PT422`, `index`, `exercise_release_id`, `reason`):
   - `not_found`: no such release;
   - `not_published`: neither `published` nor `retired` with `p_started_at < retired_at`;
   - `not_in_library`: its exercise has no `custom_library_entries` row, or the row's `unlisted_at` is not later
     than `p_started_at`.
   The "started before" instants keep an offline run that was valid when it started landing after a retirement or
   an unlisting (at most 14 days later), as `start_free_workout` step 5 does.
7. No entitlement check.
8. Another `active` session of any kind → `SESSION_ACTIVE_EXISTS` (also on the unique-index race).
9. `p_started_at` outside `[now() - 14 days, now() + 5 minutes]` → `TIMESTAMP_OUT_OF_RANGE`.
10. `p_custom_workout_id` is stored only if it is the caller's existing definition; otherwise (deleted, or another
    user's id) the session stores `custom_workout_id: null`. Never an error, never a leak.
11. Insert the session (`active`; enrolment, day and release null; `custom_workout_id`; `custom_title`) and one
    `session_exercises` row per item in payload order: `sort_order` = index + 1, `workout_item_id` null,
    `prescribed_exercise_release_id` = `exercise_release_id` = the item's release, `substitution_reason` null, and
    the custom snapshot (see "Prescription snapshot").
12. Return the `start_free_workout` shape with `workout_release_id`, `enrollment_id` and `program_day_id` null,
    `custom_workout_id` and `custom_title` set, and `created = true`.

Errors: `AUTH_REQUIRED`, `INVALID_ARGUMENT`, `IDEMPOTENCY_PAYLOAD_MISMATCH`, `ONBOARDING_INCOMPLETE`,
`PAYLOAD_TOO_LARGE`, `CUSTOM_EXERCISE_UNAVAILABLE`, `SESSION_ACTIVE_EXISTS`, `TIMESTAMP_OUT_OF_RANGE`.

`record_set_logs`, `complete_workout` and `abandon_workout` are unchanged: they resolve a custom session by
`(user_id, client_session_id)` and its sets by `session_exercise_id`; `complete_workout` answers
`"enrollment": null`. `start_workout` already refuses a custom id (its enrolment/day comparison is null-safe).
A zero-set run is recorded `abandoned` by the client (D-033), whatever started it.

Example (development, executed by CW1a; ids shortened):

```json
{"session_id": "…", "client_session_id": "…", "enrollment_id": null, "program_day_id": null,
 "workout_release_id": null, "custom_workout_id": "466da4ad-…", "custom_title": "تمريني الصباحي",
 "status": "active", "started_at": "2026-10-29T11:18:55.616+00:00", "created": true,
 "exercises": [{"session_exercise_id": "…", "sort_order": 1, "workout_item_id": null,
   "prescribed_exercise_release_id": "61000000-…-0004", "exercise_release_id": "61000000-…-0004",
   "substitution_reason": null,
   "prescription": {"snapshot_version": 1, "origin": "custom",
     "block": {"sort_order": 1, "kind": "straight", "rounds": 1, "rest_between_rounds_seconds": 0},
     "item": {"sort_order": 1, "target_kind": "duration", "target_min": 20, "target_max": null, "sets": 1,
              "rest_seconds": 20, "tempo": null}}}, …]}
```

## `adjust_program_difficulty`

Since 1.2.0 (FB1, RFC-0004 §C.3). Sets the caller's difficulty level for one active enrolment. The level is
absolute, relative to the published prescription, in `[-2, 2]`: −2 much easier, −1 a little easier, 0 as
designed, +1 a little harder, +2 much harder. Each call appends one row to `program_enrollment_adjustments`;
nothing is ever deleted. Free for every tier, guests included (RFC-0004 Q-3). Network only: the client does
not queue it offline (§C.3).

```sql
public.adjust_program_difficulty(
  p_client_adjustment_id uuid,
  p_enrollment_id uuid,
  p_level smallint,
  p_source public.adjustment_source default 'user_choice') returns jsonb
```

| Parameter | Rules |
|---|---|
| `p_client_adjustment_id` | client UUID v4; idempotency key per user |
| `p_enrollment_id` | the caller's `active` enrollment |
| `p_level` | the new absolute level, `-2`..`2`; send a JSON integer |
| `p_source` | `user_choice` (default), `undo` or `suggestion` (the §D.4 card); recorded only |

Ordered behaviour:

1. `AUTH_REQUIRED` when the user is null; `INVALID_ARGUMENT` (`field: required_parameters`) when any parameter is null.
2. Existing `(user_id, p_client_adjustment_id)`: same enrolment and level: return the stored row with `created = false`; otherwise `IDEMPOTENCY_PAYLOAD_MISMATCH` with `existing_id`.
3. Enrollment missing or not owned: `ENROLLMENT_NOT_FOUND`; not `active`: `ENROLLMENT_NOT_ACTIVE` with `status`. The enrolment row is locked here, so concurrent calls from two devices serialise (FB1-D07).
4. `p_level` outside `[-2, 2]`: `ADJUSTMENT_INVALID` with `rule = out_of_range`; equal to the current level (the highest `sequence_number`, none = 0): `rule = no_change`.
5. No usable rule version (approved by the coach, or the development environment): `ADJUSTMENT_UNAVAILABLE` with `precondition = rule_approved`. Fails closed; the client hides the entry.
6. Already 10 rows on this enrolment in the last 24 hours: `ADJUSTMENT_INVALID` with `rule = rate_limit`.
7. Insert the row with `previous_level` = the current level, `sequence_number` = the current one + 1 and the newest usable `rule_version`; return it with `created = true`.

**Undo** (the last change only, Q-9): call again with `p_level` = the undone row's `previous_level`, a new client id and `p_source = 'undo'`. **Back to the original plan**: `p_level = 0`.

Response:

```json
{
  "adjustment_id": "a5000000-0000-4000-8000-000000000071",
  "client_adjustment_id": "a4000000-0000-4000-8000-000000000070",
  "enrollment_id": "b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d",
  "sequence_number": 1,
  "level": 1,
  "previous_level": 0,
  "source": "user_choice",
  "rule_version": 1,
  "created_at": "2026-10-21T20:45:00.123456+00:00",
  "created": true
}
```

The new level applies from the next `start_workout` whose `p_started_at` is at or after `created_at`; a
workout in progress keeps its snapshot ("applies from your next workout"). The current level and the history
are read from `program_enrollment_adjustments` ([Data access v1](data-access.v1.md) 1.2.0).

Errors: `AUTH_REQUIRED`, `INVALID_ARGUMENT`, `IDEMPOTENCY_PAYLOAD_MISMATCH`, `ENROLLMENT_NOT_FOUND`, `ENROLLMENT_NOT_ACTIVE`, `ADJUSTMENT_INVALID`, `ADJUSTMENT_UNAVAILABLE`.

## Prescription snapshot

`session_exercises.prescription`, returned in `exercises[].prescription` by both start RPCs and by the history
reads. Version 1 (S04-D07) had `snapshot_version`, `block` and `item`. **Version 2** (1.2.0, FB1) adds one
optional top-level key, `adjustment`; `item` always carries the **effective** targets, so a reader that ignores
`adjustment` still shows the right numbers. Sessions started before FB1 keep version 1. **Version 3** (1.5.0,
CNT3a, RFC-0001 §D) adds two keys to `item`: `per_side` (true = the target is done on each side; the player
announces "switch sides" and counts both) and `target_rpe` (the effort ceiling on a 1–10 scale, null = none; the
client may show it as "≈ 10 − RPE reps in reserve"). Both come from the published workout item; a substitution
keeps the prescription's values. Sessions started before CNT3a keep version 1 or 2, which read as `per_side`
false and `target_rpe` null. Every rule below applies unchanged to version 3.

- Level 0 (no adjustment, a free workout, or an unusable rule): no `adjustment` key; the row equals version 1
  apart from `snapshot_version: 2` (since 1.5.0: `3`, plus `item.per_side` and `item.target_rpe`).
- Level not 0: every row carries `adjustment`:
  - scaled rows (`straight`/`circuit` blocks, `reps`/`duration` targets): `level`, `rule_version`,
    `adjustment_id`, `applied: true`, `base_target_min` and `base_target_max` (the published values);
  - exempt rows: `level`, `rule_version`, `adjustment_id`, `applied: false` and `exempt`, which is `warmup`,
    `cooldown` or `kind` (a `distance` target). `exercise` is reserved for rule version 2.
- `sets`, `rounds`, `rest_seconds`, `rest_between_rounds_seconds`, `tempo` and the exercise never change.
- The scaling rule and its shared test vectors: [prescription-adjustment-vectors.v1.json](prescription-adjustment-vectors.v1.json)
  (owned by the backend, consumed by pgTAP `T-180` and by the frontend tests). The client predicts an offline
  start's snapshot with the same rule at the level it last read; the server snapshot wins on reply (ADR-0004).

```json
{
  "snapshot_version": 3,
  "block": {"sort_order": 2, "kind": "straight", "rounds": 1, "rest_between_rounds_seconds": 0},
  "item": {"sort_order": 1, "target_kind": "reps", "target_min": 12.00, "target_max": 14.00, "sets": 3, "rest_seconds": 45, "tempo": null, "per_side": false, "target_rpe": null},
  "adjustment": {"level": 1, "rule_version": 1, "adjustment_id": "a5000000-0000-4000-8000-000000000071", "applied": true, "base_target_min": 10.00, "base_target_max": 12.00}
}
```

### The custom snapshot (1.4.0)

A custom row (`start_custom_workout`) keeps the **version 1** shape with one extra key, `"origin": "custom"`
(RFC-0008 Q-13; RFC-0001 keeps version 3 for itself): one `straight` block (`sort_order` 1, `rounds` 1, no rest
between rounds), `item.sort_order` = the row's `sort_order`, `target_min` = the target as an integer,
`target_max` null, `sets` 1, `rest_seconds` = `p_rest_seconds`, `tempo` null, and no `adjustment`. A
`session_exercises` row has `workout_item_id` null **exactly when** `origin` is `custom`
(`session_exercises_origin_ck`). Decoders must accept versions 1, 2 and 3 (1.5.0) and ignore unknown keys (CW1b tests that
`origin` is tolerated). The shared vectors are [custom-snapshot-vectors.v1.json](custom-snapshot-vectors.v1.json)
(pgTAP `T-245` and the client's `WorkoutPlan.fromCustom` test).

## `record_set_logs`

```sql
public.record_set_logs(p_client_session_id uuid, p_sets jsonb) returns jsonb
```

`p_sets` is an array of 1 to 200 objects:

| Key | Rules |
|---|---|
| `client_set_id` | client UUID v4; idempotency key per session |
| `session_exercise_id` | a `session_exercises` row of this session |
| `round_number` | integer 1-50; default 1 |
| `set_number` | integer 1-99 |
| `completion_state` | `completed` or `skipped` |
| `reps` | null or integer 0-1000 |
| `duration_seconds` | null or integer 0-86400 |
| `distance_metres` | null or number 0-100000 |
| `load_kg` | null or number 0-1000 |
| `rpe` | null or 1.0-10.0 in 0.5 steps |
| `performed_at` | ISO 8601 instant inside the set window |

Ordered behaviour:

1. `AUTH_REQUIRED` when the user is null.
2. Session by `(user_id, p_client_session_id)`; missing: `SESSION_NOT_FOUND`.
3. Empty or more than 200 items: `PAYLOAD_TOO_LARGE`; any item failing the rules above, or naming an exercise outside the session, or a `completed` set with no value: `SET_LOG_INVALID` with `index` and `field` in details.
4. Per item, on `(session_id, client_set_id)`: existing and identical: `unchanged`; existing and different while the session is `active`: `updated`; missing while `active`: `created`; anything else when the session is not `active`: `SESSION_NOT_ACTIVE`.
5. A different `client_set_id` already holds `(session_exercise_id, round_number, set_number)`: `SET_SLOT_CONFLICT` with `index` and `existing_client_set_id`.
6. The whole batch commits or nothing does.

Response:

```json
{
  "session_id": "e4d3c2b1-0000-4000-8000-000000000011",
  "results": [
    {"client_set_id": "8a000000-0000-4000-8000-000000000041", "set_log_id": "9b000000-0000-4000-8000-000000000051", "outcome": "created"},
    {"client_set_id": "8a000000-0000-4000-8000-000000000042", "set_log_id": "9b000000-0000-4000-8000-000000000052", "outcome": "unchanged"}
  ]
}
```

Errors: `AUTH_REQUIRED`, `SESSION_NOT_FOUND`, `PAYLOAD_TOO_LARGE`, `SET_LOG_INVALID`, `SESSION_NOT_ACTIVE`, `SET_SLOT_CONFLICT`, `TIMESTAMP_OUT_OF_RANGE`.

## `complete_workout`

```sql
public.complete_workout(p_client_session_id uuid, p_finished_at timestamptz, p_active_duration_seconds integer) returns jsonb
```

Ordered behaviour:

1. `AUTH_REQUIRED` when the user is null.
2. Session by `(user_id, p_client_session_id)`; missing: `SESSION_NOT_FOUND`.
3. Already `completed`: return the stored values with `already_completed = true`.
4. `abandoned` or (1.6.0) `partial`: `SESSION_NOT_ACTIVE` with the stored `status`.
5. `p_finished_at` before `started_at` or beyond `now() + 5 minutes`: `TIMESTAMP_OUT_OF_RANGE`; elapsed above 24 hours, or `p_active_duration_seconds` outside 0-86400 or above elapsed plus 60 seconds: `SESSION_DURATION_INVALID`.
5a. (1.6.0, D-057) The session has no `completed` set log (none at all, or skipped sets only): `SESSION_EMPTY` (`PT409`, `session_id`), and the session stays `active`. End it with `abandon_workout`, which answers `abandoned` (D-033's zero-set rule, now on the server for both endings).
6. Set `status = 'completed'`, `finished_at`, `active_duration_seconds`, and `finished_local_date` = `p_finished_at` in the profile timezone.
7. If every program day of the enrollment's release now has at least one completed session in this enrollment, set the enrollment `completed` with `completed_at = now()`. A free session has no enrollment: this step is skipped and the response carries `"enrollment": null` (1.1.0; before it would have been an object of nulls).
8. Return totals computed from `completed` set logs.

Response:

```json
{
  "session_id": "e4d3c2b1-0000-4000-8000-000000000011",
  "client_session_id": "7d6c5b4a-0000-4000-8000-000000000012",
  "status": "completed",
  "started_at": "2026-09-02T18:40:00Z",
  "finished_at": "2026-09-02T19:12:30Z",
  "finished_local_date": "2026-09-02",
  "active_duration_seconds": 1710,
  "already_completed": false,
  "totals": {"completed_sets": 9, "skipped_sets": 1, "total_reps": 96, "total_volume_kg": 0, "total_duration_seconds": 60},
  "enrollment": {"enrollment_id": "b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d", "status": "active", "completed_at": null}
}
```

`total_volume_kg` is the sum of `load_kg * reps` over completed sets with both values; `total_duration_seconds` sums `duration_seconds`.

Errors: `AUTH_REQUIRED`, `SESSION_NOT_FOUND`, `SESSION_NOT_ACTIVE`, `SESSION_EMPTY` (1.6.0), `TIMESTAMP_OUT_OF_RANGE`, `SESSION_DURATION_INVALID`.

## `abandon_workout`

```sql
public.abandon_workout(
  p_client_session_id uuid,
  p_finished_at timestamptz,
  p_active_duration_seconds integer default null) returns jsonb
```

1.6.0 (RFC-0010 §C.3): the two-argument form was dropped and this three-argument form created in one migration, so
PostgREST sees one function; a two-argument call resolves to it through the default. The client keeps one quit path
and the server decides the verdict.

Ordered behaviour:

1. `AUTH_REQUIRED` when the user is null; `INVALID_ARGUMENT` (`field: required_parameters`) when `p_client_session_id` or `p_finished_at` is null.
2. Session by `(user_id, p_client_session_id)`; missing (or another user's): `SESSION_NOT_FOUND`.
3. Already `abandoned` or `partial`: return the stored row with `already_abandoned = true`, whatever the retry sends.
4. `completed`: `SESSION_NOT_ACTIVE`.
5. `p_finished_at` before `started_at` or beyond `now() + 5 minutes`: `TIMESTAMP_OUT_OF_RANGE`; beyond `started_at + 24 hours`: `SESSION_DURATION_INVALID` with `field = finished_at` (S14: the cap was always enforced, 1.0.1 did not list it here).
6. Decide (RFC-0010 §C.1, Q-2): when the session holds at least one `completed` set log it becomes **`partial`**, otherwise **`abandoned`** (skipped sets alone do not count; a recorded deviation from the reference against streak gaming).
7. `partial`: `p_active_duration_seconds` outside 0–86 400 or above elapsed plus 60 seconds is `SESSION_DURATION_INVALID` (`field: active_duration_seconds`), exactly as `complete_workout`; a **null** value (a client older than PRG1; **deprecated**) stores `least(floor(elapsed seconds), 86400)`, which over-counts pauses. `finished_local_date` is `p_finished_at` in the profile timezone (default `Asia/Riyadh`), the completion's day rule. The enrolment never completes from a partial session.
8. `abandoned`: `finished_at` only; `finished_local_date` and `active_duration_seconds` stay null and `p_active_duration_seconds` is ignored. Set logs are kept for history in both cases. A later `record_set_logs` replay of an identical item answers `unchanged`; a new or changed item answers `SESSION_NOT_ACTIVE`.
9. Return the verdict with `progress` (the same rule as `resume_workout`): `total` is the number of snapshot rows; `done` counts the leading exercises in `sort_order` that hold at least one set log (completed or skipped), starting after a resumption's offset; the first exercise with no log is the one the user was on and restarts; `percent = round(100 × done ÷ total)`, 0–100, 0 when `total` is 0.

Response (partial):

```json
{
  "session_id": "e4d3c2b1-0000-4000-8000-000000000011",
  "status": "partial",
  "finished_at": "2026-09-02T18:52:00Z",
  "finished_local_date": "2026-09-02",
  "active_duration_seconds": 540,
  "already_abandoned": false,
  "progress": {"done": 2, "total": 5, "percent": 40}
}
```

An `abandoned` answer has `"finished_local_date": null` and `"active_duration_seconds": null`. The client shows the
verdict ("Saved as 40 % done" or "Not saved") and may choose the copy from its own completed-set check before the call
returns (PRG1).

Errors: `AUTH_REQUIRED`, `INVALID_ARGUMENT`, `SESSION_NOT_FOUND`, `SESSION_NOT_ACTIVE`, `TIMESTAMP_OUT_OF_RANGE`, `SESSION_DURATION_INVALID`.

## `resume_workout`

1.6.0, RFC-0010 §C.4 (D-057 Q-5). Continue x % from History: a new active session linked to one of the caller's
`partial` sessions, starting at its next exercise.

```sql
public.resume_workout(
  p_client_session_id uuid,
  p_source_client_session_id uuid,
  p_started_at timestamptz) returns jsonb
```

Ordered behaviour:

1. `AUTH_REQUIRED` when the user is null; `INVALID_ARGUMENT` (`field: required_parameters`) for a null argument.
2. Replay: a session with `p_client_session_id` exists → it is returned with `created = false` when it resumes the source named by `p_source_client_session_id`; otherwise (another source, or an ordinary session's id) `IDEMPOTENCY_PAYLOAD_MISMATCH`.
3. One of the four consents not in force: `ONBOARDING_INCOMPLETE` (`missing: ["consents"]`), as every start.
4. The source: the caller's session with `p_source_client_session_id`; missing or another user's: `SESSION_NOT_FOUND`. `SESSION_NOT_RESUMABLE` (`PT409`, `session_id`, `reason`): `not_partial` (active, completed or abandoned), `already_resumed` (one resumption per partial session), `enrollment_not_active` (a programme session whose enrolment was left or completed), `release_unavailable` (the workout release is neither `published` nor `retired`).
5. The entitlement re-check of the source's start RPC (the programme release's, or the free listing's; none for a custom session; free access under D-044 passes).
6. Another `active` session: `SESSION_ACTIVE_EXISTS`; `p_started_at` outside the start window: `TIMESTAMP_OUT_OF_RANGE`.
7. Insert the session with the source's `enrollment_id`, `program_day_id`, `workout_release_id`, `custom_workout_id` and `custom_title`, `resumes_session_id` = the source and `resume_from_sort_order` = the source's `done + 1`, capped at the last position (BEP2-D04: a partial that logged every exercise resumes at its last one).
8. Copy every `session_exercises` row of the source (new ids, same `sort_order`, `workout_item_id`, releases, `substitution_reason` and `prescription`): the resumption plays exactly what the source played, even after a custom definition was edited or deleted or the programme level changed. No set log is copied; each session's totals are its own. The sequential lock is not re-checked (the frontier only moves forward).
9. Return the start response of `start_workout` plus `resume`.

```json
{
  "session_id": "e4d3c2b1-0000-4000-8000-000000000099",
  "client_session_id": "7d6c5b4a-0000-4000-8000-000000000098",
  "status": "active",
  "created": true,
  "exercises": ["... the copied snapshot, as start_workout ..."],
  "resume": {"source_session_id": "e4d3c2b1-0000-4000-8000-000000000011", "next_sort_order": 3, "done": 2, "total": 5, "percent": 40}
}
```

A resumption is an ordinary session from then on: `record_set_logs`, then `complete_workout` (a completed resumption
satisfies the programme day, moves the frontier and can complete the enrolment) or `abandon_workout` (it becomes
`partial` or `abandoned` on its own and a partial resumption can be resumed again, one child per link). Its `progress`
counts the source's exercises before `resume_from_sort_order` as done. The player opens it at `next_sort_order` with the
earlier exercises shown as done (PRG1).

Errors: `AUTH_REQUIRED`, `INVALID_ARGUMENT`, `IDEMPOTENCY_PAYLOAD_MISMATCH`, `ONBOARDING_INCOMPLETE`, `SESSION_NOT_FOUND`, `SESSION_NOT_RESUMABLE`, `ENTITLEMENT_REQUIRED`, `SESSION_ACTIVE_EXISTS`, `TIMESTAMP_OUT_OF_RANGE`.

## Client recovery notes

- Persist the session, sets and the pending completion locally before every call; the UI shows `sync pending` until the server response arrives (ADR-0004).
- Treat `unchanged` as success. On `SESSION_NOT_ACTIVE` during a completion replay, fetch the session: if the server shows `completed`, the local state converges without a second completion.
- On `SESSION_ACTIVE_EXISTS`, offer to resume the named session or abandon it; never start a duplicate with a new client id. The named session may be of either kind (programme or free).
- To converge after `SESSION_NOT_ACTIVE` or `SESSION_ACTIVE_EXISTS`, read the session back by its client id: `workout_sessions?client_session_id=eq.<uuid>` ([Data access v1](data-access.v1.md) 1.1.0). It serves both kinds; the enrollment-scoped read cannot find a free session.
- Replay a stored document through the RPC that started it: `resume_workout` when it carries a resume source (1.6.0), else `start_custom_workout` when it carries `custom_title` (1.4.0, with the exact start payload it stored), else `start_free_workout` when its enrollment is null, else `start_workout`. Each refuses the others' ids with `IDEMPOTENCY_PAYLOAD_MISMATCH`.
- `CUSTOM_EXERCISE_UNAVAILABLE` from `start_custom_workout` during a replay is final, like `RELEASE_NOT_AVAILABLE`: discard the stored document with a localized message (S15-D05 list, 1.4.0).
- `RELEASE_NOT_AVAILABLE` and `ENTITLEMENT_REQUIRED` from `start_free_workout` during a replay are final: discard the stored document with the existing localized message (S15-D05).
- A stale active session (the app was closed mid-workout and reopened later) can be abandoned only with a `finished_at` no later than `started_at + 24 hours`; sending "now" for an older session answers `SESSION_DURATION_INVALID`. Use the last locally recorded activity, or `started_at + 24 hours` when nothing is known.
- History reads that embed the exercise of a `session_exercises` row must name the foreign key, because the row references `exercise_releases` twice: `exercise_release:exercise_releases!session_exercises_exercise_release_id_fkey(...)` for the effective exercise and `...!session_exercises_prescribed_exercise_release_id_fkey(...)` for the prescribed one (see [Data access v1](data-access.v1.md)).
- (1.6.0) `PROGRAM_DAY_LOCKED` means a stale programme map (no other device moves the frontier backwards): refresh the schedule and show the localized message; it is not retried. `SESSION_NOT_RESUMABLE` hides Continue and refreshes History. `SESSION_EMPTY` during a completion replay means the stored document holds no completed set: replay it as `abandon_workout`.
- (1.6.0) Always send the measured active seconds to `abandon_workout`; the two-argument call is deprecated.
