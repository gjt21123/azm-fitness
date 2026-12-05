# Frozen launch content

> **Since CNT6 (RFC-0009 Q-13) the v1 exercise files are retired.** The format-v2 shards in `exercises/` and `programs/`
> are the only authored source of the seeds; `catalog.mjs` and `programs.mjs` `check`/`build` validate and render
> them (see "Format v2" below). `exercise-catalog.v1.json` stays as the frozen 1.1.0 baseline: rule 2 pins the ids of
> the `core-1-1` conversion to it and its `media`/`provenance` block feeds the renderer, but it is no longer rendered
> and is not edited. `custom-library.v1.json` is a frozen 1.0.0 record that nothing reads; the library seed is written
> from the shards (RFC-0009 §B.5). `program-catalog.v1.json` is the frozen 1.3.0 base that the programme shards extend.
> The sections below that describe editing the v1 files are history.

`exercise-catalog.v1.json` is the frozen D-010 launch list: about 30 exercises, each with approved
Arabic and English copy, muscles, equipment, alternatives and media metadata. It is the reviewable
artefact — a reviewer reads this file, not a database — and it is the only place the content is
authored. Nothing here is edited in Supabase Studio, and nothing reaches a database except through
the reviewed import.

`program-catalog.v1.json` (S14) is the second half of the D-010 list: the launch workouts and
programs built from those exercises. Eleven workouts (warm-up, main and cool-down blocks; straight
sets and circuits) and six programs covering all four goals and all three difficulties, each with
approved Arabic and English copy. Every item names an exercise by slug from the exercise list;
block and item order is the array order; every week of a program carries exactly
`sessions_per_week` days (since DR13, a programme listed as `day_list` may end on a short week instead; see below). `full-body-a`, `full-body-b` and `home-start` keep the ids the S06 seed
gave them, so the pgTAP fixtures and the S05 contract fixtures keep resolving. The same rules below
apply, with `programs.mjs` in place of `catalog.mjs` and `private.import_program_catalog()`
(migration 14) in place of the exercise import; the generated file is
`backend/supabase/seed/020_programs_workouts.sql`, which runs after the exercise import because
every item must resolve to a published exercise release.

**Version 1.1.0 (SC1, 2026-10-16)** applies the coach-audit corrections to both files: copy, cues,
equipment swaps (wall/counter, stair, sofa instead of chair and bench), same-pattern alternatives,
real warm-up sequences, low-effort cool-downs, timed mountain climbers and recipe-derived durations.
It is an edit of the source with a `content_version` bump, not a new file, because no database
outside development ever held 1.0.0 and development is rebuilt by `supabase db reset --linked`
(see `docs/architecture/DATA_MODEL.md` SC1-D01). The content is still AI-drafted and needs a
certified coach and a physiotherapist to sign it off before production
(`docs/product/CONTENT_PLAN_V2.md`). The schema the expansion needs is
[RFC-0001](../../docs/architecture/rfc/RFC-0001-content-schema-v2.md).

**Version 1.2.0 (SE1b, 2026-10-21)** gates the four Premium programmes of ADR-0009 §3
(`fat-loss-circuits`, `dumbbell-strength`, `endurance-builder`, `advanced-conditioning`) with
`"entitlement": "premium"`; `home-start` and `bodyweight-foundations` stay free. Nothing else changed.
On development the import retired release 1 of each and published release 2 with the requirement, so
users enrolled in release 1 keep it (grandfathering, ADR-0009 §1). See `docs/architecture/DATA_MODEL.md`
SE1b-D01..D05.

`free-workouts.v1.json` (FW1, RFC-0003 / D-036) lists the published workouts a user may start outside any
programme, by focus and level, with their free/Premium requirement. `programs.mjs` validates it and renders
`backend/supabase/seed/030_free_workout_listings.sql`.

`custom-library.v1.json` (CW1a, RFC-0008 / D-052, content 1.0.0, **unapproved — coach review pending**) is the
allow-list a user may build a custom workout from: 29 of the 30 exercises (`kettlebell-swing` excluded, RFC-0008
§B.5 / Q-4), each with a `library_kind` (`jumping-jack` and `high-knees` are `warmup`, the rest `training`; no stretch
exists yet), a default target (`x10` reps, `00:20` holds, `00:30` cardio; `pull-up` 5, `calf-raise` 15) and an optional
`recommended_rank` (six beginner, equipment-free entries). `catalog.mjs` validates it against the exercise list and
renders `backend/supabase/seed/040_custom_library.sql`. Adding an exercise to the library is a content import after
coach review and media (D-046/ART1), not a code change; removing one unlists it.

**Version 1.3.0 of the programme list and 1.1.0 of the listings (CNT1, 2026-10-23, D-043 parity): unapproved — coach
review pending.** Everything below was drafted by AI from the existing 30 exercises only. A certified coach (and the
physiotherapist for the challenges) must sign it off before staging or production, and the owner may still change any
of it. Existing entries did not change, so the import publishes only the new ones.

- **Two 4-week challenges** (`full-body-challenge`, `lower-body-challenge`): `general_fitness`, `beginner`, free
  (no `entitlement`, D-044). A challenge is 4 weeks × 7 days with 5 sessions a week and rest on days 4 and 7 (rest days
  are absent rows). Workout A runs on days 1, 3 and 6, workout B on days 2 and 5. Progression comes from separate
  week-specific workouts (`challenge-full-body-w1-a` … `challenge-lower-body-w4-b`, 16 in all), never from editing a
  published one: W1 learn; W2 one more round or set and longer targets; W3 shorter rests and the next exercise on the
  ladder (knee push-up, mountain climber, forward lunge, step-up, hip thrust); W4 the peak week. W4 is not the deload
  of CONTENT_PLAN_V2 rule 3, because D-043 asks for weeks 2–4 to be harder than week 1. The coach decides.
- **Fifteen level × area workouts** (`abs-*`, `chest-*`, `arm-*`, `leg-*`, `shoulder-back-*` × `beginner`,
  `intermediate`, `advanced`), listed free in `free-workouts.v1.json`. `public.workout_focus` has only the five
  RFC-0003 values, and adding values needs a migration and a client change. So each listing maps its area: abs →
  `core`, leg → `lower_body`, chest/arm/shoulder & back → `upper_body`. The reference area is kept in a JSON-only
  `area` field, which is not imported. `abs-advanced`, `chest-advanced` and `leg-advanced` carry a `level_reason`:
  the catalog has no advanced equipment-free core, push or leg exercise, so their level comes from volume and density.
  The arm and shoulder & back workouts need dumbbells, a band or a pull-up bar, because the catalog has no
  equipment-free arm or shoulder exercise.
- **Missing exercises for the coach and media** (none was invented; slugs follow CONTENT_PLAN_V2 §3.2 where it names
  them):
  - Real cool-downs: `childs-pose`, `sphinx-stretch`, `supine-hamstring-stretch`, `standing-quad-stretch`,
    `kneeling-hip-flexor-stretch`, `figure-four-glute-stretch`, `doorway-chest-stretch`, `wall-calf-stretch`,
    `diaphragmatic-breathing`, plus a triceps stretch and a cross-body shoulder stretch (not in the plan).
  - Mobility warm-ups: `arm-circles`, `cat-cow`, `leg-swings`, `march-in-place`, `torso-twist`, `inchworm`.
  - Abs: `knee-plank`, `knee-side-plank`, `reverse-crunch`, `bicycle-crunch`, `plank-shoulder-taps`, and an advanced
    core exercise such as a hollow-body hold or V-up (not in the plan).
  - Chest: `wall-push-up`, `diamond-push-up`, and an advanced push such as a decline or archer push-up (not in the
    plan).
  - Equipment-free arms: a sofa triceps dip (not in the plan), `diamond-push-up`, `pike-push-up`, `towel-door-row`.
  - Equipment-free shoulders & back: `pike-push-up`, `prone-y-t-w`, `reverse-snow-angel`, `towel-door-row`.
  - Legs and glutes: `sumo-squat`, `split-squat`, `bulgarian-split-squat`, `lateral-lunge`, `single-leg-glute-bridge`,
    `single-leg-rdl`, `clamshell`, `side-lying-leg-raise`, `donkey-kick`, `fire-hydrant`, `jump-squat`.
  - Cardio and no-jump swaps: `step-jack`, `half-burpee`, `burpee`.

## Format v2 exercise shards (CNT4a, RFC-0009 §D; content 2.0.0, unapproved)

`exercises/*.v2.json` is the v2 exercise catalog ([RFC-0009](../../docs/architecture/rfc/RFC-0009-content-parity-at-scale.md)
§D.1, RFC-0001 as amended by D-056). Each authoring row owns one shard and an id block, so rows author in parallel
without touching each other's files:

| Shard | Row | Block (`ex-NNNN`) | Planned new entries |
|---|---|---|---|
| `core-1-1` | CNT4a | 0001–0999 | the 30 of content 1.1.0, converted; ids unchanged |
| `abs` | CNT4a | 1001–1999 | 50 |
| `chest` | CNT4b | 2001–2999 | 44 |
| `back` | CNT4c | 3001–3999 | 44 |
| `arm` | CNT4d | 4001–4999 | 46 (≥ 12 equipment-free) |
| `shoulder` | CNT4e | 5001–5999 | 46 (≥ 15 equipment-free, a neck warm-up) |
| `leg` | CNT4f | 6001–6999 | 46 |
| `glute-fullbody` | CNT4g | 7001–7999 | 44 |

- **Ids.** `media_key` is `ex-NNNN` and never changes; the three ids are `60`/`61`/`62` + `000000-0000-4000-8000-00000000NNNN`
  with the same `NNNN`. The next free number in a block is the highest one used plus one; numbers are never reused.
- **Fields.** As RFC-0009 §D.1, plus `hold` (`true` for a static hold; a hold is never a `warmup` and defaults to
  seconds; since CNT8/D-058 also imported as `exercise_releases.hold`) and the optional `library_exclusion` (the
  written reason an exercise is kept out of the custom library, RFC-0009 §B.5; `kettlebell-swing` carries RFC-0008
  Q-4's). Both `defaults.reps` and `defaults.seconds` are always set. `review.physio_required` is `true` for every
  entry with a joint load, every `back` entry and every neck entry.
- **Relations to exercises not authored yet** go to `pending_relations` as `{"kind", "slug", "row"}`: a warning, not
  imported until the target exists. The row that authors the target moves it into `relations` (the warning says so).
- **Text.** AZM's own words in both locales: 3–5 steps, 2–4 cues, 1 breathing cue, 2–3 common mistakes (the same
  counts in `ar` and `en`), up to 5 aliases per locale (their counts may differ). A one-sided entry ends its last step
  with «لكل جهة/ساق/ذراع» / "per side/leg/arm". No Latin letters in Arabic other than unit symbols. Neutral verbal-noun
  Arabic until D-022 decides gendered imperatives; the 1.1.0 copy in `core-1-1` is kept as it was.
- **Review.** Every entry and shard is `unapproved`; only the import row (CNT6) writes reviewer names (RFC-0009 §E).
- **Build.** `catalog.mjs build` (the same as `build-v2`) renders seed 010 (every shard entry, content 2.0.0), seed 040
  (the library 2.0.0, every entry without a `library_exclusion`) and `tests/database/001_content_counts.sql`; `check`
  runs rules 1–7 and fails when a committed file differs from that render (CNT6). Authoring rows commit the shard and
  the re-rendered files together.

```bash
node backend/scripts/catalog.mjs check              # v2 rules 1-7, the count table, then the committed seeds match the render
node backend/scripts/catalog.mjs check --strict     # the same, with rule 6 quota warnings failing
node backend/scripts/catalog.mjs check --fixtures   # each backend/scripts/fixtures/v2/cases/*.json fails its own rule only
```

Every v2 problem names its RFC-0009 §D.2 rule: 1 structure, 2 uniqueness across shards (slugs, ids, media keys,
normalized names per locale, recommended ranks; a v1 slug keeps its v1 ids), 3 id blocks, 4 relation integrity
(targets exist, no self, a regression is not harder and a progression not easier, a no-equipment swap needs no
equipment, no progression cycle, every v1 alternative survives in some kind), 5 no copied text (no authored string
contains a UI string of 25+ characters from `docs/design/reference-ui/` (private, not published), after normalisation; review
still checks steps), 6 the count table and quota warnings, 7 safety (high impact has a non-high swap or regression,
per-side wording, no static hold as a warm-up, `pregnancy_safe` null, the physiotherapist flags).

## Format v2 programmes, listings, sections and topics (CNT5a–d, CNT6; RFC-0009 §B–§D; content 2.0.0, unapproved)

`programs.mjs` merges `program-catalog.v1.json` (the 1.3.0 base) with every `programs/*.v2.json` shard and renders four
seeds; `check` validates the merged content and fails when a committed seed differs from the render, `build` (the same
as `build-v2`) writes them.

- **Programme shards** (`programs/cnt5a..cnt5d.v2.json`, one per authoring row, ids in the row's block such as
  `00005b…`): header `format: 2`, `shard`, `row`, `content_version` (every shard the same; the merged catalog takes it),
  `review`, `change_note`, `notes`, an empty `entries` array, and `workouts` / `programs` in the v1 shape (blocks,
  items with optional `per_side`, `per_side_override` and `target_rpe`, days by week and day). Every rule of the program
  list below applies to the merged catalog, including the derived `estimated_duration_seconds`.
- **`rereleases`** (CNT5d-F02): a workout with the same `slug` and `workout_id` as a base workout and a new `release_id`
  replaces the base workout in the merged catalog, so the import publishes it as release `n+1`. Importing it needs
  `AZM_IMPORT_ALLOW_NEW_RELEASE=1` (it is a change to a published workout).
- **Free-workout listings** (`free-workouts.v1.json`, 2.0.0, seed 030): as FW1, plus an optional `area` (seven body-focus
  areas, M2) and `topics` (`fat_burn`, `muscle_building`, `keep_fit`, `hiit`, `warm_up`, `stretch`, `mobility`; M4). A
  listing's `difficulty` follows the level rule unless it carries a `level_reason`. `program_catalog` names the merged
  catalog's version.
- **Programme listings** (`program-listings.v1.json`, 2.1.0, seed 050, `private.import_program_listings()`, M5): one row per
  listed programme with `family_key` (groups the levels of one theme), `level` (equal to the programme's difficulty),
  `focus`, `map_style` (`week_grid` or `day_list`) and a unique `sort_order`. Since 2.1.0 (PI1a, RFC-0010 §G.1) a listing may carry
  `personal_level` (a `fitness_level`) and `personal_focus` (a `workout_focus`), both or neither: the 12 personal-plan
  templates share the family `personal-plan`, four per level, each with a unique pair. Marked listings are excluded from
  the programme list and search and read only by the "Customised for you" lookup (data-access 1.10.0); the family/level
  uniqueness applies to unmarked listings only (CNT5d-F04). `blocked_listings` is gone. `programs.mjs` (CNT7, PI1a-F02)
  refuses a marked listing whose `personal_level` differs from its `level` or whose `personal_focus` differs from its `focus`.
- **Sections** (`content-sections.v1.json`, 2.0.0, seed 060, `private.import_content_sections()`, M6): a `key`, a
  `surface` (`home`, `discover`, `search`, `topic`), a `layout`, a `sort_order`, an optional `parent` (a `tabs` section), Arabic
  and English `title`/`subtitle`, and `items` that each name exactly one `workout`, `program` or `workout_area`. Every
  target must be listed. Topic chips, the custom-workout card and search filters are client-built, not stored.
  `programs.mjs` (CNT7, PI1a-F03) refuses an item that names a personal-plan template (a marked programme listing).
- **Import order** (RFC-0009 §D.4, the `config.toml` seed order): 010 exercises and 020 programmes and workouts with
  `AZM_IMPORT_ALLOW_NEW_RELEASE=1`, then 030 listings, 040 library, 050 programme listings, 060 sections; each a dry
  run, the real run and a replay that reports every row `skipped`. Development only: the content is `unapproved` (§E).
- **Re-releases and staged shards (DR12, RFC-0011 §E.3, §G, §H).** A shard's `rereleases` (workouts) and
  `program_rereleases` (programmes) replace the base or earlier-shard entry with the same slug and id, and must carry a
  new `release_id`; the import then retires the published release and publishes release n+1, and enrolments keep
  theirs. A shard with `"staged": true` is validated by `check` (a second pass with every staged shard included) but is
  not rendered into the seeds until the coordinator's import row sets it to `false` and runs `build`. A shard with
  `"map_rules": "rfc-0011"` holds each programme it releases to §E.3: a `day_list` title names its span (the last day's
  ordinal, Western or Arabic-Indic digits), every empty slot of the span is listed in the JSON-only `rest_days`
  (ordinals `(week − 1) × 7 + day`), each `light_days` ordinal runs a listed `stretch`, `mobility` or `warm_up` workout
  of at most 600 s (beginner) or 900 s (others), `sessions_per_week` = workout days ÷ weeks rounded and
  `duration_weeks` = ⌈span ÷ 7⌉.
- **The import's schedule rule (DR13, migration `20261105200001`, RFC-0011 §E.3 rule 3).** For every programme, staged
  or not, `check` applies what `private.import_program_catalog()` enforces, by the programme's listing in
  `program-listings.v1.json` (the import reads `public.program_listings`): a `day_list` has a day in its last week and
  `sessions_per_week` = days ÷ `duration_weeks` rounded (a 30-day list: 6/6/6/6/2 with 5); any other programme carries
  exactly `sessions_per_week` days every week. A breach is a `[schedule]` problem; `check --fixtures` holds three
  `schedule-*` cases, and a fixture's `also` names a tag the same mistake trips by design.
- **DR12's shards (unapproved):** `dr12a` (light days on every former rest slot of the 11 grid challenge releases,
  abs-beginner with 16 main moves, 14 area-workout retitles to the Discover tab names) and `dr12b` (the six 30-day
  lists over 30 numbered days, «٣٠ يوماً» titles). Both are un-staged and in seed 020; the DR12I row imported them on
  development after DR6 (RFC-0011 §H): 15 workouts and 17 programmes `updated`, replay all `skipped`. Ids use the
  `000d12` suffix.

```bash
node backend/scripts/programs.mjs check             # the merged catalog, listings, programme listings and sections; seeds 020/030/050/060 match; staged shards validated
node backend/scripts/programs.mjs check --fixtures  # every case in backend/scripts/fixtures/programs fails with its own rule
node backend/scripts/programs.mjs build             # re-render the four seeds (staged shards excluded)
```

## Rules

- **Synthetic and owned.** No scraped or third-party media, text or brand (D-003). The proprietary
  media block is metadata only: the object path and rights reference AZM will use once the real
  library exists. No file is uploaded by this session, and development never inserts a
  Storage-backed asset at all.
- **Frozen means versioned, not immutable.** Correcting a published exercise is a new
  `release_number`, never an edit: the import refuses a changed entry unless the caller passes
  `p_allow_new_release`, and then it retires the old release rather than rewriting it. Bump
  `content_version` whenever the list changes, and say why in the handoff that changes it.
- **No invented reference codes.** Muscle groups and equipment come from the S06 reference data
  (S04-D18). A new code needs a migration and a reference-data decision first; the import refuses a
  code that does not exist or is inactive.
- **Both locales, both approved.** An entry without approved `ar` and `en` cannot publish; that is a
  database rule, not a convention.
- **Locales in step.** `ar` and `en` carry the same number of `instruction_steps` and
  `coaching_cues`; `check` refuses a mismatch. It cannot prove the meaning matches, so review still
  reads both (the 1.0.0 squat said "toes forward" in Arabic and "toes slightly out" in English).
- **Per-side targets are stated.** A one-sided exercise says in its last step that the target is
  per leg or per side, and `programs.mjs` lists it in `PER_SIDE` for the duration rule until
  RFC-0001 adds a `per_side` column.
- **Durations are derived.** `estimated_duration_seconds` must equal what `programs.mjs check`
  derives from the recipe (3 s per rep, 10 s per exercise change, per-side targets doubled with a
  5 s switch, rests as the player schedules them), rounded up to the minute. The error prints the
  derived value.
- **Derived, not repeated.** `placeholder_key` is `placeholder_<slug with '-' replaced by '_'>` and
  `object_path` is `exercises/<slug>/<release_number>/<media_role>.<ext>`. The generator derives both
  and a check constraint enforces the second, so the file cannot drift from the Storage policy.

## Working on the list

```bash
node backend/scripts/catalog.mjs check
```

Validates the JSON (slugs, ids, enum values, reference codes, alternatives, text limits, derived
media names) and proves that `backend/supabase/seed/010_exercise_catalog.sql` still matches it. Run
it before committing; it is the check that catches a hand-edited generated file.

```bash
node backend/scripts/catalog.mjs build
```

Regenerates that seed file. Run it after every change to the JSON, and commit both.

```bash
node backend/scripts/catalog.mjs import --dry-run
node backend/scripts/catalog.mjs import --apply
```

Runs the import against `SUPABASE_DB_URL` as a trusted admin and prints the created/updated/skipped
report. The dry run writes nothing and rolls back anyway. The connection string is read from the
environment only and never belongs in this repository. On the development project the same generated
file is applied by `supabase db reset --linked --yes`, because it is one of the seed files, so that
command is the import in practice on a host without the database password.

All the behaviour lives in `private.import_exercise_catalog()`
(`backend/supabase/migrations/20260905120002_content_import.sql`), which is where to read the
preconditions, the fingerprint rule and the publish path. `docs/architecture/DATA_MODEL.md` records
the S11 decisions behind them.

## Working on the program list

```bash
node backend/scripts/programs.mjs check
node backend/scripts/programs.mjs build
node backend/scripts/programs.mjs import --dry-run
node backend/scripts/programs.mjs import --apply
```

Same commands, same rules. `check` validates the JSON against the exercise list (every `exercise`
slug must be frozen there), the block/item rules (`rounds > 1` only in a circuit, `target_max >=
target_min`, tempo `[0-9X]{4}`), the schedule rules (weeks inside the duration, distinct positions,
exactly `sessions_per_week` days per week) and the text limits, then proves the committed seed
matches. The import (`private.import_program_catalog()`,
`backend/supabase/migrations/20260905180001_program_import.sql`) plans workouts before programs; a
program's content fingerprint includes the fingerprint of every workout it schedules, so correcting
a workout also supersedes its programs, and a workout cannot be superseded while a published program
that schedules it is missing from the payload. Existing enrollments keep their pinned program
release either way (S14-D06).

A program may carry an optional `"entitlement"`: absent or `null` means free, `"premium"` (the only
key ADR-0009 §1 allows) means the release requires that entitlement. It is content data, not a
setting: the import writes the requirement on the draft before publishing and includes the key in the
program fingerprint, so gating or un-gating a published program is a change like any other. It is
`blocked` until the import runs with `p_allow_new_release` (`AZM_IMPORT_ALLOW_NEW_RELEASE=1`), which
retires the published release, whose enrolled users keep it, and publishes release `n+1`. A replay
afterwards is `skipped`. The import refuses an entitlement key that is not an active
`entitlement_definitions` row.
