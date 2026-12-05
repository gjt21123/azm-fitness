import '../models/enrollment.dart';

/// The answer of `restart_program` (`rpc-program-enrollment.v1.md` 1.2.0,
/// RFC-0011 §F.3, DR7): `enroll_in_program`'s object for the **new**
/// enrolment plus the replaced enrolment's id and whether the release
/// changed. A replay of the same client id answers the same row with
/// [created] false.
class ProgramRestartResult {
  const ProgramRestartResult({
    required this.enrollmentId,
    required this.clientEnrollmentId,
    required this.programReleaseId,
    required this.status,
    required this.startedOn,
    required this.created,
    required this.restartedFromEnrollmentId,
    required this.releaseChanged,
  });

  factory ProgramRestartResult.fromJson(Map<String, dynamic> json) =>
      ProgramRestartResult(
        enrollmentId: json['enrollment_id'] as String,
        clientEnrollmentId: json['client_enrollment_id'] as String,
        programReleaseId: json['program_release_id'] as String,
        status: switch (json['status']) {
          'completed' => EnrollmentStatus.completed,
          'abandoned' => EnrollmentStatus.abandoned,
          _ => EnrollmentStatus.active,
        },
        startedOn: json['started_on'] as String,
        created: json['created'] as bool? ?? false,
        restartedFromEnrollmentId:
            json['restarted_from_enrollment_id'] as String?,
        releaseChanged: json['release_changed'] as bool? ?? false,
      );

  /// The new enrolment.
  final String enrollmentId;
  final String clientEnrollmentId;

  /// The new enrolment's release: the programme's published one.
  final String programReleaseId;
  final EnrollmentStatus status;

  /// `YYYY-MM-DD`, the caller's local date of the restart.
  final String startedOn;

  /// False on an idempotent replay.
  final bool created;

  /// The enrolment this one replaced; null only when that row was deleted
  /// since (`on delete set null`).
  final String? restartedFromEnrollmentId;

  /// The new enrolment runs on a newer release than the replaced one.
  final bool releaseChanged;
}
