import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/privacy/application/privacy_controller.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart'
    show
        BodyMetricsAccess,
        bodyMetricsAccessProvider,
        bodyMetricsSourceProvider,
        healthNoticeInForceProvider;
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/body_metrics_store.dart';
import 'package:azm_app/features/workout/domain/body_metrics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/reminder_test_support.dart';

/// RP5b (RFC-0005 Q-1, RP5's known issue): withdrawing the health notice
/// also drops the weight and height this phone keeps on its own
/// (onboarding's device profile and the result screen's body metrics), and
/// only after the server confirmed; the other device-only answers stay.
///
/// BEP1c: only a guest keeps weight and height on the phone now (a permanent
/// account's copies go to the account once, Q-6), so these run as a guest;
/// the last test covers the account's own rows.
void main() {
  late MockBackend backend;
  late InMemoryDeviceProfileStore deviceStore;
  late InMemoryBodyMetricsStore bodyStore;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    backend = MockBackend()..addConfirmedAccount('rp5b@example.test');
    deviceStore = InMemoryDeviceProfileStore();
    bodyStore = InMemoryBodyMetricsStore(
      BodyMetrics(
        weightKg: 72.5,
        heightCm: 178,
        weightRecordedAt: DateTime.utc(2026, 10, 20),
      ),
    );
  });

  Future<ProviderContainer> signedIn() async {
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
        deviceProfileStoreProvider.overrideWithValue(deviceStore),
        bodyMetricsStoreProvider.overrideWithValue(bodyStore),
        ...reminderOverrides(
          store: InMemoryReminderStore(),
          scheduler: FakeReminderScheduler(enabled: true),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(sessionControllerProvider.notifier)
        .startAsGuest(
          locale: 'ar',
          consentedKinds: LegalDocumentKind.values.toSet(),
        );
    // Onboarding's profile row, which keys the device profile.
    await backend.upsertProfilePreferences(
      locale: 'ar',
      timezone: 'Asia/Riyadh',
      unitSystem: UnitSystem.metric,
      fitnessLevel: FitnessLevel.beginner,
      trainingDaysPerWeek: 3,
      preferredSessionDurationSeconds: 1800,
    );
    await container.read(sessionControllerProvider.notifier).refreshProfile();
    container
      ..listen(privacyControllerProvider, (_, _) {})
      ..listen(deviceProfileControllerProvider, (_, _) {})
      ..listen(bodyMetricsControllerProvider, (_, _) {});
    await container
        .read(deviceProfileControllerProvider.notifier)
        .update(
          (_) => const DeviceProfile(
            gender: AzmGender.female,
            birthYear: 1990,
            weightKg: 70,
            heightCm: 170,
          ),
        );
    await pumpEventQueue();
    return container;
  }

  test('a confirmed withdrawal clears both device copies of the body '
      'data and keeps the other answers', () async {
    final container = await signedIn();
    final userId = container.read(sessionControllerProvider).profile!.userId;
    expect(container.read(bodyMetricsControllerProvider).weightKg, 72.5);

    final result = await container
        .read(privacyControllerProvider.notifier)
        .withdrawHealthNotice('change-1');

    expect(result, isA<PrivacyActionDone>());
    expect(backend.healthNoticeWithdrawn, isTrue);
    final profile = container.read(deviceProfileControllerProvider);
    expect(profile.weightKg, isNull);
    expect(profile.heightCm, isNull);
    expect(profile.gender, AzmGender.female);
    expect(profile.birthYear, 1990);
    expect(deviceStore.entries[userId]!.weightKg, isNull);
    expect(deviceStore.entries[userId]!.heightCm, isNull);
    expect(container.read(bodyMetricsControllerProvider).weightKg, isNull);
    expect(container.read(bodyMetricsControllerProvider).heightCm, isNull);
    expect(bodyStore.value, isNull);
  });

  test('a failed withdrawal keeps the body data', () async {
    final container = await signedIn();
    backend.failNextWithKind(MockOperation.changeConsent, AzmErrorKind.server);

    final result = await container
        .read(privacyControllerProvider.notifier)
        .withdrawHealthNotice('change-2');

    expect(result, isA<PrivacyActionFailed>());
    expect(container.read(deviceProfileControllerProvider).weightKg, 70);
    expect(container.read(bodyMetricsControllerProvider).weightKg, 72.5);
    expect(bodyStore.value, isNotNull);
  });

  test('a training-history reset leaves the body data alone', () async {
    final container = await signedIn();
    final notifier = container.read(privacyControllerProvider.notifier);
    await notifier.deleteTrainingHistory();
    expect(container.read(deviceProfileControllerProvider).heightCm, 170);
    expect(container.read(bodyMetricsControllerProvider).heightCm, 178);
  });

  test('BEP1c: a permanent account\'s withdrawal destroys its rows and '
      'stops storing', () async {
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
        deviceProfileStoreProvider.overrideWithValue(deviceStore),
        bodyMetricsStoreProvider.overrideWithValue(InMemoryBodyMetricsStore()),
        ...reminderOverrides(
          store: InMemoryReminderStore(),
          scheduler: FakeReminderScheduler(enabled: true),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(sessionControllerProvider.notifier)
        .signInWithPassword(
          email: 'rp5b@example.test',
          password: 'password-123',
        );
    container
      ..listen(privacyControllerProvider, (_, _) {})
      ..listen(bodyMetricsAccessProvider, (_, _) {});
    await container.read(healthNoticeInForceProvider.future);
    await container
        .read(bodyMetricsSourceProvider)
        .logWeight(day: DateTime(2026, 10, 20), kg: 72.5);
    expect(backend.bodyMeasurementRows, hasLength(1));

    final result = await container
        .read(privacyControllerProvider.notifier)
        .withdrawHealthNotice('change-3');

    expect(result, isA<PrivacyActionDone>());
    expect((result as PrivacyActionDone).deleted!.bodyMeasurements, 1);
    expect(backend.bodyMeasurementRows, isEmpty);
    await container.read(healthNoticeInForceProvider.future);
    expect(
      container.read(bodyMetricsAccessProvider),
      BodyMetricsAccess.notRecording,
    );
  });
}
