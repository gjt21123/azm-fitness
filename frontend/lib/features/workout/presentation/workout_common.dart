import 'package:flutter/material.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ui/azm_dialog.dart';

// The state widgets the workout screens share (preview, player, result):
// loading, error, a message with one action, a notice with actions, and an
// icon line. RP3 moved them out of `workout_screens.dart` so the player and
// the result screen can live in their own files.

class WorkoutLoading extends StatelessWidget {
  const WorkoutLoading({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const CircularProgressIndicator(),
          const SizedBox(height: AzmTokens.spaceMd),
          Text(l10n.stateLoading),
        ],
      ),
    );
  }
}

class WorkoutErrorState extends StatelessWidget {
  const WorkoutErrorState({
    required this.error,
    required this.onRetry,
    super.key,
  });

  final Object? error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final failure = error is AzmFailure
        ? error! as AzmFailure
        : const AzmFailure(kind: AzmErrorKind.unknown);
    return WorkoutMessageState(
      icon: failure.kind == AzmErrorKind.network
          ? Icons.cloud_off_outlined
          : Icons.error_outline,
      iconColor: Theme.of(context).colorScheme.error,
      message: failure.localizedMessage(l10n),
      actionLabel: l10n.actionRetry,
      onAction: onRetry,
    );
  }
}

class WorkoutMessageState extends StatelessWidget {
  const WorkoutMessageState({
    required this.icon,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.iconColor,
    super.key,
  });

  final IconData icon;
  final Color? iconColor;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AzmTokens.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, color: iconColor),
            const SizedBox(height: AzmTokens.spaceSm),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: AzmTokens.spaceMd),
            FilledButton(onPressed: onAction, child: Text(actionLabel)),
          ],
        ),
      ),
    );
  }
}

/// A quiet notice with one or two actions: sync states in the player and on
/// the result screen, the running-workout notice on the preview.
class WorkoutNoticeCard extends StatelessWidget {
  const WorkoutNoticeCard({
    required this.icon,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    super.key,
  });

  final IconData icon;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  /// An optional second action, shown before [actionLabel].
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
      padding: const EdgeInsets.all(AzmTokens.spaceSm),
      decoration: BoxDecoration(
        color: context.azmSurfaces.surfaceMuted,
        borderRadius: BorderRadius.circular(AzmTokens.controlRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon),
              const SizedBox(width: AzmTokens.spaceSm),
              Expanded(child: Text(message)),
            ],
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Wrap(
              alignment: WrapAlignment.end,
              children: <Widget>[
                if (secondaryActionLabel != null)
                  TextButton(
                    key: const Key('notice-secondary-action'),
                    onPressed: onSecondaryAction,
                    child: Text(secondaryActionLabel!),
                  ),
                TextButton(onPressed: onAction, child: Text(actionLabel)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class WorkoutInfoLine extends StatelessWidget {
  const WorkoutInfoLine({
    required this.icon,
    required this.text,
    this.color,
    super.key,
  });

  final IconData icon;
  final String text;

  /// Null: the theme's secondary text colour. White on the rest screen.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? context.azmSurfaces.mutedText;
    return Padding(
      padding: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 18, color: tint),
          const SizedBox(width: AzmTokens.spaceSm),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: tint),
            ),
          ),
        ],
      ),
    );
  }
}

/// A confirmation in the reference's dialog (d094, `AzmDialog`): the
/// gradient pill confirms (`dialog-confirm`), the outlined pill cancels.
Future<bool> confirmWorkoutAction(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  required String cancelLabel,
}) async {
  final result = await showAzmDialog<bool>(
    context: context,
    builder: (context) => AzmDialog(
      title: title,
      message: body,
      primaryLabel: confirmLabel,
      primaryKey: const Key('dialog-confirm'),
      onPrimary: () => Navigator.of(context).pop(true),
      secondaryLabel: cancelLabel,
      onSecondary: () => Navigator.of(context).pop(false),
    ),
  );
  return result ?? false;
}
