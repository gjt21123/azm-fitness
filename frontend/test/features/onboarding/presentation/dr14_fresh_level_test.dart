import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/onboarding/presentation/onboarding_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/dr14_fresh_level.dart';
import '../../../support/golden_harness.dart';

void main() {
  setUpAll(loadAzmGoldenFonts);
  for (final language in ['en', 'ar']) {
    testWidgets(
      'fresh d008 $language: Skip applies fallback only when unanswered',
      (tester) async {
        final h = await pumpDr14FreshLevel(tester, Locale(language));
        await tapDr14(tester, find.byKey(const Key('onboarding-skip')));
        expect(
          h.container.read(onboardingFormControllerProvider).currentStep,
          OnboardingStep.activityLevel,
        );
        expect(
          h.container.read(onboardingFormControllerProvider).fitnessLevel,
          FitnessLevel.beginner,
        );
        await tapDr14(tester, find.byKey(const Key('onboarding-back')));
        expect(dr14Next(tester).onPressed, isNotNull);
        final cards = find.byType(OnboardingOptionCard);
        expect(
          tester.widget<OnboardingOptionCard>(cards.first).selected,
          isTrue,
        );
        await tapDr14(tester, cards.at(2));
        await tapDr14(tester, find.byKey(const Key('onboarding-skip')));
        expect(
          h.container.read(onboardingFormControllerProvider).fitnessLevel,
          FitnessLevel.advanced,
        );
        expect(tester.takeException(), isNull);
      },
    );
    for (final guest in [true, false]) {
      testWidgets(
        'fresh d008 $language guest=$guest: choose, advance, revisit',
        (tester) async {
          final h = await pumpDr14FreshLevel(
            tester,
            Locale(language),
            guest: guest,
          );
          final form = h.container.read(
            onboardingFormControllerProvider.notifier,
          );
          // Both the UI and controller refuse to advance an unanswered level.
          await tapDr14(tester, find.byKey(const Key('onboarding-next')));
          form.goNext();
          await tester.pumpAndSettle();
          expect(
            h.container.read(onboardingFormControllerProvider).currentStep,
            OnboardingStep.fitnessLevel,
          );
          final cards = find.byType(OnboardingOptionCard);
          await tapDr14(tester, cards.first);
          expect(
            h.container.read(onboardingFormControllerProvider).fitnessLevel,
            FitnessLevel.beginner,
          );
          expect(dr14Next(tester).onPressed, isNotNull);
          final beginner = tester.widget<AzmOptionGlyph>(
            find.byType(AzmOptionGlyph).first,
          );
          expect(beginner.icon, Icons.spa_outlined);
          expect(beginner.selected, isTrue);
          // A non-default saved answer must survive both directions of revisiting.
          await tapDr14(tester, cards.at(2));
          await tapDr14(tester, find.byKey(const Key('onboarding-next')));
          expect(
            h.container.read(onboardingFormControllerProvider).currentStep,
            OnboardingStep.activityLevel,
          );
          await tapDr14(tester, find.byKey(const Key('onboarding-back')));
          expect(
            h.container.read(onboardingFormControllerProvider).fitnessLevel,
            FitnessLevel.advanced,
          );
          expect(
            tester.widget<OnboardingOptionCard>(cards.at(2)).selected,
            isTrue,
          );
          expect(dr14Next(tester).onPressed, isNotNull);
          await tapDr14(tester, find.byKey(const Key('onboarding-back')));
          await tapDr14(tester, find.byKey(const Key('onboarding-next')));
          expect(
            h.container.read(onboardingFormControllerProvider).fitnessLevel,
            FitnessLevel.advanced,
          );
          expect(
            tester.widget<OnboardingOptionCard>(cards.at(2)).selected,
            isTrue,
          );
          expect(dr14Next(tester).onPressed, isNotNull);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
