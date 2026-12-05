import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// UI-14 progress (RPT-01) and UI-13 history (RPT-02), both real reads now:
/// the four `metrics.v1.md` objects and `enrollmentSessionsProvider`.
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
  }

  void goProgress() =>
      h.container.read(routerProvider).go(AzmRoutes.progressPath);

  void goHistory() => h.container
      .read(routerProvider)
      .go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');

  /// Both screens are a `ListView` tall enough that lower cards sit below
  /// the fold in a test viewport — the same `RenderSliverList`
  /// "onstage" behaviour SD3b documented (`docs/design/TOKENS.md`, "Closed
  /// by SD3b"). `scrollUntilVisible` re-checks after each scroll step
  /// rather than requiring the element to be locatable before the first
  /// one, unlike a plain `ensureVisible`.
  Future<void> scrollTo(
    WidgetTester tester,
    Finder finder, {
    required String listKey,
    double delta = 200,
  }) async {
    await tester.scrollUntilVisible(
      finder,
      delta,
      scrollable: find
          .descendant(
            of: find.byKey(Key(listKey)),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  /// Enrolls, completes one set of day 1 directly against the mock backend
  /// (bypassing the player UI, which S13/S15/SD3b already cover end to
  /// end) so the metrics views have real data to aggregate.
  Future<void> completeDayOne() async {
    final enrollment = await h.backend.enrollInProgram(
      clientEnrollmentId: Fixture.clientEnrollmentId,
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    final startedAt = h.clock.now();
    final started = await h.backend.startWorkout(
      clientSessionId: 'progress-test-session',
      enrollmentId: enrollment.enrollmentId,
      programDayId: Fixture.dayOne,
      startedAt: startedAt,
    );
    await h.backend.recordSetLogs(
      clientSessionId: 'progress-test-session',
      sets: <SetLogInput>[
        SetLogInput(
          clientSetId: 'progress-test-set-1',
          sessionExerciseId: started.exercises.first.sessionExerciseId,
          setNumber: 1,
          completionState: SetCompletionState.completed,
          reps: 10,
          loadKg: 20,
          performedAt: startedAt,
        ),
      ],
    );
    h.clock.advance(const Duration(minutes: 10));
    await h.backend.completeWorkout(
      clientSessionId: 'progress-test-session',
      finishedAt: h.clock.now(),
      activeDurationSeconds: 300,
    );
  }

  group('ProgressScreen', () {
    testWidgets('a brand-new caller reads the zero state', (tester) async {
      await pumpApp(tester);
      goProgress();
      await tester.pumpAndSettle();

      // RP4 (d063): the Report title, the streak row and the best streak.
      expect(find.text('REPORT'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('report-streak-current')))
            .data,
        '0',
      );
      expect(find.text('Personal best'), findsOneWidget);
      expect(find.text('0 days'), findsOneWidget);
      // PF5 (p114): three zeros, as in the reference; DEF-10's sentence and
      // "Start a workout" card are retired.
      expect(find.byKey(const Key('progress-totals-empty')), findsNothing);
      expect(find.byKey(const Key('progress-totals-section')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('progress-totals-section')),
          matching: find.text('0'),
        ),
        findsNWidgets(3),
      );
      expect(find.text('Start a workout'), findsNothing);
      // PF5 (p114/p115): no weight yet reads "--" over the empty chart.
      await scrollTo(
        tester,
        find.byKey(const Key('report-weight-chart')),
        listKey: 'progress-content',
      );
      expect(find.byKey(const Key('report-weight-card')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('report-weight-card')),
          matching: find.text('--'),
        ),
        findsNWidgets(3),
      );
      await scrollTo(
        tester,
        find.byKey(const Key('report-bmi-scale')),
        listKey: 'progress-content',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('report-bmi-value'))).data,
        '--',
      );
      final noProgramsBody = find.text(
        'Start a program to see your progress here.',
      );
      await scrollTo(tester, noProgramsBody, listKey: 'progress-content');
      expect(noProgramsBody, findsOneWidget);
    });

    testWidgets(
      'real totals, streak and program progress after a completed workout',
      (tester) async {
        await completeDayOne();
        await pumpApp(tester);
        goProgress();
        await tester.pumpAndSettle();

        // d063: workouts, estimated calories, minutes. 300 active seconds
        // are 5 minutes; no weight is logged, so no calorie figure.
        final totals = find.byKey(const Key('progress-totals-section'));
        expect(totals, findsOneWidget);
        Finder inTotals(String text) =>
            find.descendant(of: totals, matching: find.text(text));
        expect(inTotals('1'), findsOneWidget);
        expect(inTotals('Workout'), findsOneWidget);
        expect(inTotals('-'), findsOneWidget);
        expect(inTotals('Kcal (est.)'), findsOneWidget);
        expect(inTotals('5'), findsOneWidget);
        expect(inTotals('Minutes'), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('report-streak-current')))
              .data,
          '1',
        );
        expect(find.text('Day streak'), findsOneWidget);
        expect(find.text('1 day'), findsOneWidget);
        expect(find.textContaining('{count}'), findsNothing);
        // The active program's progress card: 1 of 2 days.
        final daysCounter = find.text('1/2 days');
        await scrollTo(tester, daysCounter, listKey: 'progress-content');
        expect(daysCounter, findsOneWidget);
        expect(find.text('Active'), findsOneWidget);
      },
    );

    testWidgets('a failed read shows the error state with retry', (
      tester,
    ) async {
      await pumpApp(tester);
      h.backend.failNext(
        MockOperation.fetchMetricsTotals,
        AzmErrorCode.sessionNotFound,
      );
      goProgress();
      await tester.pumpAndSettle();

      expect(find.text('Something went wrong. Try again.'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('progress-streak-card')), findsOneWidget);
    });

    testWidgets('a network failure reads as offline', (tester) async {
      await pumpApp(tester);
      h.backend.failNextWithKind(
        MockOperation.fetchCurrentStreak,
        AzmErrorKind.network,
      );
      goProgress();
      // RP2b: Home's streak flame already holds the streak read, so the
      // failure lands on the re-read.
      h.container.invalidate(currentStreakProvider);
      await tester.pumpAndSettle();

      expect(find.text('Offline. Showing saved data.'), findsOneWidget);
    });
  });

  group('HistoryScreen', () {
    testWidgets('no active enrollment shows the enrollment prompt', (
      tester,
    ) async {
      await pumpApp(tester);
      goHistory();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('history-shell')), findsOneWidget);
      final prompt = find.text(
        'Enroll in a program to start building your workout history.',
      );
      await scrollTo(tester, prompt, listKey: 'history-shell');
      expect(prompt, findsOneWidget);
    });

    testWidgets(
      'an enrolled caller with no sessions yet sees the plain empty state',
      (tester) async {
        await h.backend.enrollInProgram(
          clientEnrollmentId: Fixture.clientEnrollmentId,
          programReleaseId: MockBackend.knownProgramReleaseId,
        );
        await pumpApp(tester);
        goHistory();
        await tester.pumpAndSettle();

        final body = find.text(
          'Your workout history will show up here once you finish your first session.',
        );
        await scrollTo(tester, body, listKey: 'history-shell');
        expect(body, findsOneWidget);
      },
    );

    testWidgets('a completed session renders as a real history row', (
      tester,
    ) async {
      await completeDayOne();
      await pumpApp(tester);
      goHistory();
      await tester.pumpAndSettle();

      final sectionTitle = find.text('Weekly summary');
      await scrollTo(tester, sectionTitle, listKey: 'history-shell');
      expect(sectionTitle, findsOneWidget);
      expect(find.text('Week 1 · Day 1'), findsOneWidget);
      // DR10b (p072): "Completed" is the row's label, not a visible word.
      expect(find.text('Completed'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('Completed')), findsOneWidget);
    });

    // The gap S16 recorded and left open: it read only the *active*
    // enrollment's sessions, so a caller who had left a program saw the
    // "enroll in a program" prompt even though they had trained. S18 reads
    // the whole history instead.
    testWidgets(
      'a session of a program the caller has left is still in the history',
      (tester) async {
        await completeDayOne();
        final active = await h.backend.fetchActiveEnrollment(locale: 'en');
        await h.backend.leaveProgram(enrollmentId: active!.id);
        expect(await h.backend.fetchActiveEnrollment(locale: 'en'), isNull);

        await pumpApp(tester);
        goHistory();
        await tester.pumpAndSettle();

        final row = find.text('Week 1 · Day 1');
        await scrollTo(tester, row, listKey: 'history-shell');
        expect(row, findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('Completed')), findsOneWidget);
        // ...and the empty prompt is gone, since the caller does have a
        // history even with no active enrollment.
        expect(
          find.text(
            'Enroll in a program to start building your workout history.',
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'a history row names its own program, so two enrollments are told apart',
      (tester) async {
        await completeDayOne();
        await pumpApp(tester);
        goHistory();
        await tester.pumpAndSettle();

        final row = find.text('Week 1 · Day 1');
        await scrollTo(tester, row, listKey: 'history-shell');
        // The subtitle carries the program title beside the date, resolved
        // from `metrics_program_progress` plus the published catalog — both
        // already read elsewhere in the app.
        expect(find.textContaining('Home Start · '), findsOneWidget);
      },
    );
  });
}
