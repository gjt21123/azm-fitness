# RFC-0007: Server support for reference parity (BEP1)

- Status: **Accepted** 2026-10-24 by the coordinator under the owner's delegation (D-049), recommended answers Q-1..Q-10 (proposed by DOC5, 2026-10-23)
- Amendment: [A1](RFC-0007-A1-body-metrics-for-everyone.md), Weight and BMI shown to everyone, storage gated
  (**Proposed**, DOC8, 2026-10-29, PAR1-Q10 / D-056). [RFC-0010](RFC-0010-progress-rules-parity.md) §D also
  replaces §C.3's streak rule (M2 → M3) once accepted
- Author/owner: DOC5 docs session. The product owner is accountable; the coordinator decides under the
  owner's delegation (D-040).
- Reviewers:
  - backend/data owner: the migrations in §C, the RLS and pgTAP cases in §G, the import change in §C.4,
    `P-002`/`P-004`/`P-005`;
  - frontend owner: the read and write shapes in §D, the device-only decisions in §B, the BEP1c client
    brief in §I.2;
  - privacy reviewer and the external legal review (PDPL): §E (new stored values, export, withdrawal,
    device-only data in the notice);
  - the owner (or the coordinator under delegation) accepts.
- Deadline: before SESSIONS row BEP1 starts (it waits for this RFC to be `Accepted`), and before RP4's
  Weight and BMI cards are shown to anyone.
- Affected sessions/modules:
  - backend: `public.body_measurements`, `public.profiles`, `public.metrics_weekly_goal`, a new
    `public.metrics_best_streak()`, `public.free_workout_listings` and its import,
    `backend/scripts/programs.mjs` and the generated seed `030_free_workout_listings.sql`;
  - contracts: `contracts/backend/{data-access,metrics,data-export,error-codes}.v1.md`;
  - frontend (BEP1c, after BEP1): the `BodyMetricsSource` adapter, the history and listing reads, the
    best-streak read, the weekly-goal first day, the device-to-server weight copy and the local wipe;
  - documents changed at implementation, not here: `docs/architecture/{DATA_MODEL,ACCESS_MATRIX,
    THREAT_MODEL,SECURITY_AND_PRIVACY}.md`, `release/privacy-notice-delta.md`.
- Builds on: D-043 (reference parity), D-044 (free, no ads), D-048 (1.8.0 target), RFC-0003 (free
  workouts, streak M2, `workout_focus`), RFC-0005 / D-042 (consent withdrawal, export), RFC-0006 / D-047
  (§B.4 calorie estimate), ADR-0008 §2 (guests never store body data), SB3c (health-notice gate on
  `body_measurements` writes).

## Problem and non-goals

### A. Problem

The reference-parity rows RP2–RP5 (merged in batch b6, STATUS 129), the content row CNT1 and the 1.8.0
capture REA2 built screens that show data the server does not yet provide. Each row recorded what it
needs under the label **BEP1** and kept the data on the device, hid the surface, or approximated it on the
client meanwhile. AGENTS.md requires an accepted RFC before any schema or RLS change, so this RFC
collects every BEP1 item, decides **server**, **device-only** or **not needed** for each, and specifies
the server work.

Sources read: the handoffs `RP2-home-plan.md` (Known issues), `RP3-workout-flow.md` (RP3-D05, Known
issues), `RP4-discover-reports.md` (RP4-D02..D05, Known issues), `RP5-settings-onboarding.md` (RP5-D04,
RP5-D05, RP5-B01..B04), `CNT1-parity-content.md` (CNT1-D01), `REA2-phone-capture.md` and
the private design captures §1 and §4; every migration under
`backend/supabase/migrations/`; the contracts under `contracts/backend/`; RFC-0001, RFC-0003, RFC-0005
and RFC-0006.

### Non-goals

- No user-owned workouts (CW1 needs its own RFC), no replace-exercise filters by area (RX1), music
  (MUS1), coach video (VID1) or Health Connect (HC1, RFC-0006).
- No change to published content or its immutability; no new content.
- `per_side` is **not** specified here; RFC-0001 §A/§D owns it (§B, item P-07).
- No recommendation engine, no server use of likes, gender or focus areas.
- No waist or body-fat UI; the columns stay as they are.
- No calorie value stored on the server (§B, item P-12).

## User and system impact

- A permanent user who accepted the health notice gets a weight log and a height that survive a
  reinstall or a second phone, feed the BMI card, the result screen and RFC-0006 §B.4's calorie estimate,
  appear in the data export, and are destroyed by health-notice withdrawal, training-history deletion and
  account deletion like every other training record.
- Guests keep weight and height on the device only (ADR-0008 §2); nothing changes for them.
- The streak screen's "Best: N days" (1.8.0 p011, d063) comes from the server under the same rule as the
  current streak, so best ≥ current always holds.
- The weekly goal counts the week from the first day the user chose in onboarding (RP5), not always
  Monday.
- Home and Discover group the free workouts by the reference's body areas instead of a slug pattern.
- History rows and weekly summaries can show time and the calorie estimate; Home shows "Last time" and
  the exercise count on workout cards. These need no schema change, only reads the contract states.

## Proposed design

### B. Inventory and decisions

Every BEP1 item found in the six handoffs, deduplicated. "Server" items are specified in §C–§G.

| ID | Item (source) | Decision | Reason |
|---|---|---|---|
| P-01 | Weight log and height through `body_measurements`, one row per local day, health-notice gated, guests local-only (RP3-D05, RP4-D02/D04, RP4 known issue 1, RP5-B04, SESSIONS BEP1) | **Server** (§C.1) | Training/body data under the health-notice consent (RFC-0005 §C.1); the table, RLS, guest block and health-notice gate exist, but nothing makes a day unique, so a retried or repeated log would add rows and the chart and BMI would disagree with the device. |
| P-02 | Best-streak read model (RP4-D03, RP4 known issue 2, 1.8.0 p011) | **Server** (§C.3) | The client computes "longest run of consecutive completed days" from the history it holds; that rule differs from the server's current streak (M2 allows rest days and scheduled rest), so best can come out below current, and a paged history would shorten it. One server rule removes both problems. |
| P-03 | `active_duration_seconds` in the whole-history read (RP4 known issue 3) | **Not needed** (server); contract only (§D.3) | The column exists on `workout_sessions` and RLS already returns it; the S18 select simply does not name it. data-access adds it to the documented select. |
| P-04 | `area` for workouts and listings (CNT1-D01, RP2 item 1, RP4 known issue 4, REA2-Q2) | **Server** (§C.4) | The area is curation data, like `focus`; the client's slug pattern breaks as soon as a slug changes. A nullable column on the listing keeps `focus` and its unique position key unchanged. |
| P-05 | Exercise count on `free_workout_listings` (RP2 item 2) | **Not needed** (server); contract only (§D.4) | Derivable with the same `blocks:workout_blocks(items:workout_items(count))` embed data-access 1.2.2 already documents for programme days; a stored count could drift from the immutable release it describes. |
| P-06 | The workout release on history, for "Last time: today" (RP2 item 3) | **Not needed** (server); contract only (§D.3) | data-access 1.1.0 already embeds `workout_release` on the whole-history read; the client needs the release's `workout_id` too, to match a listing (listings are keyed by workout, sessions by release). One more embedded column. |
| P-07 | `per_side` on exercises (RP3 per-side, voice "switch sides") | **Server, but not in BEP1**: RFC-0001 §A/§D | RFC-0001 already specifies `exercise_releases.per_side` and `workout_items.per_side`. Published releases are immutable (`guard_release_transition`, `guard_release_child`), so existing one-sided exercises can only gain the flag through new releases in a content import, which is RFC-0001's Content v2.0.0 plan. Building it here would duplicate RFC-0001 or edit published rows. RP3's per-side UI stays dormant until then. Note for RFC-0001: FB1 already uses prescription `snapshot_version` 2, so RFC-0001 §D's snapshot becomes version **3** (Q-7). |
| P-08 | Exercise likes and dislikes (RP3 F29) | **Device-only** | No server feature reads them (no recommendations, no ranking). Storing them adds personal preference data to the export, the notice and the threat model for no user benefit; the reference keeps them on the device too. Cost: they do not follow the user to a new phone. Revisit with a recommendation feature (Q-4). |
| P-09 | Preview order per enrolment (RP3 drag handles) | **Device-only** | The server snapshot is attached by `workout_item_id`, so sets are logged correctly in any order (RP3 test). Recording the played order changes nothing the user sees; persisting a custom order across phones is a plan customisation that belongs to CW1/RX1's RFC. |
| P-10 | Edited reps/durations per enrolment (1.8.0 preview "Edit", reps ⇄ time) | **Device-only** for the preference; the performed values are already on the server | What the user actually did is logged per set (`set_logs.reps`, `duration_seconds`). A durable per-enrolment change of the prescription is a plan change, which RFC-0004's `program_enrollment_adjustments` owns; the 1.8.0 editor is a Premium "edit plan" feature and goes to RX1/CW1's RFC. |
| P-11 | Strength/cardio deltas on the adjustment preview (RP2 item 4) | **Not needed** | Optional in the RP2 handoff; AZM already shows the real before/after targets from RFC-0004's preview. The reference's deltas are illustrative numbers with no defined source. |
| P-12 | Calorie inputs (SESSIONS BEP1, RP4-D05, RFC-0006 §B.4) | **Not needed** beyond P-01 and P-03 | §B.4 needs `active_duration_seconds` (stored) and a weight the user entered (P-01; a guest's device weight). The MET value is a client constant. Storing the result would freeze one estimate while the function or weight can change; RFC-0006 rule 4 asks for one function everywhere, which the client already has (`estimateActiveKcal`). History uses the weight in force on the session's local day (Q-5). |
| P-13 | First day of the week (RP5-B04, RP2 "Monday-first ISO week") | **Server** (§C.2) | `metrics_weekly_goal` counts Monday..Sunday; the onboarding first-day answer is device-only, so Home's day cells and the server count can disagree on Saturday and Sunday (the Arabic default week starts on Saturday). One `smallint` and the view's week start fix it. |
| P-14 | Gender (RP5-B01) | **Device-only** | No server consumer until RFC-0001's male/female media variants exist; gender is personal data the notice would then have to justify. |
| P-15 | Birth year (RP5-B02) | **Device-only** | New personal data with no server consumer; the 18+ gate is the D-041 attestation, never the birth year. |
| P-16 | Focus areas and activity level (RP5-B03) | **Device-only** | They only steer the client's plan suggestion; the server already stores what it uses (`fitness_level`, `training_days_per_week`, goals). |
| P-17 | Separate weight and height units (RP5-D04) | **Not needed** | One `profiles.unit_system` drives both; separate units are a UI question for the coordinator, and no stored value changes because canonical units are kg and m. |
| P-18 | Best/recent workouts, history tap to preview with "x% done" (REA2, 1.8.0 §1.3/§1.7) | **Not needed** | Derived from the whole-history read (P-06) and the device's active-workout document; resume already exists. |

Server work therefore covers **P-01, P-02, P-04 and P-13**, plus contract-only changes for P-03, P-05
and P-06.

### C. Server design

#### C.1 `body_measurements`: one row per local day (P-01)

**Today** (`20260902190004`, `20261021090002`, `20261022230001`): columns `id`, `user_id`,
`client_measurement_id` (unique per user), `measured_at`, `weight_kg` (0–500), `height_m` (0.5–2.8),
`waist_m`, `body_fat_percent`, timestamps; at least one measurement not null; index
`(user_id, measured_at desc)`. RLS: select/insert/update/delete own; restrictive
`body_measurements_permanent_users_only` (no guest, every command); restrictive
`..._require_health_notice_insert`/`_update` (an in-force health notice). Column grants for insert and
update exclude `id` and the timestamps. Training-history destruction and the export already include the
table.

**Change:**

```sql
alter table public.body_measurements add column local_date date;

-- Backfill (expected to touch zero rows: no client has written this table).
update public.body_measurements b
   set local_date = (b.measured_at at time zone coalesce(
         (select p.timezone from public.profiles p where p.user_id = b.user_id), 'Asia/Riyadh'))::date;

-- Stop rather than delete: if any user has two rows on one day the migration raises and the operator
-- merges them by hand (a recorded forward fix), because which value is right is the user's data.
do $$ begin
  if exists (select 1 from public.body_measurements group by user_id, local_date having count(*) > 1) then
    raise exception 'BEP1: duplicate body_measurements per local day; merge before applying';
  end if;
end $$;

alter table public.body_measurements alter column local_date set not null;
create unique index body_measurements_user_local_date_uidx
  on public.body_measurements (user_id, local_date);
```

- **`local_date` is derived, never sent.** A `before insert or update of measured_at` trigger,
  `private.set_body_measurement_local_date()`, sets `local_date := (measured_at at time zone tz)::date`
  with `tz` = the row owner's `profiles.timezone`, defaulting to `Asia/Riyadh` as
  `metrics_current_streak` does. It is the same day rule as `finished_local_date` and the streak, so the
  weight chart, the history calendar and the streak agree (TM-27). The column is **not** in the insert or
  update column grants, so a client value answers `42501`. The trigger is `security invoker`, reads only
  the caller's own profile under select-own RLS, and returns `trigger`; it is revoked from client roles by
  the existing private sweep and does not count in `P-005`.
- **The same trigger validates `measured_at`:** not more than 10 minutes after `now()` and not before
  `2000-01-01`, else `private.api_error('INVALID_ARGUMENT', 'PT422', {"field": "measured_at"})`.
- **Writes stay direct PostgREST, no RPC** (AGENTS.md: RLS is sufficient here). The log is an upsert on
  the day key:

  ```http
  POST /rest/v1/body_measurements?on_conflict=user_id,local_date&columns=user_id,client_measurement_id,measured_at,weight_kg
  Prefer: resolution=merge-duplicates,return=representation
  [{"user_id":"<uid>","client_measurement_id":"<uuid>","measured_at":"2026-10-23T18:02:00Z","weight_kg":72.5}]
  ```

  A height edit sends `height_m` instead of `weight_kg`. Because PostgREST updates only the named columns
  on conflict, a weight and a height logged on the same day merge into one row, and an identical retry
  leaves the same values (idempotent). The `before insert` trigger fills `local_date` before the conflict
  check, so the arbiter index matches. The existing restrictive policies apply to both the insert and the
  conflict update: guests and users without an in-force health notice answer `42501`.
- **Clearing a value:** `PATCH ...?id=eq.<id>` with `weight_kg: null`; if the row would hold no
  measurement the check constraint answers `23514`, and the client deletes the row instead (`DELETE` is
  allowed without the health notice, so a user can always remove their data).
- **Reads:** the series is `GET /rest/v1/body_measurements?select=id,local_date,measured_at,weight_kg,height_m&weight_kg=not.is.null&order=local_date.asc,id.asc`
  (owner rows only); the current height is the latest row with `height_m=not.is.null`
  (`order=local_date.desc,id.asc&limit=1`). BMI stays client-side (`weight_kg / height_m²`), as the
  metrics migration already records. The unique index serves both reads; the old
  `(user_id, measured_at desc)` index stays for the export's order.
- **Waist and body fat** keep their columns and grants; no client writes them.

#### C.2 `profiles.week_starts_on` and the weekly goal (P-13)

```sql
alter table public.profiles
  add column week_starts_on smallint not null default 1 check (week_starts_on between 1 and 7);  -- ISO: 1 = Monday
grant insert (week_starts_on), update (week_starts_on) on table public.profiles to authenticated;
```

- `metrics_weekly_goal` is recreated with `create or replace view` and the **same columns in the same
  order**; only `week_start` changes:
  `local_today - ((extract(isodow from local_today)::int - week_starts_on + 7) % 7)`. With the default 1
  the result equals today's `date_trunc('week', local_today)`, so existing users see no change.
- Onboarding (RP5) writes the user's first-day answer in its existing profile upsert; Settings edits it.
  The client maps Dart's `DateTime.weekday` (Monday = 1 … Sunday = 7), which is already ISO.
- The streak is unaffected (it walks days, not weeks).

#### C.3 `public.metrics_best_streak()` (P-02)

```sql
create or replace function public.metrics_best_streak()
returns table (best_streak_days integer, best_ended_on date, current_streak_days integer, as_of_date date)
language plpgsql security invoker stable set search_path = '' ...
```

- **Rule:** the run definition of `metrics_current_streak()` (M2, `20261021180001` §9) applied to the
  whole history. Over the days from the caller's first scheduled or trained day to today, a **break day**
  is (a) a scheduled training day of a live enrolment, before today, with no completed session, or (b) a
  day that ends three consecutive untrained days outside every live enrolment's schedule span. A run is
  the set of trained days between two break days; its length is the number of distinct
  `finished_local_date` values in it (rest days neither count nor break). `best_streak_days` is the
  longest run; `best_ended_on` is its last trained day (latest run on a tie); `current_streak_days` is
  the run that reaches today, equal to `metrics_current_streak().streak_days` (asserted in pgTAP).
- **No history:** `0, null, 0, today`. Anonymous call: `AUTH_REQUIRED` (`PT401`), like the current
  streak. Guests may call it (they have sessions).
- **Why a function, not a table:** the current streak is already computed on read; a stored best would
  need a writer in `complete_workout`, `delete_training_history`, consent withdrawal and every timezone
  change, and would go stale when an enrolment's schedule span changes. On read, the cost is one
  `generate_series` over the user's history days with the same indexed `exists` probes as the current
  streak (`workout_sessions_user_started_idx`, `program_enrollments_user_status_idx`). Three years of
  daily history is about 1 100 days, well inside a single request; if `EXPLAIN ANALYZE` on a seeded
  1 100-day user exceeds 200 ms, BEP1 records it and the coordinator decides on a cache (Q-3).
- `metrics_current_streak()` is **not** changed. Both functions share their predicates by copy; the pgTAP
  vectors in §G run each case through both, so a drift fails a test.
- `security invoker`, no `private.*` reference (S17's rule), `grant execute ... to authenticated`,
  revoked from `public, anon`. `P-002` gains one executable function; `P-005` is unchanged.

#### C.4 `free_workout_listings.area` (P-04)

```sql
create type public.workout_area as enum ('abs', 'arm', 'chest', 'leg', 'shoulder_back');
alter table public.free_workout_listings add column area public.workout_area;  -- null = no area
```

- The values are exactly CNT1's JSON `area` values (`backend/content/free-workouts.v1.json`), so the
  import needs no mapping. 1.8.0 shows seven areas (adds forearm and glutes, ANALYSIS-1.8.0 §1.1); as
  RFC-0003 §3 does for `focus`, a value is appended only when content exists for it (Q-2). The enum is
  append-only.
- `focus` and the unique position key `(focus, difficulty, sort_order)` are unchanged; the area is a
  second, optional grouping. Rows without an area (the eleven 1.0.0 workouts) are simply not in any area
  tab.
- No index: the table holds 26 rows and every read is one unpaged call (data-access 1.1.0).
- Existing select grant and `free_workout_listings_select_listed` policy cover the new column; clients
  still cannot write the table.
- **Import:** a corrective migration replaces `private.import_free_workout_listings` (latest body
  `20261022210002`) with one that accepts an optional `area` (string in the enum, or absent/null),
  refuses any other value with `CONTENT_IMPORT_INVALID`, and includes `area` in the change comparison so
  an area change is reported `updated`. `backend/scripts/programs.mjs` validates `area` against the same
  closed list, passes it in the listing payload and regenerates `030_free_workout_listings.sql`; the
  listings digest changes, which is expected and recorded. Applied listings get their area from a re-run
  of the CNT2 import on development.
- Exercise-level areas for RX1's replace filter (1.8.0 p027) are **not** this column; they derive from
  `exercise_muscles` and belong to RX1's design.

### D. Contracts

#### D.1 data-access 1.4.0 → 1.5.0 (additive)

- `body_measurements`: the upsert, patch, delete and read shapes of §C.1, the `on_conflict` and
  `columns` parameters (as 1.0.1 did for consents), `local_date` read-only, the error table
  (`42501` guest / no health notice / client `local_date`; `23514` empty row; `PT422 INVALID_ARGUMENT`
  `measured_at`), and fixtures with synthetic ids.
- `profiles`: `week_starts_on` readable and writable by the owner.
- `free_workout_listings`: `area` in the select, `area=eq.<value>` filter for the area tabs, and the
  exercise-count embed (§D.4).
- Whole-history read: `active_duration_seconds` in the select and `workout_id` in the
  `workout_release` embed (§D.3).
- Executed against development with a synthetic user's JWT by BEP1, as every earlier bump was.

#### D.2 metrics 1.1.0 → 1.2.0 (additive)

`metrics_best_streak()` (definition, columns, empty case, errors) and the `metrics_weekly_goal` week start
from `profiles.week_starts_on`; the default keeps 1.1.0's numbers.

#### D.3 History read (P-03, P-06)

```http
GET /rest/v1/workout_sessions
  ?select=id,client_session_id,enrollment_id,program_day_id,status,started_at,finished_at,
    finished_local_date,active_duration_seconds,
    day:program_days(id,week_number,day_number,workout_release_id),
    workout_release:workout_releases(id,workout_id,translations:workout_release_translations(locale,title))
  &order=started_at.desc,id.asc
```

No grant, policy or schema change: both columns are already readable by the owner.

#### D.4 Exercise count on the listing (P-05)

The listing's release embed gains `blocks:workout_blocks(items:workout_items(count))`, the 1.2.2 shape;
the client sums the counts. The count is items, as the reference's "N exercises" counts the list rows.

#### D.5 data-export 1.1.0 → 1.2.0 and error-codes 1.5.1 → 1.6.0

- Export: `body_measurements` entries gain `local_date`; `profile` gains `week_starts_on`. Both come from
  `to_jsonb` of the row, so `export_my_data` itself does not change; the contract lists the fields.
- Error codes: `INVALID_ARGUMENT` gains the `body_measurements` trigger as a raiser (`field:
  measured_at`). No new code.

#### D.6 Compatibility

All changes are additive for a 1.4.0/1.1.0 reader: new columns, a new function, an unchanged view shape,
a nullable listing column. The one behaviour change is that a second same-day insert **without**
`on_conflict` now answers `409 23505` instead of adding a row; no released client writes this table.

## Data, contracts and compatibility

Summarised from §C–§D:

| Object | Change | Migration |
|---|---|---|
| `body_measurements` | `local_date` (not null, derived), unique `(user_id, local_date)`, trigger for the date and `measured_at` bounds | M1 |
| `profiles` | `week_starts_on smallint not null default 1` (1–7), column grants | M2 |
| `metrics_weekly_goal` | week start from `week_starts_on`; same columns | M2 |
| `metrics_best_streak()` | new `security invoker` function | M3 |
| `workout_area` | new enum (5 values) | M4 |
| `free_workout_listings` | `area workout_area null` | M4 |
| `private.import_free_workout_listings` | accepts and compares `area` | M4 |
| contracts | data-access 1.5.0, metrics 1.2.0, data-export 1.2.0, error-codes 1.6.0 | with M1–M4 |

No table is added, so `P-004` and `T-184` (user-owned tables) do not move; `P-002` gains one function;
`P-005` is unchanged. No seed other than `030_free_workout_listings.sql` changes; pgTAP fixtures gain
synthetic measurements and profiles only inside rolled-back transactions.

## Security, privacy and abuse

### E. Privacy and data export (RFC-0005)

- **Body measurements are training/body data under the health notice** (RFC-0005 §C.1, Q-1). Writes
  already need an in-force notice (SB3c); withdrawal destroys the rows in the same transaction
  (`private.destroy_training_records`), so do `delete_training_history` and account deletion (cascade).
  Reads stay allowed after a withdrawal only in the sense that there is nothing left to read. Nothing in
  this RFC changes those paths; T-cases in §G re-assert them with the new column.
- **Minimisation:** only weight and height are written; the day is derived; no device data, no free
  text. `week_starts_on` is a preference, not personal data of note. Areas and the best streak are content
  and derived data.
- **Guests:** the restrictive policy keeps them out (ADR-0008 §2). Their weight stays in
  `azm.body_metrics.v1` on the phone (RP3) and feeds the calorie estimate as RFC-0006 §B.4 allows.
- **Device to server copy (BEP1c):** a permanent user who entered weight or height before BEP1 (RP3
  result screen, RP5 onboarding) has device values only. After the health notice is confirmed in force,
  the client uploads each device day once with the same upsert (idempotent), then removes the device copy
  so there is one source. A guest who upgrades (SA1) is treated the same way after the upgrade. This needs
  the user's consent already given (the notice), not a new prompt (Q-6).
- **Device-only data in the notice and the export summary:** likes/dislikes, workout settings, preview
  order and edits, gender, birth year, focus areas, activity level and (for guests) weight/height stay on
  the phone. RFC-0005 §D.2 lets the client add them to the summary's `device` section, and the privacy
  notice must list them as device-only (RP3 and RP5 privacy follow-ups). BEP1c adds the summary section;
  the notice text is the legal review's (`release/privacy-notice-delta.md`).
- **Local wipe on withdrawal:** RFC-0005 §E.4's wipe must also clear `azm.body_metrics.v1` and the body
  fields of `azm.device_profile.v1.<userId>` (RP5 known issue). BEP1c owns it.
- **Export:** the new fields appear automatically (§D.5); the summary shows the weight series.

### Abuse and threat notes

- A client cannot write another user's row (RLS `with check`), forge the day (no column grant), or
  bypass the health notice (restrictive policies on insert and on the conflict update).
- Flooding: one row per day per user bounds the table at about 365 rows a year per user; deletes and
  re-inserts are bounded by the same key. No rate limit is added.
- `metrics_best_streak()` is read-only and scoped to `auth.uid()`; its cost is bounded by the caller's
  own history (§C.3).
- `THREAT_MODEL.md` gains a row at implementation: TM-27's day rule now also covers body measurements.

## Alternatives

- **Client-sent `local_date`.** Simpler adapter, but the weight day could disagree with the streak and
  history day after a timezone change, and the server would need a plausibility check against
  `measured_at`. Rejected for one day rule everywhere.
- **An RPC `log_body_measurement(...)`.** Would hide the upsert details, but adds a function for a write
  RLS already governs, and a `security definer` variant would have to re-implement the guest and
  health-notice gates. Rejected (AGENTS.md: direct access where RLS is sufficient).
- **A stored best streak** updated by `complete_workout`. Rejected in §C.3 (many writers, stale on
  schedule and timezone changes).
- **Appending areas to `workout_focus`** (CNT1-D01's first suggestion). Breaks the meaning of `focus`
  (abs is also `core`), forces the position key to change for the 15 area workouts, and mixes two
  groupings in one column. Rejected for a separate nullable column.
- **A server table for likes** `exercise_reactions(user_id, exercise_id, reaction, updated_at)` with
  own-row RLS. Specified enough to build later; rejected now for having no consumer (P-08, Q-4).
- **Taking `per_side` into BEP1.** Rejected: it either duplicates RFC-0001 or edits published releases
  (P-07).

## Rollout, migration and rollback/forward fix

### F. Migration order

All in one BEP1 branch, applied to development with `supabase db push` and proven with
`supabase db reset --linked --include-seed` (ADR-0006), each with a header stating its rollback note:

1. **M1 `<ts>_body_measurements_local_day.sql`** — column, backfill, duplicate guard, not null, unique
   index, trigger function and trigger, private revoke sweep.
2. **M2 `<ts>_profile_week_start.sql`** — column with default and check, column grants,
   `create or replace view public.metrics_weekly_goal` (same columns), grants re-stated.
3. **M3 `<ts>_metrics_best_streak.sql`** — the function, revoke/grant.
4. **M4 `<ts>_free_workout_area.sql`** — enum, listing column, the replaced import function; then
   `programs.mjs` and the regenerated `030_free_workout_listings.sql` in the same commit.

M1–M4 are independent of each other; the order only keeps review simple. None edits an applied
migration.

### Rollback / forward fix

- **M1:** if the unique key causes a problem, a corrective migration drops
  `body_measurements_user_local_date_uidx` (the column can stay). Never drop rows to fix a duplicate; the
  migration refuses instead (§C.1). Reverting the trigger means a client must then send nothing new, so
  the corrective migration also drops `not null`.
- **M2:** setting every `week_starts_on` back to 1 restores 1.1.0's numbers with no schema change; the
  column is never dropped once clients write it.
- **M3:** `drop function public.metrics_best_streak()` is safe; the client falls back to RP4-D03's local
  figure (kept until BEP1c lands, then removed).
- **M4:** clearing `area` (an import with no areas) hides the tabs; the enum and column stay. A broken
  import function gets a corrective migration restoring `20261022210002`'s body.
- Contract bumps are additive; a client that does not read the new fields keeps working.

## Test and observability plan

### G. pgTAP (new file `backend/supabase/tests/database/2100_parity_server.sql`, rows `T-218`…)

Body measurements (P-01):

| Row | Case | Kind |
|---|---|---|
| T-218 | Permanent user A with an in-force health notice upserts today's weight: one row, `local_date` = today in A's profile timezone | positive |
| T-219 | A logs height the same day with `on conflict (user_id, local_date)` naming only `height_m`: still one row, weight kept, height set | positive |
| T-220 | Identical replay of T-218: one row, same values, same `id` | positive (idempotency) |
| T-221 | `measured_at` 22:30 UTC with profile `Asia/Riyadh` lands on the next local date; `Europe/London` on the same date | positive |
| T-222 | A sends `local_date` in an insert or update → `42501` | negative |
| T-223 | A guest (`is_anonymous` true) inserts, updates, selects → `42501` / zero rows | negative |
| T-224 | A withdraws the health notice: insert and conflict update → `42501`; A's earlier rows are already destroyed (count returned by `change_consent`); after renewal, writes succeed again | negative + positive |
| T-225 | User B reads, updates, deletes A's rows → zero rows; B inserts with `user_id = A` → `42501` | negative (cross-user) |
| T-226 | `measured_at` 11 minutes in the future or before 2000 → `INVALID_ARGUMENT` (`measured_at`); patching both measurements to null → `23514`; deleting own row without a health notice succeeds | negative + positive |
| T-227 | `export_my_data` returns `local_date` on A's measurements and nothing of B's; `delete_training_history` deletes them and reports the count | positive |
| T-228 | M1 duplicate guard: a fixture with two same-day rows makes the guard block raise (run in a savepoint) | negative |

Best streak (P-02):

| Row | Case | Kind |
|---|---|---|
| T-229 | No history → `0, null, 0, today` | positive |
| T-230 | Vector set shared with the current streak: an enrolment run of 5 trained days, a scheduled miss, then 3 trained days → best 5, current 3; rest days inside the span neither count nor break | positive |
| T-231 | Free-only training (M2): two untrained days do not break, three do; best and current match the hand-computed values; `current_streak_days = metrics_current_streak().streak_days` for every vector | positive |
| T-232 | Anonymous call → `AUTH_REQUIRED`; B's sessions never change A's result | negative |

Weekly goal (P-13):

| Row | Case | Kind |
|---|---|---|
| T-233 | `week_starts_on = 6` (Saturday): sessions on Saturday and Friday of one week count in the same week; default 1 reproduces the existing S17 rows unchanged | positive |
| T-234 | `week_starts_on` 0 or 8 → `23514`; B cannot update A's value (zero rows) | negative |

Areas (P-04):

| Row | Case | Kind |
|---|---|---|
| T-235 | `authenticated` reads `area` on listed rows; `anon` → `42501`; an `authenticated` insert or update → `42501` | positive + negative |
| T-236 | The import accepts the five areas and null, refuses `"glutes"` with `CONTENT_IMPORT_INVALID`, reports `updated` when only the area changes, and the dry run writes nothing | positive + negative |
| T-237 | `P-002` gains `metrics_best_streak`; `P-004`, `P-005` and `T-184` counts are unchanged | invariant |

The existing guest and SB3c rows (T-142, the 2000-series) stay green unchanged.

### Other checks

- `node backend/scripts/programs.mjs check` and `build` (new listings digest recorded);
  `node backend/scripts/catalog.mjs check` unchanged.
- `supabase db lint` and `supabase db advisors` clean (no new policy is added, so `auth_rls_initplan`
  has nothing new to report).
- Every contract example executed against development with a synthetic user, results recorded in the
  contract change log.
- Observability: none new; the existing PostgREST logs show `409`/`42501` rates on
  `body_measurements`, which BEP1c's error mapping keeps distinguishable (offline, not allowed,
  invalid).

## Open questions and decision

### H. Open questions (with recommended answers)

| # | Question | For | Recommended answer |
|---|---|---|---|
| Q-1 | Accept the decisions in §B (server P-01, P-02, P-04, P-13; contract-only P-03, P-05, P-06; device-only P-08, P-09, P-10, P-14, P-15, P-16; not needed P-11, P-12, P-17, P-18; P-07 to RFC-0001)? | coordinator | **Yes.** |
| Q-2 | Five areas now or the seven 1.8.0 areas? | coordinator | **Five**, matching CNT1's content; append `forearm` and `glute` with their content (RFC-0003 §3 rule). |
| Q-3 | Best streak computed on read, or cached? | backend | **On read**; revisit only if the 1 100-day measurement exceeds 200 ms. |
| Q-4 | Store likes/dislikes on the server? | owner | **No** until a feature reads them; the notice lists them as device-only. |
| Q-5 | Which weight does a history row's calorie estimate use? | coordinator, privacy | **The latest weight with `local_date` ≤ the session's `finished_local_date`**; none → "—". The result screen uses the latest weight at that moment, which is the same value unless the user later edits that day. |
| Q-6 | Upload device-only weight/height of a permanent user (or an upgraded guest) once the health notice is in force? | privacy, owner | **Yes, silently and once**, then drop the device copy: the user already consented to body data under the notice; keeping two sources breaks rule 4 of RFC-0006 §B.4. |
| Q-7 | RFC-0001 §D's snapshot version | backend | **3**, because FB1 already uses 2; record it in RFC-0001 when it is next revised. |
| Q-8 | Should the best-streak rule be M2 (as current) rather than RP4-D03's "consecutive calendar days"? | owner | **M2**, so best ≥ current always and one definition is explained everywhere. |
| Q-9 | Default first day of the week for existing and new users | coordinator | Column default **1 (Monday)** keeps existing numbers; onboarding writes the locale's first day (Saturday for Arabic) as RP5 already defaults it. |
| Q-10 | Split server and client work? | coordinator | **Yes**: BEP1 (backend, local, database) then BEP1c (frontend, cloud) on the accepted contracts (AGENTS.md: only an integration session changes both lanes). |

### I. Bounded implementation briefs

#### I.1 BEP1 (backend, local, database)

- **Objective:** implement §C.1–§C.4 (M1–M4) with pgTAP T-218…T-237 and the contract bumps in §D.
- **Non-goals:** any `frontend/` change; `per_side`; likes; profile fields other than `week_starts_on`;
  stored calories; new content.
- **Allowed paths:** `backend/supabase/migrations/` (four new files), `backend/supabase/tests/database/
  2100_parity_server.sql`, `backend/scripts/programs.mjs`, `backend/supabase/seed/030_free_workout_listings.sql`
  (generated), `contracts/backend/{data-access,metrics,data-export,error-codes}.v1.md`, `contracts/README.md`,
  `docs/architecture/{DATA_MODEL,ACCESS_MATRIX,THREAT_MODEL}.md`, `docs/handoffs/**`, `docs/STATUS.md`.
  About 14 files.
- **Depends on:** this RFC `Accepted` with Q-1, Q-2, Q-3, Q-9 answered; main at or after the merge of
  DOC5.
- **Acceptance criteria:**
  1. M1–M4 apply on a fresh `supabase db reset --linked --include-seed` and on development with
     `supabase db push`; no applied migration edited.
  2. T-218…T-237 pass; the full pgTAP suite passes; `db lint` and `db advisors` show no new finding.
  3. `programs.mjs check` passes with the new listings digest; the CNT2 listing import (dry run, then
     real) sets the 15 areas on development.
  4. Every contract example of §D executed against development with a synthetic user's JWT, the
     responses recorded; contract versions and the change log updated.
  5. `P-002`/`P-004`/`P-005`/`T-184` documented values updated in ACCESS_MATRIX.
- **Verification commands:** `supabase db reset --linked --include-seed`; `supabase test db`;
  `supabase db lint`; `supabase db advisors`; `node backend/scripts/programs.mjs check`;
  `node backend/scripts/catalog.mjs check`; `pwsh docs/delivery/verify-governance.ps1`;
  `git diff --check`.

#### I.2 BEP1c (frontend, cloud, after BEP1 merges)

- **Objective:** connect the client to §D: a `SupabaseBodyMetricsSource` (and mock) behind
  `bodyMetricsSourceProvider`, gated on a permanent account with an in-force health notice; RP3's result
  card and RP5's rulers write through it; the device-to-server copy (Q-6); the history select and
  calories per Q-5; the listing `area` and exercise count; `metrics_best_streak()` replacing
  `bestStreakDays` for signed-in users; `week_starts_on` in onboarding and Settings; the withdrawal wipe
  and the export summary's `device` section (§E).
- **Allowed paths:** `frontend/lib/features/{progress,workout,profile,onboarding,discover,privacy}/**`,
  `frontend/lib/core/backend/**`, `frontend/lib/core/mocks/**`, an `bep1c` `.arb` block, their tests and
  integration test, `docs/design/UI_CONTRACT.md` (own lines), `docs/handoffs/**`, `docs/STATUS.md`.
- **Verification:** the standard Flutter gates; goldens rendered on Windows by the coordinator;
  integration test awaiting device (DV3).

### Decision

**Accepted** 2026-10-24 by the coordinator under the owner's delegation, decision **D-049**: Q-1..Q-10 take the recommended answers in §H. One change to §I.1: BEP1 does not run `supabase db reset --linked` (standing host rule); it pushes to development (dry-run first) and runs the full pgTAP suite there.
