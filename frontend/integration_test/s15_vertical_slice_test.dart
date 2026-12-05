import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/domain/local_workout_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// S15 phase A on the `azm_api35` emulator against the development project
/// (`<dev-project-ref>`, publishable key only) with one synthetic user,
/// Arabic RTL: the 1.0.4 reads on the real launch programs, enroll, start
/// day 1 of `home-start` (`full-body-a`), log sets while the device is
/// really offline, reconnect and watch the queue replay in order with the
/// contracted outcomes, then log one more set offline and stop mid-workout so
/// the host can kill the process. Phase B (`s15_vertical_slice_resume_test`)
/// restores from the device store in a fresh process.
///
/// Run with `--no-uninstall`, or the tool removes the app and its document
/// after the test. The host answers each `AZM-E2E:WAIT <stage>` line by
/// toggling airplane mode and setting `debug.azm.e2e`; the exact sequence is
/// in the S15 handoff.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const homeStartRelease = '81000000-0000-4000-8000-000000000001';
  const dayOne = '82000000-0000-4000-8000-000000000001';
  const hold = Duration(seconds: 3);

  testWidgets('phase A: enroll, start day 1, log sets offline, reconnect', (
    tester,
  ) async {
    final env = E2eEnv.fromEnvironment();
    const store = SharedPreferencesWorkoutSessionStore();
    await store.clear();
    final container = await bootstrapForE2e();
    addTearDown(container.dispose);
    await signInAndOnboard(container, env);
    final backend = container.read(backendProvider);

    ActiveWorkout workout() => container.read(activeWorkoutControllerProvider)!;

    Future<void> tapVisible(Finder finder, {bool Function()? until}) =>
        tapReliably(tester, finder, until: until);

    Future<void> logSet(num primary) async {
      final before = workout().session.setLogs.length;
      await setStepper(tester, 'player-primary', primary);
      await tester.pumpAndSettle();
      await tapVisible(
        find.byKey(const Key('player-log-set')),
        until: () => workout().session.setLogs.length == before + 1,
      );
    }

    /// A rest that already counted down on the real clock is not an error.
    Future<void> skipRestIfShown() async {
      if (workout().currentStep?.isRest != true) return;
      final index = workout().session.stepIndex;
      await tapVisible(
        find.byKey(const Key('player-skip-rest')),
        until: () => workout().session.stepIndex != index,
      );
    }

    // --- The 1.0.4 reads on the real launch content --------------------------
    expect(
      await backend.fetchActiveEnrollment(locale: 'ar'),
      isNull,
      reason: 'the synthetic user starts without an enrollment',
    );
    final programs = await backend.fetchPublishedProgramReleases(locale: 'ar');
    expect(programs, hasLength(6));
    expect(programs.map((p) => p.difficulty), <String>[
      'beginner',
      'beginner',
      'beginner',
      'intermediate',
      'intermediate',
      'advanced',
    ], reason: 'difficulty.asc,id.asc');
    expect(programs.every((p) => p.status == ReleaseStatus.published), isTrue);
    expect(programs.fold<int>(0, (n, p) => n + p.days.length), 53);
    for (final program in programs) {
      final positions = program.days
          .map((d) => d.weekNumber * 10 + d.dayNumber)
          .toList();
      expect(positions, [...positions]..sort(), reason: 'days.order honoured');
      expect(program.translations.single.title, isNotEmpty);
    }
    final fullBodyA = await backend.fetchWorkoutRelease(
      locale: 'ar',
      workoutReleaseId: '71000000-0000-4000-8000-000000000001',
    );
    expect(fullBodyA, isNotNull);
    expect(fullBodyA!.blocks.map((b) => b.sortOrder), <int>[1, 2, 3]);
    // SF2c (DEF-07) added two bodyweight items to block 1 (high knees, bird
    // dog, ahead of the squat) and one to block 2 (superman hold); block 1
    // is no longer a single 30-second item.
    expect(fullBodyA.blocks[0].items.map((i) => i.sortOrder), <int>[1, 2, 3]);
    expect(fullBodyA.blocks[1].items.map((i) => i.sortOrder), <int>[
      1,
      2,
      3,
      4,
    ]);
    expect(
      fullBodyA.blocks[1].items.first.exercise?.displayName,
      'سكوات بوزن الجسم',
    );
    expect(
      fullBodyA.blocks[0].items.first.targetMin,
      30,
      reason: 'numeric(8,2) decoded as num',
    );
    expect(fullBodyA.blocks[1].items.first.targetMax, 12);
    mark(
      'READS ok programs=${programs.length} blocks=${fullBodyA.blocks.length}',
    );

    // --- UI-04 → UI-07/08 → UI-09, Arabic RTL --------------------------------
    container.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
    await container.read(activeWorkoutControllerProvider.notifier).restore();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    // SF2 (DEF-14): an onboarded caller with no enrollment is shown the
    // suggested program instead of "no program yet".
    await _revealSuggested(tester);
    expect(find.byKey(const Key('home-suggested-program')), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.byKey(const Key('home')))),
      TextDirection.rtl,
    );
    await tester.pump(hold);

    container.read(routerProvider).go(AzmRoutes.programsPath);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('program-list')), findsOneWidget);
    expect(find.text('بداية منزلية'), findsOneWidget);
    await tester.pump(hold);
    await tapVisible(find.text('بداية منزلية'));
    expect(find.byKey(const Key('program-detail')), findsOneWidget);
    await tapVisible(find.byKey(const Key('program-enroll')));
    // RP2 (d097): "Go" enrols and opens day 1; the plan then names each day
    // in its circle's spoken name.
    await pumpUntil(
      tester,
      () => find.byKey(const Key('workout-preview')).evaluate().isNotEmpty,
      reason: 'enroll_in_program answers and day 1 opens',
    );
    container
        .read(routerProvider)
        .go(programScheduleLocation(homeStartRelease));
    await tester.pumpAndSettle();
    for (final slot in <String>['الأسبوع 1 · اليوم 1', 'الأسبوع 1 · اليوم 4']) {
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              (widget.properties.label?.startsWith(slot) ?? false),
        ),
        findsOneWidget,
        reason: slot,
      );
    }
    final enrollment = await backend.fetchActiveEnrollment(locale: 'ar');
    expect(enrollment, isNotNull);
    expect(enrollment!.release.id, homeStartRelease);
    expect(enrollment.release.days.map((d) => d.id).first, dayOne);
    mark('ENROLLED ${enrollment.id}');
    await tester.pump(hold);

    // --- UI-10 → UI-11: start day 1 (full-body-a) -----------------------------
    container.read(routerProvider).go(AzmRoutes.homePath);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-today-workout')), findsOneWidget);
    await tapVisible(
      find.descendant(
        of: find.byKey(const Key('home-today-workout')),
        matching: find.byType(FilledButton),
      ),
    );
    expect(find.byKey(const Key('workout-preview')), findsOneWidget);
    expect(find.text('رفع الركبتين في المكان'), findsWidgets);
    await tester.pump(hold);
    await tester.scrollUntilVisible(
      find.byKey(const Key('workout-start')),
      200,
    );
    await tapVisible(
      find.byKey(const Key('workout-start')),
      until: () =>
          find.byKey(const Key('workout-player')).evaluate().isNotEmpty,
    );
    expect(find.byKey(const Key('workout-player')), findsOneWidget);

    await pumpUntil(
      tester,
      () => workout().session.startSynced,
      reason: 'start_workout answers',
    );
    final started = workout();
    expect(started.plan.hasSnapshot, isTrue);
    // SF2c (DEF-07): block 1 now has 3 items, block 2 has 4, block 3 has 1
    // (8 total); sets per item: 1,1,1 / 3,3,3,2 / 1 = 15 work steps.
    expect(started.plan.exercises, hasLength(8));
    expect(started.session.sessionId, isNotNull);
    expect(started.plan.workStepCount, 15);
    mark(
      'SESSION ${started.clientSessionId} server=${started.session.sessionId}',
    );

    // The 30-second high-knees item completes itself on the real clock and
    // syncs; block 1's second item (bird dog) is next.
    await tester.pump(const Duration(seconds: 32));
    await tester.pumpAndSettle();
    expect(find.text('تمرين الطائر والكلب'), findsWidgets);
    await pumpUntil(
      tester,
      () =>
          workout().session.setLogs.length == 1 &&
          workout().session.setLogs.single.outcome == SetLogOutcome.created,
      reason: 'the high-knees set syncs as created',
    );

    // Block 1's remaining single-set items (bird dog, then the block's own
    // squat) complete online, quickly, before the offline dance below,
    // which now lands on block 2's 3-set squat (SF2c, DEF-07).
    await logSet(6);
    await skipRestIfShown();
    await pumpUntil(
      tester,
      () => workout().session.setLogs.length == 2,
      reason: 'the bird dog set syncs',
    );
    await logSet(8);
    await skipRestIfShown();
    await pumpUntil(
      tester,
      () => workout().session.setLogs.length == 3,
      reason: "block 1's own squat set syncs",
    );

    // --- Offline: two squat sets queue on the device --------------------------
    await waitForStage('offline');
    final offlineAt = DateTime.now();
    await logSet(10);
    await pumpUntil(
      tester,
      () => workout().isOffline,
      reason: 'the transport failure is classified as offline',
      timeout: const Duration(seconds: 150),
    );
    mark(
      'OFFLINE detected after '
      '${DateTime.now().difference(offlineAt).inSeconds}s',
    );
    expect(find.byKey(const Key('player-offline')), findsOneWidget);
    await skipRestIfShown();
    await logSet(10);
    await skipRestIfShown();
    final queued = workout();
    expect(queued.session.setLogs, hasLength(5));
    expect(queued.session.pendingSetLogs, hasLength(2));
    expect(queued.currentStep!.isWork, isTrue);
    expect(queued.currentStep!.setNumber, 3);
    mark('OFFLINE queued=${queued.session.pendingSetLogs.length}');
    await tester.pump(hold);

    // --- Reconnect: the queue replays in order, both created -----------------
    await waitForStage('online');
    await tapVisible(find.text('أعد المزامنة'));
    await pumpUntil(
      tester,
      () => workout().session.pendingSetLogs.isEmpty && workout().isSynced,
      reason: 'the queued sets replay after reconnect',
    );
    await tester.pumpAndSettle();
    final replayed = workout().session.setLogs;
    expect(
      replayed.map((l) => l.syncStatus),
      everyElement(LocalSyncStatus.synced),
    );
    expect(
      replayed.skip(1).map((l) => l.outcome),
      everyElement(SetLogOutcome.created),
    );
    expect(find.byKey(const Key('player-offline')), findsNothing);
    mark('REPLAYED outcomes=${replayed.map((l) => l.outcome?.name).join(',')}');
    await tester.pump(hold);

    // --- Offline again: one set queued, then stop mid-workout -----------------
    await waitForStage('offline2');
    await logSet(12);
    await pumpUntil(
      tester,
      () => workout().isOffline && workout().session.pendingSetLogs.length == 1,
      reason: 'the third squat set is queued offline',
      timeout: const Duration(seconds: 150),
    );
    // RP3: the reference player pauses only a timed set (d120); the rest
    // on screen here is paused on the controller, as Back would.
    container.read(activeWorkoutControllerProvider.notifier).pause();
    await tester.pumpAndSettle();
    expect(workout().phase, WorkoutPhase.paused);
    await container.read(activeWorkoutControllerProvider.notifier).persistNow();
    final stored = await store.load();
    expect(stored!.clientSessionId, started.clientSessionId);
    expect(stored.setLogs, hasLength(6));
    expect(stored.pendingSetLogs, hasLength(1));
    mark('PHASE_A_DONE ${started.clientSessionId} step=${stored.stepIndex}');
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
