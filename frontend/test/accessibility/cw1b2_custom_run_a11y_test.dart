import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/custom_workout.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/workout_test_harness.dart';

/// CW1b-2 (RFC-0008 §I.2 criterion 5): the S20 guidelines (tap targets,
/// labelled tap targets, text contrast) on the custom preview, with an
/// unavailable exercise too, and on History with a custom row, in both
/// locales, and contrast in dark.
void main() {
  late WorkoutHarness h;
  final now = DateTime.utc(2026, 10, 29, 9);

  setUp(() => h = WorkoutHarness(backend: MockBackend(clock: () => now)));
  tearDown(() => h.dispose());

  final squat = CustomWorkoutFixtures.exerciseIdOf('bodyweight-squat')!;
  final plank = CustomWorkoutFixtures.exerciseIdOf('plank')!;

  Future<void> open(
    WidgetTester tester,
    Locale locale,
    String location, {
    ThemeMode theme = ThemeMode.light,
  }) async {
    tester.view.physicalSize = const Size(1080, 2340);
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

  void seed(Locale locale) => h.backend.putCustomWorkout(
    CustomWorkout(
      id: 'w-1',
      name: locale == AzmLocales.arabic ? 'تمريني' : 'Morning',
      restSeconds: 20,
      revision: 1,
      updatedAt: DateTime.utc(2026, 10, 29, 8),
      items: <CustomWorkoutItem>[
        CustomWorkoutItem(
          sortOrder: 1,
          exerciseId: squat,
          targetKind: TargetKind.reps,
          targetValue: 12,
        ),
        CustomWorkoutItem(
          sortOrder: 2,
          exerciseId: plank,
          targetKind: TargetKind.duration,
          targetValue: 30,
        ),
      ],
    ),
  );

  Future<void> meetsAll(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  }

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    testWidgets('preview ($l)', (tester) async {
      final handle = tester.ensureSemantics();
      seed(locale);
      await open(tester, locale, AzmRoutes.customWorkoutPreviewLocation('w-1'));
      expect(find.byKey(const Key('custom-preview')), findsOneWidget);
      await meetsAll(tester);
      handle.dispose();
    });

    testWidgets('preview with an unavailable exercise ($l)', (tester) async {
      final handle = tester.ensureSemantics();
      seed(locale);
      h.backend.unlistCustomExercise(plank, at: DateTime.utc(2026));
      await open(tester, locale, AzmRoutes.customWorkoutPreviewLocation('w-1'));
      expect(
        find.byKey(const Key('custom-preview-unavailable-note')),
        findsOneWidget,
      );
      await meetsAll(tester);
      handle.dispose();
    });

    testWidgets('history with a custom row ($l)', (tester) async {
      final handle = tester.ensureSemantics();
      seed(locale);
      final library = await h.backend.fetchCustomLibrary(locale: l);
      await h.backend.startCustomWorkout(
        clientSessionId: 'a11y-custom',
        customWorkoutId: 'w-1',
        title: locale == AzmLocales.arabic ? 'تمريني' : 'Morning',
        restSeconds: 20,
        items: <CustomWorkoutStartItem>[
          CustomWorkoutStartItem(
            exerciseReleaseId: library
                .firstWhere((entry) => entry.exerciseId == squat)
                .release
                .id,
            targetKind: TargetKind.reps,
            targetValue: 12,
          ),
        ],
        startedAt: now.subtract(const Duration(minutes: 30)),
      );
      await h.backend.completeWorkout(
        clientSessionId: 'a11y-custom',
        finishedAt: now.subtract(const Duration(minutes: 10)),
        activeDurationSeconds: 600,
      );
      await open(
        tester,
        locale,
        '${AzmRoutes.progressPath}/${AzmRoutes.historyPath}',
      );
      final row = (await h.backend.fetchSessionHistory()).single;
      expect(find.byKey(Key('history-custom-chip-${row.id}')), findsOneWidget);
      await meetsAll(tester);
      handle.dispose();
    });
  }

  testWidgets('dark: preview contrast', (tester) async {
    final handle = tester.ensureSemantics();
    seed(AzmLocales.english);
    await open(
      tester,
      AzmLocales.english,
      AzmRoutes.customWorkoutPreviewLocation('w-1'),
      theme: ThemeMode.dark,
    );
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });
}
