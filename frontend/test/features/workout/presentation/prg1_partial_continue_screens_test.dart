import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// PRG1 (RFC-0010 §C.5, 1.8.0 `p074`): History's partial row with "x %",
/// the preview's "Continue · x% done" and "Restart" for it, the resumption
/// opening at its next exercise, the offline and refused cases, and the
/// summary's quit verdict, in English LTR and Arabic RTL.
final DateTime _now = DateTime.utc(2026, 10, 20, 9);

void main() {
  late WorkoutHarness h;

  setUp(() {
    // The mock follows the player's manual clock, set to the same instant.
    h = WorkoutHarness(
      clock: ManualWorkoutClock(start: _now),
      overrides: <Override>[nowProvider.overrideWithValue(_now.toLocal())],
    );
  });
  tearDown(() => h.dispose());

  /// A free session quit on the server after its first exercise had a
  /// completed set: partial, 9 active minutes.
  Future<WorkoutSessionSummary> seedPartial({String id = 'prg1-src'}) async {
    final start = await h.backend.startFreeWorkout(
      clientSessionId: id,
      workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
      startedAt: _now.subtract(const Duration(minutes: 30)),
    );
    final first = start.exercises.reduce(
      (a, b) => a.sortOrder < b.sortOrder ? a : b,
    );
    await h.backend.recordSetLogs(
      clientSessionId: id,
      sets: <SetLogInput>[
        SetLogInput(
          clientSetId: '$id-set',
          sessionExerciseId: first.sessionExerciseId,
          setNumber: 1,
          completionState: SetCompletionState.completed,
          performedAt: _now.subtract(const Duration(minutes: 25)),
          reps: 10,
        ),
      ],
    );
    final verdict = await h.backend.abandonWorkout(
      clientSessionId: id,
      finishedAt: _now.subtract(const Duration(minutes: 15)),
      activeDurationSeconds: 540,
    );
    expect(verdict.status, WorkoutSessionStatus.partial);
    final history = await h.backend.fetchSessionHistory();
    return history.firstWhere((s) => s.clientSessionId == id);
  }

  Future<void> pumpApp(WidgetTester tester, Locale locale) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openHistory(WidgetTester tester, Locale locale) async {
    await pumpApp(tester, locale);
    h.container
        .read(routerProvider)
        .go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
    await tester.pumpAndSettle();
  }

  /// Stops the player's ticker before the binding checks for timers.
  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    h.dispose();
  }

  group('History (RFC-0010 §C.5)', () {
    testWidgets('a partial row reads "Partly done · x% done" with its time '
        'and calorie line', (tester) async {
      final source = await seedPartial();
      final percent = source.progress!.percent;
      await openHistory(tester, AzmLocales.english);

      final status = find.byKey(Key('history-status-${source.id}'));
      expect(tester.widget<Text>(status).data, 'Partly done · $percent% done');
      expect(find.byKey(Key('history-kcal-${source.id}')), findsOneWidget);
      // The active time, not start to finish.
      expect(
        find.descendant(
          of: find.byKey(Key('history-session-${source.id}')),
          matching: find.text('9:00'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Arabic: «مكتمل جزئيًا · اكتمل x%»', (tester) async {
      final source = await seedPartial();
      final percent = source.progress!.percent;
      await openHistory(tester, AzmLocales.arabic);
      final status = find.byKey(Key('history-status-${source.id}'));
      expect(
        tester.widget<Text>(status).data,
        'مكتمل جزئيًا · اكتمل $percent%',
      );
      expect(Directionality.of(tester.element(status)), TextDirection.rtl);
    });
  });

  group('the preview from History (p074)', () {
    testWidgets('offers Continue x% and Restart; Continue opens the '
        'resumption at the next exercise', (tester) async {
      final source = await seedPartial();
      await openHistory(tester, AzmLocales.english);
      await tester.tap(find.byKey(Key('history-session-${source.id}')));
      await tester.pumpAndSettle();

      final resume = find.byKey(const Key('workout-history-continue'));
      expect(resume, findsOneWidget);
      expect(find.byKey(const Key('workout-history-restart')), findsOneWidget);
      expect(find.byKey(const Key('workout-start')), findsNothing);
      expect(
        find.descendant(
          of: resume,
          matching: find.text('${source.progress!.percent}% done'),
        ),
        findsOneWidget,
      );
      // LTR: Continue at the reading start, on the left.
      expect(
        tester.getCenter(resume).dx,
        lessThan(
          tester.getCenter(find.byKey(const Key('workout-history-restart'))).dx,
        ),
      );

      await tester.tap(resume);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workout-player')), findsOneWidget);
      final workout = h.workout!;
      expect(workout.currentExercise!.sortOrder, 2);
      expect(workout.session.startSynced, isTrue);
      await leave(tester);
    });

    testWidgets('Arabic RTL: Continue at the reading start, on the right; '
        'the pair meets the accessibility guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      final source = await seedPartial();
      await openHistory(tester, AzmLocales.arabic);
      await tester.tap(find.byKey(Key('history-session-${source.id}')));
      await tester.pumpAndSettle();
      final resume = find.byKey(const Key('workout-history-continue'));
      final restart = find.byKey(const Key('workout-history-restart'));
      expect(
        tester.getCenter(resume).dx,
        greaterThan(tester.getCenter(restart).dx),
      );
      expect(find.text('متابعة'), findsWidgets);
      expect(find.text('إعادة البدء'), findsWidgets);
      expect(
        tester.getSemantics(resume).label,
        'متابعة, اكتمل ${source.progress!.percent}%',
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });

    testWidgets('Restart starts the workout afresh from its first '
        'exercise', (tester) async {
      final source = await seedPartial();
      await openHistory(tester, AzmLocales.english);
      await tester.tap(find.byKey(Key('history-session-${source.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workout-history-restart')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workout-player')), findsOneWidget);
      expect(h.workout!.currentExercise!.sortOrder, 1);
      await leave(tester);
    });

    testWidgets('offline, Continue says so and nothing starts', (tester) async {
      final source = await seedPartial();
      await openHistory(tester, AzmLocales.english);
      await tester.tap(find.byKey(Key('history-session-${source.id}')));
      await tester.pumpAndSettle();
      h.backend.failNextWithKind(
        MockOperation.resumeWorkout,
        AzmErrorKind.network,
      );
      await tester.tap(find.byKey(const Key('workout-history-continue')));
      await tester.pumpAndSettle();
      expect(
        find.text('Continue needs a connection. Restart works offline.'),
        findsOneWidget,
      );
      expect(h.workout, isNull);
      expect(find.byKey(const Key('workout-preview')), findsOneWidget);
    });

    testWidgets('SESSION_NOT_RESUMABLE says so and Continue goes', (
      tester,
    ) async {
      final source = await seedPartial();
      await openHistory(tester, AzmLocales.english);
      await tester.tap(find.byKey(Key('history-session-${source.id}')));
      await tester.pumpAndSettle();
      // Resumed on another device meanwhile.
      await h.backend.resumeWorkout(
        clientSessionId: 'other-device',
        sourceClientSessionId: source.clientSessionId,
        startedAt: _now,
      );
      await tester.tap(find.byKey(const Key('workout-history-continue')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'This workout can no longer be continued. Restart it instead.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('workout-history-continue')), findsNothing);
      expect(find.byKey(const Key('workout-start')), findsOneWidget);
    });

    testWidgets('a later session of the workout supersedes the partial '
        'one', (tester) async {
      final source = await seedPartial();
      await h.backend.startFreeWorkout(
        clientSessionId: 'prg1-later',
        workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
        startedAt: _now.subtract(const Duration(minutes: 10)),
      );
      await h.backend.abandonWorkout(
        clientSessionId: 'prg1-later',
        finishedAt: _now.subtract(const Duration(minutes: 9)),
        activeDurationSeconds: 30,
      );
      await openHistory(tester, AzmLocales.english);
      await tester.tap(find.byKey(Key('history-session-${source.id}')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workout-history-continue')), findsNothing);
      expect(find.byKey(const Key('workout-start')), findsOneWidget);
    });
  });

  test('latestResumableSession takes the latest matching row only', () {
    WorkoutSessionSummary row(
      String id,
      WorkoutSessionStatus status,
      int minutesAgo, {
      String day = 'day-1',
    }) => WorkoutSessionSummary(
      id: id,
      clientSessionId: 'c-$id',
      planDayId: day,
      status: status,
      startedAt: _now.subtract(Duration(minutes: minutesAgo)),
      resumedBy: const <ResumedByRow>[],
    );
    bool sameDay(WorkoutSessionSummary s) => s.planDayId == 'day-1';
    expect(latestResumableSession(null, sameDay), isNull);
    expect(
      latestResumableSession(<WorkoutSessionSummary>[
        row('a', WorkoutSessionStatus.partial, 30),
        row('b', WorkoutSessionStatus.completed, 60),
        row('c', WorkoutSessionStatus.partial, 5, day: 'day-2'),
      ], sameDay)?.id,
      'a',
    );
    expect(
      latestResumableSession(<WorkoutSessionSummary>[
        row('a', WorkoutSessionStatus.partial, 30),
        row('b', WorkoutSessionStatus.abandoned, 10),
      ], sameDay),
      isNull,
    );
  });

  group('the quit verdict on the summary (RFC-0010 §C.5)', () {
    Future<void> quit(
      WidgetTester tester,
      Locale locale, {
      required bool withSet,
      bool offline = false,
    }) async {
      // The player runs on the harness's manual clock, which the mock
      // follows here.
      h.dispose();
      h = WorkoutHarness();
      await pumpApp(tester, locale);
      await h.startDayTwo();
      await h.controller.flush();
      h.tick(const Duration(seconds: 30));
      if (withSet) {
        await h.controller.logSet(reps: 10);
      } else {
        await h.controller.skipSet();
      }
      if (offline) {
        h.backend.failNextWithKind(
          MockOperation.abandonWorkout,
          AzmErrorKind.network,
        );
      }
      await h.controller.abandon();
      h.container.read(routerProvider).go(workoutSummaryLocation);
      await tester.pumpAndSettle();
    }

    testWidgets('a completed set: "Saved as x% done"', (tester) async {
      await quit(tester, AzmLocales.english, withSet: true);
      final percent = h.workout!.session.abandonResult!.progress!.percent;
      expect(find.byKey(const Key('summary-quit-saved')), findsOneWidget);
      expect(
        find.text(
          'Saved as $percent% done. It counts toward your streak and weekly '
          'goal.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('no completed set: «لم يُحفظ»', (tester) async {
      await quit(tester, AzmLocales.arabic, withSet: false);
      expect(find.byKey(const Key('summary-quit-not-saved')), findsOneWidget);
      expect(find.text('لم يُحفظ: لم تُكمَل أي مجموعة.'), findsOneWidget);
    });

    testWidgets('before the server answers, the device chooses the copy', (
      tester,
    ) async {
      await quit(tester, AzmLocales.english, withSet: true, offline: true);
      expect(h.workout!.session.abandonResult, isNull);
      expect(
        find.text(
          'At least one set is done, so this workout will be saved as '
          'partly done once it syncs.',
        ),
        findsOneWidget,
      );
    });
  });
}
