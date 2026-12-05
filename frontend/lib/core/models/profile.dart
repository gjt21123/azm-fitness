import 'package:json_annotation/json_annotation.dart';

part 'profile.g.dart';

/// `unit_system` on `profiles`. Stored values stay canonical (kg, m, s); the
/// app converts only for display.
enum UnitSystem {
  @JsonValue('metric')
  metric,
  @JsonValue('imperial')
  imperial,
}

enum FitnessLevel {
  @JsonValue('beginner')
  beginner,
  @JsonValue('intermediate')
  intermediate,
  @JsonValue('advanced')
  advanced,
}

/// The caller's own `profiles` row (data access contract v1).
@JsonSerializable(fieldRename: FieldRename.snake, explicitToJson: true)
class Profile {
  const Profile({
    required this.userId,
    required this.locale,
    required this.timezone,
    required this.unitSystem,
    this.displayName,
    this.fitnessLevel,
    this.trainingDaysPerWeek,
    this.preferredSessionDurationSeconds,
    this.onboardingCompletedAt,
    this.createdAt,
    this.updatedAt,
    this.weekStartsOn,
  });

  factory Profile.fromJson(Map<String, dynamic> json) =>
      _$ProfileFromJson(json);

  final String userId;
  final String? displayName;

  /// `ar` or `en`.
  final String locale;

  /// IANA zone; the app renders instants in it.
  final String timezone;
  final UnitSystem unitSystem;
  final FitnessLevel? fitnessLevel;
  final int? trainingDaysPerWeek;
  final int? preferredSessionDurationSeconds;

  /// Server-set on the first transition and never cleared by the client.
  final DateTime? onboardingCompletedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// `week_starts_on` (data-access 1.5.0, RFC-0007 §C.2): the first day of
  /// the week, ISO 1 = Monday … 7 = Sunday, the same numbering as Dart's
  /// `DateTime.weekday`. The server defaults it to 1; null only for a read
  /// that predates the column.
  @JsonKey(includeIfNull: false)
  final int? weekStartsOn;

  bool get isOnboarded => onboardingCompletedAt != null;

  Map<String, dynamic> toJson() => _$ProfileToJson(this);
}
