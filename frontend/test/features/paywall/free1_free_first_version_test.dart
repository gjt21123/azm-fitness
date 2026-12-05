import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/mocks/mock_billing.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/presentation/exercise_workouts.dart';
import 'package:azm_app/features/paywall/application/paywall_offer_controller.dart';
import 'package:azm_app/features/paywall/application/premium_providers.dart';
import 'package:azm_app/features/paywall/data/paywall_offer_store.dart';
import 'package:azm_app/features/paywall/domain/premium.dart';
import 'package:azm_app/features/paywall/presentation/paywall_offer_card.dart';
import 'package:azm_app/features/paywall/presentation/paywall_sheet.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/review/application/review_prompt_controller.dart';
import 'package:azm_app/features/review/data/review_prompt_store.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/discover_test_helpers.dart';
import '../../support/workout_test_harness.dart';

/// A mock whose history holds [completed] completed sessions (the soft
/// offers count them), whose "workouts with this exercise" read names the
/// Premium `full-body-circuit` free workout, and whose free-access read can
/// be held open.
class _Free1Backend extends MockBackend {
  _Free1Backend({this.completed = 0});

  final int completed;

  /// When set, `fetchFreeAccessUntil` waits for it (a pending read).
  Completer<void>? freeAccessGate;

  @override
  Future<DateTime?> fetchFreeAccessUntil() async {
    await freeAccessGate?.future;
    return super.fetchFreeAccessUntil();
  }

  @override
  Future<List<WorkoutSessionSummary>> fetchSessionHistory() async =>
      <WorkoutSessionSummary>[
        for (var i = 0; i < completed; i++)
          WorkoutSessionSummary(
            id: 'history-$i',
            clientSessionId: 'history-client-$i',
            planDayId: Fixture.dayOne,
            status: WorkoutSessionStatus.completed,
            startedAt: DateTime.utc(2026, 8, 1 + i),
          ),
      ];

  @override
  Future<List<ExerciseWorkoutView>> fetchWorkoutsWithExercise({
    required String locale,
    required String exerciseReleaseId,
  }) async => <ExerciseWorkoutView>[
    ExerciseWorkoutView(
      workoutReleaseId: FreeWorkoutFixtures.premiumReleaseId,
      title: 'Full-body circuit',
      estimatedDurationSeconds: 1080,
    ),
  ];
}

/// FREE1 (D-044): the first version is free with no ads. While a global
/// free-access window holds (`public.free_access_state`), no Premium surface
/// shows anywhere and every programme and free workout can be enrolled in or
/// started. Each surface SP1, SP1b and UX1 added is pinned here with the
/// window active and inactive (the inactive case keeps ADR-0009's dormant
/// behaviour for later).
void main() {
  late _Free1Backend backend;
  late ProviderContainer container;
  late InMemoryPaywallOfferStore offers;
  final now = DateTime.now().toUtc();

  /// The far-future window the runbook sets for the first version.
  final firstVersionWindow = DateTime.utc(2099);

  ProviderContainer containerWith({Locale locale = AzmLocales.english}) {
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
        billingStoreProvider.overrideWithValue(MockBillingStore()),
        premiumClockProvider.overrideWithValue(() => now),
        paywallOfferStoreProvider.overrideWithValue(offers),
        // The review has had its turn, so a summary is free for the offer.
        reviewPromptStoreProvider.overrideWithValue(
          InMemoryReviewPromptStore(true),
        ),
        // ...and so has the reminder offer (SP1b-D01).
        postWorkoutReminderOfferGateProvider.overrideWithValue(
          const NoReminderOfferGate(),
        ),
        workoutSessionStoreProvider.overrideWithValue(
          InMemoryWorkoutSessionStore(),
        ),
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
        getReadySecondsProvider.overrideWithValue(0),
      ],
    );
    c.read(localeControllerProvider.notifier).select(locale);
    return c;
  }

  setUp(() {
    backend = _Free1Backend();
    offers = InMemoryPaywallOfferStore();
  });

  Future<void> signedIn(
    WidgetTester tester, {
    required bool freeAccess,
    Locale locale = AzmLocales.english,
    bool settle = true,
  }) async {
    backend.freeAccessUntil = freeAccess ? firstVersionWindow : null;
    container = containerWith(locale: locale);
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.notifier).signIn();
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    if (settle) await tester.pumpAndSettle();
  }

  Future<void> go(WidgetTester tester, String location) async {
    container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  String currentLocation() => container
      .read(routerProvider)
      .routerDelegate
      .currentConfiguration
      .uri
      .toString();

  /// No Premium wording, badge, lock or paywall on the current screen.
  void noPremiumSurface() {
    expect(find.textContaining('Premium'), findsNothing);
    expect(find.textContaining('بريميوم'), findsNothing);
    expect(find.byIcon(Icons.lock_outline), findsNothing);
    expect(find.byIcon(Icons.workspace_premium_outlined), findsNothing);
    expect(find.byKey(const Key('paywall')), findsNothing);
  }

  final gatedBadge = Key(
    'program-premium-badge-${MockBackend.gatedProgramReleaseId}',
  );
  const premiumRow = 'free-workout-full-body-circuit';
  const premiumLock = Key('free-workout-lock-full-body-circuit');
  const freeWorkoutsPath =
      '${AzmRoutes.exercisesPath}/${AzmRoutes.freeWorkoutsPath}';

  group('programme catalog badge', () {
    testWidgets('free access: no Premium badge on any card', (tester) async {
      await signedIn(tester, freeAccess: true);
      await go(tester, AzmRoutes.programsPath);
      expect(find.byKey(const Key('program-list')), findsOneWidget);
      expect(find.byKey(gatedBadge), findsNothing);
      noPremiumSurface();
    });

    testWidgets('no free access: the gated card keeps its badge', (
      tester,
    ) async {
      await signedIn(tester, freeAccess: false);
      await go(tester, AzmRoutes.programsPath);
      expect(find.byKey(gatedBadge), findsOneWidget);
    });
  });

  group('programme detail', () {
    for (final locale in <Locale>[AzmLocales.english, AzmLocales.arabic]) {
      testWidgets('free access: no pill, no "Unlock with Premium"; Enrol '
          'enrols (${locale.languageCode})', (tester) async {
        await signedIn(tester, freeAccess: true, locale: locale);
        await go(
          tester,
          programDetailLocation(MockBackend.gatedProgramReleaseId),
        );
        expect(find.byKey(const Key('program-premium-badge')), findsNothing);
        expect(find.byKey(const Key('program-locked-body')), findsNothing);
        expect(find.byKey(const Key('program-paywall')), findsNothing);
        noPremiumSurface();

        await tapKey(tester, 'program-enroll');
        expect(find.byKey(const Key('paywall')), findsNothing);
        expect(
          currentLocation(),
          // RP2 (d097): "Go" enrols and opens the programme's first day.
          startsWith('/workout?day='),
        );
      });
    }

    testWidgets('no free access: the pill and "Unlock with Premium" show', (
      tester,
    ) async {
      await signedIn(tester, freeAccess: false);
      await go(
        tester,
        programDetailLocation(MockBackend.gatedProgramReleaseId),
      );
      expect(find.byKey(const Key('program-premium-badge')), findsOneWidget);
      expect(find.byKey(const Key('program-paywall')), findsOneWidget);
      expect(find.byKey(const Key('program-enroll')), findsNothing);
    });
  });

  group('Discover free-workout rows', () {
    testWidgets('free access: a Premium row is a plain row whose preview '
        'starts', (tester) async {
      await signedIn(tester, freeAccess: true);
      await go(tester, freeWorkoutsPath);
      await scrollFreeWorkoutListTo(tester, find.text('Full-body circuit'));
      expect(find.text('Full-body circuit'), findsOneWidget);
      expect(find.byKey(premiumLock), findsNothing);
      noPremiumSurface();

      await tapKey(tester, premiumRow);
      expect(find.byKey(const Key('paywall')), findsNothing);
      expect(find.byKey(const Key('workout-preview')), findsOneWidget);
      noPremiumSurface();

      await tapKey(tester, 'workout-start');
      expect(find.byKey(const Key('paywall')), findsNothing);
      expect(find.byKey(const Key('player-start-entitlement')), findsNothing);
      final workout = container.read(activeWorkoutControllerProvider);
      expect(workout, isNotNull);
      expect(workout!.session.isFree, isTrue);

      // Stop the running player's ticker before the tree is torn down.
      await container.read(activeWorkoutControllerProvider.notifier).discard();
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('free access: the row reads no "Premium, locked" to a '
        'screen reader (Arabic)', (tester) async {
      final handle = tester.ensureSemantics();
      await signedIn(tester, freeAccess: true, locale: AzmLocales.arabic);
      await go(tester, freeWorkoutsPath);
      expect(find.bySemanticsLabel(RegExp('بريميوم')), findsNothing);
      handle.dispose();
    });

    testWidgets('no free access: the row keeps its lock and opens the '
        'paywall', (tester) async {
      await signedIn(tester, freeAccess: false);
      await go(tester, freeWorkoutsPath);
      await scrollFreeWorkoutListTo(tester, find.byKey(premiumLock));
      expect(find.byKey(premiumLock), findsOneWidget);
      await tapKey(tester, premiumRow);
      expect(find.byKey(const Key('paywall')), findsOneWidget);
    });
  });

  group('"workouts with this exercise" rows', () {
    Future<void> pumpSheet(WidgetTester tester, {required bool freeAccess}) {
      return signedIn(tester, freeAccess: freeAccess).then((_) async {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              locale: AzmLocales.english,
              supportedLocales: AzmLocales.supported,
              localizationsDelegates: const <LocalizationsDelegate<Object>>[
                AppL10n.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: const Scaffold(
                body: SingleChildScrollView(
                  child: WorkoutsWithExerciseSheet(exerciseReleaseId: 'x'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      });
    }

    testWidgets('free access: a Premium free workout reads as a ready-made '
        'workout and leads to its preview', (tester) async {
      await pumpSheet(tester, freeAccess: true);
      final row = find.byKey(
        Key('exercise-workout-${FreeWorkoutFixtures.premiumReleaseId}'),
      );
      expect(row, findsOneWidget);
      expect(find.textContaining('Ready-made workout'), findsOneWidget);
      noPremiumSurface();
    });

    test('the destination is the free preview unless Premium locks', () async {
      final view = ExerciseWorkoutView(
        workoutReleaseId: FreeWorkoutFixtures.premiumReleaseId,
      );
      final listings = await MockBackend().fetchFreeWorkoutListings(
        locale: 'en',
      );
      expect(
        exerciseWorkoutDestination(
          view,
          listings: listings,
          premiumLocks: false,
        ),
        (
          ExerciseWorkoutKind.free,
          AzmRoutes.freeWorkoutPreviewLocation(
            FreeWorkoutFixtures.premiumReleaseId,
          ),
        ),
      );
      expect(
        exerciseWorkoutDestination(view, listings: listings).$1,
        ExerciseWorkoutKind.freePremium,
      );
    });

    testWidgets('no free access: it reads "Premium" with a lock', (
      tester,
    ) async {
      await pumpSheet(tester, freeAccess: false);
      expect(find.textContaining('Premium'), findsOneWidget);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
    });
  });

  group('soft offer at the end of onboarding (Home)', () {
    const welcomeOffer = Key('paywall-offer-onboardingEnd');

    Future<void> finishOnboarding(WidgetTester tester, bool freeAccess) async {
      backend = _Free1Backend(completed: 1);
      await signedIn(tester, freeAccess: freeAccess);
      await container
          .read(paywallOfferControllerProvider.notifier)
          .onOnboardingFinished();
      await go(tester, AzmRoutes.homePath);
    }

    testWidgets('free access: no offer, and none is spent', (tester) async {
      await finishOnboarding(tester, true);
      expect(find.byKey(welcomeOffer), findsNothing);
      noPremiumSurface();
      final userId = container.read(sessionControllerProvider).profile!.userId;
      expect(
        await offers.hasShown(PaywallOfferKind.onboardingEnd, userId),
        isFalse,
      );
    });

    testWidgets('no free access: a returning user sees it', (tester) async {
      await finishOnboarding(tester, false);
      expect(find.byKey(welcomeOffer), findsOneWidget);
    });
  });

  group('soft offer after the third workout (summary)', () {
    const workoutOffer = Key('paywall-offer-afterThirdWorkout');
    const summaryId = 'free1-summary';

    Future<void> thirdSummary(WidgetTester tester, bool freeAccess) async {
      backend = _Free1Backend(completed: 3);
      await signedIn(tester, freeAccess: freeAccess);
      await container
          .read(paywallOfferControllerProvider.notifier)
          .onConfirmedComplete(summaryId);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            locale: AzmLocales.english,
            supportedLocales: AzmLocales.supported,
            localizationsDelegates: const <LocalizationsDelegate<Object>>[
              AppL10n.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const Scaffold(
              body: PaywallSummaryOffer(clientSessionId: summaryId),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('free access: no offer', (tester) async {
      await thirdSummary(tester, true);
      expect(find.byKey(workoutOffer), findsNothing);
      noPremiumSurface();
    });

    testWidgets('no free access: the offer shows', (tester) async {
      await thirdSummary(tester, false);
      expect(find.byKey(workoutOffer), findsOneWidget);
    });

    testWidgets('an offer already granted hides once a window opens', (
      tester,
    ) async {
      await thirdSummary(tester, false);
      expect(find.byKey(workoutOffer), findsOneWidget);

      backend.freeAccessUntil = firstVersionWindow;
      container.read(premiumRefreshTickProvider.notifier).state++;
      await tester.pumpAndSettle();
      expect(find.byKey(workoutOffer), findsNothing);
    });

    testWidgets('an offer already granted hides when the window read fails', (
      tester,
    ) async {
      await thirdSummary(tester, false);
      expect(find.byKey(workoutOffer), findsOneWidget);

      backend.failNextWithKind(
        MockOperation.fetchFreeAccessUntil,
        AzmErrorKind.network,
      );
      container.read(premiumRefreshTickProvider.notifier).state++;
      await tester.pumpAndSettle();
      expect(find.byKey(workoutOffer), findsNothing);
    });
  });

  group("founders' card and pre-expiry notice (Profile)", () {
    PremiumGrant founders(Duration left) => PremiumGrant(
      sourceType: 'promotion',
      sourceReference: 'founders-v1:mock',
      validFrom: DateTime.utc(2026),
      validUntil: now.add(left),
    );

    for (final (name, left, key) in <(String, Duration, String)>[
      ('card', const Duration(days: 40), 'founders-card'),
      ('notice', const Duration(days: 3), 'founders-ending-notice'),
    ]) {
      testWidgets('free access: no founders $name', (tester) async {
        backend.premiumGrants = <PremiumGrant>[founders(left)];
        await signedIn(tester, freeAccess: true);
        await go(tester, AzmRoutes.profilePath);
        expect(find.byKey(Key(key)), findsNothing);
        expect(find.textContaining('founders'), findsNothing);
        noPremiumSurface();
      });

      testWidgets('no free access: the founders $name shows', (tester) async {
        backend.premiumGrants = <PremiumGrant>[founders(left)];
        await signedIn(tester, freeAccess: false);
        await go(tester, AzmRoutes.profilePath);
        expect(find.byKey(Key(key)), findsOneWidget);
      });
    }
  });

  group('the paywall itself', () {
    Future<void> openFromButton(WidgetTester tester) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            locale: AzmLocales.english,
            supportedLocales: AzmLocales.supported,
            localizationsDelegates: const <LocalizationsDelegate<Object>>[
              AppL10n.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Scaffold(
              // Like every real caller, the host watches the gate, so the
              // free-access read is made before the tap.
              body: Consumer(
                builder: (context, ref, _) {
                  ref.watch(premiumSurfacesVisibleProvider);
                  return TextButton(
                    key: const Key('open'),
                    onPressed: () => showPaywall(context, ref),
                    child: const Text('open'),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open')));
      await tester.pumpAndSettle();
    }

    testWidgets('free access: showPaywall shows nothing', (tester) async {
      await signedIn(tester, freeAccess: true);
      await openFromButton(tester);
      expect(find.byKey(const Key('paywall')), findsNothing);
    });

    testWidgets('no free access: showPaywall opens it', (tester) async {
      await signedIn(tester, freeAccess: false);
      await openFromButton(tester);
      expect(find.byKey(const Key('paywall')), findsOneWidget);
    });

    testWidgets('an unanswered free-access read: showPaywall shows nothing', (
      tester,
    ) async {
      backend.freeAccessGate = Completer<void>();
      await signedIn(tester, freeAccess: false);
      await openFromButton(tester);
      expect(find.byKey(const Key('paywall')), findsNothing);
      backend.freeAccessGate!.complete();
      await tester.pumpAndSettle();
    });
  });

  group('an unknown window hides Premium surfaces (FREE1-D01)', () {
    testWidgets('while the free-access read is pending', (tester) async {
      backend.freeAccessGate = Completer<void>();
      await signedIn(tester, freeAccess: false);
      await go(
        tester,
        programDetailLocation(MockBackend.gatedProgramReleaseId),
      );
      expect(find.byKey(const Key('program-paywall')), findsNothing);
      expect(find.byKey(const Key('program-premium-badge')), findsNothing);
      expect(find.byKey(const Key('program-enroll')), findsOneWidget);

      // Answered "no window": the dormant ADR-0009 surfaces return.
      backend.freeAccessGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('program-paywall')), findsOneWidget);
    });

    testWidgets('when the free-access read failed', (tester) async {
      backend.failNextWithKind(
        MockOperation.fetchFreeAccessUntil,
        AzmErrorKind.network,
      );
      await signedIn(tester, freeAccess: false);
      expect(container.read(premiumSurfacesVisibleProvider), isFalse);
      await go(tester, AzmRoutes.programsPath);
      expect(find.byKey(gatedBadge), findsNothing);
      await go(tester, freeWorkoutsPath);
      expect(find.byKey(premiumLock), findsNothing);
    });
  });
}
