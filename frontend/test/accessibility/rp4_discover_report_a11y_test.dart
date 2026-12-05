import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_body_metrics.dart';
import '../support/workout_test_harness.dart';

/// RP4: the S20 guidelines (tap targets, labelled tap targets, text
/// contrast) on the rebuilt Discover, Report, History and weight sheet, in
/// both locales, and contrast in dark.
void main() {
  final now = DateTime.utc(2026, 10, 20, 9);
  late WorkoutHarness h;

  tearDown(() => h.dispose());

  Future<void> open(
    WidgetTester tester,
    Locale locale,
    String location, {
    ThemeMode theme = ThemeMode.light,
  }) async {
    final backend = MockBackend(clock: () => now);
    await backend.startFreeWorkout(
      clientSessionId: 'rp4-a11y',
      workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
      startedAt: now.subtract(const Duration(minutes: 30)),
    );
    await backend.completeWorkout(
      clientSessionId: 'rp4-a11y',
      finishedAt: now.subtract(const Duration(minutes: 10)),
      activeDurationSeconds: 900,
    );
    h = WorkoutHarness(
      backend: backend,
      overrides: <Override>[
        nowProvider.overrideWithValue(now.toLocal()),
        bodyMetricsSourceProvider.overrideWithValue(
          FakeBodyMetricsSource(
            weights: <WeightEntry>[
              WeightEntry(day: DateTime(2026, 10, 20), kg: 76.3),
            ],
            heightCm: 175,
          ),
        ),
      ],
    );
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    if (theme != ThemeMode.light) {
      await h.container
          .read(themeModeControllerProvider.notifier)
          .select(theme);
    }
    h.container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Future<void> meetsAll(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  }

  final screens = <String, String>{
    'Discover': AzmRoutes.exercisesPath,
    'Report': AzmRoutes.progressPath,
    'History': '${AzmRoutes.progressPath}/${AzmRoutes.historyPath}',
  };

  for (final locale in AzmLocales.supported) {
    final lang = locale.languageCode;
    for (final entry in screens.entries) {
      testWidgets('${entry.key} meets the guidelines ($lang)', (tester) async {
        final handle = tester.ensureSemantics();
        await open(tester, locale, entry.value);
        await meetsAll(tester);
        handle.dispose();
      });
    }

    testWidgets('the weight sheet meets the guidelines ($lang)', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, locale, AzmRoutes.progressPath);
      await tester.tap(find.byKey(const Key('report-weight-log')));
      await tester.pumpAndSettle();
      await meetsAll(tester);
      handle.dispose();
    });
  }

  for (final entry in screens.entries) {
    testWidgets('${entry.key} meets contrast in dark', (tester) async {
      final handle = tester.ensureSemantics();
      await open(
        tester,
        AzmLocales.english,
        entry.value,
        theme: ThemeMode.dark,
      );
      expect(
        Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
        Brightness.dark,
      );
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }
}
