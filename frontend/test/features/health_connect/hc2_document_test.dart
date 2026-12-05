import 'dart:convert';

import 'package:azm_app/features/health_connect/data/health_connect_store.dart';
import 'package:azm_app/features/health_connect/domain/health_connect_document.dart';
import 'package:flutter_test/flutter_test.dart';

/// HC2 criterion 7 (RFC-0006 A1 §D.1, §Data): the version-2 document, the
/// version-1 migration and the four outbox kinds.
void main() {
  final now = DateTime.utc(2026, 10, 29, 9);

  HealthConnectEntry session(String id, {DateTime? queuedAt}) =>
      HealthConnectEntry(
        clientSessionId: id,
        startedAt: DateTime.utc(2026, 10, 29, 7),
        finishedAt: DateTime.utc(2026, 10, 29, 7, 30),
        activeSeconds: 1500,
        title: 'W',
        queuedAt: queuedAt ?? now,
      );

  HealthConnectBodyEntry body(
    HealthConnectOutboxKind kind, {
    HealthConnectBodyType type = HealthConnectBodyType.weight,
    String date = '2026-10-29',
    int version = 1,
    DateTime? queuedAt,
  }) => HealthConnectBodyEntry(
    kind: kind,
    type: type,
    localDate: date,
    time: now,
    version: version,
    queuedAt: queuedAt ?? now,
    value: 72.35,
  );

  test('a version-1 document migrates: every entry becomes kind session', () {
    final v1 = jsonEncode(<String, Object?>{
      'version': 1,
      'enabled': true,
      'caloriesGranted': true,
      'cancelCount': 0,
      'outbox': <Object?>[session('a').toJson()..remove('kind')],
      'writtenSessionIds': <Object?>['z'],
      'lastSavedAt': now.toIso8601String(),
      'failedNotice': false,
    });
    final read = decodeHealthConnectDocument(v1);
    expect(read.unreadable, isFalse);
    expect(read.document.outbox.single.clientSessionId, 'a');
    expect(read.document.bodyOutbox, isEmpty);
    expect(read.document.changeTokens, isEmpty);
    expect(read.document.importedDays, isEmpty);
    expect(read.document.bodyAsked, isFalse, reason: 'the card shows once');

    final written = jsonDecode(encodeHealthConnectDocument(read.document));
    expect(written['version'], 2);
    expect((written['outbox'] as List).single['kind'], 'session');
  });

  test('version 2 round-trips the four kinds, tokens and imported days', () {
    final document = HealthConnectDocument(
      enabled: true,
      outbox: <HealthConnectEntry>[session('a')],
      bodyOutbox: <HealthConnectBodyEntry>[
        body(HealthConnectOutboxKind.weight),
        body(
          HealthConnectOutboxKind.height,
          type: HealthConnectBodyType.height,
        ),
        body(HealthConnectOutboxKind.delete, date: '2026-10-20'),
      ],
      changeTokens: <HealthConnectBodyType, String>{
        HealthConnectBodyType.weight: 'w-token',
        HealthConnectBodyType.height: 'h-token',
      },
      bodyAsked: true,
    ).withImport('2026-10-28', HealthConnectBodyType.weight, 'rec-1');
    final raw = encodeHealthConnectDocument(document);
    final kinds = (jsonDecode(raw)['outbox'] as List)
        .map((e) => (e as Map)['kind'])
        .toSet();
    expect(kinds, <String>{'session', 'weight', 'height', 'delete'});

    final read = decodeHealthConnectDocument(raw).document;
    expect(read.outbox.single.clientSessionId, 'a');
    expect(read.bodyOutbox.map((e) => e.kind), <HealthConnectOutboxKind>[
      HealthConnectOutboxKind.weight,
      HealthConnectOutboxKind.height,
      HealthConnectOutboxKind.delete,
    ]);
    expect(read.bodyOutbox.first.clientRecordId, 'azm-weight-2026-10-29');
    expect(read.bodyOutbox[1].clientRecordId, 'azm-height-2026-10-29');
    expect(read.changeTokens[HealthConnectBodyType.height], 'h-token');
    expect(read.imported('2026-10-28', HealthConnectBodyType.weight), isTrue);
    expect(read.bodyAsked, isTrue);
  });

  test('a newer save of the day replaces the pending one', () {
    final document = HealthConnectDocument()
        .enqueueBody(body(HealthConnectOutboxKind.weight, version: 1))
        .enqueueBody(body(HealthConnectOutboxKind.weight, version: 2));
    expect(document.bodyOutbox.single.version, 2);
  });

  test('the 50-entry limit counts both kinds and drops the oldest', () {
    var document = HealthConnectDocument();
    for (var i = 0; i < 30; i++) {
      document = document.enqueue(
        session('s$i', queuedAt: now.add(Duration(minutes: i * 2))),
      );
      document = document.enqueueBody(
        body(
          HealthConnectOutboxKind.weight,
          date: '2026-09-${(i + 1).toString().padLeft(2, '0')}',
          queuedAt: now.add(Duration(minutes: i * 2 + 1)),
        ),
      );
    }
    expect(document.outboxLength, maxOutboxEntries);
    expect(document.outbox.first.clientSessionId, 's5');
    expect(document.bodyOutbox.first.localDate, '2026-09-06');
  });

  test('the 30-day lifetime prunes body entries too', () {
    final document = HealthConnectDocument(
      bodyOutbox: <HealthConnectBodyEntry>[
        body(HealthConnectOutboxKind.weight),
      ],
    );
    expect(
      document.pruned(now.add(const Duration(days: 31))).bodyOutbox,
      isEmpty,
    );
  });

  test('the import map keeps the newest 400 days', () {
    var document = HealthConnectDocument();
    final first = DateTime(2025, 1, 1);
    for (var i = 0; i < maxImportedDays + 5; i++) {
      document = document.withImport(
        healthConnectLocalDate(first.add(Duration(days: i))),
        HealthConnectBodyType.weight,
        'r$i',
      );
    }
    expect(document.importedDays, hasLength(maxImportedDays));
    expect(
      document.imported('2025-01-01', HealthConnectBodyType.weight),
      isFalse,
    );
    expect(
      document
          .withoutImport('2025-01-06', HealthConnectBodyType.weight)
          .imported('2025-01-06', HealthConnectBodyType.weight),
      isFalse,
    );
  });

  for (final raw in <String>[
    '{"version":2,"enabled":true,"caloriesGranted":true,"cancelCount":0,'
        '"outbox":[{"kind":"body_fat","type":"weight"}],"writtenSessionIds":[]}',
    '{"version":2,"enabled":true,"caloriesGranted":true,"cancelCount":0,'
        '"outbox":[],"writtenSessionIds":[],"changeTokens":{"bmi":"t"}}',
    '{"version":2,"enabled":true,"caloriesGranted":true,"cancelCount":0,'
        '"outbox":[],"writtenSessionIds":[],"importedDays":{"2026-10-01":7}}',
  ]) {
    test('a malformed version-2 document is unreadable: $raw', () {
      final read = decodeHealthConnectDocument(raw);
      expect(read.unreadable, isTrue);
      expect(read.document.enabled, isFalse);
    });
  }
}
