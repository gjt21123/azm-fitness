# System architecture

Status: accepted baseline (S03); RPC set and schema frozen in S04
Last updated: 2026-09-02

## Architectural shape

AZM يبدأ كـ**modular monolith**:

```text
Flutter app
  ├─ Supabase Auth
  ├─ PostgREST queries guarded by RLS
  ├─ transactional PostgreSQL RPCs
  ├─ private/public Supabase Storage
  └─ Edge Functions only for secrets, webhooks, or privileged integrations

Supabase project
  └─ PostgreSQL is the single source of operational truth
```

هذا الخيار أسرع للـMVP ويحتفظ بحدود واضحة تسمح بفصل خدمة لاحقاً عند وجود حمل أو فريق أو متطلبات مستقلة، لا لمجرد توقع النمو.

## Frontend modules

| Module | Responsibility | May depend on |
|---|---|---|
| `app` | bootstrap, router, theme, localization | `core`, feature entry points |
| `core` | config, errors, logging, shared UI, Supabase client | no feature |
| `auth` | session and authentication UI/data | `core` |
| `onboarding` | preferences, equipment, consent | `auth`, `core` |
| `catalog` | exercises and media | `core` |
| `programs` | program releases, enrollment, schedule | `catalog`, `core` |
| `workout` | runtime state machine, local recovery, set logs | `programs`, `catalog`, `core` |
| `progress` | derived summaries and history | `workout`, `core` |
| `profile` | settings, units, language, account actions | `auth`, `core` |

Features do not import another feature's presentation layer. Shared cross-feature concepts move to a small application/domain contract only after a real reuse appears.

Baseline libraries:

- Flutter `3.47.2 stable` / Dart `3.13.2`, pinned after SDK setup.
- `supabase_flutter 2.17.2` stable; do not adopt the 3.x prerelease.
- Riverpod for state and dependency injection.
- `go_router` for navigation, redirects, and deep links.
- `json_serializable` for DTO mapping; no raw database maps in widgets.
- Flutter gen-l10n/ARB for localization.
- `flutter_launcher_icons 0.14.3` (dev dependency, pinned): generates the Android adaptive icon and iOS `AppIcon` set from `frontend/assets/brand/` on demand (`dart run flutter_launcher_icons`); build-time tooling only, no runtime code (DEF-06, SF1).
- `audioplayers 6.8.1` (pinned): plays the workout player's bundled cue tones (`frontend/assets/audio/*.wav`, 16-bit mono sine beeps generated for AZM by SF3, no third-party audio) for D-027/DEF-09 — set start, 3-2-1, "go" at the end of a rest, rest start, workout complete. Android plays on the media stream with transient ducking focus, so the media volume rules it and the user's music keeps playing; iOS uses the ambient category with mix-with-others, so the ringer switch silences it. A Settings "Sounds" switch gates the tones; haptics use `HapticFeedback` (no dependency) and follow the phone's touch-feedback setting. The one audio dependency D-027 allows.
- `wakelock_plus 1.8.1` (pinned): keeps the screen on while a workout runs in the player and releases it on finish, abandon, leaving the player and backgrounding (SF3 addendum A1, owner-approved 2026-10-16). Android uses the window's keep-screen-on flag, so no new permission.
- `flutter_tts 4.2.5` (pinned, RP3/D-043 reference F5): the player's voice coach speaks exercise names, counts and what comes next through the phone's own text-to-speech engine; nothing is downloaded and nothing leaves the device. `features/workout/application/voice_coach.dart` wraps it behind `VoiceCoach` so no other file imports the plugin and tests use `RecordingVoiceCoach`; the lines themselves are a pure function of the workout state (`presentation/voice_cues.dart`, Arabic and English from the ARB files). Android 11+ needs the `android.intent.action.TTS_SERVICE` `<queries>` entry in the manifest (no permission); iOS uses the ambient audio category with mix-with-others, like the cue tones. The workout settings' "Voice guide" switch (on by default, device-local) gates it.
- `file_picker 13.1.0` (pinned, D-048, MUS1): the system file picker for the in-workout music playlist, audio files only (`FileType.audio`). On Android it opens the system picker (`ACTION_GET_CONTENT`, served by the Storage Access Framework), so AZM declares no storage or media permission; the plugin's manifest adds only a `GET_CONTENT` `<queries>` entry. Each picked file is stream-copied into AZM's private application support storage (`workout_music/<uuid>.<ext>`) so the playlist survives the picker's cache being cleared, and the picker's cache is then cleared; removing a track deletes the copy. Wrapped behind `MusicFileImporter` (`features/workout/data/music_file_importer.dart`) so no other file imports the plugin and tests use `FakeMusicFileImporter`. Playback reuses `audioplayers` (`DeviceMusicEngine`, one lazily created player: media stream with full focus on Android, the shared ambient category on iOS) and ducks under the cue tones and the voice coach. Device-only: the playlist and settings (`azm.workout_music.v1`) and the copies are never uploaded, synced or exported; app backup is off. MIT; no permission.
- `in_app_review 2.0.12` (pinned, D-034/SR5): the platform's official store-review prompt — Google Play's In-App Review API on Android, `SKStoreReviewController.requestReview`/`requestReview(in:)` on iOS. `features/review/data/review_gate.dart` wraps it behind `ReviewGate` so no other file imports the plugin and tests use `FakeReviewGate`. Asked at most once per device (persisted, `features/review/data/review_prompt_store.dart`), after the user's first server-confirmed **completed** workout, never during a workout, never behind a custom star screen, never gated on sentiment. The SR5 handoff records the exact Google Play and Apple policy text checked before implementation.
- `path_provider 2.1.6` (pinned, D-042/RFC-0005 Q-9, SB3b): the app's cache directory (`getTemporaryDirectory`) where the data export's two files (`azm-data-<yyyy-mm-dd>.json` and `.html`) are written, never external storage. Already transitive behind `supabase_flutter`; direct since SB3b. BSD-3-Clause; no permission.
- `share_plus 13.3.1` (pinned, D-042/RFC-0005 Q-9, SB3b): opens the system share sheet with the two export files so the user picks the destination; AZM sends and uploads nothing. Wrapped behind `ExportSharer` (`features/privacy/data/data_export_files.dart`) so no other file imports the plugin and tests use a fake. Android's `FileProvider` (`${applicationId}.flutter.share_provider`, cache path `share_plus/`) comes from the plugin's own manifest, so the app manifest is unchanged; the plugin's copies under `<cache>/share_plus/` named `azm-data-*` are swept with AZM's own files. BSD-3-Clause; no permission.
- `flutter_local_notifications 22.3.2` (pinned) and `timezone 0.11.2` (pinned, direct; D-032/RFC-0002, SR6): device-local workout reminders, scheduled as **inexact** one-shot notifications (`AndroidScheduleMode.inexactAllowWhileIdle`) over a rolling 28-day window of at most 56 occurrences planned by the pure `features/reminders/domain/occurrence_planner.dart`. `features/reminders/data/local_notification_scheduler.dart` is the only file that imports the plugin; tests use `FakeReminderScheduler`. Only the `timezone` package's built-in UTC location is used (the planner turns the device wall clock into an instant), so no time-zone database or detection plugin ships. No push provider, no server call, no exact-alarm permission; core library desugaring is enabled in `android/app/build.gradle.kts` as the plugin requires.
- `androidx.health.connect:connect-client 1.1.0` (Android only, pinned in `android/app/build.gradle.kts`, Apache License 2.0; D-045/D-047, RFC-0006 §J, HC1) and `org.jetbrains.kotlinx:kotlinx-coroutines-android 1.7.3` (Apache License 2.0, the scope the channel runs its suspend calls on): Health Connect workout **writes** through AZM's own platform channel `com.azm.fit/health_connect` (`MainActivity.kt`, `HealthConnectChannel.kt`, `HealthConnectGateway.kt`, `HealthConnectRecords.kt`), not a pub.dev plugin. Two write permissions, no reads; behind the `AZM_HEALTH_CONNECT` flag, off by default and off in a release build until the hosted privacy-policy URL exists (`AZM_PRIVACY_POLICY_URL`). `features/health_connect/data/health_connect_port.dart` is the only Dart file that talks to the channel; tests use `FakeHealthConnectPort`. `androidx.health.connect:connect-testing 1.0.0-alpha03` (Apache License 2.0) is a `testImplementation` for the JVM tests only and never ships. **`minSdk` is 26** (RFC-0006 Q-8): the Jetpack client's minimum, raised from Flutter's default 24; this drops Android 7.x (API 24–25) from Play eligibility, before any AZM build was published. Health Connect itself needs Android 9+ (the app) or 14+ (built in); on Android 8 the rows are hidden.

Do not add Dio, GetIt, Freezed, code-generated Riverpod, or an offline database until a feature demonstrates the need and the dependency is recorded.

Provisional native identifiers are `com.azm.fit` on Android and iOS under D-008; the Dart package remains `azm_app`. D-001 fixes MVP authentication to email/password. OTP, magic-link, phone, social and anonymous sign-in are excluded.

## Backend boundaries

| Mechanism | Use when | Do not use when |
|---|---|---|
| Direct Supabase query | simple CRUD/read with an explicit least-privilege Data API grant and complete RLS protection | operation spans multiple writes or needs a secret |
| PostgreSQL RPC | atomic workflow, validation, snapshotting, idempotency | third-party secret/network call is required |
| Edge Function | webhook, payment verification, push provider, private integration | a SQL transaction/RLS query is enough |
| Dedicated service | sustained scale/team/compliance boundary proven by evidence | speculative MVP complexity |

Frozen v1 RPCs (S04): `enroll_in_program`, `leave_program`, `start_workout`, `record_set_logs`, `complete_workout` and `abandon_workout`. They are `security definer` functions in `public` that scope every row by `auth.uid()`; Data API roles hold no write grant on enrollments, sessions, session exercises or set logs. Signatures, idempotency and errors are versioned in [Program enrollment RPCs v1](../../contracts/backend/rpc-program-enrollment.v1.md) and [Workout runtime RPCs v1](../../contracts/backend/rpc-workout-runtime.v1.md); the schema is frozen in [Data model](DATA_MODEL.md) and the grants/RLS in [Access matrix](ACCESS_MATRIX.md).

ADR-0005 (accepted) makes future Premium readiness use provider-neutral entitlement definitions and trusted user grants. MVP content is free and no payment/IAP/webhook implementation is included. If billing is later approved, verified store/provider events feed entitlements through a trusted server boundary rather than allowing Flutter to write access state.

## Data flow for a workout

```text
Program enrollment pins program_release
  → Program day points to workout_release
  → start_workout snapshots prescription into user session
  → device persists active state locally
  → set writes retry with stable client IDs
  → complete_workout commits once
  → progress read models derive from completed sessions and set logs
```

The UI can optimistically show `sync pending`, but it must distinguish local completion from server-confirmed completion.

## Environments and delivery

The accepted four-tier model and promotion gates are defined in [Environment and release strategy](ENVIRONMENTS.md):

- `development`: the existing Seoul project, the verification database for schema sessions and the non-production integration sandbox; no Docker or local stack exists (ADR-0006).
- `staging`: a new, isolated, production-like project with no production user data.
- `production`: a new, isolated project, protected release job and manual approval.

`main` is the only promotion source; AZM does not add a permanent `develop` branch. The exact reviewed migration set advances development → staging → production. Only a governed session under owner authorization, CI, or the nominated release owner may target a remote project, and production is never reset or seeded.

Windows supports shared Flutter development and Android. iOS builds, signing, device testing, and store submission require macOS/Xcode or a macOS CI runner, which must be arranged early.

## Reliability and observability

- Structured client errors mapped to localized UI states.
- Crash reporting provider is selected in `D-009`; no sensitive workout/profile values in logs.
- Edge Function logs include request/correlation ID but no tokens or health data.
- Track sync failures and idempotency conflicts as release guardrails.
- Avoid Realtime for MVP unless a user-visible requirement appears.

## Scale path

Before splitting services, apply normal PostgreSQL scaling: indexes, query plans, pagination, read models, connection management, media CDN/storage policy, and background jobs. Extract a service only when ownership, independent scaling, or compliance requires it.
