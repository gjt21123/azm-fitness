import 'package:json_annotation/json_annotation.dart';

import 'free_workout.dart' show mainPartItemCount;

part 'enrollment.g.dart';

enum EnrollmentStatus {
  @JsonValue('active')
  active,
  @JsonValue('completed')
  completed,
  @JsonValue('abandoned')
  abandoned,
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class ProgramTranslation {
  const ProgramTranslation({required this.title, this.description});

  factory ProgramTranslation.fromJson(Map<String, dynamic> json) =>
      _$ProgramTranslationFromJson(json);

  final String title;
  final String? description;

  Map<String, dynamic> toJson() => _$ProgramTranslationToJson(this);
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class ProgramDayView {
  const ProgramDayView({
    required this.id,
    required this.weekNumber,
    required this.dayNumber,
    required this.workoutReleaseId,
    this.workout,
  });

  factory ProgramDayView.fromJson(Map<String, dynamic> json) =>
      _$ProgramDayViewFromJson(json);

  final String id;
  final int weekNumber;
  final int dayNumber;
  final String workoutReleaseId;

  /// The day's workout summary (SF2b, DEF-13; `data-access.v1.md` 1.2.2):
  /// present on the catalog and schedule reads, null on the history read,
  /// which does not embed it.
  @JsonKey(fromJson: ProgramDayWorkout.maybeFromJson, includeIfNull: false)
  final ProgramDayWorkout? workout;

  Map<String, dynamic> toJson() => _$ProgramDayViewToJson(this);

  ProgramDayView copyWith({ProgramDayWorkout? workout}) => ProgramDayView(
    id: id,
    weekNumber: weekNumber,
    dayNumber: dayNumber,
    workoutReleaseId: workoutReleaseId,
    workout: workout ?? this.workout,
  );
}

/// The `workout:workout_releases!program_days_workout_release_id_fkey(...)`
/// embed of a programme day: the title in the requested locale, the
/// estimated duration and the number of exercises (workout items of the
/// main part, D-060 Q7), read as
/// `blocks:workout_blocks(block_kind,items:workout_items(count))` and summed
/// by `mainPartItemCount`.
///
/// Hand-written like `free_workout.dart`: the count arrives one level per
/// block, and [toJson] writes the same wire shape back so a cached view
/// round-trips.
class ProgramDayWorkout {
  const ProgramDayWorkout({
    this.title,
    this.estimatedDurationSeconds,
    this.exerciseCount,
  });

  static ProgramDayWorkout? maybeFromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final translations =
        (json['translations'] as List<dynamic>?) ?? const <dynamic>[];
    // D-060 Q7: the main part only (`mainPartItemCount`).
    final count = mainPartItemCount(json['blocks'] as List<dynamic>?);
    return ProgramDayWorkout(
      title: translations.isEmpty
          ? null
          : (translations.first as Map<String, dynamic>)['title'] as String?,
      estimatedDurationSeconds: (json['estimated_duration_seconds'] as num?)
          ?.toInt(),
      exerciseCount: count,
    );
  }

  /// Null when the locale has no translation (never for published content).
  final String? title;
  final int? estimatedDurationSeconds;
  final int? exerciseCount;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'estimated_duration_seconds': estimatedDurationSeconds,
    'translations': <Map<String, dynamic>>[
      if (title != null) <String, dynamic>{'title': title},
    ],
    if (exerciseCount != null)
      'blocks': <Map<String, dynamic>>[
        <String, dynamic>{
          // The count is already the main part's (D-060 Q7).
          'block_kind': 'straight',
          'items': <Map<String, dynamic>>[
            <String, dynamic>{'count': exerciseCount},
          ],
        },
      ],
  };
}

/// `*_releases.status` as a client reads it (`data-access.v1.md`,
/// "Client-visible enum values"). A client never sees `draft`; `retired` is
/// only ever reached through an enrollment that pinned the release before it
/// was superseded (S14-D06). An unrecognised value is data, not a crash.
enum ReleaseStatus {
  @JsonValue('published')
  published,
  @JsonValue('retired')
  retired,
  unknown,
}

@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class ProgramReleaseView {
  const ProgramReleaseView({
    required this.id,
    required this.durationWeeks,
    required this.sessionsPerWeek,
    required this.difficulty,
    this.status = ReleaseStatus.published,
    this.translations = const <ProgramTranslation>[],
    this.days = const <ProgramDayView>[],
  });

  factory ProgramReleaseView.fromJson(Map<String, dynamic> json) =>
      _$ProgramReleaseViewFromJson(json);

  final String id;

  /// Defaults to `published` when the row omits it (the contract's schedule
  /// fixture predates the column in the select); the live reads carry it.
  @JsonKey(
    defaultValue: ReleaseStatus.published,
    unknownEnumValue: ReleaseStatus.unknown,
  )
  final ReleaseStatus status;
  final int durationWeeks;
  final int sessionsPerWeek;
  final String difficulty;
  final List<ProgramTranslation> translations;
  final List<ProgramDayView> days;

  /// The release was superseded after this user enrolled. The enrollment
  /// keeps running on it (S14-D06); the UI says the program was updated and
  /// never asks the user to re-enroll.
  bool get isRetired => status == ReleaseStatus.retired;

  ProgramReleaseView copyWith({
    ReleaseStatus? status,
    List<ProgramDayView>? days,
  }) => ProgramReleaseView(
    id: id,
    status: status ?? this.status,
    durationWeeks: durationWeeks,
    sessionsPerWeek: sessionsPerWeek,
    difficulty: difficulty,
    translations: translations,
    days: days ?? this.days,
  );

  Map<String, dynamic> toJson() => _$ProgramReleaseViewToJson(this);
}

/// A `program_enrollments` row with its pinned release, as Home reads it.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class ProgramEnrollmentView {
  const ProgramEnrollmentView({
    required this.id,
    required this.status,
    required this.startedOn,
    required this.release,
  });

  factory ProgramEnrollmentView.fromJson(Map<String, dynamic> json) =>
      _$ProgramEnrollmentViewFromJson(json);

  final String id;
  final EnrollmentStatus status;

  /// A calendar date in the profile timezone, not an instant.
  final String startedOn;
  final ProgramReleaseView release;

  Map<String, dynamic> toJson() => _$ProgramEnrollmentViewToJson(this);
}

/// Result of `enroll_in_program` (program enrollment RPCs v1).
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class EnrollInProgramResult {
  const EnrollInProgramResult({
    required this.enrollmentId,
    required this.clientEnrollmentId,
    required this.programReleaseId,
    required this.status,
    required this.startedOn,
    required this.created,
  });

  factory EnrollInProgramResult.fromJson(Map<String, dynamic> json) =>
      _$EnrollInProgramResultFromJson(json);

  final String enrollmentId;
  final String clientEnrollmentId;
  final String programReleaseId;
  final EnrollmentStatus status;
  final String startedOn;

  /// False on an idempotent replay of the same `client_enrollment_id`.
  final bool created;

  Map<String, dynamic> toJson() => _$EnrollInProgramResultToJson(this);
}

/// Result of `leave_program`.
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class LeaveProgramResult {
  const LeaveProgramResult({
    required this.enrollmentId,
    required this.status,
    required this.alreadyAbandoned,
    this.abandonedAt,
  });

  factory LeaveProgramResult.fromJson(Map<String, dynamic> json) =>
      _$LeaveProgramResultFromJson(json);

  final String enrollmentId;
  final EnrollmentStatus status;
  final DateTime? abandonedAt;
  final bool alreadyAbandoned;

  Map<String, dynamic> toJson() => _$LeaveProgramResultToJson(this);
}
