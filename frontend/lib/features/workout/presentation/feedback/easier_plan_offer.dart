import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/l10n/app_localizations.dart';
import '../../../../app/theme/azm_surfaces.dart';
import '../../../../app/theme/azm_tokens.dart';
import '../../../../core/backend/azm_backend.dart';
import '../../../programs/application/plan_adjustment.dart';
import '../../../programs/application/program_controller.dart';
import '../../../programs/presentation/adjust_plan.dart';
import '../../domain/prescription_adjustment.dart';

// ---------------------------------------------------------------------------
// RFC-0004 §D.2 (FB2c): the quit sheet's "Make the plan easier?" follow-up,
// after *too hard* (on the summary) and after *pain* (below the safety copy).
// Both open FB2b's preview one step easier with `p_source = user_choice`.
// ---------------------------------------------------------------------------

/// Whether the offer may show for a workout of [enrollmentId]: never for a
/// free workout (null), with the build flag off, once the server answered
/// `ADJUSTMENT_UNAVAILABLE`, while the enrolment is not (or not yet known to
/// be) the active one, or when the plan is already as easy as it goes.
final easierPlanOfferProvider = Provider.family<bool, String?>((
  ref,
  enrollmentId,
) {
  if (!adjustPlanEnabled || enrollmentId == null) return false;
  if (ref.watch(adjustmentUnavailableProvider)) return false;
  final active = ref.watch(activeEnrollmentProvider).valueOrNull;
  if (active == null || active.id != enrollmentId) return false;
  final level =
      ref.watch(currentAdjustmentProvider(enrollmentId)).valueOrNull?.level ??
      0;
  return level > PrescriptionAdjustmentRule.minLevel;
});

/// The `client_session_id` whose summary opens the easier preview at once:
/// set by *pain*'s "End and preview an easier plan" before the closing call
/// is queued, cleared when the summary reads it. Memory only — nothing about
/// *pain* reaches the stored document or the server (§E.2).
final easierPlanAfterQuitProvider = StateProvider<String?>((ref) => null);

/// The preview one step easier than the current level, as the user's own
/// choice.
Future<void> openEasierPlanPreview(
  BuildContext context, {
  required String enrollmentId,
}) => openAdjustPlanPreview(
  context,
  query: AdjustmentPreviewQuery(enrollmentId: enrollmentId, delta: -1),
  source: AdjustmentSource.userChoice,
);

/// The *too hard* follow-up on the summary: "Make the plan easier?" with
/// "Preview change" and "Not now". Hidden when [easierPlanOfferProvider]
/// says no, after "Not now" and once the preview was opened.
class EasierPlanOfferCard extends ConsumerStatefulWidget {
  const EasierPlanOfferCard({required this.enrollmentId, super.key});

  final String? enrollmentId;

  @override
  ConsumerState<EasierPlanOfferCard> createState() =>
      _EasierPlanOfferCardState();
}

class _EasierPlanOfferCardState extends ConsumerState<EasierPlanOfferCard> {
  bool _closed = false;

  @override
  Widget build(BuildContext context) {
    final enrollmentId = widget.enrollmentId;
    if (_closed ||
        enrollmentId == null ||
        !ref.watch(easierPlanOfferProvider(enrollmentId))) {
      return const SizedBox.shrink();
    }
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    return Container(
      key: const Key('fb2c-easier-offer'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: AzmTokens.spaceMd),
      padding: const EdgeInsets.all(AzmTokens.spaceMd),
      decoration: BoxDecoration(
        color: context.azmSurfaces.card,
        border: Border.all(color: context.azmSurfaces.cardBorder),
        borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(l10n.fb2cEasierPlanOffer, style: theme.textTheme.titleMedium),
          const SizedBox(height: AzmTokens.spaceXs),
          Text(
            l10n.fb2cEasierPlanBody,
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.azmSurfaces.mutedText,
            ),
          ),
          const SizedBox(height: AzmTokens.spaceSmMd),
          Wrap(
            spacing: AzmTokens.spaceSm,
            runSpacing: AzmTokens.spaceSm,
            children: <Widget>[
              FilledButton(
                key: const Key('fb2c-easier-preview'),
                onPressed: () {
                  setState(() => _closed = true);
                  openEasierPlanPreview(context, enrollmentId: enrollmentId);
                },
                child: Text(l10n.feedbackSuggestPreview),
              ),
              TextButton(
                key: const Key('fb2c-easier-not-now'),
                onPressed: () => setState(() => _closed = true),
                child: Text(l10n.feedbackSuggestNotNow),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
