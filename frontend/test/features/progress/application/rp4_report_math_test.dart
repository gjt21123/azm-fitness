import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/progress/application/report_math.dart';
import 'package:azm_app/features/workout/domain/body_metrics.dart';
import 'package:azm_app/features/workout/domain/calorie_estimate.dart';
import 'package:flutter_test/flutter_test.dart';

/// RP4: the figures the Report and History derive on the client.
void main() {
  WorkoutSessionSummary session(
    String id, {
    required DateTime startedAt,
    Duration length = const Duration(minutes: 20),
    WorkoutSessionStatus status = WorkoutSessionStatus.completed,
    String? localDate,
  }) => WorkoutSessionSummary(
    id: id,
    clientSessionId: 'c-$id',
    planDayId: null,
    status: status,
    startedAt: startedAt,
    finishedAt: status == WorkoutSessionStatus.active
        ? null
        : startedAt.add(length),
    finishedLocalDate: status == WorkoutSessionStatus.completed
        ? localDate
        : null,
  );

  group('completedDay', () {
    test('prefers the server stamp and ignores unfinished sessions', () {
      final start = DateTime.utc(2026, 10, 20, 23, 30);
      expect(
        completedDay(session('a', startedAt: start, localDate: '2026-10-21')),
        DateTime(2026, 10, 21),
      );
      expect(
        completedDay(
          session(
            'b',
            startedAt: start,
            status: WorkoutSessionStatus.abandoned,
          ),
        ),
        isNull,
      );
      expect(
        completedDay(
          session('c', startedAt: start, status: WorkoutSessionStatus.active),
        ),
        isNull,
      );
    });
  });

  group('weeks', () {
    test('weekStart follows the first weekday', () {
      final tuesday = DateTime(2026, 10, 20);
      expect(weekStart(tuesday, DateTime.sunday), DateTime(2026, 10, 18));
      expect(weekStart(tuesday, DateTime.saturday), DateTime(2026, 10, 17));
      expect(weekStart(tuesday, DateTime.monday), DateTime(2026, 10, 19));
      expect(weekdayFromMaterialIndex(0), DateTime.sunday);
      expect(weekdayFromMaterialIndex(6), DateTime.saturday);
    });

    test('weeklySummaries groups newest first and counts only completed '
        'workouts', () {
      final weeks = weeklySummaries(<WorkoutSessionSummary>[
        session(
          'a',
          startedAt: DateTime(2026, 10, 20, 11, 34),
          length: const Duration(seconds: 40),
          localDate: '2026-10-20',
        ),
        session(
          'b',
          startedAt: DateTime(2026, 10, 20, 11, 27),
          length: const Duration(minutes: 2),
          localDate: '2026-10-20',
        ),
        session(
          'c',
          startedAt: DateTime(2026, 10, 19, 9),
          status: WorkoutSessionStatus.abandoned,
        ),
        session(
          'd',
          startedAt: DateTime(2026, 10, 12, 9),
          localDate: '2026-10-12',
        ),
      ], firstWeekday: DateTime.sunday);

      expect(weeks, hasLength(2));
      expect(weeks.first.start, DateTime(2026, 10, 18));
      expect(weeks.first.end, DateTime(2026, 10, 24));
      expect(weeks.first.completedCount, 2);
      expect(weeks.first.elapsed, const Duration(minutes: 2, seconds: 40));
      expect(weeks.first.sessions.map((row) => row.id), <String>[
        'a',
        'b',
        'c',
      ]);
      expect(weeks.last.start, DateTime(2026, 10, 11));
      expect(weeks.last.completedCount, 1);
    });
  });

  group('CalorieEstimate on the Report (RFC-0006 §B.4, CAL1)', () {
    test("matches the RFC's example and its rounding", () {
      expect(CalorieEstimate.activeKcal(weightKg: 70, activeSeconds: 1500), 82);
      expect(
        CalorieEstimate.activeKcal(weightKg: 76.3, activeSeconds: 300),
        18,
      );
    });

    test('has no figure without a weight or below 1 kcal', () {
      expect(
        CalorieEstimate.activeKcal(weightKg: null, activeSeconds: 1500),
        isNull,
      );
      expect(
        CalorieEstimate.activeKcal(weightKg: 70, activeSeconds: 0),
        isNull,
      );
      expect(
        CalorieEstimate.activeKcal(weightKg: 70, activeSeconds: 5),
        isNull,
      );
    });

    test('is clamped to the record range', () {
      expect(
        CalorieEstimate.activeKcal(weightKg: 300, activeSeconds: 86400),
        10000,
      );
    });
  });

  group('BMI (BR-10)', () {
    test('is kg / m² and needs both inputs', () {
      expect(bmiOf(weightKg: 76.3, heightCm: 175)!.toStringAsFixed(1), '24.9');
      expect(bmiOf(weightKg: null, heightCm: 175), isNull);
      expect(bmiOf(weightKg: 76.3, heightCm: null), isNull);
    });

    test('takes the WHO classes at their edges', () {
      expect(BmiBand.of(15.9), BmiBand.severelyUnderweight);
      expect(BmiBand.of(16), BmiBand.underweight);
      expect(BmiBand.of(18.5), BmiBand.healthy);
      expect(BmiBand.of(24.9), BmiBand.healthy);
      expect(BmiBand.of(25), BmiBand.overweight);
      expect(BmiBand.of(30), BmiBand.obese);
      expect(BmiBand.of(35), BmiBand.severelyObese);
    });

    test('the scale position runs 0 to 1 and grows with the value', () {
      expect(BmiBand.position(10), 0);
      expect(BmiBand.position(15), 0);
      expect(BmiBand.position(40), closeTo(1, 1e-9));
      expect(BmiBand.position(55), closeTo(1, 1e-9));
      var previous = -1.0;
      for (var bmi = 15.0; bmi <= 40; bmi += 0.5) {
        final position = BmiBand.position(bmi);
        expect(position, greaterThanOrEqualTo(previous));
        previous = position;
      }
      // 25 is the start of the fourth band.
      expect(
        BmiBand.position(25),
        closeTo(BmiBand.widths.take(3).reduce((a, b) => a + b), 1e-9),
      );
    });

    test('CAL1: one geometry puts the marker inside its band on both '
        'scales', () {
      for (final width in <double>[300, 346, 412]) {
        for (final gap in <double>[2, 3]) {
          final geometry = BmiScaleGeometry(width: width, gap: gap);
          final starts = geometry.starts;
          final bands = geometry.bandWidths;
          expect(starts.first, 0);
          expect(starts.last + bands.last, closeTo(width, 1e-9));
          for (final bmi in <double>[
            15,
            15.5,
            16,
            17,
            18.5,
            22,
            25,
            33,
            35,
            39,
            40,
          ]) {
            final band = BmiBand.of(bmi).index;
            final x = geometry.markerX(bmi);
            expect(x, greaterThanOrEqualTo(starts[band] - 1e-9));
            expect(x, lessThanOrEqualTo(starts[band] + bands[band] + 1e-9));
          }
          expect(geometry.tickX(0), 0);
          expect(geometry.tickX(6), width);
          expect(geometry.tickX(3), closeTo(starts[3] - gap / 2, 1e-9));
        }
      }
    });
  });
}
