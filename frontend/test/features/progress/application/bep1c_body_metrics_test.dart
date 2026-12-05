import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/data_rights.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/body_metrics_store.dart';
import 'package:azm_app/features/workout/domain/body_metrics.dart' as device;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// BEP1c (RFC-0007 §C.1, §E, Q-5, Q-6; data-access 1.5.0): where weight and
/// height live, the account source over the mock's `body_measurements`, and
/// the one-time copy of the device values.
void main() {
  // 2026-10-23 18:02 UTC is 21:02 in Asia/Riyadh, the fixture profile's zone.
  final now = DateTime.utc(2026, 10, 23, 18, 2);
  late MockBackend backend;
  late InMemoryBodyMetricsStore bodyStore;
  late InMemoryDeviceProfileStore profileStore;

  setUp(() {
    backend = MockBackend(clock: () => now)
      ..addConfirmedAccount('bep1c@example.test');
    bodyStore = InMemoryBodyMetricsStore();
    profileStore = InMemoryDeviceProfileStore();
  });

  ProviderContainer container() {
    final container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
        bodyMetricsStoreProvider.overrideWithValue(bodyStore),
        deviceProfileStoreProvider.overrideWithValue(profileStore),
        bodyMetricsClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);
    container
      ..listen(bodyMetricsAccessProvider, (_, _) {})
      ..listen(deviceProfileControllerProvider, (_, _) {});
    return container;
  }

  Future<ProviderContainer> permanent() async {
    final c = container();
    await c
        .read(sessionControllerProvider.notifier)
        .signInWithPassword(
          email: 'bep1c@example.test',
          password: 'password-123',
        );
    await c.read(healthNoticeInForceProvider.future);
    await pumpEventQueue();
    return c;
  }

  Future<ProviderContainer> guest() async {
    final c = container();
    await c
        .read(sessionControllerProvider.notifier)
        .startAsGuest(
          locale: 'ar',
          consentedKinds: LegalDocumentKind.values.toSet(),
        );
    await pumpEventQueue();
    return c;
  }

  group('access', () {
    test('a guest keeps weight and height on this device', () async {
      final c = await guest();
      expect(c.read(bodyMetricsAccessProvider), BodyMetricsAccess.device);
      expect(c.read(bodyMetricsSourceProvider).connected, isFalse);
    });

    test(
      'a permanent account with the health notice uses the account',
      () async {
        final c = await permanent();
        expect(c.read(bodyMetricsAccessProvider), BodyMetricsAccess.server);
        expect(c.read(bodyMetricsSourceProvider).connected, isTrue);
      },
    );

    test('a withdrawn notice stores nothing anywhere', () async {
      final c = await permanent();
      await backend.changeHealthNoticeConsent(
        clientChangeId: 'w-1',
        change: ConsentChangeKind.withdrawn,
      );
      c.invalidate(healthNoticeInForceProvider);
      await c.read(healthNoticeInForceProvider.future);
      expect(c.read(bodyMetricsAccessProvider), BodyMetricsAccess.notRecording);
      expect(c.read(bodyMetricsSourceProvider).connected, isFalse);
    });

    test('while the consent read fails nothing is decided', () async {
      final c = container();
      await c
          .read(sessionControllerProvider.notifier)
          .signInWithPassword(
            email: 'bep1c@example.test',
            password: 'password-123',
          );
      backend.failNextWithKind(
        MockOperation.fetchConsentStatus,
        AzmErrorKind.network,
      );
      c.invalidate(healthNoticeInForceProvider);
      await expectLater(
        c.read(healthNoticeInForceProvider.future),
        throwsA(isA<AzmFailure>()),
      );
      expect(c.read(bodyMetricsAccessProvider), BodyMetricsAccess.pending);
    });
  });

  group('SupabaseBodyMetricsSource over the mock', () {
    test('a weight and a height of one day merge into one row; a replay '
        'changes nothing', () async {
      final c = await permanent();
      final source = c.read(bodyMetricsSourceProvider);
      await source.logWeight(day: DateTime(2026, 10, 23), kg: 72.5);
      await source.setHeight(cm: 178);
      await source.logWeight(day: DateTime(2026, 10, 23), kg: 72.5);
      expect(backend.bodyMeasurementRows, hasLength(1));
      final row = backend.bodyMeasurementRows.single;
      expect(row.localDate, DateTime(2026, 10, 23));
      expect(row.weightKg, 72.5);
      expect(row.heightM, 1.78);

      final read = await source.read();
      expect(read.latestKg, 72.5);
      expect(read.heightCm, 178);
      expect(read.weights.single.day, DateTime(2026, 10, 23));
    });

    test('an earlier day is its own row, oldest first', () async {
      final c = await permanent();
      final source = c.read(bodyMetricsSourceProvider);
      await source.logWeight(day: DateTime(2026, 10, 23), kg: 72);
      await source.logWeight(day: DateTime(2026, 10, 20), kg: 73.4);
      final read = await source.read();
      expect(read.weights.map((w) => w.kg), <double>[73.4, 72]);
      expect(read.weightOn(DateTime(2026, 10, 21)), 73.4);
      expect(read.weightOn(DateTime(2026, 10, 23)), 72);
      expect(read.weightOn(DateTime(2026, 10, 19)), isNull);
    });

    test(
      'a withdrawal elsewhere answers forbidden and re-reads the notice',
      () async {
        final c = await permanent();
        final source = c.read(bodyMetricsSourceProvider);
        await backend.changeHealthNoticeConsent(
          clientChangeId: 'w-2',
          change: ConsentChangeKind.withdrawn,
        );
        await expectLater(
          source.logWeight(day: DateTime(2026, 10, 23), kg: 70),
          throwsA(
            isA<AzmFailure>().having(
              (f) => f.kind,
              'kind',
              AzmErrorKind.forbidden,
            ),
          ),
        );
        await c.read(healthNoticeInForceProvider.future);
        expect(
          c.read(bodyMetricsAccessProvider),
          BodyMetricsAccess.notRecording,
        );
        expect(backend.bodyMeasurementRows, isEmpty);
      },
    );

    test('measured_at: now for today, local noon for an earlier day', () {
      final local = now.toLocal();
      expect(
        SupabaseBodyMetricsSource.measuredAtFor(
          DateTime(local.year, local.month, local.day),
          now,
        ),
        now,
      );
      expect(
        SupabaseBodyMetricsSource.measuredAtFor(DateTime(2026, 10, 1), now),
        DateTime(2026, 10, 1, 12).toUtc(),
      );
    });
  });

  group('device-to-server copy (Q-6)', () {
    test(
      'uploads the device values once, then drops the device copies',
      () async {
        bodyStore.value = device.BodyMetrics(
          weightKg: 71.2,
          heightCm: 176,
          weightRecordedAt: DateTime.utc(2026, 10, 20, 9),
        );
        final c = await permanent();
        final userId = c.read(sessionControllerProvider).profile!.userId;
        profileStore.entries[userId] = const DeviceProfile(
          gender: AzmGender.female,
          birthYear: 1990,
          weightKg: 74,
          heightCm: 170,
        );

        expect(await c.read(bodyMetricsDeviceCopyProvider.future), isTrue);

        final rows = backend.bodyMeasurementRows;
        expect(rows, hasLength(2));
        // RP3's dated weight on its own day; the height today.
        expect(rows.first.localDate, DateTime(2026, 10, 20));
        expect(rows.first.weightKg, 71.2);
        expect(rows.last.localDate, DateTime(2026, 10, 23));
        expect(rows.last.heightM, 1.76);
        expect(bodyStore.value, isNull);
        final kept = profileStore.entries[userId]!;
        expect(kept.weightKg, isNull);
        expect(kept.heightCm, isNull);
        expect(kept.gender, AzmGender.female);
        expect(kept.birthYear, 1990);

        // The provider has run: reading it again uploads nothing more.
        expect(await c.read(bodyMetricsDeviceCopyProvider.future), isTrue);
        expect(backend.bodyMeasurementWrites, hasLength(2));
      },
    );

    test("onboarding's undated weight is logged today", () async {
      final c = await permanent();
      final userId = c.read(sessionControllerProvider).profile!.userId;
      profileStore.entries[userId] = const DeviceProfile(weightKg: 74);
      expect(await c.read(bodyMetricsDeviceCopyProvider.future), isTrue);
      expect(
        backend.bodyMeasurementRows.single.localDate,
        DateTime(2026, 10, 23),
      );
      expect(backend.bodyMeasurementRows.single.weightKg, 74);
    });

    test('a failed upload keeps the device copies for the next run', () async {
      bodyStore.value = const device.BodyMetrics(heightCm: 176);
      final c = await permanent();
      backend.failNextWithKind(
        MockOperation.upsertBodyMeasurement,
        AzmErrorKind.network,
      );
      expect(await c.read(bodyMetricsDeviceCopyProvider.future), isFalse);
      expect(bodyStore.value?.heightCm, 176);
      expect(backend.bodyMeasurementRows, isEmpty);
    });

    test('a guest copies nothing', () async {
      bodyStore.value = const device.BodyMetrics(weightKg: 70);
      final c = await guest();
      expect(await c.read(bodyMetricsDeviceCopyProvider.future), isFalse);
      expect(bodyStore.value?.weightKg, 70);
    });
  });

  group('the result card controller', () {
    test('a permanent account writes through the account', () async {
      final c = await permanent();
      c.listen(bodyMetricsControllerProvider, (_, _) {});
      await pumpEventQueue();
      final controller = c.read(bodyMetricsControllerProvider.notifier);
      expect(
        await controller.setWeightKg(72.46, now),
        BodyMetricsWriteOutcome.saved,
      );
      expect(backend.bodyMeasurementRows.single.weightKg, 72.5);
      expect(bodyStore.value, isNull);
      await pumpEventQueue();
      expect(c.read(bodyMetricsControllerProvider).weightKg, 72.5);
    });

    test('without the notice nothing is stored and it says so', () async {
      final c = await permanent();
      await backend.changeHealthNoticeConsent(
        clientChangeId: 'w-3',
        change: ConsentChangeKind.withdrawn,
      );
      c.invalidate(healthNoticeInForceProvider);
      await c.read(healthNoticeInForceProvider.future);
      c.listen(bodyMetricsControllerProvider, (_, _) {});
      final controller = c.read(bodyMetricsControllerProvider.notifier);
      expect(
        await controller.setHeightCm(180),
        BodyMetricsWriteOutcome.notRecording,
      );
      expect(backend.bodyMeasurementRows, isEmpty);
      expect(bodyStore.value, isNull);
    });

    test('offline: the write fails and nothing changes', () async {
      final c = await permanent();
      c.listen(bodyMetricsControllerProvider, (_, _) {});
      await pumpEventQueue();
      backend.failNextWithKind(
        MockOperation.upsertBodyMeasurement,
        AzmErrorKind.network,
      );
      expect(
        await c
            .read(bodyMetricsControllerProvider.notifier)
            .setWeightKg(70, now),
        BodyMetricsWriteOutcome.failed,
      );
      expect(c.read(bodyMetricsControllerProvider).weightKg, isNull);
    });

    test('a guest keeps writing to this device', () async {
      final c = await guest();
      c.listen(bodyMetricsControllerProvider, (_, _) {});
      expect(
        await c
            .read(bodyMetricsControllerProvider.notifier)
            .setWeightKg(70, now),
        BodyMetricsWriteOutcome.saved,
      );
      expect(bodyStore.value?.weightKg, 70);
      expect(backend.bodyMeasurementWrites, isEmpty);
    });
  });

  group('calorie weights (Q-5)', () {
    test(
      "a guest's one device weight applies from the day it was entered",
      () async {
        bodyStore.value = device.BodyMetrics(
          weightKg: 80,
          weightRecordedAt: DateTime(2026, 10, 10, 12).toUtc(),
        );
        final c = await guest();
        c.listen(calorieWeightsProvider, (_, _) {});
        await pumpEventQueue();
        final weights = c.read(calorieWeightsProvider);
        expect(weights.weightOn(DateTime(2026, 10, 9)), isNull);
        expect(weights.weightOn(DateTime(2026, 10, 10)), 80);
        expect(weights.weightOn(DateTime(2026, 10, 22)), 80);
      },
    );
  });
}
