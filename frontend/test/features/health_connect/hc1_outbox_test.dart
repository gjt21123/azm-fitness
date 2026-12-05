import 'dart:convert';

import 'package:azm_app/features/health_connect/data/health_connect_store.dart';
import 'package:azm_app/features/health_connect/domain/health_connect_document.dart';
import 'package:flutter_test/flutter_test.dart';

/// HC1 criterion 3 (RFC-0006 §E.1): the versioned outbox document.
void main() {
  final now = DateTime.utc(2026, 10, 23, 15);

  HealthConnectEntry entry(String id, {DateTime? queuedAt, int? kcal = 82}) =>
      HealthConnectEntry(
        clientSessionId: id,
        startedAt: DateTime.utc(2026, 10, 23, 14),
        finishedAt: DateTime.utc(2026, 10, 23, 14, 30),
        activeSeconds: 1500,
        title: 'Full body',
        activeKcal: kcal,
        queuedAt: queuedAt ?? now,
      );

  test('round-trips under azm.health_connect.v1 with version 2 (HC2)', () {
    final document = HealthConnectDocument(
      enabled: true,
      caloriesGranted: true,
      outbox: <HealthConnectEntry>[entry('a')],
      writtenSessionIds: <String>['z'],
      lastSavedAt: now,
    );
    final raw = encodeHealthConnectDocument(document);
    expect(SharedPreferencesHealthConnectStore.key, 'azm.health_connect.v1');
    expect(jsonDecode(raw), containsPair('version', 2));
    final read = decodeHealthConnectDocument(raw);
    expect(read.unreadable, isFalse);
    expect(read.document.enabled, isTrue);
    expect(read.document.outbox.single.clientSessionId, 'a');
    expect(read.document.outbox.single.activeKcal, 82);
    expect(read.document.outbox.single.sessionRecordId, 'azm-session-a');
    expect(read.document.outbox.single.caloriesRecordId, 'azm-kcal-a');
    expect(read.document.writtenSessionIds, <String>['z']);
    expect(read.document.lastSavedAt, now);
  });

  test('nothing stored is an empty document, switched off', () {
    final read = decodeHealthConnectDocument(null);
    expect(read.unreadable, isFalse);
    expect(read.document.enabled, isFalse);
    expect(read.document.outbox, isEmpty);
  });

  for (final raw in <String>[
    'not json',
    '{"version":3,"enabled":true}',
    '{"version":1,"enabled":"yes","caloriesGranted":true,"cancelCount":0,'
        '"outbox":[],"writtenSessionIds":[]}',
    '{"version":1,"enabled":true,"caloriesGranted":true,"cancelCount":0,'
        '"outbox":[{"clientSessionId":""}],"writtenSessionIds":[]}',
  ]) {
    test('corrupt or unknown → empty, off and unreadable: $raw', () async {
      final store = InMemoryHealthConnectStore(raw);
      final read = await store.read();
      expect(read.unreadable, isTrue);
      expect(read.document.enabled, isFalse);
      expect(read.document.outbox, isEmpty);
      // Reading never rewrites it (the RFC-0002 §2 rule).
      expect(store.raw, raw);
      expect(store.writeCount, 0);
    });
  }

  test('enqueue keeps the newest 50 and ignores a known session', () {
    var document = HealthConnectDocument(enabled: true);
    for (var i = 0; i < maxOutboxEntries + 3; i++) {
      document = document.enqueue(entry('s$i'));
    }
    expect(document.outbox, hasLength(maxOutboxEntries));
    expect(document.outbox.first.clientSessionId, 's3');
    expect(document.outbox.last.clientSessionId, 's52');
    expect(identical(document.enqueue(entry('s10')), document), isTrue);
    final written = document.markWritten('s10', now);
    expect(identical(written.enqueue(entry('s10')), written), isTrue);
  });

  test('entries older than 30 days are pruned', () {
    final document = HealthConnectDocument(
      outbox: <HealthConnectEntry>[
        entry('old', queuedAt: now.subtract(const Duration(days: 31))),
        entry('edge', queuedAt: now.subtract(const Duration(days: 30))),
        entry('new'),
      ],
    );
    final pruned = document.pruned(now);
    expect(pruned.outbox.map((e) => e.clientSessionId), <String>[
      'edge',
      'new',
    ]);
    expect(identical(pruned.pruned(now), pruned), isTrue);
  });

  test('written ids keep the last 50; a write sets last saved', () {
    var document = HealthConnectDocument(enabled: true);
    for (var i = 0; i < maxWrittenSessionIds + 5; i++) {
      document = document.enqueue(entry('w$i')).markWritten('w$i', now);
    }
    expect(document.writtenSessionIds, hasLength(maxWrittenSessionIds));
    expect(document.writtenSessionIds.first, 'w5');
    expect(document.outbox, isEmpty);
    expect(document.lastSavedAt, now);
  });

  test('an entry is a frozen snapshot of title and calories', () {
    final frozen = entry('a');
    final json = frozen.toJson();
    final back = HealthConnectEntry.fromJson(json);
    expect(back.title, 'Full body');
    expect(back.activeKcal, 82);
    expect(back.withoutCalories().activeKcal, isNull);
    expect(back.withAttempt().attempts, 1);
    expect(back.withAttempt().activeKcal, 82);
  });
}
