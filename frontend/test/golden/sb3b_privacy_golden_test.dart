import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/data_rights.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/privacy/data/data_export_files.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/golden_harness.dart';
import '../support/privacy_test_support.dart';

/// SB3b goldens: Settings → Privacy & your data (SET-11 `85:124` as RFC-0005
/// §E's functional wireframe) in Arabic RTL and English LTR: the screen
/// (100 % and 200 % text), offline, recording stopped, the withdrawal sheet,
/// SET-10's reset sheet, and the export sheet's intro and rate-limited
/// states.
///
/// Rendered on Windows by the coordinator (golden policy in
/// `.github/workflows/flutter.yml`); no PNG of this file is generated here.
void main() {
  setUpAll(loadAzmGoldenFonts);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  const email = 'sb3b-golden@example.test';
  const location = '${AzmRoutes.profilePath}/${AzmRoutes.profilePrivacyPath}';

  Future<ProviderContainer> signedIn(Locale locale, MockBackend backend) async {
    final c = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
        workoutSessionStoreProvider.overrideWithValue(
          InMemoryWorkoutSessionStore(),
        ),
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
        dataExportFilesProvider.overrideWithValue(FakeDataExportFiles()),
        exportSharerProvider.overrideWithValue(FakeExportSharer()),
      ],
    );
    c.read(localeControllerProvider.notifier).select(locale);
    await c
        .read(sessionControllerProvider.notifier)
        .signInWithPassword(email: email, password: 'password-123');
    return c;
  }

  Future<void> pumpScreen(
    WidgetTester tester,
    ProviderContainer c, {
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(container: c, child: const AzmApp()),
      ),
    );
    await tester.pumpAndSettle();
    c.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  Future<void> captureScreen(String name) => expectLater(
    find.byType(Scaffold).first,
    matchesGoldenFile('goldens/$name.png'),
  );

  Future<void> captureApp(String name) => expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name.png'),
  );

  for (final locale in AzmLocales.supported) {
    final label = locale.languageCode;

    for (final scale in <double>[1.0, 2.0]) {
      final scaleLabel = scale == 1.0 ? '100' : '200';
      testWidgets('screen ($label, $scaleLabel%)', (tester) async {
        final backend = MockBackend()..addConfirmedAccount(email);
        final c = await signedIn(locale, backend);
        addTearDown(c.dispose);
        await pumpScreen(tester, c, textScale: scale);
        await captureScreen('sb3b_privacy_${label}_$scaleLabel');
      });
    }

    testWidgets('offline ($label)', (tester) async {
      final backend = MockBackend()..addConfirmedAccount(email);
      final c = await signedIn(locale, backend);
      addTearDown(c.dispose);
      backend.failNextWithKind(
        MockOperation.fetchConsentStatus,
        AzmErrorKind.network,
      );
      await pumpScreen(tester, c);
      await captureScreen('sb3b_privacy_offline_$label');
    });

    testWidgets('recording stopped ($label)', (tester) async {
      final backend = MockBackend(clock: () => DateTime.utc(2026, 11, 9, 12))
        ..addConfirmedAccount(email);
      final c = await signedIn(locale, backend);
      addTearDown(c.dispose);
      await backend.changeHealthNoticeConsent(
        clientChangeId: 'golden-withdrawal',
        change: ConsentChangeKind.withdrawn,
      );
      await pumpScreen(tester, c);
      await captureScreen('sb3b_privacy_withdrawn_$label');
    });

    testWidgets('withdrawal sheet ($label)', (tester) async {
      final backend = MockBackend()..addConfirmedAccount(email);
      final c = await signedIn(locale, backend);
      addTearDown(c.dispose);
      await pumpScreen(tester, c);
      await tapKey(tester, 'privacy-recording');
      await tapKey(tester, 'privacy-withdraw-sheet-confirm');
      await captureApp('sb3b_withdraw_sheet_$label');
    });

    testWidgets('reset sheet ($label)', (tester) async {
      final backend = MockBackend()..addConfirmedAccount(email);
      final c = await signedIn(locale, backend);
      addTearDown(c.dispose);
      await pumpScreen(tester, c);
      await tapKey(tester, 'privacy-reset');
      await captureApp('sb3b_reset_sheet_$label');
    });

    testWidgets('export intro ($label)', (tester) async {
      final backend = MockBackend()..addConfirmedAccount(email);
      final c = await signedIn(locale, backend);
      addTearDown(c.dispose);
      await pumpScreen(tester, c);
      await tapKey(tester, 'privacy-export');
      await captureApp('sb3b_export_intro_$label');
    });

    testWidgets('export rate limited ($label)', (tester) async {
      final backend = MockBackend()..addConfirmedAccount(email);
      final c = await signedIn(locale, backend);
      addTearDown(c.dispose);
      await pumpScreen(tester, c);
      backend.failNext(
        MockOperation.exportMyData,
        AzmErrorCode.rateLimited,
        details: const <String, Object?>{'retry_after_seconds': 7200},
      );
      await tapKey(tester, 'privacy-export');
      await tapKey(tester, 'privacy-export-start');
      await captureApp('sb3b_export_rate_limited_$label');
    });
  }
}
