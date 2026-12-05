import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/enrollment.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_card.dart';
import '../../../core/ui/azm_day_chip.dart';
import '../../../core/ui/azm_media_slot.dart';
import '../../../core/ui/azm_pill.dart';
import '../../../core/ui/azm_state_view.dart';
import '../../catalog/presentation/exercise_screens.dart';
import '../../paywall/application/premium_providers.dart';
import '../../paywall/presentation/paywall_sheet.dart';
import '../../workout/application/active_workout_controller.dart';
import '../../workout/presentation/workout_labels.dart';
import '../../workout/presentation/workout_screens.dart';
import '../application/program_controller.dart';
import '../../../core/models/program_listing.dart';
import '../../auth/application/session_controller.dart';
import '../../progress/application/progress_controller.dart';
import '../application/plan_restart.dart';
import '../application/program_catalog.dart';
import 'adjust_plan.dart';
import 'program_cards.dart';
import 'program_dates.dart';
import 'program_day_list.dart';
import 'plan_widgets.dart';
import 'program_day_labels.dart';
import 'program_level_selector.dart';
import 'restart_plan_sheet.dart';
import 'restart_progress_sheet.dart';
import 'schedule_controls.dart';

String programDetailLocation(String programReleaseId) =>
    '${AzmRoutes.programsPath}/$programReleaseId';

String programScheduleLocation(String programReleaseId) =>
    '${programDetailLocation(programReleaseId)}/${AzmRoutes.programSchedulePath}';

// ---------------------------------------------------------------------------
// UI-07: program catalog — RP2b (D-048) rebuilds it on the reference's
// challenge list (1.8.0 `p016`, dump `ui/p016-challenges-list.xml`): the back
// arrow and "Challenges", the filter tabs (solid blue when selected, the
// chip grey otherwise), then one challenge card per programme (the Home
// carousel's card, 331 dp wide, 18 dp apart). CL1b (RFC-0009 §B.3): the
// list is the `program_listings` catalog, one card per family (its levels
// are chosen on the map, `p141`), the "for you" card first; the tabs are the
// reference's All, muscle building, weight loss and full body, each shown
// when a family matches it.
// ---------------------------------------------------------------------------

class ProgramCatalogScreen extends ConsumerStatefulWidget {
  const ProgramCatalogScreen({super.key});

  @override
  ConsumerState<ProgramCatalogScreen> createState() =>
      _ProgramCatalogScreenState();
}

class _ProgramCatalogScreenState extends ConsumerState<ProgramCatalogScreen> {
  ProgramTab _tab = ProgramTab.all;
  bool _openingDay = false;

  Future<void> _openDay(String dayId) async {
    if (_openingDay) {
      return;
    }
    _openingDay = true;
    try {
      await context.push<void>(workoutPreviewLocation(dayId));
    } finally {
      _openingDay = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final families = ref.watch(programFamiliesProvider);
    // The pick never blocks the list: while it loads or after it fails the
    // families show without it.
    final personalRead = ref.watch(forYouPickProvider);
    final forYou = personalRead.hasError ? null : personalRead.valueOrNull;
    final profile = ref.watch(
      sessionControllerProvider.select((session) => session.profile),
    );
    // D-044: no Premium badge while free access holds (or is unknown).
    final premiumVisible = ref.watch(premiumSurfacesVisibleProvider);
    final gated = premiumVisible
        ? ref.watch(gatedProgramReleaseIdsProvider).valueOrNull ??
              const <String>{}
        : const <String>{};
    final hasAccess = ref.watch(premiumStateProvider).hasAccess;
    final enrolledId = ref
        .watch(activeEnrollmentProvider)
        .valueOrNull
        ?.release
        .id;

    return Scaffold(
      // DR4: one name for the section, «تحدي» as on Home (`p016`).
      appBar: AppBar(
        title: Text(l10n.pf4ChallengeTitle),
        leading: BackButton(
          onPressed: () =>
              context.canPop() ? context.pop() : context.go(AzmRoutes.homePath),
        ),
      ),
      body: SafeArea(
        child: families.when(
          loading: () => const _Loading(),
          error: (error, _) => _ErrorState(
            error: error,
            onRetry: () async => ref.invalidate(programListingsProvider),
          ),
          data: (all) {
            if (all.isEmpty && personalRead.hasValue && forYou == null) {
              return _MessageState(
                icon: Icons.inbox_outlined,
                message: l10n.programsEmpty,
                actionLabel: l10n.actionRetry,
                onAction: () => ref.invalidate(programListingsProvider),
              );
            }
            final tabs = <ProgramTab>[
              for (final tab in ProgramTab.values)
                if (tab == ProgramTab.all ||
                    tab == _tab ||
                    all.any((family) => family.matches(tab)) ||
                    (forYou != null && tab.matches(forYou.listing)))
                  tab,
            ];
            final selected = tabs.contains(_tab) ? _tab : ProgramTab.all;
            final shown = challengeCards(
              families: all,
              forYou: forYou,
              profile: profile,
              tab: selected,
              enrolledReleaseId: enrolledId,
            );
            final width = MediaQuery.sizeOf(context).width;
            final cardWidth = (width - 2 * AzmTokens.spaceMd).clamp(
              240.0,
              331.0 + (width > 600 ? 120 : 0),
            );
            final cardHeight = programChallengeCardHeight(
              context,
              cardWidth: cardWidth,
              expandPersonalTitles: selected == ProgramTab.muscleBuilding,
              personalTitles: shown
                  .where(
                    (row) =>
                        (row.forYou?.personalised ?? false) &&
                        row.listing.release.translations.isNotEmpty,
                  )
                  .map((row) => row.listing.release.translations.first.title),
              ordinaryTitles: shown
                  .where(
                    (row) =>
                        !(row.forYou?.personalised ?? false) &&
                        row.listing.release.translations.isNotEmpty,
                  )
                  .map((row) => row.listing.release.translations.first.title),
            );
            return RefreshIndicator(
              onRefresh: () async => ref.invalidate(programListingsProvider),
              child: ListView(
                key: const Key('program-list'),
                padding: const EdgeInsets.only(bottom: AzmTokens.spaceLg),
                children: <Widget>[
                  if (personalRead.hasError)
                    Padding(
                      key: const Key('personal-plan-read-error'),
                      padding: const EdgeInsets.all(AzmTokens.spaceMd),
                      child: Column(
                        children: [
                          Text(l10n.ct24PersonalPlanReadError),
                          TextButton(
                            key: const Key('personal-plan-retry'),
                            onPressed: () => ref.invalidate(forYouPickProvider),
                            child: Text(l10n.actionRetry),
                          ),
                        ],
                      ),
                    ),
                  if (tabs.length > 1)
                    // At most four tabs: built together (not lazily), so
                    // each one is in the semantics tree.
                    SizedBox(
                      height: 64,
                      child: SingleChildScrollView(
                        key: const Key('program-filters'),
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AzmTokens.spaceMd,
                          vertical: 8,
                        ),
                        child: Row(
                          children: <Widget>[
                            for (final tab in tabs) ...<Widget>[
                              _FilterTab(
                                key: Key('program-filter-${tab.name}'),
                                label: programTabLabel(l10n, tab),
                                selected: tab == selected,
                                onTap: () => setState(() => _tab = tab),
                              ),
                              const SizedBox(width: 10),
                            ],
                          ],
                        ),
                      ),
                    ),
                  if (shown.isEmpty)
                    Padding(
                      key: const Key('program-tab-empty'),
                      padding: const EdgeInsets.all(AzmTokens.spaceLg),
                      child: Text(
                        l10n.cl1bProgramTabEmpty,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  for (final row in shown)
                    Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: Center(
                        child: SizedBox(
                          width: cardWidth,
                          height: cardHeight,
                          child: ProgramChallengeCard(
                            key: Key('program-row-${row.listing.release.id}'),
                            release: row.listing.release,
                            keyPrefix: 'program-card',
                            expandPersonalTitle:
                                selected == ProgramTab.muscleBuilding,
                            onOpenDay: _openDay,
                            onOpenMap: () => context.push(
                              enrolledId == row.listing.release.id
                                  ? programScheduleLocation(
                                      row.listing.release.id,
                                    )
                                  : programDetailLocation(
                                      row.listing.release.id,
                                    ),
                            ),
                            forYouLabel: row.forYou == null
                                ? null
                                : forYouLabel(l10n, row.forYou!),
                            suitsYou:
                                row.suitsYou &&
                                enrolledId != row.listing.release.id,
                            premiumBadge:
                                gated.contains(row.listing.release.id) &&
                                enrolledId != row.listing.release.id,
                            locked:
                                gated.contains(row.listing.release.id) &&
                                !hasAccess,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The `p016` tab names.
String programTabLabel(AppL10n l10n, ProgramTab tab) => switch (tab) {
  ProgramTab.all => l10n.rp2bProgramsAll,
  ProgramTab.muscleBuilding => l10n.cl1bProgramTabMuscle,
  ProgramTab.weightLoss => l10n.cl1bProgramTabWeightLoss,
  ProgramTab.fullBody => l10n.cl1bProgramTabFullBody,
};

/// Only a personalised template claims «مخصصة لك». The Q-8 fallback keeps
/// its place and content but has the ordinary challenge presentation.
String? forYouLabel(AppL10n l10n, ForYouPick pick) =>
    pick.personalised ? l10n.cl1bForYouPersonalised : null;

/// A `p016` filter tab: 48 dp, radius 10; selected, the solid primary
/// with a white label, otherwise the chip grey with the text colour.
class _FilterTab extends StatelessWidget {
  const _FilterTab({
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
    final radius = BorderRadius.circular(AzmTokens.radiusButton);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AzmTokens.action : surfaces.chipFill,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Center(
                widthFactor: 1,
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: selected
                        ? AzmTokens.surface
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _facts(AppL10n l10n, ProgramReleaseView release) => <String>[
  difficultyLabel(l10n, _difficultyOf(release.difficulty)),
  l10n.programDurationWeeks(release.durationWeeks),
  l10n.programSessionsPerWeek(release.sessionsPerWeek),
].join(' · ');

/// "Beginner · 1 week · 2 sessions per week", shared with Home's suggested
/// program card so both say the same thing the same way.
String programFactsLine(AppL10n l10n, ProgramReleaseView release) =>
    _facts(l10n, release);

/// `program_releases.difficulty` is the same `fitness_level` enum the catalog
/// reads; the enrollment model carries it as text, so it is decoded here with
/// the same "unknown is data" rule.
ExerciseDifficulty _difficultyOf(String value) => switch (value) {
  'beginner' => ExerciseDifficulty.beginner,
  'intermediate' => ExerciseDifficulty.intermediate,
  'advanced' => ExerciseDifficulty.advanced,
  _ => ExerciseDifficulty.unknown,
};

// ---------------------------------------------------------------------------
// UI-08/UI-09: program detail and schedule — RP2 (D-043) rebuilds both on
// the reference's 28-day plan (d097, dump `ui/d097-ar-plan.xml`): the dark
// hero with the title, "N days left", the percentage and the bar; the page
// sheet with a 20 dp rounded top over it; the coach message; one week block
// per week (badge, label, "done/total", timeline, 4 + 3 day circles with
// chevrons and the week's trophy); the pinned 60 dp "Go" pill. RP2b (1.8.0
// `p040`, `p141`): the level with its pencil under the title opens the level
// picker; the ⋮ menu holds undo, Restart progress and leave. Days after
// the frontier are locked (BR-07, RFC-0010 §E): a tap never navigates; it
// says why in a short toast.
// ---------------------------------------------------------------------------

/// The hero's height under the status bar: 275 dp in the dump minus the
/// 49 dp status bar; its last 20 dp are covered by the sheet's rounded top.
const double _planHeroHeight = 226;

class ProgramDetailScreen extends ConsumerWidget {
  const ProgramDetailScreen({required this.programReleaseId, super.key});

  final String programReleaseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final programs = ref.watch(publishedProgramsProvider);
    final enrollment = ref.watch(activeEnrollmentProvider);
    // CL1b: a personal-plan template is not in the catalog; it opens from
    // the "Customised for you" card.
    final pick = ref.watch(forYouPickProvider).valueOrNull;

    return programs.when(
      loading: () => _PlainScaffold(title: l10n.screenProgramDetail),
      error: (error, _) => _PlainScaffold(
        title: l10n.screenProgramDetail,
        child: _ErrorState(
          error: error,
          onRetry: () async => ref.invalidate(programListingsProvider),
        ),
      ),
      data: (releases) {
        ProgramReleaseView? release;
        for (final candidate in releases) {
          if (candidate.id == programReleaseId) release = candidate;
        }
        // An enrolled release that has since been retired is no longer
        // listed but stays readable through the enrollment.
        final active = enrollment.valueOrNull;
        if (pick?.listing.release.id == programReleaseId) {
          release ??= pick!.listing.release;
        }
        release ??= active?.release.id == programReleaseId
            ? active!.release
            : null;
        if (release == null) {
          return _PlainScaffold(
            title: l10n.screenProgramDetail,
            child: _MessageState(
              icon: Icons.inbox_outlined,
              message: l10n.programUnavailable,
              actionLabel: l10n.navPrograms,
              onAction: () => context.go(AzmRoutes.programsPath),
            ),
          );
        }
        return _ProgramDetailContent(
          release: release,
          enrollment: active,
          enrollmentLoading: enrollment.isLoading,
          enrollmentFailed: enrollment.hasError,
        );
      },
    );
  }
}

/// Loading, error and empty states keep a plain app bar with a back button.
class _PlainScaffold extends StatelessWidget {
  const _PlainScaffold({required this.title, this.child = const _Loading()});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(child: child),
  );
}

class _ProgramDetailContent extends ConsumerWidget {
  const _ProgramDetailContent({
    required this.release,
    required this.enrollment,
    required this.enrollmentLoading,
    required this.enrollmentFailed,
  });

  final ProgramReleaseView release;
  final ProgramEnrollmentView? enrollment;
  final bool enrollmentLoading;
  final bool enrollmentFailed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final action = ref.watch(enrollmentActionControllerProvider);
    final controller = ref.read(enrollmentActionControllerProvider.notifier);
    final translation = release.translations.isEmpty
        ? null
        : release.translations.first;
    final isEnrolledHere = enrollment?.release.id == release.id;
    // ADR-0009 §5 rule 2: a Premium programme stays browsable; the paywall
    // takes the enrol action's place unless the caller holds Premium. D-044:
    // while free access holds (or is unknown) it is not shown as gated.
    final isGated =
        ref.watch(premiumSurfacesVisibleProvider) &&
        (ref
                .watch(gatedProgramReleaseIdsProvider)
                .valueOrNull
                ?.contains(release.id) ??
            false);
    final locked = isGated && !ref.watch(premiumStateProvider).hasAccess;
    final days = sortedProgramDays(release);
    final first = days.isEmpty ? null : days.first;
    // CL1b (RFC-0009 §C.3.3): the family's levels. Before enrolment a choice
    // opens the sibling's map; while a sibling is the active enrolment, "Go"
    // becomes the level switch.
    final family = familyOfRelease(
      ref.watch(programFamiliesProvider).valueOrNull ?? const <ProgramFamily>[],
      release.id,
    );
    final enrolledSibling =
        enrollment != null &&
        !isEnrolledHere &&
        (family?.contains(enrollment!.release.id) ?? false);
    final switching = ref.watch(levelSwitchControllerProvider).busy;
    final listing = family?.members
        .where((member) => member.release.id == release.id)
        .firstOrNull;
    final level = listing?.level ?? programDifficulty(release.difficulty);
    // DR6 (RFC-0011 §E.2): the listing's map style; one days-left rule.
    final mapStyle = programMapStyleOf(
      ref.watch(programListingsProvider).valueOrNull ??
          const <ProgramListing>[],
      release.id,
    );
    final dayList = mapStyle == ProgramMapStyle.dayList;
    // DR7c: before an enrolment loads, nothing is offered.
    final history = ref.watch(metricsProgramProgressProvider);
    final restartTarget = enrollmentLoading
        ? null
        : planRestartTarget(
            programReleaseId: release.id,
            active: enrollment,
            progress: history.valueOrNull,
            publishedReleaseIds: <String>{
              for (final listing
                  in ref.watch(programListingsProvider).valueOrNull ??
                      const <ProgramListing>[])
                listing.release.id,
            },
          );

    Future<void> switchHere() async {
      final schedule = ref.read(programScheduleProvider).valueOrNull;
      await runLevelSwitch(
        context,
        enrollment: enrollment!,
        completedCount: schedule?.completedCount ?? 0,
        target: listing!,
      );
    }

    Future<void> go() async {
      final enrolled = await controller.enroll(release.id);
      if (enrolled && context.mounted) {
        // d097 "Go": a new enrollment starts today, so its first day is the
        // day to open.
        context.go(
          first == null
              ? programScheduleLocation(release.id)
              : workoutPreviewLocation(first.id),
        );
        return;
      }
      // The server is authoritative (`data-access.v1.md` 1.0.6): an
      // `ENTITLEMENT_REQUIRED` answer re-reads the premium state and opens
      // the paywall instead of an error line.
      final failure = ref.read(enrollmentActionControllerProvider).failure;
      if (failure?.code == AzmErrorCode.entitlementRequired &&
          context.mounted) {
        controller.clearFailure();
        ref.read(premiumRefreshTickProvider.notifier).state++;
        ref.invalidate(gatedProgramReleaseIdsProvider);
        await showPaywall(context, ref, serverRefused: true);
      }
    }

    // The detail map is also reachable for the active or latest finished plan.
    // Don't show its first day as current while its schedule is loading.
    ProgramDayView? currentGridDay() {
      if (dayList || enrollmentLoading || enrollmentFailed) return null;
      if (!isEnrolledHere) {
        if (history.isLoading || history.hasError) return null;
        final rows = history.valueOrNull;
        if (rows == null) return null;
        final alreadyStarted = rows.any(
          (row) =>
              row.programReleaseId == release.id &&
              (row.enrollmentStatus == EnrollmentStatus.completed ||
                  row.enrollmentStatus == EnrollmentStatus.active),
        );
        return alreadyStarted ? null : first;
      }
      final schedule = ref.watch(programScheduleProvider).valueOrNull;
      if (schedule?.enrollment.id != enrollment?.id) return null;
      return schedule?.frontierDay?.day;
    }

    final currentDay = currentGridDay();
    final canStart = !locked && !isEnrolledHere && !action.busy;
    final weeks = <Widget>[
      for (var week = 1; week <= planWeekCount(release); week++)
        PlanWeekBlock(
          week: week,
          reached: week == 1,
          currentSlot: currentDay?.weekNumber == week
              ? currentDay?.dayNumber
              : null,
          trophyEarned: false,
          slots: <PlanSlot>[
            for (var position = 1; position <= 7; position++)
              _detailSlot(
                context,
                l10n,
                days: days,
                week: week,
                position: position,
                first: first,
                onStart: canStart ? go : null,
              ),
          ],
        ),
    ];

    return _PlanScaffold(
      listKey: const Key('program-detail'),
      mediaKey: AzmMediaKey.program(release.id, role: AzmMediaRole.hero),
      title: translation?.title ?? l10n.screenProgramDetail,
      // RFC-0011 §E.2: the span's numbered days; nothing is passed yet.
      daysLeft: programDaysLeft(release, mapStyle),
      progress: 0,
      isPremium: isGated,
      coachMessage: translation?.description ?? l10n.programNoDescription,
      levelEntry: ProgramLevelEntry(
        level: level,
        busy: action.busy || switching,
        onSelected: family == null || !family.hasLevels
            ? null
            : () async {
                final sibling = await showProgramLevelSheet(
                  context,
                  family: family,
                  current: level,
                );
                if (sibling == null || !context.mounted) return;
                context.go(
                  sibling.release.id == enrollment?.release.id
                      ? programScheduleLocation(sibling.release.id)
                      : programDetailLocation(sibling.release.id),
                );
              },
      ),
      menu: action.busy || switching
          ? const <PopupMenuEntry<VoidCallback>>[]
          : <PopupMenuEntry<VoidCallback>>[
              // DR7c (RFC-0011 Q-11): the active enrolment, or the latest
              // completed one, of this plan.
              if (restartTarget != null)
                restartPlanMenuItem(context, restartTarget),
              if (isEnrolledHere)
                PopupMenuItem<VoidCallback>(
                  key: const Key('program-leave'),
                  value: () => _leave(context, controller, enrollment!.id),
                  child: Text(l10n.actionLeaveProgram),
                ),
            ],
      sections: <Widget>[
        if (days.isEmpty)
          Text(l10n.scheduleEmpty)
        else if (dayList)
          ProgramDayList(
            slots: <PlanSlot>[
              for (var o = 1; o <= programSpan(release, mapStyle); o++)
                _detailSlot(
                  context,
                  l10n,
                  days: days,
                  week: ordinalWeek(o),
                  position: ordinalPosition(o),
                  first: first,
                  onStart: canStart ? go : null,
                  dayList: true,
                ),
            ],
          )
        else
          ...weeks,
      ],
      footer: _PlanFooter(
        failure: action.failure,
        busy: action.busy || enrollmentLoading || switching,
        // The locked line sits above the pill: keep it on a band.
        opaque:
            locked && !isEnrolledHere && !(enrolledSibling && listing != null),
        children: <Widget>[
          if (enrolledSibling && listing != null)
            AzmPrimaryButton(
              key: const Key('program-switch-level'),
              minHeight: azmProminentButtonHeight,
              label: l10n.cl1bLevelSwitchAction,
              onPressed: switchHere,
            )
          else if (isEnrolledHere)
            AzmPrimaryButton(
              key: const Key('program-continue'),
              minHeight: azmProminentButtonHeight,
              label: l10n.actionContinueProgram,
              onPressed: () => context.go(programScheduleLocation(release.id)),
            )
          else if (locked) ...<Widget>[
            Text(l10n.paywallLockedBody, key: const Key('program-locked-body')),
            const SizedBox(height: AzmTokens.spaceSm),
            AzmPrimaryButton(
              key: const Key('program-paywall'),
              minHeight: azmProminentButtonHeight,
              icon: Icons.lock_outline,
              label: l10n.paywallUnlockAction,
              onPressed: () => showPaywall(context, ref),
            ),
          ] else if (!dayList)
            // DR6 (p043): a day list starts from its first row's Start.
            AzmPrimaryButton(
              key: const Key('program-enroll'),
              minHeight: azmProminentButtonHeight,
              label: l10n.rp2PlanGo,
              onPressed: go,
            ),
        ],
      ),
    );
  }

  /// Before enrolling, the first training day is the current one (a tap
  /// starts the programme, as "Go" does) and every other day is locked.
  PlanSlot _detailSlot(
    BuildContext context,
    AppL10n l10n, {
    required List<ProgramDayView> days,
    required int week,
    required int position,
    required ProgramDayView? first,
    required Future<void> Function()? onStart,
    bool dayList = false,
  }) {
    final day = _dayAt(days, week, position);
    if (day == null) {
      return PlanSlot.rest(
        day: position,
        semanticLabel: l10n.rp2PlanRestDay(
          dayList ? (week - 1) * 7 + position : position,
        ),
      );
    }
    final isFirst = day.id == first?.id;
    return PlanSlot.day(
      day: position,
      chipKey: Key('plan-day-${day.id}'),
      seconds: day.workout?.estimatedDurationSeconds,
      state: isFirst ? AzmPlanDayState.current : AzmPlanDayState.locked,
      semanticLabel: _daySemantics(l10n, day, <String>[
        if (!isFirst) l10n.rp2PlanDayLockedState,
      ], ordinal: dayList),
      onTap: isFirst
          ? onStart
          : () => _showLocked(context, l10n.rp2PlanDayLockedHint),
    );
  }
}

/// The plan's days in week/day order.
List<ProgramDayView> sortedProgramDays(ProgramReleaseView release) =>
    <ProgramDayView>[...release.days]..sort((a, b) {
      final byWeek = a.weekNumber.compareTo(b.weekNumber);
      return byWeek != 0 ? byWeek : a.dayNumber.compareTo(b.dayNumber);
    });

ProgramDayView? _dayAt(List<ProgramDayView> days, int week, int position) {
  for (final day in days) {
    if (day.weekNumber == week && day.dayNumber == position) return day;
  }
  return null;
}

/// A day circle's spoken name: the slot, the workout's name and facts, then
/// whatever the caller adds (date, state). The reference prints none of it
/// on the plan; AZM keeps DEF-13's workout name for screen readers and in
/// the preview the tap opens.
String _daySemantics(
  AppL10n l10n,
  ProgramDayView day,
  List<String> extra, {
  bool ordinal = false,
}) => <String>[
  // DR6 (RFC-0011 §E.2): a day list names the day by its ordinal.
  if (ordinal)
    l10n.dr6DayListOrdinal(programDayOrdinal(day))
  else
    scheduleDayLabel(l10n, day),
  if (programDayTitle(l10n, day) != scheduleDayLabel(l10n, day))
    programDayTitle(l10n, day),
  ...programDayWorkoutFacts(l10n, day),
  ...extra,
].join(' · ');

void _showLocked(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    // A short toast, as the reference's (d098), so "Go" is soon reachable.
    SnackBar(
      key: const Key('plan-day-locked'),
      duration: const Duration(seconds: 2),
      content: Text(message),
    ),
  );
}

/// The plan page (d097): the collapsing dark hero, the page sheet and the
/// floating footer.
///
/// DR3 (PARITY-AUDIT-2 X6, p040/p045/p063): the page sits on the root
/// navigator, so no bottom bar shows under it; once the hero has collapsed
/// the toolbar turns to the card colour and carries the plan's title; the Go
/// pill floats over the plan with no band or divider behind it, and the list
/// ends far enough below to scroll its last week clear of the pill.
class _PlanScaffold extends StatefulWidget {
  const _PlanScaffold({
    required this.listKey,
    required this.title,
    required this.daysLeft,
    required this.progress,
    required this.coachMessage,
    required this.sections,
    required this.footer,
    this.menu = const <PopupMenuEntry<VoidCallback>>[],
    this.isPremium = false,
    this.levelEntry,
    this.mediaKey,
    this.pinnedControls,
    this.onMenuSelected,
  });

  /// D-063: only the enrolled weekly map opts into reserved pinned controls.
  final Widget? pinnedControls;
  final Future<void> Function()? onMenuSelected;

  /// DR2: the programme's hero for MEDIA1's resolver (RFC-0011 §C.5).
  final AzmMediaKey? mediaKey;

  final Key listKey;
  final String title;
  final int daysLeft;

  /// 0..1, the share of training days done.
  final double progress;
  final String coachMessage;
  final List<Widget> sections;
  final _PlanFooter footer;
  final List<PopupMenuEntry<VoidCallback>> menu;

  /// SP1: the Premium badge (ADR-0009 §5 rule 2); never while free access
  /// holds (D-044).
  final bool isPremium;

  /// RP2b (`p141`): the level with its pencil under the title.
  final Widget? levelEntry;

  @override
  State<_PlanScaffold> createState() => _PlanScaffoldState();
}

/// The sheet's rounded head under the hero (d097: 20 dp).
const double _planSheetHead = 20;

class _PlanScaffoldState extends State<_PlanScaffold> {
  bool _collapsed = false;
  final _menuFocus = FocusNode(debugLabel: 'Enrolled map overflow');
  final _menuKey = GlobalKey<PopupMenuButtonState<VoidCallback>>();

  @override
  void dispose() {
    _menuFocus.dispose();
    super.dispose();
  }

  void _restoreMenuFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Never steal focus from a still-open modal or a replacement route.
      if (mounted &&
          ModalRoute.of(context)?.isCurrent == true &&
          _menuFocus.canRequestFocus) {
        _menuFocus.requestFocus();
      }
    });
  }

  /// Collapsed once the hero has scrolled to the toolbar: the app bar's
  /// scroll range is its expanded height less the toolbar and the sheet head.
  bool _onScroll(ScrollNotification notification, double heroHeight) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    final range = heroHeight - kToolbarHeight - _planSheetHead;
    final collapsed = notification.metrics.pixels >= range - 1;
    if (collapsed != _collapsed) setState(() => _collapsed = collapsed);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final page = theme.scaffoldBackgroundColor;
    final surfaces = context.azmSurfaces;
    final progress = widget.progress;
    final levelEntry = widget.levelEntry;
    final percent = (progress.clamp(0.0, 1.0) * 100).round();
    // The hero grows with the text scale so the title and the days line
    // never clip at 200 %.
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final heroHeight =
        _planHeroHeight +
        // DR10b (p040): the title sits on the days line; the level line and
        // the Premium badge (never under D-044's free access) keep their own
        // height between them, so the title is never squeezed.
        (levelEntry == null ? 0 : AzmTokens.minTapTarget) +
        (widget.isPremium ? AzmTokens.spaceXl : 0) +
        (textScale - 1).clamp(0.0, 2.0) * (levelEntry == null ? 120 : 170);
    // The toolbar: white and titled once collapsed (p040), else on the hero.
    final toolbarForeground = _collapsed
        ? theme.colorScheme.onSurface
        : AzmTokens.surface;
    final menuActions = <Widget>[
      if (widget.menu.isNotEmpty)
        // DR7c (D-060, PAR2 p042): a compact dark popup under
        // ⋮; the theme is captured by the menu's route.
        Theme(
          data: theme.copyWith(
            popupMenuTheme: planMenuTheme(theme),
            // The items' own icons, white on the fill.
            iconTheme: const IconThemeData(color: AzmTokens.surface),
          ),
          child: PopupMenuButton<VoidCallback>(
            key: widget.onMenuSelected == null
                ? const Key('program-plan-menu')
                : _menuKey,
            onCanceled: widget.onMenuSelected == null
                ? null
                : _restoreMenuFocus,
            tooltip: l10n.rp2PlanMenu,
            icon: widget.onMenuSelected == null
                ? Icon(Icons.more_vert, color: toolbarForeground)
                : null,
            // p042: 162 dp wide at least.
            constraints: const BoxConstraints(minWidth: 162, maxWidth: 280),
            onSelected: (action) async {
              final onSelected = widget.onMenuSelected;
              if (onSelected == null) {
                action();
              } else {
                await onSelected();
                if (mounted) _restoreMenuFocus();
              }
            },
            itemBuilder: (_) => widget.menu,
            child: widget.onMenuSelected == null
                ? null
                : Semantics(
                    label: l10n.rp2PlanMenu,
                    button: true,
                    child: Focus(
                      key: const Key('program-plan-menu'),
                      focusNode: _menuFocus,
                      includeSemantics: false,
                      skipTraversal: true,
                      onKeyEvent: (_, event) {
                        if (event is KeyDownEvent &&
                            (event.logicalKey == LogicalKeyboardKey.enter ||
                                event.logicalKey == LogicalKeyboardKey.space)) {
                          _menuKey.currentState?.showButtonMenu();
                          return KeyEventResult.handled;
                        }
                        return KeyEventResult.ignored;
                      },
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(Icons.more_vert, color: toolbarForeground),
                      ),
                    ),
                  ),
          ),
        ),
    ];
    final scrolling = NotificationListener<ScrollNotification>(
      onNotification: (notification) => _onScroll(notification, heroHeight),
      child: CustomScrollView(
        key: widget.listKey,
        slivers: <Widget>[
          if (widget.pinnedControls != null)
            SliverToBoxAdapter(
              child: SizedBox(
                height: heroHeight - kToolbarHeight - _planSheetHead,
                child: _PlanHero(
                  title: widget.title,
                  daysLeft: widget.daysLeft,
                  percent: percent,
                  progress: progress,
                  isPremium: widget.isPremium,
                  levelEntry: levelEntry,
                  mediaKey: widget.mediaKey,
                  belowToolbar: true,
                ),
              ),
            )
          else
            SliverAppBar(
              key: const Key('plan-toolbar'),
              pinned: true,
              expandedHeight: heroHeight,
              backgroundColor: _collapsed ? surfaces.card : AzmTokens.ink,
              surfaceTintColor: Colors.transparent,
              foregroundColor: toolbarForeground,
              iconTheme: IconThemeData(color: toolbarForeground),
              actionsIconTheme: IconThemeData(color: toolbarForeground),
              title: _collapsed
                  ? Text(
                      widget.title,
                      key: const Key('plan-toolbar-title'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  : null,
              actions: menuActions,
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(_planSheetHead),
                child: Container(
                  height: _planSheetHead,
                  decoration: BoxDecoration(
                    color: page,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(_planSheetHead),
                    ),
                  ),
                ),
              ),
              flexibleSpace: FlexibleSpaceBar(
                collapseMode: CollapseMode.pin,
                background: _PlanHero(
                  title: widget.title,
                  daysLeft: widget.daysLeft,
                  percent: percent,
                  progress: progress,
                  isPremium: widget.isPremium,
                  levelEntry: levelEntry,
                  mediaKey: widget.mediaKey,
                ),
              ),
            ),
          SliverPadding(
            padding: EdgeInsetsDirectional.fromSTEB(
              AzmTokens.spaceMd,
              0,
              AzmTokens.spaceMd,
              AzmTokens.spaceMd +
                  (widget.pinnedControls == null
                      ? widget.footer.reservedHeight(context)
                      : 0),
            ),
            sliver: SliverList.list(
              children: <Widget>[
                AzmCoachBubble(message: widget.coachMessage),
                const SizedBox(height: AzmTokens.spaceMd),
                ...widget.sections,
              ],
            ),
          ),
        ],
      ),
    );
    final body = Stack(
      children: <Widget>[
        scrolling,
        PositionedDirectional(
          start: 0,
          end: 0,
          bottom: 0,
          child: widget.footer,
        ),
      ],
    );
    if (widget.pinnedControls == null) return Scaffold(body: body);
    return Scaffold(
      body: Column(
        children: <Widget>[
          AppBar(
            key: const Key('plan-toolbar'),
            backgroundColor: _collapsed ? surfaces.card : AzmTokens.ink,
            foregroundColor: toolbarForeground,
            surfaceTintColor: Colors.transparent,
            title: _collapsed
                ? Text(
                    widget.title,
                    key: const Key('plan-toolbar-title'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  )
                : null,
            actions: menuActions,
          ),
          Material(
            color: surfaces.card,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: widget.pinnedControls,
            ),
          ),
          Expanded(child: scrolling),
          widget.footer,
        ],
      ),
    );
  }
}

/// The hero's content (d097, p040): the title 19 dp above "N days
/// left" with the percentage at the end and the 8 dp bar, 39 dp above the
/// hero's bottom (the sheet covers the last 20). DR2 (p040): the image
/// layer fills the end half from the toolbar to the sheet; until the media
/// arrive it holds AZM's frameless figure, and the ink fill under it keeps
/// the white title and days line at AA (no reference media is copied).
class _PlanHero extends StatelessWidget {
  const _PlanHero({
    required this.title,
    required this.daysLeft,
    required this.percent,
    required this.progress,
    required this.isPremium,
    this.levelEntry,
    this.mediaKey,
    this.belowToolbar = false,
  });

  final bool belowToolbar;
  final AzmMediaKey? mediaKey;

  final String title;
  final int daysLeft;
  final int percent;
  final double progress;
  final bool isPremium;
  final Widget? levelEntry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final onDark = theme.textTheme.bodyMedium?.copyWith(
      color: AzmTokens.surface,
    );
    final top = belowToolbar
        ? 0.0
        : MediaQuery.paddingOf(context).top + kToolbarHeight;
    return Container(
      color: AzmTokens.ink,
      child: Stack(
        children: <Widget>[
          PositionedDirectional(
            end: 0,
            top: MediaQuery.paddingOf(context).top,
            // Above the days line and the bar (39 dp + about 40 dp), so the
            // figure never sits behind "0 %".
            bottom: 39 + 48,
            width: MediaQuery.sizeOf(context).width * 0.55,
            child: AzmMediaSlot(
              tone: AzmMediaTone.layer,
              mediaKey: mediaKey,
              figure: AzmMediaSlot.heroFigure,
              figureColor: AzmMediaSlot.figureOnInk,
              figureFraction: 0.95,
              alignment: AlignmentDirectional.bottomEnd,
              scrim: AzmMediaSlot.heroScrim,
            ),
          ),
          // DR10b (p040 dump at 425 dp): the title is anchored 19 dp above
          // the days line (title 140–187, days 206), not under the toolbar.
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(19, top + 4, 19, 39),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                Flexible(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    // DR10b: p040's title measures about 27 sp bold.
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: AzmTokens.surface,
                    ),
                  ),
                ),
                if (levelEntry != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: levelEntry,
                  ),
                if (isPremium) ...<Widget>[
                  const SizedBox(height: AzmTokens.spaceXs),
                  AzmPill(
                    key: const Key('program-premium-badge'),
                    label: l10n.paywallPremiumBadge,
                    tone: AzmPillTone.cream,
                  ),
                ],
                const SizedBox(height: 19),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        l10n.rp2PlanDaysLeft(daysLeft),
                        key: const Key('plan-days-left'),
                        style: onDark,
                      ),
                    ),
                    Text(
                      l10n.rp2PlanPercent(percent),
                      key: const Key('plan-percent'),
                      style: onDark?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
                  child: LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0),
                    minHeight: 8,
                    backgroundColor: AzmTokens.inkControl,
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      AzmTokens.action,
                    ),
                    semanticsLabel: l10n.rp2PlanProgressSemantics(percent),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The footer (d097 `flBottom`): the 60 dp pill 20 dp from the screen
/// edges, with the action's error line above it and a spinner while busy.
///
/// DR3 (p040): the pill floats over the plan with nothing behind it. Only
/// when text sits above it (the action's error, or [opaque] for the locked
/// programme's line) does a page-coloured band, still without a divider,
/// keep that text readable over the weeks.
class _PlanFooter extends StatelessWidget {
  const _PlanFooter({
    required this.failure,
    required this.busy,
    required this.children,
    this.opaque = false,
  });

  final AzmFailure? failure;
  final bool busy;
  final List<Widget> children;
  final bool opaque;

  static const EdgeInsets _padding = EdgeInsets.fromLTRB(20, 14, 20, 22);

  bool get _hasBand => opaque || failure != null;

  /// The space the plan keeps free under its last week for this footer: the
  /// pill, its padding and the safe area; a band with text above the pill
  /// covers the content under it, so it reserves a further two lines.
  double reservedHeight(BuildContext context) =>
      azmProminentButtonHeight +
      _padding.vertical +
      MediaQuery.paddingOf(context).bottom +
      (_hasBand ? AzmTokens.spaceXxl : 0);

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return DecoratedBox(
      key: const Key('program-action-footer'),
      decoration: BoxDecoration(
        color: _hasBand ? Theme.of(context).scaffoldBackgroundColor : null,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: _padding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (failure != null) ...<Widget>[
                Row(
                  key: const Key('program-action-error'),
                  children: <Widget>[
                    Icon(
                      Icons.error_outline,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(width: AzmTokens.spaceSm),
                    Expanded(child: Text(failure!.localizedMessage(l10n))),
                  ],
                ),
                const SizedBox(height: AzmTokens.spaceSm),
              ],
              if (busy)
                const Center(child: CircularProgressIndicator())
              else
                ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// The plan ⋮ popup (PAR2 p042, D-060): dark grey (`inkControl`, white on
/// it 10.6:1), under the button, 4 dp corners and no extra padding. Items
/// keep the 48 dp tap floor (p042's row is 45 dp).
PopupMenuThemeData planMenuTheme(ThemeData theme) {
  final label = theme.textTheme.bodyLarge?.copyWith(color: AzmTokens.surface);
  return PopupMenuThemeData(
    color: AzmTokens.inkControl,
    surfaceTintColor: Colors.transparent,
    elevation: 4,
    position: PopupMenuPosition.under,
    menuPadding: EdgeInsets.zero,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    textStyle: label,
    labelTextStyle: WidgetStatePropertyAll<TextStyle?>(label),
    iconColor: AzmTokens.surface,
  );
}

/// DR7c (RFC-0011 §F, p042): «إعادة الخطة» / "Restart plan" with the
/// refresh icon; opens the confirmation sheet for [target].
PopupMenuItem<VoidCallback> restartPlanMenuItem(
  BuildContext context,
  PlanRestartTarget target, {
  bool wrap = false,
}) {
  final l10n = AppL10n.of(context);
  return PopupMenuItem<VoidCallback>(
    key: const Key('dr7c-restart-plan'),
    value: () => showRestartPlanSheet(
      context,
      target: target,
      scheduleLocation: programScheduleLocation,
    ),
    child: Row(
      children: <Widget>[
        const Icon(Icons.sync, size: 24),
        const SizedBox(width: AzmTokens.spaceSmMd),
        Flexible(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: wrap ? 12 : 0),
            child: Text(l10n.dr7cRestartPlan),
          ),
        ),
      ],
    ),
  );
}

Future<void> _leave(
  BuildContext context,
  EnrollmentActionController controller,
  String enrollmentId,
) async {
  final l10n = AppL10n.of(context);
  final confirmed =
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.programLeaveConfirmTitle),
          content: Text(l10n.programLeaveConfirmBody),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              key: const Key('dialog-confirm'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.actionLeaveProgram),
            ),
          ],
        ),
      ) ??
      false;
  if (!confirmed) return;
  final left = await controller.leave(enrollmentId);
  if (left && context.mounted) context.go(AzmRoutes.programsPath);
}

// ---------------------------------------------------------------------------
// UI-09: program schedule — the same plan page with the enrollment's states
// ---------------------------------------------------------------------------

class ProgramScheduleScreen extends ConsumerWidget {
  const ProgramScheduleScreen({required this.programReleaseId, super.key});

  final String programReleaseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final schedule = ref.watch(programScheduleProvider);

    return schedule.when(
      loading: () => _PlainScaffold(title: l10n.screenSchedule),
      error: (error, _) => _PlainScaffold(
        title: l10n.screenSchedule,
        child: _ErrorState(
          error: error,
          onRetry: () async => ref.invalidate(activeEnrollmentProvider),
        ),
      ),
      data: (value) {
        if (value == null) {
          return _PlainScaffold(
            title: l10n.screenSchedule,
            child: _MessageState(
              icon: Icons.list_alt_outlined,
              message: l10n.homeNoEnrollmentBody,
              actionLabel: l10n.actionBrowsePrograms,
              onAction: () => context.go(AzmRoutes.programsPath),
            ),
          );
        }
        if (value.enrollment.release.id != programReleaseId) {
          return _PlainScaffold(
            title: l10n.screenSchedule,
            child: _MessageState(
              icon: Icons.swap_horiz,
              message: l10n.scheduleNotYourProgram,
              actionLabel: l10n.actionViewSchedule,
              onAction: () => context.go(
                programScheduleLocation(value.enrollment.release.id),
              ),
            ),
          );
        }
        return _ScheduleContent(schedule: value);
      },
    );
  }
}

/// The new day "Go" may open: the frontier only (RFC-0010 §E.1, PRG2).
/// Done days stay open to repeat; every day after the frontier is locked,
/// whatever the calendar says (BR-07 now reads the sequence).
Set<String> currentScheduleDayIds(ProgramSchedule schedule) => <String>{
  ?schedule.frontierDay?.day.id,
};

/// The day "Go", Home's "Start" and the plan card open: the frontier, the
/// first day without a completed session; null once every day is done.
ScheduleDay? scheduleGoDay(ProgramSchedule schedule) => schedule.frontierDay;

class _ScheduleContent extends ConsumerWidget {
  const _ScheduleContent({required this.schedule});

  final ProgramSchedule schedule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final action = ref.watch(enrollmentActionControllerProvider);
    final controller = ref.read(enrollmentActionControllerProvider.notifier);
    final workout = ref.watch(activeWorkoutControllerProvider);
    final release = schedule.enrollment.release;
    final title = release.translations.isEmpty
        ? l10n.screenSchedule
        : release.translations.first.title;
    final weekCount = planWeekCount(release);
    // DR6 (RFC-0011 §E.2): the listing's map style, and one days-left rule
    // with the challenge card: the span's numbered days not yet passed.
    final mapStyle = programMapStyleOf(
      ref.watch(programListingsProvider).valueOrNull ??
          const <ProgramListing>[],
      release.id,
    );
    final dayList = mapStyle == ProgramMapStyle.dayList;
    final daysLeft = schedule.daysLeft(mapStyle);
    final progress = schedule.days.isEmpty
        ? 0.0
        : schedule.completedCount / schedule.days.length;
    final current = currentScheduleDayIds(schedule);
    final goDay = scheduleGoDay(schedule);
    final runningDayId = workout != null && workout.isRunning
        ? workout.session.programDayId
        : null;
    // The current week: the first with a day still to do.
    var currentWeek = weekCount;
    for (final day in schedule.days) {
      if (!day.isCompleted) {
        currentWeek = day.day.weekNumber;
        break;
      }
    }

    String stateLabel(ScheduleDay day) => switch (day.state) {
      ScheduleDayState.completed => l10n.scheduleDayCompleted,
      ScheduleDayState.current => l10n.prg2ScheduleDayCurrent,
      ScheduleDayState.locked => l10n.rp2PlanDayLockedState,
    };

    PlanSlot slot(int week, int position) {
      ScheduleDay? found;
      for (final day in schedule.days) {
        if (day.day.weekNumber == week && day.day.dayNumber == position) {
          found = day;
        }
      }
      if (found == null) {
        final ordinal = (week - 1) * 7 + position;
        return PlanSlot.rest(
          day: position,
          semanticLabel: l10n.rp2PlanRestDay(dayList ? ordinal : position),
          passed: schedule.days.every(
            (day) => day.isCompleted || programDayOrdinal(day.day) > ordinal,
          ),
        );
      }
      final day = found;
      final isCurrentWorkout =
          workout != null && workout.session.programDayId == day.day.id;
      final isCurrent = current.contains(day.day.id);
      final state = day.isCompleted
          ? AzmPlanDayState.done
          : isCurrent
          ? AzmPlanDayState.current
          : AzmPlanDayState.locked;
      return PlanSlot.day(
        day: position,
        chipKey: Key('schedule-day-${day.day.id}'),
        state: state,
        seconds: day.day.workout?.estimatedDurationSeconds,
        semanticLabel: _daySemantics(l10n, day.day, <String>[
          formatLongDate(context, day.date),
          stateLabel(day),
          if (day.hasActiveSession || isCurrentWorkout)
            l10n.scheduleDayActiveOnServer,
        ], ordinal: dayList),
        onTap: state == AzmPlanDayState.locked
            ? () => _showLocked(context, l10n.rp2PlanDayLockedHint)
            : () => context.go(
                isCurrentWorkout && workout.isRunning
                    ? workoutPlayerLocation
                    : workoutPreviewLocation(day.day.id),
              ),
      );
    }

    final weeks = <Widget>[
      for (var week = 1; week <= weekCount; week++)
        () {
          final inWeek = schedule.days
              .where((day) => day.day.weekNumber == week)
              .toList(growable: false);
          final done = inWeek.where((day) => day.isCompleted).length;
          return PlanWeekBlock(
            week: week,
            reached: week <= currentWeek,
            currentSlot: goDay?.day.weekNumber == week
                ? goDay?.day.dayNumber
                : null,
            trophyEarned: inWeek.isNotEmpty && done == inWeek.length,
            slots: <PlanSlot>[
              for (var position = 1; position <= 7; position++)
                slot(week, position),
            ],
          );
        }(),
    ];

    final adjustEntries = adjustPlanMenuEntries(context, ref, schedule);
    final switching = ref.watch(levelSwitchControllerProvider).busy;
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(activeEnrollmentProvider);
        ref.invalidate(enrollmentSessionsProvider(schedule.enrollment.id));
      },
      child: _PlanScaffold(
        listKey: const Key('program-schedule'),
        mediaKey: AzmMediaKey.program(
          schedule.enrollment.release.id,
          role: AzmMediaRole.hero,
        ),
        title: title,
        daysLeft: daysLeft,
        progress: progress,
        levelEntry: _scheduleLevelEntry(context, ref, schedule),
        onMenuSelected: dayList
            ? null
            : () => showRestartPlanSheet(
                context,
                target: PlanRestartTarget(
                  enrollmentId: schedule.enrollment.id,
                  programReleaseId: release.id,
                  movesToNewRelease: release.isRetired,
                ),
                scheduleLocation: programScheduleLocation,
              ),
        pinnedControls: dayList
            ? null
            : ScheduleControlsEntry(
                schedule: schedule,
                title: title,
                busy: action.busy || switching,
                onLeave: () =>
                    _leave(context, controller, schedule.enrollment.id),
              ),
        // The reference's coach line; AZM puts the enrolment's start and the
        // count of workouts done there.
        coachMessage:
            '${l10n.scheduleStartedOn(formatLongIsoDate(context, schedule.enrollment.startedOn))} · '
            '${l10n.homeProgress(schedule.completedCount, schedule.days.length)}',
        menu: action.busy || switching
            ? const <PopupMenuEntry<VoidCallback>>[]
            : <PopupMenuEntry<VoidCallback>>[
                // DR7c (p042): this plan's restart comes first.
                restartPlanMenuItem(
                  context,
                  PlanRestartTarget(
                    enrollmentId: schedule.enrollment.id,
                    programReleaseId: release.id,
                    movesToNewRelease: release.isRetired,
                  ),
                  wrap: !dayList,
                ),
                if (dayList) ...adjustEntries,
                // §F.4: Restart progress from the programme's ⋮ menu (the
                // Workout settings row is PF3's).
                if (dayList)
                  PopupMenuItem<VoidCallback>(
                    key: const Key('schedule-restart-progress'),
                    value: () => showRestartProgressSheet(context),
                    child: Text(l10n.prg2RestartRow),
                  ),
                if (dayList)
                  PopupMenuItem<VoidCallback>(
                    key: const Key('schedule-leave'),
                    value: () =>
                        _leave(context, controller, schedule.enrollment.id),
                    child: Text(l10n.actionLeaveProgram),
                  ),
              ],
        sections: <Widget>[
          if (release.isRetired) ...<Widget>[
            // S14-D06: the superseded release keeps serving this enrollment;
            // say so, do not ask the user to re-enroll.
            AzmCard(
              key: const Key('schedule-program-updated'),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    Icons.new_releases_outlined,
                    color: context.azmSurfaces.accent,
                  ),
                  const SizedBox(width: AzmTokens.spaceSm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          l10n.programUpdatedTitle,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: AzmTokens.spaceXs),
                        Text(l10n.programUpdatedBody),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AzmTokens.spaceMd),
          ],
          if (schedule.days.isEmpty)
            Text(l10n.scheduleEmpty)
          else if (dayList)
            ProgramDayList(
              slots: <PlanSlot>[
                for (var o = 1; o <= programSpan(release, mapStyle); o++)
                  slot(ordinalWeek(o), ordinalPosition(o)),
              ],
            )
          else
            ...weeks,
        ],
        footer: _PlanFooter(
          failure: action.failure,
          busy: action.busy || switching,
          children: <Widget>[
            if (runningDayId != null)
              AzmPrimaryButton(
                key: const Key('schedule-go'),
                minHeight: azmProminentButtonHeight,
                label: l10n.actionResumeWorkout,
                onPressed: () => context.go(workoutPlayerLocation),
              )
            else if (schedule.allCompleted || goDay == null)
              AzmPrimaryButton(
                key: const Key('schedule-choose-next'),
                minHeight: azmProminentButtonHeight,
                label: l10n.actionChooseNextProgram,
                onPressed: () => context.go(AzmRoutes.programsPath),
              )
            else if (!dayList)
              // DR6 (p043): a day list starts from its current row's Start.
              AzmPrimaryButton(
                key: const Key('schedule-go'),
                minHeight: azmProminentButtonHeight,
                label: l10n.rp2PlanGo,
                onPressed: () =>
                    context.go(workoutPreviewLocation(goDay.day.id)),
              ),
          ],
        ),
      ),
    );
  }
}

/// The plan's level (CL1b, PAR1-Q4): the enrolled programme's own level;
/// in a family with several levels a choice switches the enrolment
/// (RFC-0009 §C.3.3). Not offered while a workout runs on this plan.
Widget _scheduleLevelEntry(
  BuildContext context,
  WidgetRef ref,
  ProgramSchedule schedule,
) {
  final release = schedule.enrollment.release;
  final family = familyOfRelease(
    ref.watch(programFamiliesProvider).valueOrNull ?? const <ProgramFamily>[],
    release.id,
  );
  final listing = family?.members
      .where((member) => member.release.id == release.id)
      .firstOrNull;
  final level = listing?.level ?? programDifficulty(release.difficulty);
  final workout = ref.watch(activeWorkoutControllerProvider);
  final running = workout != null && workout.isRunning;
  final busy =
      ref.watch(levelSwitchControllerProvider).busy ||
      ref.watch(enrollmentActionControllerProvider).busy;
  return ProgramLevelEntry(
    level: level,
    busy: busy,
    onSelected: family == null || !family.hasLevels || running
        ? null
        : () async {
            final sibling = await showProgramLevelSheet(
              context,
              family: family,
              current: level,
            );
            if (sibling == null || !context.mounted) return;
            await runLevelSwitch(
              context,
              enrollment: schedule.enrollment,
              completedCount: schedule.completedCount,
              target: sibling,
            );
          },
  );
}

// ---------------------------------------------------------------------------
// Shared state widgets — `AzmStateView` (STATE-01/02/03) instead of the
// bespoke loading/error/empty layouts these screens carried before.
// ---------------------------------------------------------------------------

class _Loading extends StatelessWidget {
  const _Loading();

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

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.error, required this.onRetry});

  final Object? error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final failure = error is AzmFailure
        ? error! as AzmFailure
        : const AzmFailure(kind: AzmErrorKind.unknown);
    return AzmStateView(
      icon: failure.kind == AzmErrorKind.network
          ? Icons.cloud_off_outlined
          : Icons.error_outline,
      tone: AzmStateTone.danger,
      title: failure.kind == AzmErrorKind.network
          ? l10n.stateOffline
          : l10n.error_kind_unknown,
      message: failure.localizedMessage(l10n),
      primaryActionLabel: l10n.actionRetry,
      onPrimaryAction: onRetry,
    );
  }
}

class _MessageState extends StatelessWidget {
  const _MessageState({
    required this.icon,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return AzmStateView(
      icon: icon,
      title: l10n.stateEmpty,
      message: message,
      primaryActionLabel: actionLabel,
      onPrimaryAction: onAction,
    );
  }
}
