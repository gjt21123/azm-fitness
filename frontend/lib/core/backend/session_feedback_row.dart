import '../errors/azm_error.dart';

/// One of the caller's `session_feedback` rows (`data-access.v1.md` 1.2.0,
/// "Feedback read"). The answers stay wire strings here; the workout feature
/// owns their meaning.
class SessionFeedbackRow {
  const SessionFeedbackRow({
    required this.sessionId,
    required this.createdAt,
    this.feel,
    this.quitReason,
  });

  factory SessionFeedbackRow.fromJson(Map<String, dynamic> json) =>
      SessionFeedbackRow(
        sessionId: json['session_id'] as String,
        feel: json['feel'] as String?,
        quitReason: json['quit_reason'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      );

  final String sessionId;

  /// `too_easy`, `just_right`, `too_hard`, or null.
  final String? feel;

  /// `just_looking`, `too_hard`, `dont_know_how`, `no_time`, `other`, or null.
  final String? quitReason;
  final DateTime createdAt;
}

/// `FEEDBACK_INVALID` (`error-codes.v1.md` 1.3.0, `PT422`): the device's idea
/// of the session differs from the server's. The answer is dropped, never
/// retried, and never shown.
bool isFeedbackInvalid(AzmFailure failure) =>
    failure.code == AzmErrorCode.feedbackInvalid;
