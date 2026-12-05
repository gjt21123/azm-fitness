import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// FW2b goldens (UI-18 and the UI-13 free row), Arabic RTL and English LTR
/// at 100% and 200% text scale: the Discover free-workout list (full-body
/// cell with a Premium lock) and the history with a free row above a
/// programme row.
void main() {
  setUpAll(loadAzmGoldenFonts);

  final goldenNow = DateTime(2026, 9, 8, 12);

  ProviderContainer container(Locale locale, MockBackend backend) {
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
        nowProvider.overrideWithValue(goldenNow),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    return container;
  }

  Future<MockBackend> historyBackend() async {
    final backend = MockBackend(clock: () => goldenNow);
    final enrollment = await backend.enrollInProgram(
      clientEnrollmentId: Fixture.clientEnrollmentId,
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    final startedAt = goldenNow.subtract(const Duration(hours: 3));
    await backend.startWorkout(
      clientSessionId: 'golden-programme',
      enrollmentId: enrollment.enrollmentId,
      programDayId: Fixture.dayOne,
      startedAt: startedAt,
    );
    await backend.completeWorkout(
      clientSessionId: 'golden-programme',
      finishedAt: startedAt.add(const Duration(minutes: 10)),
      activeDurationSeconds: 300,
    );
    await backend.startFreeWorkout(
      clientSessionId: 'fw2b-free',
      workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
      startedAt: goldenNow.subtract(const Duration(minutes: 40)),
    );
    await backend.completeWorkout(
      clientSessionId: 'fw2b-free',
      finishedAt: goldenNow.subtract(const Duration(minutes: 20)),
      activeDurationSeconds: 900,
    );
    return backend;
  }

  Future<void> pumpAt(
    WidgetTester tester,
    ProviderContainer container,
    double textScale,
    String location,
  ) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(
          container: container,
          child: const AzmApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  for (final scale in <double>[1.0, 2.0]) {
    final scaleLabel = scale == 1.0 ? '100' : '200';
    for (final locale in AzmLocales.supported) {
      final localeLabel = locale.languageCode;

      testWidgets('free-workout list ($localeLabel, $scaleLabel%)', (
        tester,
      ) async {
        final c = container(locale, MockBackend(clock: () => goldenNow));
        addTearDown(c.dispose);
        await pumpAt(
          tester,
          c,
          scale,
          '${AzmRoutes.exercisesPath}/${AzmRoutes.freeWorkoutsPath}',
        );
        await expectLater(
          find.byKey(const Key('free-workouts-list')),
          matchesGoldenFile(
            'goldens/fw2b_free_workout_list_${localeLabel}_$scaleLabel.png',
          ),
        );
      });

      testWidgets('history with a free row ($localeLabel, $scaleLabel%)', (
        tester,
      ) async {
        final c = container(locale, await historyBackend());
        addTearDown(c.dispose);
        await pumpAt(
          tester,
          c,
          scale,
          '${AzmRoutes.progressPath}/${AzmRoutes.historyPath}',
        );
        await expectLater(
          find.byKey(const Key('history-shell')),
          matchesGoldenFile(
            'goldens/fw2b_history_free_row_${localeLabel}_$scaleLabel.png',
          ),
        );
      });
    }
  }
}
