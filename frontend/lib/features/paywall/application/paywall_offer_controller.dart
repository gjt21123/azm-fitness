import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/models/workout.dart';
import '../../auth/application/session_controller.dart';
import '../../reminders/application/reminder_offer_controller.dart';
import '../../review/application/review_prompt_controller.dart';
import '../data/paywall_offer_store.dart';
import '../domain/premium.dart';
import 'premium_providers.dart';

/// Where [PaywallOfferStore] comes from. Overridden in tests.
final paywallOfferStoreProvider = Provider<PaywallOfferStore>(
  (ref) => const SharedPreferencesPaywallOfferStore(),
);

/// Whether SR6's reminder offer takes a given workout summary (SP1b-D01:
/// one post-workout surface per summary, review > reminder > paywall).
/// Implemented by the reminder feature's `ReminderOfferController` (SR6b),
/// so the paywall offer waits for the next summary whenever the reminder
/// offer shows.
abstract interface class PostWorkoutReminderOfferGate {
  /// Called once per confirmed complete summary, after the review had its
  /// turn. True when the reminder offer shows on this summary.
  Future<bool> claimsSummary(String clientSessionId);
}

/// A gate that never takes a summary (tests that isolate the paywall).
class NoReminderOfferGate implements PostWorkoutReminderOfferGate {
  const NoReminderOfferGate();

  @override
  Future<bool> claimsSummary(String clientSessionId) async => false;
}

final postWorkoutReminderOfferGateProvider =
    Provider<PostWorkoutReminderOfferGate>(
      (ref) => ref.watch(reminderOfferControllerProvider.notifier),
    );

/// The soft offer showing right now, if any.
class PaywallOfferState {
  const PaywallOfferState({this.kind, this.userId, this.clientSessionId});

  static const PaywallOfferState none = PaywallOfferState();

  final PaywallOfferKind? kind;

  /// The account the offer was granted to; another account never sees it.
  final String? userId;

  /// The summary the rule-3 offer belongs to; null for the onboarding offer.
  final String? clientSessionId;

  /// Rule 3's card belongs to exactly one summary.
  bool showsOnSummary(String clientSessionId) =>
      kind == PaywallOfferKind.afterThirdWorkout &&
      this.clientSessionId == clientSessionId;

  bool get showsOnHome => kind == PaywallOfferKind.onboardingEnd;
}

/// ADR-0009 §5 rules 3 and 4: the two soft, dismissible offers (SP1b).
///
/// - Rule 3: after the third completed workout, once per account.
/// - Rule 4: at the end of onboarding, only for a returning user (at least
///   one completed workout, so rule 1 holds); a first-time guest never sees
///   it.
///
/// Neither shows while the caller has Premium access (a grant, the founders'
/// membership, or a global free-access window). Both are marked "shown" the
/// moment they appear, so a restart never shows them again. Every read here
/// fails closed: when anything is unknown, no offer shows.
class PaywallOfferController extends Notifier<PaywallOfferState> {
  final Set<String> _seenSummaries = <String>{};

  @override
  PaywallOfferState build() => PaywallOfferState.none;

  /// Called by the workout summary once it shows a confirmed `complete`
  /// result, on every rebuild; only the first call per summary counts.
  ///
  /// SP1b-D01: the store-review request (SR5) and the reminder offer (SR6)
  /// come first. This must be called **before** the summary asks for the
  /// review: the review's own "already asked" flag is read here first, so
  /// the review taking this summary is seen as such.
  ///
  /// RV1-F06: the turn is persisted per `clientSessionId`, so a summary
  /// reopened after a restart shows no second surface.
  Future<void> onConfirmedComplete(String clientSessionId) async {
    if (!_seenSummaries.add(clientSessionId)) return;
    final askedThisRun = ref.read(reviewPromptControllerProvider);
    // Read before any await, ahead of the review marking itself asked; only
    // when needed, and never throwing (RV1-F07).
    final askedBefore = askedThisRun ? null : _reviewAskedBefore();
    final store = ref.read(paywallOfferStoreProvider);
    try {
      if (await store.hasDecidedSummary(clientSessionId)) return;
      await store.markSummaryDecided(clientSessionId);
    } on Object {
      // Unknown whether this summary already had a surface: fail closed.
      return;
    }
    if (askedBefore != null && !await askedBefore) return;
    try {
      final reminder = ref.read(postWorkoutReminderOfferGateProvider);
      if (await reminder.claimsSummary(clientSessionId)) return;
    } on Object {
      return;
    }
    await _offer(
      PaywallOfferKind.afterThirdWorkout,
      minimumCompletedWorkouts: 3,
      clientSessionId: clientSessionId,
    );
  }

  /// The review's persisted "already asked" flag. The review controller
  /// reads an unreadable store as "not asked" and asks, so the review takes
  /// the summary then.
  Future<bool> _reviewAskedBefore() async {
    try {
      return await ref.read(reviewPromptStoreProvider).hasAsked();
    } on Object {
      return false;
    }
  }

  /// Called when onboarding was submitted. The offer shows on Home, where
  /// the router lands right after.
  Future<void> onOnboardingFinished() async {
    if (!ref.read(sessionControllerProvider).isOnboarded) return;
    await _offer(PaywallOfferKind.onboardingEnd, minimumCompletedWorkouts: 1);
  }

  /// "Not now", or the offer's own "see plans" after the paywall closed.
  void dismiss() => state = PaywallOfferState.none;

  Future<void> _offer(
    PaywallOfferKind kind, {
    required int minimumCompletedWorkouts,
    String? clientSessionId,
  }) async {
    final userId = ref.read(sessionControllerProvider).profile?.userId;
    if (userId == null) return;
    final store = ref.read(paywallOfferStoreProvider);
    try {
      if (await store.hasShown(kind, userId)) return;
      if ((await _premiumState()).hasAccess) return;
      final history = await ref.read(backendProvider).fetchSessionHistory();
      final completed = history
          .where((session) => session.status == WorkoutSessionStatus.completed)
          .length;
      if (completed < minimumCompletedWorkouts) return;
      // The account may have changed while the reads were in flight.
      if (ref.read(sessionControllerProvider).profile?.userId != userId) {
        return;
      }
      await store.markShown(kind, userId);
    } on Object {
      return;
    }
    state = PaywallOfferState(
      kind: kind,
      userId: userId,
      clientSessionId: clientSessionId,
    );
  }

  /// The settled premium state: the offers wait for the reads instead of
  /// treating "still loading" as "not Premium" the way the paywall may.
  Future<PremiumState> _premiumState() async {
    final grants = await ref.read(ownPremiumGrantsProvider.future);
    final freeAccessUntil = await ref.read(freeAccessUntilProvider.future);
    return PremiumState.fromGrants(
      grants,
      ref.read(premiumClockProvider)(),
      freeAccessUntil: freeAccessUntil,
    );
  }
}

final paywallOfferControllerProvider =
    NotifierProvider<PaywallOfferController, PaywallOfferState>(
      PaywallOfferController.new,
    );
