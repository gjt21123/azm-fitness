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

/// BOD1a (RFC-0007 A1 §2, D-057): the Report shows weight and BMI to
/// everyone, while [bodyMetricsWriterProvider] keeps RFC-0007's storage
/// gate: a guest's values on the phone, an account's in `body_measurements`
/// under the health notice, nothing anywhere while it is withdrawn or
/// unknown.
void main() {
  // 2026-10-23 18:02 UTC is 21:02 in Asia/Riyadh, the fixture profile's zone.
  final now = DateTime.utc(2026, 10, 23, 18, 2);
  late MockBackend backend;
  late InMemoryBodyMetricsStore bodyStore;

  setUp(() {
    backend = MockBackend(clock: () => now)
      ..addConfirmedAccount('bod1a@example.test');
    bodyStore = InMemoryBodyMetricsStore();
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
        deviceProfileStoreProvider.overrideWithValue(
          InMemoryDeviceProfileStore(),
        ),
        bodyMetricsClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);
    container
      ..listen(bodyMetricsAccessProvider, (_, _) {})
      ..listen(bodyMetricsControllerProvider, (_, _) {})
      ..listen(reportBodyMetricsProvider, (_, _) {});
    return container;
  }

  Future<ProviderContainer> permanent() async {
    final c = container();
    await c
        .read(sessionControllerProvider.notifier)
        .signInWithPassword(
          email: 'bod1a@example.test',
          password: 'password-123',
        );
    await c.read(healthNoticeInForceProvider.future);
    await pumpEventQueue();
    return c;
  }

  Future<ProviderContainer> withdrawn() async {
    final c = await permanent();
    await backend.changeHealthNoticeConsent(
      clientChangeId: 'bod1a-w',
      change: ConsentChangeKind.withdrawn,
    );
    c.invalidate(healthNoticeInForceProvider);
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

  test('the storage half of the gate, per access', () {
    expect(
      bodyMetricsStorageFor(BodyMetricsAccess.device),
      BodyMetricsStorage.device,
    );
    expect(
      bodyMetricsStorageFor(BodyMetricsAccess.server),
      BodyMetricsStorage.account,
    );
    expect(
      bodyMetricsStorageFor(BodyMetricsAccess.notRecording),
      BodyMetricsStorage.none,
    );
    expect(
      bodyMetricsStorageFor(BodyMetricsAccess.pending),
      BodyMetricsStorage.unknown,
    );
  });

  group('a guest', () {
    test('sees empty cards, then the values kept on this phone only', () async {
      final c = await guest();
      expect(c.read(reportBodyMetricsProvider).requireValue.weights, isEmpty);

      final writer = c.read(bodyMetricsWriterProvider);
      expect(
        await writer.logWeight(day: DateTime(2026, 10, 23), kg: 72.5),
        BodyMetricsSaveResult.saved,
      );
      expect(await writer.setHeight(cm: 178), BodyMetricsSaveResult.saved);

      expect(bodyStore.value?.weightKg, 72.5);
      expect(bodyStore.value?.heightCm, 178);
      expect(backend.bodyMeasurementWrites, isEmpty);

      final shown = c.read(reportBodyMetricsProvider).requireValue;
      expect(shown.latestKg, 72.5);
      expect(shown.heightCm, 178);
      expect(shown.weights.single.day, DateTime(2026, 10, 23));
    });

    test('an earlier day is stamped at local noon of that day', () async {
      final c = await guest();
      await c
          .read(bodyMetricsWriterProvider)
          .logWeight(day: DateTime(2026, 10, 20), kg: 74);
      expect(
        bodyStore.value?.weightRecordedAt,
        DateTime(2026, 10, 20, 12).toUtc(),
      );
      expect(
        c.read(reportBodyMetricsProvider).requireValue.weights.single.day,
        DateTime(2026, 10, 20),
      );
    });

    test('a value out of range is refused and nothing is kept', () async {
      final c = await guest();
      final writer = c.read(bodyMetricsWriterProvider);
      expect(
        await writer.logWeight(day: DateTime(2026, 10, 23), kg: 301),
        BodyMetricsSaveResult.failed,
      );
      expect(await writer.setHeight(cm: 99), BodyMetricsSaveResult.failed);
      expect(bodyStore.value, isNull);
    });
  });

  group('a permanent account with the health notice', () {
    test('writes to body_measurements and never to the phone', () async {
      final c = await permanent();
      final writer = c.read(bodyMetricsWriterProvider);
      expect(
        await writer.logWeight(day: DateTime(2026, 10, 23), kg: 72.5),
        BodyMetricsSaveResult.saved,
      );
      expect(await writer.setHeight(cm: 178), BodyMetricsSaveResult.saved);
      expect(backend.bodyMeasurementRows, hasLength(1));
      expect(bodyStore.value, isNull);

      await c.read(bodyMetricsProvider.future);
      final shown = c.read(reportBodyMetricsProvider).requireValue;
      expect(shown.latestKg, 72.5);
      expect(shown.heightCm, 178);
    });

    test(
      'a withdrawal elsewhere answers not recording and keeps nothing',
      () async {
        final c = await permanent();
        await backend.changeHealthNoticeConsent(
          clientChangeId: 'bod1a-w2',
          change: ConsentChangeKind.withdrawn,
        );
        expect(
          await c
              .read(bodyMetricsWriterProvider)
              .logWeight(day: DateTime(2026, 10, 23), kg: 70),
          BodyMetricsSaveResult.notRecording,
        );
        expect(backend.bodyMeasurementRows, isEmpty);
        expect(bodyStore.value, isNull);
      },
    );
  });

  group('no write path without the gate', () {
    test(
      'withdrawn: empty cards, and nothing on the server or the phone',
      () async {
        final c = await withdrawn();
        expect(
          c.read(bodyMetricsAccessProvider),
          BodyMetricsAccess.notRecording,
        );
        // A stale device copy (wiped on withdrawal by RFC-0005 §E.4) would
        // still not be shown.
        bodyStore.value = device.BodyMetrics(
          weightKg: 80,
          heightCm: 180,
          weightRecordedAt: now,
        );
        final shown = c.read(reportBodyMetricsProvider).requireValue;
        expect(shown.weights, isEmpty);
        expect(shown.heightCm, isNull);

        bodyStore.value = null;
        final writer = c.read(bodyMetricsWriterProvider);
        expect(
          await writer.logWeight(day: DateTime(2026, 10, 23), kg: 70),
          BodyMetricsSaveResult.notRecording,
        );
        expect(
          await writer.setHeight(cm: 170),
          BodyMetricsSaveResult.notRecording,
        );
        expect(backend.bodyMeasurementWrites, isEmpty);
        expect(bodyStore.value, isNull);
      },
    );

    test('consent unknown: the save fails and nothing is queued', () async {
      final c = container();
      await c
          .read(sessionControllerProvider.notifier)
          .signInWithPassword(
            email: 'bod1a@example.test',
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
      expect(c.read(reportBodyMetricsProvider).requireValue.weights, isEmpty);

      expect(
        await c
            .read(bodyMetricsWriterProvider)
            .logWeight(day: DateTime(2026, 10, 23), kg: 70),
        BodyMetricsSaveResult.failed,
      );
      expect(backend.bodyMeasurementWrites, isEmpty);
      expect(bodyStore.value, isNull);
    });
  });
}
