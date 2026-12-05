import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/progress_controller.dart';
import 'package:azm_app/features/progress/presentation/progress_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/semantics_actions.dart';
import '../../../support/workout_test_harness.dart';

/// RP4 (D-043, d060/d062, F19) and RP4b (1.8.0 p072/p074/p112): the
/// history's month calendar, weekly summary, session rows that open the
/// workout preview, and Done.
final DateTime _now = DateTime.utc(2026, 10, 20, 9);

void main() {
  late WorkoutHarness h;

  setUp(() {
    h = WorkoutHarness(
      backend: MockBackend(clock: () => _now),
      overrides: <Override>[nowProvider.overrideWithValue(_now.toLocal())],
    );
  });
  tearDown(() => h.dispose());

  Future<void> seedFree() async {
    await h.backend.startFreeWorkout(
      clientSessionId: 'rp4-free',
      workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
      startedAt: _now.subtract(const Duration(minutes: 30)),
    );
    await h.backend.completeWorkout(
      clientSessionId: 'rp4-free',
      finishedAt: _now.subtract(const Duration(minutes: 10)),
      activeDurationSeconds: 900,
    );
  }

  Future<void> openHistory(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
    bool fromReport = false,
  }) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    final router = h.container.read(routerProvider);
    if (fromReport) {
      router.go(AzmRoutes.progressPath);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('report-all-records')));
    } else {
      router.go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
    }
    await tester.pumpAndSettle();
  }

  testWidgets('the month calendar moves back and not past this month', (
    tester,
  ) async {
    await seedFree();
    await openHistory(tester);

    final month = _now.toLocal();
    String title(DateTime value) =>
        '${value.year}/${value.month.toString().padLeft(2, '0')}';
    expect(find.text(title(month)), findsOneWidget);
    final next = tester.widget<IconButton>(
      find.byKey(const Key('history-month-next')),
    );
    expect(next.onPressed, isNull);
    // Today is the 20th, done: one day chip, labelled for screen readers.
    expect(find.byKey(const Key('history-day-20')), findsOneWidget);

    await tester.tap(find.byKey(const Key('history-month-previous')));
    await tester.pumpAndSettle();
    expect(
      find.text(title(DateTime(month.year, month.month - 1))),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('history-month-next')));
    await tester.pumpAndSettle();
    expect(find.text(title(month)), findsOneWidget);
  });

  testWidgets('the weekly summary heads the week and a row opens its '
      'workout preview (RP4b, p074)', (tester) async {
    final handle = tester.ensureSemantics();
    await seedFree();
    await openHistory(tester);

    expect(find.text('Weekly summary'), findsOneWidget);
    expect(find.text('1 workout'), findsOneWidget);
    // The week (Sunday first in English) holds the 20th.
    expect(find.text('Oct 18 - Oct 24'), findsOneWidget);
    // BEP1c: the session's active time (15 min of the 20 start to finish),
    // and "—" calories: no weight was logged.
    expect(find.text('15:00'), findsWidgets);
    expect(find.text('20:00'), findsNothing);

    final session = (await h.backend.fetchSessionHistory()).single;
    final row = find.byKey(Key('history-session-${session.id}'));
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.text('Full body A')),
      findsOneWidget,
    );
    expect(tester.getSemantics(row).label, contains('Opens the workout'));
    await semanticsTap(tester, row);
    // No detail page (RP4b-D01): the workout's own preview.
    expect(find.byKey(Key('session-detail-${session.id}')), findsNothing);
    expect(find.byKey(const Key('workout-preview')), findsOneWidget);
    expect(find.byKey(const Key('workout-start')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a running workout reopened from the history offers to '
      'continue with its percentage', (tester) async {
    await seedFree();
    await openHistory(tester);
    final session = (await h.backend.fetchSessionHistory()).single;
    await tester.tap(find.byKey(Key('history-session-${session.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();

    final router = h.container.read(routerProvider);
    router.go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('history-session-${session.id}')).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workout-resume')), findsOneWidget);
    expect(find.textContaining('% done'), findsOneWidget);
    // The running workout's ticker lives in the container: stop it here.
    await tester.pumpWidget(const SizedBox());
    h.dispose();
  });

  test('a programme session leads to its day, a free one to its release', () {
    final programme = WorkoutSessionSummary(
      id: 's1',
      clientSessionId: 'c1',
      planDayId: 'day-7',
      status: WorkoutSessionStatus.abandoned,
      startedAt: _now,
    );
    expect(sessionPreviewLocation(programme), '/workout?day=day-7');
    final untitledFree = WorkoutSessionSummary(
      id: 's2',
      clientSessionId: 'c2',
      planDayId: null,
      status: WorkoutSessionStatus.completed,
      startedAt: _now,
    );
    expect(sessionPreviewLocation(untitledFree), isNull);
  });

  // DR3 (p072): from the Report, History has its back arrow and no Done.
  testWidgets('back returns to the Report', (tester) async {
    await openHistory(tester, fromReport: true);
    expect(find.byKey(const Key('history-calendar')), findsOneWidget);
    expect(find.byKey(const Key('history-done')), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('progress-streak-card')), findsOneWidget);
  });

  testWidgets('Arabic RTL: the history reads right to left', (tester) async {
    await seedFree();
    await openHistory(tester, locale: AzmLocales.arabic);

    expect(find.text('الملخص الأسبوعي'), findsOneWidget);
    expect(find.text('تمرين واحد'), findsOneWidget);
    expect(find.text('الجسم كاملاً أ'), findsOneWidget);
    final calendar = find.byKey(const Key('history-calendar'));
    expect(Directionality.of(tester.element(calendar)), TextDirection.rtl);
    // The month's arrows mirror: "previous" is at the right.
    final previous = tester.getRect(
      find.byKey(const Key('history-month-previous')),
    );
    expect(previous.left, greaterThan(200));
  });
}
