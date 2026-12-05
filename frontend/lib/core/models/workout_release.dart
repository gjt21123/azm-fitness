/// A published `workout_releases` row with its blocks and items, as the
/// workout preview and the offline player read it
/// (`data-access.v1.md` 1.0.3, "Readable resources": `workout_releases` by
/// `id` from a program day, embedding `workout_release_translations` and
/// `workout_blocks(..., workout_items(..., exercise_releases(...)))`).
///
/// The contract lists the resource and its embeds but publishes no query
/// example or fixture for it, so the exact select lives in
/// `SupabaseBackend` and the fixture in `ContractFixtures` is frontend-owned.
/// Both are recorded as an S15 verification item in the S13 handoff.
library;

import 'package:json_annotation/json_annotation.dart';

import 'catalog.dart';
import 'workout.dart';

part 'workout_release.g.dart';

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class WorkoutReleaseTranslation {
  const WorkoutReleaseTranslation({required this.title, this.notes});

  factory WorkoutReleaseTranslation.fromJson(Map<String, dynamic> json) =>
      _$WorkoutReleaseTranslationFromJson(json);

  final String title;
  final String? notes;

  Map<String, dynamic> toJson() => _$WorkoutReleaseTranslationToJson(this);
}

/// One `workout_items` row with the exercise release it prescribes.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class WorkoutItemView {
  const WorkoutItemView({
    required this.id,
    required this.sortOrder,
    required this.exerciseReleaseId,
    required this.targetKind,
    required this.sets,
    required this.restSeconds,
    this.targetMin,
    this.targetMax,
    this.tempo,
    this.exercise,
    this.perSide = false,
    this.targetRpe,
  });

  factory WorkoutItemView.fromJson(Map<String, dynamic> json) =>
      _$WorkoutItemViewFromJson(json);

  final String id;
  final int sortOrder;
  final String exerciseReleaseId;
  @JsonKey(unknownEnumValue: TargetKind.unknown)
  final TargetKind targetKind;
  final num? targetMin;
  final num? targetMax;
  final int sets;
  final int restSeconds;
  final String? tempo;

  /// `workout_items.per_side` (data-access 1.7.0): authoritative for the
  /// prescription; false when the read did not select it.
  ///
  /// Written only when true, so a version 1 or 2 row round-trips unchanged.
  @JsonKey(defaultValue: false, includeIfNull: false, toJson: perSideToJson)
  final bool perSide;

  /// `workout_items.target_rpe`, the effort ceiling 1–10; null = none.
  @JsonKey(includeIfNull: false)
  final int? targetRpe;

  /// The embedded `exercise_releases` row (name, media, difficulty). Null when
  /// the read did not embed it.
  @JsonKey(includeIfNull: false)
  final ExerciseReleaseSummary? exercise;

  Map<String, dynamic> toJson() => _$WorkoutItemViewToJson(this);
}

/// One `workout_blocks` row with its items in `sort_order`.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class WorkoutBlockView {
  const WorkoutBlockView({
    required this.id,
    required this.sortOrder,
    required this.blockKind,
    required this.rounds,
    required this.restBetweenRoundsSeconds,
    this.items = const <WorkoutItemView>[],
  });

  factory WorkoutBlockView.fromJson(Map<String, dynamic> json) =>
      _$WorkoutBlockViewFromJson(json);

  final String id;
  final int sortOrder;
  @JsonKey(unknownEnumValue: BlockKind.unknown, defaultValue: BlockKind.unknown)
  final BlockKind blockKind;
  final int rounds;
  final int restBetweenRoundsSeconds;
  final List<WorkoutItemView> items;

  /// Items in `sort_order`, whatever order the embed arrived in. The pair
  /// `(workout_block_id, sort_order)` is unique, so this is a total order.
  List<WorkoutItemView> get orderedItems =>
      <WorkoutItemView>[...items]
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  Map<String, dynamic> toJson() => _$WorkoutBlockViewToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class WorkoutReleaseView {
  const WorkoutReleaseView({
    required this.id,
    required this.releaseNumber,
    this.estimatedDurationSeconds,
    this.translations = const <WorkoutReleaseTranslation>[],
    this.blocks = const <WorkoutBlockView>[],
  });

  factory WorkoutReleaseView.fromJson(Map<String, dynamic> json) =>
      _$WorkoutReleaseViewFromJson(json);

  final String id;
  final int releaseNumber;
  final int? estimatedDurationSeconds;
  final List<WorkoutReleaseTranslation> translations;
  final List<WorkoutBlockView> blocks;

  /// Blocks in `sort_order`; `(workout_release_id, sort_order)` is unique.
  List<WorkoutBlockView> get orderedBlocks =>
      <WorkoutBlockView>[...blocks]
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  /// Publication requires both locales, so the requested translation is
  /// always present for a published release; null only on a shape the server
  /// should never produce.
  WorkoutReleaseTranslation? get translation =>
      translations.isEmpty ? null : translations.first;

  /// D-060 Q7: match catalog and enrollment cards. Unknown kinds count,
  /// preserving the fallback for future or older cached block kinds.
  int get mainPartItemCount => blocks
      .where(
        (block) =>
            block.blockKind != BlockKind.warmup &&
            block.blockKind != BlockKind.cooldown,
      )
      .fold<int>(0, (sum, block) => sum + block.items.length);

  int get itemCount =>
      blocks.fold<int>(0, (sum, block) => sum + block.items.length);

  Map<String, dynamic> toJson() => _$WorkoutReleaseViewToJson(this);
}
