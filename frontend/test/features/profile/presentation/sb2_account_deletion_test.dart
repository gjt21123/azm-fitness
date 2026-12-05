import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/azm_surfaces.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../support/reminder_test_support.dart';

/// Holds the next probe or deletion call until the test releases it, so the
/// checking and deleting states can be seen (QA2-F26).
class _HoldingBackend extends MockBackend {
  Completer<void>? holdProfile;
  Completer<void>? holdDelete;

  @override
  Future<Profile?> fetchProfile() async {
    final hold = holdProfile;
    holdProfile = null;
    if (hold != null) await hold.future;
    return super.fetchProfile();
  }

  @override
  Future<void> deleteMyAccount() async {
    final hold = holdDelete;
    holdDelete = null;
    if (hold != null) await hold.future;
    return super.deleteMyAccount();
  }
}

class _CountingWorkoutStore extends InMemoryWorkoutSessionStore {
  int clears = 0;

  @override
  Future<void> clear() {
    clears++;
    return super.clear();
  }
}

/// SB2 (ADR-0010 §4, `contracts/backend/rpc-account.v1.md`): the SET-12 flow
/// on mocks. The confirmation gates the call, a permanent user and a guest
/// both delete themselves, every local copy is wiped (locale and theme stay),
/// offline disables the action and queues nothing, a failure keeps everything
/// and offers a retry, and the app returns to its first-launch screen.
void main() {
  const deleteLocation =
      '${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}'
      '/${AzmRoutes.profileAccountDeletePath}';
  const email = 'sb2@example.test';

  late _HoldingBackend backend;
  late InMemoryReminderStore reminderStore;
  late FakeReminderScheduler scheduler;
  late _CountingWorkoutStore workoutStore;

  setUp(() {
    backend = _HoldingBackend()..addConfirmedAccount(email);
    reminderStore = InMemoryReminderStore(
      encodeReminderDocument(ReminderDocument(permissionAsked: true)),
    );
    scheduler = FakeReminderScheduler();
    workoutStore = _CountingWorkoutStore();
    SharedPreferences.setMockInitialValues(<String, Object>{
      'azm.review_prompt_asked.v1': true,
      'azm.paywall_offer_shown.v1.third_workout.user': true,
      'azm.feedback_suggestion.v1': '{}',
      'azm.workout_sounds.v1': false,
      SharedPreferencesLocaleStore.key: 'ar',
      SharedPreferencesThemeModeStore.key: 'dark',
      'other.app.key': 'kept',
    });
  });

  ProviderContainer containerFor(Locale locale) {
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
        workoutSessionStoreProvider.overrideWithValue(workoutStore),
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        ...reminderOverrides(store: reminderStore, scheduler: scheduler),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    return container;
  }

  Future<void> signInPermanent(ProviderContainer container) => container
      .read(sessionControllerProvider.notifier)
      .signInWithPassword(email: email, password: 'password-123');

  Future<void> pumpDeleteScreen(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(deleteLocation);
    await tester.pumpAndSettle();
  }

  String locationOf(ProviderContainer container) => container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .path;

  FilledButton submitButton(WidgetTester tester) => tester.widget<FilledButton>(
    find.byKey(const Key('account-deletion-submit')),
  );

  Future<void> confirmAndDelete(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('account-deletion-confirm')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('account-deletion-submit')),
    );
    await tester.tap(find.byKey(const Key('account-deletion-submit')));
    await tester.pumpAndSettle();
  }

  testWidgets('the action stays disabled until the explicit confirmation', (
    tester,
  ) async {
    final container = containerFor(AzmLocales.english);
    addTearDown(container.dispose);
    await signInPermanent(container);
    await pumpDeleteScreen(tester, container);

    expect(find.text('Permanent deletion'), findsOneWidget);
    expect(find.text('What is deleted'), findsOneWidget);
    expect(find.text('Need help? Email support@azm.app.'), findsOneWidget);
    expect(submitButton(tester).onPressed, isNull);

    await tester.tap(find.byKey(const Key('account-deletion-confirm')));
    await tester.pumpAndSettle();
    expect(submitButton(tester).onPressed, isNotNull);
    expect(backend.deletedAccounts, 0);
  });

  testWidgets(
    'a permanent user deletes the account, the device is wiped and the app '
    'returns to its first-launch screen',
    (tester) async {
      final container = containerFor(AzmLocales.english);
      addTearDown(container.dispose);
      await signInPermanent(container);
      await pumpDeleteScreen(tester, container);

      await confirmAndDelete(tester);

      expect(backend.deletedAccounts, 1);
      expect(find.byKey(const Key('account-deletion-done')), findsOneWidget);
      expect(find.text('Your account was deleted'), findsOneWidget);
      // Local wipe (ADR-0010 §4).
      expect(workoutStore.clears, greaterThanOrEqualTo(1));
      expect(container.read(activeWorkoutControllerProvider), isNull);
      expect(reminderStore.raw, isNull);
      expect(await scheduler.pendingReminderIds(), isEmpty);
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getKeys(), <String>{
        SharedPreferencesLocaleStore.key,
        SharedPreferencesThemeModeStore.key,
        'other.app.key',
      });

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.signedOut,
      );
      expect(locationOf(container), AzmRoutes.welcomePath);
      // The deleted credentials no longer sign in.
      await expectLater(
        container
            .read(sessionControllerProvider.notifier)
            .signInWithPassword(email: email, password: 'password-123'),
        throwsA(anything),
      );
    },
  );

  testWidgets(
    'leaving the deleted state through a tab still ends the session',
    (tester) async {
      final container = containerFor(AzmLocales.english);
      addTearDown(container.dispose);
      await signInPermanent(container);
      await pumpDeleteScreen(tester, container);
      await confirmAndDelete(tester);

      // DR3: the page covers the bottom bar now, so "through a tab" is a
      // navigation elsewhere (a widget or notification deep link).
      expect(find.byType(NavigationBar), findsNothing);
      container.read(routerProvider).go(AzmRoutes.homePath);
      await tester.pumpAndSettle();
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.signedOut,
      );
      expect(locationOf(container), AzmRoutes.welcomePath);
    },
  );

  testWidgets('a guest sees the same path and deletes itself', (tester) async {
    final container = containerFor(AzmLocales.english);
    addTearDown(container.dispose);
    await container
        .read(sessionControllerProvider.notifier)
        .startAsGuest(
          locale: 'en',
          consentedKinds: onboardingRequiredConsentKinds,
        );
    final api = container.read(backendProvider);
    await api.upsertProfilePreferences(
      locale: 'en',
      timezone: 'Asia/Riyadh',
      unitSystem: UnitSystem.metric,
      fitnessLevel: FitnessLevel.beginner,
      trainingDaysPerWeek: 3,
      preferredSessionDurationSeconds: 1200,
    );
    final goals = await api.fetchGoals(locale: 'en');
    await api.replaceUserGoals(<String>[goals.first.id]);
    await api.completeOnboarding();
    await container.read(sessionControllerProvider.notifier).refreshProfile();
    expect(container.read(sessionControllerProvider).isGuest, isTrue);
    await pumpDeleteScreen(tester, container);

    await confirmAndDelete(tester);
    expect(backend.deletedAccounts, 1);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.welcomePath);
  });

  testWidgets(
    'offline disables the action and queues nothing; retry recovers',
    (tester) async {
      final container = containerFor(AzmLocales.english);
      addTearDown(container.dispose);
      await signInPermanent(container);
      backend.failNextWithKind(
        MockOperation.fetchProfile,
        AzmErrorKind.network,
      );
      await pumpDeleteScreen(tester, container);

      expect(find.byKey(const Key('account-deletion-offline')), findsOneWidget);
      // QA2-F30 (ADR-0010 §4): the form stays, the action is disabled and
      // reads "Connect to delete", even once confirmed.
      expect(find.byKey(const Key('account-deletion-form')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('account-deletion-submit')),
          matching: find.text('Connect to delete'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('account-deletion-confirm')));
      await tester.pumpAndSettle();
      expect(submitButton(tester).onPressed, isNull);
      expect(find.byKey(const Key('account-deletion-help')), findsOneWidget);

      await tester.ensureVisible(find.text('Try again'));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('account-deletion-form')), findsOneWidget);
      expect(find.byKey(const Key('account-deletion-offline')), findsNothing);
      expect(submitButton(tester).onPressed, isNotNull);
      expect(find.text('Delete my account'), findsOneWidget);
      expect(backend.deletedAccounts, 0);
    },
  );

  testWidgets(
    'losing the connection during the call keeps the account and the device',
    (tester) async {
      final container = containerFor(AzmLocales.english);
      addTearDown(container.dispose);
      await signInPermanent(container);
      await pumpDeleteScreen(tester, container);
      backend.failNextWithKind(
        MockOperation.deleteMyAccount,
        AzmErrorKind.network,
      );

      await confirmAndDelete(tester);

      expect(find.byKey(const Key('account-deletion-offline')), findsOneWidget);
      expect(backend.deletedAccounts, 0);
      expect(reminderStore.raw, isNotNull);
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getBool('azm.review_prompt_asked.v1'), isTrue);
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.signedIn,
      );
    },
  );

  testWidgets('a server failure shows the error and retries the deletion', (
    tester,
  ) async {
    final container = containerFor(AzmLocales.english);
    addTearDown(container.dispose);
    await signInPermanent(container);
    await pumpDeleteScreen(tester, container);
    backend.failNextWithKind(
      MockOperation.deleteMyAccount,
      AzmErrorKind.server,
    );

    await confirmAndDelete(tester);

    expect(find.byKey(const Key('account-deletion-error')), findsOneWidget);
    expect(find.textContaining('Your account was not deleted'), findsOneWidget);
    expect(backend.deletedAccounts, 0);
    expect(reminderStore.raw, isNotNull);

    await tester.ensureVisible(
      find.byKey(const Key('account-deletion-submit')),
    );
    await tester.tap(find.byKey(const Key('account-deletion-submit')));
    await tester.pumpAndSettle();
    expect(backend.deletedAccounts, 1);
    expect(find.byKey(const Key('account-deletion-done')), findsOneWidget);
  });

  testWidgets('QA2-F08: dark mode draws the danger card and button with '
      'the dark theme roles', (tester) async {
    final container = containerFor(AzmLocales.english);
    addTearDown(container.dispose);
    await signInPermanent(container);
    await container
        .read(themeModeControllerProvider.notifier)
        .select(ThemeMode.dark);
    await pumpDeleteScreen(tester, container);

    final title = tester.widget<Text>(find.text('Permanent deletion'));
    expect(title.style?.color, AzmTokens.dangerOnDark);
    final card = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('Permanent deletion'),
            matching: find.byType(Container),
          )
          .first,
    );
    final decoration = card.decoration! as BoxDecoration;
    expect(decoration.color, AzmSurfaces.dark.card);
    expect(decoration.color, isNot(AzmTokens.dangerTint));

    await tester.tap(find.byKey(const Key('account-deletion-confirm')));
    await tester.pumpAndSettle();
    final style = submitButton(tester).style!;
    expect(
      style.backgroundColor?.resolve(<WidgetState>{}),
      AzmTokens.dangerOnDark,
    );
    expect(style.foregroundColor?.resolve(<WidgetState>{}), AzmTokens.ink);

    // The Settings → Account row that leads here.
    container
        .read(routerProvider)
        .go('${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}');
    await tester.pumpAndSettle();
    final row = tester.widget<Text>(
      find.text('Manage data and delete account'),
    );
    expect(row.style?.color, AzmTokens.dangerOnDark);
  });

  testWidgets('QA2-F08: light mode keeps the danger tint and red', (
    tester,
  ) async {
    final container = containerFor(AzmLocales.english);
    addTearDown(container.dispose);
    await signInPermanent(container);
    await pumpDeleteScreen(tester, container);
    final title = tester.widget<Text>(find.text('Permanent deletion'));
    expect(title.style?.color, AzmTokens.danger);
    final card = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('Permanent deletion'),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((card.decoration! as BoxDecoration).color, AzmTokens.dangerTint);
  });

  testWidgets('QA2-F26: checking shows the probe; deleting shows the spinner, '
      'disables the controls and blocks back', (tester) async {
    final container = containerFor(AzmLocales.english);
    addTearDown(container.dispose);
    await signInPermanent(container);
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    final probe = backend.holdProfile = Completer<void>();
    container.read(routerProvider).go(deleteLocation);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('account-deletion-checking')), findsOneWidget);
    expect(find.text('Checking your connection…'), findsOneWidget);
    probe.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-deletion-form')), findsOneWidget);

    final call = backend.holdDelete = Completer<void>();
    await tester.tap(find.byKey(const Key('account-deletion-confirm')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('account-deletion-submit')),
    );
    await tester.tap(find.byKey(const Key('account-deletion-submit')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Deleting your account…'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('account-deletion-submit')),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(submitButton(tester).onPressed, isNull);
    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const Key('account-deletion-confirm')),
          )
          .onChanged,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const Key('account-deletion-cancel')),
          )
          .onPressed,
      isNull,
    );
    expect(tester.widget<PopScope>(find.byType(PopScope).last).canPop, isFalse);
    call.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-deletion-done')), findsOneWidget);
  });

  testWidgets('Arabic renders right to left with the Arabic copy', (
    tester,
  ) async {
    final container = containerFor(AzmLocales.arabic);
    addTearDown(container.dispose);
    await signInPermanent(container);
    await pumpDeleteScreen(tester, container);

    expect(find.text('حذف نهائي'), findsOneWidget);
    expect(find.text('حذف حسابي'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('حذف نهائي'))),
      TextDirection.rtl,
    );
  });

  test(
    'deleteMyAccount without a session completes as already deleted',
    () async {
      await MockBackend().deleteMyAccount();
    },
  );
}
