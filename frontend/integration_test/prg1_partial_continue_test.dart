import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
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

/// PRG1 on the device, on contract mocks, with the real SharedPreferences
/// store (RFC-0010 §C.3–§C.5; awaiting device, DV3):
///
///   flutter test integration_test/prg1_partial_continue_test.dart -d DEVICE
///
/// Arabic RTL, then English LTR: a free workout quit after its first
/// exercise's set is "saved as x% done" on the summary; History shows the
/// row as partly done; its preview offers "Continue · x% done" beside
/// "Restart" (Continue at the reading start); Continue opens the player on
/// the second exercise. Each `SHOT <name>` line is followed by a hold for a
/// host `adb exec-out screencap`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const store = SharedPreferencesWorkoutSessionStore();
  const hold = Duration(seconds: 5);

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    mark('SHOT $name');
    await tester.pump(hold);
  }

  for (final locale in <Locale>[AzmLocales.arabic, AzmLocales.english]) {
    final l = locale.languageCode;

    testWidgets('PRG1 ($l): quit saved as partial, then Continue from '
        'History', (tester) async {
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
          getReadySecondsProvider.overrideWithValue(0),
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
      await tester.pumpAndSettle();

      // Every set of the first exercise, then quit.
      var guard = 0;
      while (workout()!.currentExercise!.sortOrder == 1 && guard++ < 30) {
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
      await controller.abandon();
      await pumpUntil(
        tester,
        () => workout()!.session.abandonResult != null,
        reason: 'the server answers the verdict',
      );
      expect(workout()!.session.abandonResult!.isPartial, isTrue);
      container.read(routerProvider).go(workoutSummaryLocation);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('summary-quit-saved')), findsOneWidget);
      await shot(tester, '${l}_summary_saved_partial');

      await controller.dismiss();
      container
          .read(routerProvider)
          .go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
      await tester.pumpAndSettle();
      final source = (await backend.fetchSessionHistory()).single;
      expect(source.status, WorkoutSessionStatus.partial);
      expect(find.byKey(Key('history-status-${source.id}')), findsOneWidget);
      await shot(tester, '${l}_history_partial_row');

      await tester.tap(find.byKey(Key('history-session-${source.id}')));
      await tester.pumpAndSettle();
      final resume = find.byKey(const Key('workout-history-continue'));
      final restart = find.byKey(const Key('workout-history-restart'));
      await tester.ensureVisible(resume);
      await tester.pumpAndSettle();
      final continueFirst = l == 'ar'
          ? tester.getCenter(resume).dx > tester.getCenter(restart).dx
          : tester.getCenter(resume).dx < tester.getCenter(restart).dx;
      expect(continueFirst, isTrue);
      await shot(tester, '${l}_preview_continue_restart');

      await tester.tap(resume);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workout-player')), findsOneWidget);
      expect(workout()!.currentExercise!.sortOrder, 2);
      await shot(tester, '${l}_player_resumed_second_exercise');
      mark('PRG1-$l-RESUMED client=${workout()!.clientSessionId}');

      await controller.abandon();
      await controller.dismiss();
      await store.clear();
    });
  }
}
