import 'package:flutter/material.dart';

import '../../app/theme/azm_surfaces.dart';
import '../../app/theme/azm_tokens.dart';

/// Where an [AzmPill] sits, which fixes its colours.
enum AzmPillTone {
  /// On a theme card: the muted fill with `onSurface` text (`charcoal` on
  /// `surfaceVariant` 13.09:1 light, cream on `inkControl` 8.83:1 dark).
  muted,

  /// Emphasised: a fixed cream pill with navy text (12.18:1) in both modes,
  /// from the workout preview's former navy hero (`82:12`).
  cream,
}

/// A small non-interactive label: a tag ("Suits you") or a hero fact.
///
/// `labelMedium` (13 px, 600). The muted tag keeps its 8 × 4 px padding; the
/// cream pill keeps the workout preview's 12 × 6 px. The text is its own
/// semantics label; the pill adds a container so it reads as one item.
class AzmPill extends StatelessWidget {
  const AzmPill({
    required this.label,
    super.key,
    this.tone = AzmPillTone.muted,
  });

  final String label;
  final AzmPillTone tone;

  @override
  Widget build(BuildContext context) {
    final (fill, ink) = switch (tone) {
      AzmPillTone.muted => (
        context.azmSurfaces.surfaceMuted,
        Theme.of(context).colorScheme.onSurface,
      ),
      AzmPillTone.cream => (AzmTokens.surface, AzmTokens.ink),
    };
    final padding = tone == AzmPillTone.muted
        ? const EdgeInsets.symmetric(horizontal: AzmTokens.spaceSm, vertical: 4)
        : const EdgeInsets.symmetric(
            horizontal: AzmTokens.spaceSmMd,
            vertical: 6,
          );
    return Semantics(
      container: true,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(color: ink),
        ),
      ),
    );
  }
}
