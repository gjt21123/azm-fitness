import 'package:flutter/material.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/theme/azm_surfaces.dart';
import '../../app/theme/azm_tokens.dart';
import 'azm_buttons.dart';

/// The tone of an [AzmStateView], which selects the icon-tile ring/glyph
/// colour. `TOKENS.md` documents no separate hue per state (no orange or
/// blue-grey token is accepted), so both tones use `azm.action`; [danger]
/// exists for a destructive/hard-failure reading of the same layout and uses
/// the accepted `azm.danger` token instead of inventing a new one.
enum AzmStateTone { action, danger }

/// The one shared full-screen state layout for empty, offline and
/// recoverable-error content (`docs/design/UI_CONTRACT.md` "Global state
/// contract"), restyled from the State screen family (STATE-01 `20:2` empty,
/// STATE-02 `20:14` offline, STATE-03 `20:26` error).
///
/// A 128 px icon tile, a bold title, muted body copy, up to two stacked
/// full-width buttons (primary then secondary) and an optional close glyph
/// in the top corner, exactly as `TOKENS.md`'s "State screen (`20:2` family)"
/// component spec describes. Every screen that needs an empty, offline or
/// recoverable-error state should build it from this widget instead of a
/// bespoke layout, per the SD2 acceptance criteria; screens not yet migrated
/// keep their existing states until a later session adopts this widget.
class AzmStateView extends StatelessWidget {
  const AzmStateView({
    required this.icon,
    required this.title,
    required this.message,
    super.key,
    this.tone = AzmStateTone.action,
    this.primaryActionLabel,
    this.onPrimaryAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.onClose,
  });

  final IconData icon;
  final String title;
  final String message;
  final AzmStateTone tone;
  final String? primaryActionLabel;
  final VoidCallback? onPrimaryAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  /// Close glyph in the top corner (STATE-01/02/03 all carry one). Omit it
  /// when the state view is not dismissible on its own, e.g. inline in a
  /// scrollable list.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = tone == AzmStateTone.danger
        ? theme.colorScheme.error
        : context.azmSurfaces.accent;

    return Padding(
      padding: const EdgeInsets.all(AzmTokens.spaceLg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Align(
            alignment: AlignmentDirectional.topEnd,
            child: onClose == null
                ? const SizedBox(height: AzmTokens.minTapTarget)
                : IconButton(
                    onPressed: onClose,
                    icon: const Icon(Icons.close),
                    tooltip: MaterialLocalizations.of(context)
                        .closeButtonTooltip,
                  ),
          ),
          const SizedBox(height: AzmTokens.spaceMd),
          Container(
            width: 128,
            height: 128,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AzmTokens.surfaceVariant,
              border: Border.all(color: accent, width: 2),
            ),
            child: Icon(icon, color: accent, size: 56),
          ),
          const SizedBox(height: AzmTokens.spaceLg),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          Text(
            message,
            textAlign: TextAlign.center,
            // Theme-aware: `AzmTokens.muted` measures 3.69:1 on the dark
            // scaffold, so every empty/error message this shared view shows
            // would have been below AA in dark (DEF-03).
            style: theme.textTheme.bodyLarge?.copyWith(
              color: context.azmSurfaces.mutedText,
            ),
          ),
          const SizedBox(height: AzmTokens.spaceLg),
          if (primaryActionLabel != null) ...<Widget>[
            AzmPrimaryButton(
              label: primaryActionLabel!,
              onPressed: onPrimaryAction,
            ),
            const SizedBox(height: AzmTokens.spaceSmMd),
          ],
          if (secondaryActionLabel != null)
            AzmSecondaryButton(
              label: secondaryActionLabel!,
              onPressed: onSecondaryAction,
            ),
        ],
      ),
    );
  }
}

/// One rounded placeholder block for a loading skeleton. Colour is
/// `azm.surfaceVariant`, the same token `TOKENS.md` assigns the blue-grey
/// drift on STATE-05 (`86:275`) once resolved to the warm neutral set.
class AzmSkeletonBox extends StatelessWidget {
  const AzmSkeletonBox({
    required this.height,
    super.key,
    this.width = double.infinity,
    this.radius = AzmTokens.radiusInner,
  });

  final double height;
  final double width;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AzmTokens.surfaceVariant,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// The one shared loading skeleton (STATE-05 `86:275`): a title bar, a full
/// bar, a large block, a row of four squares, two more bars and a caption.
/// No node in the file specifies shimmer or any other motion, so the blocks
/// are static (`TOKENS.md` "Motion": unresolved).
class AzmSkeleton extends StatelessWidget {
  const AzmSkeleton({super.key, this.caption});

  final String? caption;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.all(AzmTokens.spaceLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const AzmSkeletonBox(height: 20, width: 140),
          const SizedBox(height: AzmTokens.spaceMd),
          const AzmSkeletonBox(height: 48),
          const SizedBox(height: AzmTokens.spaceMd),
          const AzmSkeletonBox(height: 160, radius: AzmTokens.radiusCard),
          const SizedBox(height: AzmTokens.spaceMd),
          const AzmSkeletonBox(height: 16, width: 180),
          const SizedBox(height: AzmTokens.spaceSmMd),
          Row(
            children: List<Widget>.generate(
              4,
              (index) => Expanded(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(
                    end: index == 3 ? 0 : AzmTokens.spaceSmMd,
                  ),
                  child: const AzmSkeletonBox(height: 64),
                ),
              ),
            ),
          ),
          const SizedBox(height: AzmTokens.spaceMd),
          const AzmSkeletonBox(height: 16, width: 140),
          const SizedBox(height: AzmTokens.spaceSmMd),
          const AzmSkeletonBox(height: 64),
          const SizedBox(height: AzmTokens.spaceSmMd),
          const AzmSkeletonBox(height: 64),
          const SizedBox(height: AzmTokens.spaceLg),
          Text(
            caption ?? l10n.stateLoading,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.azmSurfaces.mutedText,
            ),
          ),
        ],
      ),
    );
  }
}
