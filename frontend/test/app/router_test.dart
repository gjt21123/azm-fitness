import 'dart:async';

import 'package:azm_app/features/catalog/presentation/free_workout_screens.dart';
import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Asserts the navigation map and its two product gates in
/// `docs/design/UI_CONTRACT.md`: no catalog without a session (D-015),
/// onboarding before the shell, and the resume-active-workout branch.
void main() {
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
        // No SharedPreferences channel in a widget test; the active workout is
        // kept in memory.
        workoutSessionStoreProvider.overrideWithValue(
          InMemoryWorkoutSessionStore(),
        ),
      ],
    );
  }

  Future<void> pumpApp(WidgetTester tester, ProviderContainer container) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  String locationOf(ProviderContainer container) {
    final router = container.read(routerProvider);
    return router.routerDelegate.currentConfiguration.uri.path;
  }

  testWidgets('an unresolved session is held on the launch screen', (
    tester,
  ) async {
    final container = containerWith(MockBackend());
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pump();

    expect(locationOf(container), AzmRoutes.launchPath);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  // SA1f: D-029 narrows D-015 to "no session at all", and that device now
  // lands on "before you start" (ADR-0008 §5) rather than sign-in.
  testWidgets('a signed-out user cannot reach the catalog (D-015)', (
    tester,
  ) async {
    final container = containerWith(MockBackend());
    addTearDown(container.dispose);

    await container.read(sessionControllerProvider.notifier).restore();
    await pumpApp(tester, container);
    expect(locationOf(container), AzmRoutes.welcomePath);

    container.read(routerProvider).go(AzmRoutes.exercisesPath);
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.welcomePath);

    for (final path in <String>[
      AzmRoutes.programsPath,
      AzmRoutes.homeChallengesLocation,
      '${AzmRoutes.programsPath}/${MockBackend.knownProgramReleaseId}',
      '${AzmRoutes.programsPath}/${MockBackend.knownProgramReleaseId}/${AzmRoutes.programSchedulePath}',
    ]) {
      container.read(routerProvider).go(path);
      await tester.pumpAndSettle();
      expect(locationOf(container), AzmRoutes.welcomePath);
    }

    // Sign-in stays reachable without a session.
    container.read(routerProvider).go(AzmRoutes.authPath);
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.authPath);
  });

  testWidgets('a signed-in user without onboarding is held there', (
    tester,
  ) async {
    final backend = MockBackend(onboarded: false);
    final container = containerWith(backend);
    addTearDown(container.dispose);

    await container.read(sessionControllerProvider.notifier).signIn();
    await pumpApp(tester, container);
    expect(locationOf(container), AzmRoutes.onboardingPath);

    container.read(routerProvider).go(AzmRoutes.homePath);
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.onboardingPath);
    for (final path in <String>[
      AzmRoutes.programsPath,
      AzmRoutes.homeChallengesLocation,
      '${AzmRoutes.programsPath}/${MockBackend.knownProgramReleaseId}',
      '${AzmRoutes.programsPath}/${MockBackend.knownProgramReleaseId}/${AzmRoutes.programSchedulePath}',
    ]) {
      container.read(routerProvider).go(path);
      await tester.pumpAndSettle();
      expect(locationOf(container), AzmRoutes.onboardingPath);
    }
  });

  testWidgets('completing onboarding releases the shell', (tester) async {
    final backend = MockBackend(onboarded: false);
    final container = containerWith(backend);
    addTearDown(container.dispose);

    await container.read(sessionControllerProvider.notifier).signIn();
    await pumpApp(tester, container);
    expect(locationOf(container), AzmRoutes.onboardingPath);

    backend.setOnboarded(true);
    await container.read(sessionControllerProvider.notifier).refreshProfile();
    await tester.pumpAndSettle();

    expect(locationOf(container), AzmRoutes.homePath);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('an onboarded user lands on Home and can switch branches', (
    tester,
  ) async {
    final container = containerWith(MockBackend());
    addTearDown(container.dispose);

    await container.read(sessionControllerProvider.notifier).signIn();
    await pumpApp(tester, container);
    expect(locationOf(container), AzmRoutes.homePath);

    container.read(routerProvider).go(AzmRoutes.exercisesPath);
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.exercisesPath);

    container.read(routerProvider).go(AzmRoutes.profilePath);
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.profilePath);
  });

  testWidgets('an active workout takes over the launch redirect', (
    tester,
  ) async {
    final backend = MockBackend();
    final container = containerWith(backend);
    addTearDown(container.dispose);

    final enrollment = await backend.enrollInProgram(
      clientEnrollmentId: '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10',
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    final release = await backend.fetchWorkoutRelease(
      locale: 'en',
      workoutReleaseId: MockBackend.workoutReleaseOneId,
    );
    final controller = container.read(activeWorkoutControllerProvider.notifier);
    await controller.start(
      enrollmentId: enrollment.enrollmentId,
      programDayId: 'd1000000-0000-4000-8000-000000000001',
      release: release!,
      contentLocale: 'en',
    );
    await container.read(sessionControllerProvider.notifier).signIn();
    await pumpApp(tester, container);

    expect(
      locationOf(container),
      '${AzmRoutes.workoutPath}/${AzmRoutes.workoutPlayerPath}',
    );

    // Ending the workout and clearing it returns the launch redirect to Home.
    await controller.abandon();
    await tester.pumpAndSettle();
    await controller.dismiss();
    container.read(routerProvider).go(AzmRoutes.launchPath);
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.homePath);
  });

  testWidgets('a failed restore keeps the launch screen with a retry', (
    tester,
  ) async {
    final backend = MockBackend();
    backend.failNextWithKind(MockOperation.fetchProfile, AzmErrorKind.server);
    final container = containerWith(backend);
    addTearDown(container.dispose);

    await container.read(sessionControllerProvider.notifier).signIn();
    await pumpApp(tester, container);

    expect(
      container.read(sessionControllerProvider).status,
      SessionStatus.restoreFailed,
    );
    expect(locationOf(container), AzmRoutes.launchPath);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);

    // The retry succeeds and the app moves on.
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(locationOf(container), AzmRoutes.homePath);
  });

  testWidgets('an expired session signs the user out instead of failing', (
    tester,
  ) async {
    final backend = MockBackend();
    backend.failNextWithKind(
      MockOperation.fetchProfile,
      AzmErrorKind.authExpired,
    );
    final container = containerWith(backend);
    addTearDown(container.dispose);

    await container.read(sessionControllerProvider.notifier).signIn();
    await pumpApp(tester, container);

    expect(locationOf(container), AzmRoutes.welcomePath);
  });

  testWidgets('an unknown path renders the localized not-found page', (
    tester,
  ) async {
    final container = containerWith(MockBackend());
    addTearDown(container.dispose);

    container.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
    await container.read(sessionControllerProvider.notifier).signIn();
    await pumpApp(tester, container);

    container.read(routerProvider).go('/does-not-exist');
    await tester.pumpAndSettle();

    // The error page is localized like every other screen; only the path
    // itself is verbatim.
    expect(find.text('الصفحة غير موجودة'), findsOneWidget);
    expect(find.text('المسار: /does-not-exist'), findsOneWidget);
  });

  testWidgets('a deep link into a nested route is honoured once signed in', (
    tester,
  ) async {
    final container = containerWith(MockBackend());
    addTearDown(container.dispose);

    await container.read(sessionControllerProvider.notifier).signIn();
    await pumpApp(tester, container);

    const path =
        '${AzmRoutes.programsPath}'
        '/9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d'
        '/${AzmRoutes.programSchedulePath}';
    container.read(routerProvider).go(path);
    await tester.pumpAndSettle();

    expect(locationOf(container), path);
  });

  testWidgets(
    'Discover renders the mock free workouts, then the forced error state',
    (tester) async {
      final backend = MockBackend();
      final container = containerWith(backend);
      addTearDown(container.dispose);

      container
          .read(localeControllerProvider.notifier)
          .select(AzmLocales.arabic);
      await container.read(sessionControllerProvider.notifier).signIn();
      await pumpApp(tester, container);

      container.read(routerProvider).go(AzmRoutes.exercisesPath);
      await tester.pumpAndSettle();
      // RP4: the Discover tab leads with the free workouts (the featured
      // banner is the first beginner workout, "Full body A").
      expect(find.text('الجسم كاملاً أ'), findsWidgets);

      backend.failNextWithKind(
        MockOperation.fetchFreeWorkoutListings,
        AzmErrorKind.server,
      );
      // PI2a: Home's curated sections keep the listing read alive across
      // the tabs, so the next read is forced here.
      container.invalidate(
        freeWorkoutListingsProvider(AzmLocales.arabic.languageCode),
      );
      container.read(routerProvider).go(AzmRoutes.homePath);
      await tester.pumpAndSettle();
      container.read(routerProvider).go(AzmRoutes.exercisesPath);
      await tester.pumpAndSettle();

      expect(
        find.byIcon(Icons.error_outline),
        findsOneWidget,
        reason: 'an error must not be carried by colour alone',
      );
    },
  );

  for (final locale in AzmLocales.supported) {
    testWidgets(
      'DR15 standalone list has Home fallback (${locale.languageCode})',
      (tester) async {
        final backend = MockBackend()..freeAccessUntil = DateTime.utc(2099);
        final container = containerWith(backend);
        addTearDown(container.dispose);
        container.read(localeControllerProvider.notifier).select(locale);
        await container.read(sessionControllerProvider.notifier).signIn();
        await pumpApp(tester, container);
        final router = container.read(routerProvider);
        router.go(AzmRoutes.programsPath);
        await tester.pumpAndSettle();
        expect(router.canPop(), isFalse);
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byType(BackButton), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(locationOf(container), AzmRoutes.homePath);
        expect(find.byType(NavigationBar), findsOneWidget);
      },
    );

    testWidgets(
      'DR15 deep-link map and free Start remain usable (${locale.languageCode})',
      (tester) async {
        final backend = MockBackend()..freeAccessUntil = DateTime.utc(2099);
        final container = containerWith(backend);
        addTearDown(container.dispose);
        container.read(localeControllerProvider.notifier).select(locale);
        await container.read(sessionControllerProvider.notifier).signIn();
        await pumpApp(tester, container);
        final router = container.read(routerProvider);
        router.go(
          '${AzmRoutes.programsPath}/${MockBackend.knownProgramReleaseId}',
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('program-detail')), findsOneWidget);
        expect(find.byKey(const Key('program-paywall')), findsNothing);
        expect(find.byType(NavigationBar), findsNothing);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(locationOf(container), AzmRoutes.programsPath);
        final start = find.byKey(
          const Key('program-card-cta-${MockBackend.knownProgramReleaseId}'),
        );
        await tester.ensureVisible(start);
        await tester.pumpAndSettle();
        await tester.tap(start);
        await tester.pumpAndSettle();
        expect(router.state.uri.path, AzmRoutes.workoutPath);
        expect(find.byKey(const Key('workout-preview')), findsOneWidget);
        expect(
          (await backend.fetchActiveEnrollment(locale: locale.languageCode))
              ?.release
              .id,
          MockBackend.knownProgramReleaseId,
        );
        expect(router.canPop(), isTrue);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(router.state.uri.path, AzmRoutes.programsPath);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(router.state.uri.path, AzmRoutes.homePath);
        // A direct Day 1 link still resolves as a root preview; list-only
        // push behavior must not alter deep-link stack construction.
        final enrollment = await backend.fetchActiveEnrollment(
          locale: locale.languageCode,
        );
        final directDay = Uri(
          path: '/workout',
          queryParameters: {'day': enrollment!.release.days.first.id},
        );
        router.go(directDay.toString());
        await tester.pumpAndSettle();
        expect(router.state.uri, directDay);
        expect(find.byKey(const Key('workout-preview')), findsOneWidget);
        expect(router.canPop(), isFalse);
        expect(find.byType(BackButton), findsNothing);
      },
    );
  }

  // DR3 (PARITY-AUDIT-2 X6): the bar shows on the tab roots only; nested
  // routes and pages a tab pushes open over it.
  group('DR3 pushed-page chrome', () {
    Finder bar() => find.byType(NavigationBar);

    testWidgets('nested routes open on the root navigator, with no bar', (
      tester,
    ) async {
      final container = containerWith(MockBackend());
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.notifier).signIn();
      await pumpApp(tester, container);
      final router = container.read(routerProvider);

      for (final tab in AzmRoutes.shellBranches) {
        router.go(tab);
        await tester.pumpAndSettle();
        expect(bar(), findsOneWidget, reason: tab);
      }
      router.go(AzmRoutes.programsPath);
      await tester.pumpAndSettle();
      expect(bar(), findsNothing, reason: 'the standalone programme catalog');

      for (final nested in <String>[
        '${AzmRoutes.progressPath}/${AzmRoutes.historyPath}',
        AzmRoutes.remindersFullPath,
        '${AzmRoutes.profilePath}/${AzmRoutes.profileLanguagePath}',
        '${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}',
        '${AzmRoutes.exercisesPath}/${AzmRoutes.freeWorkoutsPath}',
        '${AzmRoutes.programsPath}/9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d',
        '${AzmRoutes.programsPath}/9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d'
            '/${AzmRoutes.programSchedulePath}',
      ]) {
        router.go(nested);
        await tester.pumpAndSettle();
        expect(locationOf(container), nested);
        expect(bar(), findsNothing, reason: nested);
      }

      // Back from a pushed History returns to the tab with its bar.
      router.go(AzmRoutes.progressPath);
      await tester.pumpAndSettle();
      unawaited(
        router.push('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}'),
      );
      await tester.pumpAndSettle();
      expect(bar(), findsNothing);
      router.pop();
      await tester.pumpAndSettle();
      expect(locationOf(container), AzmRoutes.progressPath);
      expect(bar(), findsOneWidget);
    });

    testWidgets('a settings sub-page pushed from the tab covers the bar', (
      tester,
    ) async {
      final container = containerWith(MockBackend());
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.notifier).signIn();
      await pumpApp(tester, container);
      container.read(routerProvider).go(AzmRoutes.profilePath);
      await tester.pumpAndSettle();
      expect(bar(), findsOneWidget);

      await tester.tap(find.byKey(const Key('settings-general')));
      await tester.pumpAndSettle();
      expect(bar(), findsNothing);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(bar(), findsOneWidget);
    });

    testWidgets('History shows Done only after a workout (p112, not p072)', (
      tester,
    ) async {
      final container = containerWith(MockBackend());
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.notifier).signIn();
      await pumpApp(tester, container);
      final router = container.read(routerProvider);

      router.go('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('history-done')), findsNothing);

      router.go(AzmRoutes.historyAfterWorkoutLocation());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('history-done')), findsOneWidget);
      expect(bar(), findsNothing);
    });
  });
}
