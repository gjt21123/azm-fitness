import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_scale.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/models/content_section.dart';
import '../../../core/ui/azm_controls.dart';
import '../../../core/ui/azm_media_slot.dart';
import '../../catalog/presentation/exercise_screens.dart' show difficultyLabel;
import '../../search/application/search_filters.dart';
import '../../search/presentation/search_screen.dart' show SearchResultsScreen;
import '../application/home_curation.dart';
import 'curated_list_screen.dart';

// ---------------------------------------------------------------------------
// PI2a: Home's curated sections under body focus, on 1.8.0 `p003`–`p008`,
// `p084`–`p086`, `p130` and `p131` (dumps `ui/p004`–`ui/p006`, dp = px ×
// 160 / 476). Each section draws only when its read resolved to something
// visible (RFC-0009 §C.3.4); otherwise Home keeps its built-in order.
// ---------------------------------------------------------------------------

/// The reference's 16 dp side margin.
const EdgeInsets _inset = EdgeInsets.symmetric(horizontal: AzmTokens.spaceMd);

/// A section title with an optional "More ›" at the end (`p005`: 21 sp
/// title, "More" with the chevron).
class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.onMore, this.moreKey});

  final String title;
  final VoidCallback? onMore;
  final Key? moreKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Padding(
      padding: _inset,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AzmTokens.minTapTarget),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            if (onMore != null)
              TextButton(
                key: moreKey,
                onPressed: onMore,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(l10n.rp2bChallengeMore),
                    const Icon(Icons.chevron_right, size: 20),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// DR2: the entry's square light media slot (radius 12) with AZM's area
/// figure; the reference's photos are brand assets (D-043), the slot is
/// kept and takes the entry's media later (RFC-0011 §C.5).
class _ImageWell extends StatelessWidget {
  const _ImageWell({required this.entry, required this.size});

  final CuratedEntry entry;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: AzmMediaSlot(
      mediaKey: curatedEntryMediaKey(entry),
      figure: curatedEntryFigure(entry),
      borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
    ),
  );
}

// ---------------------------------------------------------------------------
// Quick chips (`p003`, `p004`)
// ---------------------------------------------------------------------------

String homeChipLabel(AppL10n l10n, HomeChip chip) => switch (chip) {
  HomeChip.recent => l10n.pi2ChipRecent,
  HomeChip.fatBurn => l10n.pi2ChipFatBurn,
  HomeChip.withEquipment => l10n.pi2ChipWithEquipment,
  HomeChip.keepFit => l10n.pi2ChipKeepFit,
  HomeChip.beginner ||
  HomeChip.intermediate ||
  HomeChip.advanced => difficultyLabel(l10n, chip.level!),
};

IconData _chipIcon(HomeChip chip) => switch (chip) {
  HomeChip.recent => Icons.schedule,
  HomeChip.fatBurn => Icons.local_fire_department_outlined,
  HomeChip.withEquipment => Icons.fitness_center,
  HomeChip.keepFit => Icons.favorite_border,
  HomeChip.beginner ||
  HomeChip.intermediate ||
  HomeChip.advanced => Icons.layers_outlined,
};

/// What a chip opens: History (`p072`), the level list (`p014`), a topic
/// page (`p076`) or the "With equipment" list.
void openHomeChip(BuildContext context, HomeChip chip) {
  final l10n = AppL10n.of(context);
  final label = homeChipLabel(l10n, chip);
  final level = chip.level;
  final query = chip.listQuery;
  if (chip == HomeChip.recent) {
    context.push('${AzmRoutes.progressPath}/${AzmRoutes.historyPath}');
  } else if (level != null) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchResultsScreen(
          filter: SearchFilter.level(level),
          title: label,
        ),
      ),
    );
  } else if (query != null) {
    openCuratedList(
      context,
      title: label,
      query: query,
      keyName: 'home-chip-page-${chip.name}',
    );
  }
}

/// `p004`: two horizontally scrolling rows of grey chips (radius 10, glyph
/// then label, 50 dp row pitch). Built in (CNT5d-D06); the chip's hit area
/// is 48 dp (WCAG floor over the reference's 40 dp chip).
class HomeQuickChips extends StatelessWidget {
  const HomeQuickChips({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AzmTokens.spaceSm),
      child: Column(
        key: const Key('home-chips'),
        children: <Widget>[
          for (final (index, row) in HomeChip.rows.indexed)
            SizedBox(
              key: Key('home-chips-row-$index'),
              height: MediaQuery.textScalerOf(context).scale(20) + 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: _inset,
                itemCount: row.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: AzmTokens.spaceSmMd),
                itemBuilder: (context, index) {
                  final chip = row[index];
                  return Center(
                    child: Material(
                      color: surfaces.chipFill,
                      borderRadius: BorderRadius.circular(
                        AzmTokens.radiusButton,
                      ),
                      child: InkWell(
                        key: Key('home-chip-${chip.name}'),
                        borderRadius: BorderRadius.circular(
                          AzmTokens.radiusButton,
                        ),
                        onTap: () => openHomeChip(context, chip),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: AzmTokens.minTapTarget,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AzmTokens.spaceSmMd,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                ExcludeSemantics(
                                  child: Icon(
                                    _chipIcon(chip),
                                    size: 20,
                                    color: surfaces.accent,
                                  ),
                                ),
                                const SizedBox(width: AzmTokens.spaceSm),
                                Text(
                                  homeChipLabel(l10n, chip),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: surfaces.chipText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Recommended (`p004`, `p005`, `p130`)
// ---------------------------------------------------------------------------

/// "Recommended" over a banner (radius 16, 130 dp): the collection's name
/// (24 sp), its subtitle and an "N workouts" pill; a tap opens the list.
class HomeRecommendedCard extends StatelessWidget {
  const HomeRecommendedCard({required this.section, super.key});

  final CuratedSection section;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final title = section.section.title ?? l10n.pi2RecommendedHeader;
    final subtitle = section.section.subtitle;
    final count = l10n.pi2WorkoutCount(section.entries.length);
    void open() => openCuratedList(
      context,
      title: title,
      query: (surface: SectionSurface.home, key: section.key, topic: null),
      keyName: 'home-recommended-list',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: AzmTokens.spaceLg),
        _SectionHeader(title: l10n.pi2RecommendedHeader),
        const SizedBox(height: AzmTokens.spaceSm),
        Padding(
          padding: _inset,
          child: Semantics(
            button: true,
            label: <String>[title, ?subtitle, count].join(', '),
            excludeSemantics: true,
            onTap: open,
            // DR2 (p005 «مستحسن», 160 dp at 425): the light media slot
            // across the banner, AZM's figure at the end, dark text over the
            // start (D-060 Q1: no saturated stand-in until the media arrive).
            child: Material(
              key: const Key('home-recommended'),
              borderRadius: BorderRadius.circular(AzmTokens.radiusBanner),
              clipBehavior: Clip.antiAlias,
              color: AzmMediaSlot.wellColor(context),
              child: InkWell(
                onTap: open,
                child: Stack(
                  children: <Widget>[
                    Positioned.fill(
                      child: AzmMediaSlot(
                        mediaKey: AzmMediaKey.section(section.key),
                        figure: const AzmMediaFigure.asset(
                          'assets/exercise_media/placeholder_jumping_jack.svg',
                        ),
                        figureFraction: 0.85,
                        alignment: AlignmentDirectional.centerEnd,
                        // DR2-F04: dark text over the start of a photo.
                        scrim: AzmMediaSlot.lightBannerScrim,
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: context.azmDp(160),
                      ),
                      child: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          21,
                          AzmTokens.spaceMd,
                          AzmTokens.spaceMd,
                          AzmTokens.spaceMd,
                        ),
                        child: FractionallySizedBox(
                          widthFactor: 0.6,
                          alignment: AlignmentDirectional.centerStart,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(title, style: theme.textTheme.headlineSmall),
                              if (subtitle != null) ...<Widget>[
                                const SizedBox(height: AzmTokens.spaceXs),
                                Text(
                                  subtitle,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: context.azmSurfaces.mutedText,
                                  ),
                                ),
                              ],
                              const SizedBox(height: AzmTokens.spaceSmMd),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  color: context.azmSurfaces.surfaceMuted,
                                  borderRadius: BorderRadius.circular(
                                    AzmTokens.radiusPill,
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AzmTokens.spaceSmMd,
                                    vertical: AzmTokens.spaceXs,
                                  ),
                                  child: Text(
                                    count,
                                    style: theme.textTheme.labelMedium,
                                  ),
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
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Just for you (`p005`, `p006`, `p130`, `p131`)
// ---------------------------------------------------------------------------

/// One Home row: the 80 dp image well at the start, the title (17 sp, two
/// lines) and "N min · level"; [trailing] for Popular goals' round arrow.
class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.wellSize,
    this.trailing = false,
    super.key,
  });

  final CuratedEntry entry;
  final double wellSize;
  final bool trailing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final title = curatedEntryTitle(l10n, entry);
    final meta = curatedEntryLevelMeta(l10n, entry);
    return Semantics(
      button: true,
      label: '$title, $meta',
      excludeSemantics: true,
      onTap: () => openCuratedEntry(context, entry),
      child: InkWell(
        borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
        onTap: () => openCuratedEntry(context, entry),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AzmTokens.spaceSmMd),
          child: Row(
            children: <Widget>[
              _ImageWell(entry: entry, size: wellSize),
              const SizedBox(width: AzmTokens.spaceMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: AzmTokens.spaceXs),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: context.azmSurfaces.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing) ...<Widget>[
                const SizedBox(width: AzmTokens.spaceSm),
                const ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 14,
                    backgroundColor: AzmTokens.ink,
                    child: Icon(
                      Icons.arrow_forward,
                      size: 18,
                      color: AzmTokens.surface,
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

/// The height of one text line in [style] at the current text scale,
/// measured on Latin and Arabic glyphs together (the Arabic face is taller).
double _lineHeight(BuildContext context, TextStyle? style) {
  final painter = TextPainter(
    text: TextSpan(text: 'Ag عربي', style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final height = painter.height;
  painter.dispose();
  return height;
}

/// The height of one [_EntryRow]: the well or two title lines and the
/// meta, whichever is taller, plus the 12 dp padding above and below.
double _entryRowHeight(BuildContext context, double wellSize) {
  final theme = Theme.of(context).textTheme;
  final text =
      _lineHeight(context, theme.titleMedium) * 2 +
      _lineHeight(context, theme.bodySmall) +
      AzmTokens.spaceXs +
      2;
  return (text > wellSize ? text : wellSize) + 2 * AzmTokens.spaceSmMd;
}

/// "Just for you" with "More ›": a horizontal pager of two-row columns, the
/// next column peeking (`p005`); "More" opens every entry (`p081`).
class HomeRowsSection extends StatelessWidget {
  const HomeRowsSection({
    required this.section,
    required this.keyName,
    super.key,
  });

  final CuratedSection section;
  final String keyName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final title = section.section.title ?? l10n.rp2bChallengeMore;
    const wellSize = 80.0;
    final rowHeight = _entryRowHeight(context, wellSize);
    final entries = section.entries;
    final columns = <List<CuratedEntry>>[
      for (var i = 0; i < entries.length; i += 2)
        entries.sublist(i, i + 2 > entries.length ? entries.length : i + 2),
    ];
    final width = MediaQuery.sizeOf(context).width;
    final columnWidth = columns.length > 1 ? width - 56 : width - 32;
    return Column(
      key: Key(keyName),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: AzmTokens.spaceLg),
        _SectionHeader(
          title: title,
          moreKey: Key('$keyName-more'),
          onMore: () => openCuratedList(
            context,
            title: title,
            query: (
              surface: SectionSurface.home,
              key: section.key,
              topic: null,
            ),
            keyName: '$keyName-list',
          ),
        ),
        SizedBox(
          height: rowHeight * 2 + 1,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: _inset,
            itemCount: columns.length,
            separatorBuilder: (_, _) =>
                const SizedBox(width: AzmTokens.spaceMd),
            itemBuilder: (context, index) => SizedBox(
              width: columnWidth,
              child: Column(
                children: <Widget>[
                  for (final (row, entry)
                      in columns[index].indexed) ...<Widget>[
                    if (row > 0)
                      Divider(height: 1, color: context.azmSurfaces.divider),
                    SizedBox(
                      height: rowHeight,
                      child: _EntryRow(
                        key: Key('$keyName-row-${entry.id}'),
                        entry: entry,
                        wellSize: wellSize,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Stretch & warm up (`p006`, `p131`)
// ---------------------------------------------------------------------------

/// "Stretch & warm up" with "More ›": a carousel of 190 × 118 dp picture
/// cards with the name over the picture's lower edge (`p006`).
class HomeStretchSection extends StatelessWidget {
  const HomeStretchSection({required this.section, super.key});

  final CuratedSection section;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final title = section.section.title ?? l10n.rp2bChallengeMore;
    final caption = _lineHeight(context, theme.textTheme.bodyMedium) * 2;
    final cardHeight = caption + 40 + 2 * AzmTokens.spaceSmMd > 118
        ? caption + 40 + 2 * AzmTokens.spaceSmMd
        : 118.0;
    return Column(
      key: const Key('home-stretch'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: AzmTokens.spaceLg),
        _SectionHeader(
          title: title,
          moreKey: const Key('home-stretch-more'),
          onMore: () => openCuratedList(
            context,
            title: title,
            query: (
              surface: SectionSurface.home,
              key: section.key,
              topic: null,
            ),
            keyName: 'home-stretch-list',
          ),
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        SizedBox(
          height: cardHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: _inset,
            itemCount: section.entries.length,
            separatorBuilder: (_, _) =>
                const SizedBox(width: AzmTokens.spaceSmMd),
            itemBuilder: (context, index) {
              final entry = section.entries[index];
              final name = curatedEntryTitle(l10n, entry);
              return Semantics(
                button: true,
                label: '$name, ${curatedEntryLevelMeta(l10n, entry)}',
                excludeSemantics: true,
                onTap: () => openCuratedEntry(context, entry),
                // DR2: the light media slot with the entry's figure at the
                // top end and the name in the text colour at the foot.
                child: Material(
                  key: Key('home-stretch-card-${entry.id}'),
                  borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
                  clipBehavior: Clip.antiAlias,
                  color: AzmMediaSlot.wellColor(context),
                  child: InkWell(
                    onTap: () => openCuratedEntry(context, entry),
                    child: SizedBox(
                      width: 190,
                      child: Stack(
                        children: <Widget>[
                          Positioned.fill(
                            child: AzmMediaSlot(
                              mediaKey: curatedEntryMediaKey(entry),
                              figure: curatedEntryFigure(entry),
                              figureFraction: 0.8,
                              alignment: AlignmentDirectional.topEnd,
                            ),
                          ),
                          PositionedDirectional(
                            start: AzmTokens.spaceSmMd,
                            end: AzmTokens.spaceSmMd,
                            bottom: AzmTokens.spaceSm,
                            child: Text(
                              name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Popular goals (`p006`, `p007`, `p084`–`p086`, `p131`)
// ---------------------------------------------------------------------------

/// "Popular goals": `AzmSelectPill` tabs (DR4) over a swipeable pager of white cards, one per tab, the next
/// card peeking; each card lists the tab's first three entries with a round
/// arrow and ends with "More ›" (the tab's whole list). A swipe selects the
/// tab and a tab tap turns the page.
class HomePopularGoalsSection extends StatefulWidget {
  const HomePopularGoalsSection({required this.section, super.key});

  final CuratedSection section;

  @override
  State<HomePopularGoalsSection> createState() =>
      _HomePopularGoalsSectionState();
}

class _HomePopularGoalsSectionState extends State<HomePopularGoalsSection> {
  final PageController _pages = PageController(viewportFraction: 0.86);
  int _selected = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _select(int index) {
    setState(() => _selected = index);
    _pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final tabs = widget.section.tabs;
    final selected = _selected.clamp(0, tabs.length - 1);
    const wellSize = 72.0;
    final rowHeight = _entryRowHeight(context, wellSize);
    final moreHeight = _lineHeight(context, theme.textTheme.labelLarge) + 34;
    final cardHeight = rowHeight * 3 + moreHeight + 2 * AzmTokens.spaceSm + 2;
    return Column(
      key: const Key('home-goals'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: AzmTokens.spaceLg),
        _SectionHeader(
          title: widget.section.section.title ?? l10n.pi2PopularGoalsHeader,
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        SizedBox(
          key: const Key('home-goals-tabs'),
          height:
              AzmTokens.minTapTarget *
              MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: _inset,
            itemCount: tabs.length,
            separatorBuilder: (_, _) =>
                const SizedBox(width: AzmTokens.selectPillGap),
            itemBuilder: (context, index) {
              // DR4 (DR1-F01, `p084`): the shared 32 dp select pill.
              return AzmSelectPill(
                key: Key('home-goals-tab-${tabs[index].key}'),
                label: tabs[index].section.title ?? '',
                selected: index == selected,
                onTap: () => _select(index),
              );
            },
          ),
        ),
        const SizedBox(height: AzmTokens.spaceSmMd),
        SizedBox(
          height: cardHeight,
          child: PageView.builder(
            key: const Key('home-goals-pager'),
            controller: _pages,
            padEnds: false,
            itemCount: tabs.length,
            onPageChanged: (index) => setState(() => _selected = index),
            itemBuilder: (context, index) {
              final tab = tabs[index];
              final tabTitle = tab.section.title ?? l10n.pi2PopularGoalsHeader;
              return Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: AzmTokens.spaceMd,
                ),
                child: Material(
                  key: Key('home-goals-card-${tab.key}'),
                  color: surfaces.card,
                  borderRadius: BorderRadius.circular(
                    AzmTokens.radiusCardLarge,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AzmTokens.spaceSmMd,
                      vertical: AzmTokens.spaceSm,
                    ),
                    child: Column(
                      children: <Widget>[
                        for (final entry in tab.entries.take(3))
                          SizedBox(
                            height: rowHeight,
                            child: _EntryRow(
                              key: Key('home-goals-row-${tab.key}-${entry.id}'),
                              entry: entry,
                              wellSize: wellSize,
                              trailing: true,
                            ),
                          ),
                        const Spacer(),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton(
                            key: Key('home-goals-more-${tab.key}'),
                            onPressed: () => openCuratedList(
                              context,
                              title: tabTitle,
                              query: (
                                surface: SectionSurface.home,
                                key: tab.key,
                                topic: null,
                              ),
                              keyName: 'home-goals-list',
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(l10n.rp2bChallengeMore),
                                const Icon(Icons.chevron_right, size: 20),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
