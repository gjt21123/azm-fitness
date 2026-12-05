/// Client models of RFC-0005's data-subject rights (D-042):
/// `contracts/backend/data-access.v1.md` 1.3.0 ("Consent status") and
/// `contracts/backend/rpc-account.v1.md` 1.1.0 (`change_consent`,
/// `delete_training_history`), and the paged export of `data-export.v1.md`
/// 1.1.0. Hand-written like [LegalDocumentVersion]: small,
/// stable shapes that do not earn codegen.
library;

import 'legal_document.dart';

/// `consent_change_kind`.
enum ConsentChangeKind {
  withdrawn,
  renewed;

  static ConsentChangeKind fromWire(String value) {
    switch (value) {
      case 'withdrawn':
        return ConsentChangeKind.withdrawn;
      case 'renewed':
        return ConsentChangeKind.renewed;
      default:
        throw ArgumentError.value(
          value,
          'value',
          'unknown consent_change_kind',
        );
    }
  }

  String get wireName => name;
}

/// One `user_consent_changes` row as the consent status read embeds it.
class ConsentChange {
  const ConsentChange({
    required this.change,
    required this.sequenceNumber,
    required this.changedAt,
  });

  factory ConsentChange.fromJson(Map<String, dynamic> json) {
    return ConsentChange(
      change: ConsentChangeKind.fromWire(json['change'] as String),
      sequenceNumber: (json['sequence_number'] as num).toInt(),
      changedAt: DateTime.parse(json['changed_at'] as String).toUtc(),
    );
  }

  final ConsentChangeKind change;
  final int sequenceNumber;
  final DateTime changedAt;
}

/// One `user_consents` row with its version and change history (the consent
/// status read, data-access 1.3.0).
class ConsentGrant {
  const ConsentGrant({
    required this.id,
    required this.documentKind,
    required this.locale,
    required this.versionLabel,
    required this.isCurrentVersion,
    required this.acceptedAt,
    this.changes = const <ConsentChange>[],
  });

  factory ConsentGrant.fromJson(Map<String, dynamic> json) {
    final version = json['version'] as Map<String, dynamic>;
    final changes = <ConsentChange>[
      for (final row in (json['changes'] as List<dynamic>? ?? <dynamic>[]))
        ConsentChange.fromJson(row as Map<String, dynamic>),
    ]..sort((a, b) => b.sequenceNumber.compareTo(a.sequenceNumber));
    return ConsentGrant(
      id: json['id'] as String,
      documentKind: LegalDocumentKind.fromWire(
        version['document_kind'] as String,
      ),
      locale: version['locale'] as String,
      versionLabel: version['version_label'] as String,
      isCurrentVersion: version['is_current'] as bool,
      acceptedAt: DateTime.parse(json['accepted_at'] as String).toUtc(),
      changes: changes,
    );
  }

  final String id;
  final LegalDocumentKind documentKind;
  final String locale;
  final String versionLabel;
  final bool isCurrentVersion;
  final DateTime acceptedAt;

  /// Latest first (highest `sequence_number`).
  final List<ConsentChange> changes;

  ConsentChange? get latestChange => changes.isEmpty ? null : changes.first;

  /// The contract's "in force": a current version whose latest change, if
  /// any, is `renewed`.
  bool get inForce =>
      isCurrentVersion && latestChange?.change != ConsentChangeKind.withdrawn;

  /// When the grant took its present state: the latest change, else the
  /// acceptance.
  DateTime get stateSince => latestChange?.changedAt ?? acceptedAt;
}

/// What one document's row in Settings shows.
enum ConsentState { accepted, withdrawn, notAccepted }

class DocumentConsentStatus {
  const DocumentConsentStatus({
    required this.kind,
    required this.state,
    this.since,
  });

  final LegalDocumentKind kind;
  final ConsentState state;

  /// The date the row shows; null for [ConsentState.notAccepted].
  final DateTime? since;
}

/// The consent read reduced to one status per document kind.
///
/// Only grants of a current version count (data-access 1.3.0). A kind with an
/// in-force grant is accepted since that grant's latest state; otherwise the
/// newest withdrawn current grant makes it withdrawn; otherwise (none, or only
/// superseded versions) it is not accepted.
class ConsentOverview {
  ConsentOverview(List<ConsentGrant> grants)
    : _byKind = <LegalDocumentKind, DocumentConsentStatus>{
        for (final kind in LegalDocumentKind.values)
          kind: _statusOf(kind, grants),
      };

  final Map<LegalDocumentKind, DocumentConsentStatus> _byKind;

  DocumentConsentStatus of(LegalDocumentKind kind) => _byKind[kind]!;

  /// Whether training is being recorded (the health notice is in force).
  bool get recordingTraining =>
      of(LegalDocumentKind.healthNotice).state == ConsentState.accepted;

  static DocumentConsentStatus _statusOf(
    LegalDocumentKind kind,
    List<ConsentGrant> grants,
  ) {
    final current = grants
        .where((g) => g.documentKind == kind && g.isCurrentVersion)
        .toList();
    final inForce = current.where((g) => g.inForce).toList()
      ..sort((a, b) => b.stateSince.compareTo(a.stateSince));
    if (inForce.isNotEmpty) {
      return DocumentConsentStatus(
        kind: kind,
        state: ConsentState.accepted,
        since: inForce.first.stateSince,
      );
    }
    current.sort((a, b) => b.stateSince.compareTo(a.stateSince));
    if (current.isNotEmpty) {
      return DocumentConsentStatus(
        kind: kind,
        state: ConsentState.withdrawn,
        since: current.first.stateSince,
      );
    }
    return DocumentConsentStatus(kind: kind, state: ConsentState.notAccepted);
  }
}

/// The `deleted` counts of `delete_training_history` and of a first
/// withdrawal.
class DeletedTrainingRecords {
  const DeletedTrainingRecords({
    required this.sessions,
    required this.enrollments,
    required this.bodyMeasurements,
  });

  factory DeletedTrainingRecords.fromJson(Map<String, dynamic> json) {
    int count(String key) => (json[key] as num? ?? 0).toInt();
    return DeletedTrainingRecords(
      sessions: count('sessions'),
      enrollments: count('enrollments'),
      bodyMeasurements: count('body_measurements'),
    );
  }

  final int sessions;
  final int enrollments;
  final int bodyMeasurements;
}

/// The `change_consent` response (rpc-account 1.1.0).
class ConsentChangeResult {
  const ConsentChangeResult({
    required this.clientChangeId,
    required this.change,
    required this.created,
    this.changeId,
    this.changedAt,
    this.deleted,
  });

  factory ConsentChangeResult.fromJson(Map<String, dynamic> json) {
    final deleted = json['deleted'];
    final changedAt = json['changed_at'] as String?;
    return ConsentChangeResult(
      clientChangeId: json['client_change_id'] as String,
      change: ConsentChangeKind.fromWire(json['change'] as String),
      created: json['created'] as bool,
      changeId: json['change_id'] as String?,
      changedAt: changedAt == null ? null : DateTime.parse(changedAt).toUtc(),
      deleted: deleted is Map<String, dynamic>
          ? DeletedTrainingRecords.fromJson(deleted)
          : null,
    );
  }

  final String clientChangeId;
  final ConsentChangeKind change;

  /// False for a replay or an already-in-force renewal (no write).
  final bool created;

  /// Null for a no-op renewal and for a renewal that inserted a new grant.
  final String? changeId;
  final DateTime? changedAt;

  /// The destroyed counts on a first withdrawal; null otherwise.
  final DeletedTrainingRecords? deleted;
}

/// The ten sections of `data-export.v1.md` 1.1.0, in contract order: the
/// first call of a paged export names them all.
const List<String> dataExportSections = <String>[
  'account',
  'profile',
  'goals',
  'equipment',
  'consents',
  'body_measurements',
  'entitlements',
  'enrollments',
  'workout_sessions',
  'export_requests',
  // data-export 1.3.0 (RFC-0008 §B.6): the user's custom workout definitions,
  // last in the section order (CW1a-D07).
  'custom_workouts',
];

/// The section a paged export's later calls name (`data-export.v1.md` 1.1.0,
/// "Session pages").
const String dataExportSessionsSection = 'workout_sessions';

/// One answer of the paged `export_my_data` (`data-export.v1.md` 1.1.0): the
/// envelope and the requested sections, without `page`, plus the cursor of
/// the next `workout_sessions` page.
class DataExportPage {
  const DataExportPage({required this.body, this.nextAfterSessionId});

  factory DataExportPage.fromJson(Map<String, Object?> json) {
    final page = json['page'];
    return DataExportPage(
      body: Map<String, Object?>.of(json)..remove('page'),
      nextAfterSessionId: page is Map
          ? page['next_after_session_id'] as String?
          : null,
    );
  }

  /// The answer without `page`.
  final Map<String, Object?> body;

  /// `page.next_after_session_id`: null once the last session page arrived.
  final String? nextAfterSessionId;

  /// This page's `workout_sessions`; empty when the section was not asked.
  List<Object?> get sessions =>
      body[dataExportSessionsSection] as List<Object?>? ?? const <Object?>[];
}
