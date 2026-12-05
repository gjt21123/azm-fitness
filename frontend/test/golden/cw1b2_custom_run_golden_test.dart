import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/custom_workout.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// CW1b-2 (RFC-0008 §D.10, §B.3): the custom preview (RP3b's layout with the
/// "Built by you" line and one Training section) and History with a custom
/// row and its chip, in Arabic RTL and English LTR at 100 % and 200 % on a
/// 360 × 780 dp phone. Rendered on Windows (`flutter.yml` golden policy); no
/// PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  late WorkoutHarness h;

  /// Pinned so the history's date and month are stable.
  final now = DateTime.utc(2026, 10, 29, 9);

  final squat = CustomWorkoutFixtures.exerciseIdOf('bodyweight-squat')!;
  final plank = CustomWorkoutFixtures.exerciseIdOf('plank')!;
  final jumpingJack = CustomWorkoutFixtures.exerciseIdOf('jumping-jack')!;

  CustomWorkout workout(String name) => CustomWorkout(
    id: 'w-1',
    name: name,
    restSeconds: 20,
    revision: 1,
    updatedAt: DateTime.utc(2026, 10, 29, 8),
    items: <CustomWorkoutItem>[
      CustomWorkoutItem(
        sortOrder: 1,
        exerciseId: jumpingJack,
        targetKind: TargetKind.duration,
        targetValue: 30,
      ),
      CustomWorkoutItem(
        sortOrder: 2,
        exerciseId: squat,
        targetKind: TargetKind.reps,
        targetValue: 12,
      ),
      CustomWorkoutItem(
        sortOrder: 3,
        exerciseId: plank,
        targetKind: TargetKind.duration,
        targetValue: 20,
      ),
    ],
  );

  Future<void> pumpApp(
    WidgetTester tester,
    Locale locale, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(tester.view)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void go(String location) => h.container.read(routerProvider).go(location);

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/cw1b2_$name.png'),
  );

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;
    final name = l == 'ar' ? 'تمريني الصباحي' : 'Morning';
    for (final scale in const <double>[1, 2]) {
      final s = scale == 1 ? '100' : '200';

      group('CW1b-2 ($l, $s %)', () {
        setUp(() {
          h = WorkoutHarness(
            backend: MockBackend(clock: () => now),
            // The History calendar shows the month after the custom workout.
            overrides: [nowProvider.overrideWithValue(DateTime(2026, 11, 9))],
          );
        });
        tearDown(() => h.dispose());

        testWidgets('custom preview (§D.10)', (tester) async {
          h.backend.putCustomWorkout(workout(name));
          await pumpApp(tester, locale, textScale: scale);
          go(AzmRoutes.customWorkoutPreviewLocation('w-1'));
          await tester.pumpAndSettle();
          await shot('preview_${l}_$s');
        });

        testWidgets('history with a custom row (§B.3)', (tester) async {
          h.backend.putCustomWorkout(workout(name));
          final library = await h.backend.fetchCustomLibrary(locale: l);
          await h.backend.startCustomWorkout(
            clientSessionId: 'golden-custom',
            customWorkoutId: 'w-1',
            title: name,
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
            clientSessionId: 'golden-custom',
            finishedAt: now.subtract(const Duration(minutes: 10)),
            activeDurationSeconds: 600,
          );
          await pumpApp(tester, locale, textScale: scale);
          go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
          await tester.pumpAndSettle();
          // The row sits under the month calendar: bring it and its chip
          // into the shot.
          final row = (await h.backend.fetchSessionHistory()).single;
          await tester.ensureVisible(
            find.byKey(Key('history-custom-chip-${row.id}')),
          );
          await tester.pumpAndSettle();
          await shot('history_${l}_$s');
        });
      });
    }
  }
}
