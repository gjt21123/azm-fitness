import 'package:azm_app/app/state/unit_system.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:flutter_test/flutter_test.dart';

/// SR2 / G-23: the unit system is a display choice. These pin the one
/// rounding rule every load/volume display (and, in SR2b, the load stepper)
/// shares.
void main() {
  const metric = UnitSystem.metric;
  const imperial = UnitSystem.imperial;

  group('display rule: convert, round half away from zero to 1 decimal', () {
    test('metric shows kg as is, a whole number without ".0"', () {
      expect(UnitConversion.formatLoad(60, metric), '60');
      expect(UnitConversion.formatLoad(0, metric), '0');
      expect(UnitConversion.formatLoad(200.0, metric), '200');
      expect(UnitConversion.formatLoad(12.5, metric), '12.5');
    });

    test('metric rounds to one decimal too, so both systems look alike', () {
      expect(UnitConversion.formatLoad(12.34, metric), '12.3');
      expect(UnitConversion.formatLoad(12.36, metric), '12.4');
      expect(UnitConversion.formatLoad(12.75, metric), '12.8'); // half up
      expect(UnitConversion.formatLoad(99.96, metric), '100');
    });

    test('imperial shows lb from the exact 0.45359237 kg/lb', () {
      expect(UnitConversion.formatLoad(0, imperial), '0');
      expect(UnitConversion.formatLoad(1, imperial), '2.2');
      expect(UnitConversion.formatLoad(20, imperial), '44.1');
      expect(UnitConversion.formatLoad(60, imperial), '132.3');
      expect(UnitConversion.formatLoad(200, imperial), '440.9');
      expect(UnitConversion.formatLoad(425, imperial), '937');
    });

    test('a whole pound is shown without ".0"', () {
      // 45.359237 kg is exactly 100 lb.
      expect(UnitConversion.formatLoad(45.359237, imperial), '100');
    });

    test('a large lifetime volume keeps its one decimal', () {
      expect(UnitConversion.formatLoad(123456.78, imperial), '272175.6');
      expect(UnitConversion.formatLoad(123456.78, metric), '123456.8');
    });

    test('integer and decimal inputs behave the same', () {
      expect(
        UnitConversion.displayLoad(20, imperial),
        UnitConversion.displayLoad(20.0, imperial),
      );
    });

    test('no "-0" in the text', () {
      expect(UnitConversion.formatLoad(-0.01, metric), '0');
    });
  });

  group('stored rule: a typed load becomes kg with 2 decimals', () {
    test('metric input is already kg, rounded to numeric(8,2)', () {
      expect(UnitConversion.loadToKg(20, metric), 20);
      expect(UnitConversion.loadToKg(20.456, metric), 20.46);
    });

    test('imperial input converts with the exact factor', () {
      expect(UnitConversion.loadToKg(0, imperial), 0);
      expect(UnitConversion.loadToKg(100, imperial), 45.36);
      expect(UnitConversion.loadToKg(135, imperial), 61.23);
      expect(UnitConversion.loadToKg(2.5, imperial), 1.13);
    });

    test('a displayed lb value returns to within a hair of the same kg', () {
      // Round-tripping through the one-decimal display is lossy by design
      // (half a tenth of a pound is 0.023 kg); it must never drift further.
      for (final kg in <num>[5, 20, 42.5, 60, 100, 180.25]) {
        final shownLb = UnitConversion.displayLoad(kg, imperial);
        final back = UnitConversion.loadToKg(shownLb, imperial);
        expect(
          (back - kg).abs(),
          lessThanOrEqualTo(0.0227 + 0.005 + 1e-9),
          reason: '$kg',
        );
      }
    });
  });

  test('the factor is the international pound', () {
    expect(UnitConversion.kilogramsPerPound, 0.45359237);
    expect(UnitConversion.kgToLb(0.45359237), closeTo(1, 1e-12));
    expect(UnitConversion.lbToKg(1), 0.45359237);
  });
}
