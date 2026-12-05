import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/mocks/mock_billing.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/paywall/application/premium_providers.dart';
import 'package:azm_app/features/paywall/domain/premium.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/guest_test_support.dart';

/// SP1 (D-030, ADR-0009 §5): the paywall placement rules on mocks, one test
/// per rule SP1 owns, starting with rule 1.
void main() {
  late MockBackend backend;
  late MockBillingStore billing;
  late ProviderContainer container;

  // Reassignable so a test can pin the founders' card clock (QA2-F03).
  var now = DateTime.now().toUtc();

  /// A founders' grant that ends [left] from now. It starts long before the
  /// mock's fixed clock, so the mock "server" sees it as effective too.
  PremiumGrant founders(Duration left) => PremiumGrant(
    sourceType: 'promotion',
    sourceReference: 'founders-v1:mock',
    validFrom: DateTime.utc(2026),
    validUntil: now.add(left),
  );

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
        billingStoreProvider.overrideWithValue(billing),
        premiumClockProvider.overrideWithValue(() => now),
        workoutSessionStoreProvider.overrideWithValue(
          InMemoryWorkoutSessionStore(),
        ),
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
        getReadySecondsProvider.overrideWithValue(0),
        reminderStoreProvider.overrideWithValue(InMemoryReminderStore()),
        reminderSchedulerProvider.overrideWithValue(
          FakeReminderScheduler(enabled: true),
        ),
      ],
    );
    c.read(localeControllerProvider.notifier).select(locale);
    return c;
  }

  setUp(() {
    now = DateTime.now().toUtc();
    backend = MockBackend();
    billing = MockBillingStore();
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> signedIn(WidgetTester tester, {Locale? locale}) async {
    container = containerWith(locale: locale ?? AzmLocales.english);
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.notifier).signIn();
    await pump(tester);
  }

  Future<void> onboardedGuest(WidgetTester tester) async {
    container = containerWith();
    addTearDown(container.dispose);
    await container
        .read(sessionControllerProvider.notifier)
        .startAsGuest(
          locale: 'en',
          consentedKinds: onboardingRequiredConsentKinds,
        );
    backend.setOnboarded(true);
    await container.read(sessionControllerProvider.notifier).refreshProfile();
    await pump(tester);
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

  Future<void> openPaywall(WidgetTester tester) async {
    await go(tester, programDetailLocation(MockBackend.gatedProgramReleaseId));
    await tapKey(tester, 'program-paywall');
    expect(find.byKey(const Key('paywall')), findsOneWidget);
  }

  Finder anyPrice() => find.textContaining('SAR');

  testWidgets('rule 1: a fresh guest completes workout 1 without seeing a '
      'paywall', (tester) async {
    container = containerWith();
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.notifier).restore();
    await pump(tester);

    void noPaywall(String where) {
      expect(find.byKey(const Key('paywall')), findsNothing, reason: where);
      expect(anyPrice(), findsNothing, reason: where);
      expect(
        find.byKey(const Key('program-paywall')),
        findsNothing,
        reason: where,
      );
    }

    noPaywall('welcome');
    for (final kind in <String>[
      'ageEligibility',
      'healthNotice',
      'terms',
      'privacy',
    ]) {
      await tapKey(tester, 'welcome-consent-$kind');
    }
    await tapKey(tester, 'welcome-start');
    noPaywall('guest onboarding');
    // ONB2: the guest answers (here: skips) the questions, and START NOW
    // opens the suggested plan's Day 1.
    await skipGuestOnboardingQuestions(tester);
    noPaywall('plan ready');
    await tapKey(tester, 'onboarding-guest-continue');
    noPaywall('workout preview');
    await tapKey(tester, 'workout-start');
    noPaywall('player');

    // Do every set of the first workout.
    final controller = container.read(activeWorkoutControllerProvider.notifier);
    for (var guard = 0; guard < 200; guard++) {
      final phase = container.read(activeWorkoutControllerProvider)?.phase;
      if (phase == WorkoutPhase.activeRest) {
        controller.skipRest();
      } else if (phase == WorkoutPhase.activeWork) {
        await controller.logSet(reps: 10, durationSeconds: 30);
      } else {
        break;
      }
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(
      container.read(activeWorkoutControllerProvider)?.phase,
      WorkoutPhase.completed,
    );
    expect(find.byKey(const Key('workout-summary')), findsOneWidget);
    noPaywall('summary of workout 1');
    expect(container.read(sessionControllerProvider).isGuest, isTrue);
  });

  testWidgets('rule 2: the catalog marks Premium programmes and only them', (
    tester,
  ) async {
    await signedIn(tester);
    await go(tester, AzmRoutes.programsPath);
    expect(
      find.byKey(
        Key('program-premium-badge-${MockBackend.gatedProgramReleaseId}'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        Key('program-premium-badge-${MockBackend.knownProgramReleaseId}'),
      ),
      findsNothing,
    );
  });

  testWidgets('rule 2: a free programme keeps its enrol action', (
    tester,
  ) async {
    await signedIn(tester);
    await go(tester, programDetailLocation(MockBackend.knownProgramReleaseId));
    expect(find.byKey(const Key('program-enroll')), findsOneWidget);
    expect(find.byKey(const Key('program-paywall')), findsNothing);
    expect(find.byKey(const Key('program-premium-badge')), findsNothing);
  });

  testWidgets('rule 6/7: store prices, plain terms, coming soon, closable', (
    tester,
  ) async {
    billing = MockBillingStore(
      plans: const <StorePlan>[
        StorePlan(
          productId: 'annual',
          period: StorePlanPeriod.annual,
          formattedPrice: 'XYZ 123.45',
          freeTrialDays: 7,
        ),
        StorePlan(
          productId: 'monthly',
          period: StorePlanPeriod.monthly,
          formattedPrice: 'XYZ 9.87',
        ),
      ],
    );
    await signedIn(tester);
    await openPaywall(tester);

    // Only the store's strings: nothing the app hard-codes.
    expect(find.text('XYZ 123.45'), findsOneWidget);
    expect(find.text('XYZ 9.87'), findsOneWidget);
    expect(anyPrice(), findsNothing);
    expect(
      find.text(
        '7-day free trial, then XYZ 123.45 a year. Renews every year until '
        'you cancel.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('XYZ 9.87 a month. Renews every month until you cancel.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('paywall-terms')), findsOneWidget);

    final purchase = tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(const Key('paywall-purchase')),
        matching: find.byType(FilledButton),
      ),
    );
    expect(purchase.onPressed, isNull);
    expect(find.text('Coming soon'), findsOneWidget);
    expect(find.byKey(const Key('paywall-restore')), findsOneWidget);

    await tapKey(tester, 'paywall-close');
    expect(find.byKey(const Key('paywall')), findsNothing);
    // Closing leaves the programme browsable where it was.
    expect(find.byKey(const Key('program-detail')), findsOneWidget);
  });

  testWidgets('the store failing shows a retry; an empty store says so', (
    tester,
  ) async {
    billing = MockBillingStore(failPlans: true);
    await signedIn(tester);
    await openPaywall(tester);
    expect(find.byKey(const Key('paywall-plans-error')), findsOneWidget);

    billing.failPlans = false;
    await tapKey(tester, 'paywall-plans-retry');
    expect(find.byKey(const Key('paywall-plans-error')), findsNothing);
    expect(find.text('SAR 179.00'), findsOneWidget);
  });

  testWidgets('no plans from the store shows the empty state', (tester) async {
    billing = MockBillingStore(plans: const <StorePlan>[]);
    await signedIn(tester);
    await openPaywall(tester);
    expect(find.byKey(const Key('paywall-plans-empty')), findsOneWidget);
    expect(find.byKey(const Key('paywall-purchase')), findsOneWidget);
  });

  testWidgets('restore purchases asks the store and re-reads the grants', (
    tester,
  ) async {
    await signedIn(tester, locale: AzmLocales.arabic);
    await openPaywall(tester);
    await tapKey(tester, 'paywall-restore');
    expect(billing.restoreCalls, 1);
    expect(
      find.text('لا توجد مشتريات لاستعادتها لهذا الحساب.'),
      findsOneWidget,
    );
    expect(container.read(premiumRefreshTickProvider), 1);
  });

  testWidgets('QA2-F02: closing the paywall while restoring still re-reads '
      'the grants and throws nothing', (tester) async {
    billing = MockBillingStore(latency: const Duration(seconds: 2));
    await signedIn(tester);
    await openPaywall(tester);
    final restore = find.byKey(const Key('paywall-restore'));
    await tester.ensureVisible(restore);
    await tester.pumpAndSettle();
    await tester.tap(restore);
    await tester.pump();
    // Still inside the store's 2 s answer: close the sheet now.
    final close = find.byKey(const Key('paywall-close'));
    await tester.ensureVisible(close);
    await tester.pump();
    await tester.tap(close);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('paywall')), findsNothing);
    expect(billing.restoreCalls, 1);
    expect(container.read(premiumRefreshTickProvider), 0);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(billing.restoreCalls, 1);
    expect(container.read(premiumRefreshTickProvider), 1);
  });

  testWidgets('rule 6: a guest is asked to save progress first', (
    tester,
  ) async {
    await onboardedGuest(tester);
    await openPaywall(tester);
    expect(find.byKey(const Key('paywall-guest-step')), findsOneWidget);
    expect(find.byKey(const Key('paywall-purchase')), findsNothing);
    // Prices stay visible to a guest; only buying needs an account.
    expect(find.text('SAR 179.00'), findsOneWidget);

    await tapKey(tester, 'paywall-save-progress');
    expect(find.byKey(const Key('save-progress')), findsOneWidget);
  });

  testWidgets('a guest restoring purchases is sent to save progress', (
    tester,
  ) async {
    await onboardedGuest(tester);
    await openPaywall(tester);
    await tapKey(tester, 'paywall-restore');
    expect(billing.restoreCalls, 0);
    expect(find.byKey(const Key('save-progress')), findsOneWidget);
  });

  testWidgets('rule 5: a founder sees no paywall and enrols in a Premium '
      'programme', (tester) async {
    backend.premiumGrants = <PremiumGrant>[founders(const Duration(days: 40))];
    await signedIn(tester);
    await go(tester, programDetailLocation(MockBackend.gatedProgramReleaseId));
    expect(find.byKey(const Key('program-premium-badge')), findsOneWidget);
    expect(find.byKey(const Key('program-paywall')), findsNothing);

    await tapKey(tester, 'program-enroll');
    expect(find.byKey(const Key('paywall')), findsNothing);
    expect(
      container
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration
          .uri
          .toString(),
      // RP2 (d097): "Go" enrols and opens the programme's first day.
      startsWith('/workout?day='),
    );
  });

  for (final locale in <Locale>[AzmLocales.english, AzmLocales.arabic]) {
    testWidgets('rule 5: the founders card shows the end date '
        '(${locale.languageCode})', (tester) async {
      backend.premiumGrants = <PremiumGrant>[
        founders(const Duration(days: 40)),
      ];
      await signedIn(tester, locale: locale);
      await go(tester, AzmRoutes.profilePath);
      expect(find.byKey(const Key('founders-card')), findsOneWidget);
      expect(find.byKey(const Key('founders-ending-notice')), findsNothing);
      expect(
        find.text(
          locale == AzmLocales.english
              ? "Founders' membership"
              : 'عضوية المؤسسين',
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets('rule 5: the 7-day pre-expiry notice', (tester) async {
    backend.premiumGrants = <PremiumGrant>[
      // Whole days: QA2-F03 counts calendar days, so an extra few hours
      // would make the expectation depend on the time the suite runs.
      founders(const Duration(days: 3)),
    ];
    await signedIn(tester);
    await go(tester, AzmRoutes.profilePath);
    expect(find.byKey(const Key('founders-ending-notice')), findsOneWidget);
    expect(
      find.textContaining("Your founders' membership ends in 3 days"),
      findsOneWidget,
    );
  });

  testWidgets('QA2-F03: days left count calendar days, matching the date', (
    tester,
  ) async {
    // 20:00 local, ending 18:00 tomorrow: 22 hours, but one calendar day.
    now = DateTime(2026, 10, 21, 20).toUtc();
    backend.premiumGrants = <PremiumGrant>[
      PremiumGrant(
        sourceType: 'promotion',
        sourceReference: 'founders-v1:mock',
        validFrom: DateTime.utc(2026),
        validUntil: DateTime(2026, 10, 22, 18).toUtc(),
      ),
    ];
    await signedIn(tester);
    await go(tester, AzmRoutes.profilePath);
    expect(find.byKey(const Key('founders-ending-notice')), findsOneWidget);
    expect(
      find.textContaining(
        "Your founders' membership ends in 1 day, on October 22, 2026.",
      ),
      findsOneWidget,
    );
    expect(find.textContaining('ends today'), findsNothing);
  });

  testWidgets('an expired founders grant shows the paywall again and no card', (
    tester,
  ) async {
    backend.premiumGrants = <PremiumGrant>[
      PremiumGrant(
        sourceType: 'promotion',
        sourceReference: 'founders-v1:mock',
        validFrom: DateTime.utc(2026),
        validUntil: now.subtract(const Duration(days: 1)),
      ),
    ];
    await signedIn(tester);
    await go(tester, AzmRoutes.profilePath);
    expect(find.byKey(const Key('founders-card')), findsNothing);
    expect(find.byKey(const Key('founders-ending-notice')), findsNothing);
    await openPaywall(tester);
  });

  test('PremiumState follows the server predicate', () {
    final at = DateTime.utc(2026, 11);
    PremiumGrant grant(DateTime from, DateTime? until, {String? reference}) =>
        PremiumGrant(
          sourceType: reference == null ? 'manual_admin' : 'promotion',
          sourceReference: reference ?? 'support-1',
          validFrom: from,
          validUntil: until,
        );
    expect(
      PremiumState.fromGrants(const <PremiumGrant>[], at).isPremium,
      isFalse,
    );
    expect(
      PremiumState.fromGrants(<PremiumGrant>[
        grant(DateTime.utc(2026, 12), null),
      ], at).isPremium,
      isFalse,
      reason: 'not started yet',
    );
    expect(
      PremiumState.fromGrants(<PremiumGrant>[
        grant(DateTime.utc(2026), at),
      ], at).isPremium,
      isFalse,
      reason: 'valid_until is exclusive',
    );
    final open = PremiumState.fromGrants(<PremiumGrant>[
      grant(DateTime.utc(2026), null),
    ], at);
    expect(open.isPremium, isTrue);
    expect(open.isFounder, isFalse);
    final founder = PremiumState.fromGrants(<PremiumGrant>[
      grant(
        DateTime.utc(2026),
        DateTime.utc(2026, 11, 5),
        reference: 'founders-v1:u',
      ),
    ], at);
    expect(founder.isFounder, isTrue);
    expect(founder.foundersEndsSoon(at), isTrue);
    expect(founder.foundersEndsSoon(DateTime.utc(2026, 10, 20)), isFalse);
  });

  group('UX2', () {
    testWidgets('QA2-F17/F26: the plans load behind a named spinner', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      billing = MockBillingStore(latency: const Duration(seconds: 2));
      await signedIn(tester);
      await go(
        tester,
        programDetailLocation(MockBackend.gatedProgramReleaseId),
      );
      final open = find.byKey(const Key('program-paywall'));
      await tester.ensureVisible(open);
      await tester.pump();
      await tester.tap(open);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const Key('paywall-plans-loading')), findsOneWidget);
      expect(find.bySemanticsLabel('Loading…'), findsWidgets);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('paywall-plans-loading')), findsNothing);
      expect(find.text('SAR 179.00'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('QA2-F17: restoring keeps a spoken name', (tester) async {
      final handle = tester.ensureSemantics();
      billing = MockBillingStore(latency: const Duration(seconds: 2));
      await signedIn(tester);
      await openPaywall(tester);
      final restore = find.byKey(const Key('paywall-restore'));
      await tester.ensureVisible(restore);
      await tester.pumpAndSettle();
      await tester.tap(restore);
      await tester.pump();
      expect(find.byKey(const Key('paywall-restoring')), findsOneWidget);
      expect(find.bySemanticsLabel('Please wait'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      handle.dispose();
    });

    for (final (outcome, text) in <(RestoreOutcome, String)>[
      (RestoreOutcome.restored, 'Your purchases were restored.'),
      (
        RestoreOutcome.unavailable,
        "Restoring purchases isn't available right now. Try again later.",
      ),
    ]) {
      testWidgets('QA2-F20/F26: the ${outcome.name} restore result is '
          'announced', (tester) async {
        final handle = tester.ensureSemantics();
        billing = _OutcomeBillingStore(outcome);
        await signedIn(tester);
        await openPaywall(tester);
        await tapKey(tester, 'paywall-restore');
        final result = find.byKey(const Key('paywall-restore-result'));
        expect(find.text(text), findsOneWidget);
        expect(tester.getSemantics(result), isSemantics(isLiveRegion: true));
        expect(container.read(premiumRefreshTickProvider), 1);
        handle.dispose();
      });
    }

    testWidgets("QA2-F21: the founders' title is a heading", (tester) async {
      final handle = tester.ensureSemantics();
      backend.premiumGrants = <PremiumGrant>[
        founders(const Duration(days: 40)),
      ];
      await signedIn(tester);
      await go(tester, AzmRoutes.profilePath);
      expect(
        tester.getSemantics(find.byKey(const Key('founders-title'))),
        isSemantics(isHeader: true),
      );
      handle.dispose();
    });

    test('QA2-F29: the Arabic trial terms use the plural forms of days', () {
      final ar = lookupAppL10n(AzmLocales.arabic);
      String terms(int days) => ar.paywallAnnualTrialTerms(days, 'X');
      expect(terms(1), startsWith('تجربة مجانية لمدة يوم واحد،'));
      expect(terms(2), startsWith('تجربة مجانية لمدة يومين،'));
      expect(terms(7), startsWith('تجربة مجانية لمدة 7 أيام،'));
      expect(terms(14), startsWith('تجربة مجانية لمدة 14 يومًا،'));
      expect(terms(100), startsWith('تجربة مجانية لمدة 100 يوم،'));
      // English is unchanged.
      expect(
        lookupAppL10n(AzmLocales.english).paywallAnnualTrialTerms(7, 'X'),
        '7-day free trial, then X a year. Renews every year until you cancel.',
      );
    });
  });
}

class _OutcomeBillingStore extends MockBillingStore {
  _OutcomeBillingStore(this.outcome);

  final RestoreOutcome outcome;

  @override
  Future<RestoreOutcome> restorePurchases() async {
    restoreCalls++;
    return outcome;
  }
}
