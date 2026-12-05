import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/enrollment.dart';
import '../../../core/models/profile.dart';
import '../../auth/application/session_controller.dart';
import 'program_controller.dart';

/// One published program with how well it fits the caller's onboarding
/// answers (D-026).
class RankedProgram {
  const RankedProgram({required this.release, required this.suitsYou});

  final ProgramReleaseView release;

  /// Shown as the "مناسب لك / Suits you" tag: the level matches (when the
  /// profile has one) and the sessions per week are within one of the
  /// profile's training days (when it has those). False when the profile
  /// answered neither, so a tag is never shown on no evidence.
  final bool suitsYou;
}

/// Orders [releases] by fit with [profile] (D-026; no plan generation,
/// ONB-11 stays rejected):
///
/// 1. level distance — `program_releases.difficulty` against
///    `profiles.fitness_level` on the enum's own order (exact, one step,
///    two steps; an unknown difficulty sorts last);
/// 2. `|sessions_per_week − training_days_per_week|`.
///
/// Session duration is **not** a criterion: the list read
/// (`fetchPublishedProgramReleases`) carries no workout durations, and the
/// brief forbids adding an embed only for this. The sort is stable, so ties
/// keep the server's contracted order (`difficulty.asc,id.asc`), and a
/// profile with no answers leaves the list exactly as read.
List<RankedProgram> rankPrograms(
  List<ProgramReleaseView> releases,
  Profile? profile,
) {
  final level = profile?.fitnessLevel;
  final days = profile?.trainingDaysPerWeek;
  final indexed = releases.indexed.toList(growable: false);

  int levelDistance(ProgramReleaseView release) {
    if (level == null) return 0;
    final rank = _levelRank(release.difficulty);
    if (rank == null) return 3;
    return (rank - level.index).abs();
  }

  int daysDistance(ProgramReleaseView release) =>
      days == null ? 0 : (release.sessionsPerWeek - days).abs();

  indexed.sort((a, b) {
    final byLevel = levelDistance(a.$2).compareTo(levelDistance(b.$2));
    if (byLevel != 0) return byLevel;
    final byDays = daysDistance(a.$2).compareTo(daysDistance(b.$2));
    if (byDays != 0) return byDays;
    return a.$1.compareTo(b.$1);
  });

  final answered = level != null || days != null;
  return <RankedProgram>[
    for (final (_, release) in indexed)
      RankedProgram(
        release: release,
        suitsYou:
            answered &&
            levelDistance(release) == 0 &&
            daysDistance(release) <= 1,
      ),
  ];
}

/// `fitness_level`'s declared order, the same one [FitnessLevel] uses.
int? _levelRank(String difficulty) => switch (difficulty) {
  'beginner' => FitnessLevel.beginner.index,
  'intermediate' => FitnessLevel.intermediate.index,
  'advanced' => FitnessLevel.advanced.index,
  _ => null,
};

/// The published programs ranked for the signed-in profile. Derived only
/// from reads the app already makes — the program list and the profile the
/// session holds — so it adds no backend call and no read shape.
final rankedProgramsProvider = FutureProvider.autoDispose<List<RankedProgram>>((
  ref,
) async {
  final releases = await ref.watch(publishedProgramsProvider.future);
  final profile = ref.watch(
    sessionControllerProvider.select((session) => session.profile),
  );
  return rankPrograms(releases, profile);
});
