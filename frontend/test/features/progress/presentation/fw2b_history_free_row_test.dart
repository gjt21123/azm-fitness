import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// FW2b (RFC-0003 §2.5): UI-13 renders a free row (null enrolment and day,
/// labelled by its workout and a "Free workout" chip) next to a programme
/// row, and Progress shows the M2 streak from the mock.
/// Pinned: with the wall clock, the two seeded sessions could straddle the
/// profile's local midnight and read as two trained days.
final DateTime _now = DateTime.utc(2026, 10, 21, 9);

void main() {
  late WorkoutHarness h;

  tearDown(() => h.dispose());

  Future<void> seedBoth() async {
    final now = _now;
    final enrollment = await h.enroll();
    await h.backend.startWorkout(
      clientSessionId: 'prog-session',
      enrollmentId: enrollment.enrollmentId,
      programDayId: Fixture.dayOne,
      startedAt: now.subtract(const Duration(hours: 3)),
    );
    await h.backend.completeWorkout(
      clientSessionId: 'prog-session',
      finishedAt: now.subtract(const Duration(hours: 2)),
      activeDurationSeconds: 600,
    );
    await h.backend.startFreeWorkout(
      clientSessionId: 'fw2b-free',
      workoutReleaseId: FreeWorkoutFixtures.fullBodyAReleaseId,
      startedAt: now.subtract(const Duration(minutes: 30)),
    );
    await h.backend.completeWorkout(
      clientSessionId: 'fw2b-free',
      finishedAt: now.subtract(const Duration(minutes: 10)),
      activeDurationSeconds: 900,
    );
  }

  void tallView(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
  }

  Future<void> openHistory(WidgetTester tester, Locale locale) async {
    tallView(tester);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container
        .read(routerProvider)
        .go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
    await tester.pumpAndSettle();
  }

  testWidgets('a free row and a programme row both render (en)', (
    tester,
  ) async {
    h = WorkoutHarness(backend: MockBackend(clock: () => _now));
    await seedBoth();
    await openHistory(tester, AzmLocales.english);

    final history = await h.backend.fetchSessionHistory();
    final free = history.firstWhere((row) => row.isFree);
    final programme = history.firstWhere((row) => !row.isFree);
    expect(programme.status, WorkoutSessionStatus.completed);

    expect(find.byKey(Key('history-session-${free.id}')), findsOneWidget);
    expect(find.byKey(Key('history-session-${programme.id}')), findsOneWidget);
    expect(find.byKey(Key('history-free-chip-${free.id}')), findsOneWidget);
    expect(find.text('Full body A'), findsOneWidget);
    expect(find.text('Free workout'), findsOneWidget);
    expect(find.text('Week 1 · Day 1'), findsOneWidget);
  });

  testWidgets('the free row is labelled in Arabic', (tester) async {
    h = WorkoutHarness(backend: MockBackend(clock: () => _now));
    await seedBoth();
    await openHistory(tester, AzmLocales.arabic);

    expect(find.text('الجسم كاملاً أ'), findsOneWidget);
    expect(find.text('تمرين حر'), findsOneWidget);
  });

  testWidgets('Progress counts the free session (M2 numbers)', (tester) async {
    h = WorkoutHarness(backend: MockBackend(clock: () => _now));
    await seedBoth();
    final totals = await h.backend.fetchMetricsTotals();
    expect(totals.sessionsCompleted, 2);
    final progress = await h.backend.fetchMetricsProgramProgress();
    expect(progress.single.completedDays, 1);

    tallView(tester);
    h.container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.english);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go(AzmRoutes.progressPath);
    await tester.pumpAndSettle();
    // Both completed today: one trained day (RP4: the streak row, d063),
    // two workouts in the totals card.
    expect(
      tester.widget<Text>(find.byKey(const Key('report-streak-current'))).data,
      '1',
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('progress-totals-section')),
        matching: find.text('Workouts'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('QA2-F23: an untitled free row says "Free workout" once', (
    tester,
  ) async {
    h = WorkoutHarness(backend: _UntitledHistoryBackend(clock: () => _now));
    await seedBoth();
    await openHistory(tester, AzmLocales.english);
    final free = (await h.backend.fetchSessionHistory()).firstWhere(
      (row) => row.isFree,
    );
    final row = find.byKey(Key('history-session-${free.id}'));
    expect(row, findsOneWidget);
    expect(
      find.descendant(of: row, matching: find.text('Free workout')),
      findsOneWidget,
    );
    expect(find.byKey(Key('history-free-chip-${free.id}')), findsNothing);
  });
}

/// The history as an older row comes back: the free session has no
/// workout title.
class _UntitledHistoryBackend extends MockBackend {
  _UntitledHistoryBackend({super.clock});

  @override
  Future<List<WorkoutSessionSummary>> fetchSessionHistory() async =>
      <WorkoutSessionSummary>[
        for (final row in await super.fetchSessionHistory())
          if (!row.isFree)
            row
          else
            WorkoutSessionSummary(
              id: row.id,
              clientSessionId: row.clientSessionId,
              planDayId: row.planDayId,
              status: row.status,
              startedAt: row.startedAt,
              finishedAt: row.finishedAt,
              enrollmentId: row.enrollmentId,
              finishedLocalDate: row.finishedLocalDate,
              day: row.day,
            ),
      ];
}
