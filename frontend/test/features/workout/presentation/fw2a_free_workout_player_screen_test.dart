import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/discover_test_helpers.dart';
import '../../../support/workout_test_harness.dart';

/// FW2a through the real router on mocks, in English LTR and Arabic RTL:
/// Discover → list → UI-10 preview by release id → "Start" with no
/// enrolment → player; the summary of a free session; Home's resume card;
/// and the not-found and offline preview states.
void main() {
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, Locale locale) async {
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

  void go(String to) => h.container.read(routerProvider).go(to);

  Future<void> finishWithOneSet(WidgetTester tester) async {
    await h.controller.logSet(durationSeconds: 60);
    while (h.workout!.isRunning) {
      if (h.workout!.currentStep!.isRest) {
        h.controller.skipRest();
      } else {
        await h.controller.skipSet();
      }
    }
    await h.settle();
    go('${AzmRoutes.workoutPath}/${AzmRoutes.workoutSummaryPath}');
    await tester.pumpAndSettle();
  }

  for (final (locale, title, direction) in <(Locale, String, TextDirection)>[
    (AzmLocales.english, 'Full body A', TextDirection.ltr),
    (AzmLocales.arabic, 'الجسم كاملاً أ', TextDirection.rtl),
  ]) {
    testWidgets('a free workout starts from Discover with no enrolment '
        '(${locale.languageCode})', (tester) async {
      await pumpApp(tester, locale);
      go(AzmRoutes.exercisesPath);
      await tester.pumpAndSettle();
      await openFreeWorkoutsFromDiscover(tester);
      await tester.tap(find.byKey(const Key('free-workout-full-body-a')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('workout-preview')), findsOneWidget);
      expect(find.text(title), findsOneWidget);
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('workout-preview'))),
        ),
        direction,
      );

      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();
      expect(location(), '/workout/player');
      final workout = h.workout!;
      expect(workout.session.isFree, isTrue);
      expect(
        workout.session.workoutReleaseId,
        FreeWorkoutFixtures.fullBodyAReleaseId,
      );
      await h.settle();
      expect(h.workout!.session.startSynced, isTrue);
      h.dispose();
    });
  }

  for (final (locale, more, resume) in <(Locale, String, String)>[
    (
      AzmLocales.english,
      'More workouts',
      'Pick up Full body A where you stopped.',
    ),
    (AzmLocales.arabic, 'تمارين أخرى', 'متابعة «الجسم كاملاً أ» من حيث توقفت.'),
  ]) {
    testWidgets('Home names the free workout; its summary hides plan '
        'progress and offers more workouts (${locale.languageCode})', (
      tester,
    ) async {
      // An enrolment exists, so "Plan progress" would render for a
      // programme session: hiding it here is the free-session rule.
      await h.enroll();
      await pumpApp(tester, locale);
      go(
        AzmRoutes.freeWorkoutPreviewLocation(
          FreeWorkoutFixtures.fullBodyAReleaseId,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();

      go(AzmRoutes.homePath);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-active-workout')), findsOneWidget);
      expect(find.text(resume), findsOneWidget);

      await finishWithOneSet(tester);
      expect(find.byKey(const Key('workout-summary')), findsOneWidget);
      expect(
        find.text(
          locale == AzmLocales.english ? 'Plan progress' : 'تقدم الخطة',
        ),
        findsNothing,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('summary-more-workouts')),
        200,
      );
      expect(find.text(more), findsOneWidget);
      // RP1: `scrollUntilVisible` stops at the first visible pixel; at the
      // reference type scale the button's centre can still be off screen.
      await tester.ensureVisible(
        find.byKey(const Key('summary-more-workouts')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('summary-more-workouts')));
      await tester.pumpAndSettle();
      expect(location(), '/exercises/workouts');
      expect(h.workout, isNull);
      h.dispose();
    });
  }

  testWidgets('an unknown release shows not-found with a way back', (
    tester,
  ) async {
    await pumpApp(tester, AzmLocales.english);
    go(AzmRoutes.freeWorkoutPreviewLocation('no-such-release'));
    await tester.pumpAndSettle();
    expect(find.text('This workout is no longer available.'), findsOneWidget);
    await tester.tap(find.text('More workouts'));
    await tester.pumpAndSettle();
    expect(location(), '/exercises/workouts');
  });

  testWidgets('an offline preview read shows the error state with retry', (
    tester,
  ) async {
    await pumpApp(tester, AzmLocales.english);
    h.backend.failNextWithKind(
      MockOperation.fetchWorkoutRelease,
      AzmErrorKind.network,
    );
    go(
      AzmRoutes.freeWorkoutPreviewLocation(
        FreeWorkoutFixtures.fullBodyAReleaseId,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workout-preview')), findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workout-preview')), findsOneWidget);
  });
}
