import '../../../core/models/profile.dart';
import '../../onboarding/domain/personal_plan_rule.dart';
import '../../profile/application/device_profile.dart';

/// The family RFC-0009 Q-8 shows as the "for you" card, one release per level
/// (RFC-0009 §B.3 row 1). The last fallback of the personalised plan.
const String personalPlanChallengeFamilyKey = 'full-body-challenge';

/// One `program_listings` row as the personalised-plan lookup reads it
/// (RFC-0009 §C.3.3 M5 plus RFC-0010 §G.1's markers, which PI1a adds). Rows
/// carrying markers are the twelve `personal-plan` releases; they are left out
/// of the catalog and search and shown only as the "Customised for you" card.
///
/// Until PI1a ships the markers, callers pass fixtures or the listed rows they
/// have; a row without markers can only match the last fallback.
class PersonalPlanListing {
  const PersonalPlanListing({
    required this.programId,
    required this.familyKey,
    this.level,
    this.personalLevel,
    this.personalFocus,
  });

  /// Decodes a PostgREST row. Unknown `level` or marker values decode as null,
  /// so a value added after this build never matches; a row with only one
  /// marker (the server's check forbids it) is treated as unmarked.
  factory PersonalPlanListing.fromJson(Map<String, Object?> json) {
    final personalLevel = _level(json['personal_level']);
    final personalFocus = PersonalPlanFocus.fromWire(json['personal_focus']);
    final marked = personalLevel != null && personalFocus != null;
    return PersonalPlanListing(
      programId: json['program_id']! as String,
      familyKey: json['family_key']! as String,
      level: _level(json['level']),
      personalLevel: marked ? personalLevel : null,
      personalFocus: marked ? personalFocus : null,
    );
  }

  final String programId;
  final String familyKey;

  /// `program_listings.level` (the programme's difficulty).
  final FitnessLevel? level;
  final FitnessLevel? personalLevel;
  final PersonalPlanFocus? personalFocus;

  bool get isPersonalPlan => personalLevel != null && personalFocus != null;

  static FitnessLevel? _level(Object? value) => switch (value) {
    'beginner' => FitnessLevel.beginner,
    'intermediate' => FitnessLevel.intermediate,
    'advanced' => FitnessLevel.advanced,
    _ => null,
  };
}

/// Which step of §G.1's order found the listing.
enum PersonalPlanMatchStep {
  /// The selected `(level, focus)` pair.
  exact,

  /// Fallback 1: the same level at full body.
  sameLevelFullBody,

  /// Fallback 2: beginner full body.
  beginnerFullBody,

  /// Fallback 3: RFC-0009 Q-8's full-body challenge at `fitness_level`.
  challenge,
}

class PersonalPlanMatch {
  const PersonalPlanMatch({
    required this.selection,
    required this.listing,
    required this.step,
  });

  /// The rule's output, kept even when a fallback found the listing.
  final PersonalPlanSelection selection;
  final PersonalPlanListing listing;
  final PersonalPlanMatchStep step;

  /// True when the card may say "Customised for you": one of the twelve
  /// templates was found. The challenge is the generic "for you" card.
  bool get isPersonalised => step != PersonalPlanMatchStep.challenge;
}

/// Finds the listing for [selection] among [listings], in §G.1's order: the
/// pair, the same level at full body, beginner full body, then the
/// `full-body-challenge` release whose level is [fitnessLevel] (beginner when
/// the profile has none, PLN1-D01). Null when none exists; the caller shows
/// its empty state and offers no enrolment.
///
/// Two rows with the same markers (a content error) resolve to the smaller
/// `program_id`, so the answer never depends on the read order (PLN1-D05).
PersonalPlanMatch? findPersonalPlan(
  Iterable<PersonalPlanListing> listings,
  PersonalPlanSelection selection, {
  required FitnessLevel? fitnessLevel,
}) {
  final sorted = listings.toList()
    ..sort((a, b) => a.programId.compareTo(b.programId));

  PersonalPlanListing? marked(FitnessLevel level, PersonalPlanFocus focus) {
    for (final listing in sorted) {
      if (listing.personalLevel == level && listing.personalFocus == focus) {
        return listing;
      }
    }
    return null;
  }

  final steps = <(PersonalPlanMatchStep, PersonalPlanListing? Function())>[
    (
      PersonalPlanMatchStep.exact,
      () => marked(selection.level, selection.focus),
    ),
    (
      PersonalPlanMatchStep.sameLevelFullBody,
      () => marked(selection.level, PersonalPlanFocus.fullBody),
    ),
    (
      PersonalPlanMatchStep.beginnerFullBody,
      () => marked(FitnessLevel.beginner, PersonalPlanFocus.fullBody),
    ),
    (
      PersonalPlanMatchStep.challenge,
      () {
        final level = fitnessLevel ?? FitnessLevel.beginner;
        for (final listing in sorted) {
          if (!listing.isPersonalPlan &&
              listing.familyKey == personalPlanChallengeFamilyKey &&
              listing.level == level) {
            return listing;
          }
        }
        return null;
      },
    ),
  ];
  for (final (step, find) in steps) {
    final listing = find();
    if (listing != null) {
      return PersonalPlanMatch(
        selection: selection,
        listing: listing,
        step: step,
      );
    }
  }
  return null;
}

/// The rule and the lookup together, for ONB2 and PF4: the server profile's
/// `fitness_level`, the device answers (null on a new phone, Q-9), and the
/// device's local year.
PersonalPlanMatch? recommendPersonalPlan({
  required Profile? profile,
  required DeviceProfile? answers,
  required Iterable<PersonalPlanListing> listings,
  required int currentYear,
}) {
  final fitnessLevel = profile?.fitnessLevel;
  final selection = selectPersonalPlan(
    PersonalPlanInputs(
      fitnessLevel: fitnessLevel,
      activityLevel: answers?.activityLevel,
      focusAreas: answers?.focusAreas ?? const <AzmFocusArea>{},
      birthYear: answers?.birthYear,
    ),
    currentYear: currentYear,
  );
  return findPersonalPlan(listings, selection, fitnessLevel: fitnessLevel);
}
