import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_scale.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/workout.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_media_slot.dart';
import '../../../core/ui/azm_text.dart';
import '../../catalog/application/exercise_catalog_controller.dart';
import '../domain/workout_edits.dart';
import 'exercise_info_tabs.dart';
import 'workout_labels.dart';
import 'workout_media.dart';

/// One exercise the info sheet can show: its summary (name, media, steps,
/// cues, muscles) and the prescription it is played with.
class ExerciseInfoEntry {
  const ExerciseInfoEntry({required this.exercise, required this.item});

  final ExerciseReleaseSummary? exercise;
  final ItemSnapshot item;
}

/// PF1 (`p029`): what the sheet changes when opened from the edit page:
/// "Replace" at the top end and −/+ around the target. [watchEntry] reads
/// the row as it is now, so a change shows at once.
class ExerciseInfoEditing {
  const ExerciseInfoEditing({
    required this.watchEntry,
    required this.rangeOf,
    required this.onTarget,
    this.onReplace,
  });

  final ExerciseInfoEntry Function(WidgetRef ref, int index) watchEntry;
  final TargetEditRange? Function(int index) rangeOf;
  final void Function(WidgetRef ref, int index, int value) onTarget;
  final Future<void> Function(BuildContext context, WidgetRef ref, int index)?
  onReplace;
}

/// The reference's exercise information sheet (F12; d043/d044 from the
/// player's "?", d130 from a preview row): a white sheet with the 18 dp top
/// radius, the exercise name, AZM's own media in the well, the target
/// ("Repeat ×16" / "Duration 00:20"), the instruction steps, the coaching
/// cues as tips and the focus muscles, then a CLOSE pill. Opened from the
/// preview ([entries] holds every exercise), it also steps through the
/// workout with "‹ n/N ›" as d130 does.
///
/// DR20: Video reuses the existing loop/poster slot. Muscles uses only
/// catalogue relations and localized reference labels; anatomy and Tutorial
/// remain honest local unavailable states until approved assets exist.
/// Presentation only: no new media binding, controller call or route.
Future<void> showExerciseInfoSheet(
  BuildContext context, {
  required List<ExerciseInfoEntry> entries,
  required int index,
  bool navigable = false,
  void Function(ExerciseReleaseSummary exercise)? onOpenDetail,
  ExerciseInfoEditing? editing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AzmTokens.radiusCardLarge),
      ),
    ),
    clipBehavior: Clip.antiAlias,
    // DR5 (`p029`, `p101`): the sheet fills the screen to 20 dp under the
    // status bar.
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.97,
    ),
    builder: (context) => ExerciseInfoSheet(
      entries: entries,
      initialIndex: index,
      navigable: navigable,
      onOpenDetail: onOpenDetail,
      editing: editing,
    ),
  );
}

class ExerciseInfoSheet extends ConsumerStatefulWidget {
  const ExerciseInfoSheet({
    required this.entries,
    required this.initialIndex,
    this.navigable = false,
    this.onOpenDetail,
    this.editing,
    super.key,
  });

  final List<ExerciseInfoEntry> entries;
  final int initialIndex;
  final bool navigable;

  /// D-028 (SF2): the preview's sheet links to the full exercise detail
  /// (instructions, muscles, "workouts with this exercise"). The sheet is
  /// closed first, then this opens the detail over the preview.
  final void Function(ExerciseReleaseSummary exercise)? onOpenDetail;

  /// PF1: set from the edit page.
  final ExerciseInfoEditing? editing;

  @override
  ConsumerState<ExerciseInfoSheet> createState() => _ExerciseInfoSheetState();
}

class _ExerciseInfoSheetState extends ConsumerState<ExerciseInfoSheet> {
  late int _index = widget.initialIndex.clamp(0, widget.entries.length - 1);
  ExerciseInfoTab _tab = ExerciseInfoTab.video;
  bool _showTips = false;
  (int, String?)? _entryIdentity;

  @override
  void didUpdateWidget(covariant ExerciseInfoSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialIndex != widget.initialIndex) {
      _index = widget.initialIndex;
    }
    _index = _index.clamp(0, widget.entries.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final editing = widget.editing;
    final entry = editing?.watchEntry(ref, _index) ?? widget.entries[_index];
    final range = editing?.rangeOf(_index);
    final exercise = entry.exercise;
    // A target edit, locale/provider rebuild or covered route keeps selection.
    // Moving to another row or replacing its release starts at Video again.
    final identity = (_index, exercise?.id);
    if (_entryIdentity != identity) {
      _entryIdentity = identity;
      _tab = ExerciseInfoTab.video;
      _showTips = false;
    }
    final translation = exercise?.translation;
    final steps = translation?.instructionSteps ?? const <String>[];
    final cues = translation?.coachingCues ?? const <String>[];
    final labels = ref.watch(
      catalogReferenceLabelsProvider(ref.watch(activeContentLocaleProvider)),
    );
    final muscles = <String>[
      for (final muscle in exercise?.muscles ?? const <ExerciseMuscle>[])
        if (muscle.role == MuscleRole.primary)
          ?labels.muscles[muscle.muscleGroup.code],
    ];
    final name = displayExerciseName(
      exercise?.displayName ?? l10n.workoutExerciseFallback,
    );
    final isTimed = entry.item.targetKind == TargetKind.duration;
    final section = theme.textTheme.titleMedium?.copyWith(
      color: surfaces.accent,
    );

    return Column(
      key: const Key('player-instructions-sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            key: ValueKey(identity),
            // DR5 (`p029`): 15 dp sides, the name 24 dp under the top.
            padding: const EdgeInsets.fromLTRB(
              15,
              AzmTokens.spaceLg,
              15,
              AzmTokens.spaceMd,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          name,
                          key: const Key('exercise-info-name'),
                          style: theme.textTheme.exerciseName,
                        ),
                      ),
                    ),
                    // `p029`: ⇄ over "Replace" at the top end.
                    if (editing?.onReplace case final onReplace?
                        when exercise != null)
                      InkWell(
                        key: const Key('exercise-info-replace'),
                        borderRadius: BorderRadius.circular(
                          AzmTokens.radiusCard,
                        ),
                        onTap: () => onReplace(context, ref, _index),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: AzmTokens.minTapTarget,
                            minHeight: AzmTokens.minTapTarget,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(Icons.swap_horiz, color: surfaces.accent),
                              Text(
                                l10n.pf1InfoReplace,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: surfaces.accent,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AzmTokens.spaceMd),
                // p029–p031: only the well changes; prescription and prose
                // below remain shared. Do not keep a hidden Video slot active.
                SizedBox(
                  key: const Key('exercise-info-panel'),
                  height: context.azmDp(283),
                  child: _tab == ExerciseInfoTab.video
                      ? WorkoutExerciseMedia(
                          key: const Key('exercise-info-video-panel'),
                          exercise: exercise,
                          borderRadius: BorderRadius.circular(
                            AzmTokens.radiusCard,
                          ),
                          role: AzmMediaRole.loop,
                        )
                      : ExerciseInfoLocalPanel(
                          tab: _tab,
                          exercise: exercise,
                          labels: labels,
                        ),
                ),
                const SizedBox(height: AzmTokens.spaceSm),
                ExerciseInfoTabs(
                  selected: _tab,
                  onSelected: (tab) => setState(() => _tab = tab),
                ),
                const SizedBox(height: AzmTokens.spaceLg),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        isTimed ? l10n.rp3InfoDuration : l10n.rp3InfoRepeat,
                        style: section,
                      ),
                    ),
                    if (range != null && editing != null)
                      TargetStepper(
                        keyPrefix: 'exercise-info',
                        label: l10n.rp3bEditTargetLabel(
                          exercise?.displayName ?? l10n.workoutExerciseFallback,
                        ),
                        range: range,
                        current: editableTarget(entry.item) ?? 0,
                        edited: false,
                        valueKey: const Key('exercise-info-target'),
                        format: (target) => compactTarget(
                          l10n,
                          _withTarget(entry.item, target),
                        ),
                        onChanged: (value) =>
                            editing.onTarget(ref, _index, value),
                      )
                    else
                      Text(
                        compactTarget(l10n, entry.item),
                        key: const Key('exercise-info-target'),
                        // "×8–12" and "00:20" read left to right in Arabic
                        // too.
                        textDirection: TextDirection.ltr,
                        style: theme.textTheme.titleMedium,
                      ),
                  ],
                ),
                if (steps.isNotEmpty || cues.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AzmTokens.spaceLg),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(l10n.rp3InfoInstructions, style: section),
                      ),
                      if (cues.isNotEmpty)
                        Semantics(
                          toggled: _showTips,
                          child: IconButton(
                            key: const Key('exercise-info-tips'),
                            tooltip: l10n.rp3InfoTips,
                            onPressed: () =>
                                setState(() => _showTips = !_showTips),
                            icon: const Icon(Icons.info_outline),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AzmTokens.spaceSmMd),
                  for (final step in steps) _Paragraph(text: step),
                ],
                if (_showTips && cues.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AzmTokens.spaceMd),
                  Text(l10n.rp3InfoTips, style: section),
                  const SizedBox(height: AzmTokens.spaceSmMd),
                  for (final cue in cues) _Paragraph(text: cue),
                ],
                if (muscles.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AzmTokens.spaceMd),
                  Text(l10n.rp3InfoFocusArea, style: section),
                  const SizedBox(height: AzmTokens.spaceSmMd),
                  Wrap(
                    spacing: AzmTokens.spaceSm,
                    runSpacing: AzmTokens.spaceSm,
                    children: <Widget>[
                      for (final muscle in muscles) _FocusChip(label: muscle),
                    ],
                  ),
                ],
                if (widget.onOpenDetail != null && exercise != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      key: const Key('exercise-info-detail'),
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onOpenDetail!(exercise);
                      },
                      icon: const Icon(Icons.info_outline),
                      label: Text(l10n.rp3InfoMoreDetails),
                    ),
                  ),
                if (steps.isEmpty &&
                    cues.isEmpty &&
                    muscles.isEmpty) ...<Widget>[
                  const SizedBox(height: AzmTokens.spaceLg),
                  Text(
                    l10n.rp3InfoNoDetails,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: surfaces.mutedText,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        // The bottom bar (d130): "‹ n/N ›" then CLOSE when the sheet walks
        // the workout; CLOSE alone from the player (d043).
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: surfaces.divider)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AzmTokens.spaceSm,
                AzmTokens.spaceSm,
                AzmTokens.spaceSm,
                AzmTokens.spaceSm,
              ),
              child: Row(
                children: <Widget>[
                  if (widget.navigable &&
                      widget.entries.length > 1) ...<Widget>[
                    IconButton(
                      key: const Key('exercise-info-previous'),
                      tooltip: l10n.rp3InfoPrevious,
                      color: surfaces.accent,
                      onPressed: _index > 0
                          ? () => setState(() => _index--)
                          : null,
                      icon: const Icon(Icons.skip_previous),
                    ),
                    Text(
                      l10n.rp3InfoPosition(_index + 1, widget.entries.length),
                      key: const Key('exercise-info-position'),
                      style: theme.textTheme.titleMedium,
                    ),
                    IconButton(
                      key: const Key('exercise-info-next'),
                      tooltip: l10n.rp3InfoNext,
                      color: surfaces.accent,
                      onPressed: _index < widget.entries.length - 1
                          ? () => setState(() => _index++)
                          : null,
                      icon: const Icon(Icons.skip_next),
                    ),
                    const SizedBox(width: AzmTokens.spaceSm),
                  ],
                  // DR1-F02: a sheet confirm is solid blue; "Close" in
                  // sentence case (PAR2 p029).
                  Expanded(
                    child: AzmPrimaryButton(
                      key: const Key('player-instructions-close'),
                      solid: true,
                      label: l10n.dr5InfoClose,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// DR5 (`p029`): an instruction or a tip as a plain paragraph (17, 12 dp
/// apart), where AZM drew numbered discs and bullets.
class _Paragraph extends StatelessWidget {
  const _Paragraph({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
    );
  }
}

/// d130 "Focus area" chip: a quiet stadium with a blue dot.
class _FocusChip extends StatelessWidget {
  const _FocusChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AzmTokens.spaceMd,
        vertical: AzmTokens.spaceSm,
      ),
      decoration: ShapeDecoration(
        color: context.azmSurfaces.surfaceMuted,
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: context.azmSurfaces.accent,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: AzmTokens.spaceSm),
          Flexible(child: Text(label, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

ItemSnapshot _withTarget(ItemSnapshot item, int target) =>
    effectiveItem(item, target: target);

/// PF1 (`p026`, `p029`): a target between − and +, each a rounded square
/// inside a 48 dp target, the value (left to right, scaled down when the row
/// is narrow) between them, in the accent colour once [edited]. DR5,
/// measured at 425 dp: on the info sheet (`p029`) 32 dp outlined squares
/// around a 28 bold value; [compact] on the edit plan (`p026`) 24 dp grey
/// squares around a 15 regular value.
/// One adjustable control to a screen reader. Keys: `<keyPrefix>-decrease`,
/// `-increase` and `-value`, each followed by [keySuffix], unless
/// [valueKey] names the value.
class TargetStepper extends StatelessWidget {
  const TargetStepper({
    required this.keyPrefix,
    required this.label,
    required this.range,
    required this.current,
    required this.edited,
    required this.format,
    required this.onChanged,
    this.keySuffix = '',
    this.valueKey,
    this.compact = false,
    super.key,
  });

  /// DR5: the edit plan's smaller stepper (`p026`).
  final bool compact;

  final String keyPrefix;
  final String keySuffix;
  final Key? valueKey;
  final String label;
  final TargetEditRange range;
  final num current;
  final bool edited;
  final String Function(int target) format;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final shown = format(current.round());
    final square = compact ? 24.0 : 32.0;
    Widget button({required bool up}) {
      final active = up
          ? range.canIncrease(current)
          : range.canDecrease(current);
      return IconButton(
        key: Key('$keyPrefix-${up ? 'increase' : 'decrease'}$keySuffix'),
        style: IconButton.styleFrom(
          backgroundColor: compact ? surfaces.surfaceMuted : surfaces.card,
          disabledBackgroundColor: compact
              ? surfaces.surfaceMuted
              : surfaces.card,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          fixedSize: Size.square(square),
          minimumSize: Size.square(square),
          padding: EdgeInsets.zero,
          iconSize: compact ? 16 : 20,
          tapTargetSize: MaterialTapTargetSize.padded,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              compact ? 6 : AzmTokens.spaceSm,
            ),
            side: compact
                ? BorderSide.none
                : BorderSide(color: surfaces.cardBorder),
          ),
        ),
        onPressed: active
            ? () => onChanged(
                up ? range.increase(current) : range.decrease(current),
              )
            : null,
        icon: Icon(
          up ? Icons.add : Icons.remove,
          semanticLabel: up
              ? l10n.playerStepperIncrease(label)
              : l10n.playerStepperDecrease(label),
        ),
      );
    }

    return Semantics(
      container: true,
      label: label,
      value: shown,
      increasedValue: format(range.increase(current)),
      decreasedValue: format(range.decrease(current)),
      onIncrease: range.canIncrease(current)
          ? () => onChanged(range.increase(current))
          : null,
      onDecrease: range.canDecrease(current)
          ? () => onChanged(range.decrease(current))
          : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          button(up: false),
          // A narrow row (the edit plan at 360 dp, large text) scales the
          // value down; the 48 dp buttons never shrink.
          Flexible(
            child: ExcludeSemantics(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: compact ? 48 : 72),
                  child: Text(
                    shown,
                    key: valueKey ?? Key('$keyPrefix-value$keySuffix'),
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    style: compact
                        ? theme.textTheme.displaySmall?.copyWith(
                            fontSize: AzmTokens.textSizeLabel,
                            fontWeight: FontWeight.w400,
                            color: edited ? surfaces.accent : null,
                          )
                        : theme.textTheme.displaySmall?.copyWith(
                            color: edited ? surfaces.accent : null,
                          ),
                  ),
                ),
              ),
            ),
          ),
          button(up: true),
        ],
      ),
    );
  }
}
