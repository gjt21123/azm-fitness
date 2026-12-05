import 'dart:convert';

import 'package:azm_app/core/models/data_rights.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:flutter_test/flutter_test.dart';

/// SB3b frontend review of `data-access.v1.md` 1.3.0 ("Consent status") and
/// `rpc-account.v1.md` 1.1.0 (`change_consent`, `delete_training_history`):
/// the documented examples decode, and the status derivation follows the
/// contract's "in force" rule.
void main() {
  Map<String, dynamic> grant({
    required String kind,
    String locale = 'ar',
    bool current = true,
    String acceptedAt = '2026-10-01T08:00:00+00:00',
    List<Map<String, Object>> changes = const <Map<String, Object>>[],
  }) => <String, dynamic>{
    'id': 'c-$kind-$locale-$current',
    'accepted_at': acceptedAt,
    'version': <String, Object>{
      'document_kind': kind,
      'locale': locale,
      'version_label': '2026-08-01',
      'is_current': current,
    },
    'changes': changes,
  };

  test('the contract example of the consent status read decodes', () {
    // data-access 1.3.0, verbatim shape (ids and times filled in).
    final rows = jsonDecode('''
[{"id": "5243063c-0000-4000-8000-000000000001", "accepted_at": "2026-10-22T20:10:05+00:00",
  "version": {"document_kind": "health_notice", "locale": "ar", "version_label": "2026-08-01", "is_current": true},
  "changes": [{"change": "withdrawn", "sequence_number": 1, "changed_at": "2026-10-22T20:29:45.493719+00:00"}]}]
''') as List<dynamic>;
    final grants = rows
        .map((row) => ConsentGrant.fromJson(row as Map<String, dynamic>))
        .toList();
    expect(grants.single.documentKind, LegalDocumentKind.healthNotice);
    expect(grants.single.inForce, isFalse);
    expect(
      grants.single.stateSince,
      DateTime.parse('2026-10-22T20:29:45.493719Z'),
    );
    final status = ConsentOverview(grants).of(LegalDocumentKind.healthNotice);
    expect(status.state, ConsentState.withdrawn);
  });

  test('the latest change decides, whatever order the rows arrive in', () {
    final g = ConsentGrant.fromJson(
      grant(
        kind: 'health_notice',
        changes: <Map<String, Object>>[
          <String, Object>{
            'change': 'withdrawn',
            'sequence_number': 1,
            'changed_at': '2026-10-02T08:00:00Z',
          },
          <String, Object>{
            'change': 'renewed',
            'sequence_number': 2,
            'changed_at': '2026-10-03T08:00:00Z',
          },
        ],
      ),
    );
    expect(g.inForce, isTrue);
    expect(g.stateSince, DateTime.utc(2026, 10, 3, 8));
    final overview = ConsentOverview(<ConsentGrant>[g]);
    expect(overview.recordingTraining, isTrue);
    expect(
      overview.of(LegalDocumentKind.healthNotice).state,
      ConsentState.accepted,
    );
  });

  test('a superseded grant never counts, so the kind reads not accepted', () {
    final overview = ConsentOverview(<ConsentGrant>[
      ConsentGrant.fromJson(grant(kind: 'terms', current: false)),
    ]);
    expect(
      overview.of(LegalDocumentKind.terms).state,
      ConsentState.notAccepted,
    );
    expect(overview.of(LegalDocumentKind.terms).since, isNull);
    expect(overview.recordingTraining, isFalse);
  });

  test('a grant in force in one locale wins over a withdrawn other', () {
    // SB3a-D02: a withdrawal writes one row per in-force grant, but a later
    // renewal renews only one of them.
    final overview = ConsentOverview(<ConsentGrant>[
      ConsentGrant.fromJson(
        grant(
          kind: 'health_notice',
          locale: 'en',
          changes: <Map<String, Object>>[
            <String, Object>{
              'change': 'withdrawn',
              'sequence_number': 1,
              'changed_at': '2026-10-02T08:00:00Z',
            },
          ],
        ),
      ),
      ConsentGrant.fromJson(
        grant(
          kind: 'health_notice',
          changes: <Map<String, Object>>[
            <String, Object>{
              'change': 'withdrawn',
              'sequence_number': 1,
              'changed_at': '2026-10-02T08:00:00Z',
            },
            <String, Object>{
              'change': 'renewed',
              'sequence_number': 2,
              'changed_at': '2026-10-04T08:00:00Z',
            },
          ],
        ),
      ),
    ]);
    final status = overview.of(LegalDocumentKind.healthNotice);
    expect(status.state, ConsentState.accepted);
    expect(status.since, DateTime.utc(2026, 10, 4, 8));
  });

  test('the change_consent examples of rpc-account 1.1.0 decode', () {
    final first = ConsentChangeResult.fromJson(
      jsonDecode(
        '{"change": "withdrawn", "created": true, "deleted": {"sessions": 1, '
        '"enrollments": 1, "body_measurements": 1}, "change_id": "8b301da7", '
        '"changed_at": "2026-10-22T20:29:45.493719+00:00", "consent_id": '
        '"5243063c", "document_kind": "health_notice", "client_change_id": '
        '"5c8107b8"}',
      ) as Map<String, dynamic>,
    );
    expect(first.created, isTrue);
    expect(first.deleted?.sessions, 1);
    expect(first.deleted?.bodyMeasurements, 1);

    final replay = ConsentChangeResult.fromJson(
      jsonDecode(
        '{"change": "withdrawn", "created": false, "deleted": null, '
        '"change_id": "8b301da7", "changed_at": "2026-10-22T20:29:45+00:00", '
        '"client_change_id": "5c8107b8"}',
      ) as Map<String, dynamic>,
    );
    expect(replay.created, isFalse);
    expect(replay.deleted, isNull);

    final noOp = ConsentChangeResult.fromJson(
      jsonDecode(
        '{"change": "renewed", "created": false, "deleted": null, '
        '"change_id": null, "changed_at": null, "client_change_id": "2456f1c2"}',
      ) as Map<String, dynamic>,
    );
    expect(noOp.changeId, isNull);
    expect(noOp.changedAt, isNull);
  });

  test('the delete_training_history counts decode', () {
    final counts = DeletedTrainingRecords.fromJson(
      (jsonDecode(
            '{"deleted": {"sessions": 1, "enrollments": 0, '
            '"body_measurements": 0}}',
          ) as Map<String, dynamic>)['deleted']
          as Map<String, dynamic>,
    );
    expect(counts.sessions, 1);
    expect(counts.enrollments, 0);
  });
}
