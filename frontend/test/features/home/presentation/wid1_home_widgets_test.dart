import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/home/application/home_widget_launch.dart';
import 'package:azm_app/features/home/data/home_widget_bridge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/workout_test_harness.dart';

/// WID1 (D-055 C46): Home writes the home-screen widgets' snapshot from the
/// figures it draws, a widget tap opens Home (the streak widget's also the
/// streak screen), and sign-out clears the snapshot.
void main() {
  late WorkoutHarness h;

  tearDown(() => h.dispose());

  Future<void> pumpApp(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
    Future<void> Function()? arrange,
    HomeWidgetTarget? coldStartTarget,
  }) async {
    h = WorkoutHarness();
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    h.homeWidget.launchTarget = coldStartTarget;
    await arrange?.call();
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

  Future<void> completeDayOne() async {
    final started = await h.backend.startWorkout(
      clientSessionId: '7d6c5b4a-0000-4000-8000-0000000000a1',
      enrollmentId: (await h.enroll()).enrollmentId,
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

  group('snapshot', () {
    testWidgets('English, nothing done: zero streak, the goal Home shows, '
        'the Sunday-first week with no marks', (tester) async {
      await pumpApp(tester);
      final snapshot = h.homeWidget.last!;
      final goal = await h.backend.fetchMetricsWeeklyGoal();
      expect(snapshot.toMap(), <String, Object?>{
        'v': 1,
        'asOf': '2026-09-02',
        'streakDays': 0,
        'streakDoneToday': false,
        'goalTarget': goal!.weeklyGoalTarget,
        'goalDone': 0,
        // Home's week: Sunday first (PAR1-Q12), Wednesday 2 September.
        'weekStart': '2026-08-30',
        'firstWeekday': DateTime.sunday,
        'doneMarks': '0000000',
        'language': 'en',
      });
    });

    testWidgets('Arabic, today done: streak 1 counted today, goal 1, '
        "Wednesday's mark, the Arabic language", (tester) async {
      await pumpApp(tester, locale: AzmLocales.arabic, arrange: completeDayOne);
      final snapshot = h.homeWidget.last!;
      expect(snapshot.streakDays, 1);
      expect(snapshot.streakDoneToday, isTrue);
      expect(snapshot.goalDone, 1);
      expect(snapshot.doneMarks, <bool>[
        false,
        false,
        false,
        true,
        false,
        false,
        false,
      ]);
      expect(snapshot.language, 'ar');
      // The same count Home's card draws.
      expect(
        find.descendant(
          of: find.byKey(const Key('home-weekly-goal')),
          matching: find.text('1', findRichText: true),
        ),
        findsWidgets,
      );
    });

    testWidgets('privacy: only the two numbers, the marks and their dates', (
      tester,
    ) async {
      await pumpApp(tester, arrange: completeDayOne);
      expect(h.homeWidget.last!.toMap().keys.toSet(), <String>{
        'v',
        'asOf',
        'streakDays',
        'streakDoneToday',
        'goalTarget',
        'goalDone',
        'weekStart',
        'firstWeekday',
        'doneMarks',
        'language',
      });
    });
  });

  group('taps', () {
    testWidgets('a streak-widget tap from another tab opens Home and the '
        'streak screen', (tester) async {
      await pumpApp(tester);
      h.container.read(routerProvider).go(AzmRoutes.exercisesPath);
      await tester.pumpAndSettle();
      expect(location(), isNot(AzmRoutes.homePath));

      h.homeWidget.tap(HomeWidgetTarget.streak);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-streak-screen')), findsOneWidget);
      expect(h.container.read(homeWidgetStreakRequestProvider), isFalse);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(location(), AzmRoutes.homePath);
    });

    testWidgets('a goal-widget tap opens Home without the streak screen', (
      tester,
    ) async {
      await pumpApp(tester);
      h.container.read(routerProvider).go(AzmRoutes.exercisesPath);
      await tester.pumpAndSettle();

      h.homeWidget.tap(HomeWidgetTarget.home);
      await tester.pumpAndSettle();
      expect(location(), AzmRoutes.homePath);
      expect(find.byKey(const Key('home-streak-screen')), findsNothing);
    });

    testWidgets('a cold start from the streak widget lands on Home, then the '
        'streak screen', (tester) async {
      await pumpApp(tester, coldStartTarget: HomeWidgetTarget.streak);
      expect(find.byKey(const Key('home-streak-screen')), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home')), findsOneWidget);
    });
  });
}
