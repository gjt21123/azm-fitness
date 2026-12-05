import 'package:flutter/material.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/ui/azm_pill.dart';

/// The `select` key of `adjustedLabel` and of the level names for a level.
String adjustLevelKey(int level) => switch (level) {
  <= -2 => 'muchEasier',
  -1 => 'littleEasier',
  1 => 'littleHarder',
  >= 2 => 'muchHarder',
  _ => 'asDesigned',
};

/// The level's name: "Much easier" .. "Much harder", "As designed" for 0.
String adjustLevelName(AppL10n l10n, int level) => switch (level) {
  <= -2 => l10n.adjustLevelMuchEasier,
  -1 => l10n.adjustLevelLittleEasier,
  1 => l10n.adjustLevelLittleHarder,
  >= 2 => l10n.adjustLevelMuchHarder,
  _ => l10n.adjustLevelAsDesigned,
};

/// RFC-0004 §D.3 "Labels after a change": «معدّلة: أصعب قليلاً» / "Adjusted:
/// a little harder", from the snapshot's `adjustment.level`. Renders nothing
/// at level 0. [dark] is the player's fixed-dark chrome.
class AdjustedPlanLabel extends StatelessWidget {
  const AdjustedPlanLabel({required this.level, super.key, this.dark = false});

  final int level;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    if (level == 0) return const SizedBox.shrink();
    final l10n = AppL10n.of(context);
    final label = l10n.adjustedLabel(adjustLevelKey(level));
    if (!dark) {
      return AzmPill(key: const Key('adjusted-plan-label'), label: label);
    }
    return Padding(
      padding: const EdgeInsets.only(top: AzmTokens.spaceXs),
      child: Row(
        key: const Key('adjusted-plan-label'),
        children: <Widget>[
          const Icon(Icons.tune, size: 16, color: AzmTokens.mutedOnDark),
          const SizedBox(width: AzmTokens.spaceXs),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: AzmTokens.mutedOnDark),
            ),
          ),
        ],
      ),
    );
  }
}
