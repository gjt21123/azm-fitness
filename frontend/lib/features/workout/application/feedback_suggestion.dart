import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/models/workout.dart';
import '../data/feedback_suggestion_store.dart';
import '../domain/session_feedback.dart';
import 'workout_clock.dart';
import 'active_workout_controller.dart';

/// FB2a-D01: the §D.4 card was hidden until the adjust-plan preview it opens
/// existed. FB2b ships the preview and turns the card on.
const bool feedbackSuggestionCardEnabled = true;

/// Which way the suggestion points.
enum SuggestionDirection { easier, harder }

/// RFC-0004 §D.4, with the proposed thresholds the coach still has to
/// confirm (§C.5): never automatic, computed on the device from the user's
/// own `session_feedback` rows, with no server job.
abstract final class FeedbackSuggestionRule {
  /// The same non-neutral rating this many completed sessions in a row.
  static const int consecutive = 2;

  /// At most one suggestion per enrolment in this window.
  static const Duration minInterval = Duration(days: 7);

  /// No *harder* suggestion this soon after the enrolment started.
  static const Duration noHarderWindow = Duration(days: 7);

  /// The suggestion for one enrolment, or null.
  ///
  /// [sessions] are that enrolment's sessions in any order and status; only
  /// `completed` programme sessions count, newest `finished_at` first (`id`
  /// breaks ties). A free workout is never in an enrolment, so it never
  /// counts or triggers (FB1-D02). [enrolledOn] is the enrolment's local
  /// start day; [lastShownAt] the last time the card was shown for it.
  ///
  /// RV1-F03: the card shows on the *next* result screen, whose own session
  /// is not rated yet when the card mounts. [currentClientSessionId] names
  /// that session, which never counts: the rule reads the sessions before it.
  static SuggestionDirection? evaluate({
    required List<WorkoutSessionSummary> sessions,
    required Map<String, SessionFeel> feelBySessionId,
    required DateTime enrolledOn,
    required DateTime now,
    DateTime? lastShownAt,
    String? currentClientSessionId,
  }) {
    if (lastShownAt != null && now.difference(lastShownAt) < minInterval) {
      return null;
    }
    final completed =
        sessions
            .where(
              (session) =>
                  session.status == WorkoutSessionStatus.completed &&
                  !session.isFree &&
                  session.clientSessionId != currentClientSessionId,
            )
            .toList()
          ..sort((a, b) {
            final byFinish = (b.finishedAt ?? b.startedAt).compareTo(
              a.finishedAt ?? a.startedAt,
            );
            return byFinish != 0 ? byFinish : a.id.compareTo(b.id);
          });
    if (completed.length < consecutive) return null;
    final latest = feelBySessionId[completed.first.id];
    if (latest == null || latest == SessionFeel.justRight) return null;
    for (final session in completed.take(consecutive)) {
      if (feelBySessionId[session.id] != latest) return null;
    }
    if (latest == SessionFeel.tooHard) return SuggestionDirection.easier;
    if (now.isBefore(enrolledOn.add(noHarderWindow))) return null;
    return SuggestionDirection.harder;
  }
}

final feedbackSuggestionStoreProvider = Provider<FeedbackSuggestionStore>(
  (ref) => const SharedPreferencesFeedbackSuggestionStore(),
);

/// The suggestion for [FeedbackSuggestionQuery], read silently: any read
/// failure means no card, never an error.
final feedbackSuggestionProvider = FutureProvider.autoDispose
    .family<SuggestionDirection?, FeedbackSuggestionQuery>((ref, query) async {
      final backend = ref.watch(backendProvider);
      final WorkoutClock clock = ref.read(workoutClockProvider);
      try {
        final sessions = await backend.fetchEnrollmentSessions(
          enrollmentId: query.enrollmentId,
        );
        final rows = await backend.fetchSessionFeedback();
        final feel = <String, SessionFeel>{
          for (final row in rows)
            row.sessionId: ?SessionFeel.fromWire(row.feel),
        };
        final lastShown = await ref
            .read(feedbackSuggestionStoreProvider)
            .lastShownAt(query.enrollmentId);
        return FeedbackSuggestionRule.evaluate(
          sessions: sessions,
          feelBySessionId: feel,
          enrolledOn: query.enrolledOn,
          now: clock.now(),
          lastShownAt: lastShown,
          currentClientSessionId: query.currentClientSessionId,
        );
      } on AzmFailure {
        return null;
      }
    });

/// The enrolment a summary asks about.
class FeedbackSuggestionQuery {
  const FeedbackSuggestionQuery({
    required this.enrollmentId,
    required this.enrolledOn,
    this.currentClientSessionId,
  });

  final String enrollmentId;
  final DateTime enrolledOn;

  /// The session whose summary shows the card; it never counts (RV1-F03).
  final String? currentClientSessionId;

  @override
  bool operator ==(Object other) =>
      other is FeedbackSuggestionQuery &&
      other.enrollmentId == enrollmentId &&
      other.enrolledOn == enrolledOn &&
      other.currentClientSessionId == currentClientSessionId;

  @override
  int get hashCode =>
      Object.hash(enrollmentId, enrolledOn, currentClientSessionId);
}
