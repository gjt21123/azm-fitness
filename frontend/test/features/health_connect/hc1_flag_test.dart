import 'package:azm_app/core/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

/// HC1 (RFC-0006 §H.3, S19-F04): the `AZM_HEALTH_CONNECT` flag is off by
/// default, and a release build keeps it off until the hosted privacy-policy
/// URL exists.
void main() {
  AppConfig resolve({
    required bool release,
    bool flag = false,
    String policy = '',
  }) => AppConfig.resolve(
    requestedBackend: 'supabase',
    supabaseUrl: 'https://example.supabase.co',
    supabasePublishableKey: 'publishable',
    releaseMode: release,
    requestedHealthConnect: flag,
    privacyPolicyUrl: policy,
  );

  test('off by default in every build', () {
    expect(resolve(release: false).healthConnectEnabled, isFalse);
    expect(resolve(release: true).healthConnectEnabled, isFalse);
    expect(
      const AppConfig(
        backendMode: BackendMode.mock,
        supabaseUrl: '',
        supabasePublishableKey: '',
      ).healthConnectEnabled,
      isFalse,
    );
  });

  test('debug and profile builds may turn it on for testing', () {
    expect(resolve(release: false, flag: true).healthConnectEnabled, isTrue);
  });

  test('a release build needs the hosted https privacy policy', () {
    expect(resolve(release: true, flag: true).healthConnectEnabled, isFalse);
    expect(
      resolve(
        release: true,
        flag: true,
        policy: 'http://azm.example/privacy',
      ).healthConnectEnabled,
      isFalse,
    );
    expect(
      resolve(
        release: true,
        flag: true,
        policy: 'https://azm.example/privacy',
      ).healthConnectEnabled,
      isTrue,
    );
  });
}
