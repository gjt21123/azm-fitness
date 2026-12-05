// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'profile.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

Profile _$ProfileFromJson(Map<String, dynamic> json) => Profile(
  userId: json['user_id'] as String,
  locale: json['locale'] as String,
  timezone: json['timezone'] as String,
  unitSystem: $enumDecode(_$UnitSystemEnumMap, json['unit_system']),
  displayName: json['display_name'] as String?,
  fitnessLevel: $enumDecodeNullable(
    _$FitnessLevelEnumMap,
    json['fitness_level'],
  ),
  trainingDaysPerWeek: (json['training_days_per_week'] as num?)?.toInt(),
  preferredSessionDurationSeconds:
      (json['preferred_session_duration_seconds'] as num?)?.toInt(),
  onboardingCompletedAt: json['onboarding_completed_at'] == null
      ? null
      : DateTime.parse(json['onboarding_completed_at'] as String),
  createdAt: json['created_at'] == null
      ? null
      : DateTime.parse(json['created_at'] as String),
  updatedAt: json['updated_at'] == null
      ? null
      : DateTime.parse(json['updated_at'] as String),
  weekStartsOn: (json['week_starts_on'] as num?)?.toInt(),
);

Map<String, dynamic> _$ProfileToJson(Profile instance) => <String, dynamic>{
  'user_id': instance.userId,
  'display_name': instance.displayName,
  'locale': instance.locale,
  'timezone': instance.timezone,
  'unit_system': _$UnitSystemEnumMap[instance.unitSystem]!,
  'fitness_level': _$FitnessLevelEnumMap[instance.fitnessLevel],
  'training_days_per_week': instance.trainingDaysPerWeek,
  'preferred_session_duration_seconds':
      instance.preferredSessionDurationSeconds,
  'onboarding_completed_at': instance.onboardingCompletedAt?.toIso8601String(),
  'created_at': instance.createdAt?.toIso8601String(),
  'updated_at': instance.updatedAt?.toIso8601String(),
  'week_starts_on': ?instance.weekStartsOn,
};

const _$UnitSystemEnumMap = {
  UnitSystem.metric: 'metric',
  UnitSystem.imperial: 'imperial',
};

const _$FitnessLevelEnumMap = {
  FitnessLevel.beginner: 'beginner',
  FitnessLevel.intermediate: 'intermediate',
  FitnessLevel.advanced: 'advanced',
};
