import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_scale.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/models/catalog.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_pill.dart';
import '../../../core/ui/azm_text.dart';
import '../../catalog/application/exercise_catalog_controller.dart';
import '../application/replace_exercise.dart';
import '../domain/exercise_replacement.dart';
import 'workout_labels.dart';
import 'workout_media.dart';

// ---------------------------------------------------------------------------
// RX1: replace exercise (1.8.0 `p027`, `p028`), measured from `ui/` (dp =
// px × 160 / 476).
// ---------------------------------------------------------------------------

/// Opens the replace sheet for one workout item and returns the exercise the
/// user chose: another catalog exercise, or [planned] to put the planned
/// exercise back. Null when the sheet is closed without a choice.
///
/// [current] is the exercise in the slot now ([planned], or the replacement
/// chosen earlier).
Future<ExerciseReleaseSummary?> showReplaceExerciseSheet(
  BuildContext context, {
  required ExerciseReleaseSummary current,
  required ExerciseReleaseSummary planned,
}) {
  return showModalBottomSheet<ExerciseReleaseSummary>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AzmTokens.radiusCardLarge),
      ),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (_) => ReplaceExerciseSheet(current: current, planned: planned),
  );
}

/// `p027`: the full-height sheet. At the top the current exercise's 91 dp
/// media, "Current: NAME" and "Replace with…" (24 bold), the 51 dp close
/// disc at the end; then the filter pill (120 × 40 dp, accent) with
/// "Clear" at the other end, the active filter chips (32 dp), the 47 dp
/// search field, and the list: "Recommended" (two at the same level, two
/// easier, one harder; RX1-D01, RX2), "Your past choices" (RX2) and "All", 89 dp rows with the 75 dp media, the name in capitals, the
/// grey label and the choice circle at the end. A tap chooses.
class ReplaceExerciseSheet extends ConsumerStatefulWidget {
  const ReplaceExerciseSheet({
    required this.current,
    required this.planned,
    super.key,
  });

  final ExerciseReleaseSummary current;
  final ExerciseReleaseSummary planned;

  @override
  ConsumerState<ReplaceExerciseSheet> createState() =>
      _ReplaceExerciseSheetState();
}

class _ReplaceExerciseSheetState extends ConsumerState<ReplaceExerciseSheet> {
  late ReplaceFilter _filter = initialReplaceFilter(widget.current);
  final TextEditingController _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _replaced => widget.current.exerciseId != widget.planned.exerciseId;

  Future<void> _openFilter(List<ExerciseReleaseSummary> catalog) async {
    final chosen = await showModalBottomSheet<ReplaceFilter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AzmTokens.radiusCardLarge),
        ),
      ),
      builder: (_) => ReplaceFilterSheet(
        current: widget.current,
        catalog: catalog,
        initial: _filter,
      ),
    );
    if (chosen != null && mounted) setState(() => _filter = chosen);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final locale = ref.watch(activeContentLocaleProvider);
    final catalog = ref.watch(replaceCatalogProvider(locale));
    final rows = catalog.valueOrNull;
    final count = rows == null
        ? null
        : replacementCandidates(widget.current, rows, filter: _filter).length;
    final labels = ref.watch(catalogReferenceLabelsProvider(locale));

    final header = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(15, 32, 15, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // DR5: reference dp at 425, shrunk on a narrower phone (D-060 Q2).
          SizedBox.square(
            dimension: context.azmDp(91),
            child: WorkoutExerciseMedia(
              exercise: widget.current,
              padding: const EdgeInsets.all(AzmTokens.spaceXs),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l10n.rx1ReplaceCurrent(
                      displayExerciseName(widget.current.displayName),
                    ),
                    key: const Key('replace-current'),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: surfaces.mutedText,
                    ),
                  ),
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.rx1ReplaceTitle,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    final close = PositionedDirectional(
      top: 5,
      end: 5,
      child: IconButton(
        key: const Key('replace-close'),
        tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
        // DR5 (`p027`): a 32 dp disc drawn in the 48 dp target.
        style: IconButton.styleFrom(
          backgroundColor: surfaces.surfaceMuted,
          fixedSize: const Size.square(32),
          minimumSize: const Size.square(32),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        icon: Icon(Icons.close, size: 20, color: surfaces.mutedText),
        onPressed: () => Navigator.of(context).pop(),
      ),
    );

    final hasQuery = _search.text.trim().isNotEmpty;
    final controls = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(15, 18, 7, 0),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: <Widget>[
          FilledButton.icon(
            key: const Key('replace-filter'),
            onPressed: rows == null ? null : () => _openFilter(rows),
            style: FilledButton.styleFrom(
              backgroundColor: surfaces.accent,
              foregroundColor: AzmTokens.surface,
              // DR5 (`p027`): 120 × 40 dp drawn, in a 48 dp target.
              minimumSize: const Size(120, 40),
              fixedSize: MediaQuery.textScalerOf(context).scale(1) > 1
                  ? null
                  : const Size.fromHeight(40),
              tapTargetSize: MaterialTapTargetSize.padded,
              shape: const StadiumBorder(),
              textStyle: theme.textTheme.titleSmall,
            ),
            icon: const Icon(Icons.filter_alt_outlined, size: 21),
            label: Text(
              _filter.isActive && count != null
                  ? l10n.rx1FilterButtonCount(count)
                  : l10n.rx1FilterButton,
            ),
          ),
          if (_filter.isActive || hasQuery)
            TextButton(
              key: const Key('replace-clear'),
              onPressed: () {
                _search.clear();
                setState(() => _filter = const ReplaceFilter());
              },
              child: Text(l10n.rx1FilterClear),
            ),
        ],
      ),
    );

    final chips = <Widget>[
      if (_filter.area case final area?)
        _FilterChip(
          key: const Key('replace-chip-area'),
          label: replaceAreaLabel(l10n, area),
          onRemove: () =>
              setState(() => _filter = _filter.copyWith(area: null)),
        ),
      if (_filter.difficulty case final difficulty?)
        _FilterChip(
          key: const Key('replace-chip-difficulty'),
          label: replaceDifficultyLabel(l10n, difficulty),
          onRemove: () =>
              setState(() => _filter = _filter.copyWith(difficulty: null)),
        ),
      if (_filter.equipment case final kit?)
        _FilterChip(
          key: const Key('replace-chip-equipment'),
          label: kit == noEquipmentFilter
              ? l10n.rx1EquipmentNone
              : (labels.equipment[kit] ?? CatalogReferenceLabels.placeholder),
          onRemove: () =>
              setState(() => _filter = _filter.copyWith(equipment: null)),
        ),
    ];

    final search = Padding(
      padding: const EdgeInsets.fromLTRB(15, 12, 15, 8),
      child: TextField(
        key: const Key('replace-search'),
        controller: _search,
        textInputAction: TextInputAction.search,
        style: theme.textTheme.bodyLarge,
        decoration: InputDecoration(
          hintText: l10n.rx1SearchHint,
          hintStyle: theme.textTheme.bodyLarge?.copyWith(
            color: surfaces.mutedText,
          ),
          filled: true,
          fillColor: surfaces.surfaceMuted,
          isDense: true,
          // DR5 (`p027`): about 47 dp tall.
          contentPadding: const EdgeInsets.symmetric(vertical: 11),
          prefixIcon: Icon(Icons.search, color: surfaces.mutedText),
          suffixIcon: hasQuery
              ? IconButton(
                  key: const Key('replace-search-clear'),
                  tooltip: l10n.rx1FilterClear,
                  icon: Icon(Icons.cancel, color: surfaces.mutedText),
                  onPressed: _search.clear,
                )
              : null,
          border: const OutlineInputBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(AzmTokens.radiusPill),
            ),
            borderSide: BorderSide.none,
          ),
          enabledBorder: const OutlineInputBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(AzmTokens.radiusPill),
            ),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: const BorderRadius.all(
              Radius.circular(AzmTokens.radiusPill),
            ),
            borderSide: BorderSide(color: surfaces.accent, width: 1.5),
          ),
        ),
      ),
    );

    final List<Widget> list = catalog.when(
      loading: () => const <Widget>[
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: CircularProgressIndicator(key: Key('replace-loading')),
          ),
        ),
      ],
      error: (_, _) => <Widget>[
        SliverFillRemaining(
          hasScrollBody: false,
          child: _ListMessage(
            key: const Key('replace-error'),
            icon: Icons.cloud_off_outlined,
            message: l10n.rx1LoadError,
            actionLabel: l10n.actionRetry,
            onAction: () => ref.invalidate(replaceCatalogProvider(locale)),
          ),
        ),
      ],
      data: (rows) => _rows(context, rows, query: _search.text),
    );

    return Material(
      color: surfaces.card,
      child: Stack(
        children: <Widget>[
          CustomScrollView(
            key: const Key('replace-sheet'),
            slivers: <Widget>[
              SliverToBoxAdapter(child: header),
              SliverToBoxAdapter(child: controls),
              if (chips.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
                    child: Wrap(spacing: 8, runSpacing: 8, children: chips),
                  ),
                ),
              SliverToBoxAdapter(child: search),
              ...list,
            ],
          ),
          close,
        ],
      ),
    );
  }

  List<Widget> _rows(
    BuildContext context,
    List<ExerciseReleaseSummary> catalog, {
    required String query,
  }) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final searching = query.trim().isNotEmpty;
    final history = ref.watch(replaceHistoryControllerProvider);
    final recommended = searching
        ? const <RecommendedReplacement>[]
        : recommendReplacements(
            widget.current,
            catalog,
            pastCounts: pastReplaceCounts(history, widget.planned.exerciseId),
          );
    // RX2 (C39): the user's earlier choices for this slot that are not
    // already recommended, most used first.
    final past = searching
        ? const <ExerciseReleaseSummary>[]
        : pastReplacementChoices(
            widget.planned,
            widget.current,
            catalog,
            history,
            exclude: <String>{
              for (final pick in recommended) pick.exercise.exerciseId,
            },
          );
    final counts = pastReplaceCounts(history, widget.planned.exerciseId);
    final all = replacementCandidates(
      widget.current,
      catalog,
      filter: _filter,
      search: query,
    );
    final planned = _replaced && !searching;
    if (recommended.isEmpty && past.isEmpty && all.isEmpty && !planned) {
      return <Widget>[
        SliverFillRemaining(
          hasScrollBody: false,
          child: _ListMessage(
            key: const Key('replace-empty'),
            icon: Icons.search_off,
            message: l10n.rx1NoResults,
          ),
        ),
      ];
    }
    Widget row(ExerciseReleaseSummary exercise, String section, String? tag) =>
        _ReplaceRow(
          key: Key('replace-$section-${exercise.id}'),
          exercise: exercise,
          label: tag,
          onTap: () {
            unawaited(
              ref
                  .read(replaceHistoryControllerProvider.notifier)
                  .record(
                    plannedExerciseId: widget.planned.exerciseId,
                    chosen: exercise.exerciseId,
                  ),
            );
            Navigator.of(context).pop(exercise);
          },
        );
    return <Widget>[
      if (planned || recommended.isNotEmpty) ...<Widget>[
        SliverToBoxAdapter(child: _SectionTitle(l10n.rx1Recommended)),
        if (planned)
          SliverToBoxAdapter(
            child: row(widget.planned, 'planned', l10n.rx1LabelPlanned),
          ),
        SliverList.list(
          children: <Widget>[
            for (final pick in recommended)
              row(pick.exercise, 'recommended', switch (pick.kind) {
                ReplaceRecommendation.similar => l10n.rx1LabelSimilar,
                ReplaceRecommendation.easier => l10n.pf1ReplaceLabelEasier,
                ReplaceRecommendation.harder => l10n.rx1LabelHarder,
              }),
          ],
        ),
      ],
      if (past.isNotEmpty) ...<Widget>[
        SliverToBoxAdapter(
          child: KeyedSubtree(
            key: const Key('replace-past-title'),
            child: _SectionTitle(l10n.pf1ReplacePast),
          ),
        ),
        SliverList.list(
          children: <Widget>[
            for (final exercise in past)
              row(
                exercise,
                'past',
                l10n.pf1ReplacePastCount(counts[exercise.exerciseId] ?? 1),
              ),
          ],
        ),
      ],
      if (all.isNotEmpty) ...<Widget>[
        SliverToBoxAdapter(child: _SectionTitle(l10n.rx1All)),
        SliverList.builder(
          itemCount: all.length,
          itemBuilder: (context, index) => row(all[index], 'all', null),
        ),
      ] else
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
              l10n.rx1NoResults,
              key: const Key('replace-all-empty'),
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: surfaces.mutedText),
            ),
          ),
        ),
      SliverToBoxAdapter(
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Text(
              l10n.rx1ReplaceNote,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: surfaces.mutedText),
            ),
          ),
        ),
      ),
    ];
  }
}

/// The localized name of a focus area (`p028`).
String replaceAreaLabel(AppL10n l10n, ReplaceArea area) => switch (area) {
  ReplaceArea.abs => l10n.rx1AreaAbs,
  ReplaceArea.chest => l10n.rx1AreaChest,
  ReplaceArea.back => l10n.rx1AreaBack,
  ReplaceArea.arm => l10n.rx1AreaArm,
  ReplaceArea.legs => l10n.rx1AreaLegs,
  ReplaceArea.glutes => l10n.rx1AreaGlutes,
  ReplaceArea.shoulders => l10n.rx1AreaShoulders,
  ReplaceArea.fullBody => l10n.rx1AreaFullBody,
};

/// `p028`'s difficulty words: easy, medium, hard for the three levels.
String replaceDifficultyLabel(AppL10n l10n, ExerciseDifficulty difficulty) =>
    switch (difficulty) {
      ExerciseDifficulty.beginner => l10n.rx1DifficultyEasy,
      ExerciseDifficulty.intermediate => l10n.rx1DifficultyMedium,
      ExerciseDifficulty.advanced ||
      ExerciseDifficulty.unknown => l10n.rx1DifficultyHard,
    };

/// "Recommended" / "All" (`p027`: 17, accent, 16 dp from the start).
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 0),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: context.azmSurfaces.accent,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// One choice (89 dp): the 75 dp media 16 dp from the start, 16 dp, the
/// name (17 bold, capitals) with the grey label under it, and the choice
/// circle in the 89 dp square at the end. One button to a screen reader.
class _ReplaceRow extends StatelessWidget {
  const _ReplaceRow({
    required this.exercise,
    required this.label,
    required this.onTap,
    super.key,
  });

  final ExerciseReleaseSummary exercise;
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final name = displayExerciseName(exercise.displayName);
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      checked: false,
      label: label == null ? name : '$name, $label',
      // PF1: excludeSemantics drops the InkWell's own tap (QA2-F01).
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: context.azmDp(89)),
          child: Row(
            children: <Widget>[
              const SizedBox(width: 16),
              SizedBox.square(
                dimension: context.azmDp(75),
                child: WorkoutExerciseMedia(
                  exercise: exercise,
                  padding: const EdgeInsets.all(AzmTokens.spaceXs),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(name, style: theme.textTheme.titleMedium),
                      if (label != null) ...<Widget>[
                        const SizedBox(height: 6),
                        AzmPill(label: label!),
                      ],
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: 72,
                child: Center(
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: surfaces.track,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An active filter (`p027`: a 32 dp grey stadium, the ⊗ after the name).
/// The name is inert and the trailing remove glyph has its own 48 dp target.
class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.onRemove, super.key});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final removeLabel = AppL10n.of(context).rx1FilterRemove(label);
    final surfaces = context.azmSurfaces;
    return Stack(
      alignment: Alignment.center,
      children: [
        const SizedBox(height: AzmTokens.minTapTarget),
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 16),
          child: Container(
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsetsDirectional.only(start: 14, end: 32),
            decoration: BoxDecoration(
              color: surfaces.surfaceMuted,
              borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(label, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
        ),
        PositionedDirectional(
          end: 0,
          child: Tooltip(
            message: removeLabel,
            excludeFromSemantics: true,
            child: SizedBox.square(
              dimension: AzmTokens.minTapTarget,
              child: IconButton(
                style: IconButton.styleFrom(
                  alignment: AlignmentDirectional.centerStart,
                  padding: const EdgeInsetsDirectional.only(start: 6),
                ),
                icon: Icon(
                  Icons.cancel,
                  size: 18,
                  color: surfaces.mutedText,
                  semanticLabel: removeLabel,
                ),
                onPressed: onRemove,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The loading list's error and empty states.
class _ListMessage extends StatelessWidget {
  const _ListMessage({
    required this.icon,
    required this.message,
    super.key,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    return Padding(
      padding: const EdgeInsets.all(AzmTokens.spaceLg),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: 40, color: surfaces.mutedText),
          const SizedBox(height: AzmTokens.spaceSm),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(color: surfaces.mutedText),
          ),
          if (actionLabel != null) ...<Widget>[
            const SizedBox(height: AzmTokens.spaceMd),
            AzmSecondaryButton(
              label: actionLabel!,
              onPressed: onAction,
              expand: false,
            ),
          ],
        ],
      ),
    );
  }
}

/// `p028`: "Filter" with the bin at the start of the title row and the
/// matching count (accent) at the end, the active chips, then "Focus area"
/// (two columns of 65 dp tiles, the chosen one outlined in the accent on
/// its tint), "Difficulty" (easy, medium, hard) and "Equipment" (1.8.0's
/// "Type" has no catalog field, RX1-D03), and Cancel / Save at the bottom.
/// A tile or chip toggles; nothing applies before Save.
class ReplaceFilterSheet extends ConsumerStatefulWidget {
  const ReplaceFilterSheet({
    required this.current,
    required this.catalog,
    required this.initial,
    super.key,
  });

  final ExerciseReleaseSummary current;
  final List<ExerciseReleaseSummary> catalog;
  final ReplaceFilter initial;

  @override
  ConsumerState<ReplaceFilterSheet> createState() => _ReplaceFilterSheetState();
}

class _ReplaceFilterSheetState extends ConsumerState<ReplaceFilterSheet> {
  late ReplaceFilter _draft = widget.initial;

  /// The equipment codes the catalog uses, in first-seen order; a code with
  /// no loaded label is left out rather than printed raw (DEF-12).
  List<String> _equipmentCodes(Map<String, String> labels) {
    final codes = <String>[];
    for (final exercise in widget.catalog) {
      for (final item in exercise.equipment) {
        final code = item.equipment.code;
        if (!codes.contains(code) && labels.containsKey(code)) codes.add(code);
      }
    }
    return codes;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final locale = ref.watch(activeContentLocaleProvider);
    final labels = ref.watch(catalogReferenceLabelsProvider(locale)).equipment;
    final count = replacementCandidates(
      widget.current,
      widget.catalog,
      filter: _draft,
    ).length;
    final groupStyle = theme.textTheme.titleMedium;
    double textWidth(String text, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    Widget choice<T>({
      required String key,
      required String label,
      required T value,
      required T? selected,
      required void Function(T? value) onChanged,
    }) {
      final isSelected = value == selected;
      return ChoiceChip(
        key: Key('replace-filter-$key'),
        label: Text(label),
        selected: isSelected,
        showCheckmark: false,
        shape: StadiumBorder(
          side: BorderSide(
            color: isSelected ? surfaces.accent : Colors.transparent,
            width: 1.5,
          ),
        ),
        backgroundColor: surfaces.surfaceMuted,
        selectedColor: Color.lerp(surfaces.card, surfaces.accent, 0.12),
        labelStyle: theme.textTheme.bodyLarge,
        onSelected: (_) => onChanged(isSelected ? null : value),
      );
    }

    final areaTiles = <Widget>[
      for (final area in ReplaceArea.values)
        _AreaTile(
          key: Key('replace-filter-area-${area.name}'),
          label: replaceAreaLabel(l10n, area),
          selected: _draft.area == area,
          onTap: () => setState(
            () => _draft = _draft.copyWith(
              area: _draft.area == area ? null : area,
            ),
          ),
        ),
    ];

    return Material(
      color: surfaces.card,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 0),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final title = Semantics(
                    header: true,
                    child: Text(
                      l10n.rx1FilterTitle,
                      style: theme.textTheme.titleLarge,
                    ),
                  );
                  final reset = IconButton(
                    key: const Key('replace-filter-reset'),
                    tooltip: l10n.rx1FilterClearAll,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _draft.isActive
                        ? () => setState(() => _draft = const ReplaceFilter())
                        : null,
                  );
                  final countText = l10n.rx1FilterCount(count);
                  final counter = Text(
                    countText,
                    key: const Key('replace-filter-count'),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: surfaces.accent,
                    ),
                  );
                  final half = (constraints.maxWidth - 56) / 2;
                  final split =
                      textWidth(countText, theme.textTheme.bodyLarge) > half ||
                      textWidth(
                            l10n.rx1FilterTitle,
                            theme.textTheme.titleLarge,
                          ) >
                          half;
                  if (!split) {
                    return Row(
                      children: [
                        Expanded(child: title),
                        reset,
                        const SizedBox(width: 8),
                        Flexible(child: counter),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: title),
                          reset,
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Keep every word whole. Extremely wide labels remain
                      // readable by horizontal scrolling rather than shrinking.
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minWidth: constraints.maxWidth,
                          ),
                          child: Text(
                            countText,
                            key: const Key('replace-filter-count'),
                            textAlign: TextAlign.end,
                            softWrap: false,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: surfaces.accent,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            if (_draft.isActive)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 0),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.28,
                  ),
                  child: SingleChildScrollView(
                    child: Wrap(
                      key: const Key('replace-filter-active'),
                      spacing: 8,
                      children: <Widget>[
                        if (_draft.area case final area?)
                          _DraftFilterChip(
                            key: const Key('replace-filter-active-area'),
                            id: 'area',
                            label: replaceAreaLabel(l10n, area),
                            onRemove: () => setState(
                              () => _draft = _draft.copyWith(area: null),
                            ),
                          ),
                        if (_draft.difficulty case final difficulty?)
                          _DraftFilterChip(
                            key: const Key('replace-filter-active-difficulty'),
                            id: 'difficulty',
                            label: replaceDifficultyLabel(l10n, difficulty),
                            onRemove: () => setState(
                              () => _draft = _draft.copyWith(difficulty: null),
                            ),
                          ),
                        if (_draft.equipment case final kit?)
                          _DraftFilterChip(
                            key: const Key('replace-filter-active-equipment'),
                            id: 'equipment',
                            label: kit == noEquipmentFilter
                                ? l10n.rx1EquipmentNone
                                : labels[kit] ??
                                      CatalogReferenceLabels.placeholder,
                            onRemove: () => setState(
                              () => _draft = _draft.copyWith(equipment: null),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            Flexible(
              child: ListView(
                key: const Key('replace-filter-sheet'),
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                children: <Widget>[
                  Text(l10n.rx1FilterArea, style: groupStyle),
                  const SizedBox(height: AzmTokens.spaceSm),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final width = (constraints.maxWidth - 8) / 2;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          for (final tile in areaTiles)
                            SizedBox(width: width, child: tile),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AzmTokens.spaceLg),
                  Text(l10n.rx1FilterDifficulty, style: groupStyle),
                  const SizedBox(height: AzmTokens.spaceSm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final level in const <ExerciseDifficulty>[
                        ExerciseDifficulty.beginner,
                        ExerciseDifficulty.intermediate,
                        ExerciseDifficulty.advanced,
                      ])
                        choice<ExerciseDifficulty>(
                          key: 'difficulty-${level.name}',
                          label: replaceDifficultyLabel(l10n, level),
                          value: level,
                          selected: _draft.difficulty,
                          onChanged: (value) => setState(
                            () => _draft = _draft.copyWith(difficulty: value),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: AzmTokens.spaceLg),
                  Text(l10n.rx1FilterEquipment, style: groupStyle),
                  const SizedBox(height: AzmTokens.spaceSm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      choice<String>(
                        key: 'equipment-$noEquipmentFilter',
                        label: l10n.rx1EquipmentNone,
                        value: noEquipmentFilter,
                        selected: _draft.equipment,
                        onChanged: (value) => setState(
                          () => _draft = _draft.copyWith(equipment: value),
                        ),
                      ),
                      for (final code in _equipmentCodes(labels))
                        choice<String>(
                          key: 'equipment-$code',
                          label: labels[code]!,
                          value: code,
                          selected: _draft.equipment,
                          onChanged: (value) => setState(
                            () => _draft = _draft.copyWith(equipment: value),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final cancel = AzmSecondaryButton(
                    key: const Key('replace-filter-cancel'),
                    label: l10n.rx1FilterCancel,
                    onPressed: () => Navigator.of(context).pop(),
                  );
                  final save = AzmPrimaryButton(
                    solid: true,
                    key: const Key('replace-filter-save'),
                    label: l10n.rx1FilterSave,
                    onPressed: () => Navigator.of(context).pop(_draft),
                  );
                  final cancelWidth = textWidth(
                    l10n.rx1FilterCancel,
                    theme.textTheme.pillLabel?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  );
                  final saveWidth = textWidth(
                    l10n.rx1FilterSave,
                    theme.textTheme.pillLabel,
                  );
                  // Each pill has 24dp horizontal padding on either side.
                  final needed =
                      (cancelWidth > saveWidth ? cancelWidth : saveWidth) + 48;
                  if ((constraints.maxWidth - AzmTokens.spaceSm) / 2 >=
                      needed) {
                    return Row(
                      children: [
                        Expanded(child: cancel),
                        const SizedBox(width: AzmTokens.spaceSm),
                        Expanded(child: save),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      cancel,
                      const SizedBox(height: AzmTokens.spaceSm),
                      save,
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// p028 alone: the text is inert; only the adjacent 48dp X removes a draft.
/// The applied and draft chips each expose a separate removal action.
class _DraftFilterChip extends StatelessWidget {
  const _DraftFilterChip({
    required this.id,
    required this.label,
    required this.onRemove,
    super.key,
  });

  final String id;
  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              top: 8,
              bottom: 8,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: surfaces.surfaceMuted,
                  borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 0, 8),
                    child: ExcludeSemantics(
                      child: Text(
                        label,
                        key: Key('replace-filter-active-$id-label'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ),
                ),
                SizedBox.square(
                  dimension: 48,
                  child: Semantics(
                    key: Key('replace-filter-active-$id-remove'),
                    label: AppL10n.of(context).rx1FilterRemove(label),
                    button: true,
                    onTap: onRemove,
                    excludeSemantics: true,
                    child: IconButton(
                      tooltip: AppL10n.of(context).rx1FilterRemove(label),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      icon: Icon(
                        Icons.cancel,
                        size: 18,
                        color: surfaces.mutedText,
                      ),
                      onPressed: onRemove,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A focus-area tile (`p028`: 65 dp, radius 12, grey; chosen: the accent
/// edge on its tint). AZM has no body figure to draw beside the name.
class _AreaTile extends StatelessWidget {
  const _AreaTile({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    final radius = BorderRadius.circular(AzmTokens.radiusInner);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected
            ? Color.lerp(surfaces.card, surfaces.accent, 0.08)
            : surfaces.surfaceMuted,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? surfaces.accent : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 65),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
