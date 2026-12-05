import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/profile.dart';
import '../../features/auth/application/session_controller.dart';

/// The unit system the user chose (`profiles.unit_system`, SR2 / G-23).
///
/// Metric until a profile says otherwise, so a signed-out or not-yet-loaded
/// session never shows pounds by accident. The choice is a **display**
/// choice: storage, the RPCs and the metrics views stay canonical kilograms
/// (AGENTS.md). Every screen that shows a load converts at render time with
/// [UnitConversion].
final unitSystemProvider = Provider<UnitSystem>((ref) {
  return ref.watch(
    sessionControllerProvider.select(
      (session) => session.profile?.unitSystem ?? UnitSystem.metric,
    ),
  );
});

/// kg ⇄ lb for display, with the rounding written down once.
///
/// **Display rule (load and volume):** convert, then round half away from zero
/// to one decimal place, and drop a trailing `.0`. The same rule applies to
/// both systems, so switching the unit never changes how precise a number
/// looks: 60 kg shows `60`, 12.34 kg shows `12.3`, 60 kg in pounds shows
/// `132.3`. Digits stay Latin in both locales, as everywhere else in the app.
///
/// **Stored rule (a load typed in the user's unit):** convert back to kg and
/// round half away from zero to two decimals, the scale of the
/// `numeric(8,2)` column the value lands in (`record_set_logs.load_kg`).
///
/// **Stepper rule (SR2b, the player's load field):** the field counts in the
/// user's unit with a step of 1 (1 kg or 1 lb) from 0 up to the largest whole
/// number that is still a valid `load_kg` (1000 kg, 2204 lb). It starts from
/// [entryFromKg] and is stored with [kgFromEntry]. Every value the stepper can
/// show has at most one decimal, so `lb → kg (2 decimals) → lb (1 decimal)`
/// returns the same number: the 0.005 kg stored rounding is 0.011 lb, far
/// below the 0.05 lb the display keeps. A kg value logged earlier and left
/// untouched is sent back exactly as it was, never re-derived from its pounds.
class UnitConversion {
  const UnitConversion._();

  /// International avoirdupois pound: exactly 0.45359237 kg.
  static const double kilogramsPerPound = 0.45359237;

  static double kgToLb(num kg) => kg / kilogramsPerPound;

  static double lbToKg(num lb) => lb * kilogramsPerPound;

  /// The number to show for [kg] in [system], rounded to one decimal.
  static double displayLoad(num kg, UnitSystem system) {
    final value = switch (system) {
      UnitSystem.metric => kg.toDouble(),
      UnitSystem.imperial => kgToLb(kg),
    };
    return _round(value, 1);
  }

  /// [displayLoad] as text: `60`, `12.3`, `132.3`.
  static String formatLoad(num kg, UnitSystem system) {
    final value = displayLoad(kg, system);
    return value == value.roundToDouble()
        ? value.round().toString()
        : value.toString();
  }

  /// The canonical kg for a load the user entered in [system], rounded to the
  /// two decimals of `numeric(8,2)`.
  static double loadToKg(num entered, UnitSystem system) {
    final kg = switch (system) {
      UnitSystem.metric => entered.toDouble(),
      UnitSystem.imperial => lbToKg(entered),
    };
    return _round(kg, 2);
  }

  /// The step of the load stepper: one kg or one lb.
  static num loadStep(UnitSystem system) => 1;

  /// The largest load the stepper reaches in [system]: the whole number whose
  /// kg is still within the contract's 1000 kg (`rpc-workout-runtime.v1.md`).
  static num loadMax(UnitSystem system) => switch (system) {
    UnitSystem.metric => 1000,
    UnitSystem.imperial => kgToLb(1000).floor(),
  };

  /// The number the load stepper starts from for a stored [kg]: the kg itself
  /// in metric, the one-decimal pounds in imperial.
  static num entryFromKg(num kg, UnitSystem system) => switch (system) {
    UnitSystem.metric => kg,
    UnitSystem.imperial => displayLoad(kg, system),
  };

  /// The `load_kg` to record for a stepper value [entered] in [system].
  ///
  /// When [previousKg] is the load already logged on this set and [entered] is
  /// still what [entryFromKg] showed for it, the user did not change the load:
  /// [previousKg] is returned unchanged, so correcting only the reps of a set
  /// logged in kg does not move its load by a rounding step. Otherwise
  /// [loadToKg].
  static num kgFromEntry(num entered, UnitSystem system, {num? previousKg}) {
    if (previousKg != null &&
        (entryFromKg(previousKg, system) - entered).abs() < 1e-9) {
      return previousKg;
    }
    final kg = loadToKg(entered, system);
    // A whole load stays an int, as the metric stepper always sent it.
    return kg == kg.roundToDouble() ? kg.round() : kg;
  }

  /// Half away from zero, which is what [num.round] does, at [decimals].
  /// `+ 0.0` turns a `-0.0` into `0.0`.
  static double _round(double value, int decimals) {
    var scale = 1.0;
    for (var i = 0; i < decimals; i++) {
      scale *= 10;
    }
    return (value * scale).round() / scale + 0.0;
  }
}
