# Program enrollment RPCs v1

Status: Accepted by S04; backend-owned; implemented by S06; reconciled against the development project by S14; consumed by S13/S15 and mocked by S05.
Version: `1.2.0` (MED1, RFC-0011 §F.3 / D-061: the new RPC **`restart_program`** (Restart plan): one transaction that ends the caller's enrolment of a programme and starts a new one at day 1 on the programme's published release, idempotent on the new enrolment's client id, deleting nothing; see below. Additive; frontend review in DR7's client row). 1.1.0 (SB3a, RFC-0005 / D-042: new step 3a, after the replay: a caller whose profile is complete but one of whose four consents is no longer in force (the health notice withdrawn through `change_consent`) gets `ONBOARDING_INCOMPLETE` with `missing: ["consents"]`; before, a completed profile skipped the consent check. A new raise of an existing code; no signature change. 1.0.1, S14: every documented example and error case was executed on the development project;
`ONBOARDING_INCOMPLETE.details.missing` now uses the vocabulary error-codes.v1.md publishes, the
retired-release rule for existing enrollments is stated, and the enrollment replay after a terminal
status is documented. Additive; no signature change)
Owner: data/backend owner
Schema: [Data model](../../docs/architecture/DATA_MODEL.md). Errors: [Error codes v1](error-codes.v1.md).

## Common rules

- Transport: `POST /rest/v1/rpc/<name>` with a JSON object of named parameters; `supabase.rpc('<name>', params: {...})` in Flutter. The response body is the returned JSON object.
- Every function is `security definer`, owned by `postgres`, `set search_path = ''`, executable by `authenticated` only, and resolves `auth.uid()` first; a null user raises `AUTH_REQUIRED`.
- Errors are raised with the AZM code as the message and a `PTnnn` SQLSTATE that sets the HTTP status; `details` is a JSON string with ids only.
- Every function runs in one transaction and is safe to retry with the same parameters.

## `enroll_in_program`

```sql
public.enroll_in_program(p_client_enrollment_id uuid, p_program_release_id uuid) returns jsonb
```

| Parameter | Rules |
|---|---|
| `p_client_enrollment_id` | client-generated UUID v4; the idempotency key |
| `p_program_release_id` | a published program release the user may access |

Ordered behaviour:

1. Resolve the user; `AUTH_REQUIRED` when null.
2. Require a `profiles` row with `onboarding_completed_at` set; otherwise `ONBOARDING_INCOMPLETE` with `details.missing` listing what is absent, in the vocabulary of [Error codes v1](error-codes.v1.md): `consents`, `goal`, `fitness_level`, `training_days_per_week`, or `onboarding_completed_at` alone when every prerequisite exists but the completion upsert was never sent (S14; before 1.0.1 the list was the undocumented `["onboarding"]`).
3. If an enrollment with `(user_id, p_client_enrollment_id)` exists, return it with `created = false` regardless of status, unless its `program_release_id` differs: `IDEMPOTENCY_PAYLOAD_MISMATCH`. A replay of a key whose enrollment has since become `completed` or `abandoned` therefore returns that terminal status, not an error, and never creates a second enrollment.
3a. (1.1.0) One of the four required consents is not in force: `ONBOARDING_INCOMPLETE` with `details.missing = ["consents"]` (RFC-0005 §C.2).
4. If the release is missing, draft or retired: `RELEASE_NOT_AVAILABLE`. If it carries an entitlement requirement the user does not satisfy: `ENTITLEMENT_REQUIRED`. Retirement blocks **new** enrollments only: an enrollment already pinned to a release that is later retired keeps working (`start_workout`, step 5).
5. If another `active` enrollment exists: `ENROLLMENT_ACTIVE_EXISTS` with `active_enrollment_id` and `active_client_enrollment_id` in details. A concurrent insert that hits the partial unique index maps to the same code.
6. Insert with `status = 'active'` and `started_on` = today in the profile timezone; return `created = true`.

Response:

```json
{
  "enrollment_id": "b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d",
  "client_enrollment_id": "3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10",
  "program_release_id": "9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d",
  "status": "active",
  "started_on": "2026-09-02",
  "created": true
}
```

Errors: `AUTH_REQUIRED`, `ONBOARDING_INCOMPLETE`, `IDEMPOTENCY_PAYLOAD_MISMATCH`, `RELEASE_NOT_AVAILABLE`, `ENTITLEMENT_REQUIRED`, `ENROLLMENT_ACTIVE_EXISTS`.

Failure example (HTTP 409):

```json
{
  "code": "PT409",
  "message": "ENROLLMENT_ACTIVE_EXISTS",
  "details": "{\"active_enrollment_id\":\"b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d\",\"active_client_enrollment_id\":\"3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10\"}",
  "hint": null
}
```

## `leave_program`

```sql
public.leave_program(p_enrollment_id uuid) returns jsonb
```

| Parameter | Rules |
|---|---|
| `p_enrollment_id` | an enrollment owned by the caller |

Ordered behaviour:

1. Resolve the user; `AUTH_REQUIRED` when null.
2. Load the enrollment by id and `user_id`; missing or not owned: `ENROLLMENT_NOT_FOUND`.
3. `abandoned` already: return `already_abandoned = true`.
4. `completed`: `ENROLLMENT_NOT_ACTIVE`.
5. An `active` session exists for this enrollment: `SESSION_ACTIVE_EXISTS` with `client_session_id` and `session_id` in details; the client must complete or abandon it first.
6. Set `status = 'abandoned'`, `abandoned_at = now()`; return `already_abandoned = false`.

Response:

```json
{
  "enrollment_id": "b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d",
  "status": "abandoned",
  "abandoned_at": "2026-09-10T17:02:11Z",
  "already_abandoned": false
}
```

Errors: `AUTH_REQUIRED`, `ENROLLMENT_NOT_FOUND`, `ENROLLMENT_NOT_ACTIVE`, `SESSION_ACTIVE_EXISTS`.

## `restart_program` (1.2.0)

```sql
public.restart_program(p_enrollment_id uuid, p_client_enrollment_id uuid) returns jsonb
```

| Parameter | Rules |
|---|---|
| `p_enrollment_id` | the caller's enrolment of the programme to restart (`active`, or `completed` when no other enrolment is active) |
| `p_client_enrollment_id` | client-generated UUID of the **new** enrolment; the idempotency key; keep it until a success |

Ordered behaviour (migration `20261105120002`):

1. `AUTH_REQUIRED` without a user; `INVALID_ARGUMENT` (`field`) for a null argument.
2. **Replay first:** if the caller has an enrolment with `client_enrollment_id = p_client_enrollment_id`, return it with
   `created = false` when its `restarted_from_enrollment_id = p_enrollment_id`, else `IDEMPOTENCY_PAYLOAD_MISMATCH`
   (`existing_id`). A retry after a lost answer is answered although the old enrolment is no longer active.
3. Consents in force, else `ONBOARDING_INCOMPLETE` (`missing: ["consents"]`).
4. Lock the enrolment by id and `user_id`; missing or not owned: `ENROLLMENT_NOT_FOUND`. The replay check is repeated
   after the lock, so a same-key retry that waited on a concurrent call gets that call's answer. `abandoned`:
   `ENROLLMENT_NOT_ACTIVE` (`enrollment_id`, `status`). `completed` while another enrolment is active:
   `ENROLLMENT_ACTIVE_EXISTS` (`active_enrollment_id`, `active_client_enrollment_id`).
5. An `active` session in this enrolment: `SESSION_ACTIVE_EXISTS` (`session_id`, `client_session_id`); the client offers
   to end or discard the workout first. Nothing is abandoned silently.
6. Target release: the programme's currently `published` release (the pinned one if still published, a newer one after
   a re-release); none: `RELEASE_NOT_AVAILABLE` (`program_release_id` of the old enrolment). Entitlement as
   `enroll_in_program`: `ENTITLEMENT_REQUIRED` (D-044's free access passes).
7. An `active` old enrolment becomes `abandoned` (`abandoned_at = now()`); a `completed` one stays completed.
8. Insert the new enrolment: `active`, `started_on` = the caller's local date (profile timezone),
   `restarted_from_enrollment_id = p_enrollment_id`.
9. Return the enrolment.

**Nothing is deleted:** sessions, set logs, feedback, the streak, the weekly goal and body data stay; RFC-0004's
difficulty level starts at 0 because adjustments belong to the old enrolment; the sequential lock (`PROGRAM_DAY_LOCKED`)
starts again at day 1. It is not `reset_progress` (account RPCs), which deletes every plan and session.

Response (`enroll_in_program`'s object plus two keys; `program_release_id` is the new enrolment's):

```json
{
  "enrollment_id": "c4d5e6f7-0a1b-4c2d-8e3f-4a5b6c7d8e9f",
  "client_enrollment_id": "5e6f7a8b-9c0d-4e1f-a2b3-c4d5e6f7a8b9",
  "program_release_id": "81000000-0000-4000-8000-000000000001",
  "status": "active",
  "started_on": "2026-11-05",
  "created": true,
  "restarted_from_enrollment_id": "b7a3c0d2-6e4f-4a1b-8c9d-1e2f3a4b5c6d",
  "release_changed": false
}
```

`release_changed` is true when the new enrolment's release differs from the replaced one's (false on a replay whose
old row was deleted since). The client's confirm sheet says so (RFC-0011 Q-10).

Errors: `AUTH_REQUIRED`, `INVALID_ARGUMENT`, `IDEMPOTENCY_PAYLOAD_MISMATCH`, `ONBOARDING_INCOMPLETE`,
`ENROLLMENT_NOT_FOUND`, `ENROLLMENT_NOT_ACTIVE`, `ENROLLMENT_ACTIVE_EXISTS`, `SESSION_ACTIVE_EXISTS`,
`RELEASE_NOT_AVAILABLE`, `ENTITLEMENT_REQUIRED`. Tests `T-347`..`T-360`; PostgREST on development 2026-11-05
([transcript](../../docs/handoffs/evidence/med1/postgrest-live.txt)).

Client rules (DR7): show «إعادة الخطة» / "Restart plan" only for the plan's active enrolment or its latest completed
one (Q-11); never queue a restart offline; keep `p_client_enrollment_id` until a success and resend it after a lost
answer; refresh the map and Home after success.

## Client notes

- Enrollment completion is automatic: `complete_workout` marks the enrollment `completed` when every program day has a completed session. The client refreshes the enrollment after each completion.
- After a `completed` or `abandoned` enrollment the user enrolls again with a **new** `p_client_enrollment_id`; replaying the old key returns the old, terminal enrollment with `created = false`.
- `leave_program` on an enrollment whose release was retired after enrollment succeeds like any other.
- Mocks for S05 return the response objects above verbatim; error mocks use the code table in [Error codes v1](error-codes.v1.md).
