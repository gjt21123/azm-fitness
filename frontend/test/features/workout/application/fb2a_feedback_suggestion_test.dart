import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/workout/application/feedback_suggestion.dart';
import 'package:azm_app/features/workout/domain/session_feedback.dart';
import 'package:flutter_test/flutter_test.dart';

/// RFC-0004 §D.4, implemented in FB2a (the card stays hidden until FB2b,
/// FB2a-D01): two consecutive completed sessions of the same enrolment rated
/// the same non-neutral way; at most one suggestion per enrolment per 7
/// days; no *harder* in the enrolment's first week; never from a free
/// workout.
void main() {
  final enrolledOn = DateTime.utc(2026, 9, 1);
  final now = DateTime.utc(2026, 9, 20, 12);

  WorkoutSessionSummary session(
    String id,
    int day, {
    WorkoutSessionStatus status = WorkoutSessionStatus.completed,
    bool free = false,
  }) => WorkoutSessionSummary(
    id: id,
    clientSessionId: 'client-$id',
    planDayId: free ? null : 'day-$id',
    status: status,
    startedAt: DateTime.utc(2026, 9, day, 7),
    finishedAt: DateTime.utc(2026, 9, day, 8),
  );

  SuggestionDirection? evaluate(
    List<WorkoutSessionSummary> sessions,
    Map<String, SessionFeel> feel, {
    DateTime? lastShownAt,
    DateTime? at,
  }) => FeedbackSuggestionRule.evaluate(
    sessions: sessions,
    feelBySessionId: feel,
    enrolledOn: enrolledOn,
    now: at ?? now,
    lastShownAt: lastShownAt,
  );

  final two = <WorkoutSessionSummary>[session('b', 12), session('a', 10)];

  test('the card is on since FB2b (FB2a-D01 lifted)', () {
    expect(feedbackSuggestionCardEnabled, isTrue);
  });

  test('two too-hard in a row suggest easier', () {
    expect(
      evaluate(two, <String, SessionFeel>{
        'a': SessionFeel.tooHard,
        'b': SessionFeel.tooHard,
      }),
      SuggestionDirection.easier,
    );
  });

  test('two too-easy in a row suggest harder after the first week', () {
    expect(
      evaluate(two, <String, SessionFeel>{
        'a': SessionFeel.tooEasy,
        'b': SessionFeel.tooEasy,
      }),
      SuggestionDirection.harder,
    );
  });

  test('no harder suggestion in the first week; easier is allowed', () {
    final early = DateTime.utc(2026, 9, 5);
    final week = <WorkoutSessionSummary>[session('b', 4), session('a', 3)];
    expect(
      evaluate(week, <String, SessionFeel>{
        'a': SessionFeel.tooEasy,
        'b': SessionFeel.tooEasy,
      }, at: early),
      isNull,
    );
    expect(
      evaluate(week, <String, SessionFeel>{
        'a': SessionFeel.tooHard,
        'b': SessionFeel.tooHard,
      }, at: early),
      SuggestionDirection.easier,
    );
  });

  test('mixed, neutral, unrated or a single rating suggest nothing', () {
    expect(
      evaluate(two, <String, SessionFeel>{
        'a': SessionFeel.tooHard,
        'b': SessionFeel.tooEasy,
      }),
      isNull,
    );
    expect(
      evaluate(two, <String, SessionFeel>{
        'a': SessionFeel.justRight,
        'b': SessionFeel.justRight,
      }),
      isNull,
    );
    expect(
      evaluate(two, <String, SessionFeel>{'b': SessionFeel.tooHard}),
      isNull,
    );
    expect(
      evaluate(
        <WorkoutSessionSummary>[session('b', 12)],
        <String, SessionFeel>{'b': SessionFeel.tooHard},
      ),
      isNull,
    );
  });

  test('only the latest two completed sessions count, in order', () {
    final sessions = <WorkoutSessionSummary>[
      session('a', 10),
      session('c', 14),
      session('x', 15, status: WorkoutSessionStatus.abandoned),
      session('b', 12),
    ];
    // Latest completed are c and b; a is older and ignored.
    expect(
      evaluate(sessions, <String, SessionFeel>{
        'a': SessionFeel.tooEasy,
        'b': SessionFeel.tooHard,
        'c': SessionFeel.tooHard,
      }),
      SuggestionDirection.easier,
    );
    expect(
      evaluate(sessions, <String, SessionFeel>{
        'a': SessionFeel.tooHard,
        'b': SessionFeel.tooEasy,
        'c': SessionFeel.tooHard,
      }),
      isNull,
      reason: 'not consecutive',
    );
  });

  test('a free workout never counts', () {
    final sessions = <WorkoutSessionSummary>[
      session('f', 13, free: true),
      session('b', 12),
    ];
    expect(
      evaluate(sessions, <String, SessionFeel>{
        'f': SessionFeel.tooHard,
        'b': SessionFeel.tooHard,
      }),
      isNull,
    );
  });

  test('at most one suggestion per enrolment per 7 days', () {
    final feel = <String, SessionFeel>{
      'a': SessionFeel.tooHard,
      'b': SessionFeel.tooHard,
    };
    expect(
      evaluate(two, feel, lastShownAt: now.subtract(const Duration(days: 6))),
      isNull,
    );
    expect(
      evaluate(two, feel, lastShownAt: now.subtract(const Duration(days: 7))),
      SuggestionDirection.easier,
    );
  });
}
