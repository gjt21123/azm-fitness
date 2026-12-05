/// The answer of `reset_progress` (`rpc-account.v1.md` 1.2.0, RFC-0010 §F):
/// how many enrolments and sessions the call deleted, and the cutoff it
/// recorded. A retry with the same request id answers zero counts with the
/// first call's [resetAt].
class ProgressResetResult {
  const ProgressResetResult({
    required this.enrollments,
    required this.sessions,
    required this.resetAt,
  });

  factory ProgressResetResult.fromJson(Map<String, dynamic> json) {
    final deleted = json['deleted'];
    final counts = deleted is Map<String, dynamic>
        ? deleted
        : const <String, dynamic>{};
    return ProgressResetResult(
      enrollments: (counts['enrollments'] as num?)?.toInt() ?? 0,
      sessions: (counts['sessions'] as num?)?.toInt() ?? 0,
      resetAt: DateTime.tryParse(json['reset_at'] as String? ?? '')?.toUtc(),
    );
  }

  final int enrollments;
  final int sessions;

  /// Null only when the answer carried no readable timestamp.
  final DateTime? resetAt;
}
