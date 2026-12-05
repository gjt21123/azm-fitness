import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// FW3 on the device against the development project (RFC-0003 §6.3 FW3, the
/// device half; written by FW3, **awaiting device**: run in the batched AZM
/// device round DV3 on `emulator-5580` under the local emulator protocol).
/// One synthetic user, created before the run and deleted afterwards (phase B
/// deletes it through `delete_my_account` unless `AZM_E2E_KEEP_USER=true`).
///
///   flags: -d emulator-5580 --no-uninstall
///          --dart-define-from-file=config/development.json
///          --dart-define=AZM_E2E_EMAIL=... --dart-define=AZM_E2E_PASSWORD=...
///   Phase A: --dart-define=AZM_E2E_PHASE=A
///     the device prints `AZM-E2E:WAIT offline`; the host runs
///     `adb shell cmd connectivity airplane-mode enable` and then
///     `adb shell setprop debug.azm.e2e offline`. On `READY-FOR-KILL`:
///     `adb shell am force-stop com.azm.fit`, then
///     `adb shell cmd connectivity airplane-mode disable`.
///   Phase B: --dart-define=AZM_E2E_PHASE=B --dart-define=AZM_E2E_EXPECT_RESTORED=true
///
/// Phase A (Arabic RTL): Discover → ready workouts → "Full body A" → UI-10 →
/// Start in airplane mode, so `start_free_workout` fails offline; two sets are
/// logged offline and the stored document (no enrolment, start not synced,
/// two pending sets) is left for the kill.
///
/// Phase B (English LTR): the restored document replays `start_free_workout`
/// and both sets on the same ids; a second replay of the start answers
/// `created = false` and of the sets `unchanged`; the workout finishes and the
/// server's totals must equal the device's. Then the cross-kind conflict both
/// ways (a session "from another device" made through the backend, the app's
/// start answering `SESSION_ACTIVE_EXISTS` and resolved with "end the other
/// workout"), the read models, and the history showing both kinds.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const phase = String.fromEnvironment('AZM_E2E_PHASE', defaultValue: 'A');
  const keepUser = bool.fromEnvironment('AZM_E2E_KEEP_USER');
  const store = SharedPreferencesWorkoutSessionStore();
  const homeStartRelease = '81000000-0000-4000-8000-000000000001';
  const dayOne = '82000000-0000-4000-8000-000000000001';
  const dayFour = '82000000-0000-4000-8000-000000000002';
  const hold = Duration(seconds: 5);

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    mark('SHOT $name');
    await tester.pump(hold);
  }

  /// Logs the current work set with a value every step kind accepts, then
  /// leaves any rest that follows it.
  Future<void> logOneSet(
    ActiveWorkoutController controller,
    ActiveWorkout Function() workout,
    WidgetTester tester,
  ) async {
    while (workout().currentStep?.isRest ?? false) {
      controller.skipRest();
      await tester.pump();
    }
    await controller.logSet(
      reps: 10,
      durationSeconds: workout().currentStepDurationSeconds,
    );
    await tester.pump();
  }

  Future<void> finishSkippingTheRest(
    ActiveWorkoutController controller,
    ActiveWorkout Function() workout,
    WidgetTester tester,
  ) async {
    while (workout().isRunning) {
      if (workout().currentStep!.isRest) {
        controller.skipRest();
      } else {
        await controller.skipSet();
      }
      await tester.pump();
    }
    await pumpUntil(
      tester,
      () =>
          workout().phase == WorkoutPhase.completed &&
          workout().isSynced &&
          workout().hasServerTotals,
      reason: 'complete_workout reaches the server and its totals return',
    );
  }

  testWidgets('phase A: a free workout started and logged in airplane mode', (
    tester,
  ) async {
    if (phase != 'A') {
      mark('SKIP phase A (AZM_E2E_PHASE=$phase)');
      return;
    }
    final env = E2eEnv.fromEnvironment();
    await store.clear();
    final container = await bootstrapForE2e();
    addTearDown(container.dispose);
    await signInAndOnboard(container, env);
    container.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
    ActiveWorkout? workout() => container.read(activeWorkoutControllerProvider);
    final controller = container.read(activeWorkoutControllerProvider.notifier);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(AzmRoutes.exercisesPath);
    await tester.pumpAndSettle();
    await revealInDiscover(
      tester,
      find.byKey(const Key('free-workouts-entry')),
    );
    await tapReliably(tester, find.byKey(const Key('free-workouts-entry')));
    await pumpUntil(
      tester,
      () => find
          .byKey(const Key('free-workout-full-body-a'))
          .evaluate()
          .isNotEmpty,
      reason: 'the live Discover list shows full-body-a',
    );
    await tapReliably(
      tester,
      find.byKey(const Key('free-workout-full-body-a')),
    );
    await pumpUntil(
      tester,
      () => find.byKey(const Key('workout-start')).evaluate().isNotEmpty,
      reason: 'the live preview loads',
    );
    await shot(tester, 'fw3_ar_free_preview_live');

    // Airplane mode on, then Start: nothing reaches the server.
    await waitForStage('offline');
    await tapReliably(
      tester,
      find.byKey(const Key('workout-start')),
      until: () => workout() != null,
    );
    await pumpUntil(
      tester,
      () => workout()!.isOffline,
      reason: 'start_free_workout fails offline',
    );
    expect(workout()!.session.isFree, isTrue);
    expect(workout()!.session.startSynced, isFalse);
    ActiveWorkout running() => workout()!;
    await logOneSet(controller, running, tester);
    await logOneSet(controller, running, tester);
    await shot(tester, 'fw3_ar_free_player_airplane');

    await controller.persistNow();
    final stored = await store.load();
    expect(stored, isNotNull);
    expect(stored!.isFree, isTrue);
    expect(stored.enrollmentId, isNull);
    expect(stored.programDayId, isNull);
    expect(stored.startSynced, isFalse);
    final completed = stored.setLogs.where((log) => log.isCompleted).toList();
    expect(completed, hasLength(2));
    expect(completed.every((log) => log.outcome == null), isTrue);
    mark(
      'FW3-A-READY-FOR-KILL client=${stored.clientSessionId} '
      'release=${stored.workoutReleaseId} sets=${completed.length}',
    );
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('phase B: replay, totals against the server, conflicts both '
      'ways, read models and history', (tester) async {
    if (phase != 'B') {
      mark('SKIP phase B (AZM_E2E_PHASE=$phase)');
      return;
    }
    final env = E2eEnv.fromEnvironment();
    final container = await bootstrapForE2e();
    addTearDown(container.dispose);
    await signInAndOnboard(container, env);
    container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.english);
    final AzmBackend backend = container.read(backendProvider);
    final controller = container.read(activeWorkoutControllerProvider.notifier);
    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;

    // 1. Restore and replay on the same ids.
    await controller.restore();
    expect(workout().resumedFromStorage, isTrue);
    expect(workout().session.isFree, isTrue);
    final clientId = workout().clientSessionId;
    final releaseId = workout().session.workoutReleaseId;
    final startedAt = workout().session.startedAt;
    await controller.inFlightFlush;
    await pumpUntil(
      tester,
      () =>
          workout().session.startSynced &&
          workout().session.setLogs.every((log) => log.outcome != null),
      reason: 'start_free_workout and record_set_logs replay',
    );
    final row = await backend.fetchSessionByClientId(clientId);
    expect(row, isNotNull);
    expect(row!.isFree, isTrue);
    expect(row.enrollmentId, isNull);
    expect(row.status, WorkoutSessionStatus.active);
    mark(
      'FW3-B-REPLAYED session=${row.id} start=${row.startedAt.toIso8601String()}',
    );

    // 2. The same calls again, as after a lost response: idempotent.
    final again = await backend.startFreeWorkout(
      clientSessionId: clientId,
      workoutReleaseId: releaseId,
      startedAt: startedAt,
    );
    expect(again.created, isFalse);
    expect(again.sessionId, row.id);
    final inputs = <SetLogInput>[
      for (final log in workout().session.setLogs)
        log.toInput(workout().plan.sessionExerciseIdFor(log.workoutItemId)!),
    ];
    final replayed = await backend.recordSetLogs(
      clientSessionId: clientId,
      sets: inputs,
    );
    expect(
      replayed.results.map((r) => r.outcome),
      everyElement(SetLogOutcome.unchanged),
    );
    mark('FW3-B-REPLAY-AGAIN created=false sets=${inputs.length} unchanged');

    // 3. Finish; the server's totals equal the device's.
    controller.resume();
    await finishSkippingTheRest(controller, workout, tester);
    final server = workout().totals;
    final device = workout().session.localTotals;
    expect(server.completedSets, device.completedSets);
    expect(server.skippedSets, device.skippedSets);
    expect(server.totalReps, device.totalReps);
    expect(server.totalVolumeKg, closeTo(device.totalVolumeKg, 0.005));
    expect(server.totalDurationSeconds, device.totalDurationSeconds);
    expect(workout().session.completionResult!.enrollment, isNull);
    mark(
      'FW3-B-TOTALS server=${server.completedSets}/${server.skippedSets}/'
      '${server.totalReps}/${server.totalVolumeKg}/${server.totalDurationSeconds} '
      'device=${device.completedSets}/${device.skippedSets}/'
      '${device.totalReps}/${device.totalVolumeKg}/${device.totalDurationSeconds}',
    );
    await controller.dismiss();

    // 4. A free session "from another device" blocks the app's programme
    //    start; "end the other workout" resolves it.
    final enrollment = await backend.enrollInProgram(
      clientEnrollmentId: 'f3000000-0000-4000-8000-${_suffix()}',
      programReleaseId: homeStartRelease,
    );
    const otherFree = 'f3000000-0000-4000-8000-0000000000f1';
    await backend.startFreeWorkout(
      clientSessionId: otherFree,
      workoutReleaseId: releaseId,
      startedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 2)),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(workoutPreviewLocation(dayOne));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('workout-start')),
      200,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('workout-start')),
      until: () => container.read(activeWorkoutControllerProvider) != null,
    );
    await pumpUntil(
      tester,
      () => workout().conflictingClientSessionId == otherFree,
      reason: 'start_workout answers SESSION_ACTIVE_EXISTS naming the free one',
    );
    expect(find.byKey(const Key('player-conflict')), findsOneWidget);
    await shot(tester, 'fw3_en_conflict_free_blocks_programme');
    await controller.resolveConflictByAbandoningOther();
    await pumpUntil(
      tester,
      () => workout().session.startSynced,
      reason: 'the programme start lands after the resolution',
    );
    expect(
      (await backend.fetchSessionByClientId(otherFree))!.status,
      WorkoutSessionStatus.abandoned,
    );
    await logOneSet(controller, workout, tester);
    await finishSkippingTheRest(controller, workout, tester);
    expect(workout().session.completionResult!.enrollment, isNotNull);
    mark('FW3-B-CONFLICT-1 resolved; programme session completed');
    await controller.dismiss();

    // 5. The reverse: a programme session elsewhere blocks a free start.
    const otherProgramme = 'f3000000-0000-4000-8000-0000000000f2';
    await backend.startWorkout(
      clientSessionId: otherProgramme,
      enrollmentId: enrollment.enrollmentId,
      programDayId: dayFour,
      startedAt: DateTime.now().toUtc().subtract(const Duration(minutes: 2)),
    );
    container
        .read(routerProvider)
        .go(AzmRoutes.freeWorkoutPreviewLocation(releaseId));
    await pumpUntil(
      tester,
      () => find.byKey(const Key('workout-start')).evaluate().isNotEmpty,
      reason: 'the free preview loads',
    );
    await tapReliably(
      tester,
      find.byKey(const Key('workout-start')),
      until: () => container.read(activeWorkoutControllerProvider) != null,
    );
    await pumpUntil(
      tester,
      () => workout().conflictingClientSessionId == otherProgramme,
      reason: 'start_free_workout answers SESSION_ACTIVE_EXISTS naming it',
    );
    expect(find.byKey(const Key('player-conflict')), findsOneWidget);
    await shot(tester, 'fw3_en_conflict_programme_blocks_free');
    await controller.resolveConflictByAbandoningOther();
    await pumpUntil(
      tester,
      () => workout().session.startSynced,
      reason: 'the free start lands after the resolution',
    );
    await logOneSet(controller, workout, tester);
    await finishSkippingTheRest(controller, workout, tester);
    expect(workout().session.completionResult!.enrollment, isNull);
    mark('FW3-B-CONFLICT-2 resolved; free session completed');
    await controller.dismiss();

    // 6. The read models (the host compares them with SQL) and the history.
    final totals = await backend.fetchMetricsTotals();
    final weekly = await backend.fetchMetricsWeeklyGoal();
    final streak = await backend.fetchCurrentStreak();
    expect(totals.sessionsCompleted, 3);
    expect(totals.sessionsAbandoned, 2);
    expect(streak.completedToday, isTrue);
    mark(
      'FW3-B-METRICS completed=${totals.sessionsCompleted} '
      'abandoned=${totals.sessionsAbandoned} reps=${totals.totalReps} '
      'sets=${totals.setsCompleted}/${totals.setsSkipped} '
      'weekly=${weekly?.completedDaysThisWeek}/${weekly?.weeklyGoalTarget} '
      'streak=${streak.streakDays} today=${streak.completedToday}',
    );
    final history = await backend.fetchSessionHistory();
    expect(history.where((h) => h.isFree), isNotEmpty);
    expect(history.where((h) => !h.isFree), isNotEmpty);
    container
        .read(routerProvider)
        .go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
    await tester.pumpAndSettle();
    final freeRow = history.firstWhere(
      (h) => h.isFree && h.status == WorkoutSessionStatus.completed,
    );
    await pumpUntil(
      tester,
      () => find
          .byKey(Key('history-session-${freeRow.id}'))
          .evaluate()
          .isNotEmpty,
      reason: 'the history lists the free session',
    );
    expect(find.byKey(Key('history-free-chip-${freeRow.id}')), findsOneWidget);
    await shot(tester, 'fw3_en_history_both_kinds');
    mark(
      'FW3-B-HISTORY rows=${history.length} '
      'free=${history.where((h) => h.isFree).length} '
      'programme=${history.where((h) => !h.isFree).length}',
    );

    await store.clear();
    if (!keepUser) {
      await backend.deleteMyAccount();
      mark('FW3-B-USER-DELETED');
    }
    mark('FW3-B-DONE');
  });
}

/// A per-run suffix for the enrolment id, so a rerun with a new user is not
/// an idempotent replay of an older enrolment id.
String _suffix() => DateTime.now().millisecondsSinceEpoch
    .toRadixString(16)
    .padLeft(12, '0')
    .substring(0, 12);
