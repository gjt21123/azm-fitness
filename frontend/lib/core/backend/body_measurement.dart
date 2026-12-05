/// One `body_measurements` row as data-access 1.5.0 reads and upserts it
/// (RFC-0007 §C.1, BEP1): one row per user and local day, `local_date`
/// derived by the server from `measured_at` in the profile timezone.
///
/// Canonical units as stored: kilograms and metres. The app shows
/// centimetres for height; the conversion lives with the caller.
class BodyMeasurementRow {
  const BodyMeasurementRow({
    required this.id,
    required this.localDate,
    required this.measuredAt,
    this.weightKg,
    this.heightM,
  });

  factory BodyMeasurementRow.fromJson(Map<String, dynamic> json) {
    return BodyMeasurementRow(
      id: json['id'] as String,
      localDate: parseLocalDate(json['local_date'] as String),
      measuredAt: DateTime.parse(json['measured_at'] as String).toUtc(),
      weightKg: (json['weight_kg'] as num?)?.toDouble(),
      heightM: (json['height_m'] as num?)?.toDouble(),
    );
  }

  final String id;

  /// The row's local day, a date-only [DateTime] (no time, local).
  final DateTime localDate;
  final DateTime measuredAt;
  final double? weightKg;
  final double? heightM;

  /// `YYYY-MM-DD` as a date-only local [DateTime].
  static DateTime parseLocalDate(String value) {
    final parts = value.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2].substring(0, 2)),
    );
  }
}

/// `metrics_best_streak()` (metrics 1.2.0, RFC-0007 §C.3): the longest run
/// of the caller's history under the current streak's rule M2, its last
/// day, and the current run, so `bestStreakDays >= currentStreakDays`.
class BestStreak {
  const BestStreak({
    required this.bestStreakDays,
    required this.currentStreakDays,
    required this.asOfDate,
    this.bestEndedOn,
  });

  factory BestStreak.fromJson(Map<String, dynamic> json) {
    return BestStreak(
      bestStreakDays: (json['best_streak_days'] as num).toInt(),
      bestEndedOn: json['best_ended_on'] as String?,
      currentStreakDays: (json['current_streak_days'] as num).toInt(),
      asOfDate: json['as_of_date'] as String,
    );
  }

  final int bestStreakDays;

  /// `YYYY-MM-DD`, null without history.
  final String? bestEndedOn;
  final int currentStreakDays;
  final String asOfDate;
}
