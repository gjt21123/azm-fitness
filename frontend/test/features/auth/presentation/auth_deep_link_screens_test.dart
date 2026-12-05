import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/deeplinks/azm_deep_links.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/auth/domain/auth_failure.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/feedback_suggestion.dart';
import 'package:azm_app/features/workout/data/feedback_suggestion_store.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_deep_link_source.dart';

/// UI-02 deep-link entry points, driven the way the OS drives them: a
/// `com.azm.fit://auth/*` link arrives, `AuthDeepLinkListener` hands it to the
/// backend and routes to the screen that owns it, and the screen renders from
/// the session (or the link error) rather than from a token
/// (`contracts/backend/auth-email.v1.md`, client obligations 2 and 3).
void main() {
  const email = 'sara@example.com';
  const password = 'correct-horse-battery';

  late FakeDeepLinkSource links;

  setUp(() => links = FakeDeepLinkSource());
  tearDown(() => links.dispose());

  ProviderContainer containerWith(MockBackend backend) {
    return ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
        deepLinkSourceProvider.overrideWithValue(links),
        // SEC1: the reset ends with a sign-out, which now releases the
        // workout document and the feedback-suggestion marks; tests never
        // reach the `shared_preferences` plugin channel.
        workoutSessionStoreProvider.overrideWithValue(
          InMemoryWorkoutSessionStore(),
        ),
        feedbackSuggestionStoreProvider.overrideWithValue(
          InMemoryFeedbackSuggestionStore(),
        ),
      ],
    );
  }

  /// Boots the app signed out, then delivers [link] as an OS deep link.
  Future<void> pumpAndOpen(
    WidgetTester tester,
    ProviderContainer container,
    Uri link,
  ) async {
    await container
        .read(sessionControllerProvider.notifier)
        .restore(signedIn: false);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();

    links.emit(link);
    await tester.pumpAndSettle();
  }

  String locationOf(ProviderContainer container) => container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .path;

  group('confirmation link', () {
    testWidgets('the emailed link routes to /auth/confirm and shows the '
        'confirmed account', (tester) async {
      final backend = MockBackend(onboarded: false);
      await backend.signUpWithPassword(email: email, password: password);

      final container = containerWith(backend);
      addTearDown(container.dispose);
      await pumpAndOpen(tester, container, backend.confirmationLinkFor(email));

      expect(locationOf(container), AzmRoutes.authConfirmPath);
      expect(find.text('Your email is confirmed'), findsOneWidget);
    });

    testWidgets('continuing from the confirmed screen lands on onboarding', (
      tester,
    ) async {
      final backend = MockBackend(onboarded: false);
      await backend.signUpWithPassword(email: email, password: password);

      final container = containerWith(backend);
      addTearDown(container.dispose);
      await pumpAndOpen(tester, container, backend.confirmationLinkFor(email));

      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await tester.pumpAndSettle();

      expect(locationOf(container), AzmRoutes.onboardingPath);
    });

    testWidgets('an already-used link shows the expired-link state', (
      tester,
    ) async {
      final backend = MockBackend();
      await backend.signUpWithPassword(email: email, password: password);
      await backend.handleAuthDeepLink(backend.confirmationLinkFor(email));

      final container = containerWith(backend);
      addTearDown(container.dispose);
      // The mock now returns GoTrue's expired-link redirect, exactly as the
      // server does when the token has been consumed.
      await pumpAndOpen(tester, container, backend.confirmationLinkFor(email));

      expect(locationOf(container), AzmRoutes.authConfirmPath);
      expect(find.text("There's a problem with this link"), findsOneWidget);
      expect(
        find.text('This link has expired. Request a new one.'),
        findsOneWidget,
      );
    });

    testWidgets('a link carrying nothing shows the invalid-link state', (
      tester,
    ) async {
      final container = containerWith(MockBackend());
      addTearDown(container.dispose);
      await pumpAndOpen(tester, container, Uri.parse(AzmDeepLinks.confirm));

      expect(find.text('This link is not valid.'), findsOneWidget);
    });

    testWidgets('opening the route directly waits, with a way back', (
      tester,
    ) async {
      final container = containerWith(MockBackend());
      addTearDown(container.dispose);
      await container
          .read(sessionControllerProvider.notifier)
          .restore(signedIn: false);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      container.read(routerProvider).go(AzmRoutes.authConfirmPath);
      // Not `pumpAndSettle`: the waiting state animates a progress indicator
      // that never settles. Pump past the page transition instead.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Confirming your email…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.tap(find.text('Back to sign in'));
      await tester.pumpAndSettle();
      expect(locationOf(container), AzmRoutes.authPath);
    });
  });

  group('reset link', () {
    Future<MockBackend> backendWithResetPending() async {
      final backend = MockBackend();
      await backend.signUpWithPassword(email: email, password: password);
      await backend.handleAuthDeepLink(backend.confirmationLinkFor(email));
      await backend.signOut();
      await backend.requestPasswordReset(email: email);
      return backend;
    }

    testWidgets('the emailed link routes to /auth/reset and accepts a new '
        'password', (tester) async {
      final backend = await backendWithResetPending();

      final container = containerWith(backend);
      addTearDown(container.dispose);
      await pumpAndOpen(tester, container, backend.passwordResetLinkFor(email));

      expect(locationOf(container), AzmRoutes.authResetPath);
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'new-password-1',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'new-password-1',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Set password'));
      await tester.pumpAndSettle();

      expect(find.text('Your password was updated'), findsOneWidget);
      // The recovery session is over; the user signs in with the new password.
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.signedOut,
      );
      expect(
        await backend.signInWithPassword(
          email: email,
          password: 'new-password-1',
        ),
        isNotNull,
      );
    });

    testWidgets('an expired reset link never shows the form', (tester) async {
      final backend = await backendWithResetPending();
      backend.expirePasswordResetToken(email);

      final container = containerWith(backend);
      addTearDown(container.dispose);
      await pumpAndOpen(tester, container, backend.passwordResetLinkFor(email));

      expect(find.byType(TextFormField), findsNothing);
      expect(
        find.text('This link has expired. Request a new one.'),
        findsOneWidget,
      );
    });

    testWidgets('a weak password keeps the form and shows the reason', (
      tester,
    ) async {
      final backend = await backendWithResetPending();

      final container = containerWith(backend);
      addTearDown(container.dispose);
      await pumpAndOpen(tester, container, backend.passwordResetLinkFor(email));

      // Long enough for the client rule, refused by the mock's server rule so
      // the server's `weak_password` path is the one under test.
      backend.failNextAuth(
        MockAuthOperation.updatePassword,
        AuthFailureReason.weakPassword,
      );
      await tester.enterText(find.byType(TextFormField).at(0), 'passw0rd-ok');
      await tester.enterText(find.byType(TextFormField).at(1), 'passw0rd-ok');
      await tester.tap(find.widgetWithText(FilledButton, 'Set password'));
      await tester.pumpAndSettle();

      expect(
        find.text('That password is too weak. Use at least 8 characters.'),
        findsOneWidget,
      );
      expect(find.byType(TextFormField), findsNWidgets(2));
    });

    testWidgets('opening the route directly waits for the recovery session', (
      tester,
    ) async {
      final container = containerWith(MockBackend());
      addTearDown(container.dispose);
      await container
          .read(sessionControllerProvider.notifier)
          .restore(signedIn: false);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      container.read(routerProvider).go(AzmRoutes.authResetPath);
      // Not `pumpAndSettle`: the waiting state animates a progress indicator
      // that never settles. Pump past the page transition instead.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('Opening your reset link…'), findsOneWidget);
    });
  });

  testWidgets('a link the app does not own is ignored', (tester) async {
    final container = containerWith(MockBackend());
    addTearDown(container.dispose);
    await pumpAndOpen(
      tester,
      container,
      Uri.parse('com.azm.fit://something/else'),
    );

    // SA1f: a signed-out device stays on "before you start".
    expect(locationOf(container), AzmRoutes.welcomePath);
  });
}
