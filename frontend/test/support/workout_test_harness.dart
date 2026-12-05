import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/workout_release.dart';
import 'package:azm_app/features/custom_workouts/application/custom_workouts_controller.dart';
import 'package:azm_app/features/custom_workouts/data/custom_workouts_store.dart';
import 'package:azm_app/features/paywall/domain/premium.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/review/application/review_prompt_controller.dart';
import 'package:azm_app/features/review/data/review_gate.dart';
import 'package:azm_app/features/review/data/review_prompt_store.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/replace_exercise.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:azm_app/features/workout/application/voice_coach.dart';
import 'package:azm_app/features/workout/application/workout_feedback.dart';
import 'package:azm_app/features/workout/application/workout_music_controller.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/music_file_importer.dart';
import 'package:azm_app/features/workout/data/music_library_store.dart';
import 'package:azm_app/features/workout/data/body_metrics_store.dart';
import 'package:azm_app/features/workout/data/exercise_reaction_store.dart';
import 'package:azm_app/features/workout/data/workout_edits_store.dart';
import 'package:azm_app/features/workout/data/workout_replacements_store.dart';
import 'package:azm_app/features/workout/data/workout_settings_store.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart'
    show previewSequenceLockProvider;
import 'package:azm_app/features/workout/data/sound_preference_store.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/home/data/home_widget_bridge.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fake_home_widget_bridge.dart';

/// The fixture ids every S13 test shares.
class Fixture {
  const Fixture._();

  static const String clientEnrollmentId =
      '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10';
  static const String dayOne = 'd1000000-0000-4000-8000-000000000001';
  static const String dayTwo = 'd1000000-0000-4000-8000-000000000002';

  /// The enrollment fixture's `started_on`, so day 1 is "today".
  static final DateTime startedOn = DateTime(2026, 9, 2);
}

/// A container on mocks with an in-memory store and a manual clock, so the
/// player's timer and persistence are deterministic.
class WorkoutHarness {
  WorkoutHarness({
    MockBackend? backend,
    InMemoryWorkoutSessionStore? store,
    ManualWorkoutClock? clock,
    InMemoryDeviceProfileStore? deviceProfileStore,
    InMemoryCustomWorkoutsStore? customWorkoutsStore,
    DateTime? today,
    this.getReadySeconds = 0,
    this.transitionRestSeconds,
    this.realRestSetting = false,
    this.overrides = const <Override>[],
  }) : clock = clock ?? ManualWorkoutClock(),
       store = store ?? InMemoryWorkoutSessionStore(),
       deviceProfileStore = deviceProfileStore ?? InMemoryDeviceProfileStore(),
       customWorkoutsStore =
           customWorkoutsStore ?? InMemoryCustomWorkoutsStore() {
    // The mock's own clock follows the manual clock, so the RPC windows
    // (`started_at`, `finished_at`) see the same time the player does.
    this.backend = backend ?? MockBackend(clock: () => this.clock.now());
    container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        // SF0: the theme choice is persisted now. Tests must not reach the
        // `shared_preferences` plugin channel, so every harness container
        // gets an in-memory store.
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        // SR2: the language choice is persisted too, so the same rule.
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
        mockBackendProvider.overrideWithValue(this.backend),
        workoutSessionStoreProvider.overrideWithValue(this.store),
        workoutClockProvider.overrideWithValue(this.clock),
        // SF3: cues and the wake lock are recorded, never sent to a plugin.
        workoutCuePlayerProvider.overrideWithValue(cues),
        screenWakeProvider.overrideWithValue(wake),
        soundPreferenceStoreProvider.overrideWithValue(sounds),
        // SR5/D-034: the store-review prompt must never reach a plugin
        // channel in a test, same rule as the stores above.
        reviewGateProvider.overrideWithValue(reviewGate),
        reviewPromptStoreProvider.overrideWithValue(reviewPromptStore),
        todayProvider.overrideWithValue(today ?? Fixture.startedOn),
        // SR1: the "get ready" countdown is off unless a test asks for it, so
        // the tests written before it still start straight on the first set.
        getReadySecondsProvider.overrideWithValue(getReadySeconds),
        // RP3: the programme's own rest lengths unless a test sets the
        // "Training rest"; the voice coach, the settings, the weight and the
        // thumbs never reach a plugin either.
        if (!realRestSetting)
          transitionRestSecondsProvider.overrideWithValue(
            transitionRestSeconds,
          ),
        voiceCoachProvider.overrideWithValue(voice),
        workoutSettingsStoreProvider.overrideWithValue(settingsStore),
        bodyMetricsStoreProvider.overrideWithValue(bodyMetricsStore),
        // RP5's device profile (BEP1c's Q-6 copy reads it): in memory too.
        deviceProfileStoreProvider.overrideWithValue(this.deviceProfileStore),
        exerciseReactionStoreProvider.overrideWithValue(reactionStore),
        // RP3b: the preview's "Edit" targets.
        workoutEditsStoreProvider.overrideWithValue(editsStore),
        // RX1: the replaced exercises.
        workoutReplacementsStoreProvider.overrideWithValue(replacementsStore),
        // RX2: the replace sheet's past choices.
        replaceHistoryStoreProvider.overrideWithValue(replaceHistoryStore),
        // MUS1: the music engine, playlist store and picker.
        musicEngineProvider.overrideWithValue(music),
        musicLibraryStoreProvider.overrideWithValue(musicStore),
        musicFileImporterProvider.overrideWithValue(musicImporter),
        // CW1b: the custom workouts' device copy.
        customWorkoutsStoreProvider.overrideWithValue(this.customWorkoutsStore),
        // PRG2-F04: the preview locks a day only where the mock refuses it
        // (fixture flows start day 2 directly; PRG2's tests turn it on).
        previewSequenceLockProvider.overrideWith(
          (ref) => this.backend.enforceSequentialUnlock,
        ),
        // WID1: the home-screen widgets' snapshot and taps.
        homeWidgetBridgeProvider.overrideWithValue(homeWidget),
        ...overrides,
      ],
    );
  }

  /// A second container over the same store and backend: "the app restarted".
  WorkoutHarness.restarted(WorkoutHarness previous)
    : this(
        backend: previous.backend,
        store: previous.store,
        clock: previous.clock,
        deviceProfileStore: previous.deviceProfileStore,
        customWorkoutsStore: previous.customWorkoutsStore,
        getReadySeconds: previous.getReadySeconds,
        transitionRestSeconds: previous.transitionRestSeconds,
        realRestSetting: previous.realRestSetting,
        overrides: previous.overrides,
      );

  /// Length of the "get ready" countdown this container runs with.
  final int getReadySeconds;

  /// The "Training rest" this container runs with (RP3); null keeps every
  /// rest at the programme's own length.
  final int? transitionRestSeconds;

  /// RP3: read "Training rest" from the real settings controller (on the
  /// in-memory settings store) instead of [transitionRestSeconds].
  final bool realRestSetting;

  /// Extra overrides a test adds on top of the harness's own (SP1b).
  final List<Override> overrides;

  late final ProviderContainer container;
  final RecordingWorkoutCuePlayer cues = RecordingWorkoutCuePlayer();
  final RecordingScreenWake wake = RecordingScreenWake();
  final InMemorySoundPreferenceStore sounds = InMemorySoundPreferenceStore();
  final RecordingVoiceCoach voice = RecordingVoiceCoach();
  final InMemoryWorkoutSettingsStore settingsStore =
      InMemoryWorkoutSettingsStore();
  final InMemoryBodyMetricsStore bodyMetricsStore = InMemoryBodyMetricsStore();
  final InMemoryDeviceProfileStore deviceProfileStore;
  final InMemoryExerciseReactionStore reactionStore =
      InMemoryExerciseReactionStore();
  final InMemoryWorkoutEditsStore editsStore = InMemoryWorkoutEditsStore();
  final InMemoryReplaceHistoryStore replaceHistoryStore =
      InMemoryReplaceHistoryStore();
  final InMemoryWorkoutReplacementsStore replacementsStore =
      InMemoryWorkoutReplacementsStore();

  /// CW1b: the custom workouts' device copy (kept across [restarted]).
  final InMemoryCustomWorkoutsStore customWorkoutsStore;
  final RecordingMusicEngine music = RecordingMusicEngine();
  final InMemoryMusicLibraryStore musicStore = InMemoryMusicLibraryStore();
  final FakeMusicFileImporter musicImporter = FakeMusicFileImporter();
  final FakeReviewGate reviewGate = FakeReviewGate();
  final FakeHomeWidgetBridge homeWidget = FakeHomeWidgetBridge();
  final InMemoryReviewPromptStore reviewPromptStore =
      InMemoryReviewPromptStore();
  late final MockBackend backend;
  final InMemoryWorkoutSessionStore store;
  final ManualWorkoutClock clock;

  ActiveWorkoutController get controller =>
      container.read(activeWorkoutControllerProvider.notifier);

  ActiveWorkout? get workout => container.read(activeWorkoutControllerProvider);

  Future<EnrollInProgramResult> enroll() => backend.enrollInProgram(
    clientEnrollmentId: Fixture.clientEnrollmentId,
    programReleaseId: MockBackend.knownProgramReleaseId,
  );

  Future<WorkoutReleaseView> release(String id, {String locale = 'en'}) async {
    final view = await backend.fetchWorkoutRelease(
      locale: locale,
      workoutReleaseId: id,
    );
    return view!;
  }

  /// Enrolls and starts the richer day-2 workout; does not await the sync.
  Future<void> startDayTwo() async {
    final enrollment = await enroll();
    await controller.start(
      enrollmentId: enrollment.enrollmentId,
      programDayId: Fixture.dayTwo,
      release: await release(MockBackend.workoutReleaseTwoId),
      contentLocale: 'en',
    );
  }

  /// Grants Premium (the listing's own entitlement) and starts the
  /// `dumbbell-upper` free workout (SF3-A3): the one free listing whose mock
  /// release is a genuinely loaded exercise, not the shared bodyweight
  /// template every other listing borrows. Does not await the sync.
  Future<void> startDumbbellUpperFree({String locale = 'en'}) async {
    backend.premiumGrants = <PremiumGrant>[
      PremiumGrant(
        sourceType: 'promotion',
        sourceReference: 'sf3-a3-test',
        validFrom: clock.now().subtract(const Duration(days: 1)),
      ),
    ];
    await controller.startFree(
      release: await release(
        FreeWorkoutFixtures.dumbbellUpperReleaseId,
        locale: locale,
      ),
      contentLocale: locale,
    );
  }

  /// Waits for the sync pass a user action started, without starting a new
  /// one: calling `flush()` after the pass has already failed would be a
  /// retry, and the forced failure a test set up has been consumed by then.
  Future<void> settle() => controller.inFlightFlush ?? Future<void>.value();

  /// Advances both clocks and fires one tick, as the periodic timer would.
  void tick([Duration duration = const Duration(seconds: 1)]) {
    clock.advance(duration);
    controller.tick();
  }

  bool _disposed = false;

  /// Idempotent: a widget test disposes before its body ends (so the
  /// player's periodic timer is cancelled before the binding checks for
  /// pending timers) and the group's tearDown may dispose again.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    container.dispose();
  }
}
