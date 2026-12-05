import 'package:azm_app/app/state/unit_system.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:flutter_test/flutter_test.dart';

/// SR2b: how the player's load stepper reads and writes a load in the user's
/// unit while storage stays kg. These pin the round trip in both directions.
void main() {
  const metric = UnitSystem.metric;
  const imperial = UnitSystem.imperial;

  group('step and range', () {
    test('one kg or one lb per tap', () {
      expect(UnitConversion.loadStep(metric), 1);
      expect(UnitConversion.loadStep(imperial), 1);
    });

    test('the top of each range is a valid load_kg, the next is not', () {
      expect(UnitConversion.loadMax(metric), 1000);
      expect(UnitConversion.loadMax(imperial), 2204);
      expect(
        UnitConversion.loadToKg(UnitConversion.loadMax(imperial), imperial),
        lessThanOrEqualTo(1000),
      );
      expect(
        UnitConversion.loadToKg(UnitConversion.loadMax(imperial) + 1, imperial),
        greaterThan(1000),
      );
    });
  });

  group('lb entered -> kg stored -> lb shown', () {
    test('every whole pound the stepper reaches comes back the same', () {
      for (var lb = 0; lb <= 2204; lb++) {
        final kg = UnitConversion.loadToKg(lb, imperial);
        expect(kg, lessThanOrEqualTo(1000), reason: '$lb lb');
        expect(
          UnitConversion.entryFromKg(kg, imperial),
          lb,
          reason: '$lb lb stored as $kg kg',
        );
      }
    });

    test('so does every tenth of a pound (a kg load shown, then edited)', () {
      for (var tenths = 0; tenths <= 22046; tenths++) {
        final lb = tenths / 10;
        final kg = UnitConversion.loadToKg(lb, imperial);
        expect(
          UnitConversion.entryFromKg(kg, imperial),
          lb,
          reason: '$lb lb stored as $kg kg',
        );
      }
    });

    test('known values', () {
      expect(UnitConversion.kgFromEntry(100, imperial), 45.36);
      expect(UnitConversion.kgFromEntry(135, imperial), 61.23);
      expect(UnitConversion.kgFromEntry(225, imperial), 102.06);
      expect(UnitConversion.entryFromKg(45.36, imperial), 100);
      expect(UnitConversion.entryFromKg(61.23, imperial), 135);
    });

    test('a whole kg result is an int, as the metric stepper always sent', () {
      expect(UnitConversion.kgFromEntry(0, imperial), isA<int>());
      expect(UnitConversion.kgFromEntry(5, metric), isA<int>());
      expect(UnitConversion.kgFromEntry(5, metric), 5);
      expect(UnitConversion.kgFromEntry(100, imperial), isA<double>());
    });
  });

  group('kg stored -> lb shown -> kg stored (untouched load)', () {
    test('an untouched load is sent back exactly as it was logged', () {
      // 60 kg shows as 132.3 lb, which on its own would store as 60.01 kg.
      expect(UnitConversion.entryFromKg(60, imperial), 132.3);
      expect(UnitConversion.kgFromEntry(132.3, imperial), 60.01);
      expect(UnitConversion.kgFromEntry(132.3, imperial, previousKg: 60), 60);
      for (final kg in <num>[0.5, 2.5, 12.34, 42.5, 60, 100, 180.25, 999.99]) {
        final shown = UnitConversion.entryFromKg(kg, imperial);
        expect(
          UnitConversion.kgFromEntry(shown, imperial, previousKg: kg),
          kg,
          reason: '$kg kg',
        );
      }
    });

    test('a changed load is converted from what the user entered', () {
      expect(
        UnitConversion.kgFromEntry(133.3, imperial, previousKg: 60),
        60.46,
      );
      expect(UnitConversion.kgFromEntry(61, metric, previousKg: 60), 61);
    });

    test('metric shows and sends the logged kg itself', () {
      expect(UnitConversion.entryFromKg(12.34, metric), 12.34);
      expect(
        UnitConversion.kgFromEntry(12.34, metric, previousKg: 12.34),
        12.34,
      );
    });
  });
}
