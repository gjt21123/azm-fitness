import 'package:azm_app/core/models/workout.dart';
import 'package:flutter_test/flutter_test.dart';

// PRG1 (RFC-0010 §C.4, data-access 1.9.0): "x %" from the History embed with
// the server's rule (`private.session_progress`), the partial status, the
// `abandon_workout` verdict and the `resume_workout` block. The vectors are
// the pgTAP cases T-287/T-296 (`2500_progress_rules.sql`) plus the edges.

List<SessionProgressRow> _rows(List<int> counts) => <SessionProgressRow>[
  for (final (index, count) in counts.indexed)
    SessionProgressRow(sortOrder: index + 1, logCount: count),
];

void main() {
  group('SessionProgress.fromRows (the server rule)', () {
    final vectors =
        <({String name, List<int> logs, int? resumeFrom, int done, int pct})>[
          (
            name: 'nothing logged',
            logs: [0, 0, 0, 0, 0],
            resumeFrom: null,
            done: 0,
            pct: 0,
          ),
          (
            name: 'two leading of five (T-287)',
            logs: [2, 1, 0, 0, 0],
            resumeFrom: null,
            done: 2,
            pct: 40,
          ),
          (
            name: 'a gap stops the count (T-296)',
            logs: [1, 0, 3, 0],
            resumeFrom: null,
            done: 1,
            pct: 25,
          ),
          (
            name: 'all logged (T-296)',
            logs: [1, 1, 1],
            resumeFrom: null,
            done: 3,
            pct: 100,
          ),
          (
            name: 'one of three rounds half up',
            logs: [1, 0, 0],
            resumeFrom: null,
            done: 1,
            pct: 33,
          ),
          (
            name: 'two of three',
            logs: [1, 1, 0],
            resumeFrom: null,
            done: 2,
            pct: 67,
          ),
          (
            name: 'one of eight is 12.5 → 13',
            logs: [1, 0, 0, 0, 0, 0, 0, 0],
            resumeFrom: null,
            done: 1,
            pct: 13,
          ),
          (
            name: 'a resumption counts its offset',
            logs: [0, 0, 1, 0, 0],
            resumeFrom: 3,
            done: 3,
            pct: 60,
          ),
          (
            name: 'a resumption with nothing new',
            logs: [0, 0, 0, 0, 0],
            resumeFrom: 3,
            done: 2,
            pct: 40,
          ),
          (
            name: 'a resumption at the last position (BEP2-D04)',
            logs: [0, 0, 1],
            resumeFrom: 3,
            done: 3,
            pct: 100,
          ),
          (
            name: 'an offset past the end is capped',
            logs: [0, 0],
            resumeFrom: 9,
            done: 2,
            pct: 100,
          ),
          (
            name: 'no exercise at all',
            logs: [],
            resumeFrom: null,
            done: 0,
            pct: 0,
          ),
        ];
    for (final v in vectors) {
      test(v.name, () {
        final progress = SessionProgress.fromRows(
          _rows(v.logs),
          resumeFromSortOrder: v.resumeFrom,
        );
        expect(progress.done, v.done);
        expect(progress.total, v.logs.length);
        expect(progress.percent, v.pct);
      });
    }

    test('rows are ordered by sort_order, not by arrival', () {
      final progress = SessionProgress.fromRows(const <SessionProgressRow>[
        SessionProgressRow(sortOrder: 3, logCount: 1),
        SessionProgressRow(sortOrder: 1, logCount: 1),
        SessionProgressRow(sortOrder: 2, logCount: 0),
      ]);
      expect(progress.done, 1);
      expect(progress.percent, 33);
    });
  });

  group('WorkoutSessionSummary (data-access 1.9.0)', () {
    Map<String, dynamic> row({
      String status = 'partial',
      List<Object?>? resumedBy = const <Object?>[],
    }) => <String, dynamic>{
      'id': 'a0000000-0000-4000-8000-000000000001',
      'client_session_id': 'c0000000-0000-4000-8000-000000000001',
      'program_day_id': null,
      'status': status,
      'started_at': '2026-09-02T18:40:00Z',
      'finished_at': '2026-09-02T18:52:00Z',
      'finished_local_date': '2026-09-02',
      'active_duration_seconds': 540,
      'resumes_session_id': null,
      'resume_from_sort_order': null,
      'exercises': <Object?>[
        <String, dynamic>{
          'sort_order': 2,
          'logs': <Object?>[
            <String, dynamic>{'count': 1},
          ],
        },
        <String, dynamic>{
          'sort_order': 1,
          'logs': <Object?>[
            <String, dynamic>{'count': 3},
          ],
        },
        <String, dynamic>{
          'sort_order': 3,
          'logs': <Object?>[
            <String, dynamic>{'count': 0},
          ],
        },
        <String, dynamic>{'sort_order': 4, 'logs': <Object?>[]},
        <String, dynamic>{'sort_order': 5},
      ],
      'resumed_by': resumedBy,
    };

    test('a partial row decodes with its progress and can continue', () {
      final summary = WorkoutSessionSummary.fromJson(row());
      expect(summary.status, WorkoutSessionStatus.partial);
      expect(summary.isPartial, isTrue);
      expect(summary.progress!.done, 2);
      expect(summary.progress!.percent, 40);
      expect(summary.canContinue, isTrue);
      expect(summary.activeDurationSeconds, 540);
    });

    test('a row already resumed cannot continue', () {
      final summary = WorkoutSessionSummary.fromJson(
        row(
          resumedBy: <Object?>[
            <String, dynamic>{
              'id': 'a0000000-0000-4000-8000-000000000002',
              'status': 'active',
            },
          ],
        ),
      );
      expect(summary.resumedBy!.single.status, WorkoutSessionStatus.active);
      expect(summary.canContinue, isFalse);
    });

    test('only a partial row can continue', () {
      for (final status in <String>['completed', 'abandoned', 'active']) {
        expect(
          WorkoutSessionSummary.fromJson(row(status: status)).canContinue,
          isFalse,
          reason: status,
        );
      }
    });

    test('a read without the embeds has no progress and offers nothing', () {
      final json = row()
        ..remove('exercises')
        ..remove('resumed_by');
      final summary = WorkoutSessionSummary.fromJson(json);
      expect(summary.progress, isNull);
      expect(summary.canContinue, isFalse);
    });

    test('a resumption counts the source exercises before its offset', () {
      final json = row()
        ..['resumes_session_id'] = 'a0000000-0000-4000-8000-000000000009'
        ..['resume_from_sort_order'] = 3;
      final summary = WorkoutSessionSummary.fromJson(json);
      expect(summary.resumesSessionId, 'a0000000-0000-4000-8000-000000000009');
      // Positions 1–2 are the source's; 3 has no log here.
      expect(summary.progress!.done, 2);
      expect(summary.progress!.percent, 40);
    });

    test('a status added later still decodes as unknown', () {
      final summary = WorkoutSessionSummary.fromJson(row(status: 'paused'));
      expect(summary.status, WorkoutSessionStatus.unknown);
      expect(summary.canContinue, isFalse);
    });

    test('the embeds survive a JSON round trip', () {
      final summary = WorkoutSessionSummary.fromJson(row());
      final again = WorkoutSessionSummary.fromJson(summary.toJson());
      expect(again.progress!.percent, 40);
      expect(again.canContinue, isTrue);
    });
  });

  group('abandon_workout and resume_workout results (1.6.0)', () {
    test('a partial verdict carries its day, active time and progress', () {
      final result = AbandonWorkoutResult.fromJson(<String, dynamic>{
        'session_id': 'e4d3c2b1-0000-4000-8000-000000000011',
        'status': 'partial',
        'finished_at': '2026-09-02T18:52:00Z',
        'finished_local_date': '2026-09-02',
        'active_duration_seconds': 540,
        'already_abandoned': false,
        'progress': <String, dynamic>{'done': 2, 'total': 5, 'percent': 40},
      });
      expect(result.isPartial, isTrue);
      expect(result.finishedLocalDate, '2026-09-02');
      expect(result.activeDurationSeconds, 540);
      expect(result.progress!.percent, 40);
      final again = AbandonWorkoutResult.fromJson(result.toJson());
      expect(again.progress!.done, 2);
    });

    test('an abandoned verdict and a document stored before 1.6.0', () {
      final abandoned = AbandonWorkoutResult.fromJson(<String, dynamic>{
        'session_id': 'e4d3c2b1-0000-4000-8000-000000000011',
        'status': 'abandoned',
        'finished_at': '2026-09-02T18:52:00Z',
        'finished_local_date': null,
        'active_duration_seconds': null,
        'already_abandoned': true,
        'progress': <String, dynamic>{'done': 0, 'total': 5, 'percent': 0},
      });
      expect(abandoned.isPartial, isFalse);
      expect(abandoned.finishedLocalDate, isNull);
      final legacy = AbandonWorkoutResult.fromJson(<String, dynamic>{
        'session_id': 'e4d3c2b1-0000-4000-8000-000000000011',
        'status': 'abandoned',
        'finished_at': '2026-09-02T18:52:00Z',
        'already_abandoned': false,
      });
      expect(legacy.progress, isNull);
      expect(legacy.toJson().containsKey('progress'), isFalse);
    });

    test('resume_workout answers the start JSON with its resume block', () {
      final result = StartWorkoutResult.fromJson(<String, dynamic>{
        'session_id': 'e4d3c2b1-0000-4000-8000-000000000099',
        'client_session_id': '7d6c5b4a-0000-4000-8000-000000000098',
        'enrollment_id': null,
        'program_day_id': null,
        'workout_release_id': 'b0000000-0000-4000-8000-000000000001',
        'status': 'active',
        'started_at': '2026-09-03T18:40:00Z',
        'created': true,
        'exercises': <Object?>[],
        'resume': <String, dynamic>{
          'source_session_id': 'e4d3c2b1-0000-4000-8000-000000000011',
          'next_sort_order': 3,
          'done': 2,
          'total': 5,
          'percent': 40,
        },
      });
      expect(result.resume!.nextSortOrder, 3);
      expect(result.resume!.percent, 40);
      expect(
        StartWorkoutResult.fromJson(result.toJson()).resume!.sourceSessionId,
        'e4d3c2b1-0000-4000-8000-000000000011',
      );
    });
  });
}
