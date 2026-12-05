import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/models/custom_workout.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// CW1b (RFC-0008 §D; 1.8.0 `p077`–`p080` and the [WIREFRAME] screens): the
/// empty list, the list with workouts, the add sheet with one exercise
/// chosen, the filter sheet and the builder, in Arabic RTL and English LTR
/// at 100 % and 200 % on a 360 × 780 dp phone. Rendered on Windows
/// (`flutter.yml` golden policy); no PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  late WorkoutHarness h;

  final squat = CustomWorkoutFixtures.exerciseIdOf('bodyweight-squat')!;
  final plank = CustomWorkoutFixtures.exerciseIdOf('plank')!;
  final jumpingJack = CustomWorkoutFixtures.exerciseIdOf('jumping-jack')!;

  CustomWorkout workout(String id, String name, int minute) => CustomWorkout(
    id: id,
    name: name,
    restSeconds: 20,
    revision: 1,
    updatedAt: DateTime.utc(2026, 10, 29, 8, minute),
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

  Future<void> tap(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/cw1b_$name.png'),
  );

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;
    for (final scale in const <double>[1, 2]) {
      final s = scale == 1 ? '100' : '200';

      group('CW1b ($l, $s %)', () {
        setUp(() => h = WorkoutHarness());
        tearDown(() => h.dispose());

        testWidgets('empty list (p080)', (tester) async {
          await pumpApp(tester, locale, textScale: scale);
          go(AzmRoutes.customWorkoutsPath);
          await tester.pumpAndSettle();
          await shot('list_empty_${l}_$s');
        });

        testWidgets('list with workouts', (tester) async {
          h.backend
            ..putCustomWorkout(
              workout('w-1', l == 'ar' ? 'تمريني الصباحي' : 'Morning', 1),
            )
            ..putCustomWorkout(
              workout('w-2', l == 'ar' ? 'تمرين الساقين' : 'Legs day', 2),
            );
          await pumpApp(tester, locale, textScale: scale);
          go(AzmRoutes.customWorkoutsPath);
          await tester.pumpAndSettle();
          await shot('list_${l}_$s');
        });

        testWidgets('add sheet, one chosen (p077/p079)', (tester) async {
          await pumpApp(tester, locale, textScale: scale);
          go(AzmRoutes.customWorkoutEditLocation());
          await tester.pumpAndSettle();
          await tap(tester, 'custom-add-toggle-recommended-$squat');
          await shot('add_sheet_${l}_$s');
        });

        testWidgets('filter sheet (p078)', (tester) async {
          await pumpApp(tester, locale, textScale: scale);
          go(AzmRoutes.customWorkoutEditLocation());
          await tester.pumpAndSettle();
          await tap(tester, 'custom-add-filter');
          await tap(tester, 'custom-filter-area-legs');
          await shot('filter_sheet_${l}_$s');
        });

        testWidgets('builder', (tester) async {
          h.backend.putCustomWorkout(
            workout('w-1', l == 'ar' ? 'تمريني الصباحي' : 'Morning', 1),
          );
          await pumpApp(tester, locale, textScale: scale);
          // CW1b-2: the card opens the preview; the builder is the list's
          // child page, as it was when the card opened it.
          go(AzmRoutes.customWorkoutEditLocation('w-1'));
          await tester.pumpAndSettle();
          await shot('builder_${l}_$s');
        });
      });
    }
  }
}
