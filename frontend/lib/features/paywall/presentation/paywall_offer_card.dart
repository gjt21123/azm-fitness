import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../auth/application/session_controller.dart';
import '../application/paywall_offer_controller.dart';
import '../application/premium_providers.dart';
import '../data/paywall_offer_store.dart';
import 'paywall_sheet.dart';

/// ADR-0009 §5 rules 3 and 4: a soft offer is an inline card, never a modal.
/// It names no price (the paywall it opens shows the store's), and "Not now"
/// closes it for good (SP1b).
class PaywallOfferCard extends StatelessWidget {
  const PaywallOfferCard({
    required this.kind,
    required this.onSeePlans,
    required this.onDismiss,
    super.key,
  });

  final PaywallOfferKind kind;
  final VoidCallback onSeePlans;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final (title, body) = switch (kind) {
      PaywallOfferKind.afterThirdWorkout => (
        l10n.paywallOfferWorkoutTitle,
        l10n.paywallOfferWorkoutBody,
      ),
      PaywallOfferKind.onboardingEnd => (
        l10n.paywallOfferWelcomeTitle,
        l10n.paywallOfferWelcomeBody,
      ),
    };

    return Semantics(
      container: true,
      child: Container(
        key: Key('paywall-offer-${kind.name}'),
        padding: const EdgeInsets.all(AzmTokens.spaceMd),
        decoration: BoxDecoration(
          color: surfaces.card,
          borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
          border: Border.all(color: surfaces.accent, width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.workspace_premium_outlined, color: surfaces.accent),
                const SizedBox(width: AzmTokens.spaceSm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Semantics(
                        header: true,
                        child: Text(title, style: theme.textTheme.titleMedium),
                      ),
                      const SizedBox(height: AzmTokens.spaceXs),
                      Text(body),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AzmTokens.spaceMd),
            AzmPrimaryButton(
              key: const Key('paywall-offer-see-plans'),
              label: l10n.paywallOfferSeePlans,
              onPressed: onSeePlans,
            ),
            const SizedBox(height: AzmTokens.spaceXs),
            TextButton(
              key: const Key('paywall-offer-dismiss'),
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
              ),
              onPressed: onDismiss,
              child: Text(l10n.paywallOfferNotNow),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rule 3 on the workout summary: renders nothing unless the offer belongs
/// to the summary of [clientSessionId] and the caller has no Premium access.
class PaywallSummaryOffer extends ConsumerWidget {
  const PaywallSummaryOffer({required this.clientSessionId, super.key});

  final String clientSessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offer = ref.watch(paywallOfferControllerProvider);
    if (!offer.showsOnSummary(clientSessionId)) return const SizedBox.shrink();
    return const _OfferSlot(kind: PaywallOfferKind.afterThirdWorkout);
  }
}

/// Rule 4 on Home, right after onboarding: renders nothing unless the
/// end-of-onboarding offer was granted and the caller has no Premium access.
class PaywallHomeOffer extends ConsumerWidget {
  const PaywallHomeOffer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offer = ref.watch(paywallOfferControllerProvider);
    if (!offer.showsOnHome) return const SizedBox.shrink();
    return const _OfferSlot(kind: PaywallOfferKind.onboardingEnd);
  }
}

class _OfferSlot extends ConsumerWidget {
  const _OfferSlot({required this.kind});

  final PaywallOfferKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offer = ref.watch(paywallOfferControllerProvider);
    final userId = ref.watch(
      sessionControllerProvider.select((session) => session.profile?.userId),
    );
    if (offer.userId != userId ||
        ref.watch(premiumStateProvider).hasAccess ||
        !ref.watch(premiumSurfacesVisibleProvider)) {
      return const SizedBox.shrink();
    }
    final controller = ref.read(paywallOfferControllerProvider.notifier);
    return Padding(
      padding: const EdgeInsets.only(top: AzmTokens.spaceMd),
      child: PaywallOfferCard(
        kind: kind,
        onSeePlans: () async {
          await showPaywall(context, ref);
          controller.dismiss();
        },
        onDismiss: controller.dismiss,
      ),
    );
  }
}
