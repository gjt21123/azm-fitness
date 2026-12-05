import '../../../core/backend/azm_backend.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/models/custom_workout.dart';
import '../../../core/models/workout.dart' show TargetKind;

/// One row of the builder (RFC-0008 §D.6). [key] is stable across reorders
/// and removals so the list, the undo and the TalkBack actions follow the
/// row and not its position.
class CustomDraftItem {
  const CustomDraftItem({
    required this.key,
    required this.exerciseId,
    required this.targetKind,
    required this.targetValue,
    this.unavailable = false,
  });

  final int key;
  final String exerciseId;
  final TargetKind targetKind;
  final int targetValue;

  /// "No longer available" (§D.7): not in the library, or refused by the
  /// server with `CUSTOM_EXERCISE_UNAVAILABLE`. It must be removed to save.
  final bool unavailable;

  CustomDraftItem copyWith({
    TargetKind? targetKind,
    int? targetValue,
    bool? unavailable,
  }) => CustomDraftItem(
    key: key,
    exerciseId: exerciseId,
    targetKind: targetKind ?? this.targetKind,
    targetValue: targetValue ?? this.targetValue,
    unavailable: unavailable ?? this.unavailable,
  );
}

/// What the builder edits: a new definition (`baseRevision` null) or a loaded
/// one at its revision. [id] is generated once per new definition and kept
/// across retries, which makes every retry of an applied save a replay.
class CustomWorkoutDraft {
  const CustomWorkoutDraft({
    required this.id,
    required this.baseRevision,
    required this.name,
    required this.restSeconds,
    required this.items,
  });

  factory CustomWorkoutDraft.create({
    required String id,
    required String name,
  }) => CustomWorkoutDraft(
    id: id,
    baseRevision: null,
    name: name,
    restSeconds: CustomWorkoutLimits.defaultRestSeconds,
    items: const <CustomDraftItem>[],
  );

  /// [listed] is the library's exercise ids: an item outside it is marked
  /// unavailable at once, as the server would refuse it.
  factory CustomWorkoutDraft.fromWorkout(
    CustomWorkout workout, {
    required Set<String>? listed,
  }) => CustomWorkoutDraft(
    id: workout.id,
    baseRevision: workout.revision,
    name: workout.name,
    restSeconds: workout.restSeconds,
    items: <CustomDraftItem>[
      for (final (index, item) in workout.items.indexed)
        CustomDraftItem(
          key: index,
          exerciseId: item.exerciseId,
          targetKind: item.targetKind,
          targetValue: item.targetValue,
          unavailable: listed != null && !listed.contains(item.exerciseId),
        ),
    ],
  );

  final String id;
  final int? baseRevision;
  final String name;
  final int restSeconds;
  final List<CustomDraftItem> items;

  bool get isNew => baseRevision == null;

  bool get hasUnavailable => items.any((item) => item.unavailable);

  /// The next free row key.
  int get nextKey =>
      items.fold<int>(0, (max, item) => item.key >= max ? item.key + 1 : max);

  int get estimatedSeconds => estimateCustomWorkoutSeconds(
    items.map((item) => (item.targetKind, item.targetValue)),
    restSeconds,
  );

  /// Save is possible: a valid name, 1–30 items, none unavailable.
  bool get canSave =>
      CustomWorkoutLimits.normalizedName(name) != null &&
      items.isNotEmpty &&
      items.length <= CustomWorkoutLimits.maxItems &&
      !hasUnavailable;

  CustomWorkoutDraft copyWith({
    String? id,
    int? baseRevision,
    bool clearBaseRevision = false,
    String? name,
    int? restSeconds,
    List<CustomDraftItem>? items,
  }) => CustomWorkoutDraft(
    id: id ?? this.id,
    baseRevision: clearBaseRevision
        ? null
        : (baseRevision ?? this.baseRevision),
    name: name ?? this.name,
    restSeconds: restSeconds ?? this.restSeconds,
    items: items ?? this.items,
  );

  /// Whether [other] would save the same definition (the discard check).
  bool sameContentAs(CustomWorkoutDraft other) {
    if (name.trim() != other.name.trim() ||
        restSeconds != other.restSeconds ||
        items.length != other.items.length) {
      return false;
    }
    for (var index = 0; index < items.length; index++) {
      final a = items[index];
      final b = other.items[index];
      if (a.exerciseId != b.exerciseId ||
          a.targetKind != b.targetKind ||
          a.targetValue != b.targetValue) {
        return false;
      }
    }
    return true;
  }

  List<CustomWorkoutItem> toItems() => <CustomWorkoutItem>[
    for (final (index, item) in items.indexed)
      CustomWorkoutItem(
        sortOrder: index + 1,
        exerciseId: item.exerciseId,
        targetKind: item.targetKind,
        targetValue: item.targetValue,
      ),
  ];
}

/// The answer of one save (§D.7), each mapped from the server's code.
sealed class CustomSaveOutcome {
  const CustomSaveOutcome();
}

class CustomSaveSucceeded extends CustomSaveOutcome {
  const CustomSaveSucceeded(this.workout);

  final CustomWorkout workout;
}

/// `CUSTOM_WORKOUT_CONFLICT`: offer "Load latest" or "Keep mine" (re-send on
/// [currentRevision]).
class CustomSaveConflict extends CustomSaveOutcome {
  const CustomSaveConflict(this.currentRevision);

  final int currentRevision;
}

/// `CUSTOM_WORKOUT_NOT_FOUND`: offer "Save as new" (a new id, base null).
class CustomSaveDeletedElsewhere extends CustomSaveOutcome {
  const CustomSaveDeletedElsewhere();
}

/// `CUSTOM_EXERCISE_UNAVAILABLE`: mark the row at [index].
class CustomSaveUnavailable extends CustomSaveOutcome {
  const CustomSaveUnavailable(this.index);

  final int? index;
}

/// `CUSTOM_WORKOUT_LIMIT_REACHED`.
class CustomSaveLimitReached extends CustomSaveOutcome {
  const CustomSaveLimitReached();
}

/// Anything else, a network failure included: stay in the builder; the same
/// id and base make the retry safe.
class CustomSaveFailed extends CustomSaveOutcome {
  const CustomSaveFailed(this.failure);

  final AzmFailure failure;
}

/// Sends [draft] once. Never retries on its own (rpc-custom-workout 1.0.0,
/// "Client rules").
Future<CustomSaveOutcome> saveCustomDraft(
  AzmBackend backend,
  CustomWorkoutDraft draft,
) async {
  try {
    final saved = await backend.saveCustomWorkout(
      customWorkoutId: draft.id,
      baseRevision: draft.baseRevision,
      name: CustomWorkoutLimits.normalizedName(draft.name) ?? draft.name,
      restSeconds: draft.restSeconds,
      items: draft.toItems(),
    );
    return CustomSaveSucceeded(saved);
  } on AzmFailure catch (failure) {
    switch (failure.code) {
      case AzmErrorCode.customWorkoutConflict:
        final current = failure.details['current_revision'];
        if (current is num) return CustomSaveConflict(current.toInt());
        return CustomSaveFailed(failure);
      case AzmErrorCode.customWorkoutNotFound:
        return const CustomSaveDeletedElsewhere();
      case AzmErrorCode.customExerciseUnavailable:
        final index = failure.details['index'];
        return CustomSaveUnavailable(index is num ? index.toInt() : null);
      case AzmErrorCode.customWorkoutLimitReached:
        return const CustomSaveLimitReached();
      default:
        return CustomSaveFailed(failure);
    }
  }
}

/// §D.3 with REA4 C42: the default name is numbered with the lowest free
/// number, «تمرين مخصص N» / "Custom workout N" (the reference's own rule;
/// RFC-0008 wrote «تمريني N»).
String defaultCustomWorkoutName(
  Iterable<String> existing,
  String Function(int number) template,
) {
  final taken = <String>{for (final name in existing) customNameKey(name)};
  var number = 1;
  while (taken.contains(customNameKey(template(number)))) {
    number++;
  }
  return template(number);
}

/// How two names are compared for C42's duplicate rule: trimmed, inner
/// spaces collapsed, case-insensitive (Arabic has no case).
String customNameKey(String name) =>
    name.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// REA4 C42: whether [name] is already the name of another of [workouts]
/// (the definition [ownId] itself excluded). The reference refuses such a
/// name; AZM's server allows it, so the client refuses it with a message
/// and keeps the server's limits (1–50 characters, 30 items, 50 workouts).
bool customNameTaken(
  String name,
  Iterable<CustomWorkout> workouts, {
  String? ownId,
}) {
  final key = customNameKey(name);
  return workouts.any(
    (workout) => workout.id != ownId && customNameKey(workout.name) == key,
  );
}

/// §B.5's soft hints, never blocking.
class CustomBuilderHints {
  const CustomBuilderHints({required this.addWarmup, required this.long});

  /// The first item is not a warm-up while the library has warm-ups.
  final bool addWarmup;

  /// The estimate is over 45 minutes.
  final bool long;

  static const int longWorkoutSeconds = 45 * 60;

  static CustomBuilderHints of(
    CustomWorkoutDraft draft,
    List<CustomLibraryEntry> library,
  ) {
    final hasWarmups = library.any(
      (entry) => entry.kind == CustomLibraryKind.warmup,
    );
    var firstIsWarmup = false;
    if (draft.items.isNotEmpty) {
      final first = draft.items.first.exerciseId;
      firstIsWarmup = library.any(
        (entry) =>
            entry.exerciseId == first && entry.kind == CustomLibraryKind.warmup,
      );
    }
    return CustomBuilderHints(
      addWarmup: hasWarmups && draft.items.isNotEmpty && !firstIsWarmup,
      long: draft.estimatedSeconds > longWorkoutSeconds,
    );
  }
}
