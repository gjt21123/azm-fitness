// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'catalog.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

MediaAsset _$MediaAssetFromJson(Map<String, dynamic> json) => MediaAsset(
  storageProvider: $enumDecode(
    _$MediaStorageProviderEnumMap,
    json['storage_provider'],
    unknownValue: MediaStorageProvider.unknown,
  ),
  mediaKind: $enumDecode(
    _$MediaKindEnumMap,
    json['media_kind'],
    unknownValue: MediaKind.unknown,
  ),
  objectPath: json['object_path'] as String?,
  placeholderKey: json['placeholder_key'] as String?,
  mimeType: json['mime_type'] as String?,
);

Map<String, dynamic> _$MediaAssetToJson(
  MediaAsset instance,
) => <String, dynamic>{
  'storage_provider': _$MediaStorageProviderEnumMap[instance.storageProvider]!,
  'object_path': instance.objectPath,
  'placeholder_key': instance.placeholderKey,
  'media_kind': _$MediaKindEnumMap[instance.mediaKind]!,
  'mime_type': instance.mimeType,
};

const _$MediaStorageProviderEnumMap = {
  MediaStorageProvider.supabaseStorage: 'supabase_storage',
  MediaStorageProvider.bundledPlaceholder: 'bundled_placeholder',
  MediaStorageProvider.unknown: 'unknown',
};

const _$MediaKindEnumMap = {
  MediaKind.image: 'image',
  MediaKind.video: 'video',
  MediaKind.unknown: 'unknown',
};

ExerciseMedia _$ExerciseMediaFromJson(Map<String, dynamic> json) =>
    ExerciseMedia(
      mediaRole: $enumDecode(
        _$MediaRoleEnumMap,
        json['media_role'],
        unknownValue: MediaRole.unknown,
      ),
      asset: MediaAsset.fromJson(json['asset'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$ExerciseMediaToJson(ExerciseMedia instance) =>
    <String, dynamic>{
      'media_role': _$MediaRoleEnumMap[instance.mediaRole]!,
      'asset': instance.asset.toJson(),
    };

const _$MediaRoleEnumMap = {
  MediaRole.primaryImage: 'primary_image',
  MediaRole.primaryVideo: 'primary_video',
  MediaRole.thumbnail: 'thumbnail',
  MediaRole.poster: 'poster',
  MediaRole.unknown: 'unknown',
};

CodeRef _$CodeRefFromJson(Map<String, dynamic> json) =>
    CodeRef(code: json['code'] as String);

Map<String, dynamic> _$CodeRefToJson(CodeRef instance) => <String, dynamic>{
  'code': instance.code,
};

ExerciseMuscle _$ExerciseMuscleFromJson(Map<String, dynamic> json) =>
    ExerciseMuscle(
      role: $enumDecode(
        _$MuscleRoleEnumMap,
        json['role'],
        unknownValue: MuscleRole.unknown,
      ),
      muscleGroup: CodeRef.fromJson(
        json['muscle_group'] as Map<String, dynamic>,
      ),
    );

Map<String, dynamic> _$ExerciseMuscleToJson(ExerciseMuscle instance) =>
    <String, dynamic>{
      'role': _$MuscleRoleEnumMap[instance.role]!,
      'muscle_group': instance.muscleGroup.toJson(),
    };

const _$MuscleRoleEnumMap = {
  MuscleRole.primary: 'primary',
  MuscleRole.secondary: 'secondary',
  MuscleRole.unknown: 'unknown',
};

ExerciseEquipment _$ExerciseEquipmentFromJson(Map<String, dynamic> json) =>
    ExerciseEquipment(
      requirement: $enumDecode(
        _$EquipmentRequirementEnumMap,
        json['requirement'],
        unknownValue: EquipmentRequirement.unknown,
      ),
      equipment: CodeRef.fromJson(json['equipment'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$ExerciseEquipmentToJson(ExerciseEquipment instance) =>
    <String, dynamic>{
      'requirement': _$EquipmentRequirementEnumMap[instance.requirement]!,
      'equipment': instance.equipment.toJson(),
    };

const _$EquipmentRequirementEnumMap = {
  EquipmentRequirement.required: 'required',
  EquipmentRequirement.optional: 'optional',
  EquipmentRequirement.unknown: 'unknown',
};

SlugRef _$SlugRefFromJson(Map<String, dynamic> json) => SlugRef(
  slug: json['slug'] as String,
  mediaKey: json['media_key'] as String?,
);

Map<String, dynamic> _$SlugRefToJson(SlugRef instance) => <String, dynamic>{
  'slug': instance.slug,
  'media_key': ?instance.mediaKey,
};

ExerciseAlternative _$ExerciseAlternativeFromJson(Map<String, dynamic> json) =>
    ExerciseAlternative(
      sortOrder: (json['sort_order'] as num).toInt(),
      alternativeExerciseId: json['alternative_exercise_id'] as String,
      alternative: json['alternative'] == null
          ? null
          : AlternativeExercise.fromJson(
              json['alternative'] as Map<String, dynamic>,
            ),
    );

Map<String, dynamic> _$ExerciseAlternativeToJson(
  ExerciseAlternative instance,
) => <String, dynamic>{
  'sort_order': instance.sortOrder,
  'alternative_exercise_id': instance.alternativeExerciseId,
  'alternative': ?instance.alternative?.toJson(),
};

AlternativeExercise _$AlternativeExerciseFromJson(Map<String, dynamic> json) =>
    AlternativeExercise(
      slug: json['slug'] as String,
      releases:
          (json['releases'] as List<dynamic>?)
              ?.map(
                (e) =>
                    ExerciseReleaseSummary.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const <ExerciseReleaseSummary>[],
    );

Map<String, dynamic> _$AlternativeExerciseToJson(
  AlternativeExercise instance,
) => <String, dynamic>{
  'slug': instance.slug,
  'releases': instance.releases.map((e) => e.toJson()).toList(),
};

ExerciseTranslation _$ExerciseTranslationFromJson(Map<String, dynamic> json) =>
    ExerciseTranslation(
      name: json['name'] as String,
      summary: json['summary'] as String?,
      instructionSteps: (json['instruction_steps'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
      coachingCues: (json['coaching_cues'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
      searchText: json['search_text'] as String?,
    );

Map<String, dynamic> _$ExerciseTranslationToJson(
  ExerciseTranslation instance,
) => <String, dynamic>{
  'name': instance.name,
  'summary': instance.summary,
  'instruction_steps': ?instance.instructionSteps,
  'coaching_cues': ?instance.coachingCues,
  'search_text': ?instance.searchText,
};

ExerciseReleaseSummary _$ExerciseReleaseSummaryFromJson(
  Map<String, dynamic> json,
) => ExerciseReleaseSummary(
  id: json['id'] as String,
  exerciseId: json['exercise_id'] as String,
  releaseNumber: (json['release_number'] as num).toInt(),
  difficulty: $enumDecode(
    _$ExerciseDifficultyEnumMap,
    json['difficulty'],
    unknownValue: ExerciseDifficulty.unknown,
  ),
  exercise: SlugRef.fromJson(json['exercise'] as Map<String, dynamic>),
  translations:
      (json['translations'] as List<dynamic>?)
          ?.map((e) => ExerciseTranslation.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <ExerciseTranslation>[],
  muscles:
      (json['muscles'] as List<dynamic>?)
          ?.map((e) => ExerciseMuscle.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <ExerciseMuscle>[],
  equipment:
      (json['equipment'] as List<dynamic>?)
          ?.map((e) => ExerciseEquipment.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <ExerciseEquipment>[],
  media:
      (json['media'] as List<dynamic>?)
          ?.map((e) => ExerciseMedia.fromJson(e as Map<String, dynamic>))
          .toList() ??
      const <ExerciseMedia>[],
  alternatives: (json['alternatives'] as List<dynamic>?)
      ?.map((e) => ExerciseAlternative.fromJson(e as Map<String, dynamic>))
      .toList(),
  perSide: json['per_side'] as bool?,
  hold: json['hold'] as bool? ?? false,
);

Map<String, dynamic> _$ExerciseReleaseSummaryToJson(
  ExerciseReleaseSummary instance,
) => <String, dynamic>{
  'id': instance.id,
  'exercise_id': instance.exerciseId,
  'release_number': instance.releaseNumber,
  'difficulty': _$ExerciseDifficultyEnumMap[instance.difficulty]!,
  'exercise': instance.exercise.toJson(),
  'translations': instance.translations.map((e) => e.toJson()).toList(),
  'muscles': instance.muscles.map((e) => e.toJson()).toList(),
  'equipment': instance.equipment.map((e) => e.toJson()).toList(),
  'media': instance.media.map((e) => e.toJson()).toList(),
  'alternatives': ?instance.alternatives?.map((e) => e.toJson()).toList(),
  'per_side': ?instance.perSide,
  'hold': instance.hold,
};

const _$ExerciseDifficultyEnumMap = {
  ExerciseDifficulty.beginner: 'beginner',
  ExerciseDifficulty.intermediate: 'intermediate',
  ExerciseDifficulty.advanced: 'advanced',
  ExerciseDifficulty.unknown: 'unknown',
};

ExerciseMediaSlot _$ExerciseMediaSlotFromJson(Map<String, dynamic> json) =>
    ExerciseMediaSlot(
      modelVariant: $enumDecode(
        _$ModelVariantEnumMap,
        json['model_variant'],
        unknownValue: ModelVariant.unknown,
      ),
      mediaRole: $enumDecode(
        _$MediaRoleEnumMap,
        json['media_role'],
        unknownValue: MediaRole.unknown,
      ),
      asset: MediaAsset.fromJson(json['asset'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$ExerciseMediaSlotToJson(ExerciseMediaSlot instance) =>
    <String, dynamic>{
      'model_variant': _$ModelVariantEnumMap[instance.modelVariant]!,
      'media_role': _$MediaRoleEnumMap[instance.mediaRole]!,
      'asset': instance.asset.toJson(),
    };

const _$ModelVariantEnumMap = {
  ModelVariant.neutral: 'neutral',
  ModelVariant.male: 'male',
  ModelVariant.female: 'female',
  ModelVariant.unknown: 'unknown',
};
