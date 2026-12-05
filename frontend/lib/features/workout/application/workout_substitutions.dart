import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/catalog.dart';
import '../../../core/models/workout.dart';
import '../domain/workout_plan.dart';

/// Preview substitution (SF2c, DEF-07): before a workout starts, the user may
/// swap a workout item's exercise for one of its named alternatives
/// (`data-access.v1.md` 1.2.3). The choice is sent as `p_substitutions` to
/// `start_workout`/`start_free_workout`, which is the only place
/// `rpc-workout-runtime.v1.md` 1.2.0 accepts a substitution: there is no RPC
/// to change the exercise of a session already started, so in-session
/// substitution is deferred (SF2c-D03).

/// The reason sent with a preview substitution; the contract's default.
const String previewSubstitutionReason = 'user_choice';

/// The user's choices on one workout preview: the chosen alternative's
/// published release by workout item id. Keyed by the workout release, and
/// dropped when the preview closes, so a choice never leaks into another
/// workout or a later visit.
final previewSubstitutionsProvider = StateProvider.autoDispose
    .family<Map<String, ExerciseReleaseSummary>, String>(
      (ref, workoutReleaseId) => const <String, ExerciseReleaseSummary>{},
    );

/// [plan] with each chosen item playing its alternative: the effective
/// exercise release, its name and media, and the reason. The prescription is
/// unchanged, exactly as `start_workout` step 9 snapshots a substituted item.
/// A choice naming no item of [plan] is ignored.
WorkoutPlan applyPreviewSubstitutions(
  WorkoutPlan plan,
  Map<String, ExerciseReleaseSummary> substitutions,
) {
  if (substitutions.isEmpty) return plan;
  return WorkoutPlan(
    workoutReleaseId: plan.workoutReleaseId,
    title: plan.title,
    exercises: plan.exercises
        .map((exercise) {
          final alternative = substitutions[exercise.workoutItemId];
          if (alternative == null) return exercise;
          return exercise.copyWith(
            exerciseReleaseId: alternative.id,
            substitutionReason: previewSubstitutionReason,
            exercise: alternative,
          );
        })
        .toList(growable: false),
  );
}

/// The `p_substitutions` payload of [plan]: every item whose effective
/// exercise release differs from the prescribed one. It is derived from the
/// stored plan, so a start replayed after a process death or an offline
/// start sends the same substitutions as the first attempt. An item whose
/// alternative summary is unknown cannot name its exercise and is left out;
/// the server's snapshot then wins ([WorkoutPlan.attachSnapshot]).
List<WorkoutSubstitution> substitutionsOf(WorkoutPlan plan) {
  return <WorkoutSubstitution>[
    for (final exercise in plan.exercises)
      if (exercise.exerciseReleaseId != exercise.prescribedExerciseReleaseId &&
          exercise.plannedExercise != null &&
          exercise.plannedExercise!.id == exercise.exerciseReleaseId)
        WorkoutSubstitution(
          workoutItemId: exercise.workoutItemId,
          exerciseId: exercise.plannedExercise!.exerciseId,
          reason: exercise.substitutionReason ?? previewSubstitutionReason,
        ),
  ];
}

/// Preview reorder (RP3, reference F9: d023's drag handles): the order the
/// user dragged the preview's items into, as workout item ids, keyed like
/// [previewSubstitutionsProvider]. Empty means the published order. Items
/// move only inside their own block, so a circuit's rounds and rests keep
/// their shape.
final previewOrderProvider = StateProvider.autoDispose
    .family<List<String>, String>((ref, workoutReleaseId) => const <String>[]);

/// [plan] played in [itemOrder]: the exercises are renumbered in that order
/// inside each block; blocks keep their published order, and an item
/// [itemOrder] does not name keeps its place after the named ones of its
/// block. The server is not told: `start_workout` snapshots the published
/// order and every set log names its own `workout_item_id`, so only the
/// device plays the new order (BEP1 records the history question).
WorkoutPlan applyPreviewOrder(WorkoutPlan plan, List<String> itemOrder) {
  if (itemOrder.isEmpty) return plan;
  final rank = <String, int>{
    for (final (index, id) in itemOrder.indexed) id: index,
  };
  final byBlock = <int, List<PlannedExercise>>{};
  for (final exercise in plan.exercises) {
    byBlock
        .putIfAbsent(exercise.block.sortOrder, () => <PlannedExercise>[])
        .add(exercise);
  }
  final ordered = <PlannedExercise>[];
  for (final blockOrder in byBlock.keys.toList()..sort()) {
    final items = byBlock[blockOrder]!;
    final sorted = <PlannedExercise>[...items]
      ..sort((a, b) {
        final ra = rank[a.workoutItemId] ?? itemOrder.length + a.sortOrder;
        final rb = rank[b.workoutItemId] ?? itemOrder.length + b.sortOrder;
        return ra.compareTo(rb);
      });
    ordered.addAll(sorted);
  }
  var sortOrder = 0;
  return WorkoutPlan(
    workoutReleaseId: plan.workoutReleaseId,
    title: plan.title,
    exercises: <PlannedExercise>[
      for (final exercise in ordered)
        PlannedExercise(
          sortOrder: ++sortOrder,
          workoutItemId: exercise.workoutItemId,
          exerciseReleaseId: exercise.exerciseReleaseId,
          prescribedExerciseReleaseId: exercise.prescribedExerciseReleaseId,
          prescription: exercise.prescription,
          sessionExerciseId: exercise.sessionExerciseId,
          substitutionReason: exercise.substitutionReason,
          exercise: exercise.plannedExercise,
          replacement: exercise.replacement,
        ),
    ],
  );
}
