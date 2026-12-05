import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/models/content_section.dart';
import '../../../core/models/enrollment.dart';
import '../../../core/models/free_workout.dart';
import '../../../core/models/program_listing.dart';
import '../../../core/ui/azm_card.dart';
import '../../../core/ui/azm_media_slot.dart';
import '../../../core/ui/azm_discover_colors.dart';
import '../../../core/ui/azm_state_view.dart';
import '../../../core/ui/azm_tab_page_header.dart';
import '../../home/application/home_curation.dart';
import '../../home/presentation/curated_list_screen.dart'
    show
        curatedEntryMediaKey,
        curatedEntryTitle,
        openCuratedEntry,
        openCuratedList;
import '../../paywall/application/premium_providers.dart';
import '../../programs/application/program_catalog.dart'
    show programListingsProvider;
import '../../programs/application/program_controller.dart';
import '../application/discover_sections.dart';
import '../application/exercise_catalog_controller.dart';
import '../domain/placeholder_media.dart';
import 'discover_search_screen.dart';
import 'exercise_screens.dart';
import 'free_workout_screens.dart';

/// The Discover tab (UI-05/UI-18), rebuilt to 1.8.0 p087–p091 (RP4b,
/// D-048; RP4 followed 1.3.2 d067/d068). The router keeps building it under
/// its old name. Top to bottom: "DISCOVER" with search and history; the
/// large featured banner; "Picks for you" in pages of two rows; the "all
/// free workouts" banner; "For beginners" photo cards; "Fast workout" rows;
/// "Challenge" (AZM's published programmes); "Body focus" dark tiles (the
/// CNT1 areas, else the five focus values); then AZM's exercise library
/// (no reference slot, kept: UI-05).
///
/// PI2b (RFC-0009 §B.4, §C.3.4; CL1b-F02): when the server's Discover
/// sections (`content_sections`, surface `discover`) resolve, the page draws
/// them instead, by layout and in `sort_order`: the featured banner with its
/// description, rows, the collection card, carousels (challenge workouts),
/// the With equipment banner, the stretching grid and the four combined
/// body-focus tiles (PI3). An empty or failed read keeps the built-in
/// sections above. Both end with AZM's extras: all free workouts and the
/// exercise library.
class ExerciseCatalogScreen extends ConsumerWidget {
  const ExerciseCatalogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final locale = ref.watch(activeContentLocaleProvider);
    final listings = ref.watch(freeWorkoutListingsProvider(locale));
    final curated = ref.watch(curatedSectionsProvider(SectionSurface.discover));
    Future<void> retry() async {
      ref
        ..invalidate(freeWorkoutListingsProvider(locale))
        ..invalidate(curatedSectionsProvider(SectionSurface.discover));
    }

    final List<Widget> sections;
    if (listings.hasError) {
      sections = <Widget>[
        FreeWorkoutFailureView(error: listings.error, onRetry: retry),
      ];
    } else if (!listings.hasValue || (curated.isLoading && !curated.hasValue)) {
      sections = const <Widget>[AzmSkeleton()];
    } else {
      final open = openFreeWorkouts(ref, listings.requireValue);
      sections = open.isEmpty
          ? <Widget>[
              AzmStateView(
                key: const Key('free-workouts-empty'),
                icon: Icons.inbox_outlined,
                title: l10n.stateEmpty,
                message: l10n.ux2FreeWorkoutsEmpty,
              ),
            ]
          : _curatedOrBuiltIn(
              context,
              ref,
              curated.valueOrNull ?? SectionSet.empty,
              open,
            );
    }

    return Scaffold(
      backgroundColor: context.azmSurfaces.card,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            AzmTabPageHeader(
              title: l10n.rp4DiscoverTitle,
              // p087: the search glyph, then the history clock at the end.
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  IconButton(
                    key: const Key('discover-search'),
                    tooltip: l10n.rp4bSearch,
                    onPressed: () =>
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const DiscoverSearchScreen(),
                          ),
                        ),
                    icon: const Icon(Icons.search, size: 28),
                  ),
                  IconButton(
                    key: const Key('discover-recent'),
                    tooltip: l10n.screenHistory,
                    // The same history the Report's "All records" opens;
                    // pushed so its Done comes back here.
                    onPressed: () => context.push(
                      '${AzmRoutes.progressPath}/${AzmRoutes.historyPath}',
                    ),
                    icon: const Icon(Icons.schedule, size: 28),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: retry,
                child: ListView(
                  key: const Key('discover-content'),
                  padding: const EdgeInsets.only(top: 16, bottom: 24),
                  children: <Widget>[
                    ...sections,
                    const SizedBox(height: 28),
                    _ExtraEntry(
                      key: const Key('discover-exercise-library'),
                      icon: Icons.menu_book_outlined,
                      title: l10n.rp4LibraryTitle,
                      subtitle: l10n.rp4LibrarySubtitle,
                      onTap: () =>
                          Navigator.of(context, rootNavigator: true).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const ExerciseLibraryScreen(),
                            ),
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The curated sections when one of them draws, else the built-in ones.
  List<Widget> _curatedOrBuiltIn(
    BuildContext context,
    WidgetRef ref,
    SectionSet set,
    List<FreeWorkoutListing> open,
  ) {
    final curated = _curatedSections(context, ref, set, open);
    if (curated.isEmpty) {
      return _sections(context, ref, DiscoverSections.from(open));
    }
    final l10n = AppL10n.of(context);
    return <Widget>[
      ...curated,
      const SizedBox(height: 28),
      // AZM's extra (D-056 Q15): the full list with its filters, which the
      // reference does not have; it keeps the built-in entry's key.
      _ExtraEntry(
        key: const Key('free-workouts-entry'),
        icon: Icons.format_list_bulleted,
        title: l10n.rp4CollectionTitle,
        subtitle: l10n.rp4CollectionCount(open.length),
        onTap: () => context.goNamed(AzmRoutes.freeWorkoutsName),
      ),
    ];
  }

  /// PI2b: Discover's server sections by layout, in `sort_order`, over the
  /// workouts Discover may open and the listed programmes. A section with
  /// nothing visible, a child section, a `tabs` parent (none on Discover)
  /// or an unknown layout draws nothing.
  List<Widget> _curatedSections(
    BuildContext context,
    WidgetRef ref,
    SectionSet set,
    List<FreeWorkoutListing> open,
  ) {
    if (set.isEmpty) return const <Widget>[];
    final catalog = CuratedCatalog(
      workouts: open,
      programs:
          ref.watch(programListingsProvider).valueOrNull ??
          const <ProgramListing>[],
    );
    final widgets = <Widget>[];
    for (final section in set.sections) {
      if (section.parentSectionId != null) continue;
      widgets.addAll(
        _curatedSection(
          context,
          section,
          set,
          catalog,
          open,
          first: widgets.isEmpty,
        ),
      );
    }
    return widgets;
  }

  List<Widget> _curatedSection(
    BuildContext context,
    ContentSection section,
    SectionSet set,
    CuratedCatalog catalog,
    List<FreeWorkoutListing> open, {
    required bool first,
  }) {
    final l10n = AppL10n.of(context);
    final title = section.title;
    // p087–p091: 26 dp above a section title, 13 dp under it.
    List<Widget> header() => <Widget>[
      if (title != null)
        AzmSectionHeader(
          title: title,
          padding: EdgeInsetsDirectional.fromSTEB(16, first ? 0 : 26, 16, 13),
        )
      else if (!first)
        const SizedBox(height: 26),
    ];
    void openList() => openCuratedList(
      context,
      title: title ?? '',
      query: (surface: SectionSurface.discover, key: section.key, topic: null),
    );
    void openWorkout(FreeWorkoutListing row) => context.push(
      AzmRoutes.freeWorkoutPreviewLocation(row.workoutReleaseId),
    );
    final keyName = section.key;

    if (section.layout == SectionLayout.tiles) {
      final groups = <DiscoverGroup>[];
      for (final item in section.items) {
        final group = DiscoverAreaGroup.ofWorkoutArea(item.workoutArea);
        if (group == null || groups.any((tile) => tile.group == group)) {
          continue;
        }
        final rows = group.fallbackRows(open);
        if (rows.isNotEmpty) groups.add(DiscoverGroup.area(group, rows));
      }
      if (groups.isEmpty) return const <Widget>[];
      return <Widget>[
        ...header(),
        _BodyFocusGrid(groups: groups, curated: true),
      ];
    }

    final resolved = resolveCuratedSection(set, section.key, catalog);
    if (resolved == null) return const <Widget>[];
    final entries = resolved.entries;
    final workouts = <FreeWorkoutListing>[
      for (final entry in entries) ?entry.workout,
    ];
    switch (section.layout) {
      // A one-item banner is the featured workout (`p087`); a banner over a
      // collection opens its list (`p089`). Judged on the stored items, so
      // an unlisted item never turns a collection into a featured banner.
      case SectionLayout.banner when section.items.length == 1:
        final workout = workouts.firstOrNull;
        if (workout == null) return const <Widget>[];
        return <Widget>[
          if (!first) const SizedBox(height: 26),
          _FeaturedBanner(
            tapKey: Key(keyName),
            listing: workout,
            description: section.subtitle,
            onTap: () => openWorkout(workout),
          ),
        ];
      case SectionLayout.banner:
        return <Widget>[
          ...header(),
          _CtaBanner(
            tapKey: Key(keyName),
            sectionKey: section.key,
            title: title ?? '',
            text: section.subtitle,
            count: entries.length,
            onTap: openList,
          ),
        ];
      case SectionLayout.card:
        return <Widget>[
          if (!first) const SizedBox(height: 26),
          _CollectionBanner(
            tapKey: Key(keyName),
            sectionKey: section.key,
            title: title ?? l10n.rp4CollectionTitle,
            count: entries.length,
            onTap: openList,
          ),
        ];
      case SectionLayout.rows:
        if (workouts.isEmpty) return const <Widget>[];
        return <Widget>[
          ...header(),
          _RowPager(
            key: Key(keyName),
            keyPrefix: keyName,
            listings: workouts,
            onTap: openWorkout,
          ),
        ];
      case SectionLayout.carousel:
        return <Widget>[
          ...header(),
          _PhotoCardStrip(
            key: Key(keyName),
            cards: <_PhotoCardData>[
              for (final (index, entry) in entries.indexed)
                _curatedCard(context, keyName, index, entry),
            ],
          ),
        ];
      case SectionLayout.grid:
        if (workouts.isEmpty) return const <Widget>[];
        return <Widget>[
          ...header(),
          _StretchGrid(
            key: Key(keyName),
            keyPrefix: keyName,
            listings: workouts,
            onTap: openWorkout,
          ),
        ];
      case SectionLayout.tabs:
      case SectionLayout.tiles:
      case SectionLayout.unknown:
        return const <Widget>[];
    }
  }

  /// A carousel card for a curated entry: a workout opens its preview, a
  /// programme its page.
  _PhotoCardData _curatedCard(
    BuildContext context,
    String keyName,
    int index,
    CuratedEntry entry,
  ) {
    final l10n = AppL10n.of(context);
    final title = curatedEntryTitle(l10n, entry);
    final workout = entry.workout;
    return _PhotoCardData(
      key: Key('$keyName-${entry.id}'),
      title: title,
      semantics: workout == null
          ? l10n.rp4bChallengeSemantics(
              title,
              l10n.rp4bChallengeWeeks(entry.program!.release.durationWeeks),
            )
          : l10n.rp4FeaturedSemantics(title, discoverMeta(l10n, workout)),
      media: workout == null
          ? _challengeMedia[index % _challengeMedia.length]
          : discoverMediaAsset(
              focus: workout.focus,
              area: DiscoverArea.of(workout),
            ),
      mediaKey: curatedEntryMediaKey(entry),
      onTap: () => openCuratedEntry(context, entry),
    );
  }

  List<Widget> _sections(
    BuildContext context,
    WidgetRef ref,
    DiscoverSections data,
  ) {
    final l10n = AppL10n.of(context);
    void openWorkout(FreeWorkoutListing row) => context.push(
      AzmRoutes.freeWorkoutPreviewLocation(row.workoutReleaseId),
    );
    // Best-effort: Discover's state is the listing's; the programmes only
    // add a section when they are there.
    final programmes = <ProgramReleaseView>[
      for (final release
          in ref.watch(publishedProgramsProvider).valueOrNull ??
              const <ProgramReleaseView>[])
        if (!release.isRetired && release.translations.isNotEmpty) release,
    ];
    final featured = data.featured;
    // p087–p091: section titles sit 26 dp under the block above, 13 dp over
    // their content.
    AzmSectionHeader header(String title) => AzmSectionHeader(
      title: title,
      padding: const EdgeInsetsDirectional.fromSTEB(16, 26, 16, 13),
    );
    return <Widget>[
      if (featured != null)
        _FeaturedBanner(
          tapKey: const Key('discover-featured'),
          listing: featured,
          onTap: () => openWorkout(featured),
        ),
      if (data.picks.isNotEmpty) ...<Widget>[
        header(l10n.pf4PicksTitle),
        _RowPager(
          key: const Key('discover-picks'),
          keyPrefix: 'discover-pick',
          listings: data.picks,
          onTap: openWorkout,
        ),
      ],
      const SizedBox(height: 26),
      _CollectionBanner(
        tapKey: const Key('free-workouts-entry'),
        title: l10n.rp4CollectionTitle,
        count: data.total,
        onTap: () => context.goNamed(AzmRoutes.freeWorkoutsName),
      ),
      if (data.beginners.isNotEmpty) ...<Widget>[
        header(l10n.rp4BeginnersTitle),
        _PhotoCardStrip(
          key: const Key('discover-beginners'),
          cards: <_PhotoCardData>[
            for (final row in data.beginners)
              _PhotoCardData(
                key: Key('discover-beginner-${row.slug}'),
                title: row.title,
                semantics: l10n.rp4FeaturedSemantics(
                  row.title,
                  discoverMeta(l10n, row),
                ),
                media: discoverMediaAsset(
                  focus: row.focus,
                  area: DiscoverArea.of(row),
                ),
                mediaKey: AzmMediaKey.workout(row.workoutReleaseId),
                onTap: () => openWorkout(row),
              ),
          ],
        ),
      ],
      if (data.fast.isNotEmpty) ...<Widget>[
        header(l10n.pf4FastTitle),
        _RowPager(
          key: const Key('discover-fast'),
          keyPrefix: 'discover-fast',
          listings: data.fast,
          onTap: openWorkout,
        ),
      ],
      if (programmes.isNotEmpty) ...<Widget>[
        header(l10n.rp4bChallengeTitle),
        _PhotoCardStrip(
          key: const Key('discover-challenges'),
          cards: <_PhotoCardData>[
            for (final (index, release) in programmes.indexed)
              _PhotoCardData(
                key: Key('discover-challenge-${release.id}'),
                title: release.translations.first.title,
                semantics: l10n.rp4bChallengeSemantics(
                  release.translations.first.title,
                  l10n.rp4bChallengeWeeks(release.durationWeeks),
                ),
                media: _challengeMedia[index % _challengeMedia.length],
                mediaKey: AzmMediaKey.program(release.id),
                onTap: () =>
                    context.push('${AzmRoutes.programsPath}/${release.id}'),
              ),
          ],
        ),
      ],
      if (data.groups.isNotEmpty) ...<Widget>[
        header(l10n.pf4BodyFocusTitle),
        _BodyFocusGrid(groups: data.groups),
      ],
    ];
  }
}

/// The workouts Discover may open. D-044: while Premium surfaces show (free
/// access over), a locked workout is left to the full list, whose router
/// hook opens the paywall; Discover and its search only open what can be
/// started.
List<FreeWorkoutListing> openFreeWorkouts(
  WidgetRef ref,
  List<FreeWorkoutListing> listings,
) {
  final premiumLocks = ref.watch(premiumSurfacesVisibleProvider);
  return listings
      .where((row) => !(premiumLocks && row.isPremium))
      .toList(growable: false);
}

/// PI3: a combined tile's glyph.
IconData discoverGroupGlyph(DiscoverAreaGroup group) => switch (group) {
  DiscoverAreaGroup.chest => discoverGlyph(area: DiscoverArea.chest),
  DiscoverAreaGroup.armShoulder => discoverGlyph(area: DiscoverArea.arm),
  DiscoverAreaGroup.gluteLeg => discoverGlyph(area: DiscoverArea.glute),
  DiscoverAreaGroup.abs => discoverGlyph(area: DiscoverArea.abs),
};

/// A glyph for a focus value or an area (the Body focus tiles' line icons).
IconData discoverGlyph({WorkoutFocus? focus, DiscoverArea? area}) {
  if (area != null) {
    return switch (area) {
      DiscoverArea.abs => Icons.grid_view,
      DiscoverArea.chest => Icons.fitness_center,
      DiscoverArea.arm => Icons.sports_mma_outlined,
      DiscoverArea.leg => Icons.directions_walk,
      DiscoverArea.shoulderBack => Icons.accessibility_new,
      DiscoverArea.forearm => Icons.back_hand_outlined,
      DiscoverArea.glute => Icons.airline_seat_recline_normal,
    };
  }
  return switch (focus) {
    WorkoutFocus.fullBody => Icons.accessibility_new,
    WorkoutFocus.upperBody => Icons.fitness_center,
    WorkoutFocus.lowerBody => Icons.directions_walk,
    WorkoutFocus.core => Icons.grid_view,
    WorkoutFocus.conditioning => Icons.bolt,
    _ => Icons.sports_gymnastics,
  };
}

/// AZM's own exercise figure for an area or focus, drawn in the reference's
/// photo slots (D-043/D-046: never the reference's photos).
String discoverMediaAsset({WorkoutFocus? focus, DiscoverArea? area}) {
  final key = switch (area) {
    DiscoverArea.abs => 'placeholder_plank',
    DiscoverArea.chest => 'placeholder_push_up',
    DiscoverArea.arm => 'placeholder_incline_push_up',
    DiscoverArea.leg => 'placeholder_bodyweight_squat',
    DiscoverArea.shoulderBack => 'placeholder_superman_hold',
    DiscoverArea.forearm => 'placeholder_arm_training',
    DiscoverArea.glute => 'placeholder_glute_training',
    null => switch (focus) {
      WorkoutFocus.upperBody => 'placeholder_push_up',
      WorkoutFocus.lowerBody => 'placeholder_bodyweight_squat',
      WorkoutFocus.core => 'placeholder_plank',
      WorkoutFocus.conditioning => 'placeholder_high_knees',
      _ => 'placeholder_jumping_jack',
    },
  };
  return bundledPlaceholderAsset(key)!;
}

/// DR2: [discoverMediaAsset] as an [AzmMediaSlot] figure.
AzmMediaFigure discoverMediaFigure({WorkoutFocus? focus, DiscoverArea? area}) =>
    AzmMediaFigure.asset(discoverMediaAsset(focus: focus, area: area));

final List<String> _challengeMedia = <String>[
  kBundledPlaceholderAssets['placeholder_mountain_climber']!,
  kBundledPlaceholderAssets['placeholder_forward_lunge']!,
  kBundledPlaceholderAssets['placeholder_side_plank']!,
  kBundledPlaceholderAssets['placeholder_glute_bridge']!,
];

String discoverAreaLabel(AppL10n l10n, DiscoverArea area) => switch (area) {
  // PF4 (`p065`, `p012`): the reference's names for abs, legs and back.
  DiscoverArea.abs => l10n.pf4AreaAbs,
  DiscoverArea.chest => l10n.rp4AreaChest,
  DiscoverArea.arm => l10n.rp4AreaArm,
  DiscoverArea.leg => l10n.pf4AreaLeg,
  DiscoverArea.shoulderBack => l10n.pf4AreaShoulderBack,
  // CL1b (`p065`): «الساعد» as the reference's tab; AZM's own word for the
  // glute area (RFC-0007 Q-2's `glute`).
  DiscoverArea.forearm => l10n.cl1bAreaForearm,
  DiscoverArea.glute => l10n.cl1bAreaGlute,
};

/// PI3: a combined body-focus tile's name (`p091`): AZM's own words.
String discoverGroupLabel(AppL10n l10n, DiscoverAreaGroup group) =>
    switch (group) {
      DiscoverAreaGroup.chest => l10n.rp4AreaChest,
      DiscoverAreaGroup.armShoulder => l10n.pi2bGroupArmShoulder,
      DiscoverAreaGroup.gluteLeg => l10n.pi2bGroupGluteLeg,
      DiscoverAreaGroup.abs => l10n.pf4AreaAbs,
    };

/// "N min · level" for a listing, then "· N exercises" when the read
/// carried the count (data-access 1.5.0, BEP1c) and [withCount].
String discoverMeta(
  AppL10n l10n,
  FreeWorkoutListing listing, {
  bool withCount = true,
}) => <String>[
  l10n.freeWorkoutRowMeta(
    listing.minutes,
    difficultyLabel(l10n, listing.difficulty),
  ),
  if (listing.exerciseCount case final count? when withCount && count > 0)
    l10n.workoutExerciseCount(count),
].join(' · ');

/// An image well (radius [radius]) with AZM's figure for the listing: the
/// DR2 light media slot.
class DiscoverImageWell extends StatelessWidget {
  const DiscoverImageWell({
    required this.listing,
    required this.size,
    super.key,
    this.radius = AzmTokens.radiusCard,
  });

  final FreeWorkoutListing listing;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    // DR2: the light media slot with the area figure, no inner frame.
    return SizedBox.square(
      dimension: size,
      child: AzmMediaSlot(
        mediaKey: AzmMediaKey.workout(listing.workoutReleaseId),
        figure: discoverMediaFigure(
          focus: listing.focus,
          area: DiscoverArea.of(listing),
        ),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// One workout row of Discover's pagers (p087 "Picks for you", 96 dp): the
/// 96 dp image well (radius 12), 16 dp, the title (17 bold) over "N min ·
/// level" (15, secondary; the pager is too narrow for the exercise count,
/// which the row's spoken label keeps), the hairline at the row's foot.
class DiscoverWorkoutRow extends StatelessWidget {
  const DiscoverWorkoutRow({
    required this.listing,
    required this.onTap,
    super.key,
    this.tapKey,
  });

  final FreeWorkoutListing listing;
  final VoidCallback onTap;

  /// The key of the tappable area, for tests and integration flows.
  final Key? tapKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final meta = discoverMeta(l10n, listing, withCount: false);
    return Semantics(
      button: true,
      // QA2-F16: the separator comes from the ARB (Arabic comma in ar).
      label: l10n.ux2FreeWorkoutRowSemantics(
        listing.title,
        discoverMeta(l10n, listing),
      ),
      // QA2-F01: excludeSemantics drops the InkWell's own tap action.
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        key: tapKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
        child: Row(
          children: <Widget>[
            DiscoverImageWell(listing: listing, size: 96),
            const SizedBox(width: 16),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: BorderDirectional(
                    bottom: BorderSide(color: surfaces.divider),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        listing.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: surfaces.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One row of a list page (p092 area page, the "more" lists and search;
/// 87 dp): 16 dp in, the 48 dp image well (radius 8), 15 dp, the title (17)
/// over "N min · level" (15, secondary), a hairline under the row from 16 dp
/// to 16 dp. [badge] and [trailing] carry a gated row's Premium marks.
class DiscoverListRow extends StatelessWidget {
  const DiscoverListRow({
    required this.listing,
    required this.onTap,
    super.key,
    this.tapKey,
    this.semanticsTitle,
    this.trailing,
    this.badge,
  });

  final FreeWorkoutListing listing;
  final VoidCallback onTap;
  final Key? tapKey;

  /// The title screen readers hear (the locked wording for a gated row).
  final String? semanticsTitle;
  final Widget? trailing;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    // PF4 (`p092`): "N min · level", no count, as the reference's rows.
    final meta = discoverMeta(l10n, listing, withCount: false);
    return Semantics(
      button: true,
      label: l10n.ux2FreeWorkoutRowSemantics(
        semanticsTitle ?? listing.title,
        meta,
      ),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        key: tapKey,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: surfaces.divider)),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 87),
              child: Row(
                children: <Widget>[
                  DiscoverImageWell(listing: listing, size: 48, radius: 8),
                  const SizedBox(width: 15),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            listing.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontSize: AzmTokens.textSizeOption,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            meta,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: surfaces.mutedText,
                            ),
                          ),
                          ?badge,
                        ],
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The featured banner (p087, 393 × 197 at 16 dp in, radius 16): AZM's
/// figure on the dark photo fill at the end, the title (24 bold, two lines)
/// and the meta line in white at the bottom start, 23 dp in.
class _FeaturedBanner extends StatelessWidget {
  const _FeaturedBanner({
    required this.tapKey,
    required this.listing,
    required this.onTap,
    this.description,
  });

  final Key tapKey;
  final FreeWorkoutListing listing;
  final VoidCallback onTap;

  /// PI2b (`p087`): the curated section's description line, when it has
  /// one.
  final String? description;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final meta = discoverMeta(l10n, listing);
    final text = description;
    return _PhotoBanner(
      tapKey: tapKey,
      semantics: l10n.rp4FeaturedSemantics(
        listing.title,
        text == null ? meta : '$meta. $text',
      ),
      minHeight: 197,
      mediaKey: AzmMediaKey.workout(
        listing.workoutReleaseId,
        role: AzmMediaRole.banner,
      ),
      media: discoverMediaAsset(
        focus: listing.focus,
        area: DiscoverArea.of(listing),
      ),
      onTap: onTap,
      alignment: AlignmentDirectional.bottomStart,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          23,
          34,
          _PhotoBanner.figureSize + 16,
          29,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              listing.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              meta,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: context.azmSurfaces.mutedText,
              ),
            ),
            if (text != null) ...<Widget>[
              const SizedBox(height: 6),
              Text(
                text,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: context.azmSurfaces.mutedText,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A large Discover banner: DR2's light media slot with AZM's figure at the
/// end edge (no inner frame), [child] in the text colours over it, radius
/// 16, 16 dp from the screen edges.
class _PhotoBanner extends StatelessWidget {
  const _PhotoBanner({
    required this.tapKey,
    required this.semantics,
    required this.minHeight,
    required this.mediaKey,
    required this.media,
    required this.onTap,
    required this.alignment,
    required this.child,
  });

  /// Where [child] sits: the featured title at the foot, the collection's
  /// at the head (p087).
  final AlignmentDirectional alignment;

  /// The figure's side; [child]'s end padding leaves room for it.
  static const double figureSize = 140;

  final Key tapKey;
  final String semantics;
  final double minHeight;
  final AzmMediaKey? mediaKey;
  final String media;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Semantics(
        button: true,
        label: semantics,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          key: tapKey,
          borderRadius: BorderRadius.circular(AzmTokens.radiusBanner),
          clipBehavior: Clip.antiAlias,
          color: AzmMediaSlot.wellColor(context),
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: Stack(
                children: <Widget>[
                  PositionedDirectional(
                    top: 0,
                    bottom: 0,
                    end: 12,
                    width: figureSize,
                    child: AzmMediaSlot(
                      tone: AzmMediaTone.layer,
                      figure: AzmMediaFigure.asset(media),
                      figureColor: AzmMediaSlot.figureColorOf(context),
                      figureFraction: 1,
                    ),
                  ),
                  // A resolved banner picture covers the whole banner;
                  // DR2-F04: a light scrim keeps the dark text at the start.
                  Positioned.fill(
                    child: AzmMediaSlot(
                      tone: AzmMediaTone.layer,
                      mediaKey: mediaKey,
                      scrim: AzmMediaSlot.lightBannerScrim,
                    ),
                  ),
                  // Grows past [minHeight] with the text (200 %).
                  Container(
                    constraints: BoxConstraints(minHeight: minHeight),
                    alignment: alignment,
                    child: child,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rows in horizontal pages of two (p087 "Picks for you", p088 "Fast
/// workout"): a page is the content width less 32 dp so the next page's
/// image peeks at the end edge; rows 96 dp, 19 dp apart.
class _RowPager extends StatelessWidget {
  const _RowPager({
    required this.listings,
    required this.onTap,
    required this.keyPrefix,
    super.key,
  });

  final List<FreeWorkoutListing> listings;

  /// Each row's tap key is `<keyPrefix>-<slug>`.
  final String keyPrefix;
  final ValueChanged<FreeWorkoutListing> onTap;

  @override
  Widget build(BuildContext context) {
    final pages = <List<FreeWorkoutListing>>[
      for (var i = 0; i < listings.length; i += 2)
        listings.sublist(i, i + 2 > listings.length ? listings.length : i + 2),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final pageWidth = constraints.maxWidth - 32;
        // Grows with the text so a scaled title and meta still fit.
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final rowHeight = scale <= 1 ? 96.0 : 96 + 50 * (scale - 1);
        return SizedBox(
          height: rowHeight * 2 + 19,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsetsDirectional.only(start: 16),
            itemExtent: pageWidth,
            itemCount: pages.length,
            itemBuilder: (context, index) => Padding(
              padding: const EdgeInsetsDirectional.only(end: 16),
              child: Column(
                children: <Widget>[
                  for (final (i, listing) in pages[index].indexed) ...<Widget>[
                    if (i > 0) const SizedBox(height: 19),
                    SizedBox(
                      height: rowHeight,
                      child: DiscoverWorkoutRow(
                        tapKey: Key('$keyPrefix-${listing.slug}'),
                        listing: listing,
                        onTap: () => onTap(listing),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The collection banner (p087 "Stay active, stay in shape · 5 workouts",
/// 393 × 156): the title (24 bold, two lines) and the count in white at the
/// top start, AZM's figures at the end; opens the full free-workout list.
class _CollectionBanner extends StatelessWidget {
  const _CollectionBanner({
    this.sectionKey,
    required this.tapKey,
    required this.title,
    required this.count,
    required this.onTap,
  });

  final Key tapKey;

  /// Null for the built-in collection: no content-section identity, so
  /// keep its intentional placeholder without asking the resolver.
  final String? sectionKey;

  /// The built-in "All free workouts", or the curated card's title (PI2b,
  /// `discover-stay-active`).
  final String title;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final countText = l10n.rp4CollectionCount(count);
    return _PhotoBanner(
      tapKey: tapKey,
      semantics: l10n.rp4GroupSemantics(title, countText),
      minHeight: 156,
      mediaKey: sectionKey == null
          ? null
          : AzmMediaKey.section(sectionKey!, role: AzmMediaRole.banner),
      media: kBundledPlaceholderAssets['placeholder_forward_lunge']!,
      onTap: onTap,
      alignment: AlignmentDirectional.topStart,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          21,
          16,
          _PhotoBanner.figureSize + 16,
          16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(title, style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              countText,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: context.azmSurfaces.mutedText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// PI2b `p089` "With equipment": under its section title, a 197 dp dark
/// banner (radius 16, 16 dp in) with AZM's figure at the top end, the
/// section's line (or its count) at the bottom start and a white pill
/// "View all" at the bottom end; the whole banner opens the list.
class _CtaBanner extends StatelessWidget {
  const _CtaBanner({
    required this.sectionKey,
    required this.tapKey,
    required this.title,
    required this.text,
    required this.count,
    required this.onTap,
  });

  final Key tapKey;
  final String sectionKey;
  final String title;
  final String? text;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final countText = l10n.rp4CollectionCount(count);
    final line = text ?? countText;
    // Past 130 % the pill goes under the line, so neither wraps word by
    // word (200 %).
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final lineText = Text(line, style: theme.textTheme.titleSmall);
    // DR2: on the light slot the pill is the solid blue (white 6.32:1).
    final pill = DecoratedBox(
      decoration: BoxDecoration(
        color: AzmTokens.action,
        borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(
          l10n.pi2bBannerGo,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleSmall?.copyWith(color: AzmTokens.surface),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Semantics(
        button: true,
        label: l10n.rp4GroupSemantics(
          text == null ? title : '$title. $line',
          countText,
        ),
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          key: tapKey,
          borderRadius: BorderRadius.circular(AzmTokens.radiusBanner),
          clipBehavior: Clip.antiAlias,
          color: AzmMediaSlot.wellColor(context),
          child: Ink(
            child: InkWell(
              onTap: onTap,
              child: Stack(
                children: <Widget>[
                  // DR2: the light slot; AZM's figure at the top end.
                  Positioned.fill(
                    child: AzmMediaSlot(
                      tone: AzmMediaTone.layer,
                      mediaKey: AzmMediaKey.section(
                        sectionKey,
                        role: AzmMediaRole.banner,
                      ),
                      // DR2-F04: dark text across the foot.
                      scrim: AzmMediaSlot.lightFootScrim,
                    ),
                  ),
                  PositionedDirectional(
                    top: 16,
                    end: 16,
                    width: 110,
                    height: 110,
                    child: AzmMediaSlot(
                      tone: AzmMediaTone.layer,
                      figure: AzmMediaFigure.asset(
                        kBundledPlaceholderAssets['placeholder_dumbbell_biceps_curl']!,
                      ),
                      figureColor: AzmMediaSlot.figureColorOf(context),
                      figureFraction: 1,
                    ),
                  ),
                  Container(
                    constraints: const BoxConstraints(minHeight: 197),
                    alignment: AlignmentDirectional.bottomStart,
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      20,
                      130,
                      16,
                      20,
                    ),
                    child: large
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              lineText,
                              const SizedBox(height: 12),
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: pill,
                              ),
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: <Widget>[
                              Expanded(child: lineText),
                              const SizedBox(width: 12),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 140,
                                ),
                                child: pill,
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
    );
  }
}

/// PI2b `p090` "Stretching": a horizontal grid of two rows filled column
/// by column (the section's order), 160 × 107 dp picture tiles (radius
/// 12) 13 dp apart with the name under each, so the third column peeks at
/// the end edge. The rows grow with the text (200 %).
class _StretchGrid extends StatelessWidget {
  const _StretchGrid({
    required this.listings,
    required this.keyPrefix,
    required this.onTap,
    super.key,
  });

  final List<FreeWorkoutListing> listings;
  final String keyPrefix;
  final ValueChanged<FreeWorkoutListing> onTap;

  static const double _width = 160;
  static const double _imageHeight = 107;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    // One caption line at the theme's height, scaled.
    final lineHeight =
        (style?.fontSize ?? 15) * (style?.height ?? 1.4) * scale + 2;
    final cellHeight = _imageHeight + 8 + lineHeight;
    final columns = <List<FreeWorkoutListing>>[
      for (var i = 0; i < listings.length; i += 2)
        listings.sublist(i, i + 2 > listings.length ? listings.length : i + 2),
    ];
    return SizedBox(
      height: cellHeight * 2 + 20,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: columns.length,
        separatorBuilder: (_, _) => const SizedBox(width: 13),
        itemBuilder: (context, index) => SizedBox(
          width: _width,
          child: Column(
            children: <Widget>[
              for (final (i, row) in columns[index].indexed) ...<Widget>[
                if (i > 0) const SizedBox(height: 20),
                SizedBox(
                  height: cellHeight,
                  child: Semantics(
                    button: true,
                    label: l10n.rp4FeaturedSemantics(
                      row.title,
                      discoverMeta(l10n, row),
                    ),
                    excludeSemantics: true,
                    onTap: () => onTap(row),
                    child: InkWell(
                      key: Key('$keyPrefix-${row.slug}'),
                      borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
                      onTap: () => onTap(row),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          // DR2: the light media slot.
                          SizedBox(
                            width: _width,
                            height: _imageHeight,
                            child: AzmMediaSlot(
                              mediaKey: AzmMediaKey.workout(
                                row.workoutReleaseId,
                              ),
                              figure: discoverMediaFigure(
                                focus: row.focus,
                                area: DiscoverArea.of(row),
                              ),
                              figureFraction: 0.8,
                              borderRadius: BorderRadius.circular(
                                AzmTokens.radiusCard,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            row.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: style,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PhotoCardData {
  const _PhotoCardData({
    required this.key,
    required this.title,
    required this.semantics,
    required this.media,
    required this.onTap,
    this.mediaKey,
  });

  final Key key;
  final String title;
  final String semantics;
  final String media;

  /// DR2: the card's picture for MEDIA1's resolver.
  final AzmMediaKey? mediaKey;
  final VoidCallback onTap;
}

/// A horizontal strip of 149 dp square photo cards, 13 dp apart (p088 "For
/// beginners", p089 "Challenge").
class _PhotoCardStrip extends StatelessWidget {
  const _PhotoCardStrip({required this.cards, super.key});

  final List<_PhotoCardData> cards;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 149,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: cards.length,
        separatorBuilder: (_, _) => const SizedBox(width: 13),
        itemBuilder: (context, index) => _PhotoCard(data: cards[index]),
      ),
    );
  }
}

/// One photo card (149 × 149, radius 16): DR2's light media slot with AZM's
/// figure at the top end and the title (15 bold, two lines) in the text
/// colour at the bottom start, 13 dp in.
class _PhotoCard extends StatelessWidget {
  const _PhotoCard({required this.data});

  final _PhotoCardData data;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: data.semantics,
      excludeSemantics: true,
      onTap: data.onTap,
      child: Material(
        key: data.key,
        borderRadius: BorderRadius.circular(AzmTokens.radiusBanner),
        clipBehavior: Clip.antiAlias,
        color: AzmMediaSlot.wellColor(context),
        child: Ink(
          width: 149,
          child: InkWell(
            onTap: data.onTap,
            child: Stack(
              children: <Widget>[
                Positioned.fill(
                  child: AzmMediaSlot(
                    tone: AzmMediaTone.layer,
                    mediaKey: data.mediaKey,
                    // DR2-F04: the dark title sits on the foot.
                    scrim: AzmMediaSlot.lightFootScrim,
                  ),
                ),
                PositionedDirectional(
                  top: 10,
                  end: 10,
                  width: 84,
                  height: 84,
                  child: AzmMediaSlot(
                    tone: AzmMediaTone.layer,
                    figure: AzmMediaFigure.asset(data.media),
                    figureColor: AzmMediaSlot.figureColorOf(context),
                    figureFraction: 1,
                  ),
                ),
                // A fixed 149 dp card: its title scales to 130 % at most;
                // the full title is in the semantics.
                PositionedDirectional(
                  start: 13,
                  end: 13,
                  bottom: 14,
                  child: Text(
                    data.title,
                    textScaler: MediaQuery.textScalerOf(context)
                        .clamp(maxScaleFactor: 1.3),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Body focus" (p091): two columns of 190 × 136 dark tiles 12 dp apart
/// (at 425 dp wide; the columns share the width), the line glyph at the top
/// end, the name (17 bold) in white at the bottom start, 13 dp in. A tile
/// opens its area page (or the list on that focus).
class _BodyFocusGrid extends StatelessWidget {
  const _BodyFocusGrid({required this.groups, this.curated = false});

  final List<DiscoverGroup> groups;

  /// PI2b: a curated tile's page is the server's area section, so its
  /// spoken label carries no count of its own.
  final bool curated;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final rows = <List<DiscoverGroup>>[
      for (var i = 0; i < groups.length; i += 2)
        groups.sublist(i, i + 2 > groups.length ? groups.length : i + 2),
    ];
    return Padding(
      key: const Key('discover-body-focus'),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: <Widget>[
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              // PI2b: both tiles of a row take the taller one's height
              // when the text scales.
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (var i = 0; i < 2; i++) ...<Widget>[
                      if (i == 1) const SizedBox(width: 12),
                      Expanded(
                        child: i < row.length
                            ? _BodyFocusTile(
                                group: row[i],
                                curated: curated,
                                label: row[i].group != null
                                    ? discoverGroupLabel(l10n, row[i].group!)
                                    : freeWorkoutFocusLabel(
                                        l10n,
                                        row[i].focus!,
                                      ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BodyFocusTile extends StatelessWidget {
  const _BodyFocusTile({
    required this.group,
    required this.label,
    this.curated = false,
  });

  final DiscoverGroup group;
  final String label;
  final bool curated;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    void open() => context.goNamed(
      AzmRoutes.freeWorkoutsName,
      queryParameters: group.query,
    );
    return Semantics(
      button: true,
      label: curated
          ? l10n.pi2bTileSemantics(label)
          : l10n.rp4GroupSemantics(
              label,
              l10n.rp4CollectionCount(group.listings.length),
            ),
      excludeSemantics: true,
      onTap: open,
      child: Material(
        borderRadius: BorderRadius.circular(AzmTokens.radiusBanner),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: AzmDiscoverColors.bodyFocus,
          ),
          child: InkWell(
            key: Key('discover-group-${group.query.values.first}'),
            onTap: open,
            child: Stack(
              children: <Widget>[
                PositionedDirectional(
                  top: 22,
                  end: 21,
                  child: Icon(
                    group.group != null
                        ? discoverGroupGlyph(group.group!)
                        : discoverGlyph(focus: group.focus),
                    size: 56,
                    color: AzmTokens.surface,
                  ),
                ),
                // The label sizes the tile: 136 dp, taller when the text
                // scales.
                Container(
                  constraints: const BoxConstraints(minHeight: 136),
                  alignment: AlignmentDirectional.bottomStart,
                  padding: const EdgeInsetsDirectional.fromSTEB(13, 84, 13, 13),
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(color: AzmTokens.surface),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One of AZM's extras below the reference's sections (UI-05's exercise
/// library; PI2b's all free workouts): a card with a glyph well, the title
/// and a line, and the chevron.
class _ExtraEntry extends StatelessWidget {
  const _ExtraEntry({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    required Key super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 12),
      child: AzmCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AzmTokens.spaceMd),
            child: Row(
              children: <Widget>[
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: surfaces.surfaceMuted,
                    borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
                  ),
                  child: Icon(icon, size: 26, color: surfaces.accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(title, style: theme.textTheme.titleMedium),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: surfaces.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left
                      : Icons.chevron_right,
                  color: surfaces.mutedText,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
