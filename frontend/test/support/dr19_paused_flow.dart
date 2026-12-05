import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';
import 'workout_test_harness.dart';

Future<void> startDr19TimedFlow(
  WidgetTester tester,
  WorkoutHarness h,
  Locale locale, {
  AzmGoldenWidth width = AzmGoldenWidth.capture,
  double textScale = 1,
}) async {
  useAzmGoldenWidth(tester, width);
  h.container.read(localeControllerProvider.notifier).select(locale);
  await h.enroll();
  await h.container.read(sessionControllerProvider.notifier).signIn();
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData.fromView(tester.view)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: UncontrolledProviderScope(
        container: h.container,
        child: const AzmApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  h.container.read(routerProvider).go(workoutPreviewLocation(Fixture.dayTwo));
  await tester.pumpAndSettle();
  final start = find.byKey(const Key('workout-start'));
  await tester.ensureVisible(start);
  await tester.tap(start);
  await tester.pumpAndSettle();
}

Future<void> advanceDr19(
  WidgetTester tester,
  WorkoutHarness h,
  int seconds,
) async {
  for (var i = 0; i < seconds; i++) {
    h.clock.advance(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  }
  await tester.pump();
}

double dr19Fill(WidgetTester tester) => tester
    .widget<FractionallySizedBox>(find.byKey(const Key('player-pill-fill')))
    .widthFactor!;

Future<void> tapDr19Action(WidgetTester tester, String label) async {
  final action = find.bySemanticsLabel(label);
  await tester.ensureVisible(action);
  await tester.tap(action);
  await tester.pumpAndSettle();
}
