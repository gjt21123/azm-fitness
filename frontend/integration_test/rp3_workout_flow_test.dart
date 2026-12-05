import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/body_metrics_store.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/data/workout_settings_store.dart';
import 'package:azm_app/features/workout/domain/workout_settings.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// RP3 on the device (awaiting device: DV3): the reference-parity workout
/// flow on the real clock with the real SharedPreferences stores, the real
/// cue tones, the real wake lock and the device's own TTS engine (the voice
/// coach is audible; the host listens or records the screen). Contract
/// mocks, like SR1.
///
///   flutter test integration_test/rp3_workout_flow_test.dart -d DEVICE
///
/// Arabic RTL: the preview's drag handle and info sheet, "get ready" with
/// the 15 s default cut short, DONE on a reps set, the blue rest with NEXT
/// and SKIP, the quit overlay's arrow back, then "Quit" with a reason; the
/// result page with a weight entered (the calorie estimate appears) and the
/// workout settings (rest 30 s) written to the device and read back.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const dayTwo = 'd1000000-0000-4000-8000-000000000002';
  const clientEnrollmentId = '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10';
  const sessions = SharedPreferencesWorkoutSessionStore();
  const settingsStore = SharedPreferencesWorkoutSettingsStore();
  const metricsStore = SharedPreferencesBodyMetricsStore();

  testWidgets('RP3: preview, get ready, exercise, rest, quit, result and '
      'settings on the device', (tester) async {
    await sessions.clear();
    await metricsStore.clear();
    await settingsStore.write(const WorkoutSettings());
    final backend = MockBackend();
    final container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
        todayProvider.overrideWithValue(DateTime(2026, 9, 2)),
      ],
    );
    addTearDown(container.dispose);
    container.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
    await container.read(sessionControllerProvider.notifier).signIn();
    await backend.enrollInProgram(
      clientEnrollmentId: clientEnrollmentId,
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();

    // --- Preview (d023, d130) ------------------------------------------------
    container.read(routerProvider).go(workoutPreviewLocation(dayTwo));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workout-preview')), findsOneWidget);
    await tapReliably(
      tester,
      find.byKey(
        const Key('workout-preview-item-c1000000-0000-4000-8000-000000000042'),
      ),
      until: () => find
          .byKey(const Key('player-instructions-sheet'))
          .evaluate()
          .isNotEmpty,
    );
    mark('RP3-INFO-SHEET');
    await tapReliably(
      tester,
      find.byKey(const Key('player-instructions-close')),
      until: () =>
          find.byKey(const Key('player-instructions-sheet')).evaluate().isEmpty,
    );

    // --- Get ready (d031): the 15 s default, cut short -----------------------
    await tapReliably(
      tester,
      find.byKey(const Key('workout-start')),
      until: () => container.read(activeWorkoutControllerProvider) != null,
    );
    await tester.pump();
    expect(workout().phase, WorkoutPhase.preparing);
    expect(workout().prepareRemainingSeconds, 15);
    expect(find.text('جاهز للانطلاق'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    mark('RP3-GET-READY remaining=${workout().prepareRemainingSeconds}');
    await tapReliably(
      tester,
      find.byKey(const Key('player-start-now')),
      until: () => workout().phase == WorkoutPhase.activeWork,
    );

    // --- The timed warm-up runs out on the real clock, then a reps set ------
    await pumpUntil(
      tester,
      () => workout().session.stepIndex == 1,
      reason: 'the 60 s warm-up logs itself at zero',
    );
    await tester.pumpAndSettle();
    // RP3b (p139): the pill is the ✓ glyph; its label is spoken.
    expect(find.byKey(const Key('player-log-set')), findsOneWidget);
    await tapReliably(
      tester,
      find.byKey(const Key('player-log-set')),
      until: () => workout().phase == WorkoutPhase.activeRest,
    );

    // --- Rest (d035) ---------------------------------------------------------
    expect(find.byKey(const Key('player-rest')), findsOneWidget);
    expect(find.text('التالي 2/7'), findsOneWidget);
    mark('RP3-REST remaining=${workout().stepRemainingSeconds}');
    await tester.pump(const Duration(seconds: 4));
    await tapReliably(
      tester,
      find.byKey(const Key('player-skip-rest')),
      until: () => workout().phase == WorkoutPhase.activeWork,
    );

    // --- Quit in steps (1.8.0 p102–p104, RP3b) -------------------------------
    await tapReliably(
      tester,
      find.byKey(const Key('player-abandon')),
      until: () => find.byKey(const Key('quit-overlay')).evaluate().isNotEmpty,
    );
    expect(workout().phase, WorkoutPhase.paused);
    await tapReliably(
      tester,
      find.byKey(const Key('quit-continue')),
      until: () => workout().phase == WorkoutPhase.activeWork,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('player-abandon')),
      until: () => find.byKey(const Key('quit-overlay')).evaluate().isNotEmpty,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('quit-later')),
      until: () =>
          find.byKey(const Key('feedback-quit-sheet')).evaluate().isNotEmpty,
    );
    // DR8: no time is behind "More" (three reasons first).
    await tapReliably(
      tester,
      find.byKey(const Key('feedback-quit-more')),
      until: () =>
          find.byKey(const Key('feedback-quit-no_time')).evaluate().isNotEmpty,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('feedback-quit-no_time')),
      until: () =>
          find.byKey(const Key('workout-restart')).evaluate().isNotEmpty,
    );
    mark('RP3B-LATER held=${workout().session.heldQuitReason?.wireName}');
    // A later "Quit" ends it with the held reason.
    await container.read(activeWorkoutControllerProvider.notifier).abandon();
    await tester.pumpAndSettle();
    await pumpUntil(
      tester,
      () => workout().isFinished && workout().isSynced,
      reason: 'abandon_workout answers',
    );
    expect(workout().session.feedback?.quitReason?.wireName, 'no_time');
    // The preview was showing: open the result the player would have opened.
    container.read(routerProvider).go(workoutSummaryLocation);
    await tester.pumpAndSettle();
    mark('RP3-QUIT ${workout().phase.name}');

    // --- Result (d056): a weight gives the estimate ---------------------------
    await tester.scrollUntilVisible(
      find.byKey(const Key('summary-weight-field')),
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('workout-summary')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('summary-weight-field')),
      until: () =>
          find.byKey(const Key('summary-weight-input')).evaluate().isNotEmpty,
    );
    await tester.enterText(find.byKey(const Key('summary-weight-input')), '70');
    await tapReliably(
      tester,
      find.byKey(const Key('number-dialog-save')),
      until: () => container.read(bodyMetricsControllerProvider).weightKg == 70,
    );
    final stored = await metricsStore.read();
    expect(stored?.weightKg, 70, reason: 'written to SharedPreferences');
    mark('RP3-WEIGHT ${stored?.weightKg}');
    await tapReliably(
      tester,
      find.byKey(const Key('summary-done')),
      until: () => container.read(activeWorkoutControllerProvider) == null,
    );

    // --- Workout settings (d079, d080) ---------------------------------------
    container.read(routerProvider).go(AzmRoutes.profilePath);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings-workout')),
      200,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('settings-workout')),
      until: () =>
          find.byKey(const Key('workout-settings')).evaluate().isNotEmpty,
    );
    // RP3b (p036): the rest sheet's Custom tab and wheel.
    await tapReliably(
      tester,
      find.byKey(const Key('workout-settings-rest')),
      until: () =>
          find.byKey(const Key('rest-timer-sheet')).evaluate().isNotEmpty,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('rest-timer-custom')),
      until: () =>
          find.byKey(const Key('rest-timer-wheel')).evaluate().isNotEmpty,
    );
    await tester.drag(
      find.byKey(const Key('rest-timer-wheel')),
      const Offset(0, -62),
    );
    await tester.pumpAndSettle();
    await tapReliably(
      tester,
      find.byKey(const Key('rest-timer-done')),
      until: () =>
          container.read(workoutSettingsControllerProvider).restSeconds == 30,
    );
    final settings = await settingsStore.read();
    expect(settings?.restSeconds, 30, reason: 'written to SharedPreferences');
    mark('RP3-SETTINGS rest=${settings?.restSeconds}');
    await tester.pump(const Duration(seconds: 2));
    await sessions.clear();
    await metricsStore.clear();
  });
}
