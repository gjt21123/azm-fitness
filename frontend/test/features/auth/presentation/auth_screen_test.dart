import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// UI-02: sign-in, sign-up, confirmation pending, forgot password, and their
/// validation/submitting/error states, in both locales.
void main() {
  const email = 'sara@example.com';
  const password = 'correct-horse-battery';

  ProviderContainer containerWith(MockBackend backend, {Locale? locale}) {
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
        // SF0: the theme choice is persisted now, and awaiting a real
        // `SharedPreferences` write inside `testWidgets` never completes
        // (the platform channel's reply needs the real event loop, which
        // the fake-async zone does not run). Tests get an in-memory store.
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
      ],
    );
    if (locale != null) {
      container.read(localeControllerProvider.notifier).select(locale);
    }
    return container;
  }

  Future<void> pumpSignedOut(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    await container
        .read(sessionControllerProvider.notifier)
        .restore(signedIn: false);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    // SA1f (D-029): a signed-out device opens on "before you start"; a
    // returning user takes "I already have an account" to this screen.
    container.read(routerProvider).go(AzmRoutes.authPath);
    await tester.pumpAndSettle();
  }

  String locationOf(ProviderContainer container) {
    final router = container.read(routerProvider);
    return router.routerDelegate.currentConfiguration.uri.path;
  }

  group('sign in', () {
    testWidgets('DEF-19: a field error clears as soon as the field is fixed', (
      tester,
    ) async {
      final container = containerWith(
        MockBackend(),
        locale: AzmLocales.english,
      );
      addTearDown(container.dispose);
      await pumpSignedOut(tester, container);

      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('Enter an email address.'), findsOneWidget);
      expect(find.text('Enter a password.'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), email);
      await tester.pumpAndSettle();
      expect(find.text('Enter an email address.'), findsNothing);
      expect(
        find.text('Enter a password.'),
        findsOneWidget,
        reason: 'the untouched field keeps its own error',
      );
    });

    testWidgets('DEF-19: the server error goes on the first edit', (
      tester,
    ) async {
      final backend = MockBackend();
      await backend.signUpWithPassword(email: email, password: password);
      await backend.handleAuthDeepLink(backend.confirmationLinkFor(email));
      final container = containerWith(backend, locale: AzmLocales.english);
      addTearDown(container.dispose);
      await pumpSignedOut(tester, container);

      await tester.enterText(find.byType(TextFormField).at(0), email);
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'wrong-password',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
      const wrong = 'That email or password is not correct.';
      expect(find.text(wrong), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(1), password);
      await tester.pumpAndSettle();
      expect(find.text(wrong), findsNothing);
    });

    testWidgets('empty submission shows validation errors', (tester) async {
      final container = containerWith(
        MockBackend(),
        locale: AzmLocales.english,
      );
      addTearDown(container.dispose);
      await pumpSignedOut(tester, container);

      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(find.text('Enter an email address.'), findsOneWidget);
      expect(find.text('Enter a password.'), findsOneWidget);
      expect(locationOf(container), AzmRoutes.authPath);
    });

    testWidgets('invalid credentials show a localized error and stay put', (
      tester,
    ) async {
      final backend = MockBackend();
      await backend.signUpWithPassword(email: email, password: password);
      await backend.handleAuthDeepLink(backend.confirmationLinkFor(email));

      final container = containerWith(backend, locale: AzmLocales.english);
      addTearDown(container.dispose);
      await pumpSignedOut(tester, container);

      await tester.enterText(find.byType(TextFormField).at(0), email);
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'wrong-password',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();

      expect(
        find.text('That email or password is not correct.'),
        findsOneWidget,
      );
      expect(locationOf(container), AzmRoutes.authPath);
    });

    testWidgets('correct credentials sign the user in (Arabic RTL)', (
      tester,
    ) async {
      final backend = MockBackend(onboarded: true);
      await backend.signUpWithPassword(email: email, password: password);
      await backend.handleAuthDeepLink(backend.confirmationLinkFor(email));

      final container = containerWith(backend, locale: AzmLocales.arabic);
      addTearDown(container.dispose);
      await pumpSignedOut(tester, container);

      expect(find.text('تسجيل الدخول'), findsWidgets);
      await tester.enterText(find.byType(TextFormField).at(0), email);
      await tester.enterText(find.byType(TextFormField).at(1), password);
      await tester.tap(find.widgetWithText(FilledButton, 'تسجيل الدخول'));
      await tester.pumpAndSettle();

      expect(locationOf(container), AzmRoutes.homePath);
    });
  });

  group('sign up', () {
    testWidgets('mismatched passwords are rejected client-side', (
      tester,
    ) async {
      final container = containerWith(
        MockBackend(),
        locale: AzmLocales.english,
      );
      addTearDown(container.dispose);
      await pumpSignedOut(tester, container);

      await tester.tap(find.text("Don't have an account? Create one"));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), email);
      await tester.enterText(find.byType(TextFormField).at(1), password);
      await tester.enterText(find.byType(TextFormField).at(2), 'different');
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      expect(find.text('Passwords do not match.'), findsOneWidget);
    });

    testWidgets('a successful sign-up shows the confirmation-pending panel', (
      tester,
    ) async {
      final backend = MockBackend();
      final container = containerWith(backend, locale: AzmLocales.english);
      addTearDown(container.dispose);
      await pumpSignedOut(tester, container);

      await tester.tap(find.text("Don't have an account? Create one"));
      await tester.pumpAndSettle();
      expect(find.text('Create account'), findsWidgets);

      await tester.enterText(find.byType(TextFormField).at(0), email);
      await tester.enterText(find.byType(TextFormField).at(1), password);
      await tester.enterText(find.byType(TextFormField).at(2), password);
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      expect(find.textContaining(email), findsOneWidget);
      expect(backend.confirmationTokenFor(email), isNotNull);

      await tester.tap(
        find.widgetWithText(FilledButton, 'Resend confirmation email'),
      );
      await tester.pumpAndSettle();
      expect(find.text('We re-sent the confirmation email.'), findsOneWidget);
    });

    testWidgets('signing up with an already confirmed email still shows the '
        'confirmation-pending panel', (tester) async {
      final backend = MockBackend();
      await backend.signUpWithPassword(email: email, password: password);
      await backend.handleAuthDeepLink(backend.confirmationLinkFor(email));

      final container = containerWith(backend, locale: AzmLocales.english);
      addTearDown(container.dispose);
      await pumpSignedOut(tester, container);

      await tester.tap(find.text("Don't have an account? Create one"));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).at(0), email);
      await tester.enterText(find.byType(TextFormField).at(1), password);
      await tester.enterText(find.byType(TextFormField).at(2), password);
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      // GoTrue never tells the client that an address is taken, so the UI
      // shows the same "check your inbox" panel
      // (`contracts/backend/auth-email.v1.md`, client obligation 4).
      expect(find.textContaining(email), findsOneWidget);
      expect(find.text('Confirm your email'), findsWidgets);
    });
  });

  group('forgot password', () {
    testWidgets('requesting a reset link shows the non-enumerating notice', (
      tester,
    ) async {
      final container = containerWith(
        MockBackend(),
        locale: AzmLocales.english,
      );
      addTearDown(container.dispose);
      await pumpSignedOut(tester, container);

      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.text('Forgot password'), findsWidgets);

      await tester.enterText(find.byType(TextFormField).at(0), email);
      await tester.tap(find.widgetWithText(FilledButton, 'Send reset link'));
      await tester.pumpAndSettle();

      expect(
        find.text('If an account exists for that email, we sent a reset link.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Back to sign in'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsWidgets);
    });
  });

  group('accessibility', () {
    // SDN (2026-09-10): found while investigating an owner-reported
    // near-unreadable secondary button on the sign-up screen.
    // `_ModeSwitchCard` hardcodes its background to `AzmTokens.card` (always
    // white) but, before this fix, left its label on the ambient theme text
    // colour, which is near-white (`AzmTokens.surface`) in dark mode —
    // near-white text on a white card. Reproduced empirically: the resolved
    // label colour was `#FAFAF8` on a `#FFFFFF` Material before the fix in
    // `auth_screen.dart` pinned it to `AzmTokens.ink`. Not a D-023/
    // `AzmTokens.action` regression: this card never reads `action`.
    testWidgets(
      'the mode-switch card meets the contrast guideline in dark mode '
      '(sign-up)',
      (tester) async {
        final handle = tester.ensureSemantics();
        final container = containerWith(
          MockBackend(),
          locale: AzmLocales.english,
        );
        addTearDown(container.dispose);
        await container
            .read(themeModeControllerProvider.notifier)
            .select(ThemeMode.dark);
        await pumpSignedOut(tester, container);

        await tester.tap(find.text("Don't have an account? Create one"));
        await tester.pumpAndSettle();
        expect(find.text('Already have an account? Sign in'), findsOneWidget);

        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      },
    );

    testWidgets(
      'the mode-switch card meets the contrast guideline in dark mode '
      '(sign-in)',
      (tester) async {
        final handle = tester.ensureSemantics();
        final container = containerWith(
          MockBackend(),
          locale: AzmLocales.english,
        );
        addTearDown(container.dispose);
        await container
            .read(themeModeControllerProvider.notifier)
            .select(ThemeMode.dark);
        await pumpSignedOut(tester, container);

        expect(find.text("Don't have an account? Create one"), findsOneWidget);

        await expectLater(tester, meetsGuideline(textContrastGuideline));
        handle.dispose();
      },
    );
  });
}
