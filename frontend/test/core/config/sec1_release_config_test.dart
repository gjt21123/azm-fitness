import 'package:azm_app/core/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

/// SEC1 / S19-F13: a release build refuses the mock backend and plain HTTP
/// instead of quietly running on fixtures; debug and profile builds keep the
/// hermetic mock fallback the test suite and `flutter run` rely on.
void main() {
  const url = 'https://project.supabase.co';
  const key = 'sb_publishable_test';

  AppConfig resolve({
    String backend = 'supabase',
    String supabaseUrl = url,
    String publishableKey = key,
    required bool release,
  }) => AppConfig.resolve(
    requestedBackend: backend,
    supabaseUrl: supabaseUrl,
    supabasePublishableKey: publishableKey,
    releaseMode: release,
  );

  group('release build', () {
    test('a complete https configuration runs on Supabase', () {
      final config = resolve(release: true);
      expect(config.backendMode, BackendMode.supabase);
      expect(config.supabaseUrl, url);
    });

    test('no defines at all fail fast instead of using mocks', () {
      expect(
        () => resolve(
          backend: 'mock',
          supabaseUrl: '',
          publishableKey: '',
          release: true,
        ),
        throwsA(
          isA<AppConfigError>().having(
            (error) => error.message,
            'message',
            contains('never falls back to the mock backend'),
          ),
        ),
      );
    });

    test('each missing define fails fast', () {
      expect(
        () => resolve(backend: 'mock', release: true),
        throwsA(isA<AppConfigError>()),
      );
      expect(
        () => resolve(supabaseUrl: '', release: true),
        throwsA(isA<AppConfigError>()),
      );
      expect(
        () => resolve(publishableKey: '', release: true),
        throwsA(isA<AppConfigError>()),
      );
    });

    test('a non-HTTPS Supabase URL is refused', () {
      for (final bad in <String>[
        'http://project.supabase.co',
        'http://127.0.0.1:54321',
        'project.supabase.co',
        'https://',
      ]) {
        expect(
          () => resolve(supabaseUrl: bad, release: true),
          throwsA(
            isA<AppConfigError>().having(
              (error) => error.message,
              'message',
              contains('https://'),
            ),
          ),
          reason: bad,
        );
      }
    });
  });

  group('debug and profile builds', () {
    test('missing defines still fall back to mocks', () {
      final config = resolve(
        backend: 'mock',
        supabaseUrl: '',
        publishableKey: '',
        release: false,
      );
      expect(config.usesMocks, isTrue);
    });

    test('a local http stack is allowed outside release', () {
      final config = resolve(
        supabaseUrl: 'http://127.0.0.1:54321',
        release: false,
      );
      expect(config.backendMode, BackendMode.supabase);
    });
  });

  test('this test process is not a release build, so the provider default '
      'stays on mocks', () {
    expect(AppConfig.fromEnvironment().usesMocks, isTrue);
  });
}
