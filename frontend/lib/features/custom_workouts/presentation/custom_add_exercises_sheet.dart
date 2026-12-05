import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_scale.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/custom_workout.dart';
import '../../../core/models/workout.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../catalog/application/exercise_catalog_controller.dart';
import '../../workout/presentation/exercise_info_sheet.dart';
import '../../workout/presentation/replace_exercise_sheet.dart'
    show replaceDifficultyLabel;
import '../../workout/presentation/workout_labels.dart';
import '../../workout/presentation/workout_media.dart';
import '../application/custom_workouts_controller.dart';
import '../domain/custom_library_filter.dart';

// ---------------------------------------------------------------------------
// CW1b: «أضف تمرينات» (1.8.0 `p077`, `p079`) and its filter sheet (`p078`),
// measured from `ui/p077-custom-create.xml` and `ui/p079-custom-added-one.xml`
// (dp = px × 160 / 476): the 24 bold title 16 dp from the start with the 51 dp
// close disc at the other end, the filter pill (40 dp), the 47 dp pill search
// field, «مستحسن» and «الكل» (17, accent), 91 dp rows (the 75 dp figure, the
// name in capitals, the grey default target, the 22 dp selection circle) and
// the 55 dp gradient pill at the bottom.
// ---------------------------------------------------------------------------

/// The localized name of an area tile (`p078`), shared with RX1's words.
String customAreaLabel(AppL10n l10n, CustomArea area) => switch (area) {
  CustomArea.abs => l10n.rx1AreaAbs,
  CustomArea.chest => l10n.rx1AreaChest,
  CustomArea.back => l10n.rx1AreaBack,
  CustomArea.arm => l10n.rx1AreaArm,
  CustomArea.legs => l10n.rx1AreaLegs,
  CustomArea.glutes => l10n.rx1AreaGlutes,
  CustomArea.shoulder => l10n.rx1AreaShoulders,
};

String customKindLabel(AppL10n l10n, CustomLibraryKind kind) => switch (kind) {
  CustomLibraryKind.warmup => l10n.cw1bTypeWarmup,
  CustomLibraryKind.stretch => l10n.cw1bTypeStretch,
  CustomLibraryKind.training ||
  CustomLibraryKind.unknown => l10n.cw1bTypeTraining,
};

/// `x10` / `00:20` as the reference's rows write them (Latin digits).
String customTargetLabel(TargetKind kind, int value) =>
    kind == TargetKind.duration ? formatTimer(value) : '×$value';

/// Opens the sheet and returns the chosen exercise ids in selection order,
/// or an empty list when it was closed without adding.
Future<List<String>> showCustomAddExercisesSheet(BuildContext context) async {
  final chosen = await showModalBottomSheet<List<String>>(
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
    builder: (_) => const CustomAddExercisesSheet(),
  );
  return chosen ?? const <String>[];
}

class CustomAddExercisesSheet extends ConsumerStatefulWidget {
  const CustomAddExercisesSheet({super.key});

  @override
  ConsumerState<CustomAddExercisesSheet> createState() =>
      _CustomAddExercisesSheetState();
}

class _CustomAddExercisesSheetState
    extends ConsumerState<CustomAddExercisesSheet> {
  CustomLibraryFilter _filter = const CustomLibraryFilter();
  final TextEditingController _search = TextEditingController();
  final List<String> _selected = <String>[];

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

  void _toggle(String exerciseId) => setState(() {
    if (!_selected.remove(exerciseId)) _selected.add(exerciseId);
  });

  Future<void> _openFilter(List<CustomLibraryEntry> library) async {
    final chosen = await showModalBottomSheet<CustomLibraryFilter>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AzmTokens.radiusCardLarge),
        ),
      ),
      builder: (_) => CustomFilterSheet(library: library, initial: _filter),
    );
    if (chosen != null && mounted) setState(() => _filter = chosen);
  }

  void _openInfo(CustomLibraryEntry entry) {
    showExerciseInfoSheet(
      context,
      entries: <ExerciseInfoEntry>[
        ExerciseInfoEntry(
          exercise: entry.release,
          item: ItemSnapshot(
            sortOrder: 1,
            targetKind: entry.defaultTargetKind,
            targetMin: entry.defaultTarget,
            sets: 1,
            restSeconds: 0,
            perSide: entry.isPerSide,
          ),
        ),
      ],
      index: 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final locale = ref.watch(activeContentLocaleProvider);
    final library = ref.watch(customLibraryProvider(locale));
    final view = library.valueOrNull;
    final entries = view?.entries;
    final usable = view != null && !view.offline;
    final matches = entries == null
        ? null
        : filterCustomLibrary(entries, filter: _filter, query: _search.text);

    final header = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 24, 8, 0),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                l10n.cw1bAddExercises,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          IconButton(
            key: const Key('custom-add-close'),
            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            // DR5 (`p077`): a 32 dp disc drawn in the 48 dp target.
            style: IconButton.styleFrom(
              backgroundColor: surfaces.surfaceMuted,
              fixedSize: const Size.square(32),
              minimumSize: const Size.square(32),
              padding: EdgeInsets.zero,
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            icon: Icon(Icons.close, size: 20, color: surfaces.mutedText),
            onPressed: () => Navigator.of(context).pop(const <String>[]),
          ),
        ],
      ),
    );

    final filterPill = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 0),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: FilledButton.icon(
          key: const Key('custom-add-filter'),
          onPressed: usable ? () => _openFilter(entries!) : null,
          style: FilledButton.styleFrom(
            backgroundColor: surfaces.surfaceMuted,
            foregroundColor: theme.colorScheme.onSurface,
            // DR5 (`p077`): 120 × 40 dp drawn, in a 48 dp target.
            minimumSize: const Size(120, 40),
            fixedSize:
                _filter.isActive &&
                    MediaQuery.textScalerOf(context).scale(1) > 1
                ? null
                : const Size.fromHeight(40),
            tapTargetSize: MaterialTapTargetSize.padded,
            shape: const StadiumBorder(),
            textStyle: theme.textTheme.bodyLarge,
          ),
          icon: const Icon(Icons.filter_alt_outlined, size: 21),
          label: Text(
            _filter.isActive
                ? l10n.cw1bFilteredCount(matches?.length ?? 0)
                : l10n.cw1bAllAreas(entries?.length ?? 0),
          ),
        ),
      ),
    );

    final equipmentLabels = ref
        .watch(catalogReferenceLabelsProvider(locale))
        .equipment;
    Widget criterion(
      String key,
      String label,
      CustomLibraryFilter Function(CustomLibraryFilter) remove,
    ) {
      // Resolve against live state: several activations may share one build.
      final VoidCallback? onRemove = usable
          ? () => setState(() => _filter = remove(_filter))
          : null;
      return Semantics(
        button: true,
        label: l10n.rx1FilterRemove(label),
        excludeSemantics: true,
        onTap: onRemove,
        child: TextButton(
          key: Key('custom-applied-$key'),
          onPressed: onRemove,
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(vertical: 8),
            tapTargetSize: MaterialTapTargetSize.padded,
            foregroundColor: theme.colorScheme.onSurface,
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: surfaces.surfaceMuted,
              borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Flexible(child: Text(label, style: theme.textTheme.bodyMedium)),
                const SizedBox(width: 6),
                Icon(Icons.cancel, size: 18, color: surfaces.mutedText),
              ],
            ),
          ),
        ),
      );
    }

    final criteria = <Widget>[
      for (final area in _filter.areas)
        criterion(
          'area-${area.name}',
          customAreaLabel(l10n, area),
          (current) =>
              current.copyWith(areas: current.areas.difference({area})),
        ),
      for (final level in _filter.difficulties)
        criterion(
          'difficulty-${level.name}',
          replaceDifficultyLabel(l10n, level),
          (current) => current.copyWith(
            difficulties: current.difficulties.difference({level}),
          ),
        ),
      for (final kind in _filter.kinds)
        criterion(
          'type-${kind.name}',
          customKindLabel(l10n, kind),
          (current) =>
              current.copyWith(kinds: current.kinds.difference({kind})),
        ),
      for (final code in _filter.equipment)
        criterion(
          'equipment-${code.isEmpty ? 'none' : code}',
          code == customNoEquipment
              ? l10n.rx1EquipmentNone
              : equipmentLabels[code] ?? code,
          (current) =>
              current.copyWith(equipment: current.equipment.difference({code})),
        ),
    ];

    final search = Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: TextField(
        key: const Key('custom-add-search'),
        controller: _search,
        enabled: usable,
        textInputAction: TextInputAction.search,
        style: theme.textTheme.bodyLarge,
        decoration: InputDecoration(
          hintText: l10n.cw1bSearchHint,
          hintStyle: theme.textTheme.bodyLarge?.copyWith(
            color: surfaces.mutedText,
          ),
          filled: true,
          fillColor: surfaces.surfaceMuted,
          isDense: true,
          // DR5 (`p077`): about 47 dp tall.
          contentPadding: const EdgeInsets.symmetric(vertical: 11),
          prefixIcon: Icon(Icons.search, color: surfaces.mutedText),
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

    final List<Widget> list = library.when(
      loading: () => const <Widget>[
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: CircularProgressIndicator(key: Key('custom-add-loading')),
          ),
        ),
      ],
      error: (error, _) {
        final offline =
            error is AzmFailure && error.kind == AzmErrorKind.network;
        return <Widget>[
          SliverFillRemaining(
            hasScrollBody: false,
            child: _SheetMessage(
              key: Key(offline ? 'custom-add-offline' : 'custom-add-error'),
              icon: offline ? Icons.wifi_off : Icons.cloud_off_outlined,
              message: offline ? l10n.cw1bOfflineBanner : l10n.cw1bLibraryError,
              actionLabel: l10n.actionRetry,
              onAction: () => ref.invalidate(customLibraryProvider(locale)),
            ),
          ),
        ];
      },
      data: (view) => view.offline
          ? <Widget>[
              SliverFillRemaining(
                hasScrollBody: false,
                child: _SheetMessage(
                  key: const Key('custom-add-offline'),
                  icon: Icons.wifi_off,
                  message: l10n.cw1bOfflineBanner,
                  actionLabel: l10n.actionRetry,
                  onAction: () => ref.invalidate(customLibraryProvider(locale)),
                ),
              ),
            ]
          : _rows(context, matches!),
    );

    final count = _selected.length;
    final bottom = SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        // DR1-F02: a sheet confirm is solid blue.
        child: AzmPrimaryButton(
          solid: true,
          key: const Key('custom-add-submit'),
          label: count == 0 ? l10n.cw1bClose : l10n.cw1bAddCount(count),
          onPressed: () =>
              Navigator.of(context).pop(List<String>.unmodifiable(_selected)),
        ),
      ),
    );

    return Material(
      color: surfaces.card,
      child: Column(
        children: <Widget>[
          Expanded(
            child: CustomScrollView(
              key: const Key('custom-add-sheet'),
              slivers: <Widget>[
                SliverToBoxAdapter(child: header),
                SliverToBoxAdapter(child: filterPill),
                if (criteria.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Wrap(spacing: 8, children: criteria),
                    ),
                  ),
                SliverToBoxAdapter(child: search),
                ...list,
              ],
            ),
          ),
          bottom,
        ],
      ),
    );
  }

  List<Widget> _rows(BuildContext context, List<CustomLibraryEntry> matches) {
    final l10n = AppL10n.of(context);
    if (matches.isEmpty) {
      return <Widget>[
        SliverFillRemaining(
          hasScrollBody: false,
          child: _SheetMessage(
            key: const Key('custom-add-empty'),
            icon: Icons.search_off,
            message: l10n.cw1bNoResults,
            actionLabel: l10n.cw1bClearFilters,
            onAction: () {
              _search.clear();
              setState(() => _filter = const CustomLibraryFilter());
            },
          ),
        ),
      ];
    }
    final recommended = recommendedCustomEntries(matches);
    final all = allCustomEntriesByName(matches);
    Widget row(CustomLibraryEntry entry, String section) => _AddRow(
      key: Key('custom-add-$section-${entry.exerciseId}'),
      toggleKey: Key('custom-add-toggle-$section-${entry.exerciseId}'),
      entry: entry,
      selected: _selected.contains(entry.exerciseId),
      onToggle: () => _toggle(entry.exerciseId),
      onInfo: () => _openInfo(entry),
    );
    return <Widget>[
      if (recommended.isNotEmpty) ...<Widget>[
        SliverToBoxAdapter(child: _SectionTitle(l10n.cw1bRecommended)),
        SliverList.list(
          children: <Widget>[
            for (final entry in recommended) row(entry, 'recommended'),
          ],
        ),
      ],
      SliverToBoxAdapter(child: _SectionTitle(l10n.cw1bAll)),
      SliverList.builder(
        itemCount: all.length,
        itemBuilder: (context, index) => row(all[index], 'all'),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: AzmTokens.spaceMd)),
    ];
  }
}

/// «مستحسن» / «الكل» (`p077`: 17, accent, 16 dp from the start).
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 20, 16, 4),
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

/// One library row (91 dp): the 75 dp figure 16 dp from the start, the name
/// (17 bold, capitals) over the default target, and the selection circle in
/// a 72 dp square at the end (accent with a check once chosen, `p079`). The
/// body opens the exercise sheet; the circle selects.
class _AddRow extends StatelessWidget {
  const _AddRow({
    required this.toggleKey,
    required this.entry,
    required this.selected,
    required this.onToggle,
    required this.onInfo,
    super.key,
  });

  /// The selection circle's key (`custom-add-toggle-<section>-<id>`): a
  /// ranked exercise is listed in both sections.
  final Key toggleKey;
  final CustomLibraryEntry entry;
  final bool selected;
  final VoidCallback onToggle;
  final VoidCallback onInfo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final name = displayExerciseName(entry.release.displayName);
    final target = customTargetLabel(
      entry.defaultTargetKind,
      entry.defaultTarget,
    );
    // CL1a: content v2 folds a left/right pair into one `per_side` entry, so
    // the row says the target is done on each side.
    final perSide = entry.isPerSide ? l10n.cl1aPerSide : null;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: surfaces.mutedText,
    );
    return ConstrainedBox(
      // DR5: the reference's dp at 425, shrunk on a narrower phone.
      constraints: BoxConstraints(minHeight: context.azmDp(91)),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              button: true,
              label: l10n.cw1bExerciseInfo(name),
              excludeSemantics: true,
              child: InkWell(
                onTap: onInfo,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: <Widget>[
                      const SizedBox(width: 16),
                      SizedBox.square(
                        dimension: context.azmDp(75),
                        child: WorkoutExerciseMedia(
                          exercise: entry.release,
                          padding: const EdgeInsets.all(AzmTokens.spaceXs),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(name, style: theme.textTheme.titleMedium),
                            const SizedBox(height: 4),
                            // A Wrap, so at large text the hint moves
                            // under the target as one piece.
                            Wrap(
                              spacing: 4,
                              children: <Widget>[
                                Text(
                                  target,
                                  textDirection: TextDirection.ltr,
                                  style: muted,
                                ),
                                if (perSide != null)
                                  Text(
                                    '· $perSide',
                                    key: Key(
                                      'custom-add-per-side-${entry.exerciseId}',
                                    ),
                                    style: muted,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Semantics(
            label: perSide == null
                ? '$name, $target'
                : '$name, $target, $perSide',
            checked: selected,
            button: true,
            excludeSemantics: true,
            onTap: onToggle,
            child: InkResponse(
              key: toggleKey,
              onTap: onToggle,
              radius: 28,
              child: SizedBox(
                width: 72,
                height: 72,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? surfaces.accent : surfaces.track,
                    ),
                    child: selected
                        ? const Icon(
                            Icons.check,
                            size: 16,
                            color: AzmTokens.surface,
                          )
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetMessage extends StatelessWidget {
  const _SheetMessage({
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

/// `p078`: «جميع التمرينات» with the live count and the bin, then the area
/// tiles (only areas with entries), difficulty, type (only types with
/// entries) and equipment ("No equipment" and each code the library uses),
/// and «إلغاء» / «حفظ». Choices toggle; nothing applies before Save.
class CustomFilterSheet extends ConsumerStatefulWidget {
  const CustomFilterSheet({
    required this.library,
    required this.initial,
    super.key,
  });

  final List<CustomLibraryEntry> library;
  final CustomLibraryFilter initial;

  @override
  ConsumerState<CustomFilterSheet> createState() => _CustomFilterSheetState();
}

class _CustomFilterSheetState extends ConsumerState<CustomFilterSheet> {
  late CustomLibraryFilter _draft = widget.initial;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final locale = ref.watch(activeContentLocaleProvider);
    final labels = ref.watch(catalogReferenceLabelsProvider(locale)).equipment;
    final count = filterCustomLibrary(widget.library, filter: _draft).length;
    final groupStyle = theme.textTheme.titleMedium;

    Widget chip({
      required String key,
      required String label,
      required bool selected,
      required VoidCallback onTap,
    }) => FilterChip(
      key: Key('custom-filter-$key'),
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? surfaces.accent : Colors.transparent,
          width: 1.5,
        ),
      ),
      backgroundColor: surfaces.surfaceMuted,
      selectedColor: Color.lerp(surfaces.card, surfaces.accent, 0.12),
      labelStyle: theme.textTheme.bodyLarge,
      onSelected: (_) => onTap(),
    );

    final equipmentCodes = <String>[
      for (final code in customEquipmentIn(widget.library))
        if (labels.containsKey(code)) code,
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
              child: Row(
                children: <Widget>[
                  Flexible(
                    child: Semantics(
                      header: true,
                      child: Text(
                        l10n.cw1bFilterTitle,
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('custom-filter-reset'),
                    tooltip: l10n.cw1bClearFilters,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _draft.isActive
                        ? () => setState(
                            () => _draft = const CustomLibraryFilter(),
                          )
                        : null,
                  ),
                  const SizedBox(width: AzmTokens.spaceSm),
                  Expanded(
                    child: Text(
                      l10n.cw1bExerciseCount(count),
                      key: const Key('custom-filter-count'),
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: surfaces.accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                key: const Key('custom-filter-sheet'),
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                children: <Widget>[
                  Text(l10n.cw1bFilterArea, style: groupStyle),
                  const SizedBox(height: AzmTokens.spaceSm),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final width = (constraints.maxWidth - 8) / 2;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          for (final area in customAreasIn(widget.library))
                            SizedBox(
                              width: width,
                              child: _AreaTile(
                                key: Key('custom-filter-area-${area.name}'),
                                label: customAreaLabel(l10n, area),
                                selected: _draft.areas.contains(area),
                                onTap: () => setState(
                                  () => _draft = _draft.copyWith(
                                    areas: toggled(_draft.areas, area),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: AzmTokens.spaceLg),
                  Text(l10n.cw1bFilterDifficulty, style: groupStyle),
                  const SizedBox(height: AzmTokens.spaceSm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      for (final level in ExerciseDifficulty.filterable)
                        chip(
                          key: 'difficulty-${level.name}',
                          label: replaceDifficultyLabel(l10n, level),
                          selected: _draft.difficulties.contains(level),
                          onTap: () => setState(
                            () => _draft = _draft.copyWith(
                              difficulties: toggled(_draft.difficulties, level),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (customKindsIn(widget.library) case final kinds
                      when kinds.isNotEmpty) ...<Widget>[
                    const SizedBox(height: AzmTokens.spaceLg),
                    Text(l10n.cw1bFilterType, style: groupStyle),
                    const SizedBox(height: AzmTokens.spaceSm),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        for (final kind in kinds)
                          chip(
                            key: 'type-${kind.name}',
                            label: customKindLabel(l10n, kind),
                            selected: _draft.kinds.contains(kind),
                            onTap: () => setState(
                              () => _draft = _draft.copyWith(
                                kinds: toggled(_draft.kinds, kind),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AzmTokens.spaceLg),
                  Text(l10n.cw1bFilterEquipment, style: groupStyle),
                  const SizedBox(height: AzmTokens.spaceSm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      chip(
                        key: 'equipment-none',
                        label: l10n.rx1EquipmentNone,
                        selected: _draft.equipment.contains(customNoEquipment),
                        onTap: () => setState(
                          () => _draft = _draft.copyWith(
                            equipment: toggled(
                              _draft.equipment,
                              customNoEquipment,
                            ),
                          ),
                        ),
                      ),
                      for (final code in equipmentCodes)
                        chip(
                          key: 'equipment-$code',
                          label: labels[code]!,
                          selected: _draft.equipment.contains(code),
                          onTap: () => setState(
                            () => _draft = _draft.copyWith(
                              equipment: toggled(_draft.equipment, code),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: AzmSecondaryButton(
                      key: const Key('custom-filter-cancel'),
                      label: l10n.cw1bCancel,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: AzmTokens.spaceSm),
                  Expanded(
                    child: AzmPrimaryButton(
                      solid: true,
                      key: const Key('custom-filter-save'),
                      label: l10n.cw1bSave,
                      onPressed: () => Navigator.of(context).pop(_draft),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An area tile (`p078`: 65 dp, radius 12, grey; chosen: the accent edge on
/// its tint). AZM has no body figure to draw beside the name.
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
