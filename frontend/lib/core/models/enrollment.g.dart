// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'enrollment.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ProgramTranslation _$ProgramTranslationFromJson(Map<String, dynamic> json) =>
    ProgramTranslation(
      title: json['title'] as String,
      description: json['description'] as String?,
    );

Map<String, dynamic> _$ProgramTranslationToJson(ProgramTranslation instance) =>
    <String, dynamic>{
      'title': instance.title,
      'description': instance.description,
    };

ProgramDayView _$ProgramDayViewFromJson(Map<String, dynamic> json) =>
    ProgramDayView(
      id: json['id'] as String,
      weekNumber: (json['week_number'] as num).toInt(),
      dayNumber: (json['day_number'] as num).toInt(),
      workoutReleaseId: json['workout_release_id'] as String,
      workout: ProgramDayWorkout.maybeFromJson(json['workout']),
    );

Map<String, dynamic> _$ProgramDayViewToJson(ProgramDayView instance) =>
    <String, dynamic>{
      'id': instance.id,
      'week_number': instance.weekNumber,
      'day_number': instance.dayNumber,
      'workout_release_id': instance.workoutReleaseId,
      'workout': ?instance.workout?.toJson(),
    };

ProgramReleaseView _$ProgramReleaseViewFromJson(Map<String, dynamic> json) =>
    ProgramReleaseView(
      id: json['id'] as String,
      durationWeeks: (json['duration_weeks'] as num).toInt(),
      sessionsPerWeek: (json['sessions_per_week'] as num).toInt(),
      difficulty: json['difficulty'] as String,
      status:
          $enumDecodeNullable(
            _$ReleaseStatusEnumMap,
            json['status'],
            unknownValue: ReleaseStatus.unknown,
          ) ??
          ReleaseStatus.published,
      translations:
          (json['translations'] as List<dynamic>?)
              ?.map(
                (e) => ProgramTranslation.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const <ProgramTranslation>[],
      days:
          (json['days'] as List<dynamic>?)
              ?.map((e) => ProgramDayView.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const <ProgramDayView>[],
    );

Map<String, dynamic> _$ProgramReleaseViewToJson(ProgramReleaseView instance) =>
    <String, dynamic>{
      'id': instance.id,
      'status': _$ReleaseStatusEnumMap[instance.status]!,
      'duration_weeks': instance.durationWeeks,
      'sessions_per_week': instance.sessionsPerWeek,
      'difficulty': instance.difficulty,
      'translations': instance.translations.map((e) => e.toJson()).toList(),
      'days': instance.days.map((e) => e.toJson()).toList(),
    };

const _$ReleaseStatusEnumMap = {
  ReleaseStatus.published: 'published',
  ReleaseStatus.retired: 'retired',
  ReleaseStatus.unknown: 'unknown',
};

ProgramEnrollmentView _$ProgramEnrollmentViewFromJson(
  Map<String, dynamic> json,
) => ProgramEnrollmentView(
  id: json['id'] as String,
  status: $enumDecode(_$EnrollmentStatusEnumMap, json['status']),
  startedOn: json['started_on'] as String,
  release: ProgramReleaseView.fromJson(json['release'] as Map<String, dynamic>),
);

Map<String, dynamic> _$ProgramEnrollmentViewToJson(
  ProgramEnrollmentView instance,
) => <String, dynamic>{
  'id': instance.id,
  'status': _$EnrollmentStatusEnumMap[instance.status]!,
  'started_on': instance.startedOn,
  'release': instance.release.toJson(),
};

const _$EnrollmentStatusEnumMap = {
  EnrollmentStatus.active: 'active',
  EnrollmentStatus.completed: 'completed',
  EnrollmentStatus.abandoned: 'abandoned',
};

EnrollInProgramResult _$EnrollInProgramResultFromJson(
  Map<String, dynamic> json,
) => EnrollInProgramResult(
  enrollmentId: json['enrollment_id'] as String,
  clientEnrollmentId: json['client_enrollment_id'] as String,
  programReleaseId: json['program_release_id'] as String,
  status: $enumDecode(_$EnrollmentStatusEnumMap, json['status']),
  startedOn: json['started_on'] as String,
  created: json['created'] as bool,
);

Map<String, dynamic> _$EnrollInProgramResultToJson(
  EnrollInProgramResult instance,
) => <String, dynamic>{
  'enrollment_id': instance.enrollmentId,
  'client_enrollment_id': instance.clientEnrollmentId,
  'program_release_id': instance.programReleaseId,
  'status': _$EnrollmentStatusEnumMap[instance.status]!,
  'started_on': instance.startedOn,
  'created': instance.created,
};

LeaveProgramResult _$LeaveProgramResultFromJson(Map<String, dynamic> json) =>
    LeaveProgramResult(
      enrollmentId: json['enrollment_id'] as String,
      status: $enumDecode(_$EnrollmentStatusEnumMap, json['status']),
      alreadyAbandoned: json['already_abandoned'] as bool,
      abandonedAt: json['abandoned_at'] == null
          ? null
          : DateTime.parse(json['abandoned_at'] as String),
    );

Map<String, dynamic> _$LeaveProgramResultToJson(LeaveProgramResult instance) =>
    <String, dynamic>{
      'enrollment_id': instance.enrollmentId,
      'status': _$EnrollmentStatusEnumMap[instance.status]!,
      'abandoned_at': instance.abandonedAt?.toIso8601String(),
      'already_abandoned': instance.alreadyAbandoned,
    };
