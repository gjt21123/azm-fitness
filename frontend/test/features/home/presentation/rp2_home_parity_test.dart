import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/ui/azm_day_chip.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// RP2 (D-043), updated by RP2b (D-048, 1.8.0 `p002`/`p065`): Home's title
/// without a `PRO` pill (D-044), the weekly goal's day numbers, states and
/// pencil, the challenge carousel, and body focus over the free workouts,
/// in both directions.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, {required Locale locale}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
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

  Future<void> reveal(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('home')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
  }

  AzmDayState dayState(WidgetTester tester, String iso) => tester
      .widget<AzmDayChip>(find.byKey(Key('home-weekly-goal-day-$iso')))
      .state;

  testWidgets('Arabic: the title, the week by day number, the coach line', (
    tester,
  ) async {
    await pumpApp(tester, locale: AzmLocales.arabic);

    final title = find.text('التمارين المنزلية');
    expect(title, findsOneWidget);
    expect(Directionality.of(tester.element(title)), TextDirection.rtl);
    expect(find.textContaining('PRO'), findsNothing);

    // Today is Wednesday 2 September 2026. No first day is chosen, so the
    // Arabic default, Sunday, starts it (PF4, PAR1-Q12): 30 Aug – 5 Sep.
    final goal = find.byKey(const Key('home-weekly-goal'));
    for (final (iso, day) in <(String, int)>[
      ('2026-08-30', 30),
      ('2026-09-02', 2),
      ('2026-09-05', 5),
    ]) {
      final chip = tester.widget<AzmDayChip>(
        find.byKey(Key('home-weekly-goal-day-$iso')),
      );
      expect(chip.day, day);
    }
    expect(dayState(tester, '2026-08-31'), AzmDayState.past);
    expect(dayState(tester, '2026-09-02'), AzmDayState.today);
    expect(dayState(tester, '2026-09-03'), AzmDayState.upcoming);
    expect(
      find.byKey(const Key('home-weekly-goal-day-2026-09-06')),
      findsNothing,
    );
    // Sunday is at the reading start: the right edge in RTL.
    expect(
      tester
          .getCenter(find.byKey(const Key('home-weekly-goal-day-2026-08-30')))
          .dx,
      greaterThan(
        tester
            .getCenter(find.byKey(const Key('home-weekly-goal-day-2026-09-05')))
            .dx,
      ),
    );
    // RP2b (1.8.0 `p002`): the coach line under the days is gone.
    expect(
      find.descendant(
        of: goal,
        matching: find.byKey(const Key('coach-message')),
      ),
      findsNothing,
    );
  });

  testWidgets('a workout today: the check on today and "come back tomorrow"', (
    tester,
  ) async {
    final enrollment = await h.enroll();
    final started = await h.backend.startWorkout(
      clientSessionId: '7d6c5b4a-0000-4000-8000-000000000031',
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
    await pumpApp(tester, locale: AzmLocales.english);

    expect(dayState(tester, '2026-09-02'), AzmDayState.done);
    expect(
      find.descendant(
        of: find.byKey(const Key('home-weekly-goal')),
        matching: find.text('1/3'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the pencil opens the full-screen weekly-goal editor', (
    tester,
  ) async {
    await pumpApp(tester, locale: AzmLocales.english);
    await tester.tap(find.byKey(const Key('home-weekly-goal-edit')));
    await tester.pumpAndSettle();
    // RP2b (1.8.0 `p009`): above the shell, not the settings page.
    expect(find.byKey(const Key('home-goal-editor')), findsOneWidget);
    expect(location(), isNot(contains(AzmRoutes.profileWeeklyGoalPath)));
  });

  testWidgets('the challenge carousel: one blue card per programme', (
    tester,
  ) async {
    await pumpApp(tester, locale: AzmLocales.english);
    final carousel = find.byKey(const Key('home-challenges'));
    await reveal(tester, carousel);
    expect(tester.widget<ListView>(carousel).scrollDirection, Axis.horizontal);
    final first = find.byKey(
      const Key('home-challenge-${MockBackend.knownProgramReleaseId}'),
    );
    expect(first, findsOneWidget);
    // The card is the screen width less 80 dp, so the next one peeks.
    expect(tester.getSize(first).width, closeTo(411.4 - 80, 1));
    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(
      location(),
      programDetailLocation(MockBackend.knownProgramReleaseId),
    );
  });

  testWidgets('body focus: a tab per focus with content, rows by level', (
    tester,
  ) async {
    await pumpApp(tester, locale: AzmLocales.english);
    final levels = find.byKey(const Key('home-levels'));
    await reveal(tester, levels);
    // The mock listing has no CNT1 area slugs, so the tabs are the focus
    // values (RP4's Discover rule); the first is selected.
    expect(find.byKey(const Key('home-focus-fullBody-tab')), findsOneWidget);
    await reveal(
      tester,
      find.byKey(const Key('home-level-workout-full-body-a')),
    );
    expect(
      find.byKey(const Key('home-level-workout-upper-body-bodyweight')),
      findsNothing,
    );
    // Premium surfaces show (no free access in the mock by default), so a
    // Premium row is left to Discover's lock.
    expect(
      find.byKey(const Key('home-level-workout-full-body-circuit')),
      findsNothing,
    );

    // PI2a: Home continues below body focus, so the row can scroll the
    // tabs off the top; bring them back first.
    await tester.ensureVisible(
      find.byKey(const Key('home-focus-upperBody-tab')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-focus-upperBody-tab')));
    await tester.pumpAndSettle();
    await reveal(
      tester,
      find.byKey(const Key('home-level-workout-upper-body-bodyweight')),
    );
    expect(
      find.byKey(const Key('home-level-workout-full-body-a')),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const Key('home-level-workout-upper-body-bodyweight')),
    );
    await tester.pumpAndSettle();
    // Pushed above Home, as Discover's rows do.
    expect(find.byKey(const Key('workout-preview')), findsOneWidget);
    expect(find.text('Upper-body bodyweight'), findsWidgets);
  });

  testWidgets('D-044: while free access holds, every row shows', (
    tester,
  ) async {
    h.backend.freeAccessUntil = DateTime.utc(2099);
    await pumpApp(tester, locale: AzmLocales.english);
    final levels = find.byKey(const Key('home-levels'));
    await reveal(tester, levels);
    await reveal(
      tester,
      find.byKey(const Key('home-level-workout-full-body-circuit')),
    );
    expect(find.textContaining('Premium'), findsNothing);
  });

  testWidgets('a failed level read shows the error with retry', (tester) async {
    h.backend.failNextWithKind(
      MockOperation.fetchFreeWorkoutListings,
      AzmErrorKind.network,
    );
    await pumpApp(tester, locale: AzmLocales.english);
    final error = find.byKey(const Key('home-levels-error'));
    await reveal(tester, error);
    await tester.tap(
      find.descendant(of: error, matching: find.text('Try again')),
    );
    await tester.pumpAndSettle();
    expect(error, findsNothing);
    await reveal(
      tester,
      find.byKey(const Key('home-level-workout-full-body-a')),
    );
  });
}
