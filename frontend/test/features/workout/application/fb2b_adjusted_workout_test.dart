import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/plan_adjustment.dart';
import 'package:azm_app/features/workout/domain/workout_plan.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// RFC-0004 §C.4 and §D.3 "Labels after a change" on the device side: the
/// offline prediction scales with the level last read, the server snapshot
/// wins when `start_workout` answers, and the player and the history show
/// "Adjusted: …" from the snapshot's `adjustment`.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  ItemSnapshot straight(WorkoutPlan plan) =>
      plan.exercises.firstWhere((e) => e.block.kind == BlockKind.straight).item;

  Future<String> enrollAt(int level) async {
    final enrollmentId = (await h.enroll()).enrollmentId;
    await h.backend.adjustProgramDifficulty(
      clientAdjustmentId: 'level',
      enrollmentId: enrollmentId,
      level: level,
      source: AdjustmentSource.userChoice,
    );
    return enrollmentId;
  }

  Future<void> startDayTwo(String enrollmentId) async => h.controller.start(
    enrollmentId: enrollmentId,
    programDayId: Fixture.dayTwo,
    release: await h.release(MockBackend.workoutReleaseTwoId),
    contentLocale: 'en',
  );

  test('offline, the prediction scales with the level last read', () async {
    final enrollmentId = await enrollAt(1);
    // The schedule read the level before the connection dropped.
    await h.container.read(currentAdjustmentProvider(enrollmentId).future);
    h.backend.failNextWithKind(
      MockOperation.startWorkout,
      AzmErrorKind.network,
    );
    await startDayTwo(enrollmentId);
    await h.settle();
    final plan = h.workout!.plan;
    expect(plan.hasSnapshot, isFalse);
    expect((straight(plan).targetMin, straight(plan).targetMax), (10, 14));
    expect(plan.adjustmentLevel, 1);
  });

  test('the server snapshot wins over a prediction at another level', () async {
    // Nothing read the level on this device: the prediction is level 0.
    final enrollmentId = await enrollAt(-2);
    await startDayTwo(enrollmentId);
    await h.settle();
    final plan = h.workout!.plan;
    expect(plan.hasSnapshot, isTrue);
    // 8–12 at −2: round(4.8) = 5, round(7.2) = 7.
    expect((straight(plan).targetMin, straight(plan).targetMax), (5, 7));
    expect(plan.adjustmentLevel, -2);
    // The stored document carries the server's prescription across a restart.
    final restarted = WorkoutHarness.restarted(h);
    addTearDown(restarted.dispose);
    await restarted.controller.restore();
    expect(restarted.workout!.plan.adjustmentLevel, -2);
  });

  testWidgets('the player and the history show "Adjusted: …"', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    h.container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.english);
    final enrollmentId = await enrollAt(1);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await startDayTwo(enrollmentId);
    await h.settle();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    h.container.read(routerProvider).go(workoutPlayerLocation);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('adjusted-plan-label')), findsOneWidget);
    expect(find.text('Adjusted: a little harder'), findsOneWidget);

    await h.controller.abandon();
    await h.settle();
    h.container
        .read(routerProvider)
        .go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
    await tester.pumpAndSettle();
    expect(find.text('Adjusted: a little harder'), findsOneWidget);

    h.container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.arabic);
    await tester.pumpAndSettle();
    expect(find.text('معدّلة: أصعب قليلاً'), findsOneWidget);
    h.dispose();
  });
}
