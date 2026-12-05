import '../../features/paywall/domain/premium.dart';

/// The mock store the paywall runs on until the billing session lands
/// (ADR-0009 §5 rule 7). Purchases are off, so the purchase button reads
/// "coming soon"; nothing is ever bought or restored.
///
/// The prices are the store's strings in this stand-in, not the app's: the
/// paywall only renders [StorePlan.formattedPrice]. They mirror the ADR-0009
/// §4 test prices; the real values live in Play Console.
class MockBillingStore implements BillingStore {
  MockBillingStore({
    List<StorePlan>? plans,
    this.failPlans = false,
    this.latency = Duration.zero,
  }) : plans = plans ?? defaultPlans;

  static const List<StorePlan> defaultPlans = <StorePlan>[
    StorePlan(
      productId: 'azm_premium_annual',
      period: StorePlanPeriod.annual,
      formattedPrice: 'SAR 179.00',
      freeTrialDays: 7,
    ),
    StorePlan(
      productId: 'azm_premium_monthly',
      period: StorePlanPeriod.monthly,
      formattedPrice: 'SAR 29.99',
    ),
  ];

  final List<StorePlan> plans;

  /// Test switch: the store answers with an error.
  bool failPlans;
  final Duration latency;

  int restoreCalls = 0;

  @override
  bool get purchasesAvailable => false;

  @override
  Future<List<StorePlan>> fetchPlans() async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    if (failPlans) throw StateError('store unavailable');
    return plans;
  }

  @override
  Future<RestoreOutcome> restorePurchases() async {
    restoreCalls++;
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    return RestoreOutcome.nothingToRestore;
  }
}
