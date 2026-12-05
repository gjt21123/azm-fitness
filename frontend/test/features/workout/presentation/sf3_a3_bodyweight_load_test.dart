import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/workout_substitutions.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// SF3-A3: the player hides the load (kg/lb) stepper and sends no load for a
/// bodyweight set, shows it and sends one for a loaded move, and a
/// substituted item follows the substitute's own rule.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester) async {
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go(workoutPlayerLocation);
    await tester.pumpAndSettle();
  }

  /// The dark work card can push its own actions below the fold on the fixed
  /// test viewport (`workout_screens_test.dart`'s own rule).
  Future<void> tapKey(WidgetTester tester, String key) async {
    final target = find.byKey(Key(key));
    await tester.scrollUntilVisible(
      target,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('workout-player')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('a bodyweight set (push-up) hides the load stepper and sends '
      'no load', (tester) async {
    await h.startDayTwo();
    h.tick(const Duration(seconds: 60));
    await h.settle();
    await pumpApp(tester);
    expect(h.workout!.session.stepIndex, 1, reason: 'push-up set 1');

    expect(find.byKey(const Key('player-load-value')), findsNothing);
    expect(find.text('Load (kg)'), findsNothing);

    await tapKey(tester, 'player-log-set');
    final logged = h.workout!.session.setLogs.last;
    expect(logged.reps, 8);
    expect(logged.loadKg, isNull);
    h.dispose();
  });

  testWidgets('a loaded set (dumbbell shoulder press) shows the load '
      'stepper and sends what is entered', (tester) async {
    await h.startDumbbellUpperFree();
    await pumpApp(tester);
    expect(h.workout!.session.stepIndex, 0);

    expect(find.byKey(const Key('player-load-value')), findsOneWidget);
    expect(find.text('Load (kg)'), findsOneWidget);
    await tapKey(tester, 'player-load-increase');
    expect(
      tester.widget<Text>(find.byKey(const Key('player-load-value'))).data,
      '1',
    );

    await tapKey(tester, 'player-log-set');
    final logged = h.workout!.session.setLogs.last;
    expect(logged.reps, 8);
    expect(logged.loadKg, 1);
    h.dispose();
  });

  testWidgets('Arabic RTL: the same rule, hidden on the bodyweight item', (
    tester,
  ) async {
    h.container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.arabic);
    await h.startDayTwo();
    h.tick(const Duration(seconds: 60));
    await h.settle();
    await pumpApp(tester);

    expect(find.byKey(const Key('player-load-value')), findsNothing);
    expect(find.text('الحمل (كجم)'), findsNothing);
    h.dispose();
  });

  testWidgets('Arabic RTL: shown on the loaded free workout', (tester) async {
    h.container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.arabic);
    await h.startDumbbellUpperFree(locale: 'ar');
    await pumpApp(tester);

    expect(find.byKey(const Key('player-load-value')), findsOneWidget);
    expect(find.text('الحمل (كجم)'), findsOneWidget);
    h.dispose();
  });

  testWidgets('a substituted item follows the substitute: a bodyweight '
      'push-up swapped for a loaded exercise shows the stepper', (
    tester,
  ) async {
    // A full round trip through `start_workout`'s own substitution
    // validation needs the loaded exercise to be a named alternative of the
    // push-up, which the mock does not model; the swap itself
    // (`applyPreviewSubstitutions`, exactly what the preview sends) is
    // proven directly instead, by restoring a document already carrying it
    // — the same mechanism `active_workout_controller.dart`'s `_start` uses.
    await h.startDayTwo();
    h.tick(const Duration(seconds: 60));
    await h.settle();
    final pushUp = h.workout!.session.plan.exercises[1];
    expect(pushUp.displayName, 'Push-up');
    final dumbbellExercise = (await h.release(
      FreeWorkoutFixtures.dumbbellUpperReleaseId,
    )).blocks.single.items.single.exercise!;
    final substituted = applyPreviewSubstitutions(
      h.workout!.session.plan,
      <String, ExerciseReleaseSummary>{pushUp.workoutItemId: dumbbellExercise},
    );
    await h.store.save(h.workout!.session.copyWith(plan: substituted));

    final restarted = WorkoutHarness.restarted(h);
    addTearDown(restarted.dispose);
    await restarted.controller.restore();
    await restarted.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: restarted.container,
        child: const AzmApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tapKey(tester, 'player-resume');
    expect(
      restarted.workout!.currentExercise!.displayName,
      'Dumbbell shoulder press',
    );

    expect(find.byKey(const Key('player-load-value')), findsOneWidget);
    expect(find.text('Load (kg)'), findsOneWidget);
    h.dispose();
    restarted.dispose();
  });
}
