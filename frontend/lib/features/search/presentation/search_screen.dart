import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart' as launcher;

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_scale.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/config/support_contact.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/content_section.dart';
import '../../../core/models/enrollment.dart';
import '../../../core/models/free_workout.dart';
import '../../../core/ui/azm_media_slot.dart';
import '../../../core/ui/azm_state_view.dart';
import '../../catalog/application/discover_sections.dart';
import '../../catalog/application/exercise_catalog_controller.dart';
import '../../catalog/presentation/discover_screen.dart'
    show discoverGlyph, discoverMediaFigure;
import '../../catalog/presentation/exercise_screens.dart' show difficultyLabel;
import '../../catalog/presentation/free_workout_screens.dart'
    show freeWorkoutFocusLabel, freeWorkoutListingsProvider;
import '../../home/application/home_curation.dart'
    show HomeSectionKeys, curatedSectionsProvider;
import '../../paywall/application/premium_providers.dart';
import '../../programs/application/program_controller.dart';
import '../../programs/presentation/program_screens.dart'
    show programDetailLocation;
import '../application/search_filters.dart';

/// Opens search (`p012`) above the tab shell; the reference shows it
/// without the bottom bar.
Future<void> openSearchScreen(BuildContext context) => Navigator.of(
  context,
  rootNavigator: true,
).push<void>(MaterialPageRoute<void>(builder: (_) => const SearchScreen()));

/// The free workouts search and its tiles show: every listed row while
/// free access holds, the free rows only while Premium surfaces show
/// (Discover owns the lock, RP2-D05).
List<FreeWorkoutListing> _visibleListings(
  WidgetRef ref,
  List<FreeWorkoutListing> rows,
) {
  final premiumVisible = ref.watch(premiumSurfacesVisibleProvider);
  return <FreeWorkoutListing>[
    for (final row in rows)
      if (!(premiumVisible && row.isPremium)) row,
  ];
}

/// Search (1.8.0 `p012`–`p015`, dumps `ui/p012`, `p014`, `p015`, dp = px ×
/// 160 / 476): the 48 dp grey pill field with the search glyph and
/// "Cancel" beside it; with no query the browse page: "Body focus" (82 dp
/// round wells with the area under them), "Workout type" (a two-row strip
/// of 170 × 75 dp tiles), "Level" (three tinted chips) and "Duration"
/// (three tiles); a tile opens its filtered list (`p014`). Typing searches
/// the programmes and free workouts by name (`p015`), with the no-results
/// state when nothing matches. Loading, offline/error with retry, and an
/// empty catalogue are their own states.
///
/// The browse page ends with the "Tell us what you want" footer (PF4,
/// PAR1-Q6), the same as Home's ([TellUsFooter]).
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _query = TextEditingController();

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final locale = ref.watch(activeContentLocaleProvider);
    final listings = ref.watch(freeWorkoutListingsProvider(locale));
    final programs = ref.watch(publishedProgramsProvider);
    final query = _query.text.trim();

    Widget body;
    if (listings.isLoading && !listings.hasValue) {
      body = const Center(child: CircularProgressIndicator());
    } else if (listings.hasError && !listings.hasValue) {
      final failure = listings.error is AzmFailure
          ? listings.error! as AzmFailure
          : const AzmFailure(kind: AzmErrorKind.unknown);
      body = AzmStateView(
        key: const Key('search-error'),
        icon: failure.kind == AzmErrorKind.network
            ? Icons.cloud_off_outlined
            : Icons.error_outline,
        tone: AzmStateTone.danger,
        title: failure.kind == AzmErrorKind.network
            ? l10n.stateOffline
            : l10n.error_kind_unknown,
        message: failure.localizedMessage(l10n),
        primaryActionLabel: l10n.actionRetry,
        onPrimaryAction: () async =>
            ref.invalidate(freeWorkoutListingsProvider(locale)),
      );
    } else {
      final rows = _visibleListings(
        ref,
        listings.valueOrNull ?? const <FreeWorkoutListing>[],
      );
      // PI2b: "With equipment" is Discover's curated collection; the read
      // never fails (an error is an empty set) and only adds a tile.
      final equipment = ref
          .watch(curatedSectionsProvider(SectionSurface.discover))
          .valueOrNull
          ?.byKey(HomeSectionKeys.discoverWithEquipment);
      body = query.isEmpty
          ? _Browse(
              listings: rows,
              equipmentWorkoutIds: <String>{
                for (final item
                    in equipment?.items ?? const <ContentSectionItem>[])
                  ?item.workoutId,
              },
            )
          : _QueryResults(
              matches: SearchMatches.of(
                query,
                programs: programs.valueOrNull ?? const <ProgramReleaseView>[],
                workouts: rows,
              ),
            );
    }

    return Scaffold(
      key: const Key('search-screen'),
      backgroundColor: context.azmSurfaces.card,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 4, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: AzmSearchField(
                      key: const Key('search-field'),
                      controller: _query,
                      autofocus: true,
                      hint: l10n.rp2bSearchHint,
                      clearLabel: l10n.rp2bSearchClear,
                    ),
                  ),
                  TextButton(
                    key: const Key('search-cancel'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.actionCancel),
                  ),
                ],
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

/// The `p002`/`p012` field: 48 dp, the pill radius, the search glyph at the
/// start, the hint in the secondary grey (the reference's lighter grey
/// fails WCAG AA) and, with text, the clear button at the end. With
/// [onTap] and no [controller] it is Home's entry, read-only.
class AzmSearchField extends StatelessWidget {
  const AzmSearchField({
    required this.hint,
    super.key,
    this.controller,
    this.onTap,
    this.autofocus = false,
    this.clearLabel,
  });

  final String hint;
  final TextEditingController? controller;
  final VoidCallback? onTap;
  final bool autofocus;
  final String? clearLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final radius = BorderRadius.circular(AzmTokens.radiusPill);
    final muted = theme.textTheme.bodyLarge?.copyWith(
      color: surfaces.mutedText,
    );
    final glyph = Padding(
      padding: const EdgeInsetsDirectional.only(start: 14, end: 8),
      child: ExcludeSemantics(
        child: Icon(Icons.search, color: surfaces.mutedText),
      ),
    );
    if (controller == null) {
      return Semantics(
        container: true,
        button: true,
        label: hint,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: surfaces.surfaceMuted,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: <Widget>[
                  glyph,
                  Expanded(
                    child: Text(
                      hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                  ),
                  const SizedBox(width: AzmTokens.spaceMd),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return TextField(
      controller: controller,
      autofocus: autofocus,
      textInputAction: TextInputAction.search,
      style: theme.textTheme.bodyLarge,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: muted,
        filled: true,
        fillColor: surfaces.surfaceMuted,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        prefixIcon: glyph,
        prefixIconConstraints: const BoxConstraints(minHeight: 48),
        suffixIcon: controller!.text.isEmpty
            ? null
            : IconButton(
                key: const Key('search-clear'),
                tooltip: clearLabel,
                icon: const Icon(Icons.cancel),
                color: surfaces.mutedText,
                onPressed: controller!.clear,
              ),
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: surfaces.accent, width: 1.5),
        ),
      ),
    );
  }
}

class _Browse extends StatelessWidget {
  const _Browse({
    required this.listings,
    this.equipmentWorkoutIds = const <String>{},
  });

  final List<FreeWorkoutListing> listings;
  final Set<String> equipmentWorkoutIds;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final browse = SearchBrowse.from(
      listings,
      equipmentWorkoutIds: equipmentWorkoutIds,
    );
    if (listings.isEmpty) {
      return AzmStateView(
        key: const Key('search-empty-catalog'),
        icon: Icons.inbox_outlined,
        title: l10n.stateEmpty,
        message: l10n.rp2bSearchFilterEmpty,
      );
    }

    void open(SearchFilter filter, String title) =>
        Navigator.of(context, rootNavigator: true).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => SearchResultsScreen(filter: filter, title: title),
          ),
        );

    return ListView(
      key: const Key('search-browse'),
      padding: const EdgeInsets.only(bottom: AzmTokens.spaceLg),
      children: <Widget>[
        if (browse.wells.isNotEmpty) ...<Widget>[
          _SectionTitle(l10n.rp2bBodyFocus),
          SizedBox(
            // PI2b: two label lines that grow with the text (200 %).
            height: _areaStripHeight(context),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: browse.wells.length,
              separatorBuilder: (_, _) => const SizedBox(width: 9),
              itemBuilder: (context, index) {
                final well = browse.wells[index];
                final label = searchWellLabel(l10n, well);
                return _AreaWell(
                  key: Key('search-area-${well.name}'),
                  label: label,
                  icon: searchWellGlyph(well),
                  onTap: () => open(SearchFilter.well(well), label),
                );
              },
            ),
          ),
        ],
        if (browse.types.isNotEmpty) ...<Widget>[
          _SectionTitle(l10n.rp2bSearchType),
          SizedBox(
            height: _typeStripHeight(context),
            child: GridView.count(
              key: const Key('search-types'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: _typeTileHeight(context) / 170,
              children: <Widget>[
                for (final type in browse.types)
                  _TypeTile(
                    key: Key('search-type-${type.name}'),
                    label: searchTypeLabel(l10n, type),
                    icon: searchTypeGlyph(type),
                    onTap: () => open(
                      SearchFilter.type(type),
                      searchTypeLabel(l10n, type),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (browse.focuses.isNotEmpty) ...<Widget>[
          _SectionTitle(l10n.rp2bSearchType),
          SizedBox(
            height: 75 * 2 + 12,
            child: GridView.count(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 75 / 170,
              children: <Widget>[
                for (final focus in browse.focuses)
                  _TypeTile(
                    key: Key('search-type-${focus.name}'),
                    label: freeWorkoutFocusLabel(l10n, focus),
                    icon: discoverGlyph(focus: focus),
                    onTap: () => open(
                      SearchFilter.focus(focus),
                      freeWorkoutFocusLabel(l10n, focus),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (browse.levels.isNotEmpty) ...<Widget>[
          _SectionTitle(l10n.rp2bSearchLevel),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: <Widget>[
                for (final level in browse.levels)
                  _LevelChip(
                    key: Key('search-level-${level.name}'),
                    level: level,
                    label: difficultyLabel(l10n, level),
                    onTap: () => open(
                      SearchFilter.level(level),
                      difficultyLabel(l10n, level),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (browse.durations.isNotEmpty) ...<Widget>[
          _SectionTitle(l10n.rp2bSearchDuration),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: <Widget>[
                for (final (index, duration) in browse.durations.indexed) ...[
                  if (index > 0) const SizedBox(width: 12),
                  Expanded(
                    child: _DurationTile(
                      key: Key('search-duration-${duration.name}'),
                      label: _durationLabel(l10n, duration),
                      onTap: () => open(
                        SearchFilter.duration(duration),
                        _durationLabel(l10n, duration),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: AzmTokens.spaceLg),
        const TellUsFooter(key: Key('search-tell-us')),
      ],
    );
  }
}

/// The `p012` body-focus strip: the 63 dp well (shrunk below 425 dp,
/// D-060 Q2), 8 dp, and two label lines that grow with the text scale
/// (Arabic's line is the taller).
double _areaStripHeight(BuildContext context) {
  final scale = MediaQuery.textScalerOf(context).scale(1);
  final labels = scale <= 1 ? 48 : 48 + 60 * (scale - 1);
  return context.azmDp(_wellDiameter) + AzmTokens.spaceSm + labels;
}

/// DR4 (`ui/p012`: 187 px at 476 dpi): the well's diameter at 425 dp.
const double _wellDiameter = 63;

/// DR4 (PI2b-F04): a body-focus well's name. Full body and the combined
/// wells reuse AZM's existing words (CL1b's tab, PI2b's Discover groups).
String searchWellLabel(AppL10n l10n, SearchWell well) => switch (well) {
  SearchWell.fullBody => l10n.cl1bProgramTabFullBody,
  SearchWell.abs => l10n.pf4AreaAbs,
  SearchWell.arm => l10n.rp4AreaArm,
  SearchWell.gluteLeg => l10n.pi2bGroupGluteLeg,
  SearchWell.chest => l10n.rp4AreaChest,
  SearchWell.shoulderBack => l10n.pf4AreaShoulderBack,
};

/// DR4: a well's glyph: the full-body figure, else its first area's.
IconData searchWellGlyph(SearchWell well) => well == SearchWell.fullBody
    ? discoverGlyph(focus: WorkoutFocus.fullBody)
    : discoverGlyph(area: well.areas.first);

/// A `p012` type tile is 75 dp; it grows with two scaled lines (200 %).
double _typeTileHeight(BuildContext context) {
  final scale = MediaQuery.textScalerOf(context).scale(1);
  return scale <= 1 ? 75 : 75 + 44 * (scale - 1);
}

double _typeStripHeight(BuildContext context) =>
    _typeTileHeight(context) * 2 + 12;

/// PI2b: a workout type's name (AZM's own words; the chips' where shared).
String searchTypeLabel(AppL10n l10n, SearchType type) => switch (type.topic) {
  null => l10n.pi2ChipWithEquipment,
  WorkoutTopic.fatBurn => l10n.pi2ChipFatBurn,
  WorkoutTopic.muscleBuilding => l10n.pi2bTypeMuscleBuilding,
  WorkoutTopic.keepFit => l10n.pi2ChipKeepFit,
  WorkoutTopic.hiit => l10n.pi2bTypeHiit,
  WorkoutTopic.warmUp => l10n.pi2bTypeWarmUp,
  WorkoutTopic.stretch => l10n.pi2bTypeStretch,
  WorkoutTopic.mobility => l10n.pi2bTypeMobility,
};

/// PI2b: a workout type's line glyph (AZM's own Material glyphs).
IconData searchTypeGlyph(SearchType type) => switch (type.topic) {
  null => Icons.fitness_center,
  WorkoutTopic.fatBurn => Icons.local_fire_department_outlined,
  WorkoutTopic.muscleBuilding => Icons.sports_gymnastics,
  WorkoutTopic.keepFit => Icons.favorite_border,
  WorkoutTopic.hiit => Icons.bolt,
  WorkoutTopic.warmUp => Icons.wb_sunny_outlined,
  WorkoutTopic.stretch => Icons.self_improvement,
  WorkoutTopic.mobility => Icons.accessibility_new,
};

String _durationLabel(AppL10n l10n, SearchDuration duration) =>
    switch (duration) {
      SearchDuration.short => l10n.rp2bSearchDurationShort,
      SearchDuration.medium => l10n.rp2bSearchDurationMedium,
      SearchDuration.long => l10n.rp2bSearchDurationLong,
    };

/// A section title (`p012`, 19 bold) 36 dp above its tiles' row, 16 dp in.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 30, 16, 14),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    ),
  );
}

/// A `p012` body-focus well: the 63 dp circle (DR4, measured at 425 dp;
/// AZM's area glyph on the media grey, no reference photo) with the area
/// under it, 83 dp wide.
class _AreaWell extends StatelessWidget {
  const _AreaWell({
    required this.label,
    required this.icon,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    return Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
        onTap: onTap,
        child: SizedBox(
          width: context.azmDp(83),
          child: Column(
            children: <Widget>[
              Container(
                width: context.azmDp(_wellDiameter),
                height: context.azmDp(_wellDiameter),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: surfaces.surfaceMuted,
                ),
                child: Icon(
                  icon,
                  size: context.azmDp(32),
                  color: surfaces.accent,
                ),
              ),
              const SizedBox(height: AzmTokens.spaceSm),
              Text(
                label,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// DR4 (`p012`): the type and duration tiles' light blue: the accent at
/// 8 % over the card (black text on it stays above 15:1).
Color _tileTint(BuildContext context) => Color.alphaBlend(
  context.azmSurfaces.accent.withValues(alpha: 0.08),
  context.azmSurfaces.card,
);

/// A `p012` workout-type tile: 170 × 75 dp, radius 12, the light blue (DR4),
/// the label (15 bold, two lines) at the start and the line glyph at the
/// end.
class _TypeTile extends StatelessWidget {
  const _TypeTile({
    required this.label,
    required this.icon,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(AzmTokens.radiusCard);
    return Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: _tileTint(context),
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Icon(icon, size: 32, color: theme.colorScheme.onSurface),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The `p012` hue of a level chip (PF4): beginner the accent,
/// intermediate the amber, advanced the red, each darkened (or lightened on
/// the dark card) to hold WCAG AA as text on its own tint (D-050).
Color searchLevelHue(BuildContext context, ExerciseDifficulty level) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (level) {
    ExerciseDifficulty.intermediate =>
      dark ? AzmTokens.levelIntermediateOnDark : AzmTokens.levelIntermediate,
    ExerciseDifficulty.advanced =>
      dark ? AzmTokens.levelAdvancedOnDark : AzmTokens.levelAdvanced,
    _ => context.azmSurfaces.accent,
  };
}

/// A `p012` level chip: 48 dp, radius 8, the label in the level's hue on
/// its 10 % tint ([searchLevelHue]).
class _LevelChip extends StatelessWidget {
  const _LevelChip({
    required this.level,
    required this.label,
    required this.onTap,
    super.key,
  });

  final ExerciseDifficulty level;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    final hue = searchLevelHue(context, level);
    final radius = BorderRadius.circular(AzmTokens.radiusControl);
    return Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: Color.alphaBlend(hue.withValues(alpha: 0.1), surfaces.card),
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AzmTokens.minTapTarget,
              minWidth: 96,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: hue),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A `p012` duration tile: 60 dp, radius 12, the range in bold.
class _DurationTile extends StatelessWidget {
  const _DurationTile({required this.label, required this.onTap, super.key});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AzmTokens.radiusCard);
    return Semantics(
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: _tileTint(context),
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.all(AzmTokens.spaceSm),
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A typed query's results (`p015`): "Plans" then "Workouts", or the
/// no-results state.
class _QueryResults extends StatelessWidget {
  const _QueryResults({required this.matches});

  final SearchMatches matches;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    if (matches.isEmpty) return const _NoResults();
    return ListView(
      key: const Key('search-results'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: <Widget>[
        if (matches.programs.isNotEmpty) ...<Widget>[
          _GroupTitle(l10n.rp2bSearchPlans),
          for (final program in matches.programs)
            SearchResultRow(
              key: Key('search-program-${program.id}'),
              title: program.translations.isEmpty
                  ? l10n.screenProgramDetail
                  : program.translations.first.title,
              meta:
                  '${l10n.programDurationWeeks(program.durationWeeks)} · '
                  '${l10n.programSessionsPerWeek(program.sessionsPerWeek)}',
              icon: Icons.emoji_events_outlined,
              mediaKey: AzmMediaKey.program(
                program.id,
                role: AzmMediaRole.rowImage,
              ),
              onTap: () {
                final router = GoRouter.of(context);
                Navigator.of(context, rootNavigator: true).pop();
                router.go(programDetailLocation(program.id));
              },
            ),
        ],
        if (matches.workouts.isNotEmpty) ...<Widget>[
          _GroupTitle(l10n.rp2bSearchWorkouts),
          for (final workout in matches.workouts) _WorkoutRow(workout),
        ],
      ],
    );
  }
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 10),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

/// `p015`: AZM's own search glyph in a soft circle, "Sorry, no results
/// found." and the hint.
class _NoResults extends StatelessWidget {
  const _NoResults();

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    return ListView(
      key: const Key('search-no-results'),
      padding: const EdgeInsets.fromLTRB(48, 96, 48, 24),
      children: <Widget>[
        Center(
          child: Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: surfaces.surfaceMuted,
            ),
            child: ExcludeSemantics(
              child: Icon(Icons.search, size: 64, color: surfaces.accent),
            ),
          ),
        ),
        const SizedBox(height: AzmTokens.spaceLg),
        Text(
          l10n.rp2bSearchNoResultsTitle,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        Text(
          l10n.rp2bSearchNoResultsBody,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: surfaces.mutedText,
          ),
        ),
      ],
    );
  }
}

/// A filtered list (`p014`): the back arrow and the filter's name, then
/// one row per workout.
class SearchResultsScreen extends ConsumerWidget {
  const SearchResultsScreen({
    required this.filter,
    required this.title,
    super.key,
  });

  final SearchFilter filter;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final locale = ref.watch(activeContentLocaleProvider);
    final rows = filter.apply(
      _visibleListings(
        ref,
        ref.watch(freeWorkoutListingsProvider(locale)).valueOrNull ??
            const <FreeWorkoutListing>[],
      ),
    );
    return Scaffold(
      key: const Key('search-filter-results'),
      backgroundColor: context.azmSurfaces.card,
      appBar: AppBar(
        backgroundColor: context.azmSurfaces.card,
        title: Text(title),
      ),
      body: rows.isEmpty
          ? AzmStateView(
              icon: Icons.inbox_outlined,
              title: l10n.stateEmpty,
              message: l10n.rp2bSearchFilterEmpty,
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: <Widget>[for (final row in rows) _WorkoutRow(row)],
            ),
    );
  }
}

class _WorkoutRow extends StatelessWidget {
  const _WorkoutRow(this.listing);

  final FreeWorkoutListing listing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final area = DiscoverArea.of(listing);
    return SearchResultRow(
      key: Key('search-workout-${listing.slug}'),
      title: listing.title,
      meta: searchWorkoutMeta(l10n, listing),
      icon: discoverGlyph(focus: listing.focus, area: area),
      figure: discoverMediaFigure(focus: listing.focus, area: area),
      mediaKey: AzmMediaKey.workout(listing.workoutReleaseId),
      onTap: () => context.push(
        AzmRoutes.freeWorkoutPreviewLocation(listing.workoutReleaseId),
      ),
    );
  }
}

/// PF4 (`p014`): a workout row's "N min · N exercises", without the level
/// the list is often filtered by; just "N min" when the read has no count.
String searchWorkoutMeta(AppL10n l10n, FreeWorkoutListing listing) => <String>[
  l10n.rp2HomeWorkoutMeta(listing.minutes),
  if (listing.exerciseCount case final count? when count > 0)
    l10n.workoutExerciseCount(count),
].join(' · ');

/// A `p014` row: the grey card (radius 12, 94 dp), the 54 dp image well at
/// the start (AZM's glyph), the title and "N min · N exercises" under it
/// (PF4; the count since data-access 1.5.0, BEP1c). DR4 (DR10b-F03, dump
/// `ui/p014`): rows 9 dp apart (pitch 103) and the title 18.5 medium.
class SearchResultRow extends StatelessWidget {
  const SearchResultRow({
    required this.title,
    required this.meta,
    required this.icon,
    required this.onTap,
    super.key,
    this.figure,
    this.mediaKey,
  });

  final String title;
  final String meta;

  /// The slot's figure when no [figure] is given.
  final IconData icon;
  final VoidCallback onTap;

  /// DR2: the area figure in the light slot (else [icon]).
  final AzmMediaFigure? figure;

  /// DR2: the row's media for MEDIA1's resolver.
  final AzmMediaKey? mediaKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final radius = BorderRadius.circular(AzmTokens.radiusCard);
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Semantics(
        container: true,
        button: true,
        label: '$title, $meta',
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: surfaces.surfaceMuted,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 94),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: <Widget>[
                    // DR2 (p014): the 54 dp light slot, radius 12.
                    SizedBox.square(
                      dimension: 54,
                      child: AzmMediaSlot(
                        mediaKey: mediaKey,
                        figure: figure ?? AzmMediaFigure.icon(icon),
                        borderRadius: BorderRadius.circular(
                          AzmTokens.radiusCard,
                        ),
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontSize: 18.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            meta,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: surfaces.mutedText,
                            ),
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
      ),
    );
  }
}

/// Opens a `mailto:` link; true when an app took it. Replaced in tests.
typedef SupportMailLauncher = Future<bool> Function(Uri uri);

/// PF4 (PAR1-Q6): the platform's handler for the Tell-us e-mail, through
/// `url_launcher` (the system picks the mail app; AZM sends nothing itself).
final supportMailLauncherProvider = Provider<SupportMailLauncher>(
  (ref) => (uri) async {
    try {
      return await launcher.launchUrl(
        uri,
        mode: launcher.LaunchMode.externalApplication,
      );
    } on Object {
      return false;
    }
  },
);

/// The `p007`/`p012` footer (PF4, PAR1-Q6, D-056): "Can't find what you
/// want?" between two hairlines, then the full-width grey box "✎ Tell us
/// what you want" in the accent (DR4), which opens the user's mail app on a message to the support
/// address ([supportEmailPlaceholder]) with a subject and nothing else; AZM
/// stores no form (a stored form needs a privacy RFC). When no app takes
/// the link, a snackbar gives the address to write to.
class TellUsFooter extends ConsumerWidget {
  const TellUsFooter({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final radius = BorderRadius.circular(AzmTokens.radiusCard);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AzmTokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(child: Divider(color: surfaces.divider)),
              Flexible(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AzmTokens.spaceSm,
                  ),
                  child: Text(
                    l10n.pf4TellUsPrompt,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: surfaces.mutedText,
                    ),
                  ),
                ),
              ),
              Expanded(child: Divider(color: surfaces.divider)),
            ],
          ),
          const SizedBox(height: 11),
          // DR4 (`ui/p007`, `ui/p013`): a full-width grey box, radius 12,
          // 51 dp tall, the pencil and label in the accent.
          Material(
            color: surfaces.surfaceMuted,
            borderRadius: radius,
            child: InkWell(
              key: const Key('tell-us-button'),
              borderRadius: radius,
              onTap: () => _open(context, ref),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 51),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AzmTokens.spaceMd,
                    vertical: AzmTokens.spaceSm,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        Icons.edit_outlined,
                        size: 20,
                        color: surfaces.accent,
                      ),
                      const SizedBox(width: AzmTokens.spaceSm),
                      Flexible(
                        child: Text(
                          l10n.pf4TellUsButton,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: surfaces.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final l10n = AppL10n.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final opened = await ref.read(supportMailLauncherProvider)(
      supportMailtoUri(subject: l10n.pf4TellUsSubject),
    );
    if (opened) return;
    messenger?.showSnackBar(
      SnackBar(
        key: const Key('tell-us-unavailable'),
        content: Text(l10n.pf4TellUsUnavailable(supportEmailPlaceholder)),
      ),
    );
  }
}
