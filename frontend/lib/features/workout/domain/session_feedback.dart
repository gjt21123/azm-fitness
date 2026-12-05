/// Post-session feedback (RFC-0004 §B, §D.1, §D.2; D-035).
///
/// The wire values are the `session_feel` and `session_quit_reason` enums of
/// `data-access.v1.md` 1.2.0. The *pain* answer of the quit sheet is not one
/// of them: it is handled on the device only and never stored (§E.2, Q-1),
/// so it has no representation here.
library;

/// "How did that feel?" on the result screen (WKO-20 + WKO-21).
enum SessionFeel {
  tooEasy('too_easy'),
  justRight('just_right'),
  tooHard('too_hard');

  const SessionFeel(this.wireName);

  final String wireName;

  static SessionFeel? fromWire(Object? value) {
    for (final feel in SessionFeel.values) {
      if (feel.wireName == value) return feel;
    }
    return null;
  }
}

/// "Why are you stopping?" (WKO-18 extension). No free text (Q-8).
enum SessionQuitReason {
  justLooking('just_looking'),
  tooHard('too_hard'),
  dontKnowHow('dont_know_how'),
  noTime('no_time'),
  other('other');

  const SessionQuitReason(this.wireName);

  final String wireName;

  static SessionQuitReason? fromWire(Object? value) {
    for (final reason in SessionQuitReason.values) {
      if (reason.wireName == value) return reason;
    }
    return null;
  }
}

/// One `session_feedback` answer for one session: what the device still has
/// to send, or what it already sent. At least one of the two is set (the
/// table's `session_feedback_answer_ck`).
class FeedbackAnswer {
  const FeedbackAnswer({this.feel, this.quitReason});

  factory FeedbackAnswer.fromJson(Map<String, dynamic> json) => FeedbackAnswer(
    feel: SessionFeel.fromWire(json['feel']),
    quitReason: SessionQuitReason.fromWire(json['quit_reason']),
  );

  final SessionFeel? feel;
  final SessionQuitReason? quitReason;

  bool get isEmpty => feel == null && quitReason == null;

  /// Merges a later answer over this one, column by column, as PostgREST's
  /// merge upsert does with the columns in the payload.
  FeedbackAnswer merge(FeedbackAnswer later) => FeedbackAnswer(
    feel: later.feel ?? feel,
    quitReason: later.quitReason ?? quitReason,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'feel': feel?.wireName,
    'quit_reason': quitReason?.wireName,
  };

  @override
  bool operator ==(Object other) =>
      other is FeedbackAnswer &&
      other.feel == feel &&
      other.quitReason == quitReason;

  @override
  int get hashCode => Object.hash(feel, quitReason);
}

/// An answer for an **earlier** session whose closing call the server has
/// already confirmed, carried in the stored document until it is sent
/// (the user left that summary while the answer was still pending).
class CarriedFeedback {
  const CarriedFeedback({required this.sessionId, required this.answer});

  factory CarriedFeedback.fromJson(Map<String, dynamic> json) =>
      CarriedFeedback(
        sessionId: json['session_id'] as String,
        answer: FeedbackAnswer.fromJson(json),
      );

  final String sessionId;
  final FeedbackAnswer answer;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'session_id': sessionId,
    ...answer.toJson(),
  };
}
