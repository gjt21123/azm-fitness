import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/program_listing.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// DR6 (RFC-0011 §E.1, §E.2; D-060 Q5, D-061): ordinals, the span, and the
/// one days-left rule the challenge card and the map share, with the test
/// plan's vectors: a 14-day list at day 0, after a rest day, at the end.
void main() {
  /// A release with a workout day on each (week, day) of [slots].
  ProgramReleaseView release(
    List<(int, int)> slots, {
    int weeks = 2,
    String id = 'r',
  }) => ProgramReleaseView(
    id: id,
    durationWeeks: weeks,
    sessionsPerWeek: 6,
    difficulty: 'beginner',
    days: <ProgramDayView>[
      for (final (week, day) in slots)
        ProgramDayView(
          id: 'w${week}d$day',
          weekNumber: week,
          dayNumber: day,
          workoutReleaseId: 'wr',
        ),
    ],
  );

  // core-burn-14 (cnt5b): 12 workout days over 14, rest on days 4 and 11.
  final coreBurn = release(<(int, int)>[
    (1, 1), (1, 2), (1, 3), (1, 5), (1, 6), (1, 7), //
    (2, 1), (2, 2), (2, 3), (2, 5), (2, 6), (2, 7),
  ]);

  Set<String> done(Iterable<String> ids) => ids.toSet();

  group('ordinal (§E.1)', () {
    test('(week − 1) × 7 + day', () {
      expect(programDayOrdinal(coreBurn.days.first), 1);
      expect(programDayOrdinal(coreBurn.days[3]), 5);
      expect(programDayOrdinal(coreBurn.days.last), 14);
    });
  });

  group('span (§E.2)', () {
    test('a day list ends on its last day', () {
      expect(programSpan(coreBurn, ProgramMapStyle.dayList), 14);
      // A 30-day list over five weeks (RFC-0011 §E.3 rule 3): 30, not 35.
      final thirty = release(<(int, int)>[
        for (var o = 1; o <= 30; o++)
          if (o % 7 != 4) ((o - 1) ~/ 7 + 1, (o - 1) % 7 + 1),
      ], weeks: 5);
      expect(programSpan(thirty, ProgramMapStyle.dayList), 30);
    });

    test('a grid draws seven a week, whatever its last day', () {
      final grid = release(<(int, int)>[(1, 1), (1, 4)], weeks: 1);
      expect(programSpan(grid, ProgramMapStyle.weekGrid), 7);
      expect(programSpan(coreBurn, ProgramMapStyle.weekGrid), 14);
      expect(programSpan(grid, ProgramMapStyle.unknown), 7);
    });

    test('a day list without days falls back to the grid span', () {
      expect(programSpan(release(const []), ProgramMapStyle.dayList), 14);
    });
  });

  group('days left: the 14-day list vectors', () {
    test('at day 0 it reads 14, as p043 does', () {
      expect(programDaysLeft(coreBurn, ProgramMapStyle.dayList), 14);
    });

    test('after days 1–3 the rest day 4 has passed too: 10 left', () {
      expect(
        programDaysLeft(
          coreBurn,
          ProgramMapStyle.dayList,
          completedDayIds: done(<String>['w1d1', 'w1d2', 'w1d3']),
        ),
        10,
      );
    });

    test('after days 1–2 the rest day 4 is still ahead: 12 left', () {
      expect(
        programDaysLeft(
          coreBurn,
          ProgramMapStyle.dayList,
          completedDayIds: done(<String>['w1d1', 'w1d2']),
        ),
        12,
      );
    });

    test('at the end it reads 0', () {
      expect(
        programDaysLeft(
          coreBurn,
          ProgramMapStyle.dayList,
          completedDayIds: done(coreBurn.days.map((d) => d.id)),
        ),
        0,
      );
    });

    test('a day done out of order does not pass the rest after a gap', () {
      // Only day 5 (impossible under the sequential rule, but the rule must
      // not over-count): day 4 rests behind an undone day 1.
      expect(
        programDaysPassed(
          coreBurn,
          ProgramMapStyle.dayList,
          completedDayIds: done(<String>['w1d5']),
        ),
        1,
      );
    });
  });

  group(
    'one rule for the card and the map (PAR2 «7 أيام» against «بقي يومان»)',
    () {
      // home-start: two workout days in a one-week grid.
      final homeStart = release(<(int, int)>[(1, 1), (1, 4)], weeks: 1);

      test('the card length and the new map both read 7', () {
        expect(programSpan(homeStart, ProgramMapStyle.weekGrid), 7);
        expect(programDaysLeft(homeStart, ProgramMapStyle.weekGrid), 7);
      });

      test('rest days pass behind the done days; the trailing ones last', () {
        // Day 1 done: days 1, 2 and 3 are behind; 4–7 remain.
        expect(
          programDaysLeft(
            homeStart,
            ProgramMapStyle.weekGrid,
            completedDayIds: done(<String>['w1d1']),
          ),
          4,
        );
        expect(
          programDaysLeft(
            homeStart,
            ProgramMapStyle.weekGrid,
            completedDayIds: done(<String>['w1d1', 'w1d4']),
          ),
          0,
        );
      });
    },
  );

  group('ProgramSchedule.daysLeft', () {
    WorkoutSessionSummary completed(String dayId) => WorkoutSessionSummary(
      id: 's-$dayId',
      clientSessionId: 'c-$dayId',
      planDayId: dayId,
      status: WorkoutSessionStatus.completed,
      startedAt: DateTime.utc(2026, 11, 1),
      finishedAt: DateTime.utc(2026, 11, 1, 1),
    );

    ProgramSchedule schedule(List<String> doneIds) => ProgramSchedule.build(
      enrollment: ProgramEnrollmentView(
        id: 'e',
        status: EnrollmentStatus.active,
        startedOn: '2026-11-01',
        release: coreBurn,
      ),
      sessions: <WorkoutSessionSummary>[
        for (final id in doneIds) completed(id),
      ],
      today: DateTime(2026, 11, 5),
    );

    test('reads the same rule; the progress count stays workout days', () {
      final s = schedule(<String>['w1d1', 'w1d2', 'w1d3']);
      expect(s.daysLeft(ProgramMapStyle.dayList), 10);
      expect(s.remainingCount, 9);
      expect(s.completedDayIds, <String>{'w1d1', 'w1d2', 'w1d3'});
      expect(schedule(const <String>[]).daysLeft(ProgramMapStyle.dayList), 14);
    });
  });

  group('map style', () {
    test('a release without a listing is drawn as a grid', () {
      expect(
        programMapStyleOf(const <ProgramListing>[], 'missing'),
        ProgramMapStyle.weekGrid,
      );
    });
  });
}
