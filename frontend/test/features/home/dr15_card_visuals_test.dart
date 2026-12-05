import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/core/models/program_listing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/dr15_card_visuals.dart';
import '../../support/content_backed.dart';
import '../../support/golden_harness.dart';

void main() {
  setUpAll(loadAzmGoldenFonts);
  test('B57 existing indexed onboarding palette retains B56 semantic hues', () {
    expect(
      [
        for (final index in [4, 1, 2, 3, 5, 7])
          AzmTokens.programGradients[index].colors.first,
      ],
      const [
        Color(0xFF15803D),
        Color(0xFF6D28D9),
        Color(0xFF0F766E),
        Color(0xFFBE123C),
        Color(0xFFC2410C),
        Color(0xFF1D4ED8),
      ],
    );
    expect(AzmTokens.programGradients.first, AzmTokens.primaryGradient);
  });
  test(
    'DR15: white text and pill colors pass AA throughout every gradient',
    () {
      for (final gradient in AzmTokens.challengeCardGradients) {
        for (var step = 0; step <= 100; step++) {
          final color = Color.lerp(
            gradient.colors.first,
            gradient.colors.last,
            step / 100,
          )!;
          expect(
            1.05 / (color.computeLuminance() + 0.05),
            greaterThanOrEqualTo(4.5),
          );
        }
      }
      final badgeRatio =
          (AzmTokens.programBadgePeach.computeLuminance() + 0.05) /
          (AzmTokens.ink.computeLuminance() + 0.05);
      expect(badgeRatio, greaterThanOrEqualTo(4.5));
    },
  );
  test('DR15: sampled family colors survive different release identifiers', () {
    for (final family in <String>[
      'core-burn-14',
      'upper-body-28',
      'calisthenics-28',
      'pelvic-floor-14',
      'core-30',
      'dumbbell-30',
      'lower-body-challenge',
      'posture-28',
      'fat-loss-men-30',
    ]) {
      expect(
        AzmTokens.challengeCardGradientFor('v1', familyKey: family),
        same(AzmTokens.challengeCardGradientFor('v2', familyKey: family)),
      );
    }
    expect(
      AzmTokens.challengeCardGradientFor('unknown'),
      isNot(same(AzmTokens.personalProgramGradient)),
    );
  });
  for (final locale in AzmLocales.supported) {
    for (final width in AzmGoldenWidth.values) {
      for (final scale in <double>[1, 1.2, 1.3, 1.31, 1.5, 2]) {
        testWidgets(
          'DR15 ${locale.languageCode} ${width.name} $scale personalised badge, facts and action',
          (tester) => exerciseDr15PersonalCard(
            tester,
            locale,
            width: width,
            scale: scale,
          ),
        );
      }
    }
  }
  for (final locale in AzmLocales.supported) {
    for (final tab in <ProgramTab>[
      ProgramTab.all,
      ProgramTab.fullBody,
      ProgramTab.muscleBuilding,
    ]) {
      for (final scale in <double>[1, 2]) {
        testWidgets(
          'DR15 R1 real personalised list ${locale.languageCode} ${tab.name} $scale',
          (tester) => exerciseDr15PersonalCard(
            tester,
            locale,
            listTab: tab,
            scale: scale,
          ),
        );
      }
    }
  }
  for (final locale in AzmLocales.supported) {
    for (final width in AzmGoldenWidth.values) {
      for (final scale in <double>[1, 2]) {
        testWidgets(
          'B57 approved p057 ${locale.languageCode} ${width.name} $scale',
          (tester) => exerciseDr15PersonalCard(
            tester,
            locale,
            width: width,
            scale: scale,
            listTab: ProgramTab.muscleBuilding,
            approvedMembership: true,
          ),
        );
      }
    }
  }
  final content = AzmContent.load();
  test('DR15 R2 authored personal-template filter eligibility matrix', () {
    for (final locale in AzmLocales.supported) {
      final templates = content
          .programListings(locale.languageCode, withTemplates: true)
          .where((listing) => listing.isPersonalPlan)
          .toList();
      expect(templates, hasLength(12));
      expect(templates.map((row) => row.personalLevel).toSet(), <String>{
        'beginner',
        'intermediate',
        'advanced',
      });
      expect(templates.map((row) => row.personalFocus).toSet(), <String>{
        'full_body',
        'core',
        'upper_body',
        'lower_body',
      });
      for (final template in templates) {
        expect(template.goalCode, 'general_fitness');
        expect(ProgramTab.all.matches(template), isTrue);
        expect(ProgramTab.muscleBuilding.matches(template), isFalse);
        expect(ProgramTab.weightLoss.matches(template), isFalse);
        expect(
          ProgramTab.fullBody.matches(template),
          template.personalFocus == 'full_body',
        );
      }
      expect(templates.where(ProgramTab.fullBody.matches), hasLength(3));
      expect(
        content
            .programListings(locale.languageCode)
            .where(ProgramTab.muscleBuilding.matches)
            .map((row) => row.familyKey)
            .toSet(),
        <String>{
          'upper-body-28',
          'calisthenics-28',
          'dumbbell-30',
          'dumbbell-strength',
        },
      );
    }
  });

  for (final locale in AzmLocales.supported) {
    final owned = content
        .programListings(locale.languageCode, withTemplates: true)
        .where((listing) => listing.isPersonalPlan)
        .toList();
    for (final width in AzmGoldenWidth.values) {
      for (final listing in owned) {
        testWidgets(
          'DR15 R1 ${locale.languageCode} ${width.name} 200% full owned title ${listing.release.id}',
          (tester) => exerciseDr15PersonalCard(
            tester,
            locale,
            width: width,
            scale: 2,
            personalReleaseId: listing.release.id,
          ),
        );
      }
    }
  }
}
