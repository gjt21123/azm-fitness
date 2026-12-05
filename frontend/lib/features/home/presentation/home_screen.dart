import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_scale.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/content_section.dart';
import '../../../core/models/enrollment.dart';
import '../../../core/models/free_workout.dart';
import '../../../core/models/metrics.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_card.dart';
import '../../../core/ui/azm_day_chip.dart';
import '../../../core/ui/azm_media_slot.dart';
import '../../../core/ui/azm_pill.dart';
import '../../../core/ui/azm_controls.dart';
import '../../../core/ui/azm_tab_page_header.dart';
import '../../../core/ui/azm_text.dart';
import '../../auth/application/session_controller.dart';
import '../../catalog/application/discover_sections.dart';
import '../../catalog/application/exercise_catalog_controller.dart';
import '../../custom_workouts/application/custom_workouts_controller.dart'
    show customWorkoutsEnabled;
import '../../catalog/presentation/discover_screen.dart'
    show discoverAreaLabel, discoverMediaFigure, discoverMeta;
import '../../catalog/presentation/free_workout_screens.dart'
    show freeWorkoutFocusLabel, freeWorkoutListingsProvider;
import '../../paywall/application/premium_providers.dart';
import '../../paywall/presentation/paywall_offer_card.dart';
import '../../programs/application/program_controller.dart';
import '../../programs/application/program_catalog.dart';
import '../../programs/application/program_ranking.dart';
import '../../programs/presentation/program_cards.dart';
import '../../programs/presentation/program_dates.dart';
import '../../programs/presentation/program_day_labels.dart';
import '../../programs/presentation/program_screens.dart'
    show
        forYouLabel,
        programDetailLocation,
        programFactsLine,
        programScheduleLocation;
import '../../progress/application/progress_controller.dart';
import '../../workout/application/active_workout_controller.dart';
import '../../workout/presentation/workout_labels.dart';
import '../../search/presentation/search_screen.dart';
import '../../workout/presentation/workout_screens.dart';
import '../application/home_curation.dart';
import 'home_curated_sections.dart';
import 'home_week.dart';
import 'launch_promo.dart';
import 'home_widget_sync.dart';
import 'streak_screen.dart';
import 'weekly_goal_editor.dart';

/// UI-04: Home / Train — RP2b (D-048) lays it out on the reference 1.8.0
/// training tab (`p002`–`p005`, `p065`, `p113`; dumps `ui/p002-home-top.xml`
/// and `ui/p065-home-bodyfocus-abs.xml`, dp = px × 160 / 476): the title
/// with the streak flame in a 56 dp header, the search entry, the
/// weekly-goal card (the "done/total" counter with the pencil to the
/// editor, seven day numbers), the challenge carousel with "More" (331 ×
/// 266 dp cards), and "Body focus": area tabs over the area's workouts by
/// level (CNT1). No `PRO` pill (D-044).
///
/// PF4 (PAR1-Q2, D-056): the reference's carousel sits right under the
/// goal, so AZM's own state cards follow it: today's programme day, rest
/// day, catch-up, programme updated, programme completed, the suggestion
/// and "no programme yet", then body focus. Only what needs the user now
/// stays above the carousel: the running or unsynced workout (resume,
/// offline replay) and the programme read's error card with retry. Under
/// body focus: the custom-workouts entry, the "Explore more" banner to
/// Discover (`p007`) and the "Tell us what you want" footer.
///
/// PI2a (RFC-0009 §B.4, §C.3.4): under body focus, the reference's order
/// from `p003`–`p007`: the quick chips, the custom-workouts entry,
/// "Recommended", "Just for you", "Stretch & warm up" and "Popular goals",
/// each from `content_sections` and hidden when it has nothing visible;
/// then "Explore more" and the footer. The launch promo (`p001`) offers
/// Discover's featured workout. The carousel's first card follows
/// onboarding's rule over the same read (ONB2-F05).
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schedule = ref.watch(programScheduleProvider);
    final workout = ref.watch(activeWorkoutControllerProvider);
    final curation = ref.watch(homeCuratedSectionsProvider);

    return Scaffold(
      body: SafeArea(
        // WID1: keeps the home-screen widgets' snapshot current and opens
        // the streak screen for a streak-widget tap.
        child: HomeWidgetSync(
          child: LaunchPromoTrigger(
            child: Column(
              children: <Widget>[
                // DR18: p003–p005/p130–p131 keep title and flame above
                // the scrolling content. Natural height also fits large text.
                const _HomeHeader(),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () async {
                      ref.invalidate(activeEnrollmentProvider);
                      ref.invalidate(metricsWeeklyGoalProvider);
                      ref.invalidate(metricsProgramProgressProvider);
                      ref.invalidate(sessionHistoryProvider);
                      ref.invalidate(currentStreakProvider);
                      ref.invalidate(programListingsProvider);
                      ref.invalidate(homeSectionsProvider);
                      ref.invalidate(homeForYouPickProvider);
                      ref.invalidate(curatedSectionsProvider);
                      ref.invalidate(
                        freeWorkoutListingsProvider(
                          ref.read(activeContentLocaleProvider),
                        ),
                      );
                    },
                    child: ListView(
                      key: const Key('home'),
                      padding: const EdgeInsets.only(bottom: AzmTokens.spaceMd),
                      children: <Widget>[
                        // 1.8.0 `p002`: the search entry under the title.
                        _Inset(
                          child: Padding(
                            padding: const EdgeInsets.only(
                              bottom: AzmTokens.spaceMd,
                            ),
                            child: AzmSearchField(
                              key: const Key('home-search'),
                              hint: AppL10n.of(context).rp2bSearchHint,
                              onTap: () => openSearchScreen(context),
                            ),
                          ),
                        ),
                        // ADR-0009 §5 rule 4: the end-of-onboarding soft offer (SP1b);
                        // hidden while free access holds (D-044).
                        const _Inset(child: PaywallHomeOffer()),
                        // DEF-15: the goal is the profile's, not the program's, so it
                        // shows with or without an enrollment.
                        const _Inset(child: _WeeklyGoalCard()),
                        if (workout != null)
                          _Inset(child: _WorkoutCard(workout: workout)),
                        if (schedule.hasError && !schedule.hasValue)
                          _Inset(
                            child: _HomeError(
                              error: schedule.error,
                              onRetry: () =>
                                  ref.invalidate(activeEnrollmentProvider),
                            ),
                          ),
                        const _ChallengeSection(),
                        // PAR1-Q2: AZM's programme state cards below the carousel.
                        // DR4 (D-060 Q8): with no enrolment, the suggestion goes
                        // below body focus, so body focus follows the carousel as
                        // in the reference (`p002`).
                        if (!schedule.hasError || schedule.hasValue)
                          if (schedule.isLoading && !schedule.hasValue)
                            const _Inset(
                              key: Key('home-state-cards'),
                              child: Padding(
                                padding: EdgeInsets.all(AzmTokens.spaceLg),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              ),
                            )
                          else if (schedule.value != null)
                            _Inset(
                              key: const Key('home-state-cards'),
                              child: _TodayCard(
                                schedule: schedule.value!,
                                workout: workout,
                              ),
                            ),
                        const _BodyFocusSection(),
                        if ((!schedule.hasError || schedule.hasValue) &&
                            !(schedule.isLoading && !schedule.hasValue) &&
                            schedule.value == null)
                          const _Inset(
                            key: Key('home-state-cards'),
                            child: Padding(
                              padding: EdgeInsets.only(top: AzmTokens.spaceLg),
                              child: _NoEnrollmentSection(),
                            ),
                          ),
                        // PI2a (`p003`, `p004`): the quick chips (built in).
                        const HomeQuickChips(),
                        // CW1b (RFC-0008 §D.1): the `p077` entry to custom workouts.
                        if (customWorkoutsEnabled)
                          const _Inset(child: _CustomWorkoutsCard()),
                        if (curation.recommended case final section?)
                          HomeRecommendedCard(section: section),
                        if (curation.justForYou case final section?)
                          HomeRowsSection(
                            section: section,
                            keyName: 'home-for-you',
                          ),
                        if (curation.stretchWarmUp case final section?)
                          HomeStretchSection(section: section),
                        if (curation.popularGoals case final section?)
                          HomePopularGoalsSection(section: section),
                        const _Inset(child: _ExploreMoreBanner()),
                        const SizedBox(height: AzmTokens.spaceLg),
                        const TellUsFooter(key: Key('home-tell-us')),
                        const SizedBox(height: AzmTokens.spaceMd),
                      ],
                    ),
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

/// The reference's 16 dp side margin.
class _Inset extends StatelessWidget {
  const _Inset({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AzmTokens.spaceMd),
    child: child,
  );
}

/// Content-relative header (1.8.0 `p002`, dump `ui/p002-home-top.xml`): the title
/// (`tabTitle`, 21 bold; DR4) at the reading start and the streak flame at the end, the
/// count in white in the flame once a streak runs (`p113`); the flame opens
/// the streak screen (`p011`). No `PRO` pill (D-044). English shows the
/// title in capitals (`p129`, PF4); screen readers hear the normal case.
class _HomeHeader extends ConsumerWidget {
  const _HomeHeader() : super(key: const Key('home-header'));

  // All six assigned dumps separate a top strip ending at y138 from the
  // body at y322. These are header dimensions, not an OS/status-bar inset.
  static const _referenceDensity = 476 / 160;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final count = ref.watch(currentStreakProvider).valueOrNull?.streakDays ?? 0;
    final targetSide = context.azmDp(
      152 / _referenceDensity,
      floor: AzmTokens.minTapTarget,
    );
    return Padding(
      // p002/p130: target y154..306, body y322; title/target share y230.
      // Padding also surrounds naturally wrapped large text.
      padding: EdgeInsetsDirectional.fromSTEB(
        context.azmDp(48 / _referenceDensity),
        context.azmDp(16 / _referenceDensity),
        context.azmDp(29 / _referenceDensity),
        context.azmDp(16 / _referenceDensity),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                Localizations.localeOf(context).languageCode == 'en'
                    ? l10n.homeHeaderTitle.toUpperCase()
                    : l10n.homeHeaderTitle,
                semanticsLabel: l10n.homeHeaderTitle,
                // DR1-F01: the tab title role (21), as «اكتشف» (p065).
                style: theme.textTheme.tabTitle,
              ),
            ),
          ),
          SizedBox(width: context.azmDp(44 / _referenceDensity)),
          IconButton(
            key: const Key('home-streak'),
            style: IconButton.styleFrom(
              fixedSize: Size.square(targetSide),
              padding: EdgeInsets.zero,
            ),
            tooltip: l10n.rp2bStreakTooltip(count),
            onPressed: () => openStreakScreen(context),
            icon: SizedBox(
              width: 32,
              height: 36,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  // p002/p130: the painted flame fills 68 by 91 physical
                  // pixels inside its 152 px target at 2.975 px/dp. Center
                  // the asymmetric Material glyph without moving the count.
                  Transform.translate(
                    offset: const Offset(-2, 1.8),
                    child: Transform.scale(
                      scaleX: 68 / 72,
                      scaleY: 90.5 / 80,
                      child: Icon(
                        Icons.local_fire_department,
                        size: 36,
                        color: count > 0 ? AzmTokens.danger : AzmTokens.warning,
                      ),
                    ),
                  ),
                  if (count > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 9),
                      // The Material flame has a transparent center. Give
                      // the white numeral a continuous red ground that can
                      // grow with two-digit counts and accessibility text.
                      child: Container(
                        key: const Key('home-streak-count-ground'),
                        constraints: const BoxConstraints(
                          minWidth: 18,
                          minHeight: 18,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 3,
                        ),
                        decoration: const BoxDecoration(
                          color: AzmTokens.danger,
                          borderRadius: BorderRadius.all(Radius.circular(9)),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '$count',
                            key: const Key('home-streak-count'),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AzmTokens.surface,
                              fontWeight: FontWeight.w800,
                              height: 1,
                            ),
                          ),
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
  }
}

/// Weekly goal card (1.8.0 `p002`/`p113`, 379 × 122 dp). DEF-15/QA-28: the
/// goal is `profiles.training_days_per_week` and the progress is the
/// distinct days with a completed session this week across **every**
/// enrollment — `metrics_weekly_goal`, whose week starts on
/// `profiles.week_starts_on` (metrics 1.2.0, BEP1c), or the history the app
/// holds while a first day kept on this device is not copied up yet and the
/// two weeks differ. It shows whenever the goal is set,
/// enrolled or not, and hides (rather than guessing) while the view has not
/// answered or when the profile has no goal.
///
/// The seven day numbers run from the week's first day: a day with a
/// completed session is the blue check, today the accent figure in the
/// light ring, days gone black and days to come grey. 1.8.0 dropped the
/// coach line under them. The pencil opens the full-screen editor (`p009`).
class _WeeklyGoalCard extends ConsumerWidget {
  const _WeeklyGoalCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final goal = ref.watch(metricsWeeklyGoalProvider).valueOrNull;
    final target = goal?.weeklyGoalTarget;
    final serverWeekStart = goal == null
        ? null
        : ProgramSchedule.parseDate(goal.weekStart);
    if (goal == null || target == null || serverWeekStart == null) {
      return const SizedBox.shrink();
    }

    final today = ref.watch(todayProvider);
    final week = homeWeekGoal(
      goal: goal,
      history: homeHistory(ref),
      today: today,
      firstWeekday: ref.watch(homeFirstWeekdayProvider),
    );
    final dates = week.dates;
    final completed = week.completed;
    final completedDates = week.completedDates;

    return AzmCard(
      key: const Key('home-weekly-goal'),
      margin: const EdgeInsets.only(bottom: AzmTokens.spaceLg),
      padding: const EdgeInsets.fromLTRB(
        AzmTokens.spaceMd,
        15,
        AzmTokens.spaceMd,
        AzmTokens.spaceMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.homeWeeklyGoalTitle,
                  style: theme.textTheme.titleLarge,
                ),
              ),
              Text.rich(
                TextSpan(
                  children: <InlineSpan>[
                    TextSpan(
                      text: '$completed',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: context.azmSurfaces.accent,
                      ),
                    ),
                    TextSpan(
                      text: '/$target',
                      style: theme.textTheme.titleMedium,
                    ),
                  ],
                ),
                semanticsLabel: l10n.homeWeeklyGoalCounter(completed, target),
              ),
              IconButton(
                key: const Key('home-weekly-goal-edit'),
                tooltip: l10n.rp2HomeEditGoal,
                iconSize: 18,
                color: context.azmSurfaces.mutedText,
                icon: const Icon(Icons.edit),
                onPressed: () => openWeeklyGoalEditor(context),
              ),
            ],
          ),
          const SizedBox(height: AzmTokens.spaceXs),
          // Seven equal cells: the 38 dp circles fit a 360 dp phone, where
          // seven 48 dp targets would not (the circles are not tappable
          // here, so no target is lost).
          Row(
            children: <Widget>[
              for (final date in dates)
                Expanded(
                  child: AzmDayChip(
                    key: Key('home-weekly-goal-day-${formatIsoDate(date)}'),
                    day: date.day,
                    ringToday: true,
                    state: _stateOf(date, today, completedDates),
                    semanticLabel: <String>[
                      formatLongDate(context, date),
                      _stateLabel(l10n, _stateOf(date, today, completedDates)),
                    ].join(' · '),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  static AzmDayState _stateOf(
    DateTime date,
    DateTime today,
    Set<String> completedDates,
  ) {
    if (completedDates.contains(formatIsoDate(date))) return AzmDayState.done;
    if (_sameDay(date, today)) return AzmDayState.today;
    return date.isBefore(today) ? AzmDayState.past : AzmDayState.upcoming;
  }

  static String _stateLabel(AppL10n l10n, AzmDayState state) => switch (state) {
    AzmDayState.done => l10n.scheduleDayCompleted,
    AzmDayState.today => l10n.scheduleDayToday,
    AzmDayState.past => l10n.rp2HomeDayPast,
    AzmDayState.upcoming => l10n.scheduleDayUpcoming,
  };
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// The challenge carousel (1.8.0 `p002`): the section title "Challenge"
/// (PF4) with "More ›"
/// at the end (→ the challenge list, `p016`), then the programme families
/// as 331 × 266 dp cards, 8 dp apart, starting 16 dp in, the next card
/// peeking (the card is the screen width less 80 dp). CL1b (RFC-0009 §B.4,
/// §C.3.4): one card per family (the level matching the profile, else the
/// easiest; the enrolled level when following it), the "for you" card first,
/// then the order of the `home-challenges` section, or the catalog's
/// `sort_order` when the section is absent or its read fails.
class _ChallengeSection extends ConsumerWidget {
  const _ChallengeSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final families = ref.watch(programFamiliesProvider);
    // ONB2-F05: onboarding's rule over the same listing read.
    final forYou = ref.watch(homeForYouPickProvider).valueOrNull;
    final sections =
        ref.watch(homeSectionsProvider).valueOrNull ?? SectionSet.empty;
    final profile = ref.watch(
      sessionControllerProvider.select((session) => session.profile),
    );
    final enrolledId = ref
        .watch(activeEnrollmentProvider)
        .valueOrNull
        ?.release
        .id;
    // QA-12: the card's action is a real 48 dp button; the card grows with
    // the text scale so the button never clips at 200 %.
    final width = MediaQuery.sizeOf(context).width;
    final cardWidth = (width - 80).clamp(240.0, 420.0);
    return families.when(
      loading: () => const SizedBox(
        height: 266,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, _) => const SizedBox.shrink(),
      data: (all) {
        final cards = challengeCards(
          families: all,
          forYou: forYou,
          profile: profile,
          order: sectionProgramOrder(sections, homeChallengesSectionKey),
          enrolledReleaseId: enrolledId,
        );
        if (cards.isEmpty) return const SizedBox.shrink();
        final cardHeight = programChallengeCardHeight(
          context,
          cardWidth: cardWidth,
          personalTitles: cards
              .where(
                (row) =>
                    (row.forYou?.personalised ?? false) &&
                    row.listing.release.translations.isNotEmpty,
              )
              .map((row) => row.listing.release.translations.first.title),
          ordinaryTitles: cards
              .where(
                (row) =>
                    !(row.forYou?.personalised ?? false) &&
                    row.listing.release.translations.isNotEmpty,
              )
              .map((row) => row.listing.release.translations.first.title),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _Inset(
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        l10n.pf4ChallengeTitle,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                  TextButton(
                    key: const Key('home-challenges-more'),
                    onPressed: () =>
                        context.push(AzmRoutes.homeChallengesLocation),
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
            // DR2-F01: the list gives the card's image layer its
            // break-out room above the cards, inside the list's clip.
            SizedBox(
              height: cardHeight + ProgramChallengeCard.breakOut + 8,
              child: ListView.separated(
                key: const Key('home-challenges'),
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsetsDirectional.only(
                  start: AzmTokens.spaceMd,
                  end: AzmTokens.spaceMd,
                  top: ProgramChallengeCard.breakOut + 8,
                ),
                itemCount: cards.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: AzmTokens.spaceSm),
                itemBuilder: (context, index) => SizedBox(
                  width: cardWidth,
                  child: ProgramChallengeCard(
                    release: cards[index].listing.release,
                    forYouLabel: cards[index].forYou == null
                        ? null
                        : forYouLabel(l10n, cards[index].forYou!),
                    suitsYou: cards[index].suitsYou,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AzmTokens.spaceLg),
          ],
        );
      },
    );
  }
}

/// One body-focus tab: a CNT1 area (from the frozen slug, RP4-D08), or a
/// focus value when the content carries no areas (RP4's Discover rule).
class _FocusGroup {
  const _FocusGroup({
    required this.key,
    required this.label,
    required this.rows,
  });

  final String key;
  final String label;
  final List<FreeWorkoutListing> rows;
}

/// "Body focus" (1.8.0 `p065`–`p071`, dump `ui/p065-home-bodyfocus-abs
/// .xml`; D-048 REA2-Q2): the section title, the area tabs (40 dp pills
/// 9 dp apart; the selected one outlined in blue on its tint, the others
/// the chip grey with the chip's text grey), then the area's workouts by level as 133 dp rows: the
/// 96 dp image well at the start (AZM's glyph), the title (17 bold),
/// "N min", the level's bolts and "Last time: date" once done, the hairline
/// between rows. Only areas with content get a tab (CL1b: the seven of
/// RFC-0009 §B.2 once content v2 is listed). A tap opens the free-workout preview. While Premium surfaces show
/// (D-044 off), a Premium row is left out here; Discover owns its lock.
class _BodyFocusSection extends ConsumerStatefulWidget {
  const _BodyFocusSection();

  @override
  ConsumerState<_BodyFocusSection> createState() => _BodyFocusSectionState();
}

class _BodyFocusSectionState extends ConsumerState<_BodyFocusSection> {
  String? _selected;

  /// PF4 (`p065`): the reference's tab order (abs, arm, forearm, chest,
  /// legs, glutes, back & shoulders). CL1b: all seven `workout_area` values
  /// (RFC-0009 §B.2); the built-in order when the `home-body-focus` section
  /// is absent (§C.3.4).
  static const List<DiscoverArea> fallbackAreaOrder = <DiscoverArea>[
    DiscoverArea.abs,
    DiscoverArea.arm,
    DiscoverArea.forearm,
    DiscoverArea.chest,
    DiscoverArea.leg,
    DiscoverArea.glute,
    DiscoverArea.shoulderBack,
  ];

  static const List<ExerciseDifficulty> _levels = <ExerciseDifficulty>[
    ExerciseDifficulty.beginner,
    ExerciseDifficulty.intermediate,
    ExerciseDifficulty.advanced,
  ];

  List<_FocusGroup> _groups(
    AppL10n l10n,
    List<FreeWorkoutListing> rows,
    List<DiscoverArea> areaOrder,
  ) {
    int order(FreeWorkoutListing a, FreeWorkoutListing b) {
      final byLevel = _levels
          .indexOf(a.difficulty)
          .compareTo(_levels.indexOf(b.difficulty));
      return byLevel != 0 ? byLevel : a.sortOrder.compareTo(b.sortOrder);
    }

    final byArea = <DiscoverArea, List<FreeWorkoutListing>>{};
    for (final row in rows) {
      final area = DiscoverArea.of(row);
      if (area != null) byArea.putIfAbsent(area, () => []).add(row);
    }
    if (byArea.isNotEmpty) {
      return <_FocusGroup>[
        for (final area in areaOrder)
          if (byArea[area] case final List<FreeWorkoutListing> list)
            _FocusGroup(
              key: 'area-${area.name}',
              label: discoverAreaLabel(l10n, area),
              rows: list..sort(order),
            ),
      ];
    }
    final byFocus = <WorkoutFocus, List<FreeWorkoutListing>>{};
    for (final row in rows) {
      if (row.focus != WorkoutFocus.unknown) {
        byFocus.putIfAbsent(row.focus, () => []).add(row);
      }
    }
    return <_FocusGroup>[
      for (final focus in WorkoutFocus.values)
        if (byFocus[focus] case final List<FreeWorkoutListing> list)
          _FocusGroup(
            key: 'focus-${focus.name}',
            label: freeWorkoutFocusLabel(l10n, focus),
            rows: list..sort(order),
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final locale = ref.watch(activeContentLocaleProvider);
    final listings = ref.watch(freeWorkoutListingsProvider(locale));
    final premiumVisible = ref.watch(premiumSurfacesVisibleProvider);
    final lastDone = lastCompletedByRelease(homeHistory(ref));

    Widget content;
    List<_FocusGroup> groups = const <_FocusGroup>[];
    if (listings.isLoading && !listings.hasValue) {
      content = const Padding(
        padding: EdgeInsets.all(AzmTokens.spaceLg),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (listings.hasError && !listings.hasValue) {
      final failure = listings.error is AzmFailure
          ? listings.error! as AzmFailure
          : const AzmFailure(kind: AzmErrorKind.unknown);
      content = AzmCard(
        key: const Key('home-levels-error'),
        child: Row(
          children: <Widget>[
            Icon(
              failure.kind == AzmErrorKind.network
                  ? Icons.cloud_off_outlined
                  : Icons.error_outline,
              color: context.azmSurfaces.mutedText,
            ),
            const SizedBox(width: AzmTokens.spaceSm),
            Expanded(child: Text(failure.localizedMessage(l10n))),
            TextButton(
              onPressed: () =>
                  ref.invalidate(freeWorkoutListingsProvider(locale)),
              child: Text(l10n.actionRetry),
            ),
          ],
        ),
      );
    } else {
      groups = _groups(
        l10n,
        <FreeWorkoutListing>[
          for (final row
              in listings.valueOrNull ?? const <FreeWorkoutListing>[])
            if (!(premiumVisible && row.isPremium)) row,
        ],
        homeBodyFocusOrder(
          ref.watch(homeSectionsProvider).valueOrNull ?? SectionSet.empty,
        ),
      );
      final selected = groups
          .where((group) => group.key == _selected)
          .firstOrNull;
      final group = selected ?? groups.firstOrNull;
      final groupIndex = group == null ? -1 : groups.indexOf(group);
      content = group == null
          ? Padding(
              key: const Key('home-levels-empty'),
              padding: const EdgeInsets.symmetric(vertical: AzmTokens.spaceMd),
              child: Text(
                l10n.rp2HomeLevelEmpty,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: context.azmSurfaces.mutedText),
              ),
            )
          : _SwipePager(
              key: const Key('home-levels-pager'),
              onNext: groupIndex + 1 < groups.length
                  ? () => setState(() => _selected = groups[groupIndex + 1].key)
                  : null,
              onPrevious: groupIndex > 0
                  ? () => setState(() => _selected = groups[groupIndex - 1].key)
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final (index, row) in group.rows.indexed) ...<Widget>[
                    if (index > 0)
                      Divider(
                        height: 1,
                        indent: 112,
                        color: context.azmSurfaces.divider,
                      ),
                    _BodyFocusRow(
                      listing: row,
                      lastDone:
                          lastDone[row.workoutId] ??
                          lastDone[row.workoutReleaseId],
                    ),
                  ],
                ],
              ),
            );
    }
    final current =
        groups.where((group) => group.key == _selected).firstOrNull ??
        groups.firstOrNull;

    return Column(
      key: const Key('home-levels'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Inset(
          child: Semantics(
            header: true,
            child: Text(
              l10n.rp2bBodyFocus,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
        ),
        if (groups.length > 1)
          SizedBox(
            // DR4 (DR1-F01): `AzmSelectPill`, 32 dp drawn in a 48 dp target
            // (p065's 31 dp pills), grown with the text scale.
            height:
                48 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0),
            child: ListView.separated(
              key: const Key('home-area-tabs'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AzmTokens.spaceMd,
              ),
              itemCount: groups.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: AzmTokens.selectPillGap),
              itemBuilder: (context, index) => AzmSelectPill(
                key: Key('home-${groups[index].key}-tab'),
                label: groups[index].label,
                selected: groups[index].key == current?.key,
                onTap: () => setState(() => _selected = groups[index].key),
              ),
            ),
          )
        else
          const SizedBox(height: AzmTokens.spaceSm),
        _Inset(child: content),
      ],
    );
  }
}

/// CL1b (RFC-0009 §C.3.4): the body-focus tab order from the
/// `home-body-focus` section's `workout_area` items, each area once; areas
/// the section leaves out follow in the built-in order, so a new area never
/// disappears. The built-in order alone when the section is absent.
List<DiscoverArea> homeBodyFocusOrder(SectionSet sections) {
  final section = sections.byKey(homeBodyFocusSectionKey);
  final named = <DiscoverArea>[
    for (final item in section?.items ?? const <ContentSectionItem>[])
      ?DiscoverArea.values
          .where((area) => area.workoutArea == item.workoutArea)
          .firstOrNull,
  ];
  return <DiscoverArea>{
    ...named,
    ..._BodyFocusSectionState.fallbackAreaOrder,
  }.toList(growable: false);
}

/// PF4 (`p065`): body focus pages between areas with a horizontal swipe,
/// as the reference's pager does: a fling toward the reading start shows
/// the next area (right to left in English, left to right in Arabic). The
/// tabs stay the accessible way to change area; the reference's peek of the
/// next page is not drawn (the rows' height varies with the text scale).
class _SwipePager extends StatelessWidget {
  const _SwipePager({
    required this.child,
    required this.onNext,
    required this.onPrevious,
    super.key,
  });

  final Widget child;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity.abs() < 200) return;
        final towardStart = rtl ? velocity > 0 : velocity < 0;
        (towardStart ? onNext : onPrevious)?.call();
      },
      child: AnimatedSwitcher(duration: AzmTokens.shortMotion, child: child),
    );
  }
}

/// A `p065` row: the 96 dp image well (radius 12, AZM's dark gradient and
/// area glyph, no reference photo), the title, "N min · N exercises" (the
/// count since data-access 1.5.0, BEP1c), the level's three bolts (accent for the
/// level, grey after it) and "Last time: date" on its grey tag.
class _BodyFocusRow extends StatelessWidget {
  const _BodyFocusRow({required this.listing, required this.lastDone});

  final FreeWorkoutListing listing;
  final DateTime? lastDone;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final level = switch (listing.difficulty) {
      ExerciseDifficulty.intermediate => 2,
      ExerciseDifficulty.advanced => 3,
      _ => 1,
    };
    final last = lastDone == null
        ? null
        : l10n.rp2bBodyFocusLastTime(
            (DateFormat.MMMd(
              Localizations.localeOf(context).toLanguageTag(),
            )..useNativeDigits = false).format(lastDone!),
          );
    final area = DiscoverArea.of(listing);
    return Semantics(
      container: true,
      button: true,
      label: <String>[
        l10n.ux2FreeWorkoutRowSemantics(
          listing.title,
          discoverMeta(l10n, listing),
        ),
        ?last,
      ].join(' · '),
      excludeSemantics: true,
      onTap: () => _open(context),
      child: InkWell(
        key: Key('home-level-workout-${listing.slug}'),
        onTap: () => _open(context),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 133),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AzmTokens.spaceMd),
            child: Row(
              children: <Widget>[
                // DR2 (p003): the light media slot with the area figure.
                SizedBox.square(
                  dimension: 96,
                  child: AzmMediaSlot(
                    mediaKey: AzmMediaKey.workout(listing.workoutReleaseId),
                    figure: discoverMediaFigure(
                      focus: listing.focus,
                      area: area,
                    ),
                    borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
                  ),
                ),
                const SizedBox(width: AzmTokens.spaceMd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        listing.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: AzmTokens.spaceXs),
                      Text(
                        <String>[
                          l10n.rp2HomeWorkoutMeta(listing.minutes),
                          if (listing.exerciseCount case final count?
                              when count > 0)
                            l10n.workoutExerciseCount(count),
                        ].join(' · '),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: surfaces.mutedText,
                        ),
                      ),
                      const SizedBox(height: AzmTokens.spaceSm),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          for (var bolt = 1; bolt <= 3; bolt++)
                            Icon(
                              Icons.bolt,
                              size: 18,
                              color: bolt <= level
                                  ? surfaces.accent
                                  : surfaces.chipFill,
                            ),
                        ],
                      ),
                      if (last != null) ...<Widget>[
                        const SizedBox(height: AzmTokens.spaceSm),
                        Container(
                          key: Key('home-level-last-${listing.slug}'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AzmTokens.spaceSm,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: surfaces.surfaceMuted,
                            borderRadius: BorderRadius.circular(
                              AzmTokens.radiusControl,
                            ),
                          ),
                          child: Text(
                            last,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: surfaces.mutedText,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _open(BuildContext context) => context.push(
    AzmRoutes.freeWorkoutPreviewLocation(listing.workoutReleaseId),
  );
}

/// Home with no active enrollment (QA-10, QA-27). In order:
///
/// 1. DEF-15 — when the caller's most recent enrollment is `completed`, a
///    congratulation card whose action is "choose your next program".
/// 2. DEF-14 / D-026 — when the caller has onboarded, the best-ranked
///    program (`rankPrograms`) as a "suggested program" card instead of
///    "no program yet". After a completion, the program just finished is not
///    suggested again while another one exists.
/// 3. Otherwise (no programs, or the list failed) the original
///    "no program yet" card, which still leads to the catalog.
/// 4. RFC-0003 §3.4 (UX1) — under any of them, a secondary "or try a free
///    workout" link to Discover's free-workout list.
class _NoEnrollmentSection extends ConsumerWidget {
  const _NoEnrollmentSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final progress = ref.watch(metricsProgramProgressProvider);
    final ranked = ref.watch(rankedProgramsProvider);
    final onboarded = ref.watch(
      sessionControllerProvider.select((session) => session.isOnboarded),
    );
    if (progress.isLoading || ranked.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(AzmTokens.spaceLg),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final latest = _mostRecent(
      progress.valueOrNull ?? const <MetricsProgramProgress>[],
    );
    final completed = latest?.enrollmentStatus == EnrollmentStatus.completed
        ? latest
        : null;
    final programs = ranked.valueOrNull ?? const <RankedProgram>[];
    RankedProgram? suggestion;
    if (onboarded) {
      for (final candidate in programs) {
        if (candidate.release.id != completed?.programReleaseId) {
          suggestion = candidate;
          break;
        }
      }
      suggestion ??= programs.isEmpty ? null : programs.first;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (completed != null)
          _HomeCard(
            key: const Key('home-program-completed'),
            icon: Icons.emoji_events_outlined,
            title: l10n.homeProgramCompletedTitle,
            body: l10n.homeProgramCompletedBody,
            actionLabel: l10n.actionChooseNextProgram,
            onAction: () => context.go(AzmRoutes.programsPath),
          ),
        if (suggestion != null)
          _SuggestedProgramCard(program: suggestion)
        else if (completed == null)
          _HomeCard(
            key: const Key('home-no-enrollment'),
            icon: Icons.list_alt_outlined,
            title: l10n.homeNoEnrollmentTitle,
            body: l10n.homeNoEnrollmentBody,
            actionLabel: l10n.actionBrowsePrograms,
            onAction: () => context.go(AzmRoutes.programsPath),
          ),
        // RFC-0003 §3.4 (UX1): a secondary way to train without enrolling,
        // under whichever card leads to a programme.
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const Key('home-try-free-workout'),
            onPressed: () => context.goNamed(AzmRoutes.freeWorkoutsName),
            icon: const Icon(Icons.fitness_center),
            label: Text(l10n.ux1HomeTryFreeWorkout),
          ),
        ),
        const SizedBox(height: AzmTokens.spaceSm),
      ],
    );
  }

  /// The enrollment that ended or started last: an ended one by its end
  /// instant, an active one by its start date.
  static MetricsProgramProgress? _mostRecent(
    List<MetricsProgramProgress> rows,
  ) {
    MetricsProgramProgress? best;
    DateTime? bestAt;
    for (final row in rows) {
      final at =
          row.completedAt ??
          row.abandonedAt ??
          ProgramSchedule.parseDate(row.startedOn);
      if (at == null) continue;
      if (bestAt == null || at.isAfter(bestAt)) {
        best = row;
        bestAt = at;
      }
    }
    return best;
  }
}

/// "برنامج مقترح / Suggested program" (DEF-14): the top-ranked program's
/// title, weeks and sessions per week, a "suits you" tag when it matches,
/// and one action to its plan, where the caller decides to start it.
class _SuggestedProgramCard extends StatelessWidget {
  const _SuggestedProgramCard({required this.program});

  final RankedProgram program;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final release = program.release;
    final title = release.translations.isEmpty
        ? l10n.screenProgramDetail
        : release.translations.first.title;
    final surfaces = context.azmSurfaces;
    return AzmCard(
      key: const Key('home-suggested-program'),
      margin: const EdgeInsets.only(bottom: AzmTokens.spaceSmMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l10n.homeSuggestedProgramTitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: surfaces.mutedText,
            ),
          ),
          const SizedBox(height: AzmTokens.spaceXs),
          Text(title, style: theme.textTheme.titleLarge),
          const SizedBox(height: AzmTokens.spaceXs),
          // The tag sits with the facts, not in the header row: at 200 % a
          // shared row broke "Suggested program" in the middle of a word.
          Wrap(
            spacing: AzmTokens.spaceSm,
            runSpacing: AzmTokens.spaceXs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                programFactsLine(l10n, release),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: surfaces.mutedText,
                ),
              ),
              if (program.suitsYou) AzmPill(label: l10n.programSuitsYou),
            ],
          ),
          const SizedBox(height: AzmTokens.spaceMd),
          AzmPrimaryButton(
            key: const Key('home-suggested-program-open'),
            label: l10n.actionViewProgram,
            onPressed: () => context.go(programDetailLocation(release.id)),
          ),
        ],
      ),
    );
  }
}

class _WorkoutCard extends ConsumerWidget {
  const _WorkoutCard({required this.workout});

  final ActiveWorkout workout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    if (workout.isRunning) {
      // RFC-0003 §4.5: a free workout has no programme day; name the workout.
      final freeTitle = workout.session.isFree ? workout.plan.title : null;
      return _HomeCard(
        key: const Key('home-active-workout'),
        icon: Icons.play_circle_outline,
        title: l10n.homeActiveWorkoutTitle,
        body: freeTitle == null || freeTitle.isEmpty
            ? l10n.homeActiveWorkoutBody
            : l10n.freeWorkoutPlayerHomeResumeBody(freeTitle),
        actionLabel: l10n.actionResumeWorkout,
        onAction: () => context.go(workoutPlayerLocation),
      );
    }
    return _HomeCard(
      key: const Key('home-pending-sync'),
      icon: Icons.cloud_upload_outlined,
      title: l10n.homePendingSyncTitle,
      body: workout.session.hasUnsyncedWork
          ? l10n.homePendingSyncBody
          : l10n.summarySyncedBody,
      actionLabel: l10n.screenWorkoutSummary,
      onAction: () => context.go(workoutSummaryLocation),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.schedule, required this.workout});

  final ProgramSchedule schedule;
  final ActiveWorkout? workout;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final release = schedule.enrollment.release;
    final title = release.translations.isEmpty
        ? l10n.screenProgramDetail
        : release.translations.first.title;
    // RFC-0010 §E.3 (PRG2): the card opens the frontier, the first day
    // without a completed session; the calendar gates nothing, so there is
    // no rest day or catch-up here any more.
    final next = schedule.frontierDay;

    // QA-33: the bottom "view schedule" link is dropped when the card above
    // already offers exactly that, so Home never shows two identical buttons.
    var bodyOpensSchedule = true;
    Widget body;
    if (schedule.allCompleted) {
      bodyOpensSchedule = false;
      body = _HomeCard(
        key: const Key('home-program-completed'),
        icon: Icons.emoji_events_outlined,
        title: l10n.homeProgramCompletedTitle,
        body: l10n.homeProgramCompletedBody,
        actionLabel: l10n.actionChooseNextProgram,
        onAction: () => context.go(AzmRoutes.programsPath),
      );
    } else if (next == null) {
      // A plan with no training days: only the map has something to say.
      body = _HomeCard(
        key: const Key('home-program-empty'),
        icon: Icons.calendar_month,
        title: l10n.homeTodayWorkoutTitle,
        body: l10n.scheduleEmpty,
        actionLabel: l10n.actionViewSchedule,
        onAction: () => context.go(programScheduleLocation(release.id)),
      );
    } else {
      final blocked = workout != null;
      bodyOpensSchedule = blocked;
      // DR6-F01 (RFC-0011 §E.2): the day's ordinal, as the map numbers it.
      final number = programDayOrdinal(next.day);
      // DEF-13: the workout's name, duration and exercise count, after the
      // day's place in the plan.
      final dayLine = <String>[
        l10n.prg2HomeNextDay(number, programDayTitle(l10n, next.day)),
        ...programDayWorkoutFacts(l10n, next.day),
      ].join(' · ');
      body = _HomeCard(
        // A day done today keeps its own key and line; the next day is
        // still offered at once (§E.1: two days may share a date).
        key: Key(
          schedule.completedToday ? 'home-today-done' : 'home-today-workout',
        ),
        icon: schedule.completedToday
            ? Icons.check_circle_outline
            : Icons.fitness_center,
        title: l10n.homeTodayWorkoutTitle,
        body: schedule.completedToday
            ? '${l10n.homeTodayWorkoutDone} $dayLine'
            : dayLine,
        actionLabel: blocked
            ? l10n.actionViewSchedule
            : l10n.actionStartWorkout,
        onAction: () => context.go(
          blocked
              ? programScheduleLocation(release.id)
              : workoutPreviewLocation(next.day.id),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AzmTokens.spaceXs),
        Text(
          l10n.homeProgress(schedule.completedCount, schedule.days.length),
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: context.azmSurfaces.mutedText),
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        // The pinned release was superseded after enrollment: it keeps
        // serving this enrollment (S14-D06), so the user is told and never
        // asked to re-enroll.
        if (release.isRetired)
          _HomeCard(
            key: const Key('home-program-updated'),
            icon: Icons.new_releases_outlined,
            title: l10n.programUpdatedTitle,
            body: l10n.programUpdatedBody,
            actionLabel: l10n.actionViewSchedule,
            onAction: () => context.go(programScheduleLocation(release.id)),
          ),
        body,
        if (!bodyOpensSchedule)
          TextButton.icon(
            onPressed: () => context.go(programScheduleLocation(release.id)),
            icon: const Icon(Icons.calendar_month),
            label: Text(l10n.actionViewSchedule),
          ),
        const SizedBox(height: AzmTokens.spaceSm),
      ],
    );
  }
}

/// CW1b (RFC-0008 §D.1): «أنشئ خطتك الخاصة» opens Custom workouts. DR4
/// (`p004`, dump `ui/p004-home-scroll2.xml`): a section title, then the
/// reference's blue hero: 184 dp on the primary gradient, radius 18, the
/// title in white (28 bold, two lines) at the start with the white "Go"
/// pill under it, and a frosted pencil tile at the end. The old body line
/// is the card's semantics hint (D-060 Q4: no extra line on the card).
class _CustomWorkoutsCard extends StatelessWidget {
  const _CustomWorkoutsCard();

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    void open() => context.push(AzmRoutes.customWorkoutsPath);
    final radius = BorderRadius.circular(AzmTokens.radiusCardLarge);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AzmSectionHeader(
          title: l10n.dr4CustomHeader,
          padding: const EdgeInsetsDirectional.fromSTEB(0, 32, 0, 15),
        ),
        Semantics(
          container: true,
          button: true,
          label: l10n.cw1bHomeTitle,
          hint: l10n.cw1bHomeBody,
          onTap: open,
          excludeSemantics: true,
          child: Material(
            color: Colors.transparent,
            child: Ink(
              key: const Key('home-custom-workouts'),
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: AzmTokens.primaryGradient,
              ),
              child: InkWell(
                borderRadius: radius,
                onTap: open,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: context.azmDp(184)),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(26, 24, 26, 20),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                l10n.cw1bHomeTitle,
                                maxLines: 3,
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  color: AzmTokens.surface,
                                  fontSize: 28,
                                  fontWeight: FontWeight.w700,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: AzmTokens.spaceMd),
                              AzmInversePillButton(
                                key: const Key('home-custom-workouts-go'),
                                minHeight: AzmTokens.minTapTarget,
                                expand: false,
                                label: l10n.pf4ExploreMoreGo,
                                onPressed: open,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: AzmTokens.spaceMd),
                        // The frosted tile: white at 22 % with a white
                        // hairline, the pencil in white (decorative).
                        Container(
                          width: context.azmDp(80),
                          height: context.azmDp(80),
                          decoration: BoxDecoration(
                            color: AzmTokens.surface.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(
                              AzmTokens.radiusCardLarge,
                            ),
                            border: Border.all(
                              color: AzmTokens.surface.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Icon(
                            Icons.edit,
                            size: context.azmDp(40),
                            color: AzmTokens.surface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// PF4 (`p007`, dump `ui/p007-home-scroll5.xml`): the "Explore more
/// workouts" banner, 106 dp, which opens the Discover tab. DR4 (DR2-F05):
/// the reference's look: a navy card whose picture is an image layer
/// (DR2's slot; plain navy until MEDIA1) under the ink scrim, the title
/// in white (22 bold) at the start and the white "Go" pill at the end.
class _ExploreMoreBanner extends StatelessWidget {
  const _ExploreMoreBanner();

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    return Container(
      key: const Key('home-explore-more'),
      margin: const EdgeInsets.only(top: AzmTokens.spaceLg),
      constraints: BoxConstraints(minHeight: context.azmDp(106)),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
        color: AzmTokens.ink,
      ),
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: AzmMediaSlot(
              tone: AzmMediaTone.layer,
              // No placeholder figure: on a 106 dp banner it would sit
              // under the title; the picture comes with MEDIA1.
              mediaKey: const AzmMediaKey.section('home-explore-more'),
              scrim: AzmMediaSlot.heroScrim,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AzmTokens.spaceMd,
              AzmTokens.spaceMd,
              AzmTokens.spaceMd,
              AzmTokens.spaceMd,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    l10n.pf4ExploreMoreTitle,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: AzmTokens.surface,
                      fontSize: 22,
                    ),
                  ),
                ),
                const SizedBox(width: AzmTokens.spaceSm),
                AzmInversePillButton(
                  key: const Key('home-explore-more-go'),
                  minHeight: AzmTokens.minTapTarget,
                  expand: false,
                  label: l10n.pf4ExploreMoreGo,
                  onPressed: () => context.go(AzmRoutes.exercisesPath),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// AZM's state row in the reference's card language: a flat white 12 dp
/// card, a 40 dp tinted glyph tile, the title, the body in the secondary
/// grey and the small solid pill at the end (d063 "Log"). Every Home state
/// (no-enrollment, active-workout, pending-sync, program-completed,
/// today-done, today-workout, rest-day, program-updated, catch-up, error)
/// renders through this one widget, unchanged in key and callback wiring.
class _HomeCard extends StatelessWidget {
  const _HomeCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.actionLabel,
    required this.onAction,
    super.key,
  });

  final IconData icon;
  final String title;
  final String body;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AzmCard(
      margin: const EdgeInsets.only(bottom: AzmTokens.spaceSmMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: context.azmSurfaces.surfaceMuted,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: context.azmSurfaces.accent),
              ),
              const SizedBox(width: AzmTokens.spaceSmMd),
              Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
            ],
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          Text(
            body,
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.azmSurfaces.mutedText,
            ),
          ),
          const SizedBox(height: AzmTokens.spaceSmMd),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: AzmSmallPillButton(label: actionLabel, onPressed: onAction),
          ),
        ],
      ),
    );
  }
}

class _HomeError extends StatelessWidget {
  const _HomeError({required this.error, required this.onRetry});

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final failure = error is AzmFailure
        ? error! as AzmFailure
        : const AzmFailure(kind: AzmErrorKind.unknown);
    return _HomeCard(
      key: const Key('home-error'),
      icon: failure.kind == AzmErrorKind.network
          ? Icons.cloud_off_outlined
          : Icons.error_outline,
      title: failure.kind == AzmErrorKind.network
          ? l10n.stateOffline
          : l10n.error_kind_unknown,
      body: failure.localizedMessage(l10n),
      actionLabel: l10n.actionRetry,
      onAction: onRetry,
    );
  }
}
