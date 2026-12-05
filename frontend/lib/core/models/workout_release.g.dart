// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'workout_release.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

WorkoutReleaseTranslation _$WorkoutReleaseTranslationFromJson(
  Map<String, dynamic> json,
) => WorkoutReleaseTranslation(
  title: json['title'] as String,
  notes: json['notes'] as String?,
);

Map<String, dynamic> _$WorkoutReleaseTranslationToJson(
  WorkoutReleaseTranslation instance,
) => <String, dynamic>{'title': instance.title, 'notes': instance.notes};

WorkoutItemView _$WorkoutItemViewFromJson(Map<String, dynamic> json) =>
    WorkoutItemView(
      id: json['id'] as String,
      sortOrder: (json['sort_order'] as num).toInt(),
      exerciseReleaseId: json['exercise_release_id'] as String,
      targetKind: $enumDecode(
        _$TargetKindEnumMap,
        json['target_kind'],
        unknownValue: TargetKind.unknown,
      ),
      sets: (json['sets'] as num).toInt(),
      restSeconds: (json['rest_seconds'] as num).toInt(),
      targetMin: json['target_min'] as num?,
      targetMax: json['target_max'] as num?,
      tempo: json['tempo'] as String?,
      exercise: json['exercise'] == null
          ? null
          : ExerciseReleaseSummary.fromJson(
              json['exercise'] as Map<String, dynamic>,
            ),
      perSide: json['per_side'] as bool? ?? false,
      targetRpe: (json['target_rpe'] as num?)?.toInt(),
    );

Map<String, dynamic> _$WorkoutItemViewToJson(WorkoutItemView instance) =>
    <String, dynamic>{
      'id': instance.id,
      'sort_order': instance.sortOrder,
      'exercise_release_id': instance.exerciseReleaseId,
      'target_kind': _$TargetKindEnumMap[instance.targetKind]!,
      'target_min': instance.targetMin,
      'target_max': instance.targetMax,
      'sets': instance.sets,
      'rest_seconds': instance.restSeconds,
      'tempo': instance.tempo,
      'per_side': ?perSideToJson(instance.perSide),
      'target_rpe': ?instance.targetRpe,
      'exercise': ?instance.exercise?.toJson(),
    };

const _$TargetKindEnumMap = {
  TargetKind.reps: 'reps',
  TargetKind.duration: 'duration',
  TargetKind.distance: 'distance',
  TargetKind.unknown: 'unknown',
};

WorkoutBlockView _$WorkoutBlockViewFromJson(Map<String, dynamic> json) =>
    WorkoutBlockView(
      id: json['id'] as String,
      sortOrder: (json['sort_order'] as num).toInt(),
      blockKind:
          $enumDecodeNullable(
            _$BlockKindEnumMap,
            json['block_kind'],
            unknownValue: BlockKind.unknown,
          ) ??
          BlockKind.unknown,
      rounds: (json['rounds'] as num).toInt(),
      restBetweenRoundsSeconds: (json['rest_between_rounds_seconds'] as num)
          .toInt(),
      items:
          (json['items'] as List<dynamic>?)
              ?.map((e) => WorkoutItemView.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const <WorkoutItemView>[],
    );

Map<String, dynamic> _$WorkoutBlockViewToJson(WorkoutBlockView instance) =>
    <String, dynamic>{
      'id': instance.id,
      'sort_order': instance.sortOrder,
      'block_kind': _$BlockKindEnumMap[instance.blockKind]!,
      'rounds': instance.rounds,
      'rest_between_rounds_seconds': instance.restBetweenRoundsSeconds,
      'items': instance.items.map((e) => e.toJson()).toList(),
    };

const _$BlockKindEnumMap = {
  BlockKind.warmup: 'warmup',
  BlockKind.straight: 'straight',
  BlockKind.circuit: 'circuit',
  BlockKind.cooldown: 'cooldown',
  BlockKind.unknown: 'unknown',
};

WorkoutReleaseView _$WorkoutReleaseViewFromJson(Map<String, dynamic> json) =>
    WorkoutReleaseView(
      id: json['id'] as String,
      releaseNumber: (json['release_number'] as num).toInt(),
      estimatedDurationSeconds: (json['estimated_duration_seconds'] as num?)
          ?.toInt(),
      translations:
          (json['translations'] as List<dynamic>?)
              ?.map(
                (e) => WorkoutReleaseTranslation.fromJson(
                  e as Map<String, dynamic>,
                ),
              )
              .toList() ??
          const <WorkoutReleaseTranslation>[],
      blocks:
          (json['blocks'] as List<dynamic>?)
              ?.map((e) => WorkoutBlockView.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const <WorkoutBlockView>[],
    );

Map<String, dynamic> _$WorkoutReleaseViewToJson(WorkoutReleaseView instance) =>
    <String, dynamic>{
      'id': instance.id,
      'release_number': instance.releaseNumber,
      'estimated_duration_seconds': instance.estimatedDurationSeconds,
      'translations': instance.translations.map((e) => e.toJson()).toList(),
      'blocks': instance.blocks.map((e) => e.toJson()).toList(),
    };
