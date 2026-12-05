import '../../../core/models/catalog.dart';
import '../../../core/models/workout.dart';
import '../../search/application/search_filters.dart' show normalizeSearchText;

/// RX1 (1.8.0 `p027`/`p028`): what the replace sheet recommends and how it
/// filters the exercise catalog.
///
/// The catalog has no typed relations yet (RFC-0001 §B `exercise_relations`
/// is Proposed) and no movement-pattern or area field, so both are derived
/// from what a published release already carries (RX1-D01):
///
/// - **Movement pattern** is approximated by the primary muscle groups
///   ([primaryMusclesOf]); **area** maps those groups onto 1.8.0's body
///   areas ([ReplaceArea.ofMuscle]).
/// - **Similar**, **easier** and **harder** (RX2): another exercise sharing
///   a primary muscle group (else, when none does, the same area) at the
///   same, a lower or a higher level, the nearest level first.
/// - Within each, the slot's named alternatives (`exercise_alternatives`,
///   coach-curated) come first, then exercises needing no equipment the
///   current one does not, then the catalog order.
///
/// When RFC-0001's `progression`/`regression` relations ship, the server's
/// relations replace this rule (handoff follow-up RX1-B01).

/// 1.8.0's focus areas (`p028`: abs, chest, back, arm, legs, glutes,
/// shoulders), plus AZM's full body, which the catalog uses
/// (`jumping-jack`) and 1.8.0's tiles have no place for.
enum ReplaceArea {
  abs,
  chest,
  back,
  arm,
  legs,
  glutes,
  shoulders,
  fullBody;

  /// The area of one `muscle_groups.code` (the 11 reference codes,
  /// `20260902190003_reference_data.sql`); null for a code added later.
  static ReplaceArea? ofMuscle(String code) => switch (code) {
    'core' => ReplaceArea.abs,
    'chest' => ReplaceArea.chest,
    'back' => ReplaceArea.back,
    'biceps' || 'triceps' => ReplaceArea.arm,
    'quadriceps' || 'hamstrings' || 'calves' => ReplaceArea.legs,
    'glutes' => ReplaceArea.glutes,
    'shoulders' => ReplaceArea.shoulders,
    'full_body' => ReplaceArea.fullBody,
    _ => null,
  };
}

/// The primary muscle group codes of [exercise]; every listed group when
/// none is marked primary.
Set<String> primaryMusclesOf(ExerciseReleaseSummary exercise) {
  final primary = <String>{
    for (final muscle in exercise.muscles)
      if (muscle.role == MuscleRole.primary) muscle.muscleGroup.code,
  };
  if (primary.isNotEmpty) return primary;
  return <String>{
    for (final muscle in exercise.muscles) muscle.muscleGroup.code,
  };
}

/// The areas of [exercise]'s primary muscle groups.
Set<ReplaceArea> areasOf(ExerciseReleaseSummary exercise) => <ReplaceArea>{
  for (final code in primaryMusclesOf(exercise)) ?ReplaceArea.ofMuscle(code),
};

/// The equipment codes [exercise] cannot be done without.
Set<String> requiredEquipmentOf(ExerciseReleaseSummary exercise) => <String>{
  for (final item in exercise.equipment)
    if (item.requirement == EquipmentRequirement.required) item.equipment.code,
};

/// The level order the rule compares (beginner 0 … advanced 2); null for a
/// level this build does not know, which is never recommended.
int? levelRank(ExerciseDifficulty difficulty) => switch (difficulty) {
  ExerciseDifficulty.beginner => 0,
  ExerciseDifficulty.intermediate => 1,
  ExerciseDifficulty.advanced => 2,
  ExerciseDifficulty.unknown => null,
};

/// Why an exercise is recommended (`p027`'s grey label). RX2 (REA4 C39):
/// 1.8.0 labels each pick by its level against the current exercise.
enum ReplaceRecommendation { similar, easier, harder }

class RecommendedReplacement {
  const RecommendedReplacement(this.exercise, this.kind);

  final ExerciseReleaseSummary exercise;
  final ReplaceRecommendation kind;
}

/// RX2 (REA4 C39, `p18.k`): up to two at the same level, up to two easier,
/// and one harder only while fewer than [maxRecommendedReplacements] are
/// picked.
const int maxSimilarReplacements = 2;
const int maxEasierReplacements = 2;
const int maxHarderReplacements = 1;
const int maxRecommendedReplacements = 5;

/// The "Recommended" rows for replacing [current] from [catalog] (RX1-D01
/// pools, RX2 buckets): the same level, then easier, then harder (see the
/// constants above). Within a bucket the exercises the user chose most often
/// in this slot before come first ([pastCounts], by `exercise_id`), then the
/// RX1 order (nearest level, named alternative, no extra equipment, catalog
/// order). 1.8.0 shuffles the rest; AZM keeps a stable order (RX2-D02).
/// [current] itself, and anything sharing its exercise, is never offered.
List<RecommendedReplacement> recommendReplacements(
  ExerciseReleaseSummary current,
  List<ExerciseReleaseSummary> catalog, {
  Map<String, int> pastCounts = const <String, int>{},
}) {
  final rank = levelRank(current.difficulty);
  if (rank == null) return const <RecommendedReplacement>[];
  final muscles = primaryMusclesOf(current);
  final areas = areasOf(current);
  final named = <String>{
    for (final row in current.alternatives ?? const <ExerciseAlternative>[])
      row.alternativeExerciseId,
  };
  final equipment = requiredEquipmentOf(current);
  final order = <String, int>{
    for (final (index, exercise) in catalog.indexed) exercise.id: index,
  };

  final candidates = <ExerciseReleaseSummary>[
    for (final exercise in catalog)
      if (exercise.exerciseId != current.exerciseId &&
          levelRank(exercise.difficulty) != null)
        exercise,
  ];
  final samePattern = <ExerciseReleaseSummary>[
    for (final exercise in candidates)
      if (primaryMusclesOf(exercise).any(muscles.contains)) exercise,
  ];
  final sameArea = <ExerciseReleaseSummary>[
    for (final exercise in candidates)
      if (!samePattern.contains(exercise) &&
          areasOf(exercise).any(areas.contains))
        exercise,
  ];

  int compare(ExerciseReleaseSummary a, ExerciseReleaseSummary b) {
    final usedA = pastCounts[a.exerciseId] ?? 0;
    final usedB = pastCounts[b.exerciseId] ?? 0;
    if (usedA != usedB) return usedB.compareTo(usedA);
    final levelA = (levelRank(a.difficulty)! - rank).abs();
    final levelB = (levelRank(b.difficulty)! - rank).abs();
    if (levelA != levelB) return levelA.compareTo(levelB);
    final namedA = named.contains(a.exerciseId) ? 0 : 1;
    final namedB = named.contains(b.exerciseId) ? 0 : 1;
    if (namedA != namedB) return namedA.compareTo(namedB);
    final kitA = equipment.containsAll(requiredEquipmentOf(a)) ? 0 : 1;
    final kitB = equipment.containsAll(requiredEquipmentOf(b)) ? 0 : 1;
    if (kitA != kitB) return kitA.compareTo(kitB);
    return order[a.id]!.compareTo(order[b.id]!);
  }

  List<ExerciseReleaseSummary> pick(
    bool Function(int level) accepts,
    int limit,
  ) {
    final picked = <ExerciseReleaseSummary>[];
    for (final pool in <List<ExerciseReleaseSummary>>[samePattern, sameArea]) {
      if (picked.length >= limit) break;
      final matching = <ExerciseReleaseSummary>[
        for (final exercise in pool)
          if (accepts(levelRank(exercise.difficulty)!)) exercise,
      ]..sort(compare);
      picked.addAll(matching.take(limit - picked.length));
    }
    return picked;
  }

  final picks = <RecommendedReplacement>[
    for (final exercise in pick(
      (level) => level == rank,
      maxSimilarReplacements,
    ))
      RecommendedReplacement(exercise, ReplaceRecommendation.similar),
    for (final exercise in pick((level) => level < rank, maxEasierReplacements))
      RecommendedReplacement(exercise, ReplaceRecommendation.easier),
  ];
  if (picks.length < maxRecommendedReplacements) {
    picks.addAll(<RecommendedReplacement>[
      for (final exercise in pick(
        (level) => level > rank,
        maxHarderReplacements,
      ))
        RecommendedReplacement(exercise, ReplaceRecommendation.harder),
    ]);
  }
  return picks;
}

// ---------------------------------------------------------------------------
// RX2 (REA4 C39, `bv1`): "Your past choices"
// ---------------------------------------------------------------------------

/// One exercise the user put in a slot's place before: how often, and when
/// last. Kept per planned exercise on this device only (RX2-D03).
class ReplaceChoice {
  const ReplaceChoice({
    required this.exerciseId,
    required this.count,
    required this.lastUsed,
  });

  final String exerciseId;
  final int count;
  final DateTime lastUsed;

  ReplaceChoice used(DateTime at) =>
      ReplaceChoice(exerciseId: exerciseId, count: count + 1, lastUsed: at);
}

/// The past choices, by the planned exercise's `exercise_id`.
typedef ReplaceHistory = Map<String, List<ReplaceChoice>>;

/// How many past choices the sheet lists (1.8.0: the top five).
const int maxPastReplacementChoices = 5;

/// [history] with [chosen] counted once more in [plannedExerciseId]'s slot.
/// Choosing the planned exercise back is not a replacement and is not
/// counted.
ReplaceHistory recordReplaceChoice(
  ReplaceHistory history, {
  required String plannedExerciseId,
  required String chosen,
  required DateTime at,
}) {
  if (chosen == plannedExerciseId) return history;
  final choices = <ReplaceChoice>[...?history[plannedExerciseId]];
  final index = choices.indexWhere((choice) => choice.exerciseId == chosen);
  if (index < 0) {
    choices.add(ReplaceChoice(exerciseId: chosen, count: 1, lastUsed: at));
  } else {
    choices[index] = choices[index].used(at);
  }
  return <String, List<ReplaceChoice>>{...history, plannedExerciseId: choices};
}

/// The use counts of [plannedExerciseId]'s slot, by `exercise_id`, for
/// [recommendReplacements]' ranking.
Map<String, int> pastReplaceCounts(
  ReplaceHistory history,
  String plannedExerciseId,
) => <String, int>{
  for (final choice in history[plannedExerciseId] ?? const <ReplaceChoice>[])
    choice.exerciseId: choice.count,
};

/// "Your past choices": the exercises the user put in [planned]'s place
/// before, most used first (then most recent), that [catalog] still
/// publishes, without [current], [planned] and anything in [exclude] (the
/// recommended rows); at most [maxPastReplacementChoices].
List<ExerciseReleaseSummary> pastReplacementChoices(
  ExerciseReleaseSummary planned,
  ExerciseReleaseSummary current,
  List<ExerciseReleaseSummary> catalog,
  ReplaceHistory history, {
  Set<String> exclude = const <String>{},
}) {
  final byExercise = <String, ExerciseReleaseSummary>{
    for (final exercise in catalog) exercise.exerciseId: exercise,
  };
  final choices = <ReplaceChoice>[...?history[planned.exerciseId]]
    ..sort((a, b) {
      if (a.count != b.count) return b.count.compareTo(a.count);
      return b.lastUsed.compareTo(a.lastUsed);
    });
  return <ExerciseReleaseSummary>[
    for (final choice in choices)
      if (choice.exerciseId != planned.exerciseId &&
          choice.exerciseId != current.exerciseId &&
          !exclude.contains(choice.exerciseId))
        ?byExercise[choice.exerciseId],
  ].take(maxPastReplacementChoices).toList(growable: false);
}

// ---------------------------------------------------------------------------
// RX2 (REA4 C40, `m33`): the target's unit on replace
// ---------------------------------------------------------------------------

/// LG1's reps → time constants (REA4 C8): 2 s a repetition, rounded up to a
/// multiple of 5 s, within 10–120 s. One helper for the replace rule and
/// the player's time mode (LG1 moves `timeModeSecondsFor` onto it).
const int lg1SecondsPerRep = 2;
const int lg1MinTimedSeconds = 10;
const int lg1TimedSecondsStep = 5;
const int lg1MaxTimedSeconds = 120;

/// The seconds [reps] repetitions last at [secondsPerRep] (LG1's rule).
int secondsForReps(num reps, {int secondsPerRep = lg1SecondsPerRep}) {
  final raw = reps * secondsPerRep;
  final stepped = (raw / lg1TimedSecondsStep).ceil() * lg1TimedSecondsStep;
  return stepped.clamp(lg1MinTimedSeconds, lg1MaxTimedSeconds);
}

/// C40's time → reps bounds: 4–16 repetitions.
const int replaceMinReps = 4;
const int replaceMaxReps = 16;

/// The repetitions [seconds] become on replace: the seconds over
/// [secondsPerRep], rounded, within [replaceMinReps]–[replaceMaxReps].
int repsForSeconds(num seconds, {int secondsPerRep = lg1SecondsPerRep}) =>
    (seconds / secondsPerRep).round().clamp(replaceMinReps, replaceMaxReps);

/// Whether [exercise] is held for time rather than counted: the release's
/// stored `hold` flag (data-access 1.11.0, D-058; HLD1).
bool isHoldExercise(ExerciseReleaseSummary exercise) => exercise.hold;

/// [item] with its target in [replacement]'s unit (C40): the same unit keeps
/// the amount; a counted slot given a held exercise becomes
/// [secondsForReps] of its reps; a held exercise's timed slot given a
/// counted exercise becomes [repsForSeconds] of its seconds. Any other slot
/// (a timed slot for a counted exercise, a distance) is unchanged, as AZM
/// can play a counted exercise for time.
ItemSnapshot convertReplacedTarget(
  ItemSnapshot item, {
  required ExerciseReleaseSummary planned,
  required ExerciseReleaseSummary replacement,
}) {
  final value = item.targetMax ?? item.targetMin;
  if (value == null || value <= 0) return item;
  final held = isHoldExercise(replacement);
  ItemSnapshot withTarget(TargetKind kind, int target) => ItemSnapshot(
    sortOrder: item.sortOrder,
    targetKind: kind,
    targetMin: target,
    targetMax: target,
    sets: item.sets,
    restSeconds: item.restSeconds,
    tempo: item.tempo,
    perSide: item.perSide,
    targetRpe: item.targetRpe,
  );
  if (item.targetKind == TargetKind.reps && held) {
    return withTarget(TargetKind.duration, secondsForReps(value));
  }
  if (item.targetKind == TargetKind.duration &&
      !held &&
      isHoldExercise(planned)) {
    return withTarget(TargetKind.reps, repsForSeconds(value));
  }
  return item;
}

/// The equipment filter value meaning "no required equipment".
const String noEquipmentFilter = 'none';

/// The replace sheet's filter (`p028`): one area, one level and one
/// equipment choice ([noEquipmentFilter] or an equipment code), each
/// optional. 1.8.0's third group is the type (warm-up, stretch, training);
/// the catalog has no type, so AZM filters by equipment instead (RX1-D03).
class ReplaceFilter {
  const ReplaceFilter({this.area, this.difficulty, this.equipment});

  final ReplaceArea? area;
  final ExerciseDifficulty? difficulty;
  final String? equipment;

  bool get isActive => area != null || difficulty != null || equipment != null;

  int get activeCount =>
      (area == null ? 0 : 1) +
      (difficulty == null ? 0 : 1) +
      (equipment == null ? 0 : 1);

  bool matches(ExerciseReleaseSummary exercise) {
    if (area != null && !areasOf(exercise).contains(area)) return false;
    if (difficulty != null && exercise.difficulty != difficulty) return false;
    final kit = equipment;
    if (kit == noEquipmentFilter) {
      if (requiredEquipmentOf(exercise).isNotEmpty) return false;
    } else if (kit != null &&
        !exercise.equipment.any((item) => item.equipment.code == kit)) {
      return false;
    }
    return true;
  }

  ReplaceFilter copyWith({
    Object? area = _unset,
    Object? difficulty = _unset,
    Object? equipment = _unset,
  }) => ReplaceFilter(
    area: identical(area, _unset) ? this.area : area as ReplaceArea?,
    difficulty: identical(difficulty, _unset)
        ? this.difficulty
        : difficulty as ExerciseDifficulty?,
    equipment: identical(equipment, _unset)
        ? this.equipment
        : equipment as String?,
  );

  @override
  bool operator ==(Object other) =>
      other is ReplaceFilter &&
      other.area == area &&
      other.difficulty == difficulty &&
      other.equipment == equipment;

  @override
  int get hashCode => Object.hash(area, difficulty, equipment);
}

const Object _unset = Object();

/// The filter the sheet opens with: the current exercise's first area, as
/// 1.8.0 opens on "Shoulder" for ARM CIRCLES (`p027`).
ReplaceFilter initialReplaceFilter(ExerciseReleaseSummary current) {
  final areas = areasOf(current);
  for (final area in ReplaceArea.values) {
    if (areas.contains(area)) return ReplaceFilter(area: area);
  }
  return const ReplaceFilter();
}

/// The "All" rows: [catalog] narrowed by [filter] and by [search] over the
/// name and summary (case and Arabic forms folded), without [current]'s
/// exercise, in the catalog's order.
List<ExerciseReleaseSummary> replacementCandidates(
  ExerciseReleaseSummary current,
  List<ExerciseReleaseSummary> catalog, {
  ReplaceFilter filter = const ReplaceFilter(),
  String search = '',
}) {
  final needle = normalizeSearchText(search);
  bool found(ExerciseReleaseSummary exercise) {
    if (needle.isEmpty) return true;
    final translation = exercise.translation;
    for (final text in <String?>[
      exercise.displayName,
      translation?.summary,
      exercise.exercise.slug.replaceAll('-', ' '),
    ]) {
      if (text != null && normalizeSearchText(text).contains(needle)) {
        return true;
      }
    }
    return false;
  }

  return <ExerciseReleaseSummary>[
    for (final exercise in catalog)
      if (exercise.exerciseId != current.exerciseId &&
          filter.matches(exercise) &&
          found(exercise))
        exercise,
  ];
}
