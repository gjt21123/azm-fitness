import 'dart:convert';

import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/backend/azm_backend.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/health_connect/application/health_connect_controller.dart';
import 'package:azm_app/features/health_connect/data/health_connect_port.dart';
import 'package:azm_app/features/health_connect/data/health_connect_store.dart';
import 'package:azm_app/features/health_connect/domain/health_connect_document.dart';
import 'package:azm_app/features/programs/application/progress_reset.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/body_metrics_store.dart';
import 'package:azm_app/features/workout/domain/body_metrics.dart' as device;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_health_connect_port.dart';

/// HC2 criteria 1–9 (RFC-0006 A1 §C–§F, D-057), controller side, all against
/// the fake port and an in-memory import sink.
void main() {
  late FakeHealthConnectPort port;
  late InMemoryHealthConnectStore store;
  late FakeBodyImportSink sink;
  late ProviderContainer container;
  late DateTime now;

  const weight = HealthConnectBodyType.weight;
  const height = HealthConnectBodyType.height;

  /// Local calendar days relative to the test clock.
  DateTime day(int offset) {
    final local = now.toLocal();
    return DateTime(local.year, local.month, local.day + offset);
  }

  /// A local instant on [offset]'s day.
  DateTime at(int offset, {int hour = 7, int minute = 0}) {
    final d = day(offset);
    return DateTime(d.year, d.month, d.day, hour, minute);
  }

  String date(int offset) => healthConnectLocalDate(day(offset));

  ProviderContainer build({
    List<Override> extra = const <Override>[],
    bool withSink = true,
  }) {
    final created = ProviderContainer(
      overrides: <Override>[
        ...healthConnectOverrides(
          port: port,
          store: store,
          weightKg: 70,
          now: () => now,
          sink: sink,
        ),
        if (!withSink) bodyMetricsImportSinkProvider.overrideWithValue(null),
        ...extra,
      ],
    );
    addTearDown(created.dispose);
    return created;
  }

  HealthConnectController controller() =>
      container.read(healthConnectControllerProvider.notifier);
  HealthConnectState state() => container.read(healthConnectControllerProvider);
  HealthConnectDocument document() => state().document;

  /// The switch on with [granted] (all six by default).
  Future<void> connect({Set<String>? granted}) async {
    port.granted = Set<String>.of(granted ?? HealthConnectPermissions.all);
    store.raw = encodeHealthConnectDocument(
      HealthConnectDocument(
        enabled: true,
        caloriesGranted: true,
        bodyAsked: true,
      ),
    );
    await controller().start();
  }

  BodyMetricSave save({
    BodyMetricKind kind = BodyMetricKind.weight,
    required DateTime forDay,
    required double value,
    DateTime? savedAt,
  }) => BodyMetricSave(
    kind: kind,
    day: forDay,
    value: value,
    savedAt: (savedAt ?? now).toUtc(),
  );

  setUp(() {
    now = hcTestNow;
    port = FakeHealthConnectPort();
    store = InMemoryHealthConnectStore();
    sink = FakeBodyImportSink();
    container = build();
  });

  group('reads with change tokens (§C.3, criterion 2)', () {
    test('the first read imports the default window and keeps one token '
        'per type', () async {
      port
        ..addForeign(weight, time: at(-2), value: 80.4)
        ..addForeign(weight, time: at(-40), value: 90)
        ..addForeign(height, time: at(-3), value: 1.78);
      await connect();

      expect(port.readCount, 2);
      expect(sink.importedWeights.map((e) => e.kg), <double>[80.4]);
      expect(sink.importedHeights.single.cm, closeTo(178, 0.001));
      expect(document().changeTokens.keys, <HealthConnectBodyType>{
        weight,
        height,
      });
      expect(document().imported(date(-2), weight), isTrue);
      expect(document().imported(date(-3), height), isTrue);
    });

    test('later reads page through the changes and save the token only '
        'after a page was applied', () async {
      await connect();
      final first = document().changeTokens[weight];
      port
        ..changesPageSize = 1
        ..addForeign(weight, time: at(-2), value: 80.4)
        ..addForeign(weight, time: at(-1), value: 80.1);
      sink.failNextImport = StateError('offline');

      await controller().refresh();
      // Page one failed: the token did not move, nothing is lost.
      expect(document().changeTokens[weight], first);
      expect(sink.importedWeights, isEmpty);

      await controller().refresh();
      expect(sink.importedWeights.map((e) => e.kg), <double>[80.4, 80.1]);
      expect(document().changeTokens[weight], 'weight:2');
      expect(port.readCount, 2, reason: 'no second first-read');
    });

    test('an expired token runs the first read again', () async {
      await connect();
      port
        ..expiredTokens.add(document().changeTokens[weight]!)
        ..addForeign(weight, time: at(-1), value: 79.9);
      await controller().refresh();
      expect(port.readCount, 3);
      expect(sink.importedWeights.single.kg, 79.9);
      expect(document().changeTokens[weight], 'weight:1');
    });

    test('the Report import is throttled; app resume is not', () async {
      await connect();
      final before = port.changesCount;
      await controller().importBody();
      expect(port.changesCount, before, reason: 'the start just read');
      now = now.add(bodyImportThrottle);
      await controller().importBody();
      expect(port.changesCount, before + 2);
      await controller().refresh();
      expect(port.changesCount, before + 4);
    });

    test('a type without its read permission is never read', () async {
      port.addForeign(height, time: at(-1), value: 1.7);
      await connect(
        granted: <String>{
          HealthConnectPermissions.exercise,
          HealthConnectPermissions.readWeight,
        },
      );
      expect(port.readCount, 1);
      expect(sink.importedHeights, isEmpty);
      expect(document().changeTokens.keys, <HealthConnectBodyType>{weight});
    });
  });

  group('origin filter and day rule (§C.4, §E.2, criterion 3)', () {
    test("AZM's own records are dropped, every other origin is kept", () async {
      port
        ..addForeign(weight, time: at(-1), value: 75, origin: azmApplicationId)
        ..addForeign(weight, time: at(-2), value: 76, origin: 'com.watch');
      await connect();
      expect(sink.importedWeights.map((e) => e.kg), <double>[76]);
    });

    test('a day AZM typed keeps its value', () async {
      sink.weights[day(-1)] = 70;
      port.addForeign(weight, time: at(-1), value: 82);
      await connect();
      expect(sink.importedWeights, isEmpty);
      expect(sink.weights[day(-1)], 70);
    });

    test('an imported day is replaced by a later import', () async {
      port.addForeign(weight, time: at(-1), value: 82);
      await connect();
      port.addForeign(weight, time: at(-1, hour: 20), value: 81.2);
      await controller().refresh();
      expect(sink.weights[day(-1)], 81.2);
      expect(sink.importedWeights, hasLength(2));
    });

    test('several records on a day: the latest wins', () async {
      port
        ..addForeign(weight, time: at(-1, hour: 21), value: 81)
        ..addForeign(weight, time: at(-1, hour: 6), value: 82);
      await connect();
      expect(sink.importedWeights.single.kg, 81);
    });

    test('a deletion of an imported record clears the day', () async {
      final record = port.addForeign(weight, time: at(-1), value: 82);
      await connect();
      port.deleteForeign(weight, record.id);
      await controller().refresh();
      expect(sink.cleared, <DateTime>[day(-1)]);
      expect(sink.weights.containsKey(day(-1)), isFalse);
      expect(document().imported(date(-1), weight), isFalse);
    });

    test('a deletion the store cannot clear keeps the day marked', () async {
      final record = port.addForeign(weight, time: at(-1), value: 82);
      await connect();
      sink.canClear = false;
      port.deleteForeign(weight, record.id);
      await controller().refresh();
      expect(document().imported(date(-1), weight), isTrue);
    });

    test('a deletion of a record AZM did not import changes nothing', () async {
      await connect();
      port.changeLog[weight]!.add((null, 'someone-else'));
      await controller().refresh();
      expect(sink.cleared, isEmpty);
    });

    test('out-of-range values are skipped', () async {
      port
        ..addForeign(weight, time: at(-1), value: 15)
        ..addForeign(weight, time: at(-2), value: 301)
        ..addForeign(height, time: at(-1), value: 0.9)
        ..addForeign(height, time: at(-2), value: 2.6);
      await connect();
      expect(sink.importedWeights, isEmpty);
      expect(sink.importedHeights, isEmpty);
    });
  });

  group('routing (§E.1, criterion 4)', () {
    test('a withdrawn or unknown notice reads nothing', () async {
      container = build(withSink: false);
      port.addForeign(weight, time: at(-1), value: 80);
      await connect();
      expect(port.readCount, 0);
      expect(document().changeTokens, isEmpty);
    });

    for (final (access, expected) in <(BodyMetricsAccess, Type?)>[
      (BodyMetricsAccess.device, DeviceBodyMetricsImportSink),
      (BodyMetricsAccess.server, ServerBodyMetricsImportSink),
      (BodyMetricsAccess.notRecording, null),
      (BodyMetricsAccess.pending, null),
    ]) {
      test('${access.name} → ${expected ?? 'nothing'}', () {
        final routed = ProviderContainer(
          overrides: <Override>[
            bodyMetricsAccessProvider.overrideWithValue(access),
          ],
        );
        addTearDown(routed.dispose);
        final value = routed.read(bodyMetricsImportSinkProvider);
        expect(value?.runtimeType, expected);
      });
    }

    test("the account: the day upsert at the record's time", () async {
      final backend = _UpsertBackend();
      var changed = 0;
      final account = ServerBodyMetricsImportSink(
        backend,
        const UnconnectedBodyMetricsSource(),
        () => changed++,
      );
      await account.importWeight(at: at(-1), kg: 80.456);
      await account.importHeight(at: at(-1), cm: 178.04);
      expect(backend.upserts.first.measuredAt, at(-1).toUtc());
      expect(backend.upserts.first.weightKg, 80.46);
      expect(backend.upserts.last.heightM, 1.78);
      expect(changed, 2);
      expect(
        await account.clearImported(kind: BodyMetricKind.weight, day: day(-1)),
        isFalse,
        reason: 'HC2-F01: no call clears one value',
      );
    });

    test('a guest: the device keeps the newest weight only', () async {
      final deviceStore = InMemoryBodyMetricsStore();
      final routed = ProviderContainer(
        overrides: <Override>[
          bodyMetricsAccessProvider.overrideWithValue(BodyMetricsAccess.device),
          bodyMetricsStoreProvider.overrideWithValue(deviceStore),
        ],
      );
      addTearDown(routed.dispose);
      final guest = routed.read(bodyMetricsImportSinkProvider)!;
      await guest.importWeight(at: at(-1), kg: 80.44);
      await guest.importWeight(at: at(-3), kg: 90);
      await guest.importHeight(at: at(-1), cm: 178);
      var stored = await deviceStore.read();
      expect(stored!.weightKg, 80.4);
      expect(stored.weightRecordedAt, at(-1).toUtc());
      expect(stored.heightCm, 178);
      expect((await guest.read()).weights.single.day, day(-1));

      await guest.clearImported(kind: BodyMetricKind.weight, day: day(-2));
      expect((await deviceStore.read())!.weightKg, 80.4);
      await guest.clearImported(kind: BodyMetricKind.weight, day: day(-1));
      stored = await deviceStore.read();
      expect(stored!.weightKg, isNull);
      expect(stored.heightCm, 178);
      expect(stored, isA<device.BodyMetrics>());
    });
  });

  group('writes on save (§D.1, criterion 5)', () {
    test("today's weight: the entry instant, two decimals, the day id and "
        'the save version', () async {
      await connect();
      await controller().recordBodySave(save(forDay: day(0), value: 72.346));
      final written = port.bodyRecords['azm-weight-${date(0)}']!;
      expect(written.value, 72.35);
      expect(written.time, now.toUtc());
      expect(written.version, now.millisecondsSinceEpoch);
      expect(written.kind, HealthConnectOutboxKind.weight);
      expect(document().bodyOutbox, isEmpty);
    });

    test('another day: 23:59:59 local of that day', () async {
      await connect();
      await controller().recordBodySave(save(forDay: day(-3), value: 71));
      final written = port.bodyRecords['azm-weight-${date(-3)}']!;
      final d = day(-3);
      expect(
        written.time,
        DateTime(d.year, d.month, d.day, 23, 59, 59).toUtc(),
      );
    });

    test('a height is written in metres', () async {
      await connect();
      await controller().recordBodySave(
        save(kind: BodyMetricKind.height, forDay: day(0), value: 175.5),
      );
      expect(port.bodyRecords['azm-height-${date(0)}']!.value, 1.755);
    });

    test('a later edit of the day replaces it', () async {
      await connect();
      await controller().recordBodySave(save(forDay: day(0), value: 72));
      now = now.add(const Duration(minutes: 5));
      await controller().recordBodySave(save(forDay: day(0), value: 71.5));
      expect(port.bodyRecords, hasLength(1));
      expect(port.bodyRecords.values.single.value, 71.5);
    });

    test('no write without that type\'s write permission', () async {
      await connect(
        granted: <String>{
          HealthConnectPermissions.exercise,
          HealthConnectPermissions.writeWeight,
        },
      );
      await controller().recordBodySave(
        save(kind: BodyMetricKind.height, forDay: day(0), value: 170),
      );
      await controller().recordBodySave(save(forDay: day(0), value: 70));
      expect(port.bodyRecords.keys, <String>['azm-weight-${date(0)}']);
    });

    test(
      'an imported value read back is not written under AZM\'s name',
      () async {
        port.addForeign(weight, time: at(0), value: 80.4);
        await connect();
        final writes = port.bodyWriteCount;
        // The device store re-reads the imported value (a guest).
        await controller().recordBodySave(
          save(forDay: day(0), value: 80.4, savedAt: at(0)),
        );
        expect(port.bodyWriteCount, writes);
        expect(document().imported(date(0), weight), isTrue);
      },
    );

    test('typing over an imported day makes it AZM\'s', () async {
      port.addForeign(weight, time: at(-1), value: 80.4);
      await connect();
      await controller().recordBodySave(save(forDay: day(-1), value: 79));
      expect(document().imported(date(-1), weight), isFalse);
      expect(port.bodyRecords['azm-weight-${date(-1)}']!.value, 79);
    });

    test('clearing a day deletes AZM\'s record by client id', () async {
      await connect();
      await controller().recordBodySave(save(forDay: day(-1), value: 70));
      await controller().recordBodyRemoval(BodyMetricKind.weight, day(-1));
      expect(port.bodyRecords, isEmpty);
      expect(port.store[weight], isEmpty);
    });

    test("AZM's own write never comes back as an import", () async {
      await connect();
      await controller().recordBodySave(save(forDay: day(0), value: 70));
      await controller().refresh();
      expect(sink.importedWeights, isEmpty);
    });

    test(
      'the switch off writes nothing but the typed value still rules',
      () async {
        port.addForeign(weight, time: at(-1), value: 80.4);
        await connect();
        await controller().disconnect(removeRecords: false);
        await controller().recordBodySave(save(forDay: day(-1), value: 79));
        expect(port.bodyRecords, isEmpty);
      },
    );

    test('the account source tells the hook after a stored save', () async {
      final saves = <BodyMetricSave>[];
      final source = SupabaseBodyMetricsSource(
        _UpsertBackend(),
        now: () => now,
        onSaved: saves.add,
      );
      await source.logWeight(day: day(-1), kg: 72.346);
      await source.setHeight(cm: 175.5);
      expect(saves.map((s) => s.kind), <BodyMetricKind>[
        BodyMetricKind.weight,
        BodyMetricKind.height,
      ]);
      expect(saves.first.value, 72.35);
      expect(saves.first.day, day(-1));
      expect(saves.last.value, 175.5);
    });
  });

  group('partial sessions (§D.2, criterion 6)', () {
    test("written at the server's partial answer", () async {
      container = build(
        extra: <Override>[
          healthConnectPartialAnswerProvider.overrideWithValue(
            (w) => w.phase == WorkoutPhase.abandoned,
          ),
        ],
      );
      await connect();
      await controller().recordPartial(
        hcWorkout(clientSessionId: 'cs-partial', phase: WorkoutPhase.abandoned),
      );
      expect(port.sessions.keys, <String>['azm-session-cs-partial']);
      expect(port.calories['azm-kcal-cs-partial'], isNotNull);
    });

    test('an abandoned answer is never written (the default rule)', () async {
      await connect();
      final abandoned = hcWorkout(phase: WorkoutPhase.abandoned);
      expect(isServerPartialAnswer(abandoned), isFalse);
      await controller().recordPartial(abandoned);
      expect(port.sessions, isEmpty);
    });
  });

  group('partial grants and the one-time card (§C.2, criterion 8)', () {
    test('an HC1 user sees the card and is never prompted by itself', () async {
      port.granted = Set<String>.of(HealthConnectPermissions.workouts);
      store.raw = jsonEncode(<String, Object?>{
        'version': 1,
        'enabled': true,
        'caloriesGranted': true,
        'cancelCount': 0,
        'outbox': <Object?>[],
        'writtenSessionIds': <Object?>[],
        'failedNotice': false,
      });
      await controller().start();
      expect(state().showsBodyCard, isTrue);
      expect(port.requestCount, 0);
      expect(port.readCount, 0);
    });

    test(
      '"Allow weight and height" asks for the four body permissions',
      () async {
        await connect(granted: HealthConnectPermissions.workouts);
        store.raw = encodeHealthConnectDocument(
          HealthConnectDocument(enabled: true, caloriesGranted: true),
        );
        container = build();
        await controller().start();
        expect(state().showsBodyCard, isTrue);

        await controller().allowBody();
        expect(port.lastRequested, HealthConnectPermissions.body);
        expect(state().showsBodyCard, isFalse);
        expect(document().bodyAsked, isTrue);
        expect(document().changeTokens.keys, hasLength(2));
      },
    );

    test('"Not now" keeps workouts only and never asks', () async {
      port.granted = Set<String>.of(HealthConnectPermissions.workouts);
      store.raw = encodeHealthConnectDocument(
        HealthConnectDocument(enabled: true, caloriesGranted: true),
      );
      await controller().start();
      await controller().dismissBodyCard();
      expect(state().showsBodyCard, isFalse);
      expect(port.requestCount, 0);
      expect(store.document.bodyAsked, isTrue);
    });

    test('turning the switch on asks all six at once; a partial grant is '
        'honoured per type', () async {
      port.grantOnRequest = <String>{
        HealthConnectPermissions.exercise,
        HealthConnectPermissions.readWeight,
      };
      await controller().start();
      expect(
        await controller().enable(explained: true),
        HealthConnectEnableResult.enabled,
      );
      expect(port.lastRequested, HealthConnectPermissions.all);
      expect(state().shares(weight), isTrue);
      expect(state().shares(height), isFalse);
      expect(state().canWrite(weight), isFalse);
      expect(state().showsBodyCard, isFalse);
    });

    test(
      'body grants without the exercise permission keep the switch off',
      () async {
        port.grantOnRequest = Set<String>.of(HealthConnectPermissions.body);
        await controller().start();
        expect(
          await controller().enable(explained: true),
          HealthConnectEnableResult.denied,
        );
        expect(document().enabled, isFalse);
      },
    );
  });

  group('deletion and lifecycle (§F, criterion 9)', () {
    Future<void> withBody() async {
      port.addForeign(weight, time: at(-1), value: 82);
      await connect();
      await controller().recordBodySave(save(forDay: day(0), value: 70));
      expect(port.bodyRecords, isNotEmpty);
    }

    test('account deletion removes the four types when ticked', () async {
      await withBody();
      expect(
        await controller().afterAccountDeletion(removeRecords: true),
        HealthConnectRemoval.removed,
      );
      expect(port.lastDeleteIncludedBody, isTrue);
      expect(port.bodyRecords, isEmpty);
      // Another app's record is never deleted.
      expect(port.store[weight]!.values.single.origin, 'com.example.scale');
    });

    test('delete-history removes four types and forgets the imports', () async {
      await withBody();
      await controller().afterTrainingReset(removeRecords: true);
      expect(port.lastDeleteIncludedBody, isTrue);
      expect(document().importedDays, isEmpty);
      expect(document().bodyOutbox, isEmpty);
    });

    test('withdrawal removes four types', () async {
      await withBody();
      await controller().afterHealthNoticeWithdrawn(removeRecords: true);
      expect(port.lastDeleteIncludedBody, isTrue);
      expect(document().changeTokens, isEmpty);
    });

    test('Restart progress removes workouts only', () async {
      await withBody();
      await controller().afterProgressReset(removeRecords: true);
      expect(port.lastDeleteIncludedBody, isFalse);
      expect(port.bodyRecords, isNotEmpty);
      expect(document().imported(date(-1), weight), isTrue);
    });

    test(
      'HC2-F03 (PF3): the Restart-progress flow keeps body records',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        container = build(
          extra: <Override>[backendProvider.overrideWithValue(MockBackend())],
        );
        await withBody();
        final outcome = await container
            .read(progressResetControllerProvider.notifier)
            .reset(removeFromHealthConnect: true);
        expect(outcome, isA<ProgressResetDone>());
        expect(
          (outcome as ProgressResetDone).healthConnect,
          HealthConnectRemoval.removed,
        );
        expect(port.lastDeleteIncludedBody, isFalse, reason: 'workouts only');
        expect(port.bodyRecords, isNotEmpty);
        expect(document().imported(date(-1), weight), isTrue);
      },
    );

    test('sign-out clears the tokens and the import map', () async {
      await withBody();
      await controller().signOut();
      expect(store.raw, isNull);
      expect(document().changeTokens, isEmpty);
      expect(document().importedDays, isEmpty);
    });

    test('Disconnect clears the tokens and the import map', () async {
      await withBody();
      await controller().disconnect(removeRecords: true);
      expect(port.lastDeleteIncludedBody, isTrue);
      expect(store.document.changeTokens, isEmpty);
      expect(store.document.importedDays, isEmpty);
      expect(store.document.bodyOutbox, isEmpty);
    });
  });
}

/// Only the day upsert, for [SupabaseBodyMetricsSource] and the account
/// import sink.
class _UpsertBackend extends Fake implements AzmBackend {
  final List<({DateTime measuredAt, double? weightKg, double? heightM})>
  upserts = <({DateTime measuredAt, double? weightKg, double? heightM})>[];

  @override
  Future<BodyMeasurementRow> upsertBodyMeasurement({
    required String clientMeasurementId,
    required DateTime measuredAt,
    double? weightKg,
    double? heightM,
  }) async {
    upserts.add((measuredAt: measuredAt, weightKg: weightKg, heightM: heightM));
    return BodyMeasurementRow(
      id: clientMeasurementId,
      localDate: DateTime(measuredAt.year, measuredAt.month, measuredAt.day),
      measuredAt: measuredAt,
      weightKg: weightKg,
      heightM: heightM,
    );
  }
}
