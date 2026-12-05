import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/ids/client_ids.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/content_section.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/program_listing.dart';
import '../../auth/application/session_controller.dart';
import '../../catalog/application/exercise_catalog_controller.dart';
import '../../onboarding/domain/personal_plan_rule.dart';
import '../../profile/application/device_profile.dart';
import 'personal_plan.dart';
import 'program_controller.dart';

// ---------------------------------------------------------------------------
// CL1b (RFC-0009 §B.3, §B.4, §C.3.3, §C.3.4; D-056): the challenge catalog
// from `program_listings`, its families and tabs, the "for you" card, the
// Home sections with their built-in fallback, and the level switch.
// ---------------------------------------------------------------------------

/// The challenge catalog (data-access 1.10.0): listed, unmarked programmes
/// in `sort_order`. `publishedProgramsProvider` derives from it, so a retry
/// invalidates this provider.
final programListingsProvider =
    FutureProvider.autoDispose<List<ProgramListing>>((ref) {
      return ref
          .watch(backendProvider)
          .fetchProgramListings(locale: ref.watch(activeContentLocaleProvider));
    });

/// The catalog grouped into families, in list order.
final programFamiliesProvider = FutureProvider.autoDispose<List<ProgramFamily>>(
  (ref) async {
    return ProgramFamily.group(await ref.watch(programListingsProvider.future));
  },
);

/// The family that lists [releaseId], or null (a template, a retired or an
/// unlisted release).
ProgramFamily? familyOfRelease(
  Iterable<ProgramFamily> families,
  String releaseId,
) {
  for (final family in families) {
    if (family.contains(releaseId)) return family;
  }
  return null;
}

/// The profile's `fitness_level` as the catalog's level.
ExerciseDifficulty? profileLevel(Profile? profile) =>
    switch (profile?.fitnessLevel) {
      FitnessLevel.beginner => ExerciseDifficulty.beginner,
      FitnessLevel.intermediate => ExerciseDifficulty.intermediate,
      FitnessLevel.advanced => ExerciseDifficulty.advanced,
      null => null,
    };

/// The first card of the challenge list and carousel (1.8.0 `p016`
/// «مخصصة لك»): PLN1's personal-plan template when one is listed for the
/// rule's answer, else RFC-0009 Q-8's full-body challenge at the profile's
/// level.
class ForYouPick {
  const ForYouPick({required this.listing, required this.personalised});

  final ProgramListing listing;

  /// True for a template ("Customised for you"); false for the Q-8
  /// challenge ("For you").
  final bool personalised;
}

/// PLN1's rule (RFC-0010 §G.1) over the marked listings, through the 1.10.0
/// lookup by pair in the rule's order: the pair, the same level at full
/// body, beginner full body; then the Q-8 challenge from the catalog. A
/// failed lookup remains an error; only a confirmed no-match falls through
/// to the challenge. Ordinary families remain usable. Null when neither exists.
final forYouPickProvider = FutureProvider.autoDispose<ForYouPick?>((ref) async {
  final listings = await ref.watch(programListingsProvider.future);
  final profile = ref.watch(
    sessionControllerProvider.select((session) => session.profile),
  );
  final answers = ref.watch(deviceProfileControllerProvider);
  final backend = ref.watch(backendProvider);
  final locale = ref.watch(activeContentLocaleProvider);
  final selection = selectPersonalPlan(
    PersonalPlanInputs(
      fitnessLevel: profile?.fitnessLevel,
      activityLevel: answers.activityLevel,
      focusAreas: answers.focusAreas,
      birthYear: answers.birthYear,
    ),
    currentYear: ref.watch(todayProvider).year,
  );
  final pairs = <(FitnessLevel, PersonalPlanFocus)>{
    (selection.level, selection.focus),
    (selection.level, PersonalPlanFocus.fullBody),
    (FitnessLevel.beginner, PersonalPlanFocus.fullBody),
  };
  for (final (level, focus) in pairs) {
    final hit = await backend.fetchPersonalPlanListing(
      locale: locale,
      level: level.name,
      focus: focus.wireValue,
    );
    if (hit != null) return ForYouPick(listing: hit, personalised: true);
  }
  final level = profileLevel(profile) ?? ExerciseDifficulty.beginner;
  for (final listing in listings) {
    if (listing.familyKey == personalPlanChallengeFamilyKey &&
        listing.level == level) {
      return ForYouPick(listing: listing, personalised: false);
    }
  }
  return null;
});

/// One card of the challenge list or carousel: a family shown through one
/// of its levels, or the "for you" pick.
class ChallengeCardEntry {
  const ChallengeCardEntry({
    required this.listing,
    required this.family,
    this.forYou,
    this.suitsYou = false,
  });

  final ProgramListing listing;

  /// Null for a personal-plan template (it belongs to no catalog family).
  final ProgramFamily? family;

  /// Set on the first card: personalised (a template) or not (Q-8).
  final ForYouPick? forYou;

  /// D-026's tag: the level matches and the sessions per week are within
  /// one of the profile's training days.
  final bool suitsYou;
}

/// The cards in list order: the "for you" pick first, then one card per
/// family (the member at the profile's level, else the easiest), each family
/// once; the member the caller is enrolled in when [enrolledReleaseId] is
/// one. [order], when given, is a section's programme ids: the families it
/// names come first in its order, the others after in `sort_order`.
List<ChallengeCardEntry> challengeCards({
  required List<ProgramFamily> families,
  required ForYouPick? forYou,
  required Profile? profile,
  ProgramTab tab = ProgramTab.all,
  List<String>? order,
  String? enrolledReleaseId,
}) {
  final level = profileLevel(profile);
  final days = profile?.trainingDaysPerWeek;
  bool suits(ProgramListing listing) =>
      (level != null || days != null) &&
      (level == null || listing.level == level) &&
      (days == null || (listing.release.sessionsPerWeek - days).abs() <= 1);

  var ordered = families;
  if (order != null && order.isNotEmpty) {
    final rank = <String, int>{
      for (final (index, id) in order.indexed) id: index,
    };
    int rankOf(ProgramFamily family) => family.members
        .map((member) => rank[member.programId] ?? order.length)
        .reduce((a, b) => a < b ? a : b);
    final indexed = families.indexed.toList()
      ..sort((a, b) {
        final byRank = rankOf(a.$2).compareTo(rankOf(b.$2));
        return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
      });
    ordered = <ProgramFamily>[for (final (_, family) in indexed) family];
  }

  final pickFamily =
      forYou == null || forYou.personalised || !tab.matches(forYou.listing)
      ? null
      : familyOfRelease(families, forYou.listing.release.id);
  final entries = <ChallengeCardEntry>[
    if (forYou != null && tab.matches(forYou.listing))
      ChallengeCardEntry(
        listing: forYou.listing,
        family: pickFamily,
        forYou: forYou,
      ),
    for (final family in ordered)
      if (family != pickFamily && family.matches(tab))
        () {
          // The enrolled level, when the caller follows this family.
          final eligible = ProgramFamily(
            family.key,
            family.members.where(tab.matches),
          );
          final listing =
              eligible.members
                  .where((member) => member.release.id == enrolledReleaseId)
                  .firstOrNull ??
              eligible.representative(level);
          return ChallengeCardEntry(
            listing: listing,
            family: family,
            suitsYou: suits(listing),
          );
        }(),
  ];
  final seen = <String>{};
  return entries.where((entry) => seen.add(entry.listing.programId)).toList();
}

// ---------------------------------------------------------------------------
// Home sections (RFC-0009 §C.3.4)
// ---------------------------------------------------------------------------

/// The listed Home sections; an error or an empty read gives
/// [SectionSet.empty], so Home always has its built-in order to fall back
/// to and never shows a section error (§C.3.4).
final homeSectionsProvider = FutureProvider.autoDispose<SectionSet>((
  ref,
) async {
  try {
    final sections = await ref
        .watch(backendProvider)
        .fetchContentSections(
          surface: SectionSurface.home,
          locale: ref.watch(activeContentLocaleProvider),
        );
    return SectionSet(sections);
  } on AzmFailure {
    return SectionSet.empty;
  }
});

/// The section key of Home's challenge carousel (content-sections 1.x).
const String homeChallengesSectionKey = 'home-challenges';

/// The section key of Home's body-focus tabs.
const String homeBodyFocusSectionKey = 'home-body-focus';

/// The programme ids the carousel section names, in its order; null when
/// the section is absent, so the caller keeps `sort_order`.
List<String>? sectionProgramOrder(SectionSet sections, String key) {
  final section = sections.byKey(key);
  if (section == null) return null;
  final ids = <String>[for (final item in section.items) ?item.programId];
  return ids.isEmpty ? null : ids;
}

// ---------------------------------------------------------------------------
// The level switch (RFC-0009 §C.3.3, Q-9; PAR1-Q4)
// ---------------------------------------------------------------------------

/// What the level switch is doing or why it stopped.
class LevelSwitchState {
  const LevelSwitchState({
    this.busy = false,
    this.failure,
    this.leftPrevious = false,
  });

  final bool busy;
  final AzmFailure? failure;

  /// The old enrolment was left before the failure: the user has no active
  /// programme until Retry enrols the new level.
  final bool leftPrevious;
}

/// Switches an active enrolment to a sibling level: `leave_program`, then
/// `enroll_in_program` with a fresh `client_enrollment_id` (one active
/// enrolment per user, so the order is fixed). The id is kept per target
/// until success, so a retry after a lost answer replays the same enrolment
/// instead of creating a second one; a leave already applied
/// (`ENROLLMENT_NOT_ACTIVE`) is not repeated. History is kept by the
/// server; the new level starts at day 1 and the per-enrolment adjustment
/// starts at 0 (RFC-0004 Q-6).
class LevelSwitchController extends Notifier<LevelSwitchState> {
  String? _target;
  String? _clientEnrollmentId;
  bool _left = false;

  @override
  LevelSwitchState build() => const LevelSwitchState();

  Future<bool> switchTo({
    required String enrollmentId,
    required String targetReleaseId,
  }) async {
    if (state.busy) return false;
    if (_target != targetReleaseId) {
      _target = targetReleaseId;
      _clientEnrollmentId = ClientIds.newId();
      _left = false;
    }
    state = LevelSwitchState(busy: true, leftPrevious: _left);
    final backend = ref.read(backendProvider);
    try {
      if (!_left) {
        try {
          await backend.leaveProgram(enrollmentId: enrollmentId);
        } on AzmFailure catch (failure) {
          // A leave applied before a lost answer: carry on with the enrol.
          if (failure.code != AzmErrorCode.enrollmentNotActive) rethrow;
        }
        _left = true;
      }
      await backend.enrollInProgram(
        clientEnrollmentId: _clientEnrollmentId!,
        programReleaseId: targetReleaseId,
      );
      _target = null;
      _clientEnrollmentId = null;
      _left = false;
      ref.read(enrollmentRefreshTickProvider.notifier).state++;
      state = const LevelSwitchState();
      return true;
    } on AzmFailure catch (failure) {
      if (_left) ref.read(enrollmentRefreshTickProvider.notifier).state++;
      state = LevelSwitchState(failure: failure, leftPrevious: _left);
      return false;
    }
  }

  void clearFailure() =>
      state = LevelSwitchState(leftPrevious: state.leftPrevious);
}

final levelSwitchControllerProvider =
    NotifierProvider<LevelSwitchController, LevelSwitchState>(
      LevelSwitchController.new,
    );
