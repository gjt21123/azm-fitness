import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// SF2 on Home (UI-04): the suggested program (DEF-14/D-026), the completed
/// state and a weekly goal that no longer needs an enrollment (DEF-15,
/// QA-27/28), "Start today" that starts (QA-11/12), and readable dates on
/// the schedule (DEF-18).
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, {required Locale locale}) async {
    // PF4 (PAR1-Q2): AZM's state cards sit under the challenge carousel
    // now; a tall view (360 × 2000 dp) builds the whole lazy Home.
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    h.container.read(localeControllerProvider.notifier).select(locale);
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

  /// Home is a lazy `ListView`: the programs row is built only once it is
  /// scrolled near, so scroll it into view instead of assuming it exists.
  Future<void> reveal(WidgetTester tester, Finder finder) async {
    final home = find.byKey(const Key('home'));
    if (home.evaluate().isNotEmpty && finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find
            .descendant(of: home, matching: find.byType(Scrollable))
            .first,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await reveal(tester, finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  /// Completes both days of the mock's two-day program against the mock
  /// backend, which closes the enrollment as `completed` (its rule 7).
  Future<void> completeTheProgram() async {
    final enrollment = await h.enroll();
    for (final (index, day) in <String>[
      Fixture.dayOne,
      Fixture.dayTwo,
    ].indexed) {
      final started = await h.backend.startWorkout(
        clientSessionId: '7d6c5b4a-0000-4000-8000-00000000010$index',
        enrollmentId: enrollment.enrollmentId,
        programDayId: day,
        startedAt: h.clock.now(),
      );
      h.clock.advance(const Duration(minutes: 5));
      await h.backend.completeWorkout(
        clientSessionId: started.clientSessionId,
        finishedAt: h.clock.now(),
        activeDurationSeconds: 240,
      );
    }
  }

  testWidgets(
    'no enrollment: the weekly goal and a suggested program (Arabic RTL)',
    (tester) async {
      await pumpApp(tester, locale: AzmLocales.arabic);

      final goal = find.byKey(const Key('home-weekly-goal'));
      expect(goal, findsOneWidget, reason: 'the goal is the profile’s');
      expect(
        find.descendant(of: goal, matching: find.text('0/3')),
        findsOneWidget,
      );

      final suggested = find.byKey(const Key('home-suggested-program'));
      expect(suggested, findsOneWidget);
      expect(Directionality.of(tester.element(suggested)), TextDirection.rtl);
      for (final text in <String>[
        'برنامج مقترح',
        'مناسب لك',
        'بداية من المنزل',
        'عرض البرنامج',
      ]) {
        expect(
          find.descendant(of: suggested, matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(find.byKey(const Key('home-no-enrollment')), findsNothing);
      expect(find.text('لا يوجد برنامج بعد'), findsNothing);
    },
  );

  testWidgets('finishing the last day: congratulations and choose next', (
    tester,
  ) async {
    await completeTheProgram();
    expect(
      await h.backend.fetchActiveEnrollment(locale: 'en'),
      isNull,
      reason: 'a completed enrollment leaves the active read',
    );
    await pumpApp(tester, locale: AzmLocales.english);

    expect(find.byKey(const Key('home-program-completed')), findsOneWidget);
    expect(find.text('Program complete'), findsOneWidget);
    expect(find.byKey(const Key('home-no-enrollment')), findsNothing);
    // The program just finished is not suggested again.
    final suggested = find.byKey(const Key('home-suggested-program'));
    expect(
      find.descendant(of: suggested, matching: find.text('Strength Plus')),
      findsOneWidget,
    );
    // Both sessions finished on one local day: one day toward the goal.
    expect(
      find.descendant(
        of: find.byKey(const Key('home-weekly-goal')),
        matching: find.text('1/3'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('home-weekly-goal-day-2026-09-02')),
      findsOneWidget,
    );

    await tapVisible(tester, find.text('Choose your next program'));
    expect(location(), AzmRoutes.programsPath);
  });

  testWidgets('"Start today" with no program enrolls and opens day 1', (
    tester,
  ) async {
    await pumpApp(tester, locale: AzmLocales.english);
    await tapVisible(
      tester,
      find.byKey(
        const Key('home-challenge-cta-${MockBackend.knownProgramReleaseId}'),
      ),
    );

    expect(location(), '${AzmRoutes.workoutPath}?day=${Fixture.dayOne}');
    final active = await h.backend.fetchActiveEnrollment(locale: 'en');
    expect(active?.release.id, MockBackend.knownProgramReleaseId);
    expect(active?.status, EnrollmentStatus.active);
    expect(find.byKey(const Key('workout-start')), findsOneWidget);
  });

  testWidgets('"Start today" on the enrolled program opens today’s workout', (
    tester,
  ) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    await tapVisible(
      tester,
      find.byKey(
        const Key('home-challenge-cta-${MockBackend.knownProgramReleaseId}'),
      ),
    );
    expect(location(), '${AzmRoutes.workoutPath}?day=${Fixture.dayOne}');
  });

  testWidgets('with another program active, the card says Details', (
    tester,
  ) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    final other = find.byKey(
      const Key('home-challenge-cta-${MockBackend.gatedProgramReleaseId}'),
    );
    await reveal(tester, other);
    expect(
      find.descendant(of: other, matching: find.text('DETAILS')),
      findsOneWidget,
    );
    await tapVisible(tester, other);
    expect(
      location(),
      programDetailLocation(MockBackend.gatedProgramReleaseId),
    );
  });

  testWidgets('a programs read that fails falls back to "no program yet"', (
    tester,
  ) async {
    h.backend.failNext(
      MockOperation.fetchPublishedProgramReleases,
      AzmErrorCode.sessionNotFound,
    );
    await pumpApp(tester, locale: AzmLocales.english);
    expect(find.byKey(const Key('home-suggested-program')), findsNothing);
    expect(find.byKey(const Key('home-no-enrollment')), findsOneWidget);
    expect(find.text('Browse programs'), findsOneWidget);
  });

  testWidgets('Home never shows two identical "View schedule" buttons', (
    tester,
  ) async {
    h.dispose();
    h = WorkoutHarness(today: DateTime(2026, 9, 3));
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    // PRG2 (RFC-0010 §E.3): no calendar rest day any more; the frontier
    // (day 1) is offered on any date, with one "View schedule" link.
    expect(find.byKey(const Key('home-rest-day')), findsNothing);
    expect(find.byKey(const Key('home-today-workout')), findsOneWidget);
    expect(find.text('View schedule'), findsOneWidget);
  });

  testWidgets('the schedule reads dates with the weekday (both locales)', (
    tester,
  ) async {
    await h.enroll();
    await pumpApp(tester, locale: AzmLocales.english);
    h.container
        .read(routerProvider)
        .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Started Wednesday, September 2'),
      findsOneWidget,
    );
    // RP2: a plan day's date is its circle's spoken name (d097).
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            (widget.properties.label?.contains('Saturday, September 5') ??
                false),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('2026-09-0'), findsNothing);

    h.container
        .read(localeControllerProvider.notifier)
        .select(AzmLocales.arabic);
    await tester.pumpAndSettle();
    expect(find.textContaining('الأربعاء'), findsWidgets);
    expect(find.textContaining('سبتمبر'), findsWidgets);
    expect(find.textContaining('2026-09-0'), findsNothing);
  });
}
