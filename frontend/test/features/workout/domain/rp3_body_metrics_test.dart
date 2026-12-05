import 'package:azm_app/features/workout/domain/body_metrics.dart';
import 'package:azm_app/features/workout/domain/calorie_estimate.dart';
import 'package:azm_app/features/workout/domain/workout_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RP3 calorie estimate (RFC-0006 §B.4, D-047)', () {
    test('the RFC example: 70 kg, 25 minutes active is 82 kcal', () {
      expect(CalorieEstimate.activeKcal(weightKg: 70, activeSeconds: 1500), 82);
    });

    test('MET 3.8 net of 1 MET, rounded to whole kilocalories', () {
      // (3.8 − 1) × 80 × 600 / 3600 = 37.33…
      expect(CalorieEstimate.activeKcal(weightKg: 80, activeSeconds: 600), 37);
    });

    test('no weight, no number: there is no default weight', () {
      expect(
        CalorieEstimate.activeKcal(weightKg: null, activeSeconds: 1500),
        isNull,
      );
    });

    test('no active time or under 1 kcal is no number', () {
      expect(
        CalorieEstimate.activeKcal(weightKg: 70, activeSeconds: 0),
        isNull,
      );
      expect(
        CalorieEstimate.activeKcal(weightKg: 40, activeSeconds: 10),
        isNull,
      );
    });

    test('clamped to the record ceiling of 10 000 kcal', () {
      expect(
        CalorieEstimate.activeKcal(weightKg: 300, activeSeconds: 86400),
        CalorieEstimate.maxKcal,
      );
    });
  });

  group('RP3 body metrics and BMI (BR-10)', () {
    test('BMI is kg/m² and needs both values', () {
      expect(const BodyMetrics(weightKg: 76.3).bmi, isNull);
      expect(const BodyMetrics(heightCm: 175).bmi, isNull);
      final bmi = const BodyMetrics(weightKg: 76.3, heightCm: 175).bmi!;
      expect(bmi, closeTo(24.91, 0.01));
    });

    test('the six bands sit on the WHO cut points', () {
      expect(BmiBand.of(15.9), BmiBand.severelyUnderweight);
      expect(BmiBand.of(16), BmiBand.underweight);
      expect(BmiBand.of(18.49), BmiBand.underweight);
      expect(BmiBand.of(18.5), BmiBand.healthy);
      expect(BmiBand.of(24.9), BmiBand.healthy);
      expect(BmiBand.of(25), BmiBand.overweight);
      expect(BmiBand.of(30), BmiBand.obese);
      expect(BmiBand.of(35), BmiBand.severelyObese);
    });

    test('CAL1: the scale position follows the Report\'s measured band '
        'widths', () {
      expect(BmiBand.position(10), 0);
      expect(BmiBand.position(15), 0);
      expect(BmiBand.position(16), closeTo(31 / 412, 1e-9));
      expect(BmiBand.position(18.5), closeTo(77 / 412, 1e-9));
      expect(BmiBand.position(21.75), closeTo(130 / 412, 1e-9));
      expect(BmiBand.position(40), closeTo(1, 1e-9));
      expect(BmiBand.position(55), closeTo(1, 1e-9));
    });

    test(
      'a stored document reads back; out-of-range values read as absent',
      () {
        final at = DateTime.utc(2026, 10, 23, 8);
        final metrics = BodyMetrics(
          weightKg: 76.3,
          heightCm: 175,
          weightRecordedAt: at,
        );
        expect(BodyMetrics.fromJson(metrics.toJson()), metrics);
        final damaged = BodyMetrics.fromJson(<String, dynamic>{
          'weight_kg': 5,
          'height_cm': 'tall',
          'weight_recorded_at': 'never',
        });
        expect(damaged, const BodyMetrics());
      },
    );
  });

  group('RP3 workout settings (d079–d081)', () {
    test('the reference defaults: rest 25 s, countdown 15 s, voice on', () {
      const settings = WorkoutSettings();
      expect(settings.restSeconds, 25);
      expect(settings.getReadySeconds, 15);
      expect(settings.voiceEnabled, isTrue);
      expect(settings.keepScreenOn, isTrue);
    });

    test('the values stay in 5–180 s on a 5 s grid and 3–15 s (LG1)', () {
      const settings = WorkoutSettings();
      expect(settings.copyWith(restSeconds: 1).restSeconds, 5);
      expect(settings.copyWith(restSeconds: 600).restSeconds, 180);
      expect(settings.copyWith(restSeconds: 27).restSeconds, 25);
      expect(settings.copyWith(restSeconds: 28).restSeconds, 30);
      expect(
        WorkoutSettings.fromJson(<String, dynamic>{'rest_seconds': 42})
            .restSeconds,
        40,
        reason: 'a stored value is snapped to the step (C5)',
      );
      expect(settings.copyWith(getReadySeconds: 3).getReadySeconds, 3);
      expect(settings.copyWith(getReadySeconds: 1).getReadySeconds, 3);
      expect(settings.copyWith(getReadySeconds: 30).getReadySeconds, 15);
    });

    test('a stored document reads back; damage falls back to defaults', () {
      const settings = WorkoutSettings(
        restSeconds: 40,
        getReadySeconds: 12,
        voiceEnabled: false,
        keepScreenOn: false,
      );
      expect(WorkoutSettings.fromJson(settings.toJson()), settings);
      expect(
        WorkoutSettings.fromJson(<String, dynamic>{
          'rest_seconds': '40',
          'get_ready_seconds': 99,
          'voice_enabled': 'yes',
        }),
        const WorkoutSettings(getReadySeconds: 15),
      );
    });
  });
}
