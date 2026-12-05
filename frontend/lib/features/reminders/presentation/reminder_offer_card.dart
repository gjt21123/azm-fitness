import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../workout/application/active_workout_controller.dart';
import '../application/reminder_offer_controller.dart';

/// RFC-0002 §8 (SR6b): the post-workout reminder offer is an inline card,
/// never a modal: the value line, "Pick a time" and "Not now". It reuses the
/// soft-offer card language of SP1b-D02 (accent border, one icon) and names
/// no time, streak or workout.
class ReminderOfferCard extends StatelessWidget {
  const ReminderOfferCard({
    required this.onPickTime,
    required this.onDismiss,
    super.key,
  });

  final VoidCallback onPickTime;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;

    return Semantics(
      container: true,
      child: Container(
        key: const Key('reminder-offer'),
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
                Icon(
                  Icons.notifications_active_outlined,
                  color: surfaces.accent,
                ),
                const SizedBox(width: AzmTokens.spaceSm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Semantics(
                        header: true,
                        child: Text(
                          l10n.reminderOfferTitle,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(height: AzmTokens.spaceXs),
                      Text(l10n.reminderOfferBody),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AzmTokens.spaceMd),
            AzmPrimaryButton(
              key: const Key('reminder-offer-pick-time'),
              label: l10n.reminderOfferPickTime,
              onPressed: onPickTime,
            ),
            const SizedBox(height: AzmTokens.spaceXs),
            TextButton(
              key: const Key('reminder-offer-dismiss'),
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
              ),
              onPressed: onDismiss,
              child: Text(l10n.reminderOfferNotNow),
            ),
          ],
        ),
      ),
    );
  }
}

/// The card on the workout summary of [clientSessionId]; renders nothing
/// unless [ReminderOfferController] granted the offer to that summary.
class ReminderSummaryOffer extends ConsumerWidget {
  const ReminderSummaryOffer({required this.clientSessionId, super.key});

  final String clientSessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offer = ref.watch(reminderOfferControllerProvider);
    if (offer != clientSessionId) return const SizedBox.shrink();
    final controller = ref.read(reminderOfferControllerProvider.notifier);
    return Padding(
      padding: const EdgeInsets.only(top: AzmTokens.spaceMd),
      child: ReminderOfferCard(
        onPickTime: () async {
          controller.dismiss();
          // Leaves the summary the way its "Done" does: the result is
          // confirmed, so nothing unsynced is dropped.
          await ref.read(activeWorkoutControllerProvider.notifier).dismiss();
          if (!context.mounted) return;
          GoRouter.of(context).go(
            '${AzmRoutes.remindersFullPath}/${AzmRoutes.reminderExplainPath}',
          );
        },
        onDismiss: controller.dismiss,
      ),
    );
  }
}
