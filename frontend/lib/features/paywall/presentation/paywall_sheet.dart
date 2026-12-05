import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/presentation/save_progress_sheet.dart';
import '../application/premium_providers.dart';
import '../domain/premium.dart';

/// Where the paywall was opened from (UX1). Its subtitle and benefits name
/// what the user reached for: a Premium programme (the default, SP1's copy)
/// or a Premium free workout (RFC-0003), whose copy names workouts too.
enum PaywallOrigin { program, workout }

/// Opens the paywall (PAY-01, `19:2`) as a full-height, closable sheet.
///
/// ADR-0009 §5 rule 5: while a founders' grant (or any Premium grant) is
/// active no paywall appears, so this returns without showing anything; the
/// same holds during a global free-access promotion (SP1b).
/// [serverRefused] is set after an `ENTITLEMENT_REQUIRED` answer: the server
/// is authoritative, so the paywall shows even if the local state was stale.
/// [origin] picks the copy; it changes nothing else.
Future<void> showPaywall(
  BuildContext context,
  WidgetRef ref, {
  bool serverRefused = false,
  PaywallOrigin origin = PaywallOrigin.program,
}) async {
  if (!serverRefused &&
      (ref.read(premiumStateProvider).hasAccess ||
          !ref.read(premiumSurfacesVisibleProvider))) {
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // Above the shell's bottom navigation, not inside the tab.
    useRootNavigator: true,
    builder: (sheetContext) => PaywallView(
      origin: origin,
      onClose: () => Navigator.of(sheetContext).pop(),
    ),
  );
}

/// The paywall's content: benefits, the store's plans and prices, plain
/// trial and renewal terms, a disabled "coming soon" purchase button until
/// the billing session lands (rule 7), restore purchases, and for a guest the
/// "save your progress first" step (ADR-0008: a purchase needs a permanent
/// account).
class PaywallView extends ConsumerStatefulWidget {
  const PaywallView({
    required this.onClose,
    super.key,
    this.origin = PaywallOrigin.program,
  });

  final VoidCallback onClose;
  final PaywallOrigin origin;

  @override
  ConsumerState<PaywallView> createState() => _PaywallViewState();
}

class _PaywallViewState extends ConsumerState<PaywallView> {
  bool _restoring = false;
  RestoreOutcome? _restoreOutcome;

  Future<void> _restore() async {
    if (ref.read(sessionControllerProvider).isGuest) {
      await showSaveProgressSheet(context);
      return;
    }
    // QA2-F02: read before the await; the sheet may be closed while the
    // store answers, and `ref` throws once this state is disposed.
    final refreshTick = ref.read(premiumRefreshTickProvider.notifier);
    setState(() {
      _restoring = true;
      _restoreOutcome = null;
    });
    RestoreOutcome outcome;
    try {
      outcome = await ref.read(billingStoreProvider).restorePurchases();
    } catch (_) {
      outcome = RestoreOutcome.unavailable;
    }
    // A restored purchase becomes a server grant: re-read it.
    refreshTick.state++;
    if (!mounted) return;
    setState(() {
      _restoring = false;
      _restoreOutcome = outcome;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final isGuest = ref.watch(sessionControllerProvider).isGuest;
    final store = ref.watch(billingStoreProvider);
    final plans = ref.watch(storePlansProvider);
    final fromWorkout = widget.origin == PaywallOrigin.workout;

    return Material(
      key: const Key('paywall'),
      color: theme.scaffoldBackgroundColor,
      // Not a lazy list: the sheet is short, and every term must be built.
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AzmTokens.spaceLg,
          AzmTokens.spaceSm,
          AzmTokens.spaceLg,
          AzmTokens.spaceLg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: IconButton(
                key: const Key('paywall-close'),
                tooltip: l10n.paywallClose,
                icon: const Icon(Icons.close),
                onPressed: widget.onClose,
              ),
            ),
            Icon(
              Icons.workspace_premium_outlined,
              size: 56,
              color: surfaces.accent,
            ),
            const SizedBox(height: AzmTokens.spaceSm),
            Semantics(
              header: true,
              child: Text(
                l10n.paywallTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: AzmTokens.spaceXs),
            Text(
              fromWorkout
                  ? l10n.ux1PaywallWorkoutSubtitle
                  : l10n.paywallSubtitle,
              key: const Key('paywall-subtitle'),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: surfaces.mutedText,
              ),
            ),
            const SizedBox(height: AzmTokens.spaceLg),
            for (final benefit
                in fromWorkout
                    ? <String>[
                        l10n.ux1PaywallWorkoutBenefitPremium,
                        l10n.ux1PaywallWorkoutBenefitNew,
                        l10n.ux1PaywallWorkoutBenefitFreeStays,
                      ]
                    : <String>[
                        l10n.paywallBenefitPrograms,
                        l10n.paywallBenefitNew,
                        l10n.paywallBenefitFreeStays,
                      ])
              Padding(
                padding: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(Icons.check, color: surfaces.accent, size: 20),
                    const SizedBox(width: AzmTokens.spaceSm),
                    Expanded(child: Text(benefit)),
                  ],
                ),
              ),
            const SizedBox(height: AzmTokens.spaceMd),
            ...plans.when(
              loading: () => <Widget>[
                Padding(
                  key: const Key('paywall-plans-loading'),
                  padding: const EdgeInsets.all(AzmTokens.spaceLg),
                  // QA2-F17: a spoken name for the spinner.
                  child: Center(
                    child: CircularProgressIndicator(
                      semanticsLabel: l10n.stateLoading,
                    ),
                  ),
                ),
              ],
              error: (_, _) => <Widget>[
                _Notice(
                  key: const Key('paywall-plans-error'),
                  icon: Icons.cloud_off_outlined,
                  message: l10n.paywallPlansError,
                  actionLabel: l10n.actionRetry,
                  actionKey: const Key('paywall-plans-retry'),
                  onAction: () => ref.invalidate(storePlansProvider),
                ),
              ],
              data: (list) => list.isEmpty
                  ? <Widget>[
                      _Notice(
                        key: const Key('paywall-plans-empty'),
                        icon: Icons.inbox_outlined,
                        message: l10n.paywallPlansEmpty,
                      ),
                    ]
                  : <Widget>[
                      for (final plan in list) ...<Widget>[
                        _PlanCard(plan: plan),
                        const SizedBox(height: AzmTokens.spaceSm),
                      ],
                    ],
            ),
            const SizedBox(height: AzmTokens.spaceSm),
            Text(
              l10n.paywallRenewalTerms,
              key: const Key('paywall-terms'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: surfaces.mutedText,
              ),
            ),
            const SizedBox(height: AzmTokens.spaceLg),
            if (isGuest)
              _Notice(
                key: const Key('paywall-guest-step'),
                icon: Icons.cloud_upload_outlined,
                title: l10n.paywallGuestTitle,
                message: l10n.paywallGuestBody,
                actionLabel: l10n.paywallGuestAction,
                actionKey: const Key('paywall-save-progress'),
                onAction: () => showSaveProgressSheet(context),
              )
            else ...<Widget>[
              AzmPrimaryButton(
                key: const Key('paywall-purchase'),
                minHeight: azmProminentButtonHeight,
                label: store.purchasesAvailable
                    ? l10n.paywallPurchase
                    : l10n.paywallComingSoon,
                // Rule 7: no purchase until the billing session lands.
                onPressed: null,
              ),
              if (!store.purchasesAvailable) ...<Widget>[
                const SizedBox(height: AzmTokens.spaceXs),
                Text(
                  l10n.paywallComingSoonBody,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: surfaces.mutedText,
                  ),
                ),
              ],
            ],
            const SizedBox(height: AzmTokens.spaceSm),
            Center(
              child: _restoring
                  ? Padding(
                      key: const Key('paywall-restoring'),
                      padding: const EdgeInsets.all(AzmTokens.spaceSm),
                      child: CircularProgressIndicator(
                        semanticsLabel: l10n.ux2Busy,
                      ),
                    )
                  : TextButton(
                      key: const Key('paywall-restore'),
                      onPressed: _restore,
                      child: Text(l10n.paywallRestore),
                    ),
            ),
            // QA2-F20: the result is announced, since the button it answers
            // was replaced by the spinner.
            if (_restoreOutcome != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  switch (_restoreOutcome!) {
                    RestoreOutcome.restored => l10n.paywallRestoreDone,
                    RestoreOutcome.nothingToRestore => l10n.paywallRestoreNone,
                    RestoreOutcome.unavailable =>
                      l10n.paywallRestoreUnavailable,
                  },
                  key: const Key('paywall-restore-result'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One plan as the store returned it. The price string is the store's own.
class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan});

  final StorePlan plan;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final annual = plan.period == StorePlanPeriod.annual;
    final trialDays = plan.freeTrialDays;
    final terms = switch ((annual, trialDays)) {
      (true, final int days) => l10n.paywallAnnualTrialTerms(
        days,
        plan.formattedPrice,
      ),
      (true, null) => l10n.paywallAnnualTerms(plan.formattedPrice),
      (false, _) => l10n.paywallMonthlyTerms(plan.formattedPrice),
    };
    return Container(
      key: Key('paywall-plan-${plan.productId}'),
      padding: const EdgeInsets.all(AzmTokens.spaceMd),
      decoration: BoxDecoration(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
        border: Border.all(
          color: annual ? surfaces.accent : surfaces.cardBorder,
          width: annual ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  annual ? l10n.paywallPlanAnnual : l10n.paywallPlanMonthly,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              Text(
                plan.formattedPrice,
                // The store's string may carry Latin digits and a currency
                // code: keep it in one direction inside an RTL row.
                textDirection: TextDirection.ltr,
                style: theme.textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: AzmTokens.spaceXs),
          Text(
            terms,
            style: theme.textTheme.bodySmall?.copyWith(
              color: surfaces.mutedText,
            ),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.message,
    super.key,
    this.title,
    this.actionLabel,
    this.actionKey,
    this.onAction,
  });

  final IconData icon;
  final String? title;
  final String message;
  final String? actionLabel;
  final Key? actionKey;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    return Container(
      padding: const EdgeInsets.all(AzmTokens.spaceMd),
      decoration: BoxDecoration(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
        border: Border.all(color: surfaces.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(icon, color: surfaces.accent),
              const SizedBox(width: AzmTokens.spaceSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (title != null) ...<Widget>[
                      Text(title!, style: theme.textTheme.titleMedium),
                      const SizedBox(height: AzmTokens.spaceXs),
                    ],
                    Text(message),
                  ],
                ),
              ),
            ],
          ),
          if (actionLabel != null) ...<Widget>[
            const SizedBox(height: AzmTokens.spaceSm),
            AzmPrimaryButton(
              key: actionKey,
              label: actionLabel!,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}
