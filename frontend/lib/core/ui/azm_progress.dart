import 'package:flutter/material.dart';

import '../../app/theme/azm_surfaces.dart';
import '../../app/theme/azm_tokens.dart';

/// The player's progress bar (d120, d121, d043): a 3 dp accent bar with a
/// rounded end across the full width, one segment per exercise. The
/// reference draws it with no visible gaps and no track (the track is the
/// white page); [gap] and [trackColor] let a screen show the segments.
///
/// [completed] of [total] segments are filled; [current] (0–1) fills part
/// of the next one, for a timed exercise in progress. The bar is one
/// semantics node whose label is [semanticLabel] and value
/// "[completed] / [total]".
class AzmSegmentedProgressBar extends StatelessWidget {
  const AzmSegmentedProgressBar({
    required this.completed,
    required this.total,
    required this.semanticLabel,
    super.key,
    this.current = 0,
    this.gap = 0,
    this.height = AzmTokens.progressBarHeight,
    this.trackColor,
  }) : assert(total > 0),
       assert(completed >= 0 && completed <= total);

  final int completed;
  final int total;
  final double current;
  final double gap;
  final double height;

  /// Null: transparent, as in the reference.
  final Color? trackColor;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final fill = context.azmSurfaces.accent;
    final track = trackColor ?? Colors.transparent;
    final partial = current.clamp(0.0, 1.0);
    return Semantics(
      container: true,
      label: semanticLabel,
      value: '$completed / $total',
      child: SizedBox(
        height: height,
        child: gap == 0
            ? _Bar(
                fraction:
                    (completed + (completed < total ? partial : 0)) / total,
                fill: fill,
                track: track,
                radius: height / 2,
              )
            : Row(
                children: <Widget>[
                  for (var index = 0; index < total; index++) ...<Widget>[
                    if (index > 0) SizedBox(width: gap),
                    Expanded(
                      child: _Bar(
                        fraction: index < completed
                            ? 1
                            : (index == completed ? partial : 0),
                        fill: fill,
                        track: track,
                        radius: height / 2,
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

/// The onboarding stepper (d002, d005, d013): a 167 × 4 pill, the accent
/// fill over the light track, centred by its parent. [value] is 0–1.
class AzmStepProgress extends StatelessWidget {
  const AzmStepProgress({
    required this.value,
    required this.semanticLabel,
    super.key,
  });

  final double value;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    return Semantics(
      container: true,
      label: semanticLabel,
      value: '${(value.clamp(0.0, 1.0) * 100).round()}%',
      child: SizedBox(
        width: AzmTokens.stepperWidth,
        height: AzmTokens.stepperHeight,
        child: _Bar(
          fraction: value,
          fill: surfaces.accent,
          track: surfaces.track,
          radius: AzmTokens.stepperHeight / 2,
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.fraction,
    required this.fill,
    required this.track,
    required this.radius,
  });

  final double fraction;
  final Color fill;
  final Color track;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final rounded = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(color: track, borderRadius: rounded),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: FractionallySizedBox(
          widthFactor: fraction.clamp(0.0, 1.0),
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(color: fill, borderRadius: rounded),
          ),
        ),
      ),
    );
  }
}
