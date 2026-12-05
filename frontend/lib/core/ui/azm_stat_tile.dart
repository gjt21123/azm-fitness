import 'package:flutter/material.dart';

import '../../app/theme/azm_surfaces.dart';
import '../../app/theme/azm_tokens.dart';
import 'azm_card.dart';

/// One figure and its label in a card: the Progress totals and the workout
/// summary tiles.
///
/// The reference's stat (d063 "1 Workout", d056 "12 Exercises"): the
/// figure in the bold Outfit figures (24, tabular), the label `bodySmall`
/// (14) in the muted text colour.
/// Both are merged into one semantics node, so a screen reader reads the
/// figure and its label as one item instead of two unrelated texts.
class AzmStatTile extends StatelessWidget {
  const AzmStatTile({required this.value, required this.label, super.key});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return MergeSemantics(
      child: AzmCard(
        padding: const EdgeInsets.symmetric(
          vertical: AzmTokens.spaceMd,
          horizontal: AzmTokens.spaceSm,
        ),
        child: Column(
          children: <Widget>[
            Text(
              value,
              style: text.displaySmall?.copyWith(
                fontSize: AzmTokens.textSizeH3,
              ),
            ),
            const SizedBox(height: AzmTokens.spaceXs),
            Text(
              label,
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(
                color: context.azmSurfaces.mutedText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
