import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/reference_option.dart';
import '../../../core/ui/azm_buttons.dart';
import '../application/exercise_catalog_controller.dart';
import '../domain/placeholder_media.dart';
import 'exercise_workouts.dart';

export 'discover_screen.dart' show ExerciseCatalogScreen;

/// UI-05: the published exercise catalog, opened from Discover's "Exercise
/// library" entry since RP4 (the Discover tab itself is
/// [ExerciseCatalogScreen] in `discover_screen.dart`) — restyled from DSC-01 (`16:2`),
/// DSC-02 (`16:61`), DSC-03 (`16:107`) and the muscle filter DSC-05
/// (`16:147`): the search field, the body-area shortcut row and the result
/// rows. `_FilterControls` keeps its `ExpansionTile`/`FilterChip` widget
/// types unchanged — `exercise_screens_test.dart` taps `catalog-filters` and
/// finds options `find.widgetWithText(FilterChip, ...)` directly, so
/// restyling those into a bespoke pill row would silently break that test's
/// finders without changing anything the test is actually checking.
class ExerciseLibraryScreen extends ConsumerWidget {
  const ExerciseLibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final catalog = ref.watch(exerciseCatalogControllerProvider);
    final controller = ref.read(exerciseCatalogControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.rp4LibraryTitle)),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            _CatalogSearchField(
              term: catalog.filter.search,
              onChanged: controller.setSearch,
            ),
            _FilterControls(
              state: catalog,
              onDifficultyChanged: controller.setDifficulty,
              onMuscleChanged: controller.setMuscle,
              onEquipmentChanged: controller.setEquipment,
              onClear: controller.clearFilters,
            ),
            Expanded(
              child: _CatalogContent(
                state: catalog,
                onRetry: controller.refresh,
                onLoadMore: controller.loadMore,
                onMuscleSelected: controller.setMuscle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Body-focus shortcuts (`16:17`..`16:33`): the top muscle-group reference
/// rows as tappable tiles that set the existing muscle filter
/// (`controller.setMuscle`) — no new state, no new provider, the same
/// mechanism `_FilterControls`'s muscle chips already use.
class _BodyAreaShortcuts extends ConsumerWidget {
  const _BodyAreaShortcuts({required this.selected, required this.onSelected});

  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(activeContentLocaleProvider);
    final muscles = ref
        .watch(catalogMuscleOptionsProvider(locale))
        .maybeWhen(
          data: (options) => options,
          orElse: () => const <MuscleGroupOption>[],
        );
    if (muscles.isEmpty) return const SizedBox.shrink();
    final shown = muscles.take(4).toList(growable: false);

    // `Wrap`, not a nested horizontal `ListView`: this row lives inside
    // `catalog-results`'s own `ListView` (see the call site's comment), and
    // a second `Scrollable` there breaks `scrollUntilVisible`'s
    // exactly-one-`Scrollable` lookup in `exercise_screens_test.dart`.
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AzmTokens.spaceMd,
        0,
        AzmTokens.spaceMd,
        AzmTokens.spaceSm,
      ),
      child: Wrap(
        spacing: AzmTokens.spaceSm,
        runSpacing: AzmTokens.spaceSm,
        children: shown
            .map((option) {
              final isSelected = option.code == selected;
              return InkWell(
                borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
                onTap: () => onSelected(isSelected ? null : option.code),
                // The visible pill is shorter than the 48x48 Android/WCAG
                // minimum tap target; centering it in a taller invisible box
                // grows the tappable/semantics area without changing the
                // painted pill (S20 accessibility pass).
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AzmTokens.minTapTarget,
                  ),
                  child: Center(
                    // `widthFactor: 1.0` shrink-wraps to the pill's own
                    // width; `Wrap` hands its children a finite (loose) max
                    // width, and `Center`'s default sizing fills that width
                    // when unspecified, which stretched each pill to a full
                    // row instead of leaving them side by side.
                    widthFactor: 1.0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AzmTokens.spaceSmMd,
                        vertical: AzmTokens.spaceSm,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AzmTokens.action
                            : context.azmSurfaces.card,
                        border: isSelected
                            ? null
                            : Border.all(color: context.azmSurfaces.cardBorder),
                        borderRadius: BorderRadius.circular(
                          AzmTokens.radiusPill,
                        ),
                      ),
                      // DEF-20: no glyph. Every group used to carry the same
                      // dumbbell (`Icons.fitness_center`), which said nothing,
                      // and Material has no per-muscle icon set to map the
                      // eleven codes onto honestly; the name is the label.
                      child: Text(
                        option.name,
                        // Not a hardcoded `ink`: the pill's fill now
                        // follows the theme, so its label must too or it
                        // is DEF-03 in reverse — ink on `inkElevated`
                        // measured 1.09:1 in dark.
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: isSelected
                                  ? AzmTokens.surface
                                  : Theme.of(context).colorScheme.onSurface,
                            ),
                      ),
                    ),
                  ),
                ),
              );
            })
            .toList(growable: false),
      ),
    );
  }
}

/// The search box.
///
/// It owns a controller so that clearing the filters also clears what the user
/// sees: "Clear filters" resets the controller's state, and without this the
/// field kept showing the old term next to an unfiltered list.
class _CatalogSearchField extends StatefulWidget {
  const _CatalogSearchField({required this.term, required this.onChanged});

  final String term;
  final ValueChanged<String> onChanged;

  @override
  State<_CatalogSearchField> createState() => _CatalogSearchFieldState();
}

class _CatalogSearchFieldState extends State<_CatalogSearchField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.term,
  );

  @override
  void didUpdateWidget(_CatalogSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Only when the term was changed somewhere else; echoing every keystroke
    // back would fight the user's cursor.
    if (widget.term != _controller.text && widget.term != oldWidget.term) {
      _controller.value = TextEditingValue(
        text: widget.term,
        selection: TextSelection.collapsed(offset: widget.term.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AzmTokens.spaceMd,
        AzmTokens.spaceMd,
        AzmTokens.spaceMd,
        AzmTokens.spaceSm,
      ),
      child: TextField(
        key: const Key('catalog-search'),
        controller: _controller,
        onChanged: widget.onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: l10n.catalogSearchHint,
          prefixIcon: Icon(Icons.search, color: context.azmSurfaces.mutedText),
          suffixIcon: widget.term.isEmpty
              ? null
              : IconButton(
                  tooltip: l10n.actionClearSearch,
                  onPressed: () {
                    _controller.clear();
                    widget.onChanged('');
                  },
                  icon: const Icon(Icons.clear),
                ),
          filled: true,
          fillColor: context.azmSurfaces.card,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AzmTokens.radiusButton),
            borderSide: BorderSide(color: context.azmSurfaces.cardBorder),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AzmTokens.radiusButton),
            borderSide: BorderSide(color: context.azmSurfaces.cardBorder),
          ),
        ),
      ),
    );
  }
}

/// The filters. Their option lists come from the reference tables and the
/// `fitness_level` enum, never from the rows of the current page: the server
/// applies the filters since S12, so a page that has been filtered no longer
/// contains the values a user would need to change or clear the filter
/// (`data-access.v1.md` 1.0.3, "Filters").
class _FilterControls extends ConsumerWidget {
  const _FilterControls({
    required this.state,
    required this.onDifficultyChanged,
    required this.onMuscleChanged,
    required this.onEquipmentChanged,
    required this.onClear,
  });

  final ExerciseCatalogState state;
  final ValueChanged<ExerciseDifficulty?> onDifficultyChanged;
  final ValueChanged<String?> onMuscleChanged;
  final ValueChanged<String?> onEquipmentChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final locale = ref.watch(activeContentLocaleProvider);
    final muscles = ref
        .watch(catalogMuscleOptionsProvider(locale))
        .maybeWhen(
          data: (options) => options,
          orElse: () => const <MuscleGroupOption>[],
        );
    final equipment = ref
        .watch(catalogEquipmentOptionsProvider(locale))
        .maybeWhen(
          data: (options) => options,
          orElse: () => const <EquipmentOption>[],
        );

    return ExpansionTile(
      key: const Key('catalog-filters'),
      initiallyExpanded: state.filter.hasActiveFilters,
      leading: const Icon(Icons.tune),
      title: Text(l10n.catalogFilters),
      trailing: state.filter.hasActiveFilters
          ? TextButton(onPressed: onClear, child: Text(l10n.actionClearFilters))
          : null,
      children: <Widget>[
        _FilterGroup<ExerciseDifficulty>(
          label: l10n.catalogDifficulty,
          values: ExerciseDifficulty.filterable,
          selected: state.filter.difficulty,
          labelFor: (value) => difficultyLabel(l10n, value),
          onChanged: onDifficultyChanged,
        ),
        if (muscles.isNotEmpty)
          _FilterGroup<String>(
            label: l10n.catalogMuscles,
            values: muscles
                .map((option) => option.code)
                .toList(growable: false),
            selected: state.filter.muscle,
            labelFor: (code) =>
                muscles.firstWhere((option) => option.code == code).name,
            onChanged: onMuscleChanged,
          ),
        if (equipment.isNotEmpty)
          _FilterGroup<String>(
            label: l10n.catalogEquipment,
            values: equipment
                .map((option) => option.code)
                .toList(growable: false),
            selected: state.filter.equipment,
            labelFor: (code) =>
                equipment.firstWhere((option) => option.code == code).name,
            onChanged: onEquipmentChanged,
          ),
      ],
    );
  }
}

class _FilterGroup<T extends Object> extends StatelessWidget {
  const _FilterGroup({
    required this.label,
    required this.values,
    required this.selected,
    required this.labelFor,
    required this.onChanged,
  });

  final String label;
  final List<T> values;
  final T? selected;
  final String Function(T) labelFor;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AzmTokens.spaceMd,
        0,
        AzmTokens.spaceMd,
        AzmTokens.spaceSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: Theme.of(context).textTheme.titleSmall),
          Wrap(
            spacing: AzmTokens.spaceSm,
            runSpacing: AzmTokens.spaceXs,
            children: <Widget>[
              FilterChip(
                label: Text(l10n.catalogAll),
                selected: selected == null,
                onSelected: (_) => onChanged(null),
                // The chip's own visible height (34) is below the 48x48
                // Android/WCAG minimum tap target; `padded` grows only the
                // invisible hit-test/semantics box, not the paint bounds, so
                // no golden changes (S20 accessibility pass).
                materialTapTargetSize: MaterialTapTargetSize.padded,
              ),
              ...values.map(
                (value) => FilterChip(
                  label: Text(labelFor(value)),
                  selected: selected == value,
                  onSelected: (isSelected) =>
                      onChanged(isSelected ? value : null),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CatalogContent extends StatelessWidget {
  const _CatalogContent({
    required this.state,
    required this.onRetry,
    required this.onLoadMore,
    required this.onMuscleSelected,
  });

  final ExerciseCatalogState state;
  final Future<void> Function() onRetry;
  final Future<void> Function() onLoadMore;
  final ValueChanged<String?> onMuscleSelected;

  @override
  Widget build(BuildContext context) {
    if (state.status == CatalogLoadStatus.error && state.releases.isEmpty) {
      return _StateMessage(error: state.error, onRetry: onRetry);
    }
    if (state.status == CatalogLoadStatus.empty) {
      return _EmptyCatalog(
        hasFilter: state.filter.hasActiveFilters,
        onRetry: onRetry,
      );
    }
    if (state.status == CatalogLoadStatus.loading && state.releases.isEmpty) {
      return const _LoadingCatalog();
    }

    final visible = state.releases;
    return RefreshIndicator(
      onRefresh: onRetry,
      child: ListView(
        key: const Key('catalog-results'),
        padding: const EdgeInsets.fromLTRB(
          AzmTokens.spaceMd,
          AzmTokens.spaceSm,
          AzmTokens.spaceMd,
          AzmTokens.spaceLg,
        ),
        children: <Widget>[
          // Body-area shortcuts live inside the already-scrollable results
          // list (not the fixed header above it): the header plus an
          // expanded filter panel can already run close to a small
          // viewport's height, and a fixed-height row on top of that
          // overflowed it (`RenderFlex overflowed` on
          // `exercise_screens_test.dart`'s "filter options" test). The
          // free-workout entry moved to Discover itself (RP4).
          _BodyAreaShortcuts(
            selected: state.filter.muscle,
            onSelected: onMuscleSelected,
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          if (state.status == CatalogLoadStatus.offline)
            _OfflineNotice(onRetry: onRetry),
          if (state.status == CatalogLoadStatus.loading)
            const LinearProgressIndicator(),
          // The count is the server's total for the current filter, not the
          // number of rows loaded, so it is honest before the last page.
          if (visible.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
              child: Text(
                AppL10n.of(context).catalogResultCount(state.total),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AzmTokens.spaceLg),
              child: Text(
                AppL10n.of(context).catalogNoMatches,
                textAlign: TextAlign.center,
              ),
            ),
          ...visible.map((release) => _ExerciseCard(release: release)),
          if (state.hasMore && state.status != CatalogLoadStatus.loading)
            Padding(
              padding: const EdgeInsets.only(top: AzmTokens.spaceSm),
              child: OutlinedButton.icon(
                onPressed: onLoadMore,
                icon: const Icon(Icons.expand_more),
                label: Text(AppL10n.of(context).catalogLoadMore),
              ),
            ),
        ],
      ),
    );
  }
}

class _LoadingCatalog extends StatelessWidget {
  const _LoadingCatalog();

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

class _EmptyCatalog extends StatelessWidget {
  const _EmptyCatalog({required this.hasFilter, required this.onRetry});

  final bool hasFilter;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AzmTokens.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(hasFilter ? Icons.search_off : Icons.inbox_outlined),
            const SizedBox(height: AzmTokens.spaceSm),
            Text(hasFilter ? l10n.catalogNoMatches : l10n.stateEmpty),
            const SizedBox(height: AzmTokens.spaceMd),
            OutlinedButton(onPressed: onRetry, child: Text(l10n.actionRetry)),
          ],
        ),
      ),
    );
  }
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({required this.error, required this.onRetry});

  final Object? error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final failure = error is AzmFailure
        ? error! as AzmFailure
        : const AzmFailure(kind: AzmErrorKind.unknown);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AzmTokens.spaceLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.error_outline,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: AzmTokens.spaceSm),
            Text(failure.localizedMessage(l10n), textAlign: TextAlign.center),
            const SizedBox(height: AzmTokens.spaceMd),
            FilledButton(onPressed: onRetry, child: Text(l10n.actionRetry)),
          ],
        ),
      ),
    );
  }
}

class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
      padding: const EdgeInsets.all(AzmTokens.spaceSm),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AzmTokens.controlRadius),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.cloud_off_outlined),
          const SizedBox(width: AzmTokens.spaceSm),
          Expanded(child: Text(l10n.stateOffline)),
          IconButton(
            tooltip: l10n.actionRetry,
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }
}

class _ExerciseCard extends ConsumerWidget {
  const _ExerciseCard({required this.release});

  final ExerciseReleaseSummary release;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final labels = ref.watch(
      catalogReferenceLabelsProvider(ref.watch(activeContentLocaleProvider)),
    );
    // The card shows the release's primary image; a release with only a video
    // or a thumbnail falls back to the first row rather than showing nothing.
    final primaryMedia =
        release.primaryImage ??
        (release.media.isEmpty ? null : release.media.first);
    return Material(
      color: context.azmSurfaces.card,
      borderRadius: BorderRadius.circular(AzmTokens.radiusButton),
      child: InkWell(
        borderRadius: BorderRadius.circular(AzmTokens.radiusButton),
        onTap: () => context.goNamed(
          AzmRoutes.exerciseDetailName,
          pathParameters: <String, String>{'exerciseReleaseId': release.id},
        ),
        child: Container(
          margin: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
          padding: const EdgeInsets.all(AzmTokens.spaceSm),
          decoration: BoxDecoration(
            border: Border.all(color: context.azmSurfaces.cardBorder),
            borderRadius: BorderRadius.circular(AzmTokens.radiusButton),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (primaryMedia != null)
                ExerciseMediaView(media: primaryMedia, compact: true)
              else
                const _MediaUnavailable(compact: true),
              const SizedBox(width: AzmTokens.spaceSm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      release.displayName,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: AzmTokens.spaceXs),
                    Text(
                      difficultyLabel(l10n, release.difficulty),
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: context.azmSurfaces.mutedText),
                    ),
                    const SizedBox(height: AzmTokens.spaceXs),
                    Text(
                      release.muscles.isEmpty
                          ? l10n.catalogNoMuscles
                          : labels.muscleNames(
                              release.muscles.map(
                                (muscle) => muscle.muscleGroup.code,
                              ),
                            ),
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: context.azmSurfaces.mutedText),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: context.azmSurfaces.mutedText),
            ],
          ),
        ),
      ),
    );
  }
}

/// Media is resolved only while rendering. A bundled placeholder is a local
/// development fallback; Storage media is loaded from a short-lived signed
/// URL and never written to app state or disk.
class ExerciseMediaView extends ConsumerWidget {
  const ExerciseMediaView({
    required this.media,
    this.compact = false,
    this.dark = false,
    super.key,
  });

  final ExerciseMedia media;
  final bool compact;

  /// True inside the workout player (SF1/D-025): the player is a forced-dark
  /// Scaffold regardless of the ambient app theme, so the placeholder/
  /// unavailable boxes below — which otherwise follow `Theme.of(context)` —
  /// must use the fixed dark tokens instead, or a light-theme user would see
  /// a light box floating in the dark player.
  final bool dark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asset = media.asset;
    switch (asset.storageProvider) {
      case MediaStorageProvider.bundledPlaceholder:
        return _BundledPlaceholder(asset: asset, compact: compact, dark: dark);
      case MediaStorageProvider.unknown:
        // A provider added to the enum after this build shipped. Nothing is
        // requested and nothing local is guessed at.
        return _MediaUnavailable(compact: compact, dark: dark);
      case MediaStorageProvider.supabaseStorage:
        break;
    }

    final resolved = ref.watch(exerciseMediaUrlProvider(asset));
    return resolved.when(
      loading: () => _MediaLoading(compact: compact),
      error: (_, _) => _MediaUnavailable(compact: compact, dark: dark),
      data: (url) => url == null
          ? _MediaUnavailable(compact: compact, dark: dark)
          : ClipRRect(
              borderRadius: BorderRadius.circular(AzmTokens.controlRadius),
              child: Image.network(
                url,
                width: compact ? 72 : double.infinity,
                height: compact ? 72 : 220,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    _MediaUnavailable(compact: compact, dark: dark),
              ),
            ),
    );
  }
}

class _BundledPlaceholder extends StatelessWidget {
  const _BundledPlaceholder({
    required this.asset,
    required this.compact,
    this.dark = false,
  });

  final MediaAsset asset;
  final bool compact;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final key = asset.placeholderKey;
    final assetPath = bundledPlaceholderAsset(key);
    // A key this build ships no asset for is an explicit, localized gap, not a
    // silent asset-not-found: the registry is generated from the frozen
    // content list, so this branch means the catalog moved ahead of the app.
    if (key == null || assetPath == null) {
      return _MediaUnavailable(compact: compact, dark: dark);
    }
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: l10n.catalogBundledPlaceholder(key),
      child: Container(
        width: compact ? 72 : double.infinity,
        height: compact ? 72 : 220,
        decoration: BoxDecoration(
          color: dark ? AzmTokens.inkElevated : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AzmTokens.controlRadius),
        ),
        child: SvgPicture.asset(
          assetPath,
          width: compact ? 48 : 132,
          height: compact ? 48 : 132,
          fit: BoxFit.contain,
          // The marks are monochrome so they follow the theme in both
          // brightnesses instead of carrying their own colours. Forced to
          // `mutedOnDark` inside the player (SF1): the player ignores the
          // ambient theme, so `scheme.onSurfaceVariant` could resolve to a
          // near-invisible dark glyph on `inkElevated` when the app's own
          // theme is light.
          colorFilter: ColorFilter.mode(
            dark ? AzmTokens.mutedOnDark : scheme.onSurfaceVariant,
            BlendMode.srcIn,
          ),
        ),
      ),
    );
  }
}

class _MediaLoading extends StatelessWidget {
  const _MediaLoading({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: compact ? 72 : double.infinity,
      height: compact ? 72 : 220,
      child: const Center(child: CircularProgressIndicator()),
    );
  }
}

class _MediaUnavailable extends StatelessWidget {
  const _MediaUnavailable({required this.compact, this.dark = false});

  final bool compact;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Semantics(
      label: l10n.catalogMediaUnavailable,
      child: Container(
        width: compact ? 72 : double.infinity,
        height: compact ? 72 : 220,
        color: dark
            ? AzmTokens.inkElevated
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Center(
          child: Icon(
            Icons.broken_image_outlined,
            color: dark ? AzmTokens.mutedOnDark : null,
          ),
        ),
      ),
    );
  }
}

/// UI-06: exercise detail.
class ExerciseDetailScreen extends ConsumerWidget {
  const ExerciseDetailScreen({required this.exerciseReleaseId, super.key});

  final String exerciseReleaseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final release = ref.watch(exerciseReleaseProvider(exerciseReleaseId));
    // SF2: opened from a workout preview the detail is `push`ed over it, so
    // the tab's own navigator has nothing to pop and `AppBar` would imply no
    // back button — a screen with no way back. The router can still pop.
    final router = GoRouter.maybeOf(context);
    final routerCanPop =
        router != null && router.canPop() && !Navigator.of(context).canPop();
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.screenExerciseDetail),
        leading: routerCanPop ? BackButton(onPressed: router.pop) : null,
      ),
      body: SafeArea(
        child: release.when(
          loading: () => const _LoadingCatalog(),
          error: (error, _) => _StateMessage(
            error: error,
            onRetry: () async {
              ref.invalidate(exerciseReleaseProvider(exerciseReleaseId));
            },
          ),
          data: (value) => value == null
              ? _EmptyCatalog(
                  hasFilter: false,
                  onRetry: () async {
                    ref.invalidate(exerciseReleaseProvider(exerciseReleaseId));
                  },
                )
              : _ExerciseDetailContent(release: value),
        ),
      ),
    );
  }
}

class _ExerciseDetailContent extends ConsumerWidget {
  const _ExerciseDetailContent({required this.release});

  final ExerciseReleaseSummary release;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final labels = ref.watch(
      catalogReferenceLabelsProvider(ref.watch(activeContentLocaleProvider)),
    );
    final image = ref.watch(exerciseImageProvider(release));
    final translation = release.translation;
    final summary = translation?.summary;
    final steps = translation?.instructionSteps ?? const <String>[];
    final cues = translation?.coachingCues ?? const <String>[];
    return ListView(
      key: const Key('exercise-detail'),
      padding: const EdgeInsets.all(AzmTokens.spaceMd),
      children: <Widget>[
        // CL1a (RFC-0009 §F): one still, resolved slot-first, then the
        // release's placeholder.
        if (image == null)
          const _MediaUnavailable(compact: false)
        else
          Padding(
            padding: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
            child: ExerciseMediaView(media: image),
          ),
        const SizedBox(height: AzmTokens.spaceSm),
        // WKO-05 (`12:178`): the title and section headers now cite the
        // explicit type scale, closing the gap SD3a left open (see
        // `TOKENS.md`'s "Done by SD3" note) — `exercise_screens_test.dart`'s
        // final assertion is fixed by scrolling back to the title instead of
        // assuming it stays cached (see that test's own comment).
        Text(
          release.displayName,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        Wrap(
          spacing: AzmTokens.spaceSm,
          runSpacing: AzmTokens.spaceXs,
          children: <Widget>[
            Chip(label: Text(difficultyLabel(l10n, release.difficulty))),
          ],
        ),
        const SizedBox(height: AzmTokens.spaceMd),
        Text(summary ?? l10n.catalogNoSummary),
        const SizedBox(height: AzmTokens.spaceMd),
        // D-028 (SF2b, DEF-08): the detail's one action.
        AzmSecondaryButton(
          key: const Key('exercise-workouts-action'),
          icon: Icons.fitness_center,
          label: l10n.coreFixWorkoutsWithExercise,
          onPressed: () => showWorkoutsWithExercise(context, release.id),
        ),
        const SizedBox(height: AzmTokens.spaceLg),
        Text(
          l10n.catalogInstructions,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AzmTokens.spaceXs),
        // `instruction_steps` has been a column since S06 but was not listed
        // in the contract until 1.0.3, which is why S10 could only render an
        // "unavailable" state here (gap S10-02).
        if (steps.isEmpty)
          Text(l10n.catalogInstructionsUnavailable)
        else
          ...steps.indexed.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: AzmTokens.spaceXs),
              child: Text('${entry.$1 + 1}. ${entry.$2}'),
            ),
          ),
        if (cues.isNotEmpty) ...<Widget>[
          const SizedBox(height: AzmTokens.spaceLg),
          Text(
            l10n.catalogCoachingCues,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AzmTokens.spaceXs),
          ...cues.map(
            (cue) => Padding(
              padding: const EdgeInsets.only(bottom: AzmTokens.spaceXs),
              child: Text('• $cue'),
            ),
          ),
        ],
        const SizedBox(height: AzmTokens.spaceLg),
        Text(
          l10n.catalogMuscles,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AzmTokens.spaceXs),
        Text(
          release.muscles.isEmpty
              ? l10n.catalogNoMuscles
              : labels.muscleNames(
                  release.muscles.map((muscle) => muscle.muscleGroup.code),
                ),
        ),
        const SizedBox(height: AzmTokens.spaceLg),
        Text(
          l10n.catalogEquipment,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: AzmTokens.spaceXs),
        Text(
          release.equipment.isEmpty
              ? l10n.catalogNoEquipment
              : labels.equipmentNames(
                  release.equipment.map((item) => item.equipment.code),
                ),
        ),
        if (release.namedAlternatives.isNotEmpty) ...<Widget>[
          const SizedBox(height: AzmTokens.spaceLg),
          Text(
            l10n.catalogAlternatives,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AzmTokens.spaceXs),
          // SF2c (DEF-07): the detail read embeds each alternative with its
          // published release (`data-access.v1.md` 1.2.3), so the
          // alternatives are named and each opens its own detail; Back
          // returns here. An alternative with no published release cannot be
          // named or started and is left out.
          for (final alternative in release.namedAlternatives)
            ListTile(
              key: Key('exercise-alternative-${alternative.id}'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.swap_horiz),
              title: Text(alternative.displayName),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.pushNamed(
                AzmRoutes.exerciseDetailName,
                pathParameters: <String, String>{
                  'exerciseReleaseId': alternative.id,
                },
              ),
            ),
        ],
      ],
    );
  }
}

/// `fitness_level` is a closed, three-value enum in the contract, so its
/// labels stay in the app's own ARB rather than coming from the database.
/// Muscle groups and equipment are reference **data** with their own
/// translations, so their labels come from the server (see [_referenceLabel]):
/// before S12 they were a four-entry `switch` that rendered "Other" for 7 of
/// the 11 real muscle groups and for all 8 real equipment codes.
String difficultyLabel(AppL10n l10n, ExerciseDifficulty value) =>
    switch (value) {
      ExerciseDifficulty.beginner => l10n.difficultyBeginner,
      ExerciseDifficulty.intermediate => l10n.difficultyIntermediate,
      ExerciseDifficulty.advanced => l10n.difficultyAdvanced,
      ExerciseDifficulty.unknown => l10n.catalogOther,
    };
