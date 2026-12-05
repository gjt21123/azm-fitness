# Custom workout RPC v1

Status: **Accepted for implementation** by CW1a (2026-10-29) under RFC-0008 (D-052). Backend-owned; the frontend
reviews it at CW1b, which builds the builder on it.
Version: `1.0.0` (CW1a: `public.save_custom_workout`, the thirteenth `security definer` RPC).
Owner: data/backend owner.
Design: [RFC-0008 §C.2–§C.3](../../docs/architecture/rfc/RFC-0008-custom-workouts.md). Producer: migration
`20261029120001_custom_workouts.sql` (lint forward-fix `20261029120002`, index `20261029120003`). Errors follow
[Error codes v1](error-codes.v1.md) 1.7.0; the reads and the delete are in [Data access v1](data-access.v1.md) 1.6.0
("Custom workouts (CW1a)"); the run is `start_custom_workout` in [Workout runtime RPCs v1](rpc-workout-runtime.v1.md)
1.4.0.

## What a definition is

A user's own workout: a name, a rest between exercises and an ordered list of 1–30 items, each a **stable exercise
id** (not a release) with a target in reps or seconds. One pass, one set per item, no load and no distance
(RFC-0008 non-goals). Definitions are owner-only (`custom_workouts`, `custom_workout_items`), at most **50** per user,
and survive a reinstall. They are a **preference** under `privacy` (RFC-0008 §B.6, Q-5): exported, kept by
`delete_training_history` and by a health-notice withdrawal, deleted with the account.

Writes go through this RPC only (S04-D06): it replaces all items in one transaction, checks the revision and the
count limit, and is retried by the client. Delete is a direct PostgREST call (data-access 1.6.0). There is no
insert or update grant.

## `save_custom_workout`

```text
POST /rest/v1/rpc/save_custom_workout
{
  "p_custom_workout_id": "<uuid, client-generated; the idempotency key and the definition id>",
  "p_base_revision": null | <integer: the revision the edit started from>,
  "p_name": "<1–50 characters after trimming, no control characters>",
  "p_rest_seconds": <0–180>,
  "p_items": [{"exercise_id": "<uuid>", "target_kind": "reps" | "duration", "target_value": <integer>}, …]
}
```

`security definer`, `set search_path = ''`, owner `postgres`; `execute` for `authenticated` only (guests included,
ADR-0008); nothing for `anon` or `PUBLIC`. Ordered behaviour, first failure wins:

1. `AUTH_REQUIRED` (`PT401`) when there is no subject.
2. `INVALID_ARGUMENT` (`field: required_parameters`) when the id, name, rest or items are null.
3. Payload:
   - `p_items` not an array, or empty → `INVALID_ARGUMENT` (`field: p_items`);
   - more than 30 items → `PAYLOAD_TOO_LARGE` (`limit: 30`, `received`);
   - name outside the rule after `btrim` → `INVALID_ARGUMENT` (`field: p_name`); rest outside 0–180 →
     `INVALID_ARGUMENT` (`field: p_rest_seconds`);
   - an item that is not an object, has a missing or malformed `exercise_id`, a kind other than `reps`/`duration`
     (`distance` included), a non-integer target, reps outside 1–100 or seconds outside 5–600 →
     `INVALID_ARGUMENT` (`field: p_items`, `index`: zero-based);
   - an item whose exercise has no **listed** library entry → `CUSTOM_EXERCISE_UNAVAILABLE` (`PT422`, `index`,
     `exercise_id`, `reason: not_in_library`).
4. One writer per user at a time (`pg_advisory_xact_lock` on the user), then the row `id = p_custom_workout_id and
   user_id = caller`, locked:
   - **found and its content equals the payload** (trimmed name, rest, ordered items) → the stored definition with
     `replayed: true`, **whatever `p_base_revision` says** (a retry of an applied create or update is a no-op);
   - found, `p_base_revision` null → `IDEMPOTENCY_PAYLOAD_MISMATCH` (`existing_id`);
   - found, `revision <> p_base_revision` → `CUSTOM_WORKOUT_CONFLICT` (`PT409`, `current_revision`);
   - found, revision matches → name, rest and **all items replaced**, `revision + 1`;
   - the id belongs to **another user** (only possible with a forged id) → `IDEMPOTENCY_PAYLOAD_MISMATCH` with
     empty `details` (`{}`), whatever `p_base_revision` says: nothing about the other row is revealed (CW1a-D02);
   - not found, `p_base_revision` not null → `CUSTOM_WORKOUT_NOT_FOUND` (`PT404`, `custom_workout_id`): deleted on
     another phone;
   - not found, `p_base_revision` null: 50 definitions already → `CUSTOM_WORKOUT_LIMIT_REACHED` (`PT409`,
     `limit: 50`); otherwise insert at revision 1.
5. Response (`200`; the update of the live run, ids shortened):

```json
{"custom_workout_id": "466da4ad-…", "revision": 2, "name": "تمريني الصباحي", "rest_seconds": 20,
 "items": [{"sort_order": 1, "exercise_id": "60000000-0000-4000-8000-000000000004", "target_kind": "duration", "target_value": 20},
           {"sort_order": 2, "exercise_id": "60000000-0000-4000-8000-000000000011", "target_kind": "duration", "target_value": 45}],
 "updated_at": "2026-10-29T11:48:48.655432+00:00", "replayed": false}
```

`sort_order` is 1-based in payload order. The same exercise may appear more than once.

## Client rules

- Generate the id once per new definition; send `p_base_revision: null` to create and the loaded `revision` to
  edit. Keep both across a retry: the same id and base make every retry safe (step 4's replay).
- `CUSTOM_WORKOUT_CONFLICT`: offer "Load latest" (re-read the definition) or "Keep mine" (re-send on
  `current_revision`). `CUSTOM_WORKOUT_NOT_FOUND`: offer "Save as new" (a new id, base null).
  `CUSTOM_EXERCISE_UNAVAILABLE`: mark the row at `index` "No longer available"; it must be removed before saving.
  `CUSTOM_WORKOUT_LIMIT_REACHED`: the 50 limit message. None is retried automatically.
- Building and editing are online only (RFC-0008 Q-7); running is offline-capable (`start_custom_workout`).
- The name is user content: render it as plain text, never as markup.

## Concurrency

Every save takes `pg_advisory_xact_lock(hashtext('custom_workouts:' || user_id))` before the lookup and the count,
so two parallel creates at 49 cannot both pass 50 (proved live: exactly one `200`, one `409
CUSTOM_WORKOUT_LIMIT_REACHED`, [transcript](../../docs/handoffs/evidence/cw1a/postgrest-live.txt)), and two parallel
updates on one base revision answer one success and one conflict or replay.

## Change log

| Version | Date | Change |
|---|---|---|
| 1.0.0 | 2026-10-29 | CW1a: `save_custom_workout`; every example executed over PostgREST on development with synthetic users' JWTs (users deleted afterwards): create 200, retry `replayed: true`, update revision 2, stale base 409 `CUSTOM_WORKOUT_CONFLICT` (`current_revision: 2`), base for a missing id 404 `CUSTOM_WORKOUT_NOT_FOUND`, `kettlebell-swing` 422 `CUSTOM_EXERCISE_UNAVAILABLE` (`index: 1`, `not_in_library`), 31 items 413, a 51-character name 422 `p_name`, another user's id 409 without `existing_id`, two parallel creates at 49 → one success. |
