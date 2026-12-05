import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// D-034: the workout-summary hook that triggers the store-review prompt.
/// The summary screen is mounted directly (no sign-in/router needed) so
/// each case only exercises `WorkoutSummaryScreen`'s own listener against
/// the real `ActiveWorkoutController` state machine, with [FakeReviewGate]
/// and [InMemoryReviewPromptStore] standing in for the plugin and the
/// device store (wired by `WorkoutHarness`).
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() async {
    await h.settle();
    h.dispose();
  });

  Widget host(ProviderContainer container) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: AzmLocales.english,
        supportedLocales: AzmLocales.supported,
        localizationsDelegates: const <LocalizationsDelegate<Object>>[
          AppL10n.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const WorkoutSummaryScreen(),
      ),
    );
  }

  /// Drives day one's single timed set to a server-confirmed completion.
  Future<void> completeDayOne(WidgetTester tester) async {
    final enrollment = await h.enroll();
    await h.controller.start(
      enrollmentId: enrollment.enrollmentId,
      programDayId: Fixture.dayOne,
      release: await h.release(MockBackend.workoutReleaseOneId),
      contentLocale: 'en',
    );
    for (var i = 0; i < 60; i++) {
      h.tick();
    }
    await h.settle();
    expect(h.workout!.phase, WorkoutPhase.completed);
    expect(h.workout!.syncState, WorkoutSyncState.synced);
  }

  testWidgets('the first confirmed completed workout asks once', (
    tester,
  ) async {
    await completeDayOne(tester);
    await tester.pumpWidget(host(h.container));
    await tester.pumpAndSettle();

    expect(find.text("Nice, you've completed the workout!"), findsOneWidget);
    expect(h.reviewGate.requestCount, 1);
    expect(await h.reviewPromptStore.hasAsked(), isTrue);
  });

  testWidgets('a second completed workout never asks again', (tester) async {
    await completeDayOne(tester);
    await tester.pumpWidget(host(h.container));
    await tester.pumpAndSettle();
    expect(h.reviewGate.requestCount, 1);

    await h.controller.dismiss();
    await completeDayOne(tester);
    await tester.pumpWidget(host(h.container));
    await tester.pumpAndSettle();

    expect(h.reviewGate.requestCount, 1);
  });

  testWidgets('ending a workout early never asks', (tester) async {
    await h.startDayTwo();
    await h.controller.logSet(reps: 8, loadKg: 10);
    await h.controller.abandon();
    await h.controller.flush();
    expect(h.workout!.phase, WorkoutPhase.abandoned);

    await tester.pumpWidget(host(h.container));
    await tester.pumpAndSettle();

    expect(find.text('Workout ended early'), findsOneWidget);
    expect(h.reviewGate.requestCount, 0);
  });

  testWidgets('a zero-set workout (D-033 abandon) never asks', (tester) async {
    await h.startDayTwo();
    var guard = 0;
    while (h.workout!.isRunning && guard++ < 50) {
      if (h.workout!.currentStep?.isRest ?? false) {
        h.controller.skipRest();
      } else {
        await h.controller.skipSet();
      }
    }
    await h.settle();
    await h.controller.flush();
    expect(h.workout!.phase, WorkoutPhase.abandoned);
    expect(h.workout!.session.localTotals.completedSets, 0);

    await tester.pumpWidget(host(h.container));
    await tester.pumpAndSettle();

    expect(h.reviewGate.requestCount, 0);
  });

  testWidgets('a platform failure never breaks the summary screen', (
    tester,
  ) async {
    h.reviewGate.failure = Exception('store unavailable');
    await completeDayOne(tester);

    await tester.pumpWidget(host(h.container));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text("Nice, you've completed the workout!"), findsOneWidget);
    expect(find.byKey(const Key('summary-synced')), findsOneWidget);
    // The attempt still counts: a platform failure is not a reason to ask
    // again on the next completed workout either.
    expect(await h.reviewPromptStore.hasAsked(), isTrue);
  });
}
