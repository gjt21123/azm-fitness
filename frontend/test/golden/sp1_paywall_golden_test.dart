import 'dart:async';

import 'package:azm_app/app/app.dart';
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
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';

/// A store that never answers: the paywall's loading state.
class _PendingBillingStore implements BillingStore {
  final Completer<List<StorePlan>> _plans = Completer<List<StorePlan>>();

  @override
  bool get purchasesAvailable => false;

  @override
  Future<List<StorePlan>> fetchPlans() => _plans.future;

  @override
  Future<RestoreOutcome> restorePurchases() async =>
      RestoreOutcome.nothingToRestore;
}

/// SP1 goldens (D-030, ADR-0009 §5), Arabic RTL and English LTR: the
/// programme detail with the paywall in place of enrol, the paywall with the
/// store's plans, loading, store error, the guest's "save progress first"
/// step, and the founders' card and its 7-day notice on Settings. Visual
/// reference PAY-01 (`19:2`), adapted to ADR-0009 (no hard-coded price, no
/// trial toggle, purchase "coming soon").
void main() {
  setUpAll(loadAzmGoldenFonts);

  // A fixed "now" so the founders' end date is the same on every run.
  final now = DateTime.utc(2026, 10, 21, 12);

  ProviderContainer container(
    Locale locale, {
    MockBackend? backend,
    BillingStore? billing,
  }) {
    final c = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend ?? MockBackend()),
        billingStoreProvider.overrideWithValue(billing ?? MockBillingStore()),
        premiumClockProvider.overrideWithValue(() => now),
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
      ],
    );
    c.read(localeControllerProvider.notifier).select(locale);
    return c;
  }

  Future<void> pumpApp(WidgetTester tester, ProviderContainer c) async {
    tester.view.physicalSize = const Size(1080, 3000);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openDetail(WidgetTester tester, ProviderContainer c) async {
    c
        .read(routerProvider)
        .go(programDetailLocation(MockBackend.gatedProgramReleaseId));
    await tester.pumpAndSettle();
  }

  Future<void> openPaywall(
    WidgetTester tester,
    ProviderContainer c, {
    bool settle = true,
  }) async {
    await openDetail(tester, c);
    await tester.ensureVisible(find.byKey(const Key('program-paywall')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('program-paywall')));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      // The sheet's entrance animation, without waiting on the store.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
  }

  PremiumGrant founders(DateTime until) => PremiumGrant(
    sourceType: 'promotion',
    sourceReference: 'founders-v1:mock',
    validFrom: DateTime.utc(2026),
    validUntil: until,
  );

  for (final locale in AzmLocales.supported) {
    final label = locale.languageCode;

    testWidgets('programme detail, Premium locked ($label)', (tester) async {
      final c = container(locale);
      addTearDown(c.dispose);
      await c.read(sessionControllerProvider.notifier).signIn();
      await pumpApp(tester, c);
      await openDetail(tester, c);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/sp1_program_locked_$label.png'),
      );
    });

    testWidgets('paywall with the store plans ($label)', (tester) async {
      final c = container(locale);
      addTearDown(c.dispose);
      await c.read(sessionControllerProvider.notifier).signIn();
      await pumpApp(tester, c);
      await openPaywall(tester, c);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/sp1_paywall_plans_$label.png'),
      );
    });

    testWidgets('paywall loading ($label)', (tester) async {
      final c = container(locale, billing: _PendingBillingStore());
      addTearDown(c.dispose);
      await c.read(sessionControllerProvider.notifier).signIn();
      await pumpApp(tester, c);
      await openPaywall(tester, c, settle: false);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/sp1_paywall_loading_$label.png'),
      );
    });

    testWidgets('paywall store error ($label)', (tester) async {
      final c = container(locale, billing: MockBillingStore(failPlans: true));
      addTearDown(c.dispose);
      await c.read(sessionControllerProvider.notifier).signIn();
      await pumpApp(tester, c);
      await openPaywall(tester, c);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/sp1_paywall_error_$label.png'),
      );
    });

    testWidgets('paywall for a guest ($label)', (tester) async {
      final backend = MockBackend();
      final c = container(locale, backend: backend);
      addTearDown(c.dispose);
      await c
          .read(sessionControllerProvider.notifier)
          .startAsGuest(
            locale: label,
            consentedKinds: onboardingRequiredConsentKinds,
          );
      backend.setOnboarded(true);
      await c.read(sessionControllerProvider.notifier).refreshProfile();
      await pumpApp(tester, c);
      await openPaywall(tester, c);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/sp1_paywall_guest_$label.png'),
      );
    });

    for (final (name, until) in <(String, DateTime)>[
      ('card', DateTime.utc(2026, 12, 31, 12)),
      ('ending', DateTime.utc(2026, 10, 24, 18)),
    ]) {
      testWidgets('founders $name on Settings ($label)', (tester) async {
        final backend = MockBackend()
          ..premiumGrants = <PremiumGrant>[founders(until)];
        final c = container(locale, backend: backend);
        addTearDown(c.dispose);
        await c.read(sessionControllerProvider.notifier).signIn();
        await pumpApp(tester, c);
        c.read(routerProvider).go(AzmRoutes.profilePath);
        await tester.pumpAndSettle();

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('goldens/sp1_founders_${name}_$label.png'),
        );
      });
    }
  }
}
