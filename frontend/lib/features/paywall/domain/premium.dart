/// D-030 / ADR-0009: the client's read-only view of Premium and the billing
/// interface the paywall is built against (SP1).
///
/// The client reads, it never grants (ADR-0005): every type here is display
/// state. `enroll_in_program`/`start_workout` still answer
/// `ENTITLEMENT_REQUIRED` when the server disagrees, and that answer is
/// authoritative.
library;

/// One row of the caller's own `premium` grants
/// (`data-access.v1.md` 1.0.6, "Own premium state").
class PremiumGrant {
  const PremiumGrant({
    required this.sourceType,
    required this.sourceReference,
    required this.validFrom,
    this.validUntil,
  });

  factory PremiumGrant.fromJson(Map<String, dynamic> json) => PremiumGrant(
    sourceType: json['source_type'] as String,
    sourceReference: json['source_reference'] as String,
    validFrom: DateTime.parse(json['valid_from'] as String).toUtc(),
    validUntil: json['valid_until'] == null
        ? null
        : DateTime.parse(json['valid_until'] as String).toUtc(),
  );

  /// `manual_admin`, `promotion` or `billing_provider`.
  final String sourceType;
  final String sourceReference;
  final DateTime validFrom;

  /// Null means open-ended.
  final DateTime? validUntil;

  /// The same predicate as `private.has_effective_entitlement`.
  bool isEffectiveAt(DateTime now) =>
      !validFrom.isAfter(now) &&
      (validUntil == null || validUntil!.isAfter(now));

  /// The founders' membership (ADR-0009 §2). RLS returns the caller's own
  /// rows only, so the `founders-v1:` prefix identifies the caller's grant.
  bool get isFounders =>
      sourceType == 'promotion' && sourceReference.startsWith('founders-v1:');
}

/// What the paywall placement rules (ADR-0009 §5) need to know.
class PremiumState {
  const PremiumState({
    required this.isPremium,
    this.foundersUntil,
    this.freeAccess = false,
  });

  /// Nobody holds Premium: the read failed, the caller is a guest, or there
  /// is no grant. The server stays authoritative either way.
  static const PremiumState none = PremiumState(isPremium: false);

  factory PremiumState.fromGrants(
    List<PremiumGrant> grants,
    DateTime now, {
    DateTime? freeAccessUntil,
  }) {
    final effective = grants.where((grant) => grant.isEffectiveAt(now));
    DateTime? foundersUntil;
    for (final grant in effective) {
      if (grant.isFounders && grant.validUntil != null) {
        foundersUntil = grant.validUntil;
      }
    }
    return PremiumState(
      isPremium: effective.isNotEmpty,
      foundersUntil: foundersUntil,
      freeAccess: freeAccessUntil != null && now.isBefore(freeAccessUntil),
    );
  }

  final bool isPremium;

  /// A global free-access promotion is active (`public.free_access_state`,
  /// `now < free_access_until`). The server then treats every release as
  /// accessible, exactly as if the caller held a grant (`metrics.v1.md`).
  final bool freeAccess;

  /// The caller can open Premium content, so no paywall surface shows
  /// (ADR-0009 §5 rule 5, and the free-access window, SP1b).
  bool get hasAccess => isPremium || freeAccess;

  /// The end of an effective founders' grant; null when there is none.
  final DateTime? foundersUntil;

  bool get isFounder => foundersUntil != null;

  /// Rule 5: the pre-expiry notice shows during the last 7 days.
  bool foundersEndsSoon(DateTime now) =>
      foundersUntil != null &&
      foundersUntil!.difference(now) <= const Duration(days: 7);
}

enum StorePlanPeriod { monthly, annual }

/// A subscription plan as the store describes it. [formattedPrice] is the
/// store's own localized string: the app never formats or hard-codes a price
/// (ADR-0009 §5 rule 6).
class StorePlan {
  const StorePlan({
    required this.productId,
    required this.period,
    required this.formattedPrice,
    this.freeTrialDays,
  });

  final String productId;
  final StorePlanPeriod period;
  final String formattedPrice;

  /// Null when the plan has no trial offer.
  final int? freeTrialDays;
}

/// The result of "restore purchases".
enum RestoreOutcome { restored, nothingToRestore, unavailable }

/// The store boundary. The billing session (ADR-0009 §4) replaces the mock
/// implementation with Google Play Billing and server-side validation;
/// until then [purchasesAvailable] is false and the purchase button says
/// "coming soon" (rule 7).
abstract interface class BillingStore {
  bool get purchasesAvailable;

  /// The plans and their prices as the store returns them.
  Future<List<StorePlan>> fetchPlans();

  /// Asks the store for the account's purchases. A restored purchase becomes
  /// a `billing_provider` grant on the server, so the caller re-reads its
  /// premium state afterwards.
  Future<RestoreOutcome> restorePurchases();
}
