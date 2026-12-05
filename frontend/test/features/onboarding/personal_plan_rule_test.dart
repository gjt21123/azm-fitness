import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/onboarding/domain/personal_plan_rule.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:flutter_test/flutter_test.dart';

/// RFC-0010 §G.1 `personal-plan-rule` v1: the full vector table.
///
/// The level and the focus are independent steps of the rule, so the table is
/// written as two hand-checked tables (60 level rows: 4 `fitness_level` × 5
/// activity × 3 age; 32 focus rows: every subset of the 5 areas), and the
/// last group checks every one of the 60 × 32 = 1920 input combinations
/// against the pair the two tables give. A rule change that bumps
/// [personalPlanRuleVersion] must update these tables.
const int _year = 2026;

enum _Age {
  unknown(null),
  under60(1980),
  from60(1960);

  const _Age(this.birthYear);

  final int? birthYear;
}

const List<(FitnessLevel?, AzmActivityLevel?, _Age, FitnessLevel)>
_levels = <(FitnessLevel?, AzmActivityLevel?, _Age, FitnessLevel)>[
  (null, null, _Age.unknown, FitnessLevel.beginner),
  (null, null, _Age.under60, FitnessLevel.beginner),
  (null, null, _Age.from60, FitnessLevel.beginner),
  (null, AzmActivityLevel.sedentary, _Age.unknown, FitnessLevel.beginner),
  (null, AzmActivityLevel.sedentary, _Age.under60, FitnessLevel.beginner),
  (null, AzmActivityLevel.sedentary, _Age.from60, FitnessLevel.beginner),
  (null, AzmActivityLevel.lightlyActive, _Age.unknown, FitnessLevel.beginner),
  (null, AzmActivityLevel.lightlyActive, _Age.under60, FitnessLevel.beginner),
  (null, AzmActivityLevel.lightlyActive, _Age.from60, FitnessLevel.beginner),
  (
    null,
    AzmActivityLevel.moderatelyActive,
    _Age.unknown,
    FitnessLevel.beginner,
  ),
  (
    null,
    AzmActivityLevel.moderatelyActive,
    _Age.under60,
    FitnessLevel.beginner,
  ),
  (null, AzmActivityLevel.moderatelyActive, _Age.from60, FitnessLevel.beginner),
  (null, AzmActivityLevel.veryActive, _Age.unknown, FitnessLevel.beginner),
  (null, AzmActivityLevel.veryActive, _Age.under60, FitnessLevel.beginner),
  (null, AzmActivityLevel.veryActive, _Age.from60, FitnessLevel.beginner),
  (FitnessLevel.beginner, null, _Age.unknown, FitnessLevel.beginner),
  (FitnessLevel.beginner, null, _Age.under60, FitnessLevel.beginner),
  (FitnessLevel.beginner, null, _Age.from60, FitnessLevel.beginner),
  (
    FitnessLevel.beginner,
    AzmActivityLevel.sedentary,
    _Age.unknown,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.beginner,
    AzmActivityLevel.sedentary,
    _Age.under60,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.beginner,
    AzmActivityLevel.sedentary,
    _Age.from60,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.beginner,
    AzmActivityLevel.lightlyActive,
    _Age.unknown,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.beginner,
    AzmActivityLevel.lightlyActive,
    _Age.under60,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.beginner,
    AzmActivityLevel.lightlyActive,
    _Age.from60,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.beginner,
    AzmActivityLevel.moderatelyActive,
    _Age.unknown,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.beginner,
    AzmActivityLevel.moderatelyActive,
    _Age.under60,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.beginner,
    AzmActivityLevel.moderatelyActive,
    _Age.from60,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.beginner,
    AzmActivityLevel.veryActive,
    _Age.unknown,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.beginner,
    AzmActivityLevel.veryActive,
    _Age.under60,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.beginner,
    AzmActivityLevel.veryActive,
    _Age.from60,
    FitnessLevel.beginner,
  ),
  (FitnessLevel.intermediate, null, _Age.unknown, FitnessLevel.intermediate),
  (FitnessLevel.intermediate, null, _Age.under60, FitnessLevel.intermediate),
  (FitnessLevel.intermediate, null, _Age.from60, FitnessLevel.beginner),
  (
    FitnessLevel.intermediate,
    AzmActivityLevel.sedentary,
    _Age.unknown,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.intermediate,
    AzmActivityLevel.sedentary,
    _Age.under60,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.intermediate,
    AzmActivityLevel.sedentary,
    _Age.from60,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.intermediate,
    AzmActivityLevel.lightlyActive,
    _Age.unknown,
    FitnessLevel.intermediate,
  ),
  (
    FitnessLevel.intermediate,
    AzmActivityLevel.lightlyActive,
    _Age.under60,
    FitnessLevel.intermediate,
  ),
  (
    FitnessLevel.intermediate,
    AzmActivityLevel.lightlyActive,
    _Age.from60,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.intermediate,
    AzmActivityLevel.moderatelyActive,
    _Age.unknown,
    FitnessLevel.intermediate,
  ),
  (
    FitnessLevel.intermediate,
    AzmActivityLevel.moderatelyActive,
    _Age.under60,
    FitnessLevel.intermediate,
  ),
  (
    FitnessLevel.intermediate,
    AzmActivityLevel.moderatelyActive,
    _Age.from60,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.intermediate,
    AzmActivityLevel.veryActive,
    _Age.unknown,
    FitnessLevel.intermediate,
  ),
  (
    FitnessLevel.intermediate,
    AzmActivityLevel.veryActive,
    _Age.under60,
    FitnessLevel.intermediate,
  ),
  (
    FitnessLevel.intermediate,
    AzmActivityLevel.veryActive,
    _Age.from60,
    FitnessLevel.beginner,
  ),
  (FitnessLevel.advanced, null, _Age.unknown, FitnessLevel.advanced),
  (FitnessLevel.advanced, null, _Age.under60, FitnessLevel.advanced),
  (FitnessLevel.advanced, null, _Age.from60, FitnessLevel.intermediate),
  (
    FitnessLevel.advanced,
    AzmActivityLevel.sedentary,
    _Age.unknown,
    FitnessLevel.intermediate,
  ),
  (
    FitnessLevel.advanced,
    AzmActivityLevel.sedentary,
    _Age.under60,
    FitnessLevel.intermediate,
  ),
  (
    FitnessLevel.advanced,
    AzmActivityLevel.sedentary,
    _Age.from60,
    FitnessLevel.beginner,
  ),
  (
    FitnessLevel.advanced,
    AzmActivityLevel.lightlyActive,
    _Age.unknown,
    FitnessLevel.advanced,
  ),
  (
    FitnessLevel.advanced,
    AzmActivityLevel.lightlyActive,
    _Age.under60,
    FitnessLevel.advanced,
  ),
  (
    FitnessLevel.advanced,
    AzmActivityLevel.lightlyActive,
    _Age.from60,
    FitnessLevel.intermediate,
  ),
  (
    FitnessLevel.advanced,
    AzmActivityLevel.moderatelyActive,
    _Age.unknown,
    FitnessLevel.advanced,
  ),
  (
    FitnessLevel.advanced,
    AzmActivityLevel.moderatelyActive,
    _Age.under60,
    FitnessLevel.advanced,
  ),
  (
    FitnessLevel.advanced,
    AzmActivityLevel.moderatelyActive,
    _Age.from60,
    FitnessLevel.intermediate,
  ),
  (
    FitnessLevel.advanced,
    AzmActivityLevel.veryActive,
    _Age.unknown,
    FitnessLevel.advanced,
  ),
  (
    FitnessLevel.advanced,
    AzmActivityLevel.veryActive,
    _Age.under60,
    FitnessLevel.advanced,
  ),
  (
    FitnessLevel.advanced,
    AzmActivityLevel.veryActive,
    _Age.from60,
    FitnessLevel.intermediate,
  ),
];

const List<(Set<AzmFocusArea>, PersonalPlanFocus)>
_focuses = <(Set<AzmFocusArea>, PersonalPlanFocus)>[
  (<AzmFocusArea>{}, PersonalPlanFocus.fullBody),
  (<AzmFocusArea>{AzmFocusArea.fullBody}, PersonalPlanFocus.fullBody),
  (<AzmFocusArea>{AzmFocusArea.arm}, PersonalPlanFocus.upperBody),
  (
    <AzmFocusArea>{AzmFocusArea.fullBody, AzmFocusArea.arm},
    PersonalPlanFocus.fullBody,
  ),
  (<AzmFocusArea>{AzmFocusArea.chest}, PersonalPlanFocus.upperBody),
  (
    <AzmFocusArea>{AzmFocusArea.fullBody, AzmFocusArea.chest},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.arm, AzmFocusArea.chest},
    PersonalPlanFocus.upperBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.fullBody, AzmFocusArea.arm, AzmFocusArea.chest},
    PersonalPlanFocus.fullBody,
  ),
  (<AzmFocusArea>{AzmFocusArea.abs}, PersonalPlanFocus.core),
  (
    <AzmFocusArea>{AzmFocusArea.fullBody, AzmFocusArea.abs},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.arm, AzmFocusArea.abs},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.fullBody, AzmFocusArea.arm, AzmFocusArea.abs},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.chest, AzmFocusArea.abs},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.fullBody, AzmFocusArea.chest, AzmFocusArea.abs},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.arm, AzmFocusArea.chest, AzmFocusArea.abs},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{
      AzmFocusArea.fullBody,
      AzmFocusArea.arm,
      AzmFocusArea.chest,
      AzmFocusArea.abs,
    },
    PersonalPlanFocus.fullBody,
  ),
  (<AzmFocusArea>{AzmFocusArea.leg}, PersonalPlanFocus.lowerBody),
  (
    <AzmFocusArea>{AzmFocusArea.fullBody, AzmFocusArea.leg},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.arm, AzmFocusArea.leg},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.fullBody, AzmFocusArea.arm, AzmFocusArea.leg},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.chest, AzmFocusArea.leg},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.fullBody, AzmFocusArea.chest, AzmFocusArea.leg},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.arm, AzmFocusArea.chest, AzmFocusArea.leg},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{
      AzmFocusArea.fullBody,
      AzmFocusArea.arm,
      AzmFocusArea.chest,
      AzmFocusArea.leg,
    },
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.abs, AzmFocusArea.leg},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.fullBody, AzmFocusArea.abs, AzmFocusArea.leg},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.arm, AzmFocusArea.abs, AzmFocusArea.leg},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{
      AzmFocusArea.fullBody,
      AzmFocusArea.arm,
      AzmFocusArea.abs,
      AzmFocusArea.leg,
    },
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{AzmFocusArea.chest, AzmFocusArea.abs, AzmFocusArea.leg},
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{
      AzmFocusArea.fullBody,
      AzmFocusArea.chest,
      AzmFocusArea.abs,
      AzmFocusArea.leg,
    },
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{
      AzmFocusArea.arm,
      AzmFocusArea.chest,
      AzmFocusArea.abs,
      AzmFocusArea.leg,
    },
    PersonalPlanFocus.fullBody,
  ),
  (
    <AzmFocusArea>{
      AzmFocusArea.fullBody,
      AzmFocusArea.arm,
      AzmFocusArea.chest,
      AzmFocusArea.abs,
      AzmFocusArea.leg,
    },
    PersonalPlanFocus.fullBody,
  ),
];

void main() {
  test('the rule is version 1 and the selection carries it', () {
    expect(personalPlanRuleVersion, 1);
    const selection = PersonalPlanSelection(
      level: FitnessLevel.beginner,
      focus: PersonalPlanFocus.fullBody,
    );
    expect(selection.version, personalPlanRuleVersion);
    expect(personalPlanSeniorAge, 60);
  });

  test('the level table has every fitness × activity × age row once', () {
    expect(_levels, hasLength(4 * 5 * 3));
    expect(
      _levels.map((row) => (row.$1, row.$2, row.$3)).toSet(),
      hasLength(_levels.length),
    );
  });

  test('the focus table has every subset of the five areas once', () {
    expect(_focuses, hasLength(32));
    expect(
      _focuses
          .map(
            (row) => (row.$1.toList()..sort((a, b) => a.index - b.index))
                .map((area) => area.name)
                .join(','),
          )
          .toSet(),
      hasLength(32),
    );
  });

  group('level vectors', () {
    for (final (fitness, activity, age, expected) in _levels) {
      test(
        '${fitness?.name ?? 'no level'}, ${activity?.name ?? 'no activity'}, '
        '${age.name} → ${expected.name}',
        () {
          final inputs = PersonalPlanInputs(
            fitnessLevel: fitness,
            activityLevel: activity,
            birthYear: age.birthYear,
          );
          expect(personalPlanLevel(inputs, currentYear: _year), expected);
        },
      );
    }
  });

  group('focus vectors', () {
    for (final (areas, expected) in _focuses) {
      test('{${areas.map((area) => area.name).join(', ')}} → '
          '${expected.wireValue}', () {
        expect(personalPlanFocus(areas), expected);
      });
    }
  });

  test('every input combination gives the pair of its two table rows', () {
    var checked = 0;
    for (final (fitness, activity, age, level) in _levels) {
      for (final (areas, focus) in _focuses) {
        final selection = selectPersonalPlan(
          PersonalPlanInputs(
            fitnessLevel: fitness,
            activityLevel: activity,
            focusAreas: areas,
            birthYear: age.birthYear,
          ),
          currentYear: _year,
        );
        expect(
          selection,
          PersonalPlanSelection(level: level, focus: focus),
          reason: '$fitness $activity $age $areas',
        );
        checked++;
      }
    }
    expect(checked, 1920);
  });

  group('age boundary (Q-8, PLN1-D03)', () {
    FitnessLevel levelFor(int? birthYear) => personalPlanLevel(
      PersonalPlanInputs(
        fitnessLevel: FitnessLevel.advanced,
        birthYear: birthYear,
      ),
      currentYear: _year,
    );

    test('59 by year keeps the level', () {
      expect(levelFor(_year - 59), FitnessLevel.advanced);
    });

    test('60 by year lowers it, even before the birthday', () {
      expect(levelFor(_year - 60), FitnessLevel.intermediate);
    });

    test('the oldest year Settings offers (100) lowers it once', () {
      final (oldest, _) = DeviceProfile.birthYearRange(DateTime(_year));
      expect(levelFor(oldest), FitnessLevel.intermediate);
    });

    test('a birth year after the current year is ignored', () {
      expect(levelFor(_year + 1), FitnessLevel.advanced);
    });
  });

  test('a new phone (no device answers) gives full body at fitness_level '
      '(Q-9)', () {
    for (final level in FitnessLevel.values) {
      expect(
        selectPersonalPlan(
          PersonalPlanInputs(fitnessLevel: level),
          currentYear: _year,
        ),
        PersonalPlanSelection(level: level, focus: PersonalPlanFocus.fullBody),
      );
    }
  });

  test('the focus groups use workout_focus wire values', () {
    expect(PersonalPlanFocus.values.map((focus) => focus.wireValue), <String>[
      'full_body',
      'core',
      'upper_body',
      'lower_body',
    ]);
    expect(
      PersonalPlanFocus.fromWire('lower_body'),
      PersonalPlanFocus.lowerBody,
    );
    expect(PersonalPlanFocus.fromWire('conditioning'), isNull);
    expect(PersonalPlanFocus.fromWire(null), isNull);
  });
}
