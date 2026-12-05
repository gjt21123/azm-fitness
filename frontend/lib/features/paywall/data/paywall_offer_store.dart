import 'package:shared_preferences/shared_preferences.dart';

/// The two soft offers of ADR-0009 §5: rule 3 (after the third completed
/// workout) and rule 4 (at the end of onboarding, returning users only).
enum PaywallOfferKind { afterThirdWorkout, onboardingEnd }

/// Whether a soft offer was already shown to an account (SP1b). "At most
/// once" is per account, so a second account on the same device still gets
/// its own offer. Reset only with app data, never by the app itself.
abstract interface class PaywallOfferStore {
  Future<bool> hasShown(PaywallOfferKind kind, String userId);

  Future<void> markShown(PaywallOfferKind kind, String userId);

  /// RV1-F06: whether the post-workout surfaces (review > reminder >
  /// paywall, SP1b-D01) already had their turn on the summary of
  /// [clientSessionId], in this run or an earlier one.
  Future<bool> hasDecidedSummary(String clientSessionId);

  /// Records that the summary of [clientSessionId] had its turn. Only the
  /// latest summary is kept: the device holds one workout document at a
  /// time, so only it can be reopened.
  Future<void> markSummaryDecided(String clientSessionId);
}

/// The device store, one versioned key per offer and account like every
/// other key the app owns.
class SharedPreferencesPaywallOfferStore implements PaywallOfferStore {
  const SharedPreferencesPaywallOfferStore();

  static String key(PaywallOfferKind kind, String userId) =>
      'azm.paywall_offer_shown.v1.${kind.name}.$userId';

  static const String decidedSummaryKey = 'azm.post_workout_surface.v1';

  @override
  Future<bool> hasShown(PaywallOfferKind kind, String userId) async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(key(kind, userId)) ?? false;
  }

  @override
  Future<void> markShown(PaywallOfferKind kind, String userId) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(key(kind, userId), true);
  }

  @override
  Future<bool> hasDecidedSummary(String clientSessionId) async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString(decidedSummaryKey) == clientSessionId;
  }

  @override
  Future<void> markSummaryDecided(String clientSessionId) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(decidedSummaryKey, clientSessionId);
  }
}

/// The test double: same contract, no plugin.
class InMemoryPaywallOfferStore implements PaywallOfferStore {
  final Set<String> _shown = <String>{};

  bool shown(PaywallOfferKind kind, String userId) =>
      _shown.contains('${kind.name}.$userId');

  @override
  Future<bool> hasShown(PaywallOfferKind kind, String userId) async =>
      shown(kind, userId);

  @override
  Future<void> markShown(PaywallOfferKind kind, String userId) async =>
      _shown.add('${kind.name}.$userId');

  String? decidedSummary;

  @override
  Future<bool> hasDecidedSummary(String clientSessionId) async =>
      decidedSummary == clientSessionId;

  @override
  Future<void> markSummaryDecided(String clientSessionId) async =>
      decidedSummary = clientSessionId;
}
