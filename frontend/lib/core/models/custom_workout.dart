/// User-built custom workouts (RFC-0008, D-052): the library allow-list, the
/// owner's definitions and the payloads of `save_custom_workout` and
/// `start_custom_workout` (data-access 1.6.0 "Custom workouts (CW1a,
/// RFC-0008)", rpc-custom-workout 1.0.0, rpc-workout-runtime 1.4.0).
///
/// Hand-written decoders, like `free_workout.dart`: the library row flattens
/// two nested embeds and derives its area from the raw muscle rows.
library;

import 'catalog.dart';
import 'workout.dart' show TargetKind;

/// `public.custom_library_kind`. A value added after this build shipped
/// decodes as [unknown] and is offered as no type chip.
enum CustomLibraryKind {
  training('training'),
  warmup('warmup'),
  stretch('stretch'),
  unknown(null);

  const CustomLibraryKind(this.wireValue);

  final String? wireValue;

  static CustomLibraryKind fromWire(Object? value) => CustomLibraryKind.values
      .firstWhere((kind) => kind.wireValue == value, orElse: () => unknown);

  /// The three type chips in the reference's order (`p078`: warm-up,
  /// stretch, training).
  static const List<CustomLibraryKind> selectable = <CustomLibraryKind>[
    warmup,
    stretch,
    training,
  ];
}

/// The reference's seven area tiles (`p078`). Since data-access 1.8.0 the
/// library stores its area (`library_area`, `public.exercise_area`, RFC-0009
/// M3); the 1.6.0 derivation from the first primary muscle stays only as the
/// fallback for a row without one. `full_body` and any unknown value have no
/// tile and list under "All" only.
enum CustomArea {
  abs('abs'),
  chest('chest'),
  back('back'),
  arm('arm'),
  legs('leg'),
  glutes('glute'),
  shoulder('shoulder');

  const CustomArea(this.wireValue);

  /// The `exercise_area` value.
  final String wireValue;

  /// The tile of a stored `library_area`; null for `full_body`, an unknown
  /// value or none.
  static CustomArea? fromWire(Object? value) =>
      CustomArea.values.where((area) => area.wireValue == value).firstOrNull;

  /// The data-access 1.6.0 table, including RFC-0001's proposed codes so a
  /// later content release needs no client change.
  static CustomArea? ofMuscle(String code) => switch (code) {
    'core' || 'obliques' => CustomArea.abs,
    'chest' => CustomArea.chest,
    'biceps' || 'triceps' => CustomArea.arm,
    'back' || 'lats' || 'upper_back' || 'lower_back' => CustomArea.back,
    'shoulders' => CustomArea.shoulder,
    'quadriceps' ||
    'hamstrings' ||
    'calves' ||
    'adductors' ||
    'hip_flexors' => CustomArea.legs,
    'glutes' || 'glute_medius' => CustomArea.glutes,
    _ => null,
  };
}

/// The server's limits (rpc-custom-workout 1.0.0; RFC-0008 Q-6), checked on
/// the device so a save is never sent to be refused.
class CustomWorkoutLimits {
  const CustomWorkoutLimits._();

  static const int maxWorkouts = 50;
  static const int maxItems = 30;
  static const int maxNameLength = 50;
  static const int minReps = 1;
  static const int maxReps = 100;
  static const int minSeconds = 5;
  static const int maxSeconds = 600;
  static const int minRestSeconds = 0;
  static const int maxRestSeconds = 180;
  static const int restStepSeconds = 5;
  static const int defaultRestSeconds = 20;

  /// Whether [value] is a target the server accepts for [kind].
  static bool targetInRange(TargetKind kind, int value) => switch (kind) {
    TargetKind.reps => value >= minReps && value <= maxReps,
    TargetKind.duration => value >= minSeconds && value <= maxSeconds,
    TargetKind.distance || TargetKind.unknown => false,
  };

  /// The name the server stores: trimmed, 1–50 characters, no control
  /// characters. Null when [raw] breaks that rule.
  static String? normalizedName(String raw) {
    final name = raw.trim();
    if (name.isEmpty || name.runes.length > maxNameLength) return null;
    if (name.runes.any((rune) => rune < 0x20 || rune == 0x7F)) return null;
    return name;
  }
}

/// `target_kind` on the wire. Only reps and seconds are custom targets.
TargetKind customTargetKindFromWire(Object? value) => switch (value) {
  'reps' => TargetKind.reps,
  'duration' => TargetKind.duration,
  'distance' => TargetKind.distance,
  _ => TargetKind.unknown,
};

String customTargetKindToWire(TargetKind kind) => switch (kind) {
  TargetKind.reps => 'reps',
  TargetKind.duration => 'duration',
  TargetKind.distance => 'distance',
  TargetKind.unknown => throw ArgumentError.value(kind, 'kind'),
};

/// One `custom_library_entries` row with its exercise's published release
/// flattened in.
class CustomLibraryEntry {
  const CustomLibraryEntry({
    required this.exerciseId,
    required this.kind,
    required this.defaultTargetKind,
    required this.defaultTarget,
    required this.release,
    this.recommendedRank,
    this.area,
    this.defaultReps,
    this.defaultSeconds,
  });

  /// Decodes one row of the library read. Returns null when the exercise has
  /// no published release in the embed (nothing to add or run).
  ///
  /// The contract's release embed carries no `exercise_id` or `exercise`
  /// (the parent row has both), so they are filled in from the parent before
  /// the release decodes as the catalog row (CW1b-C01). The area is the
  /// stored `library_area` (data-access 1.8.0); a row without one (`null` or
  /// not selected) falls back to the 1.6.0 rule, the first primary muscle by
  /// `muscle_group.sort_order`.
  static CustomLibraryEntry? fromJson(Map<String, dynamic> json) {
    final exerciseId = json['exercise_id'] as String;
    final exercise = json['exercise'] as Map<String, dynamic>?;
    final releases = (exercise?['releases'] as List<dynamic>?) ?? const [];
    if (exercise == null || releases.isEmpty) return null;
    final raw = <String, dynamic>{
      'exercise_id': exerciseId,
      'release_number': 1,
      ...releases.first as Map<String, dynamic>,
      'exercise': <String, dynamic>{
        'slug': exercise['slug'],
        if (exercise['media_key'] != null) 'media_key': exercise['media_key'],
      },
    };
    final storedArea = json['library_area'];
    return CustomLibraryEntry(
      exerciseId: exerciseId,
      kind: CustomLibraryKind.fromWire(json['library_kind']),
      defaultTargetKind: customTargetKindFromWire(json['default_target_kind']),
      defaultTarget: (json['default_target'] as num).toInt(),
      recommendedRank: (json['recommended_rank'] as num?)?.toInt(),
      release: ExerciseReleaseSummary.fromJson(raw),
      area: storedArea == null
          ? _areaOf(raw['muscles'] as List<dynamic>?)
          : CustomArea.fromWire(storedArea),
      defaultReps: (json['default_reps'] as num?)?.toInt(),
      defaultSeconds: (json['default_duration_seconds'] as num?)?.toInt(),
    );
  }

  /// The device cache's shape ([toCache]); the area is stored because the
  /// decoded release no longer carries the muscles' `sort_order`.
  factory CustomLibraryEntry.fromCache(Map<String, dynamic> json) {
    final area = json['area'] as String?;
    return CustomLibraryEntry(
      exerciseId: json['exercise_id'] as String,
      kind: CustomLibraryKind.fromWire(json['library_kind']),
      defaultTargetKind: customTargetKindFromWire(json['default_target_kind']),
      defaultTarget: (json['default_target'] as num).toInt(),
      recommendedRank: (json['recommended_rank'] as num?)?.toInt(),
      release: ExerciseReleaseSummary.fromJson(
        json['release'] as Map<String, dynamic>,
      ),
      area: area == null
          ? null
          : CustomArea.values.where((value) => value.name == area).firstOrNull,
      defaultReps: (json['default_reps'] as num?)?.toInt(),
      defaultSeconds: (json['default_duration_seconds'] as num?)?.toInt(),
    );
  }

  final String exerciseId;
  final CustomLibraryKind kind;
  final TargetKind defaultTargetKind;
  final int defaultTarget;

  /// Orders the «مستحسن» section; null = only under «الكل».
  final int? recommendedRank;

  /// The exercise's published release: its id is what the device sends as
  /// `exercise_release_id` when it starts a run.
  final ExerciseReleaseSummary release;

  /// Null for full body or an unmapped code: no tile, "All" only.
  final CustomArea? area;

  /// `default_reps` and `default_duration_seconds` (data-access 1.8.0): the
  /// authored value of each mode of the reps/time switch (`p140`). Null =
  /// not authored; [defaultFor] then derives it as before.
  final int? defaultReps;
  final int? defaultSeconds;

  String get slug => release.exercise.slug;

  /// No `required` equipment (a mat is optional), RFC-0008 §B.4.
  bool get isEquipmentFree => !release.equipment.any(
    (item) => item.requirement == EquipmentRequirement.required,
  );

  /// The starting value for [kind]: the default when it is the default's
  /// kind, else the authored default of that mode, else the bottom of a
  /// sensible range (10 reps, 20 s).
  int defaultFor(TargetKind kind) {
    if (kind == defaultTargetKind) return defaultTarget;
    return switch (kind) {
      TargetKind.duration => defaultSeconds ?? 20,
      _ => defaultReps ?? 10,
    };
  }

  /// The target is done on each side (`per_side`, data-access 1.7.0).
  bool get isPerSide => release.perSide ?? false;

  /// The text the search matches: the server's normalised `search_text`
  /// (name, summary and aliases) when the read carried it, else the name.
  String get searchText {
    final stored = release.translation?.searchText;
    return stored == null || stored.isEmpty
        ? normalizeCatalogSearch(release.displayName)
        : stored;
  }

  Map<String, dynamic> toCache() => <String, dynamic>{
    'exercise_id': exerciseId,
    'library_kind': kind.wireValue,
    'default_target_kind': customTargetKindToWire(defaultTargetKind),
    'default_target': defaultTarget,
    'recommended_rank': recommendedRank,
    'area': area?.name,
    'default_reps': defaultReps,
    'default_duration_seconds': defaultSeconds,
    'release': release.toJson(),
  };

  static CustomArea? _areaOf(List<dynamic>? muscles) {
    final primary = <(int, String)>[
      for (final row
          in (muscles ?? const <dynamic>[]).cast<Map<String, dynamic>>())
        if (row['role'] == 'primary')
          (
            ((row['muscle_group'] as Map<String, dynamic>)['sort_order']
                        as num?)
                    ?.toInt() ??
                1 << 30,
            (row['muscle_group'] as Map<String, dynamic>)['code'] as String,
          ),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return primary.isEmpty ? null : CustomArea.ofMuscle(primary.first.$2);
  }
}

/// One item of a definition: a **stable** exercise id with a reps or seconds
/// target, 1-based `sort_order` in play order.
class CustomWorkoutItem {
  const CustomWorkoutItem({
    required this.sortOrder,
    required this.exerciseId,
    required this.targetKind,
    required this.targetValue,
  });

  factory CustomWorkoutItem.fromJson(Map<String, dynamic> json) =>
      CustomWorkoutItem(
        sortOrder: (json['sort_order'] as num).toInt(),
        exerciseId: json['exercise_id'] as String,
        targetKind: customTargetKindFromWire(json['target_kind']),
        targetValue: (json['target_value'] as num).toInt(),
      );

  final int sortOrder;
  final String exerciseId;
  final TargetKind targetKind;
  final int targetValue;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'sort_order': sortOrder,
    'exercise_id': exerciseId,
    'target_kind': customTargetKindToWire(targetKind),
    'target_value': targetValue,
  };

  /// One element of `save_custom_workout`'s `p_items`.
  Map<String, dynamic> toSaveJson() => <String, dynamic>{
    'exercise_id': exerciseId,
    'target_kind': customTargetKindToWire(targetKind),
    'target_value': targetValue,
  };
}

/// One of the caller's definitions, from the owner read or the save
/// response.
class CustomWorkout {
  const CustomWorkout({
    required this.id,
    required this.name,
    required this.restSeconds,
    required this.revision,
    required this.updatedAt,
    required this.items,
    this.replayed = false,
  });

  /// A row of `GET custom_workouts` (key `id`) or the save response (key
  /// `custom_workout_id`, with `replayed`).
  factory CustomWorkout.fromJson(Map<String, dynamic> json) => CustomWorkout(
    id: (json['id'] ?? json['custom_workout_id']) as String,
    name: json['name'] as String,
    restSeconds: (json['rest_seconds'] as num).toInt(),
    revision: (json['revision'] as num).toInt(),
    updatedAt: DateTime.parse(json['updated_at'] as String),
    items: <CustomWorkoutItem>[
      for (final item
          in ((json['items'] as List<dynamic>?) ?? const <dynamic>[])
              .cast<Map<String, dynamic>>())
        CustomWorkoutItem.fromJson(item),
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)),
    replayed: json['replayed'] as bool? ?? false,
  );

  final String id;

  /// User content: rendered as plain text only (rpc-custom-workout 1.0.0).
  final String name;
  final int restSeconds;
  final int revision;
  final DateTime updatedAt;
  final List<CustomWorkoutItem> items;

  /// The save answered an already-applied write (step 4).
  final bool replayed;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'rest_seconds': restSeconds,
    'revision': revision,
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'items': <Map<String, dynamic>>[for (final item in items) item.toJson()],
  };
}

/// One element of `start_custom_workout`'s `p_items`: the published release
/// the device resolved and played, with its target.
class CustomWorkoutStartItem {
  const CustomWorkoutStartItem({
    required this.exerciseReleaseId,
    required this.targetKind,
    required this.targetValue,
  });

  factory CustomWorkoutStartItem.fromJson(Map<String, dynamic> json) =>
      CustomWorkoutStartItem(
        exerciseReleaseId: json['exercise_release_id'] as String,
        targetKind: customTargetKindFromWire(json['target_kind']),
        targetValue: (json['target_value'] as num).toInt(),
      );

  final String exerciseReleaseId;
  final TargetKind targetKind;
  final int targetValue;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'exercise_release_id': exerciseReleaseId,
    'target_kind': customTargetKindToWire(targetKind),
    'target_value': targetValue,
  };
}

/// The builder's length estimate (RFC-0008 §D.6, the content README
/// recipe): 3 s per rep or the seconds, the rest between exercises, and
/// 10 s per exercise change.
int estimateCustomWorkoutSeconds(
  Iterable<(TargetKind, int)> targets,
  int restSeconds,
) {
  var total = 0;
  var count = 0;
  for (final (kind, value) in targets) {
    total += kind == TargetKind.reps ? value * 3 : value;
    count++;
  }
  if (count > 1) total += (restSeconds + 10) * (count - 1);
  return total;
}

/// The custom prescription snapshot of one row (rpc-workout-runtime 1.4.0,
/// "The custom snapshot"; `contracts/backend/custom-snapshot-vectors.v1.json`):
/// the version 1 shape with `origin: "custom"`, one straight block, one set,
/// the target as `target_min`, the start's rest on every row.
Map<String, dynamic> customSnapshotPrescription({
  required int sortOrder,
  required TargetKind targetKind,
  required int targetValue,
  required int restSeconds,
}) => <String, dynamic>{
  'snapshot_version': 1,
  'origin': 'custom',
  'block': <String, dynamic>{
    'sort_order': 1,
    'kind': 'straight',
    'rounds': 1,
    'rest_between_rounds_seconds': 0,
  },
  'item': <String, dynamic>{
    'sort_order': sortOrder,
    'target_kind': customTargetKindToWire(targetKind),
    'target_min': targetValue,
    'target_max': null,
    'sets': 1,
    'rest_seconds': restSeconds,
    'tempo': null,
  },
};
