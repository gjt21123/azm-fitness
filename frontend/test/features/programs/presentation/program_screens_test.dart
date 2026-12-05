import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// RP2: plan days print no text (d097); their workout, date and state are
/// the day circle's spoken name.
Finder semanticsContaining(String text) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics && (widget.properties.label?.contains(text) ?? false),
);

/// UI-04 Home, UI-07/08 programs and UI-09 schedule against the mocks, in
/// both locales: no enrollment, enroll (and its error codes), the frontier
/// day (PRG2, RFC-0010 §E), completed day, leave.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, {Locale? locale}) async {
    // PF4 (PAR1-Q2): AZM's state cards sit under the challenge carousel
    // now; a tall view (360 × 2000 dp) builds the whole lazy Home.
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    if (locale != null) {
      h.container.read(localeControllerProvider.notifier).select(locale);
    }
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  String location() => h.container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .toString();

  testWidgets('Home without an enrollment leads to enrolling (English)', (
    tester,
  ) async {
    await pumpApp(tester, locale: AzmLocales.english);
    // DEF-14/D-026: an onboarded caller (beginner, 3 days a week) is shown
    // the best-ranked program, not "no program yet".
    expect(find.byKey(const Key('home-no-enrollment')), findsNothing);
    final suggested = find.byKey(const Key('home-suggested-program'));
    expect(suggested, findsOneWidget);
    expect(
      find.descendant(of: suggested, matching: find.text('Home Start')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: suggested, matching: find.text('Suits you')),
      findsOneWidget,
    );

    await tester.ensureVisible(
      find.byKey(const Key('home-suggested-program-open')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-suggested-program-open')));
    await tester.pumpAndSettle();
    expect(
      location(),
      programDetailLocation(MockBackend.knownProgramReleaseId),
    );

    h.container.read(routerProvider).go(AzmRoutes.programsPath);
    await tester.pumpAndSettle();
    // PF4 (p129): English card titles are in capitals.
    expect(find.text('HOME START'), findsOneWidget);
    expect(find.text('STRENGTH PLUS'), findsOneWidget);
    // DR4 (1.8.0 `p016`): a card other than the personalised one gives
    // the length on its "N days" line, with no fact grid; the badge is in
    // capitals.
    expect(
      find.byKey(
        Key('program-card-facts-${MockBackend.knownProgramReleaseId}'),
      ),
      findsNothing,
    );
    expect(
      tester
          .widget<Text>(
            find.byKey(
              Key('program-card-days-${MockBackend.knownProgramReleaseId}'),
            ),
          )
          .data,
      '7 days',
    );
    expect(
      find.byKey(Key('program-suits-you-${MockBackend.knownProgramReleaseId}')),
      findsNothing,
    );
    expect(find.text('SUITS YOU'), findsNothing);

    // Not enrolled: the card body opens the map, where "Go" enrols.
    await tester.tap(find.text('HOME START'));
    await tester.pumpAndSettle();
    expect(
      h.container
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration
          .last
          .matchedLocation,
      programDetailLocation(MockBackend.knownProgramReleaseId),
    );
    // SF2b (DEF-13) on RP2's plan (d097): each day circle names its slot,
    // workout, duration and exercise count; days after the first are locked.
    // DR9 (D-060 Q7): the count is the main part's, so the all-warm-up
    // first day has none.
    expect(
      semanticsContaining('Week 1 · Day 1 · Warm-up start · 2 min'),
      findsOneWidget,
    );
    expect(
      semanticsContaining(
        'Week 1 · Day 4 · Full body basics · 15 min · 3 exercises · Locked',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('plan-week-1')), findsOneWidget);
    expect(find.byKey(const Key('plan-trophy-1')), findsOneWidget);
    // DR6 (RFC-0011 §E.2): "N days left" counts the span's numbered days.
    expect(find.text('7 days left'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
    // BR-07: a locked day says so instead of opening.
    await tester.tap(find.byKey(Key('plan-day-${Fixture.dayTwo}')));
    await tester.pump();
    expect(find.byKey(const Key('plan-day-locked')), findsOneWidget);
    await tester.pumpAndSettle();
    // In the tall view (PF4) the snackbar sits over "Go"; let it go.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // SF2c: the action ("Go", d097) is a pinned footer, reachable without a
    // scroll; it enrols and opens the first day.
    await tester.tap(find.byKey(const Key('program-enroll')));
    await tester.pumpAndSettle();
    expect(location(), '${AzmRoutes.workoutPath}?day=${Fixture.dayOne}');
    h.container
        .read(routerProvider)
        .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
    await tester.pumpAndSettle();
    expect(find.text('Week 1'), findsOneWidget);
    expect(semanticsContaining('Up next'), findsOneWidget);
    expect(find.textContaining('0 of 2 workouts done'), findsOneWidget);

    h.container.read(routerProvider).go(AzmRoutes.homePath);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-today-workout')), findsOneWidget);
    expect(find.text('Day 1: Warm-up start · 2 min'), findsOneWidget);
    // SD3's TRN-01 restyle added a header, a search field and the weekly
    // goal card above the today card, so the action button no longer sits
    // in the first viewport on a small test surface.
    await tester.ensureVisible(find.text('Start workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start workout'));
    await tester.pumpAndSettle();
    expect(location(), '${AzmRoutes.workoutPath}?day=${Fixture.dayOne}');
    h.dispose();
  });

  testWidgets('the schedule renders RTL in Arabic', (tester) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.arabic);
    h.container
        .read(routerProvider)
        .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
    await tester.pumpAndSettle();

    final schedule = find.byKey(const Key('program-schedule'));
    expect(Directionality.of(tester.element(schedule)), TextDirection.rtl);
    expect(find.text('بداية من المنزل'), findsOneWidget);
    expect(find.text('الأسبوع 1'), findsOneWidget);
    // SF2b (DEF-13): the slot, the workout's name, duration and count, in
    // the day circle's spoken name (RP2, d097).
    expect(
      semanticsContaining('الأسبوع 1 · اليوم 1 · بداية الإحماء · دقيقتان'),
      findsOneWidget,
    );
    expect(
      semanticsContaining(
        'الأسبوع 1 · اليوم 4 · أساسيات الجسم كامل · 15 دقيقة · 3 حركات',
      ),
      findsOneWidget,
    );
    expect(find.text('انطلق'), findsOneWidget);
    // D-063: confirmed leave stays schedule-owned.
    await tester.tap(find.byKey(const Key('schedule-plan-controls')));
    await tester.pumpAndSettle();
    expect(find.text('مغادرة البرنامج'), findsOneWidget);
    expect(find.text('Week 1'), findsNothing);
    h.dispose();
  });

  testWidgets(
    'a Premium program stays browsable and shows the paywall instead of '
    'enrolling (ADR-0009 §5 rule 2)',
    (tester) async {
      await pumpApp(tester, locale: AzmLocales.english);
      h.container
          .read(routerProvider)
          .go(programDetailLocation(MockBackend.gatedProgramReleaseId));
      await tester.pumpAndSettle();
      expect(find.text('Strength Plus'), findsOneWidget);
      expect(semanticsContaining('Full body basics'), findsNWidgets(2));
      expect(find.byKey(const Key('program-premium-badge')), findsOneWidget);
      expect(find.byKey(const Key('program-enroll')), findsNothing);

      await tester.scrollUntilVisible(
        find.byKey(const Key('program-paywall')),
        200,
        scrollable: find.descendant(
          of: find.byKey(const Key('program-detail')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.tap(find.byKey(const Key('program-paywall')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paywall')), findsOneWidget);
      expect(find.textContaining('ENTITLEMENT_REQUIRED'), findsNothing);
      h.dispose();
    },
  );

  testWidgets(
    'ENTITLEMENT_REQUIRED from enrol opens the paywall when the gated list '
    'could not be read',
    (tester) async {
      h.backend.failNextWithKind(
        MockOperation.fetchGatedProgramReleaseIds,
        AzmErrorKind.network,
      );
      await pumpApp(tester, locale: AzmLocales.arabic);
      h.container
          .read(routerProvider)
          .go(programDetailLocation(MockBackend.gatedProgramReleaseId));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('program-enroll')));
      await tester.pumpAndSettle();
      // The server is authoritative: the paywall opens, not an error line.
      expect(find.byKey(const Key('paywall')), findsOneWidget);
      expect(find.byKey(const Key('program-action-error')), findsNothing);
      h.dispose();
    },
  );

  testWidgets('a date with no plan day still offers the frontier (PRG2)', (
    tester,
  ) async {
    // RFC-0010 §E.1: the calendar gates nothing. On 2026-09-03 the old
    // client showed a rest day and a catch-up for day 1; now day 1 is
    // simply the next day.
    h.dispose();
    h = WorkoutHarness(today: DateTime(2026, 9, 3));
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    expect(find.byKey(const Key('home-rest-day')), findsNothing);
    expect(find.byKey(const Key('home-catch-up')), findsNothing);
    expect(find.byKey(const Key('home-today-workout')), findsOneWidget);
    expect(find.textContaining('Day 1: Warm-up start'), findsOneWidget);
    h.dispose();
  });

  testWidgets('a completed day is marked done on Home and the schedule', (
    tester,
  ) async {
    final enrollment = await h.enroll();
    final started = await h.backend.startWorkout(
      clientSessionId: '7d6c5b4a-0000-4000-8000-000000000012',
      enrollmentId: enrollment.enrollmentId,
      programDayId: Fixture.dayOne,
      startedAt: h.clock.now(),
    );
    await h.backend.completeWorkout(
      clientSessionId: started.clientSessionId,
      finishedAt: h.clock.now().add(const Duration(minutes: 4)),
      activeDurationSeconds: 200,
    );
    await pumpApp(tester, locale: AzmLocales.english);

    expect(find.byKey(const Key('home-today-done')), findsOneWidget);
    expect(find.text('1 of 2 workouts done'), findsOneWidget);
    // PRG2: day 2 opens at once, on the same calendar day (§E.1). DR6-F01:
    // Home names it by its ordinal (week 1, day 4), as the map does.
    expect(find.textContaining('Day 4: Full body basics'), findsOneWidget);

    // Same "the header/search/weekly-goal card push the action below the
    // fold" reason as the other Home test in this file.
    await tester.ensureVisible(find.text('View schedule').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('View schedule').first);
    await tester.pumpAndSettle();
    expect(semanticsContaining('Completed'), findsOneWidget);
    expect(semanticsContaining('Up next'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);
    h.dispose();
  });

  testWidgets('leaving the program returns Home to the no-enrollment state', (
    tester,
  ) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    h.container
        .read(routerProvider)
        .go(programDetailLocation(MockBackend.knownProgramReleaseId));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('program-continue')), findsOneWidget);

    await tester.tap(find.byKey(const Key('program-plan-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('program-leave')));
    await tester.pumpAndSettle();
    expect(find.text('Leave this program?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dialog-confirm')));
    await tester.pumpAndSettle();
    expect(location(), AzmRoutes.programsPath);

    h.container.read(routerProvider).go(AzmRoutes.homePath);
    await tester.pumpAndSettle();
    // Left, not completed: no congratulation, the suggestion is back.
    expect(find.byKey(const Key('home-program-completed')), findsNothing);
    expect(find.byKey(const Key('home-suggested-program')), findsOneWidget);
    h.dispose();
  });

  testWidgets('leaving with an active server session shows the code', (
    tester,
  ) async {
    final enrollment = await h.enroll();
    await h.backend.startWorkout(
      clientSessionId: '7d6c5b4a-0000-4000-8000-000000000012',
      enrollmentId: enrollment.enrollmentId,
      programDayId: Fixture.dayOne,
      startedAt: h.clock.now(),
    );
    await pumpApp(tester, locale: AzmLocales.english);
    h.container
        .read(routerProvider)
        .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
    await tester.pumpAndSettle();
    expect(semanticsContaining('In progress'), findsOneWidget);

    await tester.tap(find.byKey(const Key('schedule-plan-controls')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('schedule-leave')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dialog-confirm')));
    await tester.pumpAndSettle();
    expect(
      find.text('A workout is already running. Resume it or end it first.'),
      findsOneWidget,
    );
    h.dispose();
  });

  testWidgets('Home shows the error state with retry, then recovers', (
    tester,
  ) async {
    await h.enroll();
    h.backend.failNextWithKind(
      MockOperation.fetchActiveEnrollment,
      AzmErrorKind.network,
    );
    await pumpApp(tester, locale: AzmLocales.arabic);
    expect(find.byKey(const Key('home-error')), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off_outlined), findsOneWidget);
    expect(find.text('غير متصل. تُعرض البيانات المحفوظة.'), findsOneWidget);

    await tester.tap(find.text('أعد المحاولة'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-today-workout')), findsOneWidget);
    h.dispose();
  });

  testWidgets('the schedule refuses another program id', (tester) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    h.container
        .read(routerProvider)
        .go(programScheduleLocation(MockBackend.gatedProgramReleaseId));
    await tester.pumpAndSettle();
    expect(find.text('This is not your active program.'), findsOneWidget);
    h.dispose();
  });

  test('the schedule derivation classifies days by the frontier', () async {
    final enrollment = await h.enroll();
    final view = (await h.backend.fetchActiveEnrollment(locale: 'en'))!;
    // RFC-0010 §E.1 (PRG2): the calendar gates nothing. Day 1 done; day 2
    // (dated 2026-09-05) is the frontier on any date, before or after it.
    for (final today in <DateTime>[
      DateTime(2026, 9, 3),
      DateTime(2026, 9, 20),
    ]) {
      final schedule = ProgramSchedule.build(
        enrollment: view,
        sessions: <WorkoutSessionSummary>[
          WorkoutSessionSummary(
            id: 's',
            clientSessionId: 'c',
            planDayId: Fixture.dayOne,
            status: WorkoutSessionStatus.completed,
            startedAt: DateTime.utc(2026, 9, 2),
            finishedAt: DateTime.utc(2026, 9, 2, 8),
          ),
        ],
        today: today,
      );
      expect(enrollment.startedOn, '2026-09-02');
      expect(schedule.days.map((d) => d.state), <ScheduleDayState>[
        ScheduleDayState.completed,
        ScheduleDayState.current,
      ]);
      expect(schedule.frontierDay!.day.dayNumber, 4);
      expect(schedule.allCompleted, isFalse);
      expect(schedule.completedCount, 1);
      expect(schedule.remainingCount, 1);
      expect(schedule.completedToday, isFalse);
    }
    h.dispose();
  });
}
