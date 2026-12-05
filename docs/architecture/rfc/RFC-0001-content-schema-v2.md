# RFC-0001: Content schema for the coach-reviewed library

- Status: **Accepted** 2026-10-29 by the coordinator under the owner's delegation (D-056 through RFC-0009 Q-1, with the four §C.1 amendments; RFC-0001 Q-1..Q-4 recommended answers); coach and physiotherapist answers stay provisional until their reviews
- Proposed: 2026-10-16 (SC1)
- Author/owner: SC1 backend/content session; accountable owner is the product owner
- Reviewers: technical lead (backend), frontend lead (data-access and player impact), owner
- Deadline: before the first content-expansion session (CONTENT_PLAN_V2 phase 1) starts
- Affected sessions/modules: backend catalog and program import, `contracts/backend/data-access.v1.md`,
  `contracts/backend/rpc-workout-runtime.v1.md`, frontend catalog, workout player and mock backend,
  the SF4/SF4i media pipeline

## Problem and non-goals

The coach audit (`audit-2026-10/01-coach.md`, 2026-10-16) scored the training content 3/10. SC1
corrected what the current schema can express (`backend/content/*.v1.json` 1.1.0,
`docs/architecture/DATA_MODEL.md` SC1-D01..D06). The rest needs schema the database does not have:

1. **No exercise tags.** The catalog cannot say that an exercise is high impact, loud, needs two
   metres of floor, works one side at a time, loads the knee, or is unsuitable in pregnancy. A
   "no jumping / quiet / knee-friendly" filter, which the audit makes a launch requirement, has
   nothing to filter on.
2. **Untyped alternatives.** `exercise_alternatives` is an ordered list of exercises. The player
   cannot tell an easier version from a harder one or from a no-equipment swap, so it cannot
   offer "too hard / it hurts / I don't have the equipment" (audit §5.2 #6) or a progression
   ladder (audit §3.6 rule 4).
3. **Eleven muscle codes.** No `obliques`, `hip_flexors`, `adductors` or `glute_medius`, and `back`
   does not distinguish the lats from the upper back. The dead bug has no correct secondary muscle
   today, and "waist" and "side glutes" programmes cannot be tagged.
4. **No per-side or effort on a prescription.** `workout_items` cannot say "10 per leg" or "stop
   two reps short (RPE 8)". SC1 states per-side in the instruction text and keeps an interim
   `PER_SIDE` list in `backend/scripts/programs.mjs`; the player cannot announce "switch sides".
5. **One image per exercise.** The publish rule requires exactly one `primary_image`. The
   production plan needs a looping video, a poster frame and a thumbnail, each in a male and a
   female model variant (audit §4.2).

Non-goals:

- No user-side health data. Asking a user whether she is pregnant, or about injuries (PAR-Q+),
  is a privacy decision under PDPL and needs its own RFC. `pregnancy_safe` here is a property of
  an exercise, written by a reviewer, never a property of a user.
- No adaptive progression engine. Typed relations make one possible later; this RFC only stores
  them.
- No audio cues, muscle-map rendering, or video player. Those are frontend and media work that
  read the fields below.
- No new content. CONTENT_PLAN_V2 specifies the library; this RFC specifies where it is stored.

## User and system impact

- Users get filters that matter at home (no jumping, quiet, small space, no equipment), honest
  "switch sides" prompts, a substitution sheet grouped by reason, and a model that looks like
  them.
- Editors get validation: the import refuses an exercise without tags, a one-sided exercise
  without `per_side`, a regression that points at a harder exercise, or a release without a
  poster.
- Published releases stay immutable (ADR-0003). Every new field lives on the release or its
  children, so changing a tag is a new release, not an edit.

## Proposed design

### A. Exercise tags (on `exercise_releases`)

| Column | Type | Rule |
|---|---|---|
| `impact` | new enum `public.impact_level` (`none`, `low`, `high`) | not null; `high` = both feet leave the floor |
| `noise` | new enum `public.noise_level` (`quiet`, `moderate`, `loud`) | not null; `loud` = audible to a downstairs neighbour |
| `space` | new enum `public.space_need` (`mat`, `two_metres`, `large`) | not null |
| `per_side` | `boolean` | not null default `false`; true = the target is done on each side |
| `pregnancy_safe` | `boolean` | **nullable**; `null` = not reviewed. Only a physiotherapist review may set `true`/`false`; the import refuses a non-null value without a `physio_reviewed_by` provenance entry (section F) |

Joint load is a child table, because an exercise can stress several joints and filtering needs an
index:

```sql
create type public.joint_area as enum ('knee', 'hip', 'ankle', 'lower_back', 'shoulder', 'wrist', 'neck');
create table public.exercise_joint_loads (
  exercise_release_id uuid not null references public.exercise_releases (id) on delete cascade,
  joint public.joint_area not null,
  primary key (exercise_release_id, joint)
);
create index exercise_joint_loads_joint_idx on public.exercise_joint_loads (joint);
```

An empty set means "no notable joint stress", so the knee-friendly filter is
`not exists (... joint = 'knee')`.

### B. Typed progression relations (replacing untyped alternatives)

```sql
create type public.exercise_relation_kind as enum
  ('regression', 'progression', 'no_equipment_swap', 'joint_friendly_swap');
create table public.exercise_relations (
  exercise_release_id uuid not null references public.exercise_releases (id) on delete cascade,
  relation_kind public.exercise_relation_kind not null,
  related_exercise_id uuid not null references public.exercises (id) on delete restrict,
  sort_order smallint not null check (sort_order >= 1),
  primary key (exercise_release_id, relation_kind, related_exercise_id),
  unique (exercise_release_id, relation_kind, sort_order)
);
create index exercise_relations_related_idx on public.exercise_relations (related_exercise_id);
```

- A pair may carry several kinds (a wall sit is both a `regression` and a `joint_friendly_swap`
  of a squat).
- Import rules: no self-reference (`ALTERNATIVE_INVALID`, as today); every related exercise has a
  published release in the same payload or database; a `regression` may not point at a higher
  `difficulty` and a `progression` at a lower one; a `no_equipment_swap` must have no `required`
  equipment.
- **Compatibility.** `exercise_alternatives` stays, written only by the import as the distinct
  union of the release's relations ordered by kind then `sort_order`. `start_workout`'s
  `SUBSTITUTION_INVALID` rule and the data-access 1.0.x alternatives embed keep working unchanged.
  The table is dropped only by a later data-access major version, after the client reads
  `exercise_relations`.

### C. Expanded muscle codes (reference data)

Insert, with Arabic and English labels, `obliques` (عضلات الخصر الجانبية), `hip_flexors` (عضلات ثني
الورك), `adductors` (العضلات المقرّبة), `glute_medius` (الألوية الوسطى), `lats` (العضلة الظهرية
العريضة), `upper_back` (أعلى الظهر) and `lower_back` (أسفل الظهر). `back` is kept for releases that
already reference it and is marked inactive once no published release uses it, so the import
refuses it for new content (the existing inactive-code rule, S04-D18). A deprecated code is never
deleted (`on delete restrict` from `exercise_muscles`).

### D. Per-side and effort on workout items

```sql
alter table public.workout_items
  add column per_side boolean not null default false,
  add column target_rpe smallint check (target_rpe is null or target_rpe between 1 and 10);
```

- `per_side` on the item is authoritative for the prescription. The import refuses an item whose
  `per_side` differs from its exercise's `per_side` unless the item names `per_side_override`
  in the authoring file, so "alternating" prescriptions are a deliberate choice.
- `target_rpe` is the effort ceiling ("stop at 8/10"). RIR is not stored separately; the client
  may display RPE as "≈ 10 − RPE reps in reserve".
- Both fields enter the session snapshot: `session_exercises.prescription.item` gains `per_side`
  and `target_rpe` and `snapshot_version` becomes 2. Version-1 snapshots stay valid and read as
  `per_side = false`, `target_rpe = null`.
- `programs.mjs`'s interim `PER_SIDE` list is deleted and the duration rule reads `per_side`.

### E. Media: looping video, poster, thumbnail, two model variants

```sql
alter type public.media_role add value 'poster';
create type public.media_model_variant as enum ('neutral', 'male', 'female');
alter table public.exercise_media
  add column model_variant public.media_model_variant not null default 'neutral',
  drop constraint exercise_media_pkey,
  add primary key (exercise_release_id, model_variant, media_role);
```

- `primary_video` is the seamless 4-8 s loop (MP4 H.264, 1:1, at most 1 MB, audit §4.2);
  `poster` is the start-position frame (512 px WebP/JPEG) shown before the video loads and when
  offline; `thumbnail` is 256 px for lists. `primary_image` remains during the transition.
- `neutral` covers development placeholders and any asset that shows no model.
- `object_path` gains a variant segment:
  `exercises/<slug>/<release_number>/<variant>/<media_role>.<ext>`. Migration
  `media_assets_object_path_convention_ck` is replaced (drop and re-add in a new forward
  migration) to accept both the old and the new pattern; the Storage read policy is unchanged
  because it resolves the object through `media_assets`.
- New publish precondition, replacing "exactly one `primary_image`": the release has a `poster`
  (or, during the transition, a `primary_image`) for at least one variant, and every variant that
  has a `primary_video` also has a `poster`. Development keeps one `neutral` placeholder.
- The viewer's variant preference is stored **on the device only** in this RFC. A server-side
  preference, or deriving it from a gender answer, waits for the D-022 product decision.

### F. Smaller translation and provenance fields (same migration, optional)

- `exercise_translations.common_mistakes text[] not null default '{}'` (at most 5) and
  `search_aliases text[] not null default '{}'` (at most 5; "بيرد دوق", "لانجز"), both covered by
  the locale-parity check.
- Provenance gains `coach_reviewed_by`/`coach_reviewed_at` and `physio_reviewed_by`/
  `physio_reviewed_at` on `exercise_translations` (or a release-level review row in
  `private.release_events`), so "AI-drafted, not yet reviewed" is visible in data, not only in a
  note. The import refuses to publish outside development without `coach_reviewed_by`.

## Data, contracts and compatibility

- All changes are additive except the `exercise_media` primary key, which is widened.
- `data-access.v1.md` 1.1.0 (additive): the exercise read embeds `impact`, `noise`, `space`,
  `per_side`, `pregnancy_safe`, `exercise_joint_loads(joint)`,
  `exercise_relations(relation_kind, sort_order, related_exercise_id)` and
  `exercise_media(model_variant, media_role, ...)`; the workout read carries `per_side` and
  `target_rpe` on items. Filter examples: `impact=neq.high`, `noise=eq.quiet`, an anti-join for
  knee load. The `exercise_media` embed gains a `model_variant` column, so a 1.0.x client that
  assumes one row per role must filter `model_variant=eq.neutral` or pick its variant.
- `rpc-workout-runtime.v1.md` 1.1.0 (additive): prescription snapshot version 2.
- The content files move to a new authoring format (`exercise-catalog.v2.json`,
  `program-catalog.v2.json`, content_version 2.0.0) because tags and relations are required
  fields, not optional ones. The v1 files are kept until the v2 import has published.
- Both import functions' canonical fingerprints add the new fields, so a v1 release with no tags
  and a v2 release with tags never compare equal.

## Security, privacy and abuse

- Every new table enables RLS with a select policy that mirrors
  `exercise_alternatives_select_released` (visible when the parent release is not a draft), and
  no insert/update/delete grant to `anon` or `authenticated`. Writes happen only through the
  private import functions as a trusted admin (S04-D02, ADR-0002).
- New child tables join `private.child_release_status()` and get the `guard_release_child`
  trigger, so they are immutable once the release is published.
- `pregnancy_safe` and `exercise_joint_loads` describe exercises, not people. Nothing in this RFC
  stores a user's health, pregnancy, injury or gender. Filtering on a user's own condition is
  done on the device from a local answer, or waits for the PAR-Q privacy RFC.
- Media rights: every new `azm_proprietary` asset still needs a `rights_reference` (S11-D06), and
  model-release paperwork is recorded against it.

## Alternatives

- **Tags as JSONB on the release.** Rejected: AGENTS.md reserves JSONB for snapshots and external
  payloads, and filters would not be indexable or type-checked.
- **`joint_stress` as an enum array column.** Workable and smaller, but inconsistent with
  muscles and equipment, which are child tables with the same guard and fingerprint pattern.
- **A `relation_kind` column on `exercise_alternatives`.** Rejected: its primary key allows one
  row per pair, so a pair could not be both a regression and a joint-friendly swap, and changing
  the key would break the existing substitution rule and contract in one step.
- **Variant as a separate `media_assets` column.** Rejected: an asset is a file; which model it
  shows matters only in the context of the release that uses it.

## Rollout, migration and rollback/forward fix

1. One backend session (after acceptance): forward migrations for A-F in order (enums and
   reference data; release columns and child tables with RLS, guards and indexes; workout item
   columns; media variant and object-path check), the import function changes, `catalog.mjs`/
   `programs.mjs` v2 validation, and pgTAP tests. Applied to development with `supabase db push`
   and proven with `supabase db reset --linked --include-seed` (ADR-0006).
2. The release columns get defaults only long enough to backfill the 1.1.0 rows
   (`impact`/`noise`/`space` from a reviewed mapping table in the migration, `per_side` from the
   current `PER_SIDE` list); the defaults are then dropped so new content must state them.
3. Contract bumps (data-access 1.1.0, rpc-workout-runtime 1.1.0) reviewed by frontend and
   backend, then a frontend session updates the mock backend and reads the new fields.
4. Content v2.0.0 is imported only after the coach and physiotherapist sign-off recorded in
   CONTENT_PLAN_V2.

Rollback is forward-fix, as for every migration here: no applied migration is edited. Because the
change is additive, a broken client is fixed by not reading the new fields; a broken migration is
followed by a corrective one. The only non-additive step, the `exercise_media` key, is reversible
while every row is `neutral` (re-create the old key); once a second variant is published it is
reversed only by retiring those releases through a new release, never by deleting rows.

## Test and observability plan

pgTAP, positive and negative for every new object:

- RLS: `anon`/`authenticated` can read tags, joint loads and relations of a published release and
  cannot read them for a draft; neither role can insert, update or delete.
- Guards: editing a tag, joint load, relation, item `per_side`/`target_rpe` or media variant of a
  published release raises `RELEASE_IMMUTABLE`.
- Import: refuses a missing tag, an inactive muscle code, a self or dangling relation, a
  regression pointing at a harder exercise, a `no_equipment_swap` with required equipment, a
  per-side mismatch without override, a `pregnancy_safe` value without physio provenance, and a
  release without a poster outside development; re-import of an unchanged v2 payload is skipped.
- Compatibility: `exercise_alternatives` equals the distinct union of relations; `start_workout`
  accepts a substitution that is any relation kind and refuses one that is none; a version-1
  snapshot still decodes.
- Supabase Security and Performance advisors clean after the migration.

## Open questions and decision

1. Is a third model variant (`female_covered`, hijab) needed at launch, or is modest wear for the
   `female` variant enough? (Owner; the audit recommends offering it.)
2. Should `pregnancy_safe` be a three-state enum (`suitable`, `modify`, `avoid`) instead of a
   nullable boolean? (Physiotherapist.)
3. Is RPE (1-10) the right effort scale for this audience, or a three-face "easy / right / hard"
   scale mapped to RPE ranges? (Coach, product.)
4. Is `back` retired or kept as a parent code for filters? (Backend, frontend.)

Decision: pending. Implementation must not start until this RFC is `Accepted` by the owner and
reviewed by the frontend and backend leads (AGENTS.md: schema changes need an accepted RFC).
