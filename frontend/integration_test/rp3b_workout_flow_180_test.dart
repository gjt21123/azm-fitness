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
import 'package:azm_app/features/workout/data/workout_edits_store.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/data/workout_settings_store.dart';
import 'package:azm_app/features/workout/domain/workout_settings.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// RP3b on the device (awaiting device: DV3): the 1.8.0 deltas of the
/// workout flow on the real clock and the real SharedPreferences stores,
/// contract mocks, in Arabic RTL.
///
///   flutter test integration_test/rp3b_workout_flow_180_test.dart -d DEVICE
///
/// The preview's "Edit" page (the warm-up's 60 s down to 50 s, written to
/// the device), the settings sheet from the preview, the edited warm-up on
/// the player's filling pill, the gear's sheet pausing the set, the light
/// quit overlay's "Do it later", a reason that leaves the workout for later
/// and opens the preview with "Restart" and "Continue", then Restart.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const dayTwo = 'd1000000-0000-4000-8000-000000000002';
  const warmUpItem = 'c1000000-0000-4000-8000-000000000041';
  const clientEnrollmentId = '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10';
  const sessions = SharedPreferencesWorkoutSessionStore();
  const settingsStore = SharedPreferencesWorkoutSettingsStore();
  const editsStore = SharedPreferencesWorkoutEditsStore();

  testWidgets('RP3b: edit, settings sheet, filling pill, quit in steps and '
      'restart on the device', (tester) async {
    await sessions.clear();
    await editsStore.clear();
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

    // --- Preview (p022): sections and "Edit" (p026) ------------------------
    container.read(routerProvider).go(workoutPreviewLocation(dayTwo));
    await tester.pumpAndSettle();
    expect(find.text('الإحماء'), findsOneWidget);
    await tapReliably(
      tester,
      find.byKey(const Key('workout-preview-edit')),
      until: () => find.byKey(const Key('workout-edit')).evaluate().isNotEmpty,
    );
    for (var i = 0; i < 2; i++) {
      await tester.tap(
        find.byKey(const Key('workout-edit-decrease-$warmUpItem')),
      );
      await tester.pumpAndSettle();
    }
    final stored = await editsStore.read();
    expect(stored.values.single[warmUpItem], 50, reason: 'on the device');
    mark('RP3B-EDIT ${stored.values.single}');
    await tester.pageBack();
    await tester.pumpAndSettle();

    // --- The settings sheet from the preview (p033) ------------------------
    await tapReliably(
      tester,
      find.byKey(const Key('workout-preview-settings')),
      until: () =>
          find.byKey(const Key('workout-settings-sheet')).evaluate().isNotEmpty,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('workout-settings-sheet-done')),
      until: () =>
          find.byKey(const Key('workout-settings-sheet')).evaluate().isEmpty,
    );

    // --- The player: the edited warm-up and the filling pill (p097) --------
    await tapReliably(
      tester,
      find.byKey(const Key('workout-start')),
      until: () => container.read(activeWorkoutControllerProvider) != null,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('player-start-now')),
      until: () => workout().phase == WorkoutPhase.activeWork,
    );
    expect(workout().currentStepDurationSeconds, 50);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    mark('RP3B-PILL elapsed=${workout().stepElapsedSeconds}');

    // --- The gear's sheet pauses the set (p095) ----------------------------
    await tapReliably(
      tester,
      find.byKey(const Key('player-settings')),
      until: () => workout().phase == WorkoutPhase.paused,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('workout-settings-sheet-close')),
      until: () => workout().phase == WorkoutPhase.activeWork,
    );

    // --- Quit in steps (p102, p103, p104), then Restart --------------------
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
    await tapReliably(
      tester,
      find.byKey(const Key('feedback-quit-just_looking')),
      until: () =>
          find.byKey(const Key('workout-restart')).evaluate().isNotEmpty,
    );
    expect(workout().phase, WorkoutPhase.paused);
    mark('RP3B-LATER held=${workout().session.heldQuitReason?.wireName}');
    await tapReliably(
      tester,
      find.byKey(const Key('workout-restart')),
      until: () => workout().phase != WorkoutPhase.paused,
    );
    expect(workout().session.stepIndex, 0);
    expect(workout().session.heldQuitReason, isNull);
    mark('RP3B-RESTART ${workout().phase.name}');

    await container.read(activeWorkoutControllerProvider.notifier).abandon();
    await tester.pumpAndSettle();
    await container.read(workoutEditsControllerProvider.notifier).clear();
    await sessions.clear();
    container.read(routerProvider).go(AzmRoutes.homePath);
    await tester.pumpAndSettle();
  });
}
