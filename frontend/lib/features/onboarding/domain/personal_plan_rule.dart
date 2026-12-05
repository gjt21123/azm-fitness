/// RFC-0010 §G.1 rule `personal-plan-rule` (D-057): which of the twelve
/// `personal-plan` template releases (3 levels × 4 focus groups) suits the
/// onboarding answers. Pure: no I/O, no clock, no storage; ONB2 and PF4 call
/// it, and the Home card recomputes it on the device before enrolment.
///
/// Nothing here is stored (§G.1 "Stored result"): the device-only answers
/// (activity, focus, birth year) stay on the device (Q-9), so on a new phone
/// they are missing and the rule gives full body at `fitness_level`.
///
/// Inputs the rule deliberately ignores (Q-7): the goal (`user_goals`) is copy
/// only, the period answer creates no variant, and gender picks the media
/// variant (RFC-0001), never the content.
library;

import '../../../core/models/profile.dart';
import '../../profile/application/device_profile.dart';

/// The version of the rule below. Bump it whenever an input, a mapping or a
/// threshold changes, and update the vector table in
/// `test/features/onboarding/personal_plan_rule_test.dart` with it.
const int personalPlanRuleVersion = 1;

/// The age from which the level is lowered by one (Q-8; the coach may change
/// it, which is a version bump).
const int personalPlanSeniorAge = 60;

/// The four focus groups of the templates (§G.1), carried on the listing's
/// `personal_focus` marker with `public.workout_focus`'s wire values.
enum PersonalPlanFocus {
  fullBody('full_body'),
  core('core'),
  upperBody('upper_body'),
  lowerBody('lower_body');

  const PersonalPlanFocus(this.wireValue);

  final String wireValue;

  /// Null for any other value, so a marker this build does not know never
  /// matches.
  static PersonalPlanFocus? fromWire(Object? value) {
    for (final focus in values) {
      if (focus.wireValue == value) return focus;
    }
    return null;
  }
}

/// The answers the rule reads. Every field may be missing.
class PersonalPlanInputs {
  const PersonalPlanInputs({
    this.fitnessLevel,
    this.activityLevel,
    this.focusAreas = const <AzmFocusArea>{},
    this.birthYear,
  });

  /// `profiles.fitness_level` (server).
  final FitnessLevel? fitnessLevel;

  /// The device's activity answer (RP5, d009).
  final AzmActivityLevel? activityLevel;

  /// The device's focus areas (RP5/ONB2, d005).
  final Set<AzmFocusArea> focusAreas;

  /// The device's birth year (D-041).
  final int? birthYear;
}

/// The rule's output: the `(personal_level, personal_focus)` pair to look up.
class PersonalPlanSelection {
  const PersonalPlanSelection({required this.level, required this.focus});

  final FitnessLevel level;
  final PersonalPlanFocus focus;

  int get version => personalPlanRuleVersion;

  @override
  bool operator ==(Object other) =>
      other is PersonalPlanSelection &&
      other.level == level &&
      other.focus == focus;

  @override
  int get hashCode => Object.hash(level, focus);

  @override
  String toString() =>
      'PersonalPlanSelection(${level.name}, ${focus.wireValue}, '
      'v$version)';
}

/// Applies `personal-plan-rule` v1 to [inputs]; [currentYear] is the device's
/// local year (the caller's clock, so the rule stays pure).
PersonalPlanSelection selectPersonalPlan(
  PersonalPlanInputs inputs, {
  required int currentYear,
}) => PersonalPlanSelection(
  level: personalPlanLevel(inputs, currentYear: currentYear),
  focus: personalPlanFocus(inputs.focusAreas),
);

/// The level step of the rule:
///
/// - start from `fitness_level` (beginner when it is missing, PLN1-D01);
/// - the lowest activity answer ([AzmActivityLevel.sedentary]) lowers it by
///   one;
/// - an age of [personalPlanSeniorAge] or more lowers it by one;
/// - both lowerings add up (PLN1-D02), and the level never goes below
///   beginner.
///
/// The age is `currentYear − birthYear`: a birth year alone cannot tell
/// whether the birthday has passed, and the older reading is the
/// conservative one (PLN1-D03). A birth year in the future is ignored.
FitnessLevel personalPlanLevel(
  PersonalPlanInputs inputs, {
  required int currentYear,
}) {
  var index = (inputs.fitnessLevel ?? FitnessLevel.beginner).index;
  if (inputs.activityLevel == AzmActivityLevel.sedentary) index -= 1;
  final birthYear = inputs.birthYear;
  if (birthYear != null && birthYear <= currentYear) {
    if (currentYear - birthYear >= personalPlanSeniorAge) index -= 1;
  }
  return FitnessLevel.values[index < 0 ? 0 : index];
}

/// The focus step of the rule: every chosen area in one group gives that
/// group; no area, areas from several groups, or [AzmFocusArea.fullBody]
/// among them give full body.
PersonalPlanFocus personalPlanFocus(Set<AzmFocusArea> areas) {
  if (areas.isEmpty) return PersonalPlanFocus.fullBody;
  final groups = <PersonalPlanFocus>{for (final area in areas) _group(area)};
  return groups.length == 1 ? groups.single : PersonalPlanFocus.fullBody;
}

PersonalPlanFocus _group(AzmFocusArea area) => switch (area) {
  AzmFocusArea.fullBody => PersonalPlanFocus.fullBody,
  AzmFocusArea.arm => PersonalPlanFocus.upperBody,
  AzmFocusArea.chest => PersonalPlanFocus.upperBody,
  AzmFocusArea.abs => PersonalPlanFocus.core,
  AzmFocusArea.leg => PersonalPlanFocus.lowerBody,
};
