import 'dart:async' show unawaited;

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/domain/session_feedback.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'workout_test_harness.dart';

/// A real local session, with a completed set and a held quit reason.
/// The programme/workout prose is the approved bilingual contract fixture,
/// not reference-app text. Push over Home to exercise a genuine back stack;
/// this does not change the app's entry callbacks (DR15 owns those).
Future<WorkoutHarness> pumpDr16ResumePreview(
  WidgetTester tester,
  Locale locale, {
  double textScale = 1,
  double width = 425,
  String day = Fixture.dayTwo,
}) async {
  tester.view.physicalSize = Size(width * 3, 920 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final h = WorkoutHarness();
  addTearDown(h.dispose);
  h.container.read(localeControllerProvider.notifier).select(locale);
  await h.container.read(sessionControllerProvider.notifier).signIn();
  final enrollment = await h.enroll();
  await h.controller.start(
    enrollmentId: enrollment.enrollmentId,
    programDayId: day,
    release: await h.release(
      day == Fixture.dayTwo
          ? MockBackend.workoutReleaseTwoId
          : MockBackend.workoutReleaseOneId,
      locale: locale.languageCode,
    ),
    contentLocale: locale.languageCode,
  );
  if (day == Fixture.dayTwo) await h.controller.logSet(reps: 10);
  await h.controller.holdQuitReason(SessionQuitReason.noTime);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.view.padding = const FakeViewPadding(top: 72, bottom: 102);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: h.container, child: const AzmApp()),
  );
  await tester.pumpAndSettle();
  final router = h.container.read(routerProvider);
  router.go(AzmRoutes.homePath);
  await tester.pumpAndSettle();
  // The push completes on Back; do not await it before checking the preview.
  unawaited(router.push<void>(workoutPreviewLocation(day)));
  await tester.pumpAndSettle();
  expect(router.canPop(), isTrue);
  expect(find.byType(BackButton), findsOneWidget);
  expect(h.workout!.phase, WorkoutPhase.paused);
  return h;
}
