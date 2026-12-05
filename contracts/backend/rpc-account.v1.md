# Account RPCs v1

Status: **Accepted** by SB2 (2026-10-22), an integration session that reviewed it for both lanes and
built the client on it in the same change. Backend-owned; a change that affects the client needs
frontend review before merge.
Version: `1.2.0` (BEP2, RFC-0010 §F / D-055 C45, D-057 Q-13: new `reset_progress`, the sixteenth `security definer` RPC (P-005), behind Workout settings → "Restart progress": it deletes the caller's sessions and enrolments up to a recorded cutoff and **keeps** body data, body goals, custom workouts, profile and consents. `delete_training_history` and the withdrawal keep their RFC-0005 meaning and also destroy the new `body_goals` row, so their `deleted` object gains `body_goals` (additive key). Frontend review at PRG2. 1.1.0 (SB3a, RFC-0005 / D-042: new `change_consent`, `delete_training_history` and
`export_my_data`, the tenth to twelfth `security definer` RPCs (P-005). `delete_my_account` is unchanged.
Additive; frontend review at SB3b. 1.0.0, SB2: `delete_my_account`.)
Owner: data/backend owner
Product decision: D-024 (in-app deletion is a release prerequisite), D-039, D-042. Design:
[ADR-0010](../../docs/architecture/adr/0010-account-deletion-and-retention.md),
[RFC-0005](../../docs/architecture/rfc/RFC-0005-data-subject-rights.md). Database authority:
migrations `20261022130001_account_deletion.sql` and `20261022210001_data_subject_rights.sql`. Access rules:
[Access matrix](../../docs/architecture/ACCESS_MATRIX.md) (`P-005`, `T-184`..`T-189`, `T-203`..`T-213`). Errors:
[error-codes.v1.md](error-codes.v1.md) 1.5.0. Export format: [data-export.v1.md](data-export.v1.md) 1.0.0.

Compatibility: adding an optional parameter or a response key is a minor bump. Changing the
confirmation token, the response, or what is deleted is breaking and needs an ADR update plus an
integration session.

## `delete_my_account`

```
POST /rest/v1/rpc/delete_my_account
Authorization: Bearer <access token of the caller>
{"p_confirm": "DELETE_MY_ACCOUNT"}
```

| | |
|---|---|
| Callable by | `authenticated`: permanent users and guests (ADR-0008) alike. Never `anon`. |
| Security | `security definer`, `search_path = ''`, one of the twelve such RPCs in `public` (P-005; the ninth when SB2 added it). |
| Confirmation | `p_confirm` must equal the literal `DELETE_MY_ACCOUNT` (case-sensitive, no whitespace). It is a fixed token, not user-typed text: it proves the client sent the call on purpose after its own confirmation step. The client never localises it. |
| Effect | Deletes the caller's `auth.users` row in one transaction. The `on delete cascade` foreign keys remove every user-owned row: `profiles`, `user_consents`, `user_consent_changes` (1.1.0), `user_goals`, `user_equipment`, `body_measurements`, `user_entitlement_grants`, `program_enrollments`, `program_enrollment_adjustments`, `workout_sessions`, `session_exercises`, `set_logs`, `session_feedback`, `private.data_export_requests` (1.1.0); GoTrue's identities, sessions and refresh tokens go with it. Nothing identifying the person is kept in application tables (ADR-0010 §1). |
| Storage | Nothing to delete: the only bucket, `exercise-media`, holds AZM content and has no write policy (P-008, `T-189`). |
| Response | `200 {"deleted": true}` |

### Ordered steps

1. `auth.uid()` is null → `AUTH_REQUIRED` (`PT401`, HTTP 401).
2. `p_confirm` is null or not exactly `DELETE_MY_ACCOUNT` → `INVALID_ARGUMENT` (`PT422`, HTTP 422,
   `details: {"field": "p_confirm"}`). Nothing is deleted.
3. Delete `auth.users where id = auth.uid()`. When no row is deleted (the account is already gone but its
   access token has not expired yet) → `AUTH_REQUIRED`.
4. Answer `{"deleted": true}`.

### Retry and idempotency (ADR-0010 §2)

The call is idempotent from the client's view. After a success the caller's access token stays
cryptographically valid until it expires, so a retry reaches step 3 and gets `AUTH_REQUIRED`; the
refresh token is already gone (`/auth/v1/token?grant_type=refresh_token` answers `400
refresh_token_not_found`). **The client treats `AUTH_REQUIRED` after it sent a confirmed delete as
"already deleted"** and proceeds to its local wipe. A network failure before any answer is retried
once the device is online; nothing is queued while offline (ADR-0010 §4).

### Examples (executed over PostgREST on development, 2026-10-22; ids redacted)

```
POST /rest/v1/rpc/delete_my_account   {"p_confirm":"DELETE_MY_ACCOUNT"}   (permanent user)
-> 200 {"deleted": true}

POST /rest/v1/rpc/delete_my_account   {"p_confirm":"DELETE_MY_ACCOUNT"}   (guest)
-> 200 {"deleted": true}

POST /rest/v1/rpc/delete_my_account   {"p_confirm":"delete"}
-> 422 {"code":"PT422","details":"{\"field\": \"p_confirm\"}","hint":null,"message":"INVALID_ARGUMENT"}

POST /rest/v1/rpc/delete_my_account   {"p_confirm":"DELETE_MY_ACCOUNT"}   (retry with the deleted user's token)
-> 401 {"code":"PT401","details":"{}","hint":null,"message":"AUTH_REQUIRED"}

POST /rest/v1/rpc/delete_my_account   (publishable key only, no session)
-> 401 {"code":"42501","details":null,"hint":null,"message":"permission denied for function delete_my_account"}
```

Full transcript: [`docs/handoffs/evidence/sb2/postgrest-live.txt`](../../docs/handoffs/evidence/sb2/postgrest-live.txt).

## Data-subject rights (1.1.0, RFC-0005)

Common to the three RPCs below:

- `POST /rest/v1/rpc/<name>` with the caller's access token; `authenticated` only (guests included), never
  `anon` (`401`, `42501`). `security definer`, owner `postgres`, `search_path = ''`, every read and write
  predicated on `auth.uid()`.
- Step 1 of each: `auth.uid()` is null **or has no `auth.users` row** → `AUTH_REQUIRED` (`PT401`).
- Online only. The client queues none of them (RFC-0005 §E.3) and runs its local wipe only after a `200`.
- `RATE_LIMITED` (`PT429`, HTTP 429, `details.retry_after_seconds`) is not retried automatically; the client
  says when the next attempt is possible.
- The limits are constants in `private.data_rights_limits()` (RFC-0005 Q-11), changed only by a forward
  migration: a rolling window of **24 hours**, **3** exports, **20** consent-change rows, a **20 MB**
  (20 971 520 bytes) export.

### `change_consent`

```
POST /rest/v1/rpc/change_consent
{"p_client_change_id": "<uuid v4>", "p_document_kind": "health_notice", "p_change": "withdrawn", "p_confirm": "WITHDRAW_HEALTH_NOTICE"}
{"p_client_change_id": "<uuid v4>", "p_document_kind": "health_notice", "p_change": "renewed"}
```

| Parameter | Rules |
|---|---|
| `p_client_change_id` | client UUID v4; the idempotency key, per user |
| `p_document_kind` | `legal_document_kind`; only `health_notice` is accepted |
| `p_change` | `withdrawn` \| `renewed` |
| `p_confirm` | for `withdrawn`, exactly `WITHDRAW_HEALTH_NOTICE` (a fixed client constant, never localised); ignored for `renewed` |

A grant (`user_consents` row) is **in force** when its version is current and it has no change row, or its
highest-`sequence_number` change is `renewed`. `enroll_in_program`, `start_workout` and
`start_free_workout` require an in-force grant of each of the four kinds (`ONBOARDING_INCOMPLETE`,
`missing: ["consents"]`). Withdrawing `terms`, `privacy` or `age_eligibility` is account deletion
(`delete_my_account`), never this RPC (RFC-0005 §C.2).

Ordered steps:

1. Caller → `AUTH_REQUIRED`.
2. A null `p_client_change_id`, `p_document_kind` or `p_change` → `INVALID_ARGUMENT` with `field` naming it.
3. The caller's consent rows are locked (`for update`), so two devices serialise.
4. **Replay:** a change row with `(user_id, p_client_change_id)` exists → the same change and kind answer the
   stored change with `created: false` and `deleted: null`; anything else → `IDEMPOTENCY_PAYLOAD_MISMATCH`
   (`existing_id`).
5. `p_document_kind` other than `health_notice` → `CONSENT_STATE_INVALID`
   (`{"document_kind": "<kind>", "reason": "not_withdrawable"}`).
6. **Withdrawn:** a token other than `WITHDRAW_HEALTH_NOTICE` → `INVALID_ARGUMENT` (`field: p_confirm`); no
   grant of the kind in force → `CONSENT_STATE_INVALID` (`reason: not_in_force`).
   **Renewed:** a grant of the kind already in force → answers `created: false` with `change_id: null` and
   writes nothing (a double tap is harmless).
7. 20 or more change rows of the caller in the last 24 hours → `RATE_LIMITED`.
8. **Withdrawn:** one `withdrawn` row per in-force grant of the kind (any locale; SB3a-D02), then the
   caller's training and body records are destroyed in the same transaction exactly as
   `delete_training_history` does → `created: true` with the `deleted` counts.
   **Renewed:** the withdrawn grant of a current version (the profile locale's first) gets a `renewed` row
   → `created: true`. With no grant of a current version (the document changed since), the current version
   in the profile locale is inserted into `user_consents`, the row onboarding writes → `created: true`,
   `change_id: null`. No current version at all → `CONSENT_STATE_INVALID` (`reason: version_not_current`).

Response (`200`):

```json
{"change_id": "<uuid>|null", "client_change_id": "<uuid>", "consent_id": "<uuid>", "document_kind": "health_notice",
 "change": "withdrawn", "changed_at": "<timestamptz>|null", "created": true,
 "deleted": {"sessions": 1, "enrollments": 1, "body_measurements": 1, "body_goals": 0}}
```

(1.2.0) `deleted` gains `body_goals`, the target-weight row destroyed with the body data.

`deleted` is the counts object on a first withdrawal and `null` otherwise. The history is read from
`user_consent_changes` ([data-access.v1.md](data-access.v1.md) 1.3.0).

Errors: `AUTH_REQUIRED`, `INVALID_ARGUMENT`, `IDEMPOTENCY_PAYLOAD_MISMATCH`, `CONSENT_STATE_INVALID`,
`RATE_LIMITED`.

### `delete_training_history`

```
POST /rest/v1/rpc/delete_training_history
{"p_confirm": "DELETE_TRAINING_HISTORY"}
```

Destroys the caller's **training and body records**: every `workout_sessions` row (an active one included;
cascading `session_exercises`, `set_logs`, `session_feedback`), every `program_enrollments` row (cascading
`program_enrollment_adjustments`), every `body_measurements` row and (1.2.0) the `body_goals` row. Keeps the account, `profiles`, goals,
equipment, consents and their changes, entitlement grants, custom workouts and export requests. The metrics views become
empty. No ledger records that it happened (ADR-0010 §5). Since 1.2.0 its row is labelled "Delete my training history" /
«حذف سجل تمارينك» in Privacy & your data; Workout settings' "Restart progress" calls `reset_progress` (below).

1. Caller → `AUTH_REQUIRED`.
2. `p_confirm` null or not exactly `DELETE_TRAINING_HISTORY` → `INVALID_ARGUMENT` (`field: p_confirm`);
   nothing is deleted.
3. Delete and answer `200 {"deleted": {"sessions": n, "enrollments": n, "body_measurements": n, "body_goals": n}}` (`body_goals` since 1.2.0).

Idempotent by nature: a retry answers zero counts. A second device replaying writes for a destroyed session
gets `SESSION_NOT_FOUND` (not retryable, [rpc-workout-runtime.v1.md](rpc-workout-runtime.v1.md)).

Errors: `AUTH_REQUIRED`, `INVALID_ARGUMENT`.

### `reset_progress` (1.2.0, RFC-0010 §F)

```
POST /rest/v1/rpc/reset_progress
{"p_client_request_id": "<uuid v4>", "p_confirm": "RESET_PROGRESS"}
-> 200 {"deleted": {"enrollments": 1, "sessions": 4}, "reset_at": "2026-10-29T19:20:11.123456+00:00"}
```

Workout settings → "Restart progress" / «إعادة ضبط التقدّم» (p118, p135). Deletes the caller's `workout_sessions` of
every origin (programme, free, custom; an active one included; cascading `session_exercises`, `set_logs`,
`session_feedback`) and `program_enrollments` (cascading `program_enrollment_adjustments`) **created at or before the
request's cutoff**. Keeps `body_measurements`, `body_goals`, `custom_workouts`, `profiles` (goal, week start, weekly
goal), goals, equipment, consents, entitlement grants and export requests. It does not need the health notice.

| `reset_progress` | `delete_training_history` | Withdrawal |
|---|---|---|
| sessions and enrolments deleted | deleted | deleted |
| body measurements and body goals **kept** | destroyed | destroyed |
| custom workouts, profile, consents kept | kept | kept |

1. Caller → `AUTH_REQUIRED` (as above, a subject with no `auth.users` row too).
2. `p_confirm` null or not exactly `RESET_PROGRESS` (a fixed client constant, never localised) → `INVALID_ARGUMENT`
   (`field: p_confirm`); a null `p_client_request_id` → `INVALID_ARGUMENT` (`field: p_client_request_id`). Nothing is
   deleted and no cutoff is recorded.
3. The cutoff is recorded once per `(user, p_client_request_id)`: the first call stores `now()`; a retry reads the
   stored value.
4. Delete the sessions, then the enrolments, created at or before the cutoff.
5. The caller's request rows older than 30 days are purged (no other ledger, ADR-0010 §5).
6. Answer `{"deleted": {"enrollments": n, "sessions": n}, "reset_at": "<the cutoff>"}`.

**Idempotency:** keep the request id until a `200`. A retry with the same id deletes only rows created before the first
call (already gone), so it answers zero counts with the same `reset_at` and **never deletes a workout started after
the reset** (TM-45). A new id is a new reset. Another device replaying writes for a deleted session gets
`SESSION_NOT_FOUND` (not retryable). The client discards its local active document before the call, then clears the
device data of RFC-0010 §F.1 after the `200` (PRG2). Offline: the row shows the offline state; a reset is never queued.

Errors: `AUTH_REQUIRED`, `INVALID_ARGUMENT`.

### `export_my_data`

```
POST /rest/v1/rpc/export_my_data
{"p_client_request_id": "<uuid v4>"}
```

1. Caller → `AUTH_REQUIRED`; a null `p_client_request_id` → `INVALID_ARGUMENT` (`field: p_client_request_id`).
2. The caller's request rows older than 24 hours are deleted.
3. A new `p_client_request_id` while the caller already has 3 requests in the window → `RATE_LIMITED`
   (`retry_after_seconds` until the oldest leaves the window). A request id already in the window is a
   replay and **does not use a slot** (a retry after a dropped connection is free).
4. Build the file ([data-export.v1.md](data-export.v1.md)) in one statement; above 20 MB of JSON text →
   `PAYLOAD_TOO_LARGE` (`{"limit_bytes": 20971520, "received_bytes": n}`), and the request does not count.
5. Answer `200` with the file as the body.

A daily pg_cron job, `azm_purge_export_requests` (03:29 UTC), runs `private.purge_export_requests()`, so
`private.data_export_requests` never holds more than a day of request times. The server keeps no copy of
the file.

Errors: `AUTH_REQUIRED`, `INVALID_ARGUMENT`, `RATE_LIMITED`, `PAYLOAD_TOO_LARGE`.

### Examples (executed over PostgREST on development, 2026-10-22; ids shortened)

```
POST /rest/v1/rpc/change_consent  {"p_client_change_id":"5c8107b8-…","p_document_kind":"health_notice","p_change":"withdrawn","p_confirm":"WITHDRAW_HEALTH_NOTICE"}
-> 200 {"change": "withdrawn", "created": true, "deleted": {"sessions": 1, "enrollments": 1, "body_measurements": 1}, "change_id": "8b301da7-…",
        "changed_at": "2026-10-22T20:29:45.493719+00:00", "consent_id": "5243063c-…", "document_kind": "health_notice", "client_change_id": "5c8107b8-…"}

(the same call again)
-> 200 {"change": "withdrawn", "created": false, "deleted": null, "change_id": "8b301da7-…", …}

POST /rest/v1/rpc/change_consent  {"p_client_change_id":"5c8107b8-…","p_document_kind":"health_notice","p_change":"renewed"}
-> 409 {"code":"PT409","details":"{\"existing_id\": \"8b301da7-…\"}","hint":null,"message":"IDEMPOTENCY_PAYLOAD_MISMATCH"}

POST /rest/v1/rpc/change_consent  {"p_client_change_id":"512becc3-…","p_document_kind":"health_notice","p_change":"withdrawn","p_confirm":"WITHDRAW_HEALTH_NOTICE"}
-> 422 {"code":"PT422","details":"{\"reason\": \"not_in_force\", \"document_kind\": \"health_notice\"}","hint":null,"message":"CONSENT_STATE_INVALID"}

POST /rest/v1/rpc/change_consent  {"p_client_change_id":"7c3ed6d4-…","p_document_kind":"terms","p_change":"withdrawn","p_confirm":"WITHDRAW_HEALTH_NOTICE"}
-> 422 {"code":"PT422","details":"{\"reason\": \"not_withdrawable\", \"document_kind\": \"terms\"}","hint":null,"message":"CONSENT_STATE_INVALID"}

POST /rest/v1/rpc/start_free_workout  (after the withdrawal; enroll_in_program and start_workout answer the same)
-> 412 {"code":"PT412","details":"{\"missing\": [\"consents\"]}","hint":null,"message":"ONBOARDING_INCOMPLETE"}

POST /rest/v1/rpc/change_consent  {"p_client_change_id":"f10bae0d-…","p_document_kind":"health_notice","p_change":"renewed"}
-> 200 {"change": "renewed", "created": true, "deleted": null, "change_id": "ec0ee28e-…", "changed_at": "…", "consent_id": "5243063c-…", …}

POST /rest/v1/rpc/change_consent  {"p_client_change_id":"2456f1c2-…","p_document_kind":"health_notice","p_change":"renewed"}   (already in force)
-> 200 {"change": "renewed", "created": false, "deleted": null, "change_id": null, "changed_at": null, "consent_id": "5243063c-…", …}

POST /rest/v1/rpc/delete_training_history  {"p_confirm":"DELETE_TRAINING_HISTORY"}
-> 200 {"deleted": {"sessions": 1, "enrollments": 0, "body_measurements": 0}}
(retry) -> 200 {"deleted": {"sessions": 0, "enrollments": 0, "body_measurements": 0}}

POST /rest/v1/rpc/delete_training_history  {"p_confirm":"delete"}
-> 422 {"code":"PT422","details":"{\"field\": \"p_confirm\"}","hint":null,"message":"INVALID_ARGUMENT"}

POST /rest/v1/rpc/export_my_data  {"p_client_request_id":"17150b82-…"}
-> 200 {"goals": [{"code": "general_fitness", "name": "لياقة عامة", …}], "format": "azm-data-export", "locale": "ar", "account": {…}, …}

POST /rest/v1/rpc/export_my_data  {"p_client_request_id":"156ca742-…"}   (a fourth new id in 24 hours)
-> 429 {"code":"PT429","details":"{\"retry_after_seconds\": 86399}","hint":null,"message":"RATE_LIMITED"}

POST /rest/v1/rpc/export_my_data  (publishable key only, no session)
-> 401 {"code":"42501","details":null,"hint":null,"message":"permission denied for function export_my_data"}
```

Full transcript (40 checks, a guest and a permanent user, and the 1 000-session measurement):
[`docs/handoffs/evidence/sb3a/postgrest-live.txt`](../../docs/handoffs/evidence/sb3a/postgrest-live.txt).

**Measured limit (SB3a-F01):** a user with 1 000 completed sessions of 8 exercises × 3 sets (24 000 set
logs) exports 19.7 MB, just under the 20 MB cap, and the server needed 6–16 s (six measurements) against the 8 s
`authenticated` statement timeout; over PostgREST 1 of 3 calls answered `200` and 2 answered `500`
`57014` ("canceling statement due to statement timeout"). The client must treat `500`/`57014` as a
retryable server error (a replay is free); pagination by section is the planned forward fix (RFC-0005 §D.5).

## What stays outside this contract

- The public web deletion link and the Play Console Data Safety answers (S21, D-024).
- Platform logs: Supabase's Auth audit log and Postgres logs keep their platform retention; no per-person
  deletion ledger exists (ADR-0010 §5).
- A store subscription, once billing exists, is cancelled at the store, not here (ADR-0010, Consequences).

## Reset progress over PostgREST (BEP2, 2026-10-29)

Executed on development with a permanent synthetic user's JWT (`docs/handoffs/evidence/bep2/postgrest-live.txt`): a wrong
token answered `422 INVALID_ARGUMENT`; the reset answered `{"deleted": {"enrollments": 1, "sessions": 4}}` with its
cutoff (an active session included); the retry with the same request id answered zero counts and the same `reset_at`;
`body_goals` and `body_measurements` were still readable afterwards; `anon` answered `401`.
