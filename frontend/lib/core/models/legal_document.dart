/// A current `legal_document_versions` row (data access contract v1).
///
/// One of the four kinds `terms`, `privacy`, `health_notice` and
/// `age_eligibility` (`docs/architecture/DATA_MODEL.md`, `legal_document_kind`).
/// Hand-written for the same reason as [Goal]/[EquipmentOption]: a small,
/// stable shape that does not earn codegen.
///
/// The contract exposes only metadata columns here — no rendered body. The
/// title/summary shown to the user come from
/// `features/onboarding/domain/legal_document_copy.dart`, bundled client
/// copy keyed by [documentKind] and locale, kept deliberately separate so
/// this model matches the real table shape and a live read never needs a
/// column the contract does not have.
library;

enum LegalDocumentKind {
  terms,
  privacy,
  healthNotice,
  ageEligibility;

  static LegalDocumentKind fromWire(String value) {
    switch (value) {
      case 'terms':
        return LegalDocumentKind.terms;
      case 'privacy':
        return LegalDocumentKind.privacy;
      case 'health_notice':
        return LegalDocumentKind.healthNotice;
      case 'age_eligibility':
        return LegalDocumentKind.ageEligibility;
      default:
        throw ArgumentError.value(
          value,
          'value',
          'unknown legal_document_kind',
        );
    }
  }

  String get wireName {
    switch (this) {
      case LegalDocumentKind.terms:
        return 'terms';
      case LegalDocumentKind.privacy:
        return 'privacy';
      case LegalDocumentKind.healthNotice:
        return 'health_notice';
      case LegalDocumentKind.ageEligibility:
        return 'age_eligibility';
    }
  }
}

class LegalDocumentVersion {
  const LegalDocumentVersion({
    required this.id,
    required this.documentKind,
    required this.locale,
    required this.versionLabel,
    required this.isCurrent,
  });

  factory LegalDocumentVersion.fromJson(Map<String, dynamic> json) {
    return LegalDocumentVersion(
      id: json['id'] as String,
      documentKind: LegalDocumentKind.fromWire(json['document_kind'] as String),
      locale: json['locale'] as String,
      versionLabel: json['version_label'] as String,
      isCurrent: json['is_current'] as bool,
    );
  }

  final String id;
  final LegalDocumentKind documentKind;
  final String locale;
  final String versionLabel;
  final bool isCurrent;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'document_kind': documentKind.wireName,
    'locale': locale,
    'version_label': versionLabel,
    'is_current': isCurrent,
  };
}
