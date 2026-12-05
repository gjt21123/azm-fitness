import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/state/unit_system.dart';
import '../../../app/theme/azm_scale.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/catalog.dart';
import '../../../core/models/free_workout.dart';
import '../../../core/models/profile.dart';
import '../../../core/models/workout.dart';
import '../../../core/models/workout_release.dart';
import '../../../core/ui/azm_media_slot.dart';
import '../../../core/ui/azm_bottom_sheet.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_card.dart';
import '../../../core/ui/azm_pill.dart';
import '../../catalog/application/exercise_catalog_controller.dart';
import '../../catalog/presentation/discover_screen.dart'
    show DiscoverWorkoutRow;
import '../../catalog/presentation/exercise_screens.dart' show difficultyLabel;
import '../../catalog/presentation/free_workout_screens.dart'
    show freeWorkoutListingsProvider;
import '../../health_connect/presentation/health_connect_widgets.dart';
import '../../paywall/application/paywall_offer_controller.dart';
import '../../paywall/presentation/paywall_offer_card.dart';
import '../../programs/application/program_controller.dart';
import '../../progress/application/progress_controller.dart'
    show sessionHistoryProvider;
import '../../reminders/presentation/reminder_offer_card.dart';
import '../../review/application/review_prompt_controller.dart';
import '../application/active_workout_controller.dart';
import '../application/workout_preferences.dart';
import '../application/workout_substitutions.dart';
import '../data/workout_edits_store.dart';
import '../domain/local_workout_session.dart';
import '../domain/exercise_replacement.dart' show convertReplacedTarget;
import '../domain/workout_edits.dart';
import 'exercise_info_sheet.dart';
import 'feedback/feedback_suggestion_card.dart';
import 'feedback/quit_reason_sheet.dart';
import 'feedback/session_feel_card.dart';
import 'next_workout_prompt.dart';
import 'replace_exercise_sheet.dart';
import 'result_cards.dart';
import 'workout_common.dart';
import 'workout_labels.dart';
import 'workout_media.dart';
import 'workout_settings_sheet.dart';

export 'player_screen.dart' show WorkoutPlayerScreen;

/// The player route.
String get workoutPlayerLocation =>
    '${AzmRoutes.workoutPath}/${AzmRoutes.workoutPlayerPath}';

/// The summary route.
String get workoutSummaryLocation =>
    '${AzmRoutes.workoutPath}/${AzmRoutes.workoutSummaryPath}';

/// The preview route for one program day.
String workoutPreviewLocation(String programDayId) => Uri(
  path: AzmRoutes.workoutPath,
  queryParameters: <String, String>{
    AzmRoutes.workoutDayParameter: programDayId,
  },
).toString();

/// The Discover list of free workouts (UI-18), offered after a free one.
const String freeWorkoutsLocation =
    '${AzmRoutes.exercisesPath}/${AzmRoutes.freeWorkoutsPath}';

// ---------------------------------------------------------------------------
// UI-10: workout preview (RP3: d023, d024, d132, d129; RP3b: p093, p022,
// p026, p033, p104)
// ---------------------------------------------------------------------------

/// The blocks, duration and exercises of one program day, and the start.
/// PRG2-F04: whether a programme day's preview shows its sequence lock
/// (RFC-0010 §E.1) instead of Start. Always on in the app, where the server
/// refuses a locked day; a test container turns it off together with
/// `MockBackend.enforceSequentialUnlock`, because the fixture flows start
/// day 2 directly.
final previewSequenceLockProvider = Provider<bool>((ref) => true);

class WorkoutPreviewScreen extends ConsumerWidget {
  const WorkoutPreviewScreen({required this.programDayId, super.key});

  /// Null when the route was opened without a day.
  final String? programDayId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final schedule = ref.watch(programScheduleProvider);
    return schedule.when(
      loading: () => const _PreviewStateScaffold(child: WorkoutLoading()),
      error: (error, _) => _PreviewStateScaffold(
        child: WorkoutErrorState(
          error: error,
          onRetry: () async => ref.invalidate(activeEnrollmentProvider),
        ),
      ),
      data: (value) {
        if (value == null) {
          return _PreviewStateScaffold(
            child: WorkoutMessageState(
              icon: Icons.list_alt_outlined,
              message: l10n.workoutNoEnrollment,
              actionLabel: l10n.actionBrowsePrograms,
              onAction: () => context.go(AzmRoutes.programsPath),
            ),
          );
        }
        final day = programDayId == null ? null : value.dayById(programDayId!);
        if (day == null) {
          return _PreviewStateScaffold(
            child: WorkoutMessageState(
              icon: Icons.event_busy_outlined,
              message: l10n.workoutDayNotInProgram,
              actionLabel: l10n.actionViewSchedule,
              onAction: () => context.go(
                '${AzmRoutes.programsPath}/${value.enrollment.release.id}/${AzmRoutes.programSchedulePath}',
              ),
            ),
          );
        }
        return _PreviewBody(
          enrollmentId: value.enrollment.id,
          day: day,
          schedule: value,
        );
      },
    );
  }
}

/// The loading, error and empty states keep the plain app bar.
class _PreviewStateScaffold extends StatelessWidget {
  const _PreviewStateScaffold({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(AppL10n.of(context).screenWorkoutPreview)),
      body: SafeArea(child: child),
    );
  }
}

class _PreviewBody extends ConsumerWidget {
  const _PreviewBody({
    required this.enrollmentId,
    required this.day,
    required this.schedule,
  });

  final String enrollmentId;
  final ScheduleDay day;
  final ProgramSchedule schedule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final release = ref.watch(workoutReleaseProvider(day.day.workoutReleaseId));
    return release.when(
      loading: () => const _PreviewStateScaffold(child: WorkoutLoading()),
      error: (error, _) => _PreviewStateScaffold(
        child: WorkoutErrorState(
          error: error,
          onRetry: () async =>
              ref.invalidate(workoutReleaseProvider(day.day.workoutReleaseId)),
        ),
      ),
      data: (value) => value == null
          ? _PreviewStateScaffold(
              child: WorkoutMessageState(
                icon: Icons.inbox_outlined,
                message: l10n.workoutUnavailable,
                actionLabel: l10n.actionRetry,
                onAction: () => ref.invalidate(
                  workoutReleaseProvider(day.day.workoutReleaseId),
                ),
              ),
            )
          : _PreviewContent(
              release: value,
              // PF1 (`p022`, `p137`): "Day N" in the programme's order, with
              // the programme's title under it.
              title: l10n.pf1DayTitle(schedule.days.indexOf(day) + 1),
              programDay: true,
              programmeIntro: schedule
                  .enrollment
                  .release
                  .translations
                  .firstOrNull
                  ?.description,
              subtitle:
                  schedule.enrollment.release.translations.firstOrNull?.title ??
                  scheduleDayLabel(l10n, day.day),
              level: programLevel(schedule.enrollment.release.difficulty),
              dayCompleted: day.isCompleted,
              // PRG2-F04: a day after the frontier (RFC-0010 §E.1), reached
              // by a deep link, shows its lock instead of Start.
              dayLocked: day.isLocked && ref.watch(previewSequenceLockProvider),
              // PRG1: a partial session of this day in this (active)
              // enrolment can be continued (RFC-0010 §C.5).
              resumeMatch: (session) =>
                  session.enrollmentId == enrollmentId &&
                  session.planDayId == day.day.id,
              editsScope: workoutEditsScope(
                enrollmentId: enrollmentId,
                workoutReleaseId: value.id,
              ),
              onStart:
                  (controller, locale, substitutions, order, edits, swaps) =>
                      controller.start(
                        enrollmentId: enrollmentId,
                        programDayId: day.day.id,
                        release: value,
                        contentLocale: locale,
                        substitutions: substitutions,
                        itemOrder: order,
                        targetEdits: edits,
                        replacements: swaps,
                      ),
            ),
    );
  }
}

/// UI-10 for a free workout (`/workout?release=<id>`, RFC-0003 §4.5): the
/// same preview, read by release id, starting with no enrolment.
class FreeWorkoutPreviewScreen extends ConsumerWidget {
  const FreeWorkoutPreviewScreen({required this.workoutReleaseId, super.key});

  final String workoutReleaseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final release = ref.watch(workoutReleaseProvider(workoutReleaseId));
    // PF1: the listing read gives the level (`p093`) and "You may like"
    // (`p075`); both are left out while it loads or fails.
    final listings = ref
        .watch(
          freeWorkoutListingsProvider(ref.watch(activeContentLocaleProvider)),
        )
        .valueOrNull;
    FreeWorkoutListing? listing;
    for (final row in listings ?? const <FreeWorkoutListing>[]) {
      if (row.workoutReleaseId == workoutReleaseId) listing = row;
    }
    return release.when(
      loading: () => const _PreviewStateScaffold(child: WorkoutLoading()),
      error: (error, _) => _PreviewStateScaffold(
        child: WorkoutErrorState(
          error: error,
          onRetry: () async =>
              ref.invalidate(workoutReleaseProvider(workoutReleaseId)),
        ),
      ),
      data: (value) => value == null
          ? _PreviewStateScaffold(
              child: WorkoutMessageState(
                icon: Icons.inbox_outlined,
                message: l10n.freeWorkoutNotFound,
                actionLabel: l10n.freeWorkoutPlayerMoreWorkouts,
                onAction: () => context.go(freeWorkoutsLocation),
              ),
            )
          : _PreviewContent(
              release: value,
              level: listing?.difficulty,
              // PRG1: a partial free session of this release.
              resumeMatch: (session) =>
                  session.isFree &&
                  !session.isCustom &&
                  session.workoutRelease?.id == value.id,
              related: listing == null
                  ? const <FreeWorkoutListing>[]
                  : relatedFreeWorkouts(listing, listings!),
              editsScope: workoutEditsScope(
                enrollmentId: null,
                workoutReleaseId: value.id,
              ),
              onStart:
                  (controller, locale, substitutions, order, edits, swaps) =>
                      controller.startFree(
                        release: value,
                        contentLocale: locale,
                        substitutions: substitutions,
                        itemOrder: order,
                        targetEdits: edits,
                        replacements: swaps,
                      ),
            ),
    );
  }
}

/// Starts the programme day or the free workout a preview shows, with the
/// user's substitutions (SF2c, DEF-07), drag order (RP3), "Edit" targets
/// (RP3b) and replaced exercises (RX1).
typedef PreviewStart = Future<void> Function(
  ActiveWorkoutController controller,
  String locale,
  Map<String, ExerciseReleaseSummary> substitutions,
  List<String> itemOrder,
  Map<String, num> targetEdits,
  Map<String, ExerciseReleaseSummary> replacements,
);

/// A programme's `difficulty` as a level, null for a value this build does
/// not know.
ExerciseDifficulty? programLevel(String difficulty) => switch (difficulty) {
  'beginner' => ExerciseDifficulty.beginner,
  'intermediate' => ExerciseDifficulty.intermediate,
  'advanced' => ExerciseDifficulty.advanced,
  _ => null,
};

/// How many workouts "You may like" lists (PF1-D06).
const int maxRelatedWorkouts = 6;

/// "You may like" (`p075`) for [listing]: the other listed free workouts of
/// the same area, then of the same focus, in the listing's order.
List<FreeWorkoutListing> relatedFreeWorkouts(
  FreeWorkoutListing listing,
  List<FreeWorkoutListing> listings,
) {
  final others = <FreeWorkoutListing>[
    for (final row in listings)
      if (row.workoutId != listing.workoutId) row,
  ];
  return <FreeWorkoutListing>[
    for (final row in others)
      if (listing.area != null && row.area == listing.area) row,
    for (final row in others)
      if ((listing.area == null || row.area != listing.area) &&
          row.focus == listing.focus)
        row,
  ].take(maxRelatedWorkouts).toList(growable: false);
}

/// The 1.8.0 preview (`p093`, `p022`; RP3b over RP3's d023/d024; PF1): the
/// dark hero (AZM's ink, no photo) with Back and ⋮ ("Edit plan", `p025`)
/// under a white sheet with a rounded top; on the sheet the title ("Day N"
/// for a programme day) with the workout-settings icon (`p033`), minutes ·
/// exercises · level, the collapsible introduction, the inline Start
/// (pinned at the bottom once it scrolls away), then "Exercises" with
/// "Edit ›" (`p026`) and the rows grouped into warm-up, training and
/// cool-down sections where the content marks them. A row (101 dp: drag
/// handle, 91 × 79 media, name, target, ⇄) opens the info sheet (d130); ⇄
/// opens the RX1 replace sheet; the handles reorder the exercises inside
/// their block before the start. A list without sections folds to three
/// rows with "Show all" (`p075`), and a free workout ends with "You may
/// like". A resumed workout shows "Continue · x% done" and "Restart"
/// in a reserved safe-area footer from first paint (DR16, `p074`/`p104`).
class _PreviewContent extends ConsumerStatefulWidget {
  const _PreviewContent({
    required this.release,
    required this.onStart,
    required this.editsScope,
    this.title,
    this.subtitle,
    this.level,
    this.programDay = false,
    this.programmeIntro,
    this.related = const <FreeWorkoutListing>[],
    this.dayCompleted = false,
    this.dayLocked = false,
    this.resumeMatch,
  });

  final WorkoutReleaseView release;
  final PreviewStart onStart;
  final String editsScope;

  /// "Day N" for a programme day; the workout's title otherwise.
  final String? title;
  final String? subtitle;
  final String? programmeIntro;
  final ExerciseDifficulty? level;

  /// DR5 (`p022` against `p093`/`p075`): a programme day shows «اليوم N»
  /// alone (the programme, its level and the notes behind ⓘ, D-060 Q4),
  /// every row with its handle and ⇄, unfolded; a free workout shows its
  /// level and introduction, rows without handle or ⇄, folded to three
  /// rows across its sections.
  final bool programDay;

  /// "You may like" (`p075`): free workouts of the same area or focus.
  final List<FreeWorkoutListing> related;
  final bool dayCompleted;

  /// PRG2-F04: the programme day is locked by sequence (RFC-0010 §E.1):
  /// the preview stays readable and offers no Start.
  final bool dayLocked;

  /// PRG1: which History sessions are this workout's
  /// ([WorkoutPreviewFooterAction.resumeMatch]).
  final bool Function(WorkoutSessionSummary session)? resumeMatch;

  @override
  ConsumerState<_PreviewContent> createState() => _PreviewContentState();
}

/// How many rows a folded list shows (`p075`).
const int _foldedRows = 3;

class _PreviewContentState extends ConsumerState<_PreviewContent> {
  bool _showAll = false;

  WorkoutReleaseView get release => widget.release;
  String get editsScope => widget.editsScope;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final workout = ref.watch(activeWorkoutControllerProvider);
    final estimate = release.estimatedDurationSeconds;
    final substitutions = ref.watch(previewSubstitutionsProvider(release.id));
    final order = ref.watch(previewOrderProvider(release.id));
    final edits = ref.watch(workoutEditsForScopeProvider(editsScope));
    final replacements = ref.watch(
      workoutReplacementsForScopeProvider(editsScope),
    );
    final blocks = _orderedBlocks(release, order);
    // Before the start only: `start_workout` is the one place a
    // substitution is accepted (SF2c-D03), and the order and the edits are
    // the device's.
    final editable = workout == null;
    final entries = _previewInfoEntries(
      blocks,
      substitutions: substitutions,
      replacements: replacements,
      edits: edits,
    );
    // Where each block's rows start in [entries].
    final firstEntries = <int>[];
    var count = 0;
    for (final block in blocks) {
      firstEntries.add(count);
      count += block.items.length;
    }
    // RP3b: 1.8.0's sections. A workout whose blocks are all training has
    // one untitled section (the "Exercises" title above it).
    final sectioned = blocks.any(
      (b) => _sectionOf(b.block.blockKind) != _PreviewSection.training,
    );
    // DR5 (`p075`, `p022`): a free workout folds to three rows across its
    // sections; a programme day lists every row.
    final foldable = !widget.programDay && count > _foldedRows;
    var remaining = foldable && !_showAll ? _foldedRows : count;
    // RX1: an item with a known exercise can be replaced from the page.
    final canEdit =
        editable &&
        release.orderedBlocks.any(
          (b) => b.orderedItems.any(
            (item) =>
                TargetEditRange.forKind(item.targetKind) != null ||
                item.exercise != null,
          ),
        );

    final slivers = <Widget>[];
    _PreviewSection? section;
    for (final (b, block) in blocks.indexed) {
      if (remaining <= 0) break;
      final next = _sectionOf(block.block.blockKind);
      if (sectioned && next != section) {
        section = next;
        slivers.add(SliverToBoxAdapter(child: _SectionTitle(section: next)));
      }
      if (block.block.rounds > 1) {
        slivers.add(
          SliverToBoxAdapter(child: _BlockCaption(block: block.block)),
        );
      }
      final visible = block.items.length < remaining
          ? block.items.length
          : remaining;
      remaining -= visible;
      slivers.add(
        _BlockRows(
          block: block,
          visible: visible,
          firstEntry: firstEntries[b],
          entries: entries,
          substitutions: substitutions,
          replacements: replacements,
          edits: edits,
          editable: editable && widget.programDay,
          compact: !widget.programDay,
          onSubstitute: editable && widget.programDay
              ? (item) => _chooseReplacement(context, item)
              : null,
          onReorder: (from, to) =>
              _reorder(ref, blocks, block.block.id, from, to),
        ),
      );
    }
    if (foldable) {
      slivers.add(
        SliverToBoxAdapter(
          child: Center(
            child: TextButton.icon(
              key: const Key('workout-preview-show-all'),
              style: TextButton.styleFrom(
                foregroundColor: context.azmSurfaces.accent,
                minimumSize: const Size(82, 51),
              ),
              onPressed: () => setState(() => _showAll = !_showAll),
              icon: Icon(_showAll ? Icons.expand_less : Icons.expand_more),
              label: Text(_showAll ? l10n.pf1ShowLess : l10n.pf1ShowAll),
            ),
          ),
        ),
      );
    }
    if (widget.related.isNotEmpty) {
      slivers.add(SliverToBoxAdapter(child: _YouMayLike(widget.related)));
    }

    // Both local paused sessions (p104) and resumable History (p074) keep
    // their actions outside the content viewport. Use the footer's exact
    // eligibility rule, including a locked day and pending-sync sessions.
    final history = widget.resumeMatch == null || workout != null
        ? null
        : latestResumableSession(
            ref.watch(sessionHistoryProvider).valueOrNull,
            widget.resumeMatch!,
          );
    final resume = workout != null
        ? workout.isRunning && workout.plan.workoutReleaseId == release.id
        : !widget.dayLocked && history != null;
    final notes = release.translation?.notes;
    final intro = notes != null && notes.trim().isNotEmpty
        ? notes
        : widget.programmeIntro;
    final title =
        widget.title ?? release.translation?.title ?? l10n.screenWorkoutPreview;
    final onEditPlan = canEdit
        ? () => _openEdit(context, blocks, substitutions)
        : null;
    return WorkoutPreviewLayout(
      scrollKey: const Key('workout-preview'),
      footerKey: const Key('workout-preview-footer'),
      title: title,
      alwaysPinned: resume,
      heroHeight: resume ? 230 : null,
      onEditPlan: onEditPlan,
      mediaKey: AzmMediaKey.workout(release.id, role: AzmMediaRole.hero),
      header: (action) => _PreviewHeader(
        title: title,
        subtitle: widget.subtitle,
        exercises: release.mainPartItemCount,
        minutes: estimate == null ? null : workoutMinutesFor(estimate),
        level: widget.level,
        dayCompleted: widget.dayCompleted,
        notes: resume ? intro : notes,
        resume: resume,
        programDay: widget.programDay,
        action: action,
        onEdit: onEditPlan,
      ),
      action: WorkoutPreviewFooterAction(
        isSameWorkout: (current) => current.plan.workoutReleaseId == release.id,
        workout: workout,
        locked: widget.dayLocked,
        resumeMatch: widget.resumeMatch,
        onStart: () async {
          final controller = ref.read(activeWorkoutControllerProvider.notifier);
          await widget.onStart(
            controller,
            ref.read(activeContentLocaleProvider),
            ref.read(previewSubstitutionsProvider(release.id)),
            ref.read(previewOrderProvider(release.id)),
            ref.read(workoutEditsForScopeProvider(editsScope)),
            ref.read(workoutReplacementsForScopeProvider(editsScope)),
          );
          if (context.mounted) context.go(workoutPlayerLocation);
        },
      ),
      slivers: slivers,
    );
  }

  /// The blocks in published order, each with its items in the user's drag
  /// order ([previewOrderProvider]).
  static List<_OrderedBlock> _orderedBlocks(
    WorkoutReleaseView release,
    List<String> order,
  ) {
    final rank = <String, int>{
      for (final (index, id) in order.indexed) id: index,
    };
    return <_OrderedBlock>[
      for (final block in release.orderedBlocks)
        _OrderedBlock(
          block: block,
          items: <WorkoutItemView>[...block.orderedItems]
            ..sort((a, b) {
              final ra = rank[a.id] ?? order.length + a.sortOrder;
              final rb = rank[b.id] ?? order.length + b.sortOrder;
              return ra.compareTo(rb);
            }),
        ),
    ];
  }

  /// Moves one item inside its block and stores the whole display order.
  void _reorder(
    WidgetRef ref,
    List<_OrderedBlock> blocks,
    String blockId,
    int from,
    int to,
  ) => _reorderPreviewItems(ref, release.id, blocks, blockId, from, to);

  /// "Edit ›" and ⋮ "Edit plan" (`p025`, `p026`): the edit page over the
  /// preview.
  Future<void> _openEdit(
    BuildContext context,
    List<_OrderedBlock> blocks,
    Map<String, ExerciseReleaseSummary> substitutions,
  ) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'workout-edit'),
        builder: (_) => _WorkoutEditScreen(scope: editsScope, release: release),
      ),
    );
  }

  /// ⇄ on a row (PF1, `p022`): the RX1 replace sheet for [item].
  Future<void> _chooseReplacement(BuildContext context, WorkoutItemView item) =>
      replacePreviewItem(
        context,
        ref,
        scope: editsScope,
        workoutReleaseId: release.id,
        item: item,
      );
}

/// Every row of [blocks] as the info sheet walks them, with the exercise and
/// target the user chose.
List<ExerciseInfoEntry> _previewInfoEntries(
  List<_OrderedBlock> blocks, {
  required Map<String, ExerciseReleaseSummary> substitutions,
  required Map<String, ExerciseReleaseSummary> replacements,
  required Map<String, num> edits,
}) => <ExerciseInfoEntry>[
  for (final block in blocks)
    for (final item in block.items)
      ExerciseInfoEntry(
        exercise:
            replacements[item.id] ?? substitutions[item.id] ?? item.exercise,
        item: _snapshotOf(item, edits[item.id]),
      ),
];

/// Moves one item of [blockId] from [from] to [to] (Flutter's classic
/// insertion index) and stores the whole display order of [workoutReleaseId].
void _reorderPreviewItems(
  WidgetRef ref,
  String workoutReleaseId,
  List<_OrderedBlock> blocks,
  String blockId,
  int from,
  int to,
) {
  final ids = <String>[];
  for (final block in blocks) {
    final items = <String>[for (final item in block.items) item.id];
    if (block.block.id == blockId) {
      final moved = items.removeAt(from);
      items.insert(to > from ? to - 1 : to, moved);
    }
    ids.addAll(items);
  }
  ref.read(previewOrderProvider(workoutReleaseId).notifier).state = ids;
}

/// Opens the RX1 replace sheet for [item] (PF1: from every preview row, the
/// edit page and the info sheet) and keeps the choice, one per item:
///
/// - the planned exercise back clears both the SF2c substitution and the
///   RX1 replacement;
/// - one of the item's named alternatives (SF2c) stays a substitution, so
///   `start_workout` records it on the server (PF1-D04);
/// - any other exercise is an RX1 replacement, kept on this device.
Future<void> replacePreviewItem(
  BuildContext context,
  WidgetRef ref, {
  required String scope,
  required String workoutReleaseId,
  required WorkoutItemView item,
}) async {
  final planned = item.exercise;
  if (planned == null) return;
  final substitutions = previewSubstitutionsProvider(workoutReleaseId);
  final current =
      ref.read(workoutReplacementsForScopeProvider(scope))[item.id] ??
      ref.read(substitutions)[item.id] ??
      planned;
  final choice = await showReplaceExerciseSheet(
    context,
    current: current,
    planned: planned,
  );
  if (choice == null) return;
  ExerciseReleaseSummary? named;
  for (final alternative in planned.namedAlternatives) {
    if (alternative.exerciseId == choice.exerciseId) named = alternative;
  }
  final nextSubstitutions = <String, ExerciseReleaseSummary>{
    ...ref.read(substitutions),
  };
  if (named == null) {
    nextSubstitutions.remove(item.id);
  } else {
    nextSubstitutions[item.id] = named;
  }
  ref.read(substitutions.notifier).state = nextSubstitutions;
  await ref
      .read(workoutReplacementsControllerProvider.notifier)
      .setReplacement(
        scope,
        item.id,
        choice.exerciseId == planned.exerciseId || named != null
            ? null
            : choice,
      );
}

/// The item's snapshot as the preview shows it, with the user's [target]
/// from the "Edit" page on top.
ItemSnapshot _snapshotOf(
  WorkoutItemView item, [
  num? target,
  ExerciseReleaseSummary? replacement,
]) {
  final edited = effectiveItem(
    ItemSnapshot(
      sortOrder: item.sortOrder,
      targetKind: item.targetKind,
      targetMin: item.targetMin,
      targetMax: item.targetMax,
      sets: item.sets,
      restSeconds: item.restSeconds,
      tempo: item.tempo,
      // CL1a-F04: snapshot v3's flags reach the labels.
      perSide: item.perSide,
      targetRpe: item.targetRpe,
    ),
    target: target,
  );
  final planned = item.exercise;
  // PF1-F03: a replaced row shows the target the player will play, in the
  // replacement's unit (the same rule as [PlannedExercise.editedItem]).
  if (replacement == null || planned == null) return edited;
  return convertReplacedTarget(
    edited,
    planned: planned,
    replacement: replacement,
  );
}

class _OrderedBlock {
  const _OrderedBlock({required this.block, required this.items});

  final WorkoutBlockView block;
  final List<WorkoutItemView> items;
}

/// 1.8.0's three preview sections (`p022`).
enum _PreviewSection { warmup, training, cooldown }

_PreviewSection _sectionOf(BlockKind kind) => switch (kind) {
  BlockKind.warmup => _PreviewSection.warmup,
  BlockKind.cooldown => _PreviewSection.cooldown,
  BlockKind.straight ||
  BlockKind.circuit ||
  BlockKind.unknown => _PreviewSection.training,
};

/// The hero (`p093`): 183 dp of AZM's ink under the status bar (1.8.0 shows
/// a photo; D-043 never copies it) with the back control, ending in the
/// white sheet's 18 dp rounded top; it collapses into the 56 dp white bar
/// with the 19 bold title beside Back. PF1 (`p022`, `p023`, `p025`): the ⋮
/// at the end, a round dark disc on the hero and a plain glyph in the bar,
/// opens the dark menu with "Edit plan" when [onEditPlan] is set. Public for
/// the custom preview (CW1b-2), which shares this layout.
class WorkoutPreviewHeroDelegate extends SliverPersistentHeaderDelegate {
  WorkoutPreviewHeroDelegate({
    required this.title,
    required this.topPadding,
    required this.canPop,
    required this.surfaces,
    required this.textTheme,
    this.onEditPlan,
    this.mediaKey,
    this.expanded = _expanded,
  });

  final String title;
  final double topPadding;

  /// DR5: the hero's height under the status bar, 183 dp at 425 dp wide
  /// and shrunk on a narrower phone (D-060 Q2).
  final double expanded;
  final bool canPop;
  final AzmSurfaces surfaces;
  final TextTheme textTheme;
  final VoidCallback? onEditPlan;

  /// DR2: the workout's hero for MEDIA1's resolver (RFC-0011 §C.5).
  final AzmMediaKey? mediaKey;

  /// DR2 (`p022`, `p093`): the hero's placeholder figure.
  static const AzmMediaFigure figure = AzmMediaFigure.asset(
    'assets/exercise_media/placeholder_jumping_jack.svg',
  );

  /// The disc behind Back and ⋮ on the hero (`p022`: grey discs with white
  /// glyphs): `ink` at 45 % over the light well reads `#8E8E8E`, white on it
  /// 3.3:1 (graphic AA).
  static final Color heroDisc = AzmTokens.ink.withValues(alpha: 0.45);

  static const double _expanded = 183;
  static const double _collapsed = 56;
  static const double _sheetTop = AzmTokens.radiusCardLarge;

  @override
  double get maxExtent => topPadding + expanded;

  @override
  double get minExtent => topPadding + _collapsed;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final range = maxExtent - minExtent;
    final t = range <= 0 ? 1.0 : (shrinkOffset / range).clamp(0.0, 1.0);
    // DR2 (D-060 Q1): the light media slot instead of the black block.
    final background = Color.lerp(
      AzmMediaSlot.wellColor(context),
      surfaces.card,
      t,
    )!;
    final foreground = Color.lerp(
      AzmTokens.surface,
      Theme.of(context).colorScheme.onSurface,
      t,
    )!;
    final disc = Color.lerp(heroDisc, Colors.transparent, t)!;
    final collapsedOpacity = ((t - 0.5) * 2).clamp(0.0, 1.0);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        border: t >= 1
            ? Border(bottom: BorderSide(color: surfaces.divider))
            : null,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (t < 1)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              bottom: _sheetTop * (1 - t),
              child: Opacity(
                opacity: 1 - t,
                child: AzmMediaSlot(
                  mediaKey: mediaKey,
                  figure: figure,
                  tone: AzmMediaTone.layer,
                  figureFraction: 0.78,
                  alignment: const Alignment(0, 0.6),
                ),
              ),
            ),
          if (t < 1)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: _sheetTop * (1 - t),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: surfaces.card,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(_sheetTop),
                  ),
                ),
              ),
            ),
          Positioned(
            top: topPadding,
            left: 0,
            right: 0,
            child: SizedBox(
              height: _collapsed,
              child: Row(
                children: <Widget>[
                  if (canPop)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 4),
                      child: BackButton(
                        color: foreground,
                        style: IconButton.styleFrom(backgroundColor: disc),
                      ),
                    )
                  else
                    const SizedBox(width: AzmTokens.spaceMd),
                  // Built only once the hero has mostly collapsed, so the
                  // title is in the tree once.
                  Expanded(
                    child: collapsedOpacity > 0
                        ? Opacity(
                            opacity: collapsedOpacity,
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleLarge?.copyWith(
                                color: foreground,
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  if (onEditPlan != null)
                    _PreviewMoreMenu(
                      foreground: foreground,
                      disc: disc,
                      onEditPlan: onEditPlan!,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(WorkoutPreviewHeroDelegate oldDelegate) =>
      oldDelegate.title != title ||
      oldDelegate.topPadding != topPadding ||
      oldDelegate.expanded != expanded ||
      oldDelegate.canPop != canPop ||
      oldDelegate.surfaces != surfaces ||
      oldDelegate.textTheme != textTheme ||
      oldDelegate.mediaKey != mediaKey ||
      (oldDelegate.onEditPlan == null) != (onEditPlan == null);
}

/// `p025`: the ⋮ (48 dp) and its menu, a dark rounded panel (162 × 45 dp)
/// with the pencil and "Edit plan" in white.
class _PreviewMoreMenu extends StatelessWidget {
  const _PreviewMoreMenu({
    required this.foreground,
    required this.disc,
    required this.onEditPlan,
  });

  final Color foreground;
  final Color disc;
  final VoidCallback onEditPlan;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 4),
      child: PopupMenuButton<void>(
        key: const Key('workout-preview-more'),
        tooltip: l10n.pf1MoreOptions,
        color: AzmTokens.charcoal,
        position: PopupMenuPosition.under,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
        ),
        icon: DecoratedBox(
          decoration: BoxDecoration(color: disc, shape: BoxShape.circle),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(Icons.more_vert, color: foreground),
          ),
        ),
        itemBuilder: (context) => <PopupMenuEntry<void>>[
          PopupMenuItem<void>(
            key: const Key('workout-preview-edit-plan'),
            onTap: onEditPlan,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(Icons.edit_outlined, color: AzmTokens.surface),
                const SizedBox(width: AzmTokens.spaceSm),
                Text(
                  l10n.pf1EditPlan,
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: AzmTokens.surface),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// PF1 (`p022`, `p023`, `p093`): the preview's page, shared by the
/// programme, free and custom previews. The hero ([WorkoutPreviewHeroDelegate])
/// over the white sheet; [header] places the [action] inline under the
/// stats (and the introduction); once that inline action scrolls under the
/// collapsed bar, the same action is pinned at the bottom. DR16 resumed
/// previews set [alwaysPinned] and omit the inline action from first paint.
class WorkoutPreviewLayout extends StatefulWidget {
  const WorkoutPreviewLayout({
    required this.scrollKey,
    required this.footerKey,
    required this.title,
    required this.header,
    required this.action,
    required this.slivers,
    this.onEditPlan,
    this.mediaKey,
    this.alwaysPinned = false,
    this.heroHeight,
    super.key,
  });

  /// DR2: the hero's media key (the workout release).
  final AzmMediaKey? mediaKey;

  /// DR16: resumed previews reserve a footer from the first frame.
  final bool alwaysPinned;

  /// Expanded bottom measured from the physical screen top, including inset.
  final double? heroHeight;

  final Key scrollKey;
  final Key footerKey;
  final String title;

  /// The top of the sheet, given the inline action to place.
  final Widget Function(Widget inlineAction) header;

  /// Start, or Restart and Continue (with any note above them).
  final Widget action;
  final List<Widget> slivers;
  final VoidCallback? onEditPlan;

  @override
  State<WorkoutPreviewLayout> createState() => _WorkoutPreviewLayoutState();
}

class _WorkoutPreviewLayoutState extends State<WorkoutPreviewLayout> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _inline = GlobalKey();
  bool _pinned = false;
  double? _inlineHeight;

  /// Where the inline action ends on the page at scroll offset 0. The slivers
  /// under the pinned hero move with the offset, so this and the offset
  /// place it without waiting for a layout.
  double? _inlineBottom;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_update);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Measures the inline action after a layout in which it is built.
  void _measure() {
    if (!mounted || _pinned || widget.alwaysPinned) return;
    final box = _inline.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    _inlineHeight = box.size.height;
    // Relative to this page, so a route transition's transform is left out.
    final page = context.findRenderObject();
    _inlineBottom =
        box.localToGlobal(Offset(0, box.size.height), ancestor: page).dy +
        offset;
    _update();
  }

  /// Pins the action once the inline one has gone under the collapsed bar.
  void _update() {
    if (widget.alwaysPinned) return;
    final bottom = _inlineBottom;
    if (bottom == null || !_scroll.hasClients) return;
    final bar =
        MediaQuery.paddingOf(context).top +
        WorkoutPreviewHeroDelegate._collapsed;
    final pinned = bottom - _scroll.offset <= bar;
    if (pinned != _pinned) setState(() => _pinned = pinned);
  }

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    final pinned = widget.alwaysPinned || _pinned;
    if (!pinned) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    }
    final inline = SizedBox(
      key: _inline,
      height: _pinned ? _inlineHeight : null,
      child: _pinned
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 8),
              child: widget.action,
            ),
    );
    return Scaffold(
      backgroundColor: surfaces.card,
      body: Column(
        children: <Widget>[
          Expanded(
            child: SafeArea(
              top: false,
              bottom: false,
              child: CustomScrollView(
                key: widget.scrollKey,
                controller: _scroll,
                slivers: <Widget>[
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: WorkoutPreviewHeroDelegate(
                      title: widget.title,
                      topPadding: MediaQuery.paddingOf(context).top,
                      canPop: Navigator.of(context).canPop(),
                      surfaces: surfaces,
                      textTheme: Theme.of(context).textTheme,
                      onEditPlan: widget.onEditPlan,
                      mediaKey: widget.mediaKey,
                      expanded: widget.heroHeight == null
                          ? context.azmDp(WorkoutPreviewHeroDelegate._expanded)
                          : (context.azmDp(widget.heroHeight!) -
                                    MediaQuery.paddingOf(context).top)
                                .clamp(
                                  WorkoutPreviewHeroDelegate._collapsed,
                                  double.infinity,
                                ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: widget.header(
                      widget.alwaysPinned ? const SizedBox.shrink() : inline,
                    ),
                  ),
                  ...widget.slivers,
                  const SliverToBoxAdapter(
                    child: SizedBox(height: AzmTokens.spaceLg),
                  ),
                ],
              ),
            ),
          ),
          if (pinned)
            DecoratedBox(
              key: widget.footerKey,
              decoration: BoxDecoration(
                color: surfaces.card,
                // QA2-F07: the theme's edge, not the fixed light border.
                border: Border(top: BorderSide(color: surfaces.cardBorder)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  // d023: the pill sits 13 dp from the screen edges.
                  padding: const EdgeInsets.all(13),
                  child: widget.action,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The top of the white sheet (`p093`/`p022`; PF1): the title (28 bold)
/// with the workout-settings icon at the end (48 dp, `p033`), the subtitle
/// (the programme under "Day N"), the stats line (timer + minutes, flame +
/// exercises, layers + level; 17 grey; 1.8.0's order, `p137`), the day's
/// "Completed" pill, the collapsible "Introduction" (17 bold) and its text
/// (15 grey), the inline [action] (Start, `p022`), then "Exercises" (17
/// bold) with "Edit ›" in the accent colour.
///
/// DR5 (`p022`, D-060 Q4): a programme day's sheet has «اليوم N» and the
/// minutes and exercises only; the programme's title, its level and the
/// day's notes move behind ⓘ beside the settings icon
/// ([showPreviewAboutSheet]).
class _PreviewHeader extends StatelessWidget {
  const _PreviewHeader({
    required this.title,
    required this.exercises,
    required this.dayCompleted,
    required this.action,
    required this.onEdit,
    this.subtitle,
    this.minutes,
    this.level,
    this.notes,
    this.resume = false,
    this.programDay = false,
  });

  final String title;
  final String? subtitle;
  final int exercises;
  final int? minutes;
  final ExerciseDifficulty? level;
  final bool dayCompleted;
  final String? notes;
  final bool resume;
  final bool programDay;
  final Widget action;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final about =
        programDay && (subtitle != null || level != null || notes != null);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(19, 8, 8, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      key: const Key('workout-preview-title'),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: resume ? FontWeight.bold : null,
                      ),
                    ),
                  ),
                ),
              ),
              if (about)
                IconButton(
                  key: const Key('workout-preview-about'),
                  tooltip: l10n.dr5PreviewAbout,
                  icon: const Icon(Icons.info_outline),
                  color: surfaces.mutedText,
                  onPressed: () => showPreviewAboutSheet(
                    context,
                    programme: subtitle,
                    level: level,
                    notes: notes,
                  ),
                ),
              IconButton(
                key: const Key('workout-preview-settings'),
                tooltip: l10n.rp3bSettingsSheetTitle,
                icon: const Icon(Icons.tune),
                onPressed: () => showWorkoutSettingsSheet(context),
              ),
            ],
          ),
          if (subtitle != null && !programDay)
            Text(
              subtitle!,
              key: const Key('workout-preview-subtitle'),
              style: theme.textTheme.bodyLarge?.copyWith(
                color: surfaces.mutedText,
              ),
            ),
          // DR5 (`p022`, 425 dp): the stats' centre 55 dp under the title's.
          SizedBox(height: subtitle != null && !programDay ? 8 : 18),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 11),
            child: WorkoutPreviewStats(
              minutes: minutes,
              exercises: exercises,
              level: programDay ? null : level,
              trailing: dayCompleted
                  ? AzmPill(label: l10n.scheduleDayCompleted)
                  : null,
            ),
          ),
          if (notes != null &&
              notes!.trim().isNotEmpty &&
              (!programDay || resume))
            _PreviewIntro(notes: notes!),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 11),
            child: action,
          ),
          // DR5 (`p022`): "Exercises" 47 dp under Start, the first section
          // title 61 dp under "Exercises".
          const SizedBox(height: AzmTokens.spaceMd),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.rp3bPreviewExercisesTitle,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              if (onEdit != null)
                TextButton(
                  key: const Key('workout-preview-edit'),
                  style: TextButton.styleFrom(foregroundColor: surfaces.accent),
                  onPressed: onEdit,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(l10n.rp3bPreviewEdit),
                      Icon(rtl ? Icons.chevron_left : Icons.chevron_right),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
      ),
    );
  }
}

/// PF1 (`p022`, `p093`, `p137`): the preview's stats line in 1.8.0's order,
/// minutes · exercises · level (17 grey bold with their glyphs, 28 dp
/// apart). A custom workout has no level. Public for the custom preview.
class WorkoutPreviewStats extends StatelessWidget {
  const WorkoutPreviewStats({
    required this.exercises,
    this.minutes,
    this.level,
    this.trailing,
    this.exercisesKey = const Key('workout-preview-summary'),
    super.key,
  });

  final int exercises;
  final int? minutes;
  final ExerciseDifficulty? level;
  final Widget? trailing;
  final Key exercisesKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final muted = theme.textTheme.bodyLarge?.copyWith(
      color: surfaces.mutedText,
      fontWeight: FontWeight.w700,
    );
    Widget stat(IconData icon, String text, {Key? key}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 20, color: surfaces.mutedText),
        const SizedBox(width: 6),
        // PF7 (PF2-F02): a stat wider than the line (200 % text on a
        // 363 dp phone) wraps inside its own width instead of overflowing.
        Flexible(
          child: Text(text, key: key, style: muted),
        ),
      ],
    );
    return Wrap(
      spacing: 28,
      runSpacing: AzmTokens.spaceXs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        if (minutes != null)
          stat(Icons.timer_outlined, l10n.rp3bPreviewStatMinutes(minutes!)),
        stat(
          Icons.local_fire_department_outlined,
          l10n.rp3bPreviewStatExercises(exercises),
          key: exercisesKey,
        ),
        if (level case final level?)
          stat(
            Icons.layers_outlined,
            difficultyLabel(l10n, level),
            key: const Key('workout-preview-level'),
          ),
        ?trailing,
      ],
    );
  }
}

/// DR5 (D-060 Q4): what a programme day's header leaves out (`p022` shows
/// «اليوم N» alone): the programme's title, its level and the day's
/// notes, in a theme sheet opened by ⓘ.
Future<void> showPreviewAboutSheet(
  BuildContext context, {
  String? programme,
  ExerciseDifficulty? level,
  String? notes,
}) {
  final l10n = AppL10n.of(context);
  final theme = Theme.of(context);
  final surfaces = context.azmSurfaces;
  return showAzmBottomSheet<void>(
    context: context,
    builder: (context) => AzmBottomSheetScaffold(
      title: l10n.dr5PreviewAbout,
      bodyKey: const Key('workout-preview-about-sheet'),
      children: <Widget>[
        if (programme != null)
          Text(programme, style: theme.textTheme.titleMedium),
        if (level != null) ...<Widget>[
          const SizedBox(height: AzmTokens.spaceSm),
          Row(
            children: <Widget>[
              Icon(Icons.layers_outlined, size: 20, color: surfaces.mutedText),
              const SizedBox(width: 6),
              Text(
                difficultyLabel(l10n, level),
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: surfaces.mutedText,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
        if (notes != null) ...<Widget>[
          const SizedBox(height: AzmTokens.spaceMd),
          Text(
            notes,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: surfaces.mutedText,
            ),
          ),
        ],
        const SizedBox(height: AzmTokens.spaceLg),
        AzmPrimaryButton(
          key: const Key('workout-preview-about-done'),
          label: l10n.actionDone,
          solid: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
}

/// PF1 (`p093`, ANALYSIS §1.3): "Introduction" as a header that folds its
/// text away and back; open at first (PF1-D05, REA3 to confirm).
class _PreviewIntro extends StatefulWidget {
  const _PreviewIntro({required this.notes});

  final String notes;

  @override
  State<_PreviewIntro> createState() => _PreviewIntroState();
}

class _PreviewIntroState extends State<_PreviewIntro> {
  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        Semantics(
          button: true,
          header: true,
          expanded: _open,
          child: InkWell(
            key: const Key('workout-preview-intro'),
            onTap: () => setState(() => _open = !_open),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AzmTokens.minTapTarget,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      l10n.rp3bPreviewIntro,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 11),
                    child: Icon(
                      _open ? Icons.expand_less : Icons.expand_more,
                      color: surfaces.mutedText,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_open)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 11),
            child: Text(
              widget.notes,
              key: const Key('workout-preview-intro-text'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: surfaces.mutedText,
              ),
            ),
          ),
      ],
    );
  }
}

/// "You may like" (`p075`): the title (17 bold) and up to
/// [maxRelatedWorkouts] Discover rows (96 dp well, title, "N min · level");
/// a tap opens that workout's preview.
class _YouMayLike extends StatelessWidget {
  const _YouMayLike(this.related);

  final List<FreeWorkoutListing> related;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Padding(
      key: const Key('workout-preview-related'),
      padding: const EdgeInsetsDirectional.fromSTEB(19, 30, 19, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              l10n.pf1YouMayLike,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          for (final listing in related)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: DiscoverWorkoutRow(
                listing: listing,
                tapKey: Key('workout-preview-related-${listing.slug}'),
                onTap: () => context.push(
                  AzmRoutes.freeWorkoutPreviewLocation(
                    listing.workoutReleaseId,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A section title (`p022` "Warm-up"): 17 bold in a 46 dp row at 19 dp.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.section});

  final _PreviewSection section;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Container(
      key: Key('workout-preview-section-${section.name}'),
      constraints: const BoxConstraints(minHeight: 46),
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsetsDirectional.only(start: 19, end: 19),
      child: Semantics(
        header: true,
        child: Text(switch (section) {
          _PreviewSection.warmup => l10n.rp3bSectionWarmup,
          _PreviewSection.training => l10n.rp3bSectionTraining,
          _PreviewSection.cooldown => l10n.rp3bSectionCooldown,
        }, style: Theme.of(context).textTheme.titleMedium),
      ),
    );
  }
}

/// A circuit's line above its rows (AZM's content has rounds; 1.8.0's
/// workouts are flat lists): the block kind, the rounds and the rest
/// between them.
class _BlockCaption extends StatelessWidget {
  const _BlockCaption({required this.block});

  final WorkoutBlockView block;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: context.azmSurfaces.mutedText,
    );
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(19, 0, 19, 4),
      child: Wrap(
        spacing: AzmTokens.spaceSm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Text(
            blockKindLabel(l10n, block.blockKind),
            style: theme.textTheme.titleSmall,
          ),
          Text(
            '${l10n.workoutRounds(block.rounds)} · '
            '${l10n.workoutRestBetweenRounds(block.restBetweenRoundsSeconds)}',
            style: muted,
          ),
        ],
      ),
    );
  }
}

/// One block's rows, reorderable by their handles while [editable]; only
/// the first [visible] while the list is folded (PF1).
class _BlockRows extends StatelessWidget {
  const _BlockRows({
    required this.block,
    required this.visible,
    required this.firstEntry,
    required this.entries,
    required this.substitutions,
    required this.replacements,
    required this.edits,
    required this.editable,
    required this.onSubstitute,
    required this.onReorder,
    this.compact = false,
  });

  final _OrderedBlock block;
  final int visible;

  /// DR5 (`p093`): a free workout's rows, without handle or ⇄.
  final bool compact;

  /// The index of this block's first row in [entries] (the info sheet's
  /// "n/N" walks the whole workout).
  final int firstEntry;
  final List<ExerciseInfoEntry> entries;
  final Map<String, ExerciseReleaseSummary> substitutions;
  final Map<String, ExerciseReleaseSummary> replacements;
  final Map<String, num> edits;
  final bool editable;
  final void Function(WorkoutItemView item)? onSubstitute;
  final void Function(int from, int to) onReorder;

  @override
  Widget build(BuildContext context) {
    final items = block.items;
    return SliverReorderableList(
      itemCount: visible,
      // `onReorderItem` already lowers a move down by the removed item;
      // [onReorder] takes Flutter's classic insertion index.
      onReorderItem: (from, to) => onReorder(from, to > from ? to + 1 : to),
      itemBuilder: (context, index) {
        final item = items[index];
        return _PreviewRow(
          key: ValueKey<String>(item.id),
          index: index,
          count: visible,
          item: item,
          edited: edits[item.id],
          chosen: substitutions[item.id],
          replaced: replacements[item.id],
          editable: editable,
          compact: compact,
          onReorder: onReorder,
          onSubstitute: onSubstitute,
          onOpen: () => showExerciseInfoSheet(
            context,
            entries: entries,
            index: firstEntry + index,
            navigable: true,
            onOpenDetail: (exercise) => context.pushNamed(
              AzmRoutes.exerciseDetailName,
              pathParameters: <String, String>{
                'exerciseReleaseId': exercise.id,
              },
            ),
          ),
        );
      },
    );
  }
}

/// `p022`'s row (101 dp): the 54 dp handle column, the 91 × 79 dp media,
/// 13 dp, then the name (17 bold, Latin in capitals) and the target
/// (`×12`, `00:30`) in grey — in the accent colour with "Edited" when the
/// user changed it — and the ⇄ (48 dp) at the end on every row with an
/// exercise (PF1: the RX1 replace sheet; accent once changed); a divider
/// from the name's start. SF2c keeps the "instead of" line.
class _PreviewRow extends StatelessWidget {
  const _PreviewRow({
    required this.index,
    required this.count,
    required this.item,
    required this.edited,
    required this.chosen,
    required this.replaced,
    required this.editable,
    required this.onReorder,
    required this.onSubstitute,
    required this.onOpen,
    this.compact = false,
    super.key,
  });

  final int index;
  final int count;
  final WorkoutItemView item;
  final num? edited;
  final ExerciseReleaseSummary? chosen;

  /// DR5 (`p093`, `p075`): no handle column and no ⇄; the media 20 dp from
  /// the start, the name 13 dp after it.
  final bool compact;

  /// RX1: the exercise the user put in this item's place on the edit page.
  final ExerciseReleaseSummary? replaced;
  final bool editable;
  final void Function(int from, int to) onReorder;
  final void Function(WorkoutItemView item)? onSubstitute;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final widgets = WidgetsLocalizations.of(context);
    final shown = replaced ?? chosen ?? item.exercise;
    final name = shown?.displayName ?? l10n.workoutExerciseFallback;
    final canSwap = !compact && onSubstitute != null && item.exercise != null;
    final scale = context.azmScale;
    final snapshot = _snapshotOf(item, edited, replaced);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final shortTarget = compactTarget(l10n, snapshot);
    final target = <String>[
      // "×8–12" stays left to right inside an Arabic line (an isolate).
      rtl ? '\u2066$shortTarget\u2069' : shortTarget,
      if (item.sets > 1) l10n.workoutSets(item.sets),
      if (edited != null) l10n.rp3bPreviewEdited,
    ].join(' · ');

    final handle = Semantics(
      label: l10n.rp3PreviewDragHandle(name),
      customSemanticsActions: editable
          ? <CustomSemanticsAction, VoidCallback>{
              if (index > 0)
                CustomSemanticsAction(label: widgets.reorderItemUp): () =>
                    onReorder(index, index - 1),
              if (index < count - 1)
                CustomSemanticsAction(label: widgets.reorderItemDown): () =>
                    onReorder(index, index + 2),
            }
          : const <CustomSemanticsAction, VoidCallback>{},
      child: SizedBox(
        width: scale.dp(54, floor: AzmScale.minTapTarget),
        child: Center(
          child: Icon(
            Icons.drag_handle,
            color: editable ? AzmTokens.chevron : surfaces.divider,
          ),
        ),
      ),
    );

    return Material(
      color: surfaces.card,
      child: ConstrainedBox(
        // DR5: the reference's dp at 425, shrunk on a narrower phone.
        constraints: BoxConstraints(minHeight: scale.dp(101)),
        child: Row(
          children: <Widget>[
            if (compact)
              const SizedBox(width: 20)
            else if (editable)
              ReorderableDragStartListener(
                key: Key('workout-preview-handle-${item.id}'),
                index: index,
                child: handle,
              )
            else
              handle,
            Expanded(
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: InkWell(
                      key: Key('workout-preview-item-${item.id}'),
                      onTap: onOpen,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        child: Row(
                          children: <Widget>[
                            SizedBox(
                              width: scale.dp(91),
                              height: scale.dp(79),
                              child: WorkoutExerciseMedia(
                                exercise: shown,
                                padding: const EdgeInsets.all(
                                  AzmTokens.spaceXs,
                                ),
                              ),
                            ),
                            const SizedBox(width: 13),
                            Expanded(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(color: surfaces.divider),
                                  ),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.only(bottom: 11),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      WholeWordText(
                                        displayExerciseName(name),
                                        style: theme.textTheme.titleMedium,
                                      ),
                                      if (replaced != null &&
                                          item.exercise != null)
                                        Text(
                                          l10n.rx1ReplacedInsteadOf(
                                            item.exercise!.displayName,
                                          ),
                                          key: Key(
                                            'workout-preview-replaced-${item.id}',
                                          ),
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: surfaces.accent,
                                              ),
                                        )
                                      else if (chosen != null &&
                                          item.exercise != null)
                                        Text(
                                          l10n.substitutionInsteadOf(
                                            item.exercise!.displayName,
                                          ),
                                          key: Key(
                                            'workout-preview-substituted-${item.id}',
                                          ),
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: surfaces.accent,
                                              ),
                                        ),
                                      const SizedBox(height: AzmTokens.spaceXs),
                                      Text(
                                        target,
                                        key: Key(
                                          'workout-preview-target-${item.id}',
                                        ),
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              color: edited == null
                                                  ? surfaces.mutedText
                                                  : surfaces.accent,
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
                  if (canSwap)
                    IconButton(
                      key: Key('workout-preview-substitute-${item.id}'),
                      tooltip: l10n.rx1ReplaceAction,
                      icon: Icon(
                        Icons.swap_horiz,
                        color: chosen != null || replaced != null
                            ? surfaces.accent
                            : surfaces.mutedText,
                      ),
                      onPressed: () => onSubstitute!(item),
                    ),
                  SizedBox(width: compact ? 25 : 10),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// DR5 (PF7-F04): an exercise name that wraps between words only. When its
/// longest word is wider than the column (200 % text on a 360 dp phone,
/// "Bodyweight"), the type shrinks just enough for that word to fit on one
/// line instead of breaking it in the middle; otherwise it is a plain
/// [Text].
class WholeWordText extends StatelessWidget {
  const WholeWordText(this.text, {required this.style, super.key});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final resolved = DefaultTextStyle.of(context).style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        var widest = 0.0;
        for (final word in text.split(RegExp(r'\s+'))) {
          if (word.isEmpty) continue;
          final painter = TextPainter(
            text: TextSpan(text: word, style: resolved),
            textDirection: direction,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          if (painter.width > widest) widest = painter.width;
          painter.dispose();
        }
        final size = resolved.fontSize;
        final fits =
            !constraints.hasBoundedWidth ||
            widest <= constraints.maxWidth ||
            size == null;
        return Text(
          text,
          style: fits
              ? style
              : style?.copyWith(
                  fontSize: size * constraints.maxWidth / widest * 0.98,
                ),
        );
      },
    );
  }
}

/// The Start pill (`p022`, `p093`; PF1: "Start", inline and pinned once
/// scrolled); a workout already running shows 1.8.0's pair (`p104`):
/// "Continue · x% done" (the gradient) beside "Restart" (dark), and a
/// finished but unsynced workout points to its summary. With nothing on the
/// device, the same pair continues this workout's latest History session
/// when it is partial and not yet resumed (PRG1, `p074`, RFC-0010 §C.5).
/// Public for the custom preview (CW1b-2).
class WorkoutPreviewFooterAction extends ConsumerWidget {
  const WorkoutPreviewFooterAction({
    required this.isSameWorkout,
    required this.workout,
    required this.onStart,
    this.startEnabled = true,
    this.locked = false,
    this.resumeMatch,
    super.key,
  });

  /// PRG2-F04: a programme day locked by sequence shows "Locked" and the
  /// reason in place of Start (the server would answer
  /// `PROGRAM_DAY_LOCKED`).
  final bool locked;

  /// Whether the workout in flight is the one this preview shows: Restart
  /// is offered only then.
  final bool Function(ActiveWorkout current) isSameWorkout;
  final ActiveWorkout? workout;
  final Future<void> Function() onStart;

  /// CW1b-2: false disables Start (a custom workout with an exercise that
  /// left the library, RFC-0008 §D.10).
  final bool startEnabled;

  /// PRG1: whether a History session is this preview's workout (the same
  /// programme day of the active enrolment, free release or custom
  /// definition). Null offers no Continue.
  final bool Function(WorkoutSessionSummary session)? resumeMatch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final current = workout;
    if (locked && (current == null || !isSameWorkout(current))) {
      return Semantics(
        container: true,
        label: '${l10n.rp2PlanDayLockedState}, ${l10n.rp2PlanDayLockedHint}',
        excludeSemantics: true,
        child: Column(
          key: const Key('workout-start-locked'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AzmPrimaryButton(
              icon: Icons.lock_outline,
              label: l10n.rp2PlanDayLockedState,
              minHeight: azmProminentButtonHeight,
              onPressed: null,
            ),
            const SizedBox(height: AzmTokens.spaceSm),
            Text(
              l10n.rp2PlanDayLockedHint,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: context.azmSurfaces.mutedText),
            ),
          ],
        ),
      );
    }
    if (current == null) {
      final match = resumeMatch;
      final source = match == null
          ? null
          : latestResumableSession(
              ref.watch(sessionHistoryProvider).valueOrNull,
              match,
            );
      if (source != null) {
        return _HistoryResumePair(
          source: source,
          onRestart: startEnabled ? onStart : null,
        );
      }
      return AzmPrimaryButton(
        key: const Key('workout-start'),
        label: l10n.pf1Start,
        minHeight: azmProminentButtonHeight,
        onPressed: startEnabled ? onStart : null,
      );
    }
    if (!current.isRunning) {
      return WorkoutNoticeCard(
        icon: Icons.cloud_upload_outlined,
        message: l10n.homePendingSyncBody,
        actionLabel: l10n.screenWorkoutSummary,
        onAction: () => context.go(workoutSummaryLocation),
      );
    }
    final controller = ref.read(activeWorkoutControllerProvider.notifier);
    final total = current.plan.workStepCount;
    final percent = total == 0
        ? 0
        : (current.completedWorkSteps * 100 / total).round();
    final sameWorkout = isSameWorkout(current);
    void continueWorkout() {
      controller.continueWorkout();
      context.go(workoutPlayerLocation);
    }

    if (!sameWorkout) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
            child: Text(
              l10n.workoutAlreadyRunning,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          WorkoutContinueButton(
            key: const Key('workout-resume'),
            percent: percent,
            onPressed: continueWorkout,
          ),
        ],
      );
    }
    // PF1 (`p104`): Continue at the reading start, Restart at the end.
    return WorkoutContinueRestartPair(
      continueButton: WorkoutContinueButton(
        key: const Key('workout-resume'),
        percent: percent,
        onPressed: continueWorkout,
      ),
      restartButton: WorkoutRestartButton(
        key: const Key('workout-restart'),
        onPressed: () {
          controller.restart();
          context.go(workoutPlayerLocation);
        },
      ),
    );
  }
}

/// 1.8.0's pair (`p104`, `p074`): Continue at the reading start, Restart at
/// the end, side by side. PRG1: from 1.5× text the two stack, Continue
/// first, so neither label breaks inside a word (the 200 % rule).
class WorkoutContinueRestartPair extends StatelessWidget {
  const WorkoutContinueRestartPair({
    required this.continueButton,
    required this.restartButton,
    super.key,
  });

  final Widget continueButton;
  final Widget restartButton;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(16) >= 24;
    if (large) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          continueButton,
          const SizedBox(height: AzmTokens.spaceSm),
          restartButton,
        ],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(child: continueButton),
        const SizedBox(width: AzmTokens.spaceSm),
        Expanded(child: restartButton),
      ],
    );
  }
}

/// PRG1 (RFC-0010 §C.5): the latest of [history]'s sessions that [matches]
/// this workout, when it is partial and nothing resumes it yet; null
/// otherwise (a later session of the workout, finished or not, supersedes
/// an older partial one). [history] is newest first, as the read orders it.
WorkoutSessionSummary? latestResumableSession(
  List<WorkoutSessionSummary>? history,
  bool Function(WorkoutSessionSummary session) matches,
) {
  if (history == null) return null;
  WorkoutSessionSummary? latest;
  for (final session in history) {
    if (!matches(session)) continue;
    if (latest == null || session.startedAt.isAfter(latest.startedAt)) {
      latest = session;
    }
  }
  return latest != null && latest.canContinue ? latest : null;
}

/// 1.8.0's "Continue · x% done" pill (`p104`, `p074`): the gradient stadium
/// with the label over the share already done.
class WorkoutContinueButton extends StatelessWidget {
  const WorkoutContinueButton({
    required this.percent,
    required this.onPressed,
    this.busy = false,
    super.key,
  });

  final int percent;
  final VoidCallback? onPressed;

  /// A call is in flight: the pill shows a spinner and does nothing.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final onTap = busy ? null : onPressed;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label:
          '${l10n.rp3bPreviewContinue}, ${l10n.rp3PreviewProgressDone(percent)}',
      excludeSemantics: true,
      onTap: onTap,
      child: FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, azmProminentButtonHeight),
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(
            horizontal: AzmTokens.spaceMd,
            vertical: AzmTokens.spaceSm,
          ),
          backgroundBuilder: (context, states, child) => DecoratedBox(
            decoration: const ShapeDecoration(
              shape: StadiumBorder(),
              gradient: AzmTokens.primaryGradient,
            ),
            child: child,
          ),
        ),
        onPressed: onTap,
        child: busy
            ? const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AzmTokens.surface,
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    l10n.rp3bPreviewContinue,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: AzmTokens.surface,
                    ),
                  ),
                  Text(
                    l10n.rp3PreviewProgressDone(percent),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AzmTokens.surface,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// 1.8.0's dark "Restart" pill (`p104`, `p074`).
class WorkoutRestartButton extends StatelessWidget {
  const WorkoutRestartButton({required this.onPressed, super.key});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, azmProminentButtonHeight),
        backgroundColor: AzmTokens.charcoal,
        foregroundColor: AzmTokens.surface,
        shape: const StadiumBorder(),
        textStyle: Theme.of(context).textTheme.titleMedium,
      ),
      onPressed: onPressed,
      child: Text(
        AppL10n.of(context).rp3bPreviewRestart,
        textAlign: TextAlign.center,
      ),
    );
  }
}

/// PRG1 (`p074`, RFC-0010 §C.5): "Continue · x% done" for the partial
/// History session [source] (`resume_workout`, online only: offline it
/// says so and nothing is queued) beside "Restart", an ordinary new start
/// through [onRestart] that follows the preview's offline start.
class _HistoryResumePair extends ConsumerStatefulWidget {
  const _HistoryResumePair({required this.source, required this.onRestart});

  final WorkoutSessionSummary source;
  final Future<void> Function()? onRestart;

  @override
  ConsumerState<_HistoryResumePair> createState() => _HistoryResumePairState();
}

class _HistoryResumePairState extends ConsumerState<_HistoryResumePair> {
  bool _busy = false;

  Future<void> _continue() async {
    if (_busy) return;
    setState(() => _busy = true);
    final l10n = AppL10n.of(context);
    final messenger = ScaffoldMessenger.of(context);
    // The footer rebuilds into the running workout's pair as soon as the
    // resumption opens, which unmounts this one: navigate through the
    // router read before the call.
    final router = GoRouter.of(context);
    try {
      await ref
          .read(activeWorkoutControllerProvider.notifier)
          .resumePartial(
            source: widget.source,
            contentLocale: ref.read(activeContentLocaleProvider),
          );
      router.go(workoutPlayerLocation);
    } on AzmFailure catch (failure) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            key: const Key('workout-history-continue-error'),
            content: Text(
              failure.kind == AzmErrorKind.network
                  ? l10n.prg1ContinueOffline
                  : failure.localizedMessage(l10n),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final percent = widget.source.progress?.percent ?? 0;
    final onRestart = widget.onRestart;
    // 1.8.0 (`p074`): Continue at the reading start, Restart at the end.
    return WorkoutContinueRestartPair(
      continueButton: WorkoutContinueButton(
        key: const Key('workout-history-continue'),
        percent: percent,
        busy: _busy,
        onPressed: _continue,
      ),
      restartButton: WorkoutRestartButton(
        key: const Key('workout-history-restart'),
        onPressed: _busy || onRestart == null ? null : onRestart,
      ),
    );
  }
}

/// RP3b and PF1 (1.8.0 `p026`, `p032`): "Edit plan", pushed from the
/// preview's "Edit ›" or ⋮. The rows of the preview's sections, each with
/// its drag handle (the order inside a block, shared with the preview), the
/// media, the name and −/+ around its target in grey squares (reps one by
/// one, seconds five by five), then the accent ⇄ (RX1). A row opens the info
/// sheet (`p029`) with "Replace" and the same −/+. A change is kept at once
/// on this device for this enrolment's workout and applies when it starts
/// (1.8.0 has no save button). "Reset" goes back to the plan's targets and
/// exercises. The published workout and the server's prescription never
/// change.
class _WorkoutEditScreen extends ConsumerWidget {
  const _WorkoutEditScreen({required this.scope, required this.release});

  final String scope;
  final WorkoutReleaseView release;

  /// [item]'s new [value] from the page or the info sheet; the planned
  /// value removes the edit.
  static void setTarget(
    WidgetRef ref,
    String scope,
    WorkoutItemView item,
    int value,
  ) {
    final planned = editableTarget(_snapshotOf(item));
    unawaited(
      ref
          .read(workoutEditsControllerProvider.notifier)
          .setTarget(scope, item.id, value == planned ? null : value),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final edits = ref.watch(workoutEditsForScopeProvider(scope));
    final replacements = ref.watch(workoutReplacementsForScopeProvider(scope));
    final substitutions = ref.watch(previewSubstitutionsProvider(release.id));
    final blocks = _PreviewContentState._orderedBlocks(
      release,
      ref.watch(previewOrderProvider(release.id)),
    );
    final items = <WorkoutItemView>[for (final block in blocks) ...block.items];
    final controller = ref.read(workoutEditsControllerProvider.notifier);
    final sectioned = blocks.any(
      (b) => _sectionOf(b.block.blockKind) != _PreviewSection.training,
    );

    void openInfo(int index) {
      showExerciseInfoSheet(
        context,
        entries: _previewInfoEntries(
          blocks,
          substitutions: substitutions,
          replacements: replacements,
          edits: edits,
        ),
        index: index,
        navigable: true,
        editing: ExerciseInfoEditing(
          watchEntry: (ref, i) {
            final item = items[i];
            return ExerciseInfoEntry(
              exercise:
                  ref.watch(
                    workoutReplacementsForScopeProvider(scope),
                  )[item.id] ??
                  ref.watch(
                    previewSubstitutionsProvider(release.id),
                  )[item.id] ??
                  item.exercise,
              item: _snapshotOf(
                item,
                ref.watch(workoutEditsForScopeProvider(scope))[item.id],
              ),
            );
          },
          rangeOf: (i) => TargetEditRange.forKind(items[i].targetKind),
          onTarget: (ref, i, value) => setTarget(ref, scope, items[i], value),
          onReplace: items.every((item) => item.exercise == null)
              ? null
              : (context, ref, i) => items[i].exercise == null
                    ? Future<void>.value()
                    : replacePreviewItem(
                        context,
                        ref,
                        scope: scope,
                        workoutReleaseId: release.id,
                        item: items[i],
                      ),
        ),
      );
    }

    // DR5 (`p026`, D-060 Q4): the note moved behind ⓘ in the app bar.
    final slivers = <Widget>[];
    _PreviewSection? section;
    var first = 0;
    for (final block in blocks) {
      final next = _sectionOf(block.block.blockKind);
      if (sectioned && next != section) {
        section = next;
        slivers.add(SliverToBoxAdapter(child: _SectionTitle(section: next)));
      }
      final offset = first;
      first += block.items.length;
      slivers.add(
        SliverReorderableList(
          itemCount: block.items.length,
          onReorderItem: (from, to) => _reorderPreviewItems(
            ref,
            release.id,
            blocks,
            block.block.id,
            from,
            to > from ? to + 1 : to,
          ),
          itemBuilder: (context, index) {
            final item = block.items[index];
            final exercise =
                replacements[item.id] ??
                substitutions[item.id] ??
                item.exercise;
            return _EditRow(
              key: ValueKey<String>(item.id),
              index: index,
              count: block.items.length,
              item: item,
              exercise: exercise,
              replaced:
                  replacements.containsKey(item.id) ||
                  substitutions.containsKey(item.id),
              onReplace: exercise == null || item.exercise == null
                  ? null
                  : () => replacePreviewItem(
                      context,
                      ref,
                      scope: scope,
                      workoutReleaseId: release.id,
                      item: item,
                    ),
              onOpen: () => openInfo(offset + index),
              onReorder: (from, to) => _reorderPreviewItems(
                ref,
                release.id,
                blocks,
                block.block.id,
                from,
                to,
              ),
              value: edits[item.id],
              onChanged: (value) => setTarget(ref, scope, item, value),
            );
          },
        ),
      );
    }
    final width = MediaQuery.sizeOf(context).width;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    ({double width, double height, int lines}) measure(
      String text,
      TextStyle? style,
      double maxWidth,
    ) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: direction,
        textScaler: scaler,
      )..layout(maxWidth: maxWidth);
      final result = (
        width: painter.width,
        height: painter.height,
        lines: painter.computeLineMetrics().length,
      );
      painter.dispose();
      return result;
    }

    final titleStyle = theme.textTheme.titleLarge;
    final resetStyle = theme.textTheme.labelLarge;
    final titleWidth = measure(
      l10n.pf1EditPlan,
      titleStyle,
      double.infinity,
    ).width;
    final resetWidth = measure(
      l10n.rp3bEditReset,
      resetStyle,
      double.infinity,
    ).width;
    // Preserve the ordinary toolbar. At enlarged text, move Reset to its own
    // row only when the full labels and two 48dp controls no longer fit.
    final reflow =
        scaler.scale(1) > 1 && titleWidth + resetWidth + 56 + 48 + 48 > width;
    final titleLayout = measure(
      l10n.pf1EditPlan,
      titleStyle,
      (width - 136).clamp(1, width),
    );
    final resetLayout = measure(
      l10n.rp3bEditReset,
      resetStyle,
      (width - 64).clamp(1, width),
    );
    final resetButton = TextButton(
      key: const Key('workout-edit-reset'),
      onPressed: edits.isEmpty && replacements.isEmpty && substitutions.isEmpty
          ? null
          : () {
              unawaited(controller.reset(scope));
              unawaited(
                ref
                    .read(workoutReplacementsControllerProvider.notifier)
                    .reset(scope),
              );
              ref
                      .read(previewSubstitutionsProvider(release.id).notifier)
                      .state =
                  const <String, ExerciseReleaseSummary>{};
            },
      child: Text(l10n.rp3bEditReset),
    );
    return Scaffold(
      backgroundColor: surfaces.card,
      // DR5 (`p026`): the light-grey bar, no edge.
      appBar: AppBar(
        toolbarHeight: reflow
            ? (titleLayout.height + 16).clamp(kToolbarHeight, double.infinity)
            : kToolbarHeight,
        title: Text(
          l10n.pf1EditPlan,
          maxLines: reflow ? titleLayout.lines : null,
          softWrap: true,
        ),
        bottom: reflow
            ? PreferredSize(
                preferredSize: Size.fromHeight(
                  (resetLayout.height + 24).clamp(48, double.infinity),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SizedBox(width: double.infinity, child: resetButton),
                ),
              )
            : null,
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        actions: <Widget>[
          IconButton(
            key: const Key('workout-edit-about'),
            tooltip: l10n.dr5EditAbout,
            icon: const Icon(Icons.info_outline),
            color: surfaces.mutedText,
            onPressed: () => showAzmBottomSheet<void>(
              context: context,
              builder: (context) => AzmBottomSheetScaffold(
                title: l10n.dr5EditAbout,
                bodyKey: const Key('workout-edit-about-sheet'),
                children: <Widget>[
                  Text(
                    l10n.rp3bEditNote,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: surfaces.mutedText,
                    ),
                  ),
                  const SizedBox(height: AzmTokens.spaceLg),
                  AzmPrimaryButton(
                    label: l10n.actionDone,
                    solid: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ),
          if (!reflow) resetButton,
        ],
      ),
      body: SafeArea(
        child: CustomScrollView(
          key: const Key('workout-edit'),
          slivers: <Widget>[
            ...slivers,
            const SliverToBoxAdapter(
              child: SizedBox(height: AzmTokens.spaceLg),
            ),
          ],
        ),
      ),
    );
  }
}

/// `p026`'s row (101 dp): the 58 dp drag handle, the 91 × 79 media, the
/// name, and under it the target between − and + (grey 32 dp squares in
/// 48 dp targets), then the accent ⇄ (48 dp, RX1) at the end. A tap opens
/// the info sheet (`p029`). An item whose kind the page cannot change
/// (distance) shows its target alone. A replaced item says what it
/// replaces.
class _EditRow extends StatelessWidget {
  const _EditRow({
    required this.index,
    required this.count,
    required this.item,
    required this.exercise,
    required this.replaced,
    required this.onReplace,
    required this.onOpen,
    required this.onReorder,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final int index;
  final int count;
  final WorkoutItemView item;
  final ExerciseReleaseSummary? exercise;
  final bool replaced;
  final VoidCallback? onReplace;
  final VoidCallback onOpen;
  final void Function(int from, int to) onReorder;
  final num? value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final widgets = WidgetsLocalizations.of(context);
    final name = exercise?.displayName ?? l10n.workoutExerciseFallback;
    final range = TargetEditRange.forKind(item.targetKind);
    final snapshot = _snapshotOf(item, value);
    final current = editableTarget(snapshot) ?? 0;
    final shown = compactTarget(l10n, snapshot);
    final label = l10n.rp3bEditTargetLabel(name);
    final scale = context.azmScale;

    final handle = ReorderableDragStartListener(
      key: Key('workout-edit-handle-${item.id}'),
      index: index,
      child: Semantics(
        label: l10n.rp3PreviewDragHandle(name),
        customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
          if (index > 0)
            CustomSemanticsAction(label: widgets.reorderItemUp): () =>
                onReorder(index, index - 1),
          if (index < count - 1)
            CustomSemanticsAction(label: widgets.reorderItemDown): () =>
                onReorder(index, index + 2),
        },
        child: SizedBox(
          width: scale.dp(58, floor: AzmScale.minTapTarget),
          child: const Center(
            child: Icon(Icons.drag_handle, color: AzmTokens.chevron),
          ),
        ),
      ),
    );

    return Material(
      color: surfaces.card,
      child: ConstrainedBox(
        // DR5: the reference's dp at 425, shrunk on a narrower phone.
        constraints: BoxConstraints(minHeight: scale.dp(101)),
        child: Row(
          children: <Widget>[
            handle,
            Expanded(
              child: InkWell(
                key: Key('workout-edit-item-${item.id}'),
                onTap: onOpen,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(
                    children: <Widget>[
                      SizedBox(
                        width: scale.dp(91),
                        height: scale.dp(79),
                        child: WorkoutExerciseMedia(
                          exercise: exercise,
                          padding: const EdgeInsets.all(AzmTokens.spaceXs),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // DR5 (`p026`): a hairline under each row from the
                      // name's start, as on the preview.
                      Expanded(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(color: surfaces.divider),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              WholeWordText(
                                displayExerciseName(name),
                                style: theme.textTheme.titleMedium,
                              ),
                              if (replaced && item.exercise != null)
                                Text(
                                  l10n.rx1ReplacedInsteadOf(
                                    item.exercise!.displayName,
                                  ),
                                  key: Key('workout-edit-replaced-${item.id}'),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: surfaces.accent,
                                  ),
                                ),
                              if (range == null)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: AzmTokens.spaceXs,
                                  ),
                                  child: Text(
                                    shown,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: surfaces.mutedText,
                                    ),
                                  ),
                                )
                              else
                                TargetStepper(
                                  compact: true,
                                  keyPrefix: 'workout-edit',
                                  keySuffix: '-${item.id}',
                                  label: label,
                                  range: range,
                                  current: current,
                                  edited: value != null,
                                  format: (target) => compactTarget(
                                    l10n,
                                    _snapshotOf(item, target),
                                  ),
                                  onChanged: onChanged,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (onReplace != null)
              IconButton(
                key: Key('workout-edit-replace-${item.id}'),
                tooltip: l10n.rx1ReplaceAction,
                icon: Icon(Icons.swap_horiz, color: surfaces.accent),
                onPressed: onReplace,
              ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// UI-12: workout completion (RP3: d052, d056, d057, d058, d059)
// ---------------------------------------------------------------------------

/// The reference result page: a dark hero with the title and the workout's
/// name, the white stats card over its edge (exercises, calories estimate,
/// time), "How do you feel", weight and BMI, then AZM's own sync state,
/// plan progress, offers and actions, with the Next pill pinned at the
/// bottom. Sync pending/success/error and retry without duplication are
/// unchanged (UI-12).
class WorkoutSummaryScreen extends ConsumerWidget {
  const WorkoutSummaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final workout = ref.watch(activeWorkoutControllerProvider);
    final controller = ref.read(activeWorkoutControllerProvider.notifier);
    final unitSystem = ref.watch(unitSystemProvider);

    // D-034: once this screen shows a confirmed `complete` result (not
    // abandoned, not still pending sync, not a session the server closed
    // elsewhere), ask for a store review. `ReviewPromptController` persists
    // "already asked" itself and no-ops once it has, so calling it on every
    // rebuild while the condition holds is harmless.
    if (workout != null &&
        workout.phase == WorkoutPhase.completed &&
        workout.syncState == WorkoutSyncState.synced &&
        !workout.session.closedByServer) {
      unawaited(
        _afterConfirmedComplete(
          ProviderScope.containerOf(context, listen: false),
          workout.session.clientSessionId,
        ),
      );
    }

    if (workout == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.screenWorkoutSummary)),
        body: SafeArea(
          child: WorkoutMessageState(
            icon: Icons.self_improvement_outlined,
            message: l10n.playerNoActiveWorkout,
            actionLabel: l10n.actionGoHome,
            onAction: () => context.go(AzmRoutes.homePath),
          ),
        ),
      );
    }
    if (workout.isRunning) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.screenWorkoutSummary)),
        body: SafeArea(
          child: WorkoutMessageState(
            icon: Icons.play_circle_outline,
            message: l10n.workoutAlreadyRunning,
            actionLabel: l10n.actionResumeWorkout,
            onAction: () => context.go(workoutPlayerLocation),
          ),
        ),
      );
    }

    // The title states what the user did; the sync line below states what
    // the server has confirmed. Only a session with no completion recorded at
    // all is still "finishing".
    final kind = workout.session.pendingCompletion?.kind;
    final completed = switch (workout.phase) {
      WorkoutPhase.completed => true,
      WorkoutPhase.abandoned => false,
      _ => kind == CompletionKind.complete ? true : null,
    };
    final title = switch (completed) {
      true => l10n.rp3ResultTitle,
      false => l10n.summaryAbandonedTitle,
      null => l10n.summaryFinishingTitle,
    };
    final totals = workout.totals;
    final activeSeconds =
        workout.session.completionResult?.activeDurationSeconds ??
        workout.session.pendingCompletion?.activeDurationSeconds ??
        workout.activeSeconds;
    final unsynced = workout.session.hasUnsyncedWork;
    final savedInHistory =
        workout.conflictingClientSessionId == null &&
        workout.syncState == WorkoutSyncState.synced &&
        !workout.session.closedByServer;
    final exercisesDone = <int>{
      for (final log in workout.session.setLogs)
        if (log.isCompleted) log.exerciseIndex,
    }.length;

    final details = <Widget>[
      _SummaryLine(
        icon: Icons.check_circle_outline,
        text: l10n.summaryCompletedSets(totals.completedSets),
      ),
      _SummaryLine(
        icon: Icons.remove_circle_outline,
        text: l10n.summarySkippedSets(totals.skippedSets),
      ),
      if (totals.totalReps > 0)
        _SummaryLine(
          icon: Icons.repeat,
          text: l10n.summaryTotalReps(totals.totalReps),
        ),
      if (totals.totalVolumeKg > 0)
        _SummaryLine(
          icon: Icons.fitness_center,
          text: switch (unitSystem) {
            UnitSystem.metric => l10n.summaryTotalVolume(
              UnitConversion.formatLoad(totals.totalVolumeKg, unitSystem),
            ),
            UnitSystem.imperial => l10n.summaryTotalVolumeImperial(
              UnitConversion.formatLoad(totals.totalVolumeKg, unitSystem),
            ),
          },
        ),
      if (totals.totalDurationSeconds > 0)
        _SummaryLine(
          icon: Icons.hourglass_bottom,
          text: l10n.summaryTotalDuration(totals.totalDurationSeconds),
        ),
      if (!workout.hasServerTotals)
        Text(
          l10n.summaryLocalTotalsNote,
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.azmSurfaces.mutedText,
          ),
        ),
    ];

    const side = EdgeInsets.symmetric(horizontal: 13);
    Future<void> next({bool toHistory = false}) async {
      // RP3b: "Just right" is shown chosen (1.8.0 `p107`); leaving with
      // Next keeps it as the answer unless the user skipped the question.
      if (workout.asksFeel &&
          !workout.session.feelSkipped &&
          workout.session.feedback?.feel == null) {
        await controller.rateFeel(SessionFeelCard.defaultFeel);
      }
      await controller.dismiss();
      if (!context.mounted) return;
      // PF2 (1.8.0 `p112`): "Next" opens History, where the workout just
      // done is listed, with its Done pill (DR3).
      context.go(
        toHistory
            ? AzmRoutes.historyAfterWorkoutLocation()
            : AzmRoutes.homePath,
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Column(
        children: <Widget>[
          Expanded(
            child: ListView(
              key: const Key('workout-summary'),
              padding: EdgeInsets.zero,
              children: <Widget>[
                ResultHeroWithStats(
                  title: title,
                  titleKey: const Key('summary-title'),
                  subtitle: workout.plan.title,
                  mediaKey: AzmMediaKey.workout(
                    workout.plan.workoutReleaseId,
                    role: AzmMediaRole.hero,
                  ),
                  completed: completed ?? false,
                  // DR8 (D-060 Q4): the saved line moves into the hero's
                  // info sheet; pending, failed and conflict stay below.
                  saved: savedInHistory,
                  infoLines: <Widget>[
                    if (savedInHistory) ...<Widget>[
                      WorkoutInfoLine(
                        icon: Icons.cloud_done_outlined,
                        text: l10n.summarySyncedBody,
                      ),
                      const SizedBox(height: AzmTokens.spaceSm),
                    ],
                  ],
                  exercises: exercisesDone,
                  activeSeconds: activeSeconds,
                  // p107: back leaves like Next, or keeps an unsynced
                  // result for later like "Keep for later".
                  onBack: unsynced
                      ? () => context.go(AzmRoutes.homePath)
                      : () => unawaited(next()),
                  // Only on a confirmed result: without notification
                  // permission the sheet leaves for the Reminders page.
                  onReminder: completed == true && !unsynced
                      ? () => unawaited(showNextWorkoutSheet(context))
                      : null,
                ),
                NextWorkoutPrompt(
                  clientSessionId: workout.session.clientSessionId,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AzmTokens.spaceMd + 13,
                    AzmTokens.spaceSm,
                    AzmTokens.spaceMd + 13,
                    0,
                  ),
                  child: _SummarySyncStatus(workout: workout),
                ),
                // PRG1 (RFC-0010 §C.5): what an ended workout saved.
                if (completed != true && kind == CompletionKind.abandon)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AzmTokens.spaceMd + 13,
                      AzmTokens.spaceSm,
                      AzmTokens.spaceMd + 13,
                      0,
                    ),
                    child: _QuitVerdictLine(workout: workout),
                  ),
                // Near the top, so it is built at once: on a zero-set end it
                // opens the quit sheet, and after *pain* the preview.
                Padding(
                  padding: side,
                  child: QuitReasonSummaryPrompt(workout: workout),
                ),
                // RFC-0004 §D.1 (FB2a) in d056's "How do you feel" card.
                if (workout.asksFeel && !workout.session.feelSkipped)
                  Padding(
                    padding: side.copyWith(top: AzmTokens.spaceMd),
                    child: SessionFeelCard(workout: workout),
                  ),
                Padding(
                  padding: side.copyWith(top: AzmTokens.spaceMd),
                  child: const WeightBmiCard(),
                ),
                // HC1 (RFC-0006 §G.1, `d057`): "Sync to Health Connect" under
                // weight and BMI; gone with the flag off or no Health Connect.
                HealthConnectResultCard(
                  padding: side.copyWith(top: AzmTokens.spaceMd),
                ),
                Padding(
                  padding: side.copyWith(top: AzmTokens.spaceMd),
                  child: AzmCard(
                    key: const Key('summary-details'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: details,
                    ),
                  ),
                ),
                Padding(
                  padding: side,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (workout.programCompleted) ...<Widget>[
                        const SizedBox(height: AzmTokens.spaceMd),
                        WorkoutInfoLine(
                          icon: Icons.emoji_events_outlined,
                          text: l10n.summaryProgramCompleted,
                        ),
                      ],
                      if (workout.phase == WorkoutPhase.completed)
                        FeedbackSuggestionCard(
                          enrollmentId: workout.session.enrollmentId,
                          currentClientSessionId:
                              workout.session.clientSessionId,
                        ),
                      const SizedBox(height: AzmTokens.spaceMd),
                      // RFC-0003 §4.5: a free session has no plan to show
                      // progress in; nor has a custom one (RFC-0008 §C.6).
                      if (!workout.session.isFree)
                        _SummaryPlanProgressCard(
                          enrollmentId: workout.session.enrollmentId!,
                          programDayId: workout.session.programDayId!,
                        ),
                      // RFC-0002 §8 (SR6b): the reminder offer. SP1b-D01
                      // lets at most one of these two cards claim a summary.
                      ReminderSummaryOffer(
                        clientSessionId: workout.session.clientSessionId,
                      ),
                      // ADR-0009 §5 rule 3: the soft offer after the third
                      // workout (hidden while D-044's free access holds).
                      PaywallSummaryOffer(
                        clientSessionId: workout.session.clientSessionId,
                      ),
                      const SizedBox(height: AzmTokens.spaceMd),
                      if (!unsynced &&
                          workout.session.isFree &&
                          !workout.session.isCustom)
                        AzmSecondaryButton(
                          key: const Key('summary-more-workouts'),
                          label: l10n.freeWorkoutPlayerMoreWorkouts,
                          onPressed: () async {
                            await controller.dismiss();
                            if (context.mounted) {
                              context.go(freeWorkoutsLocation);
                            }
                          },
                        ),
                      if (unsynced) ...<Widget>[
                        AzmSecondaryButton(
                          key: const Key('summary-keep'),
                          label: l10n.actionKeepForLater,
                          onPressed: () => context.go(AzmRoutes.homePath),
                        ),
                        const SizedBox(height: AzmTokens.spaceSm),
                        TextButton(
                          key: const Key('summary-discard'),
                          onPressed: () async {
                            final discard = await confirmWorkoutAction(
                              context,
                              title: l10n.summaryDiscardConfirmTitle,
                              body: l10n.summaryDiscardConfirmBody,
                              confirmLabel: l10n.actionDiscardUnsynced,
                              cancelLabel: l10n.actionCancel,
                            );
                            if (!discard) return;
                            await controller.discard();
                            if (context.mounted) {
                              context.go(AzmRoutes.homePath);
                            }
                          },
                          child: Text(l10n.actionDiscardUnsynced),
                        ),
                      ],
                      const SizedBox(height: AzmTokens.spaceLg),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // d056: the Next pill, 21 dp from the edges, over the page.
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(21, 8, 21, 13),
              child: unsynced
                  ? AzmPrimaryButton(
                      key: const Key('summary-retry'),
                      icon: Icons.sync,
                      label: l10n.actionRetrySync,
                      onPressed: controller.retrySync,
                    )
                  : AzmPrimaryButton(
                      key: const Key('summary-done'),
                      label: l10n.rp3ActionNext,
                      onPressed: () => next(toHistory: true),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// After a confirmed completion: SP1b-D01's surfaces as before (the paywall
/// offer reads the review's state first, so it is asked first), and RP3b's
/// next-workout sheet after the first workout ([NextWorkoutPrompt]), which
/// is part of the result page in 1.8.0 (`p106`) and does not take an offer
/// slot (RP3b-D07).
Future<void> _afterConfirmedComplete(
  ProviderContainer container,
  String clientSessionId,
) async {
  unawaited(
    container
        .read(nextWorkoutPromptControllerProvider.notifier)
        .claim(clientSessionId),
  );
  unawaited(
    container
        .read(paywallOfferControllerProvider.notifier)
        .onConfirmedComplete(clientSessionId),
  );
  unawaited(
    container
        .read(reviewPromptControllerProvider.notifier)
        .maybeRequestReview(),
  );
}

/// The "تقدم الخطة" plan-progress card (`14:58`): reuses
/// `programScheduleProvider` (already read by Home and the preview screen,
/// `programControllerProvider`'s own module) from this new call site, the
/// same "no new provider" rule SD3a's Home card followed. Renders nothing
/// when the schedule has not loaded yet, failed, or belongs to a different
/// enrollment than the one this workout was started from (a program left or
/// switched mid-session) — the completion screen's own sync state is the
/// important content; a missing plan card here is not an error state.
class _SummaryPlanProgressCard extends ConsumerWidget {
  const _SummaryPlanProgressCard({
    required this.enrollmentId,
    required this.programDayId,
  });

  final String enrollmentId;
  final String programDayId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final schedule = ref
        .watch(programScheduleProvider)
        .maybeWhen(data: (value) => value, orElse: () => null);
    if (schedule == null || schedule.enrollment.id != enrollmentId) {
      return const SizedBox.shrink();
    }
    final day = schedule.dayById(programDayId);
    final total = schedule.days.length;
    if (day == null || total == 0) return const SizedBox.shrink();

    return AzmCard(
      margin: const EdgeInsets.only(bottom: AzmTokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // UX1: a Wrap, not a Row of ellipsized halves. At 200 % the title
          // was cut to "Plan…"; now the week/day label moves to its own line
          // and either text wraps rather than truncate. Full width, so that
          // on one line the label still sits at the end.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AzmTokens.spaceSm,
              runSpacing: AzmTokens.spaceXs,
              children: <Widget>[
                Text(
                  l10n.summaryPlanProgressTitle,
                  key: const Key('summary-plan-progress-title'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  scheduleDayLabel(l10n, day.day),
                  key: const Key('summary-plan-progress-day'),
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: context.azmSurfaces.accent),
                ),
              ],
            ),
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          ClipRRect(
            borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
            child: LinearProgressIndicator(
              value: schedule.completedCount / total,
              minHeight: 8,
              backgroundColor: context.azmSurfaces.track,
              valueColor: AlwaysStoppedAnimation<Color>(
                context.azmSurfaces.accent,
              ),
            ),
          ),
          const SizedBox(height: AzmTokens.spaceXs),
          Text(
            l10n.homeProgress(schedule.completedCount, total),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: context.azmSurfaces.mutedText),
          ),
        ],
      ),
    );
  }
}

class _SummarySyncStatus extends ConsumerWidget {
  const _SummarySyncStatus({required this.workout});

  final ActiveWorkout workout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final controller = ref.read(activeWorkoutControllerProvider.notifier);
    if (workout.conflictingClientSessionId != null) {
      return WorkoutNoticeCard(
        key: const Key('summary-conflict'),
        icon: Icons.warning_amber_outlined,
        message: l10n.playerConflictOtherSession,
        actionLabel: l10n.actionEndOtherWorkout,
        onAction: controller.resolveConflictByAbandoningOther,
      );
    }
    switch (workout.syncState) {
      case WorkoutSyncState.synced:
        if (workout.session.closedByServer) {
          // The server ended this session elsewhere and the device converged
          // to its record (`SESSION_NOT_ACTIVE` recovery): say so rather than
          // presenting it as this device's own completion.
          return WorkoutInfoLine(
            key: const Key('summary-closed-elsewhere'),
            icon: Icons.devices_other_outlined,
            text: l10n.summaryClosedElsewhere,
          );
        }
        // DR8 (D-060 Q4): "Saved to your history" is the hero's saved
        // button and its info sheet, not a line above the Weight card.
        return const SizedBox.shrink();
      case WorkoutSyncState.syncFailed:
        final failure =
            workout.failure ?? const AzmFailure(kind: AzmErrorKind.unknown);
        return WorkoutInfoLine(
          key: const Key('summary-sync-failed'),
          icon: workout.isOffline
              ? Icons.cloud_off_outlined
              : Icons.sync_problem,
          text: workout.isOffline
              ? l10n.playerOfflineNotice
              : l10n.summarySyncFailedBody(failure.localizedMessage(l10n)),
        );
      case WorkoutSyncState.syncPending:
      case WorkoutSyncState.persistedLocally:
        return WorkoutInfoLine(
          key: const Key('summary-sync-pending'),
          icon: Icons.sync,
          text: l10n.summarySyncPendingBody,
        );
    }
  }
}

/// PRG1 (RFC-0010 §C.5): the verdict of a workout ended before its end.
/// The server decides (`abandon_workout` 1.6.0): "Saved as x% done" for a
/// `partial` session, which counts in the streak and the weekly goal, or
/// "Not saved" when no set was completed. Until it answers, the device's
/// own completed-set count chooses the copy (no figure yet). Nothing for a
/// session the server ended elsewhere.
class _QuitVerdictLine extends StatelessWidget {
  const _QuitVerdictLine({required this.workout});

  final ActiveWorkout workout;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final session = workout.session;
    if (session.closedByServer) return const SizedBox.shrink();
    final result = session.abandonResult;
    final bool saved;
    final String text;
    if (result != null) {
      saved = result.isPartial;
      text = saved
          ? l10n.prg1QuitSavedPartial(result.progress?.percent ?? 0)
          : l10n.prg1QuitNotSaved;
    } else {
      saved = session.localTotals.completedSets > 0;
      text = saved ? l10n.prg1QuitSavingPartial : l10n.prg1QuitNotSaved;
    }
    return WorkoutInfoLine(
      key: Key(saved ? 'summary-quit-saved' : 'summary-quit-not-saved'),
      icon: saved ? Icons.bookmark_added_outlined : Icons.bookmark_border,
      text: text,
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 20, color: context.azmSurfaces.mutedText),
          const SizedBox(width: AzmTokens.spaceSm),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}
