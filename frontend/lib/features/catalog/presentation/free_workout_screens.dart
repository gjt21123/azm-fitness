import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/state/app_providers.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/content_section.dart';
import '../../../core/models/free_workout.dart';
import '../../../core/ui/azm_discover_colors.dart';
import '../../../core/ui/azm_media_slot.dart';
import '../../../core/ui/azm_pill.dart';
import '../../../core/ui/azm_state_view.dart';
import '../../home/application/home_curation.dart' show curatedSectionsProvider;
import '../../paywall/application/premium_providers.dart';
import '../application/discover_sections.dart';
import '../application/exercise_catalog_controller.dart';
import 'discover_screen.dart';
import 'exercise_screens.dart';

// ---------------------------------------------------------------------------
// UI-18: free workouts in Discover (RFC-0003 §3.4, FW2b). The list follows
// DSC-05 `16:147`: a level selector over workout rows reading
// "title / N min · level"; the focus chips replace that frame's fixed body
// area. Read through `free_workout_listings` (data-access 1.1.0).
// ---------------------------------------------------------------------------

/// The listed free workouts for one content locale. Online only (ADR-0004):
/// a failure is shown, never a cached list.
final freeWorkoutListingsProvider = FutureProvider.autoDispose
    .family<List<FreeWorkoutListing>, String>((ref, locale) {
      return ref
          .watch(backendProvider)
          .fetchFreeWorkoutListings(locale: locale);
    });

/// What a tap on a locked (Premium) row does. The router supplies it, so
/// this feature never imports the paywall's UI (SP1); it reads only whether
/// Premium surfaces show (D-044).
typedef LockedFreeWorkoutTap = void Function(
  BuildContext context,
  WidgetRef ref,
  FreeWorkoutListing listing,
);

String freeWorkoutFocusLabel(AppL10n l10n, WorkoutFocus focus) =>
    switch (focus) {
      WorkoutFocus.fullBody => l10n.freeWorkoutFocusFullBody,
      WorkoutFocus.upperBody => l10n.freeWorkoutFocusUpperBody,
      WorkoutFocus.lowerBody => l10n.freeWorkoutFocusLowerBody,
      WorkoutFocus.core => l10n.freeWorkoutFocusCore,
      WorkoutFocus.conditioning => l10n.freeWorkoutFocusConditioning,
      WorkoutFocus.unknown => l10n.catalogOther,
    };

/// The list: focus chips, a level selector (all, beginner, intermediate,
/// advanced) and the rows of the selected cell, with loading, error, offline,
/// empty-cell and success states. Rows are the 1.8.0 list rows (p092, RP4b).
///
/// Opened from a Discover "Body focus" tile it starts on that tile: the
/// route's `area` query (the 1.8.0 area page, p092, with no chips) or
/// `focus` query (that focus chip selected). PI3: an `area` that names a
/// combined group (`chest`, `armShoulder`, `gluteLeg`, `abs`) opens the
/// page across its member areas; any other area value opens that one
/// area. [initialGroup]/[initialArea]/[initialFocus] set the same without
/// a router.
class FreeWorkoutListScreen extends ConsumerStatefulWidget {
  const FreeWorkoutListScreen({
    super.key,
    this.onLockedTap,
    this.initialGroup,
    this.initialArea,
    this.initialFocus,
  });

  final LockedFreeWorkoutTap? onLockedTap;
  final DiscoverAreaGroup? initialGroup;
  final DiscoverArea? initialArea;
  final WorkoutFocus? initialFocus;

  @override
  ConsumerState<FreeWorkoutListScreen> createState() =>
      _FreeWorkoutListScreenState();
}

class _FreeWorkoutListScreenState extends ConsumerState<FreeWorkoutListScreen> {
  WorkoutFocus _focus = WorkoutFocus.fullBody;

  /// Set when opened on a CNT1 area; the focus chips then do not show.
  DiscoverArea? _area;

  /// PI3: set when opened on a combined body-focus tile.
  DiscoverAreaGroup? _group;

  /// Null means every level.
  ExerciseDifficulty? _level;

  bool _readQuery = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Read once: the router's location moves on when a preview is pushed
    // over this list, and the list must keep the cell it opened on.
    if (_readQuery) return;
    _readQuery = true;
    final query =
        GoRouter.maybeOf(context)
            ?.routeInformationProvider
            .value
            .uri
            .queryParameters ??
        const <String, String>{};
    _group =
        widget.initialGroup ??
        (widget.initialArea == null
            ? DiscoverAreaGroup.fromQuery(query['area'])
            : null);
    _area =
        widget.initialArea ??
        (_group == null ? DiscoverArea.fromQuery(query['area']) : null);
    final focus =
        widget.initialFocus ??
        (query['focus'] == null ? null : WorkoutFocus.fromWire(query['focus']));
    if (focus != null && focus != WorkoutFocus.unknown) _focus = focus;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final locale = ref.watch(activeContentLocaleProvider);
    final listings = ref.watch(freeWorkoutListingsProvider(locale));
    void retry() => ref.invalidate(freeWorkoutListingsProvider(locale));

    final Widget body;
    if (listings.hasError) {
      body = FreeWorkoutFailureView(error: listings.error, onRetry: retry);
    } else if (!listings.hasValue) {
      body = const SingleChildScrollView(child: AzmSkeleton());
    } else if (listings.requireValue.isEmpty) {
      body = Center(
        child: SingleChildScrollView(
          // QA2-F22: its own message, and no "Try again" after a read that
          // succeeded.
          child: AzmStateView(
            key: const Key('free-workouts-empty'),
            icon: Icons.inbox_outlined,
            title: l10n.stateEmpty,
            message: l10n.ux2FreeWorkoutsEmpty,
          ),
        ),
      );
    } else if (_group case final group?) {
      return _groupPage(context, group, listings.requireValue);
    } else if (_area case final area?) {
      return _AreaPage(
        title: discoverAreaLabel(l10n, area),
        intro: discoverAreaIntro(l10n, area),
        media: discoverMediaAsset(area: area),
        rows: _buildRows(
          context,
          listings.requireValue
              .where((listing) => DiscoverArea.of(listing) == area)
              .toList(growable: false),
        ),
      );
    } else {
      body = _buildList(context, listings.requireValue);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _area == null
              ? l10n.freeWorkoutListTitle
              : discoverAreaLabel(l10n, _area!),
        ),
      ),
      body: SafeArea(child: body),
    );
  }

  /// PI3 (`p092`; RFC-0009 §B.4): the combined area page. Its rows are the
  /// server's `topic-area-*` section (the workouts it lists, in its order);
  /// without that section, the member areas' workouts. The sections read
  /// never fails (an error is the built-in fallback), so the page waits
  /// for it only while it loads.
  Widget _groupPage(
    BuildContext context,
    DiscoverAreaGroup group,
    List<FreeWorkoutListing> all,
  ) {
    final l10n = AppL10n.of(context);
    final sections = ref.watch(curatedSectionsProvider(SectionSurface.topic));
    final title = discoverGroupLabel(l10n, group);
    if (sections.isLoading && !sections.hasValue) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const SafeArea(
          child: SingleChildScrollView(child: AzmSkeleton()),
        ),
      );
    }
    final byId = <String, FreeWorkoutListing>{
      for (final listing in all) listing.workoutId: listing,
    };
    final section = (sections.valueOrNull ?? SectionSet.empty).byKey(
      group.topicSectionKey,
    );
    final seen = <String>{};
    final curated = <FreeWorkoutListing>[
      for (final item in section?.items ?? const <ContentSectionItem>[])
        if (byId[item.workoutId] case final listing?
            when seen.add(listing.workoutId))
          listing,
    ];
    return _AreaPage(
      title: title,
      intro: discoverGroupIntro(l10n, group),
      media: discoverMediaAsset(area: group.areas.first),
      rows: _buildRows(
        context,
        curated.isNotEmpty ? curated : group.fallbackRows(all),
      ),
    );
  }

  Widget _buildList(BuildContext context, List<FreeWorkoutListing> all) {
    final l10n = AppL10n.of(context);
    final inFocus = all
        .where((listing) => listing.focus == _focus)
        .toList(growable: false);
    final visible = _level == null
        ? inFocus
        : inFocus
              .where((listing) => listing.difficulty == _level)
              .toList(growable: false);
    const inset = EdgeInsets.symmetric(horizontal: AzmTokens.spaceMd);

    return ListView(
      key: const Key('free-workouts-list'),
      padding: const EdgeInsets.symmetric(vertical: AzmTokens.spaceMd),
      children: <Widget>[
        Padding(
          padding: inset,
          child: _ChipGroup<WorkoutFocus>(
            label: l10n.freeWorkoutFocusLabel,
            values: WorkoutFocus.selectable,
            selected: _focus,
            labelFor: (focus) => freeWorkoutFocusLabel(l10n, focus),
            keyPrefix: 'free-workout-focus',
            onChanged: (focus) => setState(() => _focus = focus ?? _focus),
          ),
        ),
        Padding(
          padding: inset,
          child: _ChipGroup<ExerciseDifficulty>(
            label: l10n.freeWorkoutLevelLabel,
            values: ExerciseDifficulty.filterable,
            selected: _level,
            allLabel: l10n.catalogAll,
            labelFor: (level) => difficultyLabel(l10n, level),
            keyPrefix: 'free-workout-level',
            onChanged: (level) => setState(() => _level = level),
          ),
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        if (visible.isEmpty)
          Padding(
            padding: inset,
            child: _EmptyCell(
              nearest: _nearestLevel(inFocus),
              onShowLevel: (level) => setState(() => _level = level),
            ),
          )
        else
          ..._buildRows(context, visible),
      ],
    );
  }

  /// The rows for [listings]. D-044: while free access holds (or is
  /// unknown) a Premium row is an ordinary row that opens its preview;
  /// `start_free_workout` decides.
  List<Widget> _buildRows(
    BuildContext context,
    List<FreeWorkoutListing> listings,
  ) {
    final premiumLocks = ref.watch(premiumSurfacesVisibleProvider);
    return <Widget>[
      for (final listing in listings)
        _FreeWorkoutRow(
          listing: listing,
          locked: premiumLocks && listing.isPremium,
          onTap: () => premiumLocks && listing.isPremium
              ? widget.onLockedTap?.call(context, ref, listing)
              : context.push(
                  AzmRoutes.freeWorkoutPreviewLocation(
                    listing.workoutReleaseId,
                  ),
                ),
        ),
    ];
  }

  /// The level closest to the selected one that has a workout in this focus
  /// (ties go to the easier level), or null when the focus has none.
  ExerciseDifficulty? _nearestLevel(List<FreeWorkoutListing> inFocus) {
    final selected = _level;
    if (selected == null) return null;
    final order = ExerciseDifficulty.filterable;
    final available = order
        .where((level) => inFocus.any((row) => row.difficulty == level))
        .toList(growable: false);
    if (available.isEmpty) return null;
    final at = order.indexOf(selected);
    available.sort(
      (a, b) => (order.indexOf(a) - at).abs().compareTo(
        (order.indexOf(b) - at).abs(),
      ),
    );
    return available.first;
  }
}

class _ChipGroup<T extends Object> extends StatelessWidget {
  const _ChipGroup({
    required this.label,
    required this.values,
    required this.selected,
    required this.labelFor,
    required this.keyPrefix,
    required this.onChanged,
    this.allLabel,
  });

  final String label;
  final List<T> values;
  final T? selected;
  final String Function(T) labelFor;
  final String keyPrefix;
  final ValueChanged<T?> onChanged;

  /// When set, a leading "all" chip that selects null.
  final String? allLabel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: AzmTokens.spaceXs),
          Wrap(
            spacing: AzmTokens.spaceSm,
            runSpacing: AzmTokens.spaceXs,
            children: <Widget>[
              if (allLabel != null)
                _choiceChip(
                  context,
                  key: Key('$keyPrefix-all'),
                  label: Text(allLabel!),
                  selected: selected == null,
                  onSelected: (_) => onChanged(null),
                  // Grows the hit box to 48 dp without changing the paint
                  // (S20 accessibility pass, as in `_FilterGroup`).
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                ),
              for (final value in values)
                _choiceChip(
                  context,
                  key: Key('$keyPrefix-${(value as Enum).name}'),
                  label: Text(labelFor(value)),
                  selected: selected == value,
                  onSelected: (_) => onChanged(value),
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// QA2-F31: the app theme has no `chipTheme` (frozen, SD2a), and Material's
/// selected fill is `secondaryContainer`, the page's own cream. The chip
/// therefore draws its selection itself: the accent edge and a light accent
/// fill, in both themes. The check mark and the semantics stay Material's.
ChoiceChip _choiceChip(
  BuildContext context, {
  required Key key,
  required Widget label,
  required bool selected,
  required ValueChanged<bool> onSelected,
  required MaterialTapTargetSize materialTapTargetSize,
}) {
  final surfaces = context.azmSurfaces;
  return ChoiceChip(
    key: key,
    label: label,
    selected: selected,
    onSelected: onSelected,
    materialTapTargetSize: materialTapTargetSize,
    selectedColor: surfaces.accent.withValues(alpha: 0.14),
    side: BorderSide(
      color: selected ? surfaces.accent : surfaces.cardBorder,
      width: selected ? 1.5 : 1,
    ),
  );
}

/// One workout row: the 1.8.0 list row (p092, RP4b) via
/// [DiscoverListRow]; a gated row adds a Premium pill under its meta and
/// a lock at the end, while Premium surfaces show (D-044).
class _FreeWorkoutRow extends StatelessWidget {
  const _FreeWorkoutRow({
    required this.listing,
    required this.locked,
    required this.onTap,
  });

  final FreeWorkoutListing listing;

  /// A Premium row while Premium surfaces show (D-044).
  final bool locked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return DiscoverListRow(
      listing: listing,
      onTap: onTap,
      tapKey: Key('free-workout-${listing.slug}'),
      semanticsTitle: locked
          ? l10n.freeWorkoutLockedLabel(listing.title)
          : listing.title,
      badge: locked
          ? Padding(
              padding: const EdgeInsets.only(top: AzmTokens.spaceXs),
              child: AzmPill(label: l10n.freeWorkoutPremium),
            )
          : null,
      trailing: locked
          ? Icon(
              Icons.lock_outline,
              key: Key('free-workout-lock-${listing.slug}'),
              color: context.azmSurfaces.mutedText,
            )
          : null,
    );
  }
}

/// The area page (p092; RP4b): a dark header with the back arrow, the
/// area's name (26 bold) and its introduction (15) in white, 27 dp in, and
/// AZM's figure at the end; then the area's workouts in list rows, every
/// level in the listing's order (no level chips, as in the reference).
class _AreaPage extends StatelessWidget {
  const _AreaPage({
    required this.title,
    required this.intro,
    required this.media,
    required this.rows,
  });

  final String title;
  final String intro;
  final String media;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      backgroundColor: context.azmSurfaces.card,
      body: ListView(
        key: const Key('free-workouts-list'),
        padding: EdgeInsets.zero,
        children: <Widget>[
          DecoratedBox(
            key: const Key('free-workouts-area-header'),
            decoration: const BoxDecoration(gradient: AzmDiscoverColors.photo),
            child: Stack(
              children: <Widget>[
                // DR2: the figure as a frameless media layer; the header
                // keeps its dark fill under the white title (AA).
                PositionedDirectional(
                  end: 0,
                  top: 0,
                  bottom: 0,
                  width: _figureSize,
                  child: AzmMediaSlot(
                    tone: AzmMediaTone.layer,
                    figure: AzmMediaFigure.asset(media),
                    figureColor: AzmDiscoverColors.figure,
                    figureFraction: 1,
                  ),
                ),
                SafeArea(
                  bottom: false,
                  // p092: 167 dp under the status bar, more when the text
                  // grows; the text keeps clear of the figure.
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 167),
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      4,
                      0,
                      _figureSize + 8,
                      22,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          height: 51,
                          child: canPop
                              ? BackButton(color: AzmTokens.surface)
                              : null,
                        ),
                        Padding(
                          padding: const EdgeInsetsDirectional.only(start: 23),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  style: theme.textTheme.headlineSmall
                                      ?.copyWith(
                                        fontSize: 26,
                                        color: AzmTokens.surface,
                                      ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                intro,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: AzmTokens.surface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.all(AzmTokens.spaceMd),
              child: _EmptyCell(nearest: null, onShowLevel: _noLevel),
            )
          else
            ...rows,
          const SizedBox(height: AzmTokens.spaceMd),
        ],
      ),
    );
  }

  static const double _figureSize = 120;

  static void _noLevel(ExerciseDifficulty _) {}
}

/// An area page's introduction (AZM's own copy).
String discoverAreaIntro(AppL10n l10n, DiscoverArea area) => switch (area) {
  DiscoverArea.abs => l10n.rp4bAreaAbsIntro,
  DiscoverArea.chest => l10n.rp4bAreaChestIntro,
  DiscoverArea.arm => l10n.rp4bAreaArmIntro,
  DiscoverArea.leg => l10n.rp4bAreaLegIntro,
  DiscoverArea.shoulderBack => l10n.rp4bAreaShoulderBackIntro,
  DiscoverArea.forearm => l10n.cl1bAreaForearmIntro,
  DiscoverArea.glute => l10n.cl1bAreaGluteIntro,
};

/// PI3: a combined area page's introduction (AZM's own copy).
String discoverGroupIntro(AppL10n l10n, DiscoverAreaGroup group) =>
    switch (group) {
      DiscoverAreaGroup.chest => l10n.rp4bAreaChestIntro,
      DiscoverAreaGroup.armShoulder => l10n.pi2bGroupArmShoulderIntro,
      DiscoverAreaGroup.gluteLeg => l10n.pi2bGroupGluteLegIntro,
      DiscoverAreaGroup.abs => l10n.rp4bAreaAbsIntro,
    };

/// "No workout at this level yet", offering the nearest level that has one.
class _EmptyCell extends StatelessWidget {
  const _EmptyCell({required this.nearest, required this.onShowLevel});

  final ExerciseDifficulty? nearest;
  final ValueChanged<ExerciseDifficulty> onShowLevel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final level = nearest;
    return AzmStateView(
      key: const Key('free-workouts-empty-cell'),
      icon: Icons.search_off,
      title: l10n.freeWorkoutEmptyCellTitle,
      message: l10n.freeWorkoutEmptyCellMessage,
      primaryActionLabel: level == null
          ? null
          : l10n.freeWorkoutEmptyCellAction(difficultyLabel(l10n, level)),
      onPrimaryAction: level == null ? null : () => onShowLevel(level),
    );
  }
}

/// Offline (a network failure) or a recoverable error, both with retry.
/// Shared by the list and Discover.
class FreeWorkoutFailureView extends StatelessWidget {
  const FreeWorkoutFailureView({
    required this.error,
    required this.onRetry,
    super.key,
  });

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final failure = error is AzmFailure
        ? error! as AzmFailure
        : const AzmFailure(kind: AzmErrorKind.unknown);
    final offline = failure.kind == AzmErrorKind.network;
    return Center(
      child: SingleChildScrollView(
        child: AzmStateView(
          key: Key(offline ? 'free-workouts-offline' : 'free-workouts-error'),
          icon: offline ? Icons.wifi_off : Icons.error_outline,
          tone: offline ? AzmStateTone.action : AzmStateTone.danger,
          title: offline
              ? l10n.freeWorkoutOfflineTitle
              : l10n.freeWorkoutErrorTitle,
          message: offline
              ? l10n.freeWorkoutOfflineMessage
              : failure.localizedMessage(l10n),
          primaryActionLabel: l10n.actionRetry,
          onPrimaryAction: onRetry,
        ),
      ),
    );
  }
}
