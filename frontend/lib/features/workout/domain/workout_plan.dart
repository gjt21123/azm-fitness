import '../../../core/models/catalog.dart';
import '../../../core/models/custom_workout.dart';
import '../../../core/models/workout.dart';
import '../../../core/models/workout_release.dart';
import 'exercise_replacement.dart' show convertReplacedTarget;
import 'prescription_adjustment.dart';
import 'workout_edits.dart';

/// The plan key of a custom row (RFC-0008 §C.6): it has no workout item, so
/// it is keyed by its `sort_order`, unique per session and in payload order.
String customPlanItemId(int sortOrder) => 'custom:$sortOrder';

/// The plan's release key for a custom session, whose snapshot names no
/// workout release (rpc-workout-runtime 1.4.0).
const String customPlanReleaseId = 'custom';

/// The plan key of a snapshot row: its workout item, or [customPlanItemId].
String planItemIdOf(SessionExerciseSnapshot row) =>
    row.workoutItemId ?? customPlanItemId(row.sortOrder);

/// One exercise of a workout in flight: a `session_exercises` row once the
/// server has snapshotted the session, or the same row predicted from the
/// workout release while `start_workout` has not answered yet.
///
/// The two agree by construction: `start_workout` step 9 inserts one row per
/// workout item ordered by block then item and copies the block and the item
/// into the prescription snapshot, which is exactly what
/// [WorkoutPlan.fromRelease] does. When the snapshot arrives,
/// [WorkoutPlan.attachSnapshot] matches rows on `workout_item_id` and takes
/// the server's `session_exercise_id`, which every set log needs.
class PlannedExercise {
  const PlannedExercise({
    required this.sortOrder,
    required this.workoutItemId,
    required this.exerciseReleaseId,
    required this.prescribedExerciseReleaseId,
    required this.prescription,
    this.sessionExerciseId,
    this.substitutionReason,
    ExerciseReleaseSummary? exercise,
    this.replacement,
    this.targetOverride,
    this.timedSeconds,
  }) : plannedExercise = exercise;

  factory PlannedExercise.fromJson(Map<String, dynamic> json) {
    final exercise = json['exercise'];
    final replacement = json['replacement'];
    final target = json['target_override'];
    final timed = json['timed_seconds'];
    return PlannedExercise(
      sortOrder: json['sort_order'] as int,
      workoutItemId: json['workout_item_id'] as String,
      exerciseReleaseId: json['exercise_release_id'] as String,
      prescribedExerciseReleaseId:
          json['prescribed_exercise_release_id'] as String,
      prescription: PrescriptionSnapshot.fromJson(
        json['prescription'] as Map<String, dynamic>,
      ),
      sessionExerciseId: json['session_exercise_id'] as String?,
      substitutionReason: json['substitution_reason'] as String?,
      exercise: exercise == null
          ? null
          : ExerciseReleaseSummary.fromJson(exercise as Map<String, dynamic>),
      replacement: replacement is Map<String, dynamic>
          ? ExerciseReleaseSummary.fromJson(replacement)
          : null,
      targetOverride: target is num ? target : null,
      timedSeconds: timed is num ? timed.toInt() : null,
    );
  }

  /// Flattened block-then-item order, 1-based, as `session_exercises.sort_order`.
  final int sortOrder;
  final String workoutItemId;
  final String exerciseReleaseId;
  final String prescribedExerciseReleaseId;
  final PrescriptionSnapshot prescription;

  /// Null until the server snapshot is attached. Set logs are queued locally
  /// until then and resolved at flush time.
  final String? sessionExerciseId;
  final String? substitutionReason;

  /// The summary of [exerciseReleaseId] (the prescribed exercise or its SF2c
  /// substitute): what the server's snapshot names. Null when nothing has
  /// read it yet.
  final ExerciseReleaseSummary? plannedExercise;

  /// RX1: the exercise the user put in this item's place on this device
  /// (1.8.0 `p027`). The server is not told: its snapshot keeps
  /// [exerciseReleaseId], and the set logs carry what was done (reps,
  /// seconds, load) under this item's `session_exercise_id`.
  final ExerciseReleaseSummary? replacement;

  /// The exercise the user performs, for the name, media, load rule and
  /// voice: the [replacement] when there is one, else [plannedExercise].
  /// Null when nothing has read it yet; the UI then renders a localized
  /// fallback, never the id.
  ExerciseReleaseSummary? get exercise => replacement ?? plannedExercise;

  /// RP3b: the user's own target from the preview's "Edit" page (reps or
  /// seconds in the item's kind), kept on the device per enrolment; null
  /// plays the prescription's target.
  final num? targetOverride;

  /// RP3b: the seconds this `reps` item is played for in time mode; null
  /// plays it as reps.
  final int? timedSeconds;

  BlockSnapshot get block => prescription.block;

  /// The prescription as the server snapshotted it (or as predicted).
  ItemSnapshot get prescribedItem => prescription.item;

  /// The item as the player plays it: the prescription with the user's edit
  /// or time mode on top ([effectiveItem]). Everything the player shows,
  /// counts and logs reads this; the snapshot itself is never changed.
  ItemSnapshot get item =>
      effectiveItem(editedItem, timedSeconds: timedSeconds);

  /// The prescription with the user's edit (in the prescribed kind, as the
  /// "Edit" page sets it) and then, for a [replacement], the target in the
  /// replacement's unit (PF1-F03, REA4 C40 [convertReplacedTarget]): a
  /// counted slot given a held exercise is played for [secondsForReps] of
  /// its reps, and the other way round. Time mode is not applied.
  ItemSnapshot get editedItem {
    final edited = effectiveItem(prescription.item, target: targetOverride);
    final planned = plannedExercise;
    final replacing = replacement;
    if (planned == null || replacing == null) return edited;
    return convertReplacedTarget(
      edited,
      planned: planned,
      replacement: replacing,
    );
  }

  String? get displayName => exercise?.displayName;

  /// Whether the player should offer a load (kg/lb) input for this exercise
  /// (SF3-A3): the currently effective exercise's own rule, so a substituted
  /// item follows the substitute, not the one it replaced. Unknown (the
  /// summary has not loaded yet) defaults to showing it: a stepper shown with
  /// nothing to enter costs nothing, a load silently hidden does.
  bool get hasExternalLoad => exercise?.hasExternalLoad ?? true;

  PlannedExercise copyWith({
    String? sessionExerciseId,
    String? exerciseReleaseId,
    String? substitutionReason,
    ExerciseReleaseSummary? exercise,
    ExerciseReleaseSummary? replacement,
    bool clearReplacement = false,
    PrescriptionSnapshot? prescription,
    num? targetOverride,
    bool clearTargetOverride = false,
    int? timedSeconds,
    bool clearTimedSeconds = false,
  }) {
    return PlannedExercise(
      sortOrder: sortOrder,
      workoutItemId: workoutItemId,
      exerciseReleaseId: exerciseReleaseId ?? this.exerciseReleaseId,
      prescribedExerciseReleaseId: prescribedExerciseReleaseId,
      prescription: prescription ?? this.prescription,
      sessionExerciseId: sessionExerciseId ?? this.sessionExerciseId,
      substitutionReason: substitutionReason ?? this.substitutionReason,
      exercise: exercise ?? plannedExercise,
      replacement: clearReplacement ? null : (replacement ?? this.replacement),
      targetOverride: clearTargetOverride
          ? null
          : (targetOverride ?? this.targetOverride),
      timedSeconds: clearTimedSeconds
          ? null
          : (timedSeconds ?? this.timedSeconds),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'sort_order': sortOrder,
    'workout_item_id': workoutItemId,
    'exercise_release_id': exerciseReleaseId,
    'prescribed_exercise_release_id': prescribedExerciseReleaseId,
    'prescription': prescription.toJson(),
    'session_exercise_id': sessionExerciseId,
    'substitution_reason': substitutionReason,
    'exercise': plannedExercise?.toJson(),
    // RX1, additive: a document without it plays the planned exercise.
    'replacement': replacement?.toJson(),
    // RP3b, additive: a document without them plays the prescription.
    'target_override': targetOverride,
    'timed_seconds': timedSeconds,
  };
}

enum WorkoutStepKind { work, rest }

/// One position of the player. A work step is one set of one exercise in one
/// round; a rest step follows a work step and carries its length.
class WorkoutStep {
  const WorkoutStep({
    required this.kind,
    required this.exerciseIndex,
    required this.roundNumber,
    required this.setNumber,
    this.durationSeconds,
  });

  final WorkoutStepKind kind;

  /// Index into [WorkoutPlan.exercises]; for a rest step, the exercise just
  /// performed.
  final int exerciseIndex;

  /// `round_number` of the set log (1-50): the block round.
  final int roundNumber;

  /// `set_number` of the set log (1-99): the set within the item in this round.
  final int setNumber;

  /// The rest length, or the `duration` target of a timed work step. Null for
  /// a `reps` or `distance` work step, which the user finishes by logging it.
  final int? durationSeconds;

  bool get isWork => kind == WorkoutStepKind.work;
  bool get isRest => kind == WorkoutStepKind.rest;
  bool get isTimed => durationSeconds != null;
}

/// The whole workout as an ordered list of exercises and the step sequence
/// derived from their prescriptions.
class WorkoutPlan {
  WorkoutPlan({
    required this.workoutReleaseId,
    required List<PlannedExercise> exercises,
    this.title,
  }) : exercises = List<PlannedExercise>.unmodifiable(
         <PlannedExercise>[...exercises]
           ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
       ) {
    steps = List<WorkoutStep>.unmodifiable(buildSteps(this.exercises));
  }

  /// Predicts the server snapshot from the workout release, so a workout can
  /// start while offline and replay `start_workout` later with the same
  /// `client_session_id`.
  ///
  /// [level] is the enrolment's difficulty level as last read from the
  /// server (RFC-0004 §C.4): the prediction scales the targets with the rule
  /// step 9 uses, and the server's snapshot still wins when it answers.
  factory WorkoutPlan.fromRelease(
    WorkoutReleaseView release, {
    int level = 0,
    String? adjustmentId,
  }) {
    final exercises = <PlannedExercise>[];
    var sortOrder = 0;
    for (final block in release.orderedBlocks) {
      for (final item in block.orderedItems) {
        sortOrder++;
        exercises.add(
          PlannedExercise(
            sortOrder: sortOrder,
            workoutItemId: item.id,
            exerciseReleaseId: item.exerciseReleaseId,
            prescribedExerciseReleaseId: item.exerciseReleaseId,
            exercise: item.exercise,
            prescription: PrescriptionAdjustmentRule.adjustPrescription(
              PrescriptionSnapshot(
                // The offline prediction of step 9: version 3 since
                // rpc-workout-runtime 1.5.0 (CL1a-F04: `per_side` and
                // `target_rpe`). The server snapshot wins when it answers
                // (ADR-0004).
                snapshotVersion: 3,
                block: BlockSnapshot(
                  sortOrder: block.sortOrder,
                  kind: block.blockKind,
                  rounds: block.rounds,
                  restBetweenRoundsSeconds: block.restBetweenRoundsSeconds,
                ),
                item: ItemSnapshot(
                  sortOrder: item.sortOrder,
                  targetKind: item.targetKind,
                  targetMin: item.targetMin,
                  targetMax: item.targetMax,
                  sets: item.sets,
                  restSeconds: item.restSeconds,
                  tempo: item.tempo,
                  perSide: item.perSide,
                  targetRpe: item.targetRpe,
                ),
              ),
              level: level,
              adjustmentId: adjustmentId,
            ),
          ),
        );
      }
    }
    return WorkoutPlan(
      workoutReleaseId: release.id,
      title: release.translation?.title,
      exercises: exercises,
    );
  }

  /// CW1b-2 (RFC-0008 §C.6): the plan of a user-built custom workout, built
  /// with the rule of the server's custom snapshot
  /// ([customSnapshotPrescription], `custom-snapshot-vectors.v1.json`): one
  /// straight block, one set per item, the definition's rest on every row,
  /// rows keyed `custom:<sort_order>`. Each item plays the published
  /// release [library] (by exercise id) names, the release the device sends
  /// to `start_custom_workout`. Throws [StateError] when an item has no
  /// entry ([customUnavailableIndexes]): the preview disables Start then.
  factory WorkoutPlan.fromCustom(
    CustomWorkout definition, {
    required Map<String, CustomLibraryEntry> library,
  }) {
    final exercises = <PlannedExercise>[];
    for (final (index, item) in definition.items.indexed) {
      final entry = library[item.exerciseId];
      if (entry == null) {
        throw StateError('custom item $index is not in the library');
      }
      final sortOrder = index + 1;
      exercises.add(
        PlannedExercise(
          sortOrder: sortOrder,
          workoutItemId: customPlanItemId(sortOrder),
          exerciseReleaseId: entry.release.id,
          prescribedExerciseReleaseId: entry.release.id,
          exercise: entry.release,
          prescription: PrescriptionSnapshot.fromJson(
            customSnapshotPrescription(
              sortOrder: sortOrder,
              targetKind: item.targetKind,
              targetValue: item.targetValue,
              restSeconds: definition.restSeconds,
            ),
          ),
        ),
      );
    }
    return WorkoutPlan(
      workoutReleaseId: customPlanReleaseId,
      title: definition.name,
      exercises: exercises,
    );
  }

  /// Builds the plan from the server snapshot alone, keeping any exercise
  /// summaries already known by release id.
  factory WorkoutPlan.fromSnapshot(
    StartWorkoutResult result, {
    Map<String, ExerciseReleaseSummary> exercises =
        const <String, ExerciseReleaseSummary>{},
    String? title,
  }) {
    return WorkoutPlan(
      workoutReleaseId: result.workoutReleaseId ?? customPlanReleaseId,
      title: title,
      exercises: result.exercises
          .map(
            (row) => PlannedExercise(
              sortOrder: row.sortOrder,
              workoutItemId: planItemIdOf(row),
              exerciseReleaseId: row.exerciseReleaseId,
              prescribedExerciseReleaseId: row.prescribedExerciseReleaseId,
              prescription: row.prescription,
              sessionExerciseId: row.sessionExerciseId,
              substitutionReason: row.substitutionReason,
              exercise: exercises[row.exerciseReleaseId],
            ),
          )
          .toList(growable: false),
    );
  }

  factory WorkoutPlan.fromJson(Map<String, dynamic> json) {
    return WorkoutPlan(
      workoutReleaseId: json['workout_release_id'] as String,
      title: json['title'] as String?,
      exercises: (json['exercises'] as List<dynamic>)
          .map((row) => PlannedExercise.fromJson(row as Map<String, dynamic>))
          .toList(growable: false),
    );
  }

  final String workoutReleaseId;
  final String? title;
  final List<PlannedExercise> exercises;
  late final List<WorkoutStep> steps;

  int get workStepCount => steps.where((step) => step.isWork).length;

  /// `start_custom_workout`'s `p_items` for a [WorkoutPlan.fromCustom] plan:
  /// each row's release and its prescribed target, in play order. The user's
  /// time mode is a play choice and is never sent (RFC-0008 §C.6).
  List<CustomWorkoutStartItem> get customStartItems => <CustomWorkoutStartItem>[
    for (final exercise in exercises)
      CustomWorkoutStartItem(
        exerciseReleaseId: exercise.prescribedExerciseReleaseId,
        targetKind: exercise.prescribedItem.targetKind,
        targetValue: exercise.prescribedItem.targetMin?.round() ?? 0,
      ),
  ];

  /// The difficulty level of the snapshot (RFC-0004 §D.3 "Adjusted: …"):
  /// every row carries the same `adjustment.level`, and none means 0.
  int get adjustmentLevel {
    for (final exercise in exercises) {
      final adjustment = exercise.prescription.adjustment;
      if (adjustment != null) return adjustment.level;
    }
    return 0;
  }

  /// The exercise visit holding step [index], as step indexes `[start, end)`:
  /// the contiguous steps of one exercise in one round, its rests included
  /// (a rest carries the exercise it follows). In a straight block that is
  /// every set of the item; in a circuit it is the item's sets in this round,
  /// because the circuit comes back to the item next round. A visit always
  /// opens on a set, so `steps[end]`, when it exists, is the first set of the
  /// next exercise ("Skip exercise", SR4).
  ({int start, int end}) exerciseVisit(int index) {
    final anchor = steps[index];
    bool sameVisit(WorkoutStep step) =>
        step.exerciseIndex == anchor.exerciseIndex &&
        step.roundNumber == anchor.roundNumber;
    var start = index;
    while (start > 0 && sameVisit(steps[start - 1])) {
      start--;
    }
    var end = index + 1;
    while (end < steps.length && sameVisit(steps[end])) {
      end++;
    }
    return (start: start, end: end);
  }

  /// D-055 C26 (REA4): where the quit overlay's "Restart" goes back to
  /// from step [index]: the first set of the exercise on screen, in this
  /// round. On a rest the screen shows the exercise that comes next, so it
  /// is that exercise's first set; after the last step it is 0.
  int restartStepFor(int index) {
    if (steps.isEmpty) return 0;
    final clamped = index.clamp(0, steps.length - 1);
    final work = steps[clamped].isWork
        ? clamped
        : nextWorkStepIndex(clamped) ?? exerciseVisit(clamped).start;
    return exerciseVisit(work).start;
  }

  /// Whether the rest at step [index] is a rest **between two different
  /// exercises** (RP3): the step after it is a set of another exercise, and
  /// not the next round of the same circuit. The workout settings' "Training
  /// rest" (d079, BR-02) sets the length of these rests; a rest between two
  /// sets of one exercise and a rest between circuit rounds keep the
  /// programme's own length.
  bool isTransitionRest(int index) {
    if (index < 0 || index + 1 >= steps.length) return false;
    final rest = steps[index];
    final next = steps[index + 1];
    if (!rest.isRest || !next.isWork) return false;
    if (next.exerciseIndex == rest.exerciseIndex) return false;
    final sameBlock =
        exercises[next.exerciseIndex].block.sortOrder ==
        exercises[rest.exerciseIndex].block.sortOrder;
    return !(sameBlock && next.roundNumber != rest.roundNumber);
  }

  /// How many exercise visits ([exerciseVisit]) the workout walks: the
  /// reference's "n/N" counts one per exercise played (d035 "NEXT 4/16").
  int get visitCount => visitOrdinal(steps.length - 1);

  /// The 1-based visit the step at [index] belongs to; a rest belongs to the
  /// visit it ends. 0 for an empty plan.
  int visitOrdinal(int index) {
    var ordinal = 0;
    WorkoutStep? previousWork;
    for (var i = 0; i <= index && i < steps.length; i++) {
      final step = steps[i];
      if (!step.isWork) continue;
      if (previousWork == null ||
          previousWork.exerciseIndex != step.exerciseIndex ||
          previousWork.roundNumber != step.roundNumber) {
        ordinal++;
      }
      previousWork = step;
    }
    return ordinal;
  }

  /// The index of the first work step after [index], or null.
  int? nextWorkStepIndex(int index) {
    for (var i = index + 1; i < steps.length; i++) {
      if (steps[i].isWork) return i;
    }
    return null;
  }

  /// Whether every exercise has its server `session_exercise_id`.
  bool get hasSnapshot =>
      exercises.isNotEmpty &&
      exercises.every((exercise) => exercise.sessionExerciseId != null);

  String? sessionExerciseIdFor(String workoutItemId) {
    for (final exercise in exercises) {
      if (exercise.workoutItemId == workoutItemId) {
        return exercise.sessionExerciseId;
      }
    }
    return null;
  }

  /// Takes the server's ids and effective exercises. Rows are matched on
  /// `workout_item_id`, which is unique per session (a custom row, which has
  /// none, on its `sort_order`, [planItemIdOf]). When the server returns
  /// a row this plan did not predict, the server wins and the plan is rebuilt
  /// from the snapshot, keeping the exercise summaries already loaded.
  WorkoutPlan attachSnapshot(StartWorkoutResult result) {
    final byItem = <String, SessionExerciseSnapshot>{
      for (final row in result.exercises) planItemIdOf(row): row,
    };
    final predicted = exercises.map((e) => e.workoutItemId).toSet();
    if (byItem.length != exercises.length ||
        !predicted.containsAll(byItem.keys)) {
      // The user's edits and time mode (RP3b) and replacements (RX1)
      // follow the item ids that survive; the server's rows are the plan.
      return WorkoutPlan.fromSnapshot(
            result,
            title: title,
            exercises: <String, ExerciseReleaseSummary>{
              for (final exercise in exercises)
                if (exercise.plannedExercise != null)
                  exercise.exerciseReleaseId: exercise.plannedExercise!,
            },
          )
          .withReplacements(replacements)
          .withEdits(targets: targetEdits, timeMode: isTimeMode);
    }
    return WorkoutPlan(
      workoutReleaseId: result.workoutReleaseId ?? workoutReleaseId,
      title: title,
      exercises: exercises
          .map((exercise) {
            final row = byItem[exercise.workoutItemId]!;
            // The server's prescription wins (RFC-0004 §C.4): it carries the
            // targets at the level effective when the session started.
            // Sets, rest and rounds never change with the level, so the step
            // sequence keeps its shape; logged sets keep their values.
            return exercise.copyWith(
              sessionExerciseId: row.sessionExerciseId,
              exerciseReleaseId: row.exerciseReleaseId,
              substitutionReason: row.substitutionReason,
              prescription: row.prescription,
            );
          })
          .toList(growable: false),
    );
  }

  /// Replaces the exercise summaries (names, media) by release id; an
  /// exercise absent from [byReleaseId] keeps the summary it has.
  WorkoutPlan withExercises(
    Map<String, ExerciseReleaseSummary> byReleaseId, {
    String? title,
  }) {
    return WorkoutPlan(
      workoutReleaseId: workoutReleaseId,
      title: title ?? this.title,
      exercises: exercises
          .map(
            (exercise) => exercise.copyWith(
              exercise: byReleaseId[exercise.exerciseReleaseId],
              replacement: exercise.replacement == null
                  ? null
                  : byReleaseId[exercise.replacement!.id],
            ),
          )
          .toList(growable: false),
    );
  }

  /// RX1: the plan with [byItem]'s exercises (by workout item id) in the
  /// place of the planned ones; an item absent from it plays its planned
  /// exercise. The prescription, the step count and the server's ids are
  /// unchanged, so the stored step index and every logged set stay valid.
  /// PF1-F03: a replaced item plays its target in the replacement's unit
  /// ([PlannedExercise.editedItem]); only a work step's timer changes.
  WorkoutPlan withReplacements(Map<String, ExerciseReleaseSummary> byItem) {
    return WorkoutPlan(
      workoutReleaseId: workoutReleaseId,
      title: title,
      exercises: exercises
          .map((exercise) {
            final replacement = byItem[exercise.workoutItemId];
            return exercise.copyWith(
              replacement: replacement,
              clearReplacement: replacement == null,
            );
          })
          .toList(growable: false),
    );
  }

  /// The replacements this plan carries, by workout item id (RX1).
  Map<String, ExerciseReleaseSummary> get replacements =>
      <String, ExerciseReleaseSummary>{
        for (final exercise in exercises)
          exercise.workoutItemId: ?exercise.replacement,
      };

  /// RP3b: the plan with the user's targets from the "Edit" page
  /// ([targets], by workout item id; an item absent from it plays its
  /// prescription) and, when [timeMode] is on, every item that supports both
  /// modes ([timeModeSecondsFor]) played as a timed set. Only the targets
  /// change: the steps keep their number and order, so the stored step
  /// index and every logged set stay valid.
  WorkoutPlan withEdits({
    Map<String, num> targets = const <String, num>{},
    bool timeMode = false,
  }) {
    return WorkoutPlan(
      workoutReleaseId: workoutReleaseId,
      title: title,
      exercises: exercises
          .map((exercise) {
            final target = targets[exercise.workoutItemId];
            final edited = exercise
                .copyWith(
                  targetOverride: target,
                  clearTargetOverride: target == null,
                )
                .editedItem;
            final timed = timeMode
                ? timeModeSecondsFor(
                    edited,
                    hasExternalLoad: exercise.hasExternalLoad,
                  )
                : null;
            return exercise.copyWith(
              targetOverride: target,
              clearTargetOverride: target == null,
              timedSeconds: timed,
              clearTimedSeconds: timed == null,
            );
          })
          .toList(growable: false),
    );
  }

  /// The targets of the "Edit" page this plan carries, by workout item id.
  Map<String, num> get targetEdits => <String, num>{
    for (final exercise in exercises)
      exercise.workoutItemId: ?exercise.targetOverride,
  };

  /// Whether this plan plays some item in time mode.
  bool get isTimeMode =>
      exercises.any((exercise) => exercise.timedSeconds != null);

  /// Whether any item of this plan can switch between reps and time.
  bool get supportsTimeMode => exercises.any(
    (exercise) =>
        timeModeSecondsFor(
          exercise.editedItem,
          hasExternalLoad: exercise.hasExternalLoad,
        ) !=
        null,
  );

  /// The sequence the player walks.
  ///
  /// Exercises are grouped by block; a block with `rounds > 1` (a circuit)
  /// repeats its items once per round. Each set is one work step; a rest step
  /// follows it when the item's `rest_seconds` is positive, except after the
  /// last set of a round, where the block's `rest_between_rounds_seconds`
  /// applies instead when there is a next round. No rest trails the final set.
  static List<WorkoutStep> buildSteps(List<PlannedExercise> exercises) {
    final steps = <WorkoutStep>[];
    final blocks = <int, List<int>>{};
    for (var index = 0; index < exercises.length; index++) {
      blocks
          .putIfAbsent(exercises[index].block.sortOrder, () => <int>[])
          .add(index);
    }
    final blockOrders = blocks.keys.toList()..sort();
    for (final blockOrder in blockOrders) {
      final indexes = blocks[blockOrder]!;
      final block = exercises[indexes.first].block;
      final rounds = block.rounds < 1 ? 1 : block.rounds;
      for (var round = 1; round <= rounds; round++) {
        for (var position = 0; position < indexes.length; position++) {
          final exerciseIndex = indexes[position];
          final item = exercises[exerciseIndex].item;
          final sets = item.sets < 1 ? 1 : item.sets;
          for (var set = 1; set <= sets; set++) {
            steps.add(
              WorkoutStep(
                kind: WorkoutStepKind.work,
                exerciseIndex: exerciseIndex,
                roundNumber: round,
                setNumber: set,
                durationSeconds: item.targetKind == TargetKind.duration
                    ? item.targetMin?.round()
                    : null,
              ),
            );
            final lastSetOfRound =
                set == sets && position == indexes.length - 1;
            final rest = lastSetOfRound && round < rounds
                ? (block.restBetweenRoundsSeconds > 0
                      ? block.restBetweenRoundsSeconds
                      : item.restSeconds)
                : item.restSeconds;
            if (rest > 0) {
              steps.add(
                WorkoutStep(
                  kind: WorkoutStepKind.rest,
                  exerciseIndex: exerciseIndex,
                  roundNumber: round,
                  setNumber: set,
                  durationSeconds: rest,
                ),
              );
            }
          }
        }
      }
    }
    while (steps.isNotEmpty && steps.last.isRest) {
      steps.removeLast();
    }
    return steps;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'workout_release_id': workoutReleaseId,
    'title': title,
    'exercises': exercises.map((exercise) => exercise.toJson()).toList(),
  };
}
