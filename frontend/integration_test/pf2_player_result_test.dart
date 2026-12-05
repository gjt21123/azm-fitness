import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_feedback.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// PF2 on the device, on contract mocks, with the real SharedPreferences
/// store (PAR1 PF2; awaiting device, DV3):
///
///   flutter test integration_test/pf2_player_result_test.dart -d DEVICE
///
/// Arabic RTL, then English LTR: get ready with the title, name and ring in
/// the lower part (p094); the blue quit reasons over the ghosted player
/// (p103) and back; the result with the feel subtitle (p107); the weight
/// ruler sheet (p108); the BMI sheet and its "?" (p109, p110); "Next" to
/// History with the week's kcal (p112). Each `SHOT <name>` line is followed
/// by a hold for a host `adb exec-out screencap`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const store = SharedPreferencesWorkoutSessionStore();
  const hold = Duration(seconds: 5);

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    mark('SHOT $name');
    await tester.pump(hold);
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  for (final locale in <Locale>[AzmLocales.arabic, AzmLocales.english]) {
    final l = locale.languageCode;

    testWidgets('PF2 ($l): get ready, quit reasons, result sheets, History', (
      tester,
    ) async {
      await store.clear();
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
          getReadySecondsProvider.overrideWithValue(10),
          workoutCuePlayerProvider.overrideWithValue(
            RecordingWorkoutCuePlayer(),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(localeControllerProvider.notifier).select(locale);
      await container.read(sessionControllerProvider.notifier).signIn();
      final controller = container.read(
        activeWorkoutControllerProvider.notifier,
      );
      ActiveWorkout? workout() =>
          container.read(activeWorkoutControllerProvider);

      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      final release = await backend.fetchWorkoutRelease(
        locale: l,
        workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
      );
      await controller.startFree(release: release!, contentLocale: l);
      container.read(routerProvider).go(workoutPlayerLocation);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byKey(const Key('player-get-ready')), findsOneWidget);
      await shot(tester, '${l}_p094_get_ready');
      controller.startNow();
      await tester.pumpAndSettle();

      await tap(tester, 'player-abandon');
      await tap(tester, 'quit-later');
      expect(find.byKey(const Key('quit-reasons-overlay')), findsOneWidget);
      await shot(tester, '${l}_p103_quit_reasons');
      await tap(tester, 'quit-reasons-back');
      expect(workout()!.isRunning, isTrue);

      var guard = 0;
      while (workout()!.isRunning && guard++ < 60) {
        final step = workout()!.currentStep!;
        if (step.isRest) {
          controller.skipRest();
        } else if (step.isTimed) {
          await controller.logSet(durationSeconds: step.durationSeconds);
        } else {
          await controller.logSet(reps: 10);
        }
        await tester.pumpAndSettle();
      }
      await pumpUntil(
        tester,
        () => workout()!.phase == WorkoutPhase.completed,
        reason: 'the server confirms the completion',
      );
      container.read(routerProvider).go(workoutSummaryLocation);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('feedback-feel-subtitle')), findsOneWidget);
      await shot(tester, '${l}_p107_result');

      await tap(tester, 'summary-weight-field');
      expect(find.byKey(const Key('weight-log-sheet')), findsOneWidget);
      await shot(tester, '${l}_p108_weight_sheet');
      await tap(tester, 'body-metric-save');

      await tap(tester, 'summary-height-enter');
      expect(find.byKey(const Key('bmi-sheet')), findsOneWidget);
      await shot(tester, '${l}_p109_bmi_sheet');
      await tap(tester, 'bmi-sheet-help');
      await shot(tester, '${l}_p110_bmi_help');
      await tap(tester, 'bmi-sheet-help');
      await tap(tester, 'body-metric-save');
      expect(find.byKey(const Key('summary-bmi-value')), findsOneWidget);
      await shot(tester, '${l}_p111_result_bmi');

      await tap(tester, 'summary-done');
      expect(
        container
            .read(routerProvider)
            .routerDelegate
            .currentConfiguration
            .uri
            .toString(),
        '${AzmRoutes.progressPath}/${AzmRoutes.historyPath}',
      );
      expect(find.byKey(const Key('history-week-kcal')), findsOneWidget);
      await shot(tester, '${l}_p112_history');
      await store.clear();
    });
  }
}
