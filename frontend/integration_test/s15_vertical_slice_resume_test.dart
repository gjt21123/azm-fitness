import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// S15 phase B, in a fresh process after the host force-stopped the app that
/// phase A left mid-workout and offline: the session restores from the
/// device store paused with the same identity, the set queued offline
/// replays, the workout completes with the server's totals and the schedule
/// advances; a second session is abandoned; a third is closed by the server
/// while the device still holds it; the program is left; and a start on an
/// enrollment left elsewhere is refused with its localized reason and
/// discarded. English LTR.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const homeStartRelease = '81000000-0000-4000-8000-000000000001';
  const dayOne = '82000000-0000-4000-8000-000000000001';
  const dayFour = '82000000-0000-4000-8000-000000000002';
  const foundationsDayOne = '82000000-0000-4000-8000-000000000003';
  const hold = Duration(seconds: 3);

  testWidgets('phase B: resume after a kill, complete, abandon, converge, leave', (
    tester,
  ) async {
    final env = E2eEnv.fromEnvironment();
    final container = await bootstrapForE2e();
    addTearDown(container.dispose);
    await signInAndOnboard(container, env);
    final backend = container.read(backendProvider);
    final controller = container.read(activeWorkoutControllerProvider.notifier);
    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;
    ActiveWorkout? maybeWorkout() =>
        container.read(activeWorkoutControllerProvider);
    String location() => container
        .read(routerProvider)
        .routerDelegate
        .currentConfiguration
        .uri
        .toString();

    Future<void> tapVisible(Finder finder, {bool Function()? until}) =>
        tapReliably(tester, finder, until: until);

    Future<void> logSet(num primary, {num? load}) async {
      final before = workout().session.setLogs.length;
      await setStepper(tester, 'player-primary', primary);
      if (load != null) await setStepper(tester, 'player-load', load);
      await tester.pumpAndSettle();
      await tapVisible(
        find.byKey(const Key('player-log-set')),
        until: () => workout().session.setLogs.length == before + 1,
      );
    }

    Future<void> skipRestIfShown() async {
      if (workout().currentStep?.isRest != true) return;
      final index = workout().session.stepIndex;
      await tapVisible(
        find.byKey(const Key('player-skip-rest')),
        until: () => workout().session.stepIndex != index,
      );
    }

    // RP3: the reference player has no "skip set" control (its Skip skips
    // the exercise), so one set is skipped on the controller; the replay
    // and the totals below are unchanged.
    Future<void> skipSet() async {
      final before = workout().session.setLogs.length;
      await controller.skipSet();
      await pumpUntil(
        tester,
        () => workout().session.setLogs.length == before + 1,
        reason: 'the skipped set is recorded',
      );
      await tester.pumpAndSettle();
      await skipRestIfShown();
    }

    // --- Restore from the device store in a new process ----------------------
    await controller.restore();
    final restored = maybeWorkout();
    expect(restored, isNotNull, reason: 'phase A left a workout on the device');
    expect(restored!.phase, WorkoutPhase.paused);
    expect(restored.resumedFromStorage, isTrue);
    if (E2eEnv.expectedSession.isNotEmpty) {
      expect(restored.clientSessionId, E2eEnv.expectedSession);
    }
    expect(restored.session.startSynced, isTrue);
    // SF2c (DEF-07): block 1 gained two items, block 2 gained one; phase A
    // stored 3 single-set block-1 items plus the squat's 3 sets (2 synced,
    // 1 still pending) before pausing — 6 set logs, matching the stored
    // document phase A persisted.
    expect(restored.session.setLogs, hasLength(6));
    mark(
      'RESTORED ${restored.clientSessionId} '
      'pending=${restored.session.pendingSetLogs.length}',
    );
    // restore() started the replay of the set queued offline.
    await pumpUntil(
      tester,
      () => workout().session.pendingSetLogs.isEmpty && workout().isSynced,
      reason: 'the set queued offline replays after the restart',
    );
    expect(workout().session.setLogs.last.outcome, SetLogOutcome.created);

    container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.english);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    expect(location(), workoutPlayerLocation, reason: 'resume gate');
    expect(find.byKey(const Key('workout-player')), findsOneWidget);
    expect(find.byKey(const Key('player-resume')), findsOneWidget);
    expect(
      Directionality.of(
        tester.element(find.byKey(const Key('workout-player'))),
      ),
      TextDirection.ltr,
    );
    await tester.pump(hold);

    // --- Finish the workout: rest, push-ups skipped, one loaded glute set,
    // then SF2c's two new items (superman hold, dead bug), also skipped ----
    await tapVisible(find.byKey(const Key('player-resume')));
    await skipRestIfShown();
    expect(find.text('Incline Push-up'), findsWidgets);
    for (var set = 1; set <= 3; set++) {
      await skipSet();
    }
    expect(find.text('Glute Bridge'), findsWidgets);
    await logSet(12, load: 5);
    await skipRestIfShown();
    for (var set = 1; set <= 2; set++) {
      await skipSet();
    }
    expect(find.text('Superman Hold'), findsWidgets);
    for (var set = 1; set <= 2; set++) {
      await skipSet();
    }
    expect(find.text('Dead Bug'), findsWidgets);
    await controller.skipSet();
    await pumpUntil(
      tester,
      () => workout().isFinished && workout().isSynced,
      reason: 'complete_workout answers',
    );
    await tester.pumpAndSettle();
    expect(location(), workoutSummaryLocation);
    expect(find.text("Nice, you've completed the workout!"), findsOneWidget);
    expect(find.byKey(const Key('summary-synced')), findsOneWidget);
    final completed = workout();
    expect(completed.hasServerTotals, isTrue);
    final totals = completed.totals;
    // SF2c (DEF-07): high knees + bird dog + block-1 squat + block-2 squat
    // (3 sets) + 1 glute set completed = 7; 3 push-ups + 2 glute + 2
    // superman + 1 dead bug skipped = 8. High knees is the only logged
    // duration set (30 s); only the loaded glute set (12 reps @ 5 kg)
    // contributes volume.
    expect(
      totals.completedSets,
      7,
      reason: 'high knees + bird dog + 4 squat sets (1 + 3) + 1 glute',
    );
    expect(totals.skippedSets, 8);
    expect(totals.totalReps, 58);
    expect(totals.totalVolumeKg, 60);
    expect(totals.totalDurationSeconds, 30);
    expect(completed.session.completionResult!.alreadyCompleted, isFalse);
    expect(
      completed.session.completionResult!.enrollment!.status,
      EnrollmentStatus.active,
    );
    mark(
      'COMPLETED sets=${totals.completedSets} skipped=${totals.skippedSets} '
      'reps=${totals.totalReps} volume=${totals.totalVolumeKg} '
      'active=${completed.session.completionResult!.activeDurationSeconds}',
    );
    await tester.pump(hold);
    await tapVisible(find.byKey(const Key('summary-done')));
    expect(location(), AzmRoutes.homePath);
    expect(find.byKey(const Key('home-today-done')), findsOneWidget);

    // --- The schedule advanced --------------------------------------------------
    container
        .read(routerProvider)
        .go(programScheduleLocation(homeStartRelease));
    await tester.pumpAndSettle();
    final schedule = await container.read(programScheduleProvider.future);
    expect(schedule!.dayById(dayOne)!.isCompleted, isTrue);
    expect(schedule.dayById(dayFour)!.isCompleted, isFalse);
    expect(schedule.completedCount, 1);
    expect(find.textContaining('1 of 2'), findsOneWidget);
    mark(
      'SCHEDULE completed=${schedule.completedCount}/${schedule.days.length}',
    );
    await tester.pump(hold);

    // --- A second session, abandoned ----------------------------------------
    Future<void> startDayFour() async {
      container.read(routerProvider).go(workoutPreviewLocation(dayFour));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('workout-start')),
        200,
      );
      await tapVisible(find.byKey(const Key('workout-start')));
      await pumpUntil(
        tester,
        () => workout().session.startSynced,
        reason: 'start_workout answers for day 4',
      );
      expect(find.text('Glute Bridge'), findsWidgets);
    }

    await startDayFour();
    await logSet(10);
    await tester.tap(find.byKey(const Key('player-abandon')));
    await tester.pumpAndSettle();
    // RP3b (p102): the light overlay first; "Do it later" opens the reasons.
    await tester.tap(find.byKey(const Key('quit-later')));
    await tester.pumpAndSettle();
    // FB2a: the optional quit-reason sheet (RFC-0004 §D.2); skip it.
    await tester.ensureVisible(find.byKey(const Key('feedback-quit-skip')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('feedback-quit-skip')));
    await tester.pumpAndSettle();
    await pumpUntil(
      tester,
      () => workout().isFinished && workout().isSynced,
      reason: 'abandon_workout answers',
    );
    await tester.pumpAndSettle();
    expect(find.text('Workout ended early'), findsOneWidget);
    expect(find.byKey(const Key('summary-synced')), findsOneWidget);
    expect(workout().session.abandonResult!.alreadyAbandoned, isFalse);
    mark('ABANDONED ${workout().clientSessionId}');
    await tapVisible(find.byKey(const Key('summary-done')));
    expect(maybeWorkout(), isNull);

    // --- A third session, closed by the server while the device holds it ----
    await startDayFour();
    final held = workout();
    await waitForStage('closed');
    await logSet(10);
    await pumpUntil(
      tester,
      () => workout().isFinished && workout().isSynced,
      reason: 'SESSION_NOT_ACTIVE converges through the history read',
    );
    await tester.pumpAndSettle();
    expect(location(), workoutSummaryLocation);
    expect(find.byKey(const Key('summary-closed-elsewhere')), findsOneWidget);
    final converged = workout();
    expect(converged.clientSessionId, held.clientSessionId);
    expect(converged.phase, WorkoutPhase.abandoned);
    expect(converged.session.closedByServer, isTrue);
    expect(converged.session.setLogs.last.failureCode, 'SESSION_NOT_ACTIVE');
    mark('CONVERGED ${converged.clientSessionId} ${converged.phase.name}');
    await tester.pump(hold);
    await tapVisible(find.byKey(const Key('summary-done')));

    // --- Leave the program --------------------------------------------------
    container
        .read(routerProvider)
        .go(programScheduleLocation(homeStartRelease));
    await tester.pumpAndSettle();
    // D-063: confirmed leave stays schedule-owned.
    await tapVisible(find.byKey(const Key('schedule-plan-controls')));
    await tapVisible(find.byKey(const Key('schedule-leave')));
    await tester.tap(find.byKey(const Key('dialog-confirm')));
    await pumpUntil(
      tester,
      () => location() == AzmRoutes.programsPath,
      reason: 'leave_program answers',
    );
    await tester.pumpAndSettle();
    expect(await backend.fetchActiveEnrollment(locale: 'en'), isNull);
    container.read(routerProvider).go(AzmRoutes.homePath);
    await tester.pumpAndSettle();
    // SF2: left (not completed), so no congratulation; the suggestion shows.
    await _revealSuggested(tester);
    expect(find.byKey(const Key('home-suggested-program')), findsOneWidget);
    expect(find.byKey(const Key('home-program-completed')), findsNothing);
    mark('LEFT home-start');
    await tester.pump(hold);

    // --- An enrollment left elsewhere refuses the start -----------------------
    container.read(routerProvider).go(AzmRoutes.programsPath);
    await tester.pumpAndSettle();
    await tapVisible(find.text('Bodyweight foundations'));
    await tapVisible(find.byKey(const Key('program-enroll')));
    // RP2 (d097): "Go" enrols and opens the first day.
    await pumpUntil(
      tester,
      () => find.byKey(const Key('workout-preview')).evaluate().isNotEmpty,
      reason: 'the second enrollment opens its first day',
    );
    await tester.pumpAndSettle();
    final second = await backend.fetchActiveEnrollment(locale: 'en');
    expect(second, isNotNull);
    expect(second!.release.days, hasLength(12));
    mark('ENROLLED2 ${second.id}');
    await waitForStage('left');
    container
        .read(routerProvider)
        .go(workoutPreviewLocation(foundationsDayOne));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('workout-start')),
      200,
    );
    await tapVisible(find.byKey(const Key('workout-start')));
    await pumpUntil(
      tester,
      () => workout().startRefused,
      reason: 'start_workout answers ENROLLMENT_NOT_ACTIVE',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('player-start-refused')), findsOneWidget);
    expect(
      find.textContaining('That enrollment is no longer active.'),
      findsOneWidget,
    );
    mark('REFUSED ${workout().failure!.code!.wireName}');
    await tester.pump(hold);
    await tapVisible(find.text('Discard this workout'));
    await tester.tap(find.byKey(const Key('dialog-confirm')));
    await tester.pumpAndSettle();
    expect(location(), AzmRoutes.homePath);
    await pumpUntil(
      tester,
      () => find.byKey(const Key('home-levels')).evaluate().isNotEmpty,
      reason: 'Home is back',
    );
    await _revealSuggested(tester);
    expect(maybeWorkout(), isNull);
    expect(await const SharedPreferencesWorkoutSessionStore().load(), isNull);
    mark('PHASE_B_DONE');
    await tester.pump(hold);
  });
}

/// DR4 (D-060 Q8): the suggested programme now follows body focus, below
/// the first screen; scroll Home's lazy list until it is built.
Future<void> _revealSuggested(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(const Key('home-suggested-program')),
    300,
    scrollable: find
        .descendant(
          of: find.byKey(const Key('home')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
}
