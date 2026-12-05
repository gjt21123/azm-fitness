import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/onboarding/presentation/onboarding_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_harness.dart';
import 'workout_test_harness.dart';

Future<void> tapDr14(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

FilledButton dr14Next(WidgetTester tester) => tester.widget<FilledButton>(
  find.descendant(
    of: find.byKey(const Key('onboarding-next')),
    matching: find.byType(FilledButton),
  ),
);

/// Real first-entry route, with no fitness-level pre-answer. Guest entry goes
/// through welcome's four consent controls; account entry keeps its age gate.
Future<WorkoutHarness> pumpDr14FreshLevel(
  WidgetTester tester,
  Locale locale, {
  bool guest = true,
}) async {
  useAzmGoldenWidth(tester, AzmGoldenWidth.capture);
  final h = WorkoutHarness(backend: MockBackend(onboarded: false));
  addTearDown(h.dispose);
  h.container.read(localeControllerProvider.notifier).select(locale);
  final session = h.container.read(sessionControllerProvider.notifier);
  if (guest) {
    await session.restore();
  } else {
    await session.signIn();
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(container: h.container, child: const AzmApp()),
  );
  await tester.pumpAndSettle();
  String path() => h.container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .path;
  if (guest) {
    expect(path(), AzmRoutes.welcomePath);
    for (final kind in ['ageEligibility', 'healthNotice', 'terms', 'privacy']) {
      await tapDr14(tester, find.byKey(Key('welcome-consent-$kind')));
    }
    await tapDr14(tester, find.byKey(const Key('welcome-start')));
  } else {
    expect(
      h.container.read(onboardingFormControllerProvider).currentStep,
      OnboardingStep.ageEligibility,
    );
    await tapDr14(tester, find.byType(OnboardingOptionCard).first);
    await tapDr14(tester, find.byKey(const Key('onboarding-next')));
  }
  expect(path(), AzmRoutes.onboardingPath);
  expect(h.container.read(onboardingFormControllerProvider).shortened, guest);
  // Select gender, then leave the optional focus/goal questions unanswered.
  await tapDr14(tester, find.byKey(const Key('onboarding-gender-male')));
  await tapDr14(tester, find.byKey(const Key('onboarding-next')));
  await tapDr14(tester, find.byKey(const Key('onboarding-next')));
  await tapDr14(tester, find.byKey(const Key('onboarding-next')));
  expect(
    h.container.read(onboardingFormControllerProvider).currentStep,
    OnboardingStep.fitnessLevel,
  );
  expect(
    h.container.read(onboardingFormControllerProvider).fitnessLevel,
    isNull,
  );
  final glyphs = tester
      .widgetList<AzmOptionGlyph>(find.byType(AzmOptionGlyph))
      .toList();
  expect(glyphs, hasLength(3));
  expect(glyphs.every((g) => !g.selected), isTrue);
  expect(glyphs.first.icon, Icons.spa_outlined);
  expect(glyphs.map((g) => g.icon).toSet(), hasLength(3));
  expect(dr14Next(tester).onPressed, isNull);
  expect(tester.takeException(), isNull);
  return h;
}
