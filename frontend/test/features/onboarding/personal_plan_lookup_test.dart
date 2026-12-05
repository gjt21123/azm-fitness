import 'dart:convert';
import 'dart:io';

import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/onboarding/domain/personal_plan_rule.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/programs/application/personal_plan.dart';
import 'package:flutter_test/flutter_test.dart';

/// RFC-0010 §G.1's lookup and fallbacks against the listing fixtures in
/// `fixtures/personal_plan_listings.json` (synthetic rows standing in for
/// PI1a's `program_listings` markers and CNT4's twelve releases).
Map<String, List<PersonalPlanListing>> _loadFixtures() {
  final json = jsonDecode(
    File('test/features/onboarding/fixtures/personal_plan_listings.json')
        .readAsStringSync(),
  ) as Map<String, Object?>;
  return <String, List<PersonalPlanListing>>{
    for (final MapEntry(:key, :value) in json.entries)
      if (value is List)
        key: <PersonalPlanListing>[
          for (final row in value)
            PersonalPlanListing.fromJson((row as Map).cast<String, Object?>()),
        ],
  };
}

PersonalPlanSelection _pair(FitnessLevel level, PersonalPlanFocus focus) =>
    PersonalPlanSelection(level: level, focus: focus);

String _markerId(FitnessLevel level, PersonalPlanFocus focus) =>
    'pp-${level.name[0]}-${focus.wireValue}';

void main() {
  final fixtures = _loadFixtures();

  test('the full fixture holds the twelve templates and three challenges', () {
    final full = fixtures['full']!;
    expect(full.where((listing) => listing.isPersonalPlan), hasLength(12));
    expect(
      full.where(
        (listing) => listing.familyKey == personalPlanChallengeFamilyKey,
      ),
      hasLength(3),
    );
  });

  group('exact match: every pair finds its template', () {
    for (final level in FitnessLevel.values) {
      for (final focus in PersonalPlanFocus.values) {
        test('${level.name} × ${focus.wireValue}', () {
          final match = findPersonalPlan(
            fixtures['full']!,
            _pair(level, focus),
            fitnessLevel: FitnessLevel.advanced,
          )!;
          expect(match.step, PersonalPlanMatchStep.exact);
          expect(match.listing.programId, _markerId(level, focus));
          expect(match.isPersonalised, isTrue);
        });
      }
    }
  });

  group('fallback 1: the same level at full body', () {
    for (final level in FitnessLevel.values) {
      test('${level.name} core is missing → ${level.name} full body', () {
        final match = findPersonalPlan(
          fixtures['no_core']!,
          _pair(level, PersonalPlanFocus.core),
          fitnessLevel: level,
        )!;
        expect(match.step, PersonalPlanMatchStep.sameLevelFullBody);
        expect(
          match.listing.programId,
          _markerId(level, PersonalPlanFocus.fullBody),
        );
        expect(match.selection, _pair(level, PersonalPlanFocus.core));
      });
    }
  });

  group('fallback 2: beginner full body', () {
    for (final level in <FitnessLevel>[
      FitnessLevel.intermediate,
      FitnessLevel.advanced,
    ]) {
      test('${level.name} leg with only beginner full body published', () {
        final match = findPersonalPlan(
          fixtures['beginner_full_body_only']!,
          _pair(level, PersonalPlanFocus.lowerBody),
          fitnessLevel: level,
        )!;
        expect(match.step, PersonalPlanMatchStep.beginnerFullBody);
        expect(match.listing.programId, 'pp-b-full_body');
        expect(match.isPersonalised, isTrue);
      });
    }
  });

  group('fallback 3: the full-body challenge at fitness_level', () {
    test('uses the profile level, not the lowered rule level', () {
      // An advanced user aged 66: the rule says intermediate, the challenge
      // follows `fitness_level` (RFC-0009 Q-8).
      final match = findPersonalPlan(
        fixtures['challenge_only']!,
        _pair(FitnessLevel.intermediate, PersonalPlanFocus.upperBody),
        fitnessLevel: FitnessLevel.advanced,
      )!;
      expect(match.step, PersonalPlanMatchStep.challenge);
      expect(match.listing.programId, 'ch-a');
      expect(match.isPersonalised, isFalse);
    });

    for (final level in FitnessLevel.values) {
      test('${level.name} → ch-${level.name[0]}', () {
        final match = findPersonalPlan(
          fixtures['challenge_only']!,
          _pair(FitnessLevel.beginner, PersonalPlanFocus.fullBody),
          fitnessLevel: level,
        )!;
        expect(match.listing.programId, 'ch-${level.name[0]}');
      });
    }

    test('no fitness_level → the beginner challenge (PLN1-D01)', () {
      final match = findPersonalPlan(
        fixtures['challenge_only']!,
        _pair(FitnessLevel.beginner, PersonalPlanFocus.fullBody),
        fitnessLevel: null,
      )!;
      expect(match.listing.programId, 'ch-b');
    });

    test('another full-body family never stands in for the challenge', () {
      // `challenge_beginner_only` has full-body-28 at beginner but only the
      // beginner challenge; an advanced profile finds nothing.
      expect(
        findPersonalPlan(
          fixtures['challenge_beginner_only']!,
          _pair(FitnessLevel.advanced, PersonalPlanFocus.fullBody),
          fitnessLevel: FitnessLevel.advanced,
        ),
        isNull,
      );
    });
  });

  test('an empty catalog gives no plan (the caller shows its empty state)', () {
    expect(
      findPersonalPlan(
        fixtures['empty']!,
        _pair(FitnessLevel.beginner, PersonalPlanFocus.fullBody),
        fitnessLevel: FitnessLevel.beginner,
      ),
      isNull,
    );
  });

  group('robustness', () {
    test('unknown or half markers never match; the challenge is used', () {
      final listings = fixtures['unknown_markers']!;
      expect(listings.where((listing) => listing.isPersonalPlan), isEmpty);
      final match = findPersonalPlan(
        listings,
        _pair(FitnessLevel.beginner, PersonalPlanFocus.fullBody),
        fitnessLevel: FitnessLevel.beginner,
      )!;
      expect(match.step, PersonalPlanMatchStep.challenge);
      expect(match.listing.programId, 'ch-b');
    });

    test('duplicate markers resolve to the smaller program_id '
        '(PLN1-D05)', () {
      final listings = fixtures['duplicates']!;
      for (final ordered in <List<PersonalPlanListing>>[
        listings,
        listings.reversed.toList(),
      ]) {
        final match = findPersonalPlan(
          ordered,
          _pair(FitnessLevel.beginner, PersonalPlanFocus.fullBody),
          fitnessLevel: FitnessLevel.beginner,
        )!;
        expect(match.listing.programId, 'pp-b-full_body-1');
      }
    });
  });

  group('recommendPersonalPlan (rule + lookup)', () {
    const profile = Profile(
      userId: 'user-1',
      locale: 'ar',
      timezone: 'Asia/Riyadh',
      unitSystem: UnitSystem.metric,
      fitnessLevel: FitnessLevel.advanced,
    );

    test('device answers pick the template', () {
      final match = recommendPersonalPlan(
        profile: profile,
        answers: const DeviceProfile(
          gender: AzmGender.female,
          birthYear: 1960,
          focusAreas: <AzmFocusArea>{AzmFocusArea.arm, AzmFocusArea.chest},
          activityLevel: AzmActivityLevel.sedentary,
        ),
        listings: fixtures['full']!,
        currentYear: 2026,
      )!;
      // advanced − sedentary − age 66 = beginner; arm + chest = upper body.
      expect(
        match.selection,
        _pair(FitnessLevel.beginner, PersonalPlanFocus.upperBody),
      );
      expect(match.listing.programId, 'pp-b-upper_body');
    });

    test('gender changes nothing (media variant only)', () {
      String? pick(AzmGender gender) => recommendPersonalPlan(
        profile: profile,
        answers: DeviceProfile(
          gender: gender,
          focusAreas: const <AzmFocusArea>{AzmFocusArea.leg},
        ),
        listings: fixtures['full']!,
        currentYear: 2026,
      )?.listing.programId;
      expect(pick(AzmGender.male), 'pp-a-lower_body');
      expect(pick(AzmGender.female), 'pp-a-lower_body');
    });

    test('a new phone without device answers → full body at fitness_level '
        '(Q-9)', () {
      final match = recommendPersonalPlan(
        profile: profile,
        answers: null,
        listings: fixtures['full']!,
        currentYear: 2026,
      )!;
      expect(match.step, PersonalPlanMatchStep.exact);
      expect(match.listing.programId, 'pp-a-full_body');
    });

    test('before the templates exist: the Q-8 challenge (ONB2 interim)', () {
      final match = recommendPersonalPlan(
        profile: profile,
        answers: const DeviceProfile(
          focusAreas: <AzmFocusArea>{AzmFocusArea.abs},
        ),
        listings: fixtures['challenge_only']!,
        currentYear: 2026,
      )!;
      expect(match.step, PersonalPlanMatchStep.challenge);
      expect(match.listing.programId, 'ch-a');
    });

    test('no profile and no answers → beginner full body', () {
      final match = recommendPersonalPlan(
        profile: null,
        answers: null,
        listings: fixtures['full']!,
        currentYear: 2026,
      )!;
      expect(match.listing.programId, 'pp-b-full_body');
    });
  });
}
