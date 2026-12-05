/// `public.adjustment_source` (data-access 1.2.0, "Client-visible enum
/// values"): why a difficulty row was written. Recorded only.
enum AdjustmentSource {
  userChoice('user_choice'),
  undo('undo'),
  suggestion('suggestion');

  const AdjustmentSource(this.wireName);

  final String wireName;

  /// An unknown value reads as [userChoice]: the source never changes what
  /// the client does, except that only a non-undo row offers "Undo".
  static AdjustmentSource fromWire(Object? value) {
    for (final source in AdjustmentSource.values) {
      if (source.wireName == value) return source;
    }
    return AdjustmentSource.userChoice;
  }
}

/// One `program_enrollment_adjustments` row, from the current-level read
/// (data-access 1.2.0, "Current level and history") or from
/// `adjust_program_difficulty` (rpc-workout-runtime 1.2.0). The newest row
/// is the enrolment's level; no row means level 0, "as designed".
class EnrollmentAdjustment {
  const EnrollmentAdjustment({
    required this.id,
    required this.sequenceNumber,
    required this.level,
    required this.previousLevel,
    required this.source,
    required this.ruleVersion,
    required this.createdAt,
    this.created,
  });

  /// Both shapes: the read's `id` and the RPC's `adjustment_id`.
  factory EnrollmentAdjustment.fromJson(Map<String, dynamic> json) =>
      EnrollmentAdjustment(
        id: (json['adjustment_id'] ?? json['id']) as String,
        sequenceNumber: (json['sequence_number'] as num).toInt(),
        level: (json['level'] as num).toInt(),
        previousLevel: (json['previous_level'] as num).toInt(),
        source: AdjustmentSource.fromWire(json['source']),
        ruleVersion: (json['rule_version'] as num).toInt(),
        createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
        created: json['created'] as bool?,
      );

  final String id;
  final int sequenceNumber;

  /// `-2`..`2`.
  final int level;

  /// The level before this row: what "Undo last change" sends back.
  final int previousLevel;
  final AdjustmentSource source;
  final int ruleVersion;
  final DateTime createdAt;

  /// The RPC's `created` (false on an idempotent replay); null on a read.
  final bool? created;
}
