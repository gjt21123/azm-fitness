import 'package:flutter/material.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/models/catalog.dart';
import '../../catalog/application/exercise_catalog_controller.dart';

enum ExerciseInfoTab { video, muscles, tutorial }

/// p029–p031: a quiet segmented pill below the well. When an equal segment
/// cannot fit a complete word, full-width choices retain readable labels
/// rather than breaking words/glyphs. Every choice retains a 48 dp target.
class ExerciseInfoTabs extends StatelessWidget {
  const ExerciseInfoTabs({
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final ExerciseInfoTab selected;
  final ValueChanged<ExerciseInfoTab> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final labels = <ExerciseInfoTab, String>{
      ExerciseInfoTab.video: l10n.dr20TabVideo,
      ExerciseInfoTab.muscles: l10n.dr20TabMuscles,
      ExerciseInfoTab.tutorial: l10n.dr20TabTutorial,
    };
    return Align(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Material(
          color: surfaces.surfaceMuted,
          borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final style = Theme.of(context).textTheme.bodyMedium!;
              final direction = Directionality.of(context);
              final scaler = MediaQuery.textScalerOf(context);
              final available = constraints.maxWidth / labels.length - 16;
              var stacked = false;
              // Measure actual localized words with the active font/scaler.
              // Multi-word labels may wrap at spaces in the reference row;
              // individual words must never be forced into letter fragments.
              for (final label in labels.values) {
                for (final word in label.split(RegExp(r'\s+'))) {
                  final painter = TextPainter(
                    text: TextSpan(text: word, style: style),
                    textDirection: direction,
                    textScaler: scaler,
                  )..layout();
                  stacked |= painter.width > available;
                  painter.dispose();
                }
              }
              final choices = <Widget>[
                for (final tab in ExerciseInfoTab.values)
                  Semantics(
                    key: Key('exercise-info-tab-${tab.name}'),
                    button: true,
                    selected: selected == tab,
                    child: Material(
                      color: selected == tab
                          ? Theme.of(context).colorScheme.primary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(
                          AzmTokens.radiusPill,
                        ),
                        onTap: () => onSelected(tab),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: AzmTokens.minTapTarget,
                          ),
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                              child: Text(
                                labels[tab]!,
                                textAlign: TextAlign.center,
                                style: style.copyWith(
                                  color: selected == tab
                                      ? Theme.of(context).colorScheme.onPrimary
                                      : Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ];
              return stacked
                  ? Column(
                      key: const Key('exercise-info-tabs-stacked'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: choices,
                    )
                  : Row(
                      key: const Key('exercise-info-tabs-row'),
                      children: <Widget>[
                        for (final choice in choices) Expanded(child: choice),
                      ],
                    );
            },
          ),
        ),
      ),
    );
  }
}

/// Local, inert fallback wells: never invent a body map, tutorial binding,
/// playback control or link. Muscle relationships come from the release;
/// localized names use the same cached reference labels as the sheet.
class ExerciseInfoLocalPanel extends StatelessWidget {
  const ExerciseInfoLocalPanel({
    required this.tab,
    required this.exercise,
    required this.labels,
    super.key,
  });

  final ExerciseInfoTab tab;
  final ExerciseReleaseSummary? exercise;
  final CatalogReferenceLabels labels;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final muscles = <MuscleRole, Set<String>>{
      for (final role in <MuscleRole>[MuscleRole.primary, MuscleRole.secondary])
        role: <String>{
          for (final muscle in exercise?.muscles ?? const <ExerciseMuscle>[])
            if (muscle.role == role) ?labels.muscles[muscle.muscleGroup.code],
        },
    };
    return DecoratedBox(
      key: Key('exercise-info-${tab.name}-panel'),
      decoration: BoxDecoration(
        color: surfaces.surfaceMuted,
        borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
      ),
      child: SingleChildScrollView(
        // Each well starts at its own top, including after an exercise swap.
        key: ValueKey((tab, exercise?.id)),
        padding: const EdgeInsets.all(AzmTokens.spaceMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              tab == ExerciseInfoTab.tutorial
                  ? l10n.dr20TutorialUnavailable
                  : l10n.dr20MuscleArtworkUnavailable,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: surfaces.mutedText),
            ),
            if (tab == ExerciseInfoTab.muscles) ...<Widget>[
              if (muscles.values.every((names) => names.isEmpty))
                Padding(
                  padding: const EdgeInsets.only(top: AzmTokens.spaceMd),
                  child: Text(l10n.catalogNoMuscles),
                ),
              for (final role in muscles.keys)
                if (muscles[role]!.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AzmTokens.spaceMd),
                  Semantics(
                    header: true,
                    child: Text(
                      role == MuscleRole.primary
                          ? l10n.dr20PrimaryMuscles
                          : l10n.dr20SecondaryMuscles,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  for (final name in muscles[role]!) Text(name),
                ],
            ],
          ],
        ),
      ),
    );
  }
}
