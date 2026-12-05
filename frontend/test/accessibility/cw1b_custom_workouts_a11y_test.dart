import 'dart:async';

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

import '../support/workout_test_harness.dart';

/// CW1b (RFC-0008 §I.2 criterion 5): the S20 guidelines (tap targets,
/// labelled tap targets, text contrast) on the custom workouts list, the add
/// sheet, the filter sheet and the builder, in both locales, and contrast in
/// dark.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  final squat = CustomWorkoutFixtures.exerciseIdOf('bodyweight-squat')!;
  final plank = CustomWorkoutFixtures.exerciseIdOf('plank')!;

  Future<void> open(
    WidgetTester tester,
    Locale locale,
    String location, {
    ThemeMode theme = ThemeMode.light,
  }) async {
    h.backend.putCustomWorkout(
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
    h.container.read(routerProvider).go(AzmRoutes.customWorkoutsPath);
    await tester.pumpAndSettle();
    if (location != AzmRoutes.customWorkoutsPath) {
      unawaited(h.container.read(routerProvider).push(location));
      await tester.pumpAndSettle();
    }
  }

  Future<void> meetsAll(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  }

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    testWidgets('list ($l)', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, locale, AzmRoutes.customWorkoutsPath);
      await meetsAll(tester);
      handle.dispose();
    });

    testWidgets('add sheet with a choice ($l)', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, locale, AzmRoutes.customWorkoutEditLocation());
      await tester.tap(find.byKey(Key('custom-add-toggle-recommended-$squat')));
      await tester.pumpAndSettle();
      await meetsAll(tester);
      handle.dispose();
    });

    testWidgets('filter sheet ($l)', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, locale, AzmRoutes.customWorkoutEditLocation());
      await tester.tap(find.byKey(const Key('custom-add-filter')));
      await tester.pumpAndSettle();
      await meetsAll(tester);
      handle.dispose();
    });

    testWidgets('builder ($l)', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, locale, AzmRoutes.customWorkoutEditLocation('w-1'));
      await meetsAll(tester);
      handle.dispose();
    });
  }

  testWidgets('dark: list and builder contrast', (tester) async {
    final handle = tester.ensureSemantics();
    await open(
      tester,
      AzmLocales.english,
      AzmRoutes.customWorkoutEditLocation('w-1'),
      theme: ThemeMode.dark,
    );
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });
}
