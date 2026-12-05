import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/app/theme/azm_theme.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Asserts the localization and direction rules of `AGENTS.md` ("Every
/// user-visible string is localized. Validate both Arabic RTL and English
/// LTR") and the theme rules of `docs/design/TOKENS.md`.
void main() {
  ProviderContainer container() {
    return ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(MockBackend()),
        // SF0: the theme choice is persisted now, and awaiting a real
        // `SharedPreferences` write inside `testWidgets` never completes
        // (the platform channel's reply needs the real event loop, which
        // the fake-async zone does not run). Tests get an in-memory store.
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
      ],
    );
  }

  Future<ProviderContainer> pumpSignedIn(
    WidgetTester tester, {
    Locale? locale,
  }) async {
    final c = container();
    addTearDown(c.dispose);
    if (locale != null) {
      c.read(localeControllerProvider.notifier).select(locale);
    }
    await c.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    return c;
  }

  TextDirection directionOf(WidgetTester tester) {
    // The direction of the app's own subtree, not the test harness wrapper.
    return Directionality.of(tester.element(find.byType(NavigationBar)));
  }

  group('locale and direction', () {
    testWidgets('Arabic renders the whole tree RTL', (tester) async {
      await pumpSignedIn(tester, locale: AzmLocales.arabic);

      expect(directionOf(tester), TextDirection.rtl);
      expect(find.text('التمارين المنزلية'), findsWidgets);
      expect(find.text('HOME WORKOUTS'), findsNothing);
    });

    testWidgets('English renders the whole tree LTR', (tester) async {
      await pumpSignedIn(tester, locale: AzmLocales.english);

      expect(directionOf(tester), TextDirection.ltr);
      // PF4 (p129): English shows the Home title in capitals.
      expect(find.text('HOME WORKOUTS'), findsWidgets);
      expect(find.text('التمارين المنزلية'), findsNothing);
    });

    testWidgets('an unsupported device locale falls back to Arabic RTL', (
      tester,
    ) async {
      // No explicit choice: the resolution callback decides.
      tester.platformDispatcher.localesTestValue = const <Locale>[
        Locale('fr', 'FR'),
      ];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      await pumpSignedIn(tester);

      expect(directionOf(tester), TextDirection.rtl);
      expect(find.text('التمارين المنزلية'), findsWidgets);
    });

    testWidgets('a supported device locale is honoured without a choice', (
      tester,
    ) async {
      tester.platformDispatcher.localesTestValue = const <Locale>[
        Locale('en', 'US'),
      ];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);

      await pumpSignedIn(tester);

      expect(directionOf(tester), TextDirection.ltr);
      expect(find.text('HOME WORKOUTS'), findsWidgets);
    });

    testWidgets('toggling the locale flips direction both ways', (
      tester,
    ) async {
      final c = await pumpSignedIn(tester, locale: AzmLocales.arabic);
      expect(directionOf(tester), TextDirection.rtl);

      c.read(localeControllerProvider.notifier).toggle();
      await tester.pumpAndSettle();
      expect(directionOf(tester), TextDirection.ltr);

      c.read(localeControllerProvider.notifier).toggle();
      await tester.pumpAndSettle();
      expect(directionOf(tester), TextDirection.rtl);
    });

    testWidgets('an unsupported device locale resolves to Arabic', (
      tester,
    ) async {
      expect(
        AzmLocales.resolve(const Locale('fr'), AzmLocales.supported),
        AzmLocales.arabic,
      );
      expect(
        AzmLocales.resolve(const Locale('en', 'GB'), AzmLocales.supported),
        AzmLocales.english,
      );
      expect(AzmLocales.resolve(null, AzmLocales.supported), AzmLocales.arabic);
    });

    testWidgets('the localized app title differs per locale', (tester) async {
      final arabic = await AppL10n.delegate.load(AzmLocales.arabic);
      final english = await AppL10n.delegate.load(AzmLocales.english);

      expect(arabic.appTitle, 'عزم');
      expect(english.appTitle, 'AZM');
    });

    test('both product locales are supported and nothing else is', () {
      expect(AppL10n.supportedLocales, containsAll(AzmLocales.supported));
      expect(AppL10n.supportedLocales.length, AzmLocales.supported.length);
    });
  });

  group('text scaling', () {
    testWidgets('the shell survives 200% text scale without overflow', (
      tester,
    ) async {
      // `TOKENS.md`: "text scaling حتى 200% يجب ألا يكسر الأفعال الأساسية".
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final c = container();
      addTearDown(c.dispose);
      c.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
      await c.read(sessionControllerProvider.notifier).signIn();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(2.0)),
            child: AzmApp(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(NavigationBar), findsOneWidget);
    });
  });

  group('theme', () {
    test('both themes are built from the accepted tokens', () {
      final light = AzmTheme.light();
      final dark = AzmTheme.dark();

      // D-043 (RP1): the palette's primary on light; its light accent is
      // dark mode's `primary` so default Material tints stay legible on the
      // dark page. The light page is the reference `#F8F8F8` (`page`).
      expect(light.colorScheme.primary, AzmTokens.action);
      expect(dark.colorScheme.primary, AzmTokens.actionOnDark);
      expect(light.scaffoldBackgroundColor, AzmTokens.page);
      expect(dark.scaffoldBackgroundColor, AzmTokens.ink);
      expect(light.colorScheme.onSurface, AzmTokens.charcoal);
      expect(dark.colorScheme.onSurface, AzmTokens.surface);
    });

    test('primary actions meet the minimum tap target', () {
      final light = AzmTheme.light();
      final size = light.filledButtonTheme.style!.minimumSize!.resolve(
        <WidgetState>{},
      );
      expect(size!.height, AzmTokens.minTapTarget);
    });

    testWidgets('the theme mode can be switched at runtime', (tester) async {
      final c = await pumpSignedIn(tester);

      await c.read(themeModeControllerProvider.notifier).select(ThemeMode.dark);
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(NavigationBar))).brightness,
        Brightness.dark,
      );

      await c
          .read(themeModeControllerProvider.notifier)
          .select(ThemeMode.light);
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(NavigationBar))).brightness,
        Brightness.light,
      );
    });
  });

  group('configuration', () {
    test(
      'mocks are the default and a partial config cannot reach Supabase',
      () {
        // The compile-time defines are absent in tests, which is the same state
        // as a plain `flutter run`.
        final config = AppConfig.fromEnvironment();
        expect(config.backendMode, BackendMode.mock);
        expect(config.usesMocks, isTrue);
        expect(config.supabaseUrl, isEmpty);
        expect(config.supabasePublishableKey, isEmpty);
      },
    );

    testWidgets('the profile screen names the backend in use', (tester) async {
      final c = await pumpSignedIn(tester, locale: AzmLocales.arabic);
      c.read(routerProvider).go(AzmRoutes.profilePath);
      await tester.pumpAndSettle();

      final arabic = await AppL10n.delegate.load(AzmLocales.arabic);
      expect(find.text(arabic.foundationBackendMock), findsOneWidget);
      expect(find.text('العربية'), findsOneWidget);
    });
  });
}
