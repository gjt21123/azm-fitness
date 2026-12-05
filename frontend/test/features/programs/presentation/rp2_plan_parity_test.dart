import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/ui/azm_day_chip.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// RP2 (D-043): the 28-day plan (d097) on the programme detail and the
/// schedule: the hero's days left and percentage, the week block with its
/// counter, rest slots (CNT1-D03) and trophy, the current/locked/done day
/// circles (BR-07), "Go", and the ⋮ menu (d102), in both directions.
void main() {
  late WorkoutHarness h;

  tearDown(() => h.dispose());

  Future<void> pumpAt(
    WidgetTester tester,
    String path, {
    required Locale locale,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go(path);
    await tester.pumpAndSettle();
  }

  String location() => h.container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .toString();

  AzmPlanDayState chipState(WidgetTester tester, String key) =>
      tester.widget<AzmPlanDayChip>(find.byKey(Key(key))).state;

  Finder spoken(String text) => find.byWidgetPredicate(
    (widget) =>
        widget is Semantics &&
        (widget.properties.label?.contains(text) ?? false),
  );

  Future<void> completeDayOne() async {
    final enrollment = await h.enroll();
    final started = await h.backend.startWorkout(
      clientSessionId: '7d6c5b4a-0000-4000-8000-000000000041',
      enrollmentId: enrollment.enrollmentId,
      programDayId: Fixture.dayOne,
      startedAt: h.clock.now(),
    );
    h.clock.advance(const Duration(minutes: 5));
    await h.backend.completeWorkout(
      clientSessionId: started.clientSessionId,
      finishedAt: h.clock.now(),
      activeDurationSeconds: 240,
    );
  }

  testWidgets('detail: one week, the first day current, rest slots, trophy', (
    tester,
  ) async {
    h = WorkoutHarness();
    await pumpAt(
      tester,
      programDetailLocation(MockBackend.knownProgramReleaseId),
      locale: AzmLocales.english,
    );
    expect(find.text('Home Start'), findsOneWidget);
    final counter = tester.widget<Text>(
      find.byKey(const Key('plan-week-1-progress')),
    );
    expect(counter.textSpan!.toPlainText(), '1/7');
    expect(counter.semanticsLabel, 'Current day 1 of 7 in this week');
    // DR6 (RFC-0011 §E.2): the span's numbered days, rest included.
    expect(find.text('7 days left'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    expect(find.byKey(const Key('plan-week-1')), findsOneWidget);
    expect(find.byKey(const Key('plan-week-2')), findsNothing);
    expect(
      chipState(tester, 'plan-day-${Fixture.dayOne}'),
      AzmPlanDayState.current,
    );
    expect(
      chipState(tester, 'plan-day-${Fixture.dayTwo}'),
      AzmPlanDayState.locked,
    );
    // Days 2, 3, 5, 6 and 7 have no workout: rest slots.
    for (final day in <int>[2, 3, 5, 6, 7]) {
      expect(spoken('Day $day, rest day'), findsOneWidget, reason: '$day');
    }
    expect(spoken('Week 1 trophy, not earned yet'), findsOneWidget);
    expect(find.text('Go'), findsOneWidget);
    // Not enrolled: no ⋮ menu.
    expect(find.byKey(const Key('program-plan-menu')), findsNothing);

    // The current day starts the programme, as "Go" does.
    await tester.tap(find.byKey(Key('plan-day-${Fixture.dayOne}')));
    await tester.pumpAndSettle();
    expect(location(), '${AzmRoutes.workoutPath}?day=${Fixture.dayOne}');
  });

  testWidgets('schedule: day 1 done, day 4 next, week counter, Go', (
    tester,
  ) async {
    h = WorkoutHarness();
    await completeDayOne();
    await pumpAt(
      tester,
      programScheduleLocation(MockBackend.knownProgramReleaseId),
      locale: AzmLocales.english,
    );
    expect(
      chipState(tester, 'schedule-day-${Fixture.dayOne}'),
      AzmPlanDayState.done,
    );
    // PRG2: completing day 1 makes day 2 the frontier.
    expect(
      chipState(tester, 'schedule-day-${Fixture.dayTwo}'),
      AzmPlanDayState.current,
    );
    expect(find.text('50%'), findsOneWidget);
    // DR6: day 1 done, so the rest days 2 and 3 are behind too.
    expect(find.text('4 days left'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('plan-week-1-progress')))
          .semanticsLabel,
      'Current day 4 of 7 in this week',
    );
    expect(spoken('Week 1 trophy, not earned yet'), findsOneWidget);

    await tester.tap(find.byKey(const Key('schedule-go')));
    await tester.pumpAndSettle();
    expect(location(), '${AzmRoutes.workoutPath}?day=${Fixture.dayTwo}');
  });

  testWidgets('BR-07: the frontier is current on a later date; the next day '
      'stays locked', (tester) async {
    h = WorkoutHarness(today: DateTime(2026, 9, 3));
    await h.enroll();
    await pumpAt(
      tester,
      programScheduleLocation(MockBackend.knownProgramReleaseId),
      locale: AzmLocales.english,
    );
    expect(
      chipState(tester, 'schedule-day-${Fixture.dayOne}'),
      AzmPlanDayState.current,
    );
    expect(
      chipState(tester, 'schedule-day-${Fixture.dayTwo}'),
      AzmPlanDayState.locked,
    );
    expect(find.text('7 days left'), findsOneWidget);

    await tester.tap(find.byKey(Key('schedule-day-${Fixture.dayTwo}')));
    await tester.pump();
    expect(find.text('Finish the days before this one first'), findsOneWidget);
    // The 2 s toast leaves "Go" free again.
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(
      location(),
      programScheduleLocation(MockBackend.knownProgramReleaseId),
    );

    await tester.tap(find.byKey(const Key('schedule-go')));
    await tester.pumpAndSettle();
    expect(location(), '${AzmRoutes.workoutPath}?day=${Fixture.dayOne}');
  });

  testWidgets('Arabic: the plan mirrors; the level sits under the title and '
      'the menu holds leave', (tester) async {
    h = WorkoutHarness();
    await h.enroll();
    await pumpAt(
      tester,
      programScheduleLocation(MockBackend.knownProgramReleaseId),
      locale: AzmLocales.arabic,
    );
    final week = find.byKey(const Key('plan-week-1'));
    expect(Directionality.of(tester.element(week)), TextDirection.rtl);
    expect(find.text('انطلق'), findsOneWidget);
    // DR6 (RFC-0011 §E.2): seven numbered days.
    expect(find.text('بقيت 7 أيام'), findsOneWidget);
    // Day 1 sits at the reading start, the right edge in RTL.
    expect(
      tester.getCenter(find.byKey(Key('schedule-day-${Fixture.dayOne}'))).dx,
      greaterThan(tester.getCenter(find.byKey(const Key('plan-trophy-1'))).dx),
    );

    // CL1b (PAR1-Q4, `p141`): the programme's own level under the title;
    // Home Start is a one-level family in the mock, so no pencil. The
    // relative adjustment is in the ⋮ menu.
    expect(find.byKey(const Key('program-level-label')), findsOneWidget);
    expect(find.text('مبتدئ'), findsOneWidget);
    await tester.tap(find.byKey(const Key('schedule-plan-controls')));
    await tester.pumpAndSettle();
    expect(
      find.text('تعديل صعوبة الخطة\nالصعوبة الحالية: كما صُممت'),
      findsOneWidget,
    );
    expect(find.text('تعديل صعوبة الخطة'), findsNothing);
    expect(find.text('مغادرة البرنامج'), findsOneWidget);
  });
}
