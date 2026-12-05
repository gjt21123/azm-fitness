import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/router/save_progress_prompt.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/auth/data/google_identity_source.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/application/feedback_suggestion.dart';
import 'package:azm_app/features/workout/data/feedback_suggestion_store.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/guest_test_support.dart';

/// SA1f (D-029, ADR-0008 §1, `contracts/backend/auth-guest.v1.md`): saving a
/// guest's progress by linking, the identity conflict with no merge, and the
/// prompt after a completed workout. Mocks only; the server answers they mirror
/// (`422 email_exists`, `400 provider_disabled`) were measured by SA1b.
void main() {
  const conflictEmail = 'existing@example.test';
  const accountLocation =
      '${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}';

  ProviderContainer containerWith(
    MockBackend backend, {
    Locale locale = AzmLocales.english,
    List<Override> extra = const <Override>[],
  }) {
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
        workoutSessionStoreProvider.overrideWithValue(
          InMemoryWorkoutSessionStore(),
        ),
        // SEC1: sign-out clears the feedback-suggestion marks too; tests
        // never reach the `shared_preferences` plugin channel.
        feedbackSuggestionStoreProvider.overrideWithValue(
          InMemoryFeedbackSuggestionStore(),
        ),
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
        getReadySecondsProvider.overrideWithValue(0),
        ...extra,
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    return container;
  }

  String locationOf(ProviderContainer container) => container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .path;

  /// A guest who gave the four consents and finished the short onboarding.
  Future<void> onboardedGuest(ProviderContainer container) async {
    final session = container.read(sessionControllerProvider.notifier);
    await session.startAsGuest(
      locale: 'en',
      consentedKinds: onboardingRequiredConsentKinds,
    );
    final backend = container.read(backendProvider);
    await backend.upsertProfilePreferences(
      locale: 'en',
      timezone: 'Asia/Riyadh',
      unitSystem: UnitSystem.metric,
      fitnessLevel: FitnessLevel.beginner,
      trainingDaysPerWeek: 3,
      preferredSessionDurationSeconds: 1200,
    );
    final goals = await backend.fetchGoals(locale: 'en');
    await backend.replaceUserGoals(<String>[goals.first.id]);
    await backend.completeOnboarding();
    await session.refreshProfile();
  }

  Future<void> pumpApp(
    WidgetTester tester,
    ProviderContainer container, {
    String? location,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    if (location != null) {
      container.read(routerProvider).go(location);
      await tester.pumpAndSettle();
    }
  }

  Future<void> openSheetFromAccount(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('account-save-progress')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('save-progress')), findsOneWidget);
  }

  Future<void> saveWithEmail(WidgetTester tester, String email) async {
    await tester.enterText(
      find.byKey(const Key('save-progress-email-field')),
      email,
    );
    await tester.ensureVisible(find.byKey(const Key('save-progress-email')));
    await tester.tap(find.byKey(const Key('save-progress-email')));
    await tester.pumpAndSettle();
  }

  /// Plays the guest's first workout to its end on the controller, after the
  /// UI path started it, and leaves the app on the summary.
  Future<void> completeAWorkout(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    container.read(routerProvider).go(AzmRoutes.homePath);
    await tester.pumpAndSettle();
    await scrollToFirstChallenge(tester);
    await tester.tap(firstChallengeCta);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('workout-start')));
    await tester.pumpAndSettle();

    final controller = container.read(activeWorkoutControllerProvider.notifier);
    // RP3 (d120): a timed first set has no DONE pill; it logs itself at
    // zero, so it is logged on the controller instead.
    final first = container.read(activeWorkoutControllerProvider)!.currentStep!;
    if (first.isTimed) {
      await controller.logSet(durationSeconds: first.durationSeconds);
    } else {
      await tester.ensureVisible(find.byKey(const Key('player-log-set')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('player-log-set')));
    }
    await tester.pumpAndSettle();
    expect(
      container.read(activeWorkoutControllerProvider)!.session.setLogs,
      isNotEmpty,
      reason: 'the first set is logged as completed',
    );
    for (var guard = 0; guard < 80; guard++) {
      final workout = container.read(activeWorkoutControllerProvider);
      if (workout == null || workout.isFinished) break;
      if (workout.phase == WorkoutPhase.activeRest) {
        controller.skipRest();
      } else {
        await controller.skipExercise();
      }
      await tester.pumpAndSettle();
    }
    await (controller.inFlightFlush ?? Future<void>.value());
    await tester.pumpAndSettle();
    expect(
      container.read(activeWorkoutControllerProvider)?.phase,
      WorkoutPhase.completed,
    );
    if (locationOf(container) != workoutSummaryLocation) {
      container.read(routerProvider).go(workoutSummaryLocation);
      await tester.pumpAndSettle();
    }
  }

  group('the prompt after a completed workout', () {
    testWidgets('a guest closing the summary is asked once, and can dismiss', (
      tester,
    ) async {
      final container = containerWith(MockBackend());
      addTearDown(container.dispose);
      await onboardedGuest(container);
      await pumpApp(tester, container);

      await completeAWorkout(tester, container);
      expect(find.byKey(const Key('save-progress')), findsNothing);

      // FB2a: the summary is longer now; scroll its list to the button.
      await tester.scrollUntilVisible(
        find.byKey(const Key('summary-done')),
        200,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('workout-summary')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(find.byKey(const Key('summary-done')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('summary-done')));
      await tester.pumpAndSettle();
      expect(
        locationOf(container),
        '${AzmRoutes.progressPath}/${AzmRoutes.historyPath}',
      );
      expect(find.byKey(const Key('save-progress')), findsOneWidget);

      await tester.tap(find.byKey(const Key('save-progress-not-now')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save-progress')), findsNothing);

      // Moving around the shell does not ask again.
      container.read(routerProvider).go(AzmRoutes.progressPath);
      await tester.pumpAndSettle();
      container.read(routerProvider).go(AzmRoutes.homePath);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save-progress')), findsNothing);
      expect(container.read(saveProgressPromptProvider), isFalse);
    });

    testWidgets('an abandoned workout never asks', (tester) async {
      final container = containerWith(MockBackend());
      addTearDown(container.dispose);
      await onboardedGuest(container);
      await pumpApp(tester, container);
      await scrollToFirstChallenge(tester);
      await tester.tap(firstChallengeCta);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();

      final controller = container.read(
        activeWorkoutControllerProvider.notifier,
      );
      await controller.abandon();
      await tester.pumpAndSettle();
      expect(
        container.read(activeWorkoutControllerProvider)?.phase,
        WorkoutPhase.abandoned,
      );
      await controller.dismiss();
      container.read(routerProvider).go(AzmRoutes.homePath);
      await tester.pumpAndSettle();
      expect(container.read(saveProgressPromptProvider), isFalse);
      expect(find.byKey(const Key('save-progress')), findsNothing);
    });

    testWidgets('a permanent user is never asked', (tester) async {
      final container = containerWith(MockBackend());
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.notifier).signIn();
      await pumpApp(tester, container);
      expect(container.read(sessionControllerProvider).isGuest, isFalse);

      container.read(saveProgressPromptProvider.notifier).request();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save-progress')), findsNothing);
    });
  });

  group('saving with an email', () {
    testWidgets('sends a link and keeps the guest until it is used', (
      tester,
    ) async {
      final backend = MockBackend();
      final container = containerWith(backend);
      addTearDown(container.dispose);
      await onboardedGuest(container);
      await pumpApp(tester, container, location: accountLocation);
      expect(find.text("You're training as a guest"), findsOneWidget);

      await openSheetFromAccount(tester);
      await saveWithEmail(tester, 'new.guest@example.test');

      expect(find.byKey(const Key('save-progress-email-sent')), findsOneWidget);
      expect(find.textContaining('new.guest@example.test'), findsOneWidget);
      expect(backend.pendingLinkedEmail, 'new.guest@example.test');
      expect(container.read(sessionControllerProvider).isGuest, isTrue);

      // The emailed link makes the same user permanent; nothing is copied.
      final userId = container.read(sessionControllerProvider).profile?.userId;
      await backend.handleAuthDeepLink(
        backend.confirmationLinkFor('new.guest@example.test'),
      );
      await container.read(sessionControllerProvider.notifier).signIn();
      final session = container.read(sessionControllerProvider);
      expect(session.isGuest, isFalse);
      expect(session.isOnboarded, isTrue);
      expect(session.profile?.userId, userId);
    });

    testWidgets('rejects an invalid address inline', (tester) async {
      final container = containerWith(MockBackend());
      addTearDown(container.dispose);
      await onboardedGuest(container);
      await pumpApp(tester, container, location: accountLocation);
      await openSheetFromAccount(tester);

      await saveWithEmail(tester, 'not-an-email');
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.byKey(const Key('save-progress-email-sent')), findsNothing);
    });

    testWidgets('an email of another account is a conflict, never a merge', (
      tester,
    ) async {
      final backend = MockBackend()..addConfirmedAccount(conflictEmail);
      final container = containerWith(backend);
      addTearDown(container.dispose);
      await onboardedGuest(container);
      await pumpApp(tester, container, location: accountLocation);
      await openSheetFromAccount(tester);

      await saveWithEmail(tester, 'Existing@Example.test');
      expect(find.byKey(const Key('save-progress-conflict')), findsOneWidget);
      expect(find.textContaining("can't be merged"), findsOneWidget);

      // "Keep training as a guest" goes back without losing anything.
      await tester.tap(find.byKey(const Key('save-progress-conflict-keep')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save-progress-email')), findsOneWidget);
      expect(container.read(sessionControllerProvider).isGuest, isTrue);

      await saveWithEmail(tester, conflictEmail);
      await tester.tap(find.byKey(const Key('save-progress-conflict-sign-in')));
      await tester.pumpAndSettle();
      expect(locationOf(container), AzmRoutes.authPath);
      expect(container.read(sessionControllerProvider).isSignedIn, isFalse);
      expect(backend.hasCurrentSession, isFalse);
    });

    testWidgets('the conflict cannot leave the guest during a workout', (
      tester,
    ) async {
      final backend = MockBackend()..addConfirmedAccount(conflictEmail);
      final container = containerWith(backend);
      addTearDown(container.dispose);
      await onboardedGuest(container);
      await pumpApp(tester, container);

      // Start a workout, then leave the player for Settings → Account.
      await scrollToFirstChallenge(tester);
      await tester.tap(firstChallengeCta);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('workout-start')));
      await tester.pumpAndSettle();
      container.read(activeWorkoutControllerProvider.notifier).pause();
      container.read(routerProvider).go(accountLocation);
      await tester.pumpAndSettle();

      await openSheetFromAccount(tester);
      await saveWithEmail(tester, conflictEmail);
      expect(
        find.byKey(const Key('save-progress-conflict-workout')),
        findsOneWidget,
      );
      final signIn = tester.widget<FilledButton>(
        find.byKey(const Key('save-progress-conflict-sign-in')),
      );
      expect(signIn.onPressed, isNull);

      await container.read(activeWorkoutControllerProvider.notifier).abandon();
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('saving with Google', () {
    testWidgets('is hidden when the build has no client ID', (tester) async {
      final container = containerWith(MockBackend());
      addTearDown(container.dispose);
      await onboardedGuest(container);
      await pumpApp(tester, container, location: accountLocation);
      await openSheetFromAccount(tester);
      expect(find.byKey(const Key('save-progress-google')), findsNothing);
    });

    testWidgets('links on the same user and the guest becomes permanent', (
      tester,
    ) async {
      final backend = MockBackend(googleEnabled: true);
      final container = containerWith(backend);
      addTearDown(container.dispose);
      await onboardedGuest(container);
      final userId = container.read(sessionControllerProvider).profile?.userId;
      await pumpApp(tester, container, location: accountLocation);
      await openSheetFromAccount(tester);

      await tester.tap(find.byKey(const Key('save-progress-google')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save-progress-saved')), findsOneWidget);
      final session = container.read(sessionControllerProvider);
      expect(session.isGuest, isFalse);
      expect(session.profile?.userId, userId);

      // Back on Account: a permanent account sets its password here.
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text("You're signed in"), findsOneWidget);
      await tester.tap(find.byKey(const Key('account-set-password')));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'a-new-password');
      await tester.enterText(fields.at(1), 'a-new-password');
      await tester.tap(find.text('Save password'));
      await tester.pumpAndSettle();
      expect(find.text('Password saved.'), findsOneWidget);
    });

    testWidgets('a Google identity of another account is a conflict', (
      tester,
    ) async {
      final backend = MockBackend(googleEnabled: true)
        ..addConfirmedAccount(const MockGoogleIdentitySource().email);
      final container = containerWith(backend);
      addTearDown(container.dispose);
      await onboardedGuest(container);
      await pumpApp(tester, container, location: accountLocation);
      await openSheetFromAccount(tester);

      await tester.tap(find.byKey(const Key('save-progress-google')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save-progress-conflict')), findsOneWidget);
      expect(container.read(sessionControllerProvider).isGuest, isTrue);
    });

    testWidgets('Google switched off on the server is an error, not a crash', (
      tester,
    ) async {
      // The client has a client ID, the server answers `provider_disabled`.
      final container = containerWith(
        MockBackend(),
        extra: <Override>[
          googleIdentitySourceProvider.overrideWithValue(
            const MockGoogleIdentitySource(),
          ),
        ],
      );
      addTearDown(container.dispose);
      await onboardedGuest(container);
      await pumpApp(tester, container, location: accountLocation);
      await openSheetFromAccount(tester);

      await tester.tap(find.byKey(const Key('save-progress-google')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('save-progress-error')), findsOneWidget);
      expect(
        find.text("Google sign-in isn't available right now."),
        findsOneWidget,
      );
      expect(container.read(sessionControllerProvider).isGuest, isTrue);
    });
  });

  testWidgets('the sheet reads right to left in Arabic', (tester) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.arabic);
    addTearDown(container.dispose);
    await onboardedGuest(container);
    await pumpApp(tester, container, location: accountLocation);
    expect(find.text('أنت تتدرّب كضيف'), findsOneWidget);
    await openSheetFromAccount(tester);

    expect(
      Directionality.of(tester.element(find.byKey(const Key('save-progress')))),
      TextDirection.rtl,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('save-progress')),
        matching: find.text('احفظ تقدّمك'),
      ),
      findsOneWidget,
    );
  });
}
