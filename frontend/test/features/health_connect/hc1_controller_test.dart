import 'package:azm_app/features/health_connect/application/health_connect_controller.dart';
import 'package:azm_app/features/health_connect/data/health_connect_port.dart';
import 'package:azm_app/features/health_connect/data/health_connect_store.dart';
import 'package:azm_app/features/health_connect/domain/health_connect_document.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/domain/calorie_estimate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_health_connect_port.dart';

/// HC1 criteria 2, 4, 5, 7, 8 (controller side) and 9 (RFC-0006 §B.4, §C.3,
/// §D, §E.2, §F), all against the fake port.
void main() {
  late FakeHealthConnectPort port;
  late InMemoryHealthConnectStore store;
  late ProviderContainer container;
  late DateTime now;

  ProviderContainer build({bool flag = true, double? weightKg = 70}) {
    final created = ProviderContainer(
      overrides: healthConnectOverrides(
        port: port,
        store: store,
        flag: flag,
        weightKg: weightKg,
        now: () => now,
      ),
    );
    addTearDown(created.dispose);
    return created;
  }

  HealthConnectController controller() =>
      container.read(healthConnectControllerProvider.notifier);
  HealthConnectState state() => container.read(healthConnectControllerProvider);

  /// A connected phone: the switch on and both permissions held.
  Future<void> connect() async {
    port.granted = Set<String>.of(HealthConnectPermissions.all);
    store.raw = encodeHealthConnectDocument(
      HealthConnectDocument(enabled: true, caloriesGranted: true),
    );
    await controller().start();
  }

  setUp(() {
    now = hcTestNow;
    port = FakeHealthConnectPort();
    store = InMemoryHealthConnectStore();
    container = build();
  });

  group('the calorie estimate (§B.4, criterion 2)', () {
    test('the entry carries the same number as the result screen', () async {
      await connect();
      await controller().recordCompletion(hcWorkout());
      expect(
        port.calories['azm-kcal-cs-1'],
        CalorieEstimate.activeKcal(weightKg: 70, activeSeconds: 1500),
      );
      expect(port.calories['azm-kcal-cs-1'], 82);
    });

    test('no weight → the session alone, never a guessed calorie', () async {
      container = build(weightKg: null);
      await connect();
      await controller().recordCompletion(hcWorkout());
      expect(port.sessions.keys, <String>['azm-session-cs-1']);
      expect(port.calories, isEmpty);
    });
  });

  group('the enqueue rule (§D.2, criterion 4)', () {
    test('a confirmed completion is written once', () async {
      await connect();
      await controller().recordCompletion(hcWorkout());
      await controller().recordCompletion(hcWorkout());
      expect(port.writeCount, 1);
      final written = port.sessions['azm-session-cs-1']!;
      expect(written.title, 'Full body · Day 3');
      expect(written.startedAt, DateTime.utc(2026, 10, 23, 15, 2, 11));
      expect(written.finishedAt, DateTime.utc(2026, 10, 23, 15, 31, 40));
      expect(state().document.writtenSessionIds, <String>['cs-1']);
      expect(state().document.outbox, isEmpty);
      expect(state().row, HealthConnectRowState.on);
    });

    test('a zero-set end (abandoned, D-033) writes nothing', () async {
      await connect();
      await controller().recordCompletion(
        hcWorkout(phase: WorkoutPhase.abandoned),
      );
      expect(port.writeCount, 0);
      expect(state().document.outbox, isEmpty);
    });

    test('an abandon writes nothing', () async {
      await connect();
      await controller().recordCompletion(
        hcWorkout(phase: WorkoutPhase.abandoned, sync: WorkoutSyncState.synced),
      );
      expect(port.writeCount, 0);
    });

    test('a session the server closed elsewhere writes nothing', () async {
      await connect();
      await controller().recordCompletion(hcWorkout(closedByServer: true));
      expect(port.writeCount, 0);
    });

    test('an offline completion waits for the server confirmation', () async {
      await connect();
      await controller().recordCompletion(
        hcWorkout(sync: WorkoutSyncState.syncPending),
      );
      await controller().recordCompletion(
        hcWorkout(sync: WorkoutSyncState.syncFailed),
      );
      expect(port.writeCount, 0);
      expect(state().document.outbox, isEmpty);
      await controller().recordCompletion(hcWorkout());
      expect(port.writeCount, 1);
    });

    test('the switch off writes nothing', () async {
      port.granted = Set<String>.of(HealthConnectPermissions.all);
      await controller().start();
      await controller().recordCompletion(hcWorkout());
      expect(port.writeCount, 0);
      expect(store.raw, isNull);
    });

    test('the exercise permission missing writes nothing', () async {
      await connect();
      port.granted = <String>{HealthConnectPermissions.calories};
      await controller().recordCompletion(hcWorkout());
      expect(port.writeCount, 0);
      expect(state().document.outbox, isEmpty);
      expect(state().row, HealthConnectRowState.revoked);
    });

    test('an untitled workout uses the ARB fallback title', () async {
      await connect();
      await controller().recordCompletion(hcWorkout(title: null));
      expect(port.sessions['azm-session-cs-1']!.title, isNotEmpty);
    });

    test('the flag off makes every trigger a no-op', () async {
      container = build(flag: false);
      port.granted = Set<String>.of(HealthConnectPermissions.all);
      store.raw = encodeHealthConnectDocument(
        HealthConnectDocument(enabled: true, caloriesGranted: true),
      );
      await controller().start();
      await controller().recordCompletion(hcWorkout());
      expect(port.writeCount, 0);
      expect(state().row, HealthConnectRowState.loading);
    });

    test('the flag off: the deletion hooks touch nothing', () async {
      container = build(flag: false);
      port.granted = Set<String>.of(HealthConnectPermissions.all);
      expect(
        await controller().afterTrainingReset(removeRecords: true),
        HealthConnectRemoval.notConnected,
      );
      expect(
        await controller().afterHealthNoticeWithdrawn(removeRecords: true),
        HealthConnectRemoval.notConnected,
      );
      expect(
        await controller().afterAccountDeletion(removeRecords: true),
        HealthConnectRemoval.notConnected,
      );
      expect(store.writeCount, 0);
      expect(port.deleteCount + port.revokeCount, 0);
    });
  });

  group('the drain (§E.2, criterion 5)', () {
    Future<void> queue(List<String> ids) async {
      await connect();
      port.granted = <String>{};
      // Queued while the permission was held, then revoked.
      var document = state().document;
      for (final id in ids) {
        document = document.enqueue(
          HealthConnectEntry(
            clientSessionId: id,
            startedAt: DateTime.utc(2026, 10, 23, 14),
            finishedAt: DateTime.utc(2026, 10, 23, 14, 30),
            activeSeconds: 1500,
            title: 'W $id',
            activeKcal: 82,
            queuedAt: now,
          ),
        );
      }
      store.raw = encodeHealthConnectDocument(document);
      container = build();
      await controller().start();
    }

    test('success writes every entry, serially, oldest first', () async {
      await queue(<String>['a', 'b', 'c']);
      expect(state().row, HealthConnectRowState.revoked);
      expect(state().document.outbox, hasLength(3));
      port.granted = Set<String>.of(HealthConnectPermissions.all);
      await Future.wait(<Future<void>>[
        controller().refresh(),
        controller().refresh(),
      ]);
      expect(port.sessions.keys, <String>[
        'azm-session-a',
        'azm-session-b',
        'azm-session-c',
      ]);
      expect(port.writeCount, 3);
      expect(port.maxInFlight, 1);
      expect(state().document.outbox, isEmpty);
      expect(state().document.lastSavedAt, now);
    });

    test('SecurityException stops the drain and keeps the entries', () async {
      await queue(<String>['a', 'b']);
      port
        ..granted = Set<String>.of(HealthConnectPermissions.all)
        ..writeFailures.add(HealthConnectFailureKind.permission);
      await controller().refresh();
      expect(port.writeCount, 1);
      expect(state().document.outbox, hasLength(2));
      expect(state().row, HealthConnectRowState.revoked);
    });

    test('unavailable stops the drain and keeps the entries', () async {
      await queue(<String>['a']);
      port
        ..granted = Set<String>.of(HealthConnectPermissions.all)
        ..writeFailures.add(HealthConnectFailureKind.unavailable);
      await controller().refresh();
      expect(state().document.outbox, hasLength(1));
    });

    test('five transient failures drop the entry with one notice', () async {
      await queue(<String>['a']);
      port.granted = Set<String>.of(HealthConnectPermissions.all);
      for (var i = 1; i <= maxWriteAttempts; i++) {
        port.writeFailures.add(HealthConnectFailureKind.transient);
        await controller().refresh();
        if (i < maxWriteAttempts) {
          expect(state().document.outbox.single.attempts, i);
          expect(state().document.failedNotice, isFalse);
        }
      }
      expect(state().document.outbox, isEmpty);
      expect(state().document.failedNotice, isTrue);
      expect(state().row, HealthConnectRowState.writeFailed);
      await controller().dismissFailure();
      expect(state().document.failedNotice, isFalse);
      expect(state().row, HealthConnectRowState.on);
    });

    test('calories revoked → the session alone', () async {
      await queue(<String>['a']);
      port.granted = <String>{HealthConnectPermissions.exercise};
      await controller().refresh();
      expect(port.sessions.keys, <String>['azm-session-a']);
      expect(port.calories, isEmpty);
      expect(state().row, HealthConnectRowState.onWithoutCalories);
    });

    test('an entry older than 30 days is dropped unwritten', () async {
      await queue(<String>['a']);
      now = now.add(const Duration(days: 31));
      port.granted = Set<String>.of(HealthConnectPermissions.all);
      await controller().refresh();
      expect(port.writeCount, 0);
      expect(state().document.outbox, isEmpty);
    });

    test('a replay is an upsert: one record per id', () async {
      await connect();
      await controller().recordCompletion(hcWorkout());
      // A crash between the write and the outbox update: the same entry
      // comes back and is written again with the same client record id.
      store.raw = encodeHealthConnectDocument(
        HealthConnectDocument(enabled: true, caloriesGranted: true),
      );
      container = build();
      await controller().start();
      await controller().recordCompletion(hcWorkout());
      expect(port.writeCount, 2);
      expect(port.sessions, hasLength(1));
      expect(port.calories, hasLength(1));
    });

    test('a corrupt document is never drained or overwritten', () async {
      store.raw = 'corrupt';
      port.granted = Set<String>.of(HealthConnectPermissions.all);
      await controller().start();
      await controller().recordCompletion(hcWorkout());
      expect(state().unreadable, isTrue);
      expect(state().row, HealthConnectRowState.off);
      expect(port.writeCount, 0);
      expect(store.raw, 'corrupt');
    });
  });

  group('the permission flow (§C.3, criterion 7)', () {
    setUp(() async {
      await controller().start();
    });

    test('off → the explanation comes first, nothing requested', () async {
      expect(state().row, HealthConnectRowState.off);
      expect(
        await controller().enable(explained: false),
        HealthConnectEnableResult.needsExplanation,
      );
      expect(port.requestCount, 0);
    });

    test('both granted → on', () async {
      expect(
        await controller().enable(explained: true),
        HealthConnectEnableResult.enabled,
      );
      expect(state().row, HealthConnectRowState.on);
      expect(state().document.enabled, isTrue);
      expect(store.document.enabled, isTrue);
    });

    test('exercise only → on, calories not shared', () async {
      port.grantOnRequest = <String>{HealthConnectPermissions.exercise};
      await controller().enable(explained: true);
      expect(state().row, HealthConnectRowState.onWithoutCalories);
    });

    test('calories only is useless: the switch stays off', () async {
      port.grantOnRequest = <String>{HealthConnectPermissions.calories};
      expect(
        await controller().enable(explained: true),
        HealthConnectEnableResult.denied,
      );
      expect(state().row, HealthConnectRowState.off);
    });

    test('cancelled twice → Health Connect settings, never a third '
        'request', () async {
      port.grantOnRequest = <String>{};
      await controller().enable(explained: true);
      expect(state().row, HealthConnectRowState.off);
      await controller().enable(explained: true);
      expect(state().row, HealthConnectRowState.cancelledTwice);
      expect(
        await controller().enable(explained: true),
        HealthConnectEnableResult.openedHealthConnect,
      );
      expect(port.requestCount, 2);
      expect(port.openHealthConnectCount, 1);
    });

    test('install or update needed → the Play Store page', () async {
      port.availabilityValue = HealthConnectAvailability.updateRequired;
      await controller().refresh();
      expect(state().row, HealthConnectRowState.installOrUpdate);
      expect(
        await controller().enable(explained: true),
        HealthConnectEnableResult.openedPlayStore,
      );
      expect(port.openPlayStoreCount, 1);
      expect(port.requestCount, 0);
    });

    test('unavailable hides the row', () async {
      port.availabilityValue = HealthConnectAvailability.unavailable;
      await controller().refresh();
      expect(state().row, HealthConnectRowState.hidden);
    });

    test('revoked at resume → the revoked state, no nagging', () async {
      await controller().enable(explained: true);
      port.granted = <String>{};
      await controller().refresh();
      expect(state().row, HealthConnectRowState.revoked);
      expect(port.requestCount, 1);
    });

    test('Disconnect revokes all permissions and clears the outbox', () async {
      await controller().enable(explained: true);
      final pending = state().document.enqueue(
        HealthConnectEntry(
          clientSessionId: 'p',
          startedAt: DateTime.utc(2026, 10, 23, 14),
          finishedAt: DateTime.utc(2026, 10, 23, 14, 30),
          activeSeconds: 1500,
          title: 'P',
          queuedAt: now,
        ),
      );
      store.raw = encodeHealthConnectDocument(pending);
      final removal = await controller().disconnect(removeRecords: false);
      expect(removal, HealthConnectRemoval.kept);
      expect(port.revokeCount, 1);
      expect(port.deleteCount, 0);
      expect(store.document.enabled, isFalse);
      expect(store.document.outbox, isEmpty);
    });

    test('Disconnect with removal deletes before revoking', () async {
      await controller().enable(explained: true);
      await controller().recordCompletion(hcWorkout());
      expect(port.sessions, hasLength(1));
      final removal = await controller().disconnect(removeRecords: true);
      expect(removal, HealthConnectRemoval.removed);
      expect(port.sessions, isEmpty);
      expect(port.foreignRecords, 1);
      expect(port.revokeCount, 1);
    });
  });

  group('deletion, reset, withdrawal and sign-out (§F, criteria 8–9)', () {
    test('account deletion: removal when ticked, then revoke', () async {
      await connect();
      await controller().recordCompletion(hcWorkout());
      expect(state().offersRemoval, isTrue);
      final removal = await controller().afterAccountDeletion(
        removeRecords: true,
      );
      expect(removal, HealthConnectRemoval.removed);
      expect(port.sessions, isEmpty);
      expect(port.revokeCount, 1);
      expect(store.raw, isNull);
    });

    test(
      'account deletion unticked keeps the records, still revokes',
      () async {
        await connect();
        await controller().recordCompletion(hcWorkout());
        final removal = await controller().afterAccountDeletion(
          removeRecords: false,
        );
        expect(removal, HealthConnectRemoval.kept);
        expect(port.sessions, hasLength(1));
        expect(port.deleteCount, 0);
        expect(port.revokeCount, 1);
      },
    );

    test('a failed removal is reported, never thrown', () async {
      await connect();
      port.deleteFailure = HealthConnectFailureKind.transient;
      final removal = await controller().afterAccountDeletion(
        removeRecords: true,
      );
      expect(removal, HealthConnectRemoval.failed);
      expect(port.revokeCount, 1);
    });

    test('not connected: nothing is offered or touched', () async {
      await controller().start();
      expect(state().offersRemoval, isFalse);
      final removal = await controller().afterAccountDeletion(
        removeRecords: true,
      );
      expect(removal, HealthConnectRemoval.notConnected);
      expect(port.deleteCount, 0);
      expect(port.revokeCount, 0);
    });

    test('reset keeps the switch on and empties the outbox', () async {
      await connect();
      port.writeFailures.add(HealthConnectFailureKind.transient);
      await controller().recordCompletion(hcWorkout());
      expect(state().document.outbox, hasLength(1));
      final removal = await controller().afterTrainingReset(
        removeRecords: false,
      );
      expect(removal, HealthConnectRemoval.kept);
      expect(state().document.enabled, isTrue);
      expect(state().document.outbox, isEmpty);
      expect(port.revokeCount, 0);
    });

    test('withdrawal turns the switch off, clears and revokes', () async {
      await connect();
      await controller().recordCompletion(hcWorkout());
      final removal = await controller().afterHealthNoticeWithdrawn(
        removeRecords: true,
      );
      expect(removal, HealthConnectRemoval.removed);
      expect(store.document.enabled, isFalse);
      expect(port.revokeCount, 1);
      expect(state().row, HealthConnectRowState.off);
    });

    test('sign-out switches off and clears without revoking (§F.4)', () async {
      await connect();
      port.writeFailures.add(HealthConnectFailureKind.transient);
      await controller().recordCompletion(hcWorkout());
      expect(state().document.outbox, hasLength(1));
      await controller().signOut();
      expect(store.raw, isNull);
      expect(state().document.enabled, isFalse);
      expect(state().document.outbox, isEmpty);
      expect(port.revokeCount, 0);
      expect(port.deleteCount, 0);
      // TM-39: the next account's completion is not written.
      await controller().recordCompletion(hcWorkout(clientSessionId: 'cs-2'));
      expect(port.sessions.keys, isNot(contains('azm-session-cs-2')));
    });
  });
}
