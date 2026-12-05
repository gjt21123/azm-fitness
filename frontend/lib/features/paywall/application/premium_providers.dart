import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/mocks/mock_billing.dart';
import '../../auth/application/session_controller.dart';
import '../domain/premium.dart';

/// The store. Always the mock until the billing session lands (ADR-0009 §5
/// rule 7); that session swaps in Google Play Billing here.
final billingStoreProvider = Provider<BillingStore>(
  (ref) => MockBillingStore(),
);

/// "Now" for the grant window. The app has no server-trusted clock, so the
/// device clock stands in (`data-access.v1.md` 1.0.6); overridden in tests.
final premiumClockProvider = Provider<DateTime Function()>(
  (ref) =>
      () => DateTime.now().toUtc(),
);

/// Moved after an `ENTITLEMENT_REQUIRED` answer or a restore, so the premium
/// state is re-read from the server (the answer is authoritative).
final premiumRefreshTickProvider = StateProvider<int>((ref) => 0);

/// The caller's own `premium` grants. Re-read when the session changes, so a
/// guest who saves progress inside the founders' window sees the grant the
/// link trigger issued.
final ownPremiumGrantsProvider = FutureProvider<List<PremiumGrant>>((ref) {
  ref.watch(premiumRefreshTickProvider);
  ref.watch(
    sessionControllerProvider.select(
      (session) => (session.status, session.isGuest),
    ),
  );
  return ref.watch(backendProvider).fetchOwnPremiumGrants();
});

/// The end of a global free-access promotion (`public.free_access_state`),
/// null when none is set. It changes rarely, so it is read once per session.
final freeAccessUntilProvider = FutureProvider<DateTime?>((ref) {
  ref.watch(premiumRefreshTickProvider);
  ref.watch(sessionControllerProvider.select((session) => session.status));
  return ref.watch(backendProvider).fetchFreeAccessUntil();
});

/// Display state for the placement rules. A failed or pending read counts as
/// "not Premium" and "no free access": the paywall may show, and the server
/// decides at enrol.
final premiumStateProvider = Provider<PremiumState>((ref) {
  final grants = ref.watch(ownPremiumGrantsProvider).valueOrNull;
  final freeAccessUntil = ref.watch(freeAccessUntilProvider).valueOrNull;
  return PremiumState.fromGrants(
    grants ?? const <PremiumGrant>[],
    ref.watch(premiumClockProvider)(),
    freeAccessUntil: freeAccessUntil,
  );
});

/// D-044 (FREE1): whether a Premium surface may show at all — a Premium
/// badge or pill, "Unlock with Premium", a soft offer, the paywall or the
/// founders' card. Only once the free-access read has answered that no
/// window holds: the first version is free, so a pending or failed read
/// hides them too. Gated content then shows its plain action and the
/// server's `ENTITLEMENT_REQUIRED` still decides (SP1-D06).
final premiumSurfacesVisibleProvider = Provider<bool>((ref) {
  final read = ref.watch(freeAccessUntilProvider);
  if (read.hasError || !read.hasValue) return false;
  return !ref.watch(premiumStateProvider).freeAccess;
});

/// Program releases that need Premium (ADR-0009 §1). A failed read leaves the
/// set empty, so the enrol action shows and `ENTITLEMENT_REQUIRED` still
/// leads to the paywall.
final gatedProgramReleaseIdsProvider = FutureProvider<Set<String>>((ref) {
  ref.watch(sessionControllerProvider.select((session) => session.status));
  return ref.watch(backendProvider).fetchGatedProgramReleaseIds();
});

/// The plans with the store's prices, read each time a paywall opens.
final storePlansProvider = FutureProvider.autoDispose<List<StorePlan>>((ref) {
  return ref.watch(billingStoreProvider).fetchPlans();
});
