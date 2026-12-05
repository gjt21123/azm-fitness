/// The calorie estimate of RFC-0006 §B.4 (accepted, D-047): one pure
/// function, shared by the result screen (RP3), AZM's history and Health
/// Connect (HC1), so no surface shows a different number.
///
/// ```text
/// activeKcal = round( (MET − 1) × weightKg × activeSeconds / 3600 )
/// ```
///
/// MET 3.8 is the 2024 Adult Compendium's code 02022 (moderate
/// calisthenics); subtracting 1 MET gives the net, BMR-free figure. The
/// weight must be one the user entered: there is no default weight and no
/// estimate from anything else, so without it there is no number (null).
/// A result below 1 kcal is null too, and the record's 10 000 kcal ceiling
/// clamps it defensively.
abstract final class CalorieEstimate {
  static const double met = 3.8;
  static const int maxKcal = 10000;

  static int? activeKcal({
    required double? weightKg,
    required int activeSeconds,
  }) {
    if (weightKg == null || weightKg <= 0 || activeSeconds <= 0) return null;
    final kcal = ((met - 1) * weightKg * activeSeconds / 3600).round();
    if (kcal < 1) return null;
    return kcal > maxKcal ? maxKcal : kcal;
  }
}
