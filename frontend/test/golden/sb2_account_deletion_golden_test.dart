import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/golden_harness.dart';

/// SB2 goldens: SET-12 (`85:144`) in Arabic RTL and English LTR — the ready
/// form (also at 200% text), offline ("connect to delete"), a failed call with
/// its retry, and the deleted state.
void main() {
  setUpAll(loadAzmGoldenFonts);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  const email = 'sb2-golden@example.test';
  const deleteLocation =
      '${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}'
      '/${AzmRoutes.profileAccountDeletePath}';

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
    c.read(routerProvider).go(deleteLocation);
    await tester.pumpAndSettle();
  }

  Future<void> confirmAndDelete(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('account-deletion-confirm')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('account-deletion-submit')),
    );
    await tester.tap(find.byKey(const Key('account-deletion-submit')));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const Key('account-deletion-form')),
      const Offset(0, 2000),
    );
    await tester.pumpAndSettle();
  }

  Future<void> capture(String name) => expectLater(
    find.byType(Scaffold).first,
    matchesGoldenFile('goldens/$name.png'),
  );

  for (final locale in AzmLocales.supported) {
    final label = locale.languageCode;

    for (final scale in <double>[1.0, 2.0]) {
      final scaleLabel = scale == 1.0 ? '100' : '200';
      testWidgets('ready ($label, $scaleLabel%)', (tester) async {
        final backend = MockBackend()..addConfirmedAccount(email);
        final c = await signedIn(locale, backend);
        addTearDown(c.dispose);
        await pumpScreen(tester, c, textScale: scale);
        await capture('sb2_ready_${label}_$scaleLabel');
      });
    }

    testWidgets('offline ($label)', (tester) async {
      final backend = MockBackend()..addConfirmedAccount(email);
      final c = await signedIn(locale, backend);
      addTearDown(c.dispose);
      backend.failNextWithKind(
        MockOperation.fetchProfile,
        AzmErrorKind.network,
      );
      await pumpScreen(tester, c);
      await capture('sb2_offline_$label');
    });

    testWidgets('failed with retry ($label)', (tester) async {
      final backend = MockBackend()..addConfirmedAccount(email);
      final c = await signedIn(locale, backend);
      addTearDown(c.dispose);
      await pumpScreen(tester, c);
      backend.failNextWithKind(
        MockOperation.deleteMyAccount,
        AzmErrorKind.server,
      );
      await confirmAndDelete(tester);
      await capture('sb2_failed_$label');
    });

    testWidgets('deleted ($label)', (tester) async {
      final backend = MockBackend()..addConfirmedAccount(email);
      final c = await signedIn(locale, backend);
      addTearDown(c.dispose);
      await pumpScreen(tester, c);
      await tester.tap(find.byKey(const Key('account-deletion-confirm')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('account-deletion-submit')),
      );
      await tester.tap(find.byKey(const Key('account-deletion-submit')));
      await tester.pumpAndSettle();
      await capture('sb2_deleted_$label');
    });
  }
}
