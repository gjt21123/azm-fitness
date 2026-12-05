import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../application/premium_providers.dart';

/// ADR-0009 §5 rule 5: the founders' status card with the membership's end
/// date. In the last 7 days it becomes the pre-expiry notice, the only
/// paywall-adjacent surface during the grant; it is never a push (D-021).
///
/// Renders nothing for a user without an effective founders' grant.
class FoundersCard extends ConsumerWidget {
  const FoundersCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(premiumStateProvider);
    final until = state.foundersUntil;
    if (until == null) return const SizedBox.shrink();
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final now = ref.watch(premiumClockProvider)();
    final endsSoon = state.foundersEndsSoon(now);
    // The last day the grant is effective, in the device's calendar.
    final date = (DateFormat.yMMMMd(
      Localizations.localeOf(context).toLanguageTag(),
    )..useNativeDigits = false).format(until.toLocal());
    // QA2-F03: whole calendar days between the two local dates, so the
    // count agrees with [date]; 22 h before an end tomorrow is "1 day",
    // not "ends today".
    final localNow = now.toLocal();
    final localUntil = until.toLocal();
    final daysLeft =
        DateTime.utc(localUntil.year, localUntil.month, localUntil.day)
            .difference(
              DateTime.utc(localNow.year, localNow.month, localNow.day),
            )
            .inDays;

    return Container(
      key: Key(endsSoon ? 'founders-ending-notice' : 'founders-card'),
      padding: const EdgeInsets.all(AzmTokens.spaceMd),
      decoration: BoxDecoration(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
        border: Border.all(
          color: endsSoon ? surfaces.accent : surfaces.cardBorder,
          width: endsSoon ? 1.5 : 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            endsSoon
                ? Icons.hourglass_bottom_outlined
                : Icons.workspace_premium_outlined,
            color: surfaces.accent,
          ),
          const SizedBox(width: AzmTokens.spaceSm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // QA2-F21: a heading, like the paywall and offer titles.
                Semantics(
                  header: true,
                  child: Text(
                    l10n.paywallFoundersTitle,
                    key: const Key('founders-title'),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: AzmTokens.spaceXs),
                Text(
                  endsSoon
                      ? l10n.paywallFoundersEndingBody(daysLeft, date)
                      : l10n.paywallFoundersBody(date),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
