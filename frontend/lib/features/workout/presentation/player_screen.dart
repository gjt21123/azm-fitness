import 'dart:async';

import 'package:flutter/material.dart';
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
import '../../../core/models/profile.dart';
import '../../../core/models/workout.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_media_slot.dart';
import '../../../core/ui/azm_progress.dart';
import '../../../core/ui/azm_text.dart';
import 'player_media_progress.dart';
import '../../catalog/application/exercise_catalog_controller.dart';
import '../../paywall/application/premium_providers.dart';
import '../../paywall/presentation/paywall_sheet.dart';
import '../application/active_workout_controller.dart';
import '../application/voice_coach.dart';
import '../application/workout_feedback.dart';
import '../application/workout_music_controller.dart';
import '../application/workout_preferences.dart';
import '../data/exercise_reaction_store.dart';
import '../domain/local_workout_session.dart';
import '../domain/set_entry.dart';
import '../domain/workout_edits.dart';
import '../domain/workout_plan.dart';
import 'adjusted_plan_label.dart';
import 'exercise_info_sheet.dart';
import 'feedback/easier_plan_offer.dart' show easierPlanAfterQuitProvider;
import 'feedback/quit_overlay.dart';
import 'feedback/quit_reason_sheet.dart';
import 'voice_cues.dart';
import 'workout_common.dart';
import 'workout_labels.dart';
import 'workout_media.dart';
import 'workout_music_sheet.dart';
import 'workout_settings_sheet.dart';

/// The summary route (the player's own copy: `workout_screens.dart` exports
/// this file, so it cannot import that one).
String get _summaryLocation =>
    '${AzmRoutes.workoutPath}/${AzmRoutes.workoutSummaryPath}';

// ---------------------------------------------------------------------------
// UI-11: workout player (RP3: d031, d032, d034, d035, d043, d120, d121,
// d122, d127)
// ---------------------------------------------------------------------------

/// The player, rebuilt on the reference (D-043): a white page with AZM's
/// exercise media in the top 47 % and the controls under it.
///
/// - **Get ready** (d031/d032): "READY TO GO!", the exercise, the countdown
///   ring and the skip arrow.
/// - **Exercise** (d034, d120, d121): the name with "?", the big count or
///   timer, the gradient pill (DONE logs the set; PAUSE on a timed set),
///   Previous | Skip under it, the 3 dp progress bar on the media's edge,
///   back, sound and the thumbs on the media.
/// - **Rest** (d035): the blue screen, the next exercise's media on a white
///   card, "NEXT n/N", REST and its timer, "+20s" and SKIP.
/// - **Quit** (d127): Back or the media's arrow pauses and opens the blue
///   overlay (FB2's reasons, quit, leave for now).
///
/// The voice coach speaks through the device's TTS (F5), the cue tones and
/// haptics are SF3's, and the screen stays on while the workout runs unless
/// the workout settings say otherwise.
class WorkoutPlayerScreen extends ConsumerStatefulWidget {
  const WorkoutPlayerScreen({super.key});

  @override
  ConsumerState<WorkoutPlayerScreen> createState() =>
      _WorkoutPlayerScreenState();
}

class _WorkoutPlayerScreenState extends ConsumerState<WorkoutPlayerScreen>
    with WidgetsBindingObserver {
  /// SF3 addendum A1: the screen stays on while a workout runs here (paused
  /// included: the phone is on the floor either way), and the lock is
  /// released on finish, abandon, leaving the player and backgrounding. RP3:
  /// only while the workout settings' "Keep screen on" is on.
  late final ScreenWake _wake = ref.read(screenWakeProvider);
  late final VoiceCoach _voice;

  /// MUS1: the imported music plays while the player is open and stops when
  /// the workout ends, is abandoned or the player closes.
  late final WorkoutMusicController _music;
  bool _wakeHeld = false;
  bool _foreground = true;

  void _holdWake(bool hold) {
    if (hold == _wakeHeld) return;
    _wakeHeld = hold;
    _wake.keepOn(hold);
  }

  @override
  void initState() {
    super.initState();
    // Read now: `dispose` stops it, when `ref` can no longer be read.
    _voice = ref.read(voiceCoachProvider);
    _music = ref.read(workoutMusicControllerProvider.notifier);
    WidgetsBinding.instance.addObserver(this);
    // The workout started on the preview, before this screen existed: say
    // what the first state is once (the listener below says every change).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final workout = ref.read(activeWorkoutControllerProvider);
      if (workout != null && workout.isRunning) {
        _speak(null, workout);
        unawaited(_music.startForWorkout());
      }
      // MEDIA1 (RFC-0011 §C.5): this workout's loops or posters, next first.
      if (workout != null) {
        unawaited(
          prefetchWorkoutMedia(
            ref,
            workout.plan,
            fromExerciseIndex: workout.currentStep?.exerciseIndex ?? 0,
            reduceMotion: MediaQuery.maybeDisableAnimationsOf(context) ?? false,
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _holdWake(false);
    _voice.stop();
    // After the frame: a provider must not change while the tree finalizes.
    final music = _music;
    Future<void>.microtask(() async {
      try {
        await music.stopForWorkout();
      } on Object {
        // The container went with the player; its music engine stopped.
      }
    });
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Going to the background folds the running seconds into the stored
    // document, so a kill from there loses nothing the user saw.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      ref.read(activeWorkoutControllerProvider.notifier).persistNow();
    }
    _foreground = state == AppLifecycleState.resumed;
    _holdWake(_wakeWanted(ref.read(activeWorkoutControllerProvider)));
  }

  bool _wakeWanted(ActiveWorkout? workout) =>
      _foreground &&
      (workout?.isRunning ?? false) &&
      ref.read(workoutSettingsControllerProvider).keepScreenOn;

  /// The voice coach's lines for one change (RP3, F5), when the voice guide
  /// is on; a pause, a quit or the end stops it mid-sentence.
  void _speak(ActiveWorkout? previous, ActiveWorkout next) {
    // PF3: the master mute silences the voice too; coach tips have a switch.
    final settings = ref.read(workoutSettingsControllerProvider);
    if (!settings.voiceOn) return;
    if (next.phase == WorkoutPhase.paused &&
        previous?.phase != WorkoutPhase.paused) {
      _voice.stop();
      return;
    }
    final l10n = AppL10n.of(context);
    final lines = <String>[
      ...voiceLinesFor(previous, next, l10n, coachTips: settings.coachTipsOn),
      ?switchSidesLine(previous, next, l10n),
    ];
    if (lines.isEmpty) return;
    _voice.speak(
      lines.join(' '),
      languageTag: voiceLanguageTag(Localizations.localeOf(context)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final workout = ref.watch(activeWorkoutControllerProvider);
    final contentLocale = ref.watch(activeContentLocaleProvider);
    ref.watch(workoutSettingsControllerProvider.select((s) => s.keepScreenOn));
    _holdWake(_wakeWanted(workout));
    if (workout != null && workout.session.contentLocale != contentLocale) {
      // The plan's names were read in the locale the workout started in; a
      // language switch mid-workout re-reads them without touching progress.
      Future<void>.microtask(
        () => ref
            .read(activeWorkoutControllerProvider.notifier)
            .relocalize(contentLocale),
      );
    }

    ref.listen<ActiveWorkout?>(activeWorkoutControllerProvider, (
      previous,
      next,
    ) {
      if (next != null) _speak(previous, next);
      if (next == null || !next.isRunning) unawaited(_music.stopForWorkout());
      // The summary takes over as soon as the completion starts, whether or
      // not the server has answered: sync state is shown there.
      if (next != null && !next.isRunning && (previous?.isRunning ?? true)) {
        context.go(_summaryLocation);
      }
    });

    if (workout == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.screenWorkoutPlayer)),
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
    if (!workout.isRunning) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.screenWorkoutPlayer)),
        body: SafeArea(
          child: WorkoutMessageState(
            icon: Icons.flag_outlined,
            message: l10n.summarySyncPendingBody,
            actionLabel: l10n.screenWorkoutSummary,
            onAction: () => context.go(_summaryLocation),
          ),
        ),
      );
    }

    final step = workout.currentStep;
    final Widget body;
    if (workout.phase == WorkoutPhase.preparing) {
      body = _GetReadyView(workout: workout);
    } else if (step != null && step.isRest) {
      body = _RestView(workout: workout);
    } else {
      body = _WorkView(
        key: ValueKey<int>(workout.session.stepIndex),
        workout: workout,
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        // Back during an active session pauses and asks (F13, WKO-18); the
        // document is already persisted, so leaving only pauses the timer.
        await openQuitOverlay(context, ref);
      },
      child: Scaffold(
        backgroundColor: context.azmSurfaces.card,
        body: KeyedSubtree(key: const Key('workout-player'), child: body),
      ),
    );
  }
}

/// Back on the player (the system Back or the media's arrow, F13), in the
/// 1.8.0 steps (RP3b):
///
/// 1. the timer stops and the light overlay opens (`p102`): "Continue"
///    resumes, "Restart" plays the exercise on screen again from its first
///    set (D-055 C26; the preview's "Restart" starts over), "Do it
///    later" goes on;
/// 2. the blue "Quit" screen (`p103`): its arrow resumes; a reason leaves
///    the workout paused for later with the reason held on the device and
///    opens its preview (`p104`: "Restart" and "Continue · x% done"); *pain*
///    and "Quit ›" end it with `abandon_workout` (RFC-0004 §D.2: the reason
///    is recorded before the closing call is queued; D-033 unchanged).
Future<void> openQuitOverlay(BuildContext context, WidgetRef ref) async {
  final controller = ref.read(activeWorkoutControllerProvider.notifier);
  final workout = ref.read(activeWorkoutControllerProvider);
  if (workout == null || !workout.isRunning) return;
  final wasPaused = workout.phase == WorkoutPhase.paused;
  if (!wasPaused) controller.pause();
  final container = ProviderScope.containerOf(context, listen: false);
  final session = workout.session;
  // An exercise is done only after every planned work step is completed,
  // including every circuit round. A skipped or unfinished set does not
  // count; the one-set qualification for a partial session is separate.
  final completedExercises = <int, bool>{};
  for (final step in workout.plan.steps.where((step) => step.isWork)) {
    completedExercises[step.exerciseIndex] =
        (completedExercises[step.exerciseIndex] ?? true) &&
        (session.logFor(step)?.isCompleted ?? false);
  }
  final exercisesDone = completedExercises.values.where((done) => done).length;
  final choice = await showQuitOverlay(context, exercisesDone: exercisesDone);
  switch (choice) {
    case QuitOverlayChoice.resume:
      if (!wasPaused) controller.resume();
      return;
    case QuitOverlayChoice.restart:
      // D-055 C26: the exercise on screen starts again, not the workout.
      controller.restart(currentExercise: true);
      return;
    case QuitOverlayChoice.later:
      break;
  }
  if (!context.mounted) return;
  final answer = await showQuitReasonSheet(
    context,
    enrollmentId: session.enrollmentId,
    inWorkout: true,
  );
  switch (answer.action) {
    case QuitSheetAction.resume:
      if (!wasPaused) controller.resume();
    case QuitSheetAction.leave:
      final reason = answer.reason;
      if (reason != null) await controller.holdQuitReason(reason);
      if (context.mounted) context.go(_previewLocation(session));
    case QuitSheetAction.quit:
      // FB2c: *pain*'s "End and preview an easier plan" is remembered in
      // memory only; the summary opens the preview after the closing call.
      if (answer.easierPlan) {
        container.read(easierPlanAfterQuitProvider.notifier).state =
            session.clientSessionId;
      }
      await controller.abandon(quitReason: answer.reason);
  }
}

/// The preview of the workout [session] plays: its programme day, the
/// free workout's release, or (PRG1) a custom run's definition, whose plan
/// key is no release (the player cannot import `workout_screens.dart`,
/// which exports it).
String _previewLocation(LocalWorkoutSession session) {
  final custom = session.customWorkoutId;
  if (session.isCustom && custom != null) {
    return AzmRoutes.customWorkoutPreviewLocation(custom);
  }
  final day = session.programDayId;
  if (day == null) {
    return AzmRoutes.freeWorkoutPreviewLocation(session.workoutReleaseId);
  }
  return Uri(
    path: AzmRoutes.workoutPath,
    queryParameters: <String, String>{AzmRoutes.workoutDayParameter: day},
  ).toString();
}

/// The media area of the player (d034, d120): AZM's own exercise media on
/// the light well, 47 % of the screen up to 433 dp, with the reference's
/// round controls on it — back at the top start, sound at the top end, the
/// thumbs at the bottom end — and the 3 dp progress bar on its lower edge.
class _MediaArea extends ConsumerWidget {
  const _MediaArea({
    required this.workout,
    required this.exercise,
    this.showBack = true,
  });

  final ActiveWorkout workout;
  final PlannedExercise? exercise;

  /// DR5 (`p094`): get ready has no back disc; the system Back still opens
  /// the quit overlay ([openQuitOverlay]).
  final bool showBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final size = MediaQuery.sizeOf(context);
    final height = (size.height * 0.4736).clamp(160.0, 433.0);
    final total = workout.plan.workStepCount;
    final exerciseId = exercise?.exercise?.exerciseId;
    final reaction = exerciseId == null
        ? null
        : ref.watch(exerciseReactionsControllerProvider)[exerciseId];
    final reactions = ref.read(exerciseReactionsControllerProvider.notifier);
    return SizedBox(
      height: height,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: WorkoutExerciseMedia(
              exercise: exercise?.exercise,
              padding: const EdgeInsets.fromLTRB(56, 24, 56, 24),
              // DR2-F03 (MEDIA1): the player autoplays the loop; reduce
              // motion, offline or no decoder show its poster.
              role: AzmMediaRole.loop,
            ),
          ),
          if (showBack)
            PositionedDirectional(
              start: 8,
              top: 8,
              child: _RoundMediaButton(
                key: const Key('player-abandon'),
                icon: Icons.arrow_back,
                tooltip: l10n.actionEndWorkout,
                onPressed: () => openQuitOverlay(context, ref),
              ),
            ),
          // 1.8.0 (p094/p097): music, then the gear at the top end; the gear
          // opens the workout settings sheet (p095), the note the music
          // sheet (MUS1). The coach video is VID1.
          PositionedDirectional(
            end: 8,
            top: 4,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _RoundMediaButton(
                  key: const Key('player-music'),
                  icon: Icons.music_note,
                  tooltip: l10n.mus1Music,
                  onPressed: () => _whilePaused(
                    ref,
                    workout,
                    () => showWorkoutMusicSheet(context),
                  ),
                ),
                _RoundMediaButton(
                  key: const Key('player-settings'),
                  icon: Icons.settings,
                  tooltip: l10n.rp3bSettingsSheetTitle,
                  onPressed: () => _whilePaused(
                    ref,
                    workout,
                    () => showWorkoutSettingsSheet(context, inPlayer: true),
                  ),
                ),
              ],
            ),
          ),
          if (exerciseId != null)
            PositionedDirectional(
              end: 8,
              bottom: 12,
              child: Row(
                children: <Widget>[
                  _RoundMediaButton(
                    key: const Key('player-dislike'),
                    icon: reaction == ExerciseReaction.dislike
                        ? Icons.thumb_down
                        : Icons.thumb_down_outlined,
                    tooltip: l10n.rp3Dislike,
                    selected: reaction == ExerciseReaction.dislike,
                    onPressed: () =>
                        reactions.toggle(exerciseId, ExerciseReaction.dislike),
                  ),
                  _RoundMediaButton(
                    key: const Key('player-like'),
                    icon: reaction == ExerciseReaction.like
                        ? Icons.thumb_up
                        : Icons.thumb_up_outlined,
                    tooltip: l10n.rp3Like,
                    selected: reaction == ExerciseReaction.like,
                    onPressed: () =>
                        reactions.toggle(exerciseId, ExerciseReaction.like),
                  ),
                ],
              ),
            ),
          if (total > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AzmSegmentedProgressBar(
                key: const Key('player-progress'),
                completed: workout.completedWorkSteps.clamp(0, total),
                total: total,
                current: playerMediaStepFraction(workout),
                semanticLabel: l10n.playerProgress(
                  workout.completedWorkSteps,
                  total,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// d034's round controls on the media: a 40 dp `#E1E1E1` disc with a
/// white glyph inside a 48 dp target; the selected thumb is blue.
class _RoundMediaButton extends StatelessWidget {
  const _RoundMediaButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  /// Null for an action; true/false for a toggle (the thumbs).
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final on = selected ?? false;
    final button = IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      isSelected: selected,
      style: IconButton.styleFrom(
        // d034: the discs sample `#E1E1E1` on the light well (the outline
        // grey); the dark theme uses its control grey.
        backgroundColor: on
            ? AzmTokens.action
            : (Theme.of(context).brightness == Brightness.dark
                  ? AzmTokens.inkControl
                  : AzmTokens.outline),
        // The reference's glyph is white (1.3:1 on the disc); AZM draws it
        // in the secondary grey so it keeps 3:1 (WCAG 1.4.11, RP3-D06).
        foregroundColor: on || Theme.of(context).brightness == Brightness.dark
            ? AzmTokens.surface
            : AzmTokens.textSecondary,
        fixedSize: const Size.square(40),
        minimumSize: const Size.square(40),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      icon: Icon(icon, size: 22),
    );
    return selected == null ? button : Semantics(toggled: on, child: button);
  }
}

/// The exercise name in capitals with the "?" that opens the info sheet
/// (d034 "RUSSIAN TWIST ⓘ"), centred.
class _ExerciseTitle extends ConsumerWidget {
  const _ExerciseTitle({
    required this.workout,
    required this.exercise,
    this.color,
    this.textAlign = TextAlign.center,
  });

  final ActiveWorkout workout;
  final PlannedExercise? exercise;
  final Color? color;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final name = exercise?.displayName ?? l10n.workoutExerciseFallback;
    final style = theme.textTheme.exerciseName?.copyWith(color: color);
    final current = exercise;
    return Wrap(
      alignment: textAlign == TextAlign.center
          ? WrapAlignment.center
          : WrapAlignment.start,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        Text(
          displayExerciseName(name),
          key: const Key('player-exercise-name'),
          textAlign: textAlign,
          style: style,
        ),
        if (current != null)
          IconButton(
            key: const Key('player-instructions'),
            tooltip: l10n.playerInstructionsLabel,
            color: color ?? context.azmSurfaces.mutedText,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.help_outline),
            onPressed: () => _openInstructions(
              context,
              ref,
              wasPaused: workout.phase == WorkoutPhase.paused,
              exercise: current,
            ),
          ),
      ],
    );
  }
}

/// Runs [open] (a sheet over the player) with the workout paused, and
/// resumes it afterwards unless it was already paused (QA-23's rule for the
/// info sheet, RP3b for the settings, mode and rest sheets).
Future<void> _whilePaused(
  WidgetRef ref,
  ActiveWorkout workout,
  Future<void> Function() open,
) async {
  final controller = ref.read(activeWorkoutControllerProvider.notifier);
  final wasPaused = workout.phase == WorkoutPhase.paused;
  if (!wasPaused) controller.pause();
  await open();
  if (!wasPaused) controller.resume();
}

/// QA-23: the current step's clock pauses while the info sheet covers it
/// and resumes the moment it closes — the same pause/resume the player
/// itself uses. Opened while already paused, it leaves the workout paused.
Future<void> _openInstructions(
  BuildContext context,
  WidgetRef ref, {
  required bool wasPaused,
  required PlannedExercise exercise,
}) async {
  final controller = ref.read(activeWorkoutControllerProvider.notifier);
  if (!wasPaused) controller.pause();
  await showExerciseInfoSheet(
    context,
    entries: <ExerciseInfoEntry>[
      ExerciseInfoEntry(exercise: exercise.exercise, item: exercise.item),
    ],
    index: 0,
  );
  if (!wasPaused) controller.resume();
}

// --- Get ready (d031, d032) -------------------------------------------------

/// WKO-11 "Ready" (SR1) in the reference layout: the coming exercise's
/// media, "READY TO GO!", its name with "?", the 120 dp countdown ring and
/// the skip arrow beside it ("Start now"). No active time is counted.
class _GetReadyView extends ConsumerWidget {
  const _GetReadyView({required this.workout});

  final ActiveWorkout workout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final controller = ref.read(activeWorkoutControllerProvider.notifier);
    final total = ref.watch(getReadySecondsProvider);
    final seconds = workout.prepareRemainingSeconds ?? total;
    final exercise = workout.currentExercise;
    final name = exercise?.displayName ?? l10n.workoutExerciseFallback;
    // PF2 (p094, measured from `ui/p094-player-getready.xml`): under the
    // media the free height is shared 85 : 83 : 64 dp above the title,
    // between the name and the ring, and under the ring, so the three sit
    // in the lower part of the screen; on a short screen or at large text
    // the gaps shrink to nothing and the page scrolls.
    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        key: const Key('player-get-ready'),
        slivers: <Widget>[
          SliverToBoxAdapter(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _MediaArea(
                  workout: workout,
                  exercise: exercise,
                  showBack: false,
                ),
                _PlayerNotices(workout: workout),
              ],
            ),
          ),
          SliverFillRemaining(
            hasScrollBody: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Spacer(flex: 85),
                const SizedBox(height: AzmTokens.spaceLg),
                Text(
                  l10n.rp3ReadyTitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineLarge?.copyWith(
                    color: surfaces.accent,
                  ),
                ),
                const SizedBox(height: AzmTokens.spaceSm),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 36),
                  child: _ExerciseTitle(workout: workout, exercise: exercise),
                ),
                const Spacer(flex: 83),
                const SizedBox(height: AzmTokens.spaceLg),
                SizedBox(
                  height: 120,
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      Semantics(
                        // Its own node, so a screen reader announces the countdown
                        // as a live region instead of folding it into the page.
                        container: true,
                        liveRegion: true,
                        label: l10n.rp3ReadySemantics(name, seconds),
                        excludeSemantics: true,
                        child: SizedBox.square(
                          dimension: 120,
                          child: Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              // p094: the blue arc grows with the seconds gone
                              // from 12 o'clock, mirrored in RTL.
                              Transform.flip(
                                flipX:
                                    Directionality.of(context) ==
                                    TextDirection.rtl,
                                child: CircularProgressIndicator(
                                  value: total <= 0
                                      ? 0
                                      : ((total - seconds) / total).clamp(
                                          0.0,
                                          1.0,
                                        ),
                                  strokeWidth: 8,
                                  backgroundColor: surfaces.track,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    surfaces.accent,
                                  ),
                                ),
                              ),
                              Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '$seconds',
                                    key: const Key('player-get-ready-seconds'),
                                    textScaler: TextScaler.noScaling,
                                    style: theme.textTheme.displayMedium,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // d031/p094: the "›" sits 126 dp from the ring's centre, on
                      // the end side.
                      Align(
                        alignment: AlignmentDirectional.center,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(start: 248),
                          child: IconButton(
                            key: const Key('player-start-now'),
                            tooltip: l10n.actionStartNow,
                            iconSize: 40,
                            color: surfaces.accent,
                            style: IconButton.styleFrom(
                              minimumSize: const Size.square(56),
                            ),
                            onPressed: controller.startNow,
                            // p094's plain "›", pointing forward in the reading
                            // direction.
                            icon: Icon(
                              Directionality.of(context) == TextDirection.rtl
                                  ? Icons.chevron_left
                                  : Icons.chevron_right,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AzmTokens.spaceLg),
                const Spacer(flex: 64),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// --- Exercise (d034, d120, d121) -------------------------------------------

/// One set of one exercise: the name with "?", the set or each-side line,
/// the count (×N with −/+ to correct it, and the load for a loaded move) or
/// the timer, the pill, then Previous | Skip.
class _WorkView extends ConsumerWidget {
  const _WorkView({required this.workout, super.key});

  final ActiveWorkout workout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final controller = ref.read(activeWorkoutControllerProvider.notifier);
    final unitSystem = ref.watch(unitSystemProvider);
    final step = workout.currentStep;
    final exercise = workout.currentExercise;
    if (step == null || exercise == null) {
      return Center(child: Text(l10n.summaryFinishingTitle));
    }
    final item = exercise.item;
    final paused = workout.phase == WorkoutPhase.paused;
    final loggedHere = workout.currentStepLog;
    final perSide = exerciseIsPerSide(exercise);
    final rpe = item.targetRpe;
    final subline = <String>[
      if (perSide && !step.isTimed)
        l10n.rp3EachSide(formatNumber(item.targetMin ?? 0)),
      // CL1a-F04: a timed per-side set is split in two; the voice says
      // "switch sides" halfway.
      if (perSide && step.isTimed) l10n.pf2EachSideTimed,
      // CL1a-F04: snapshot v3's optional effort ceiling.
      if (rpe != null) l10n.pf2TargetRpe(rpe),
      if (item.sets > 1 || exercise.block.rounds > 1)
        <String>[
          if (exercise.block.rounds > 1)
            l10n.playerRoundOf(step.roundNumber, exercise.block.rounds),
          l10n.rp3SetOf(step.setNumber, item.sets),
        ].join(' · '),
    ];

    final top = <Widget>[
      _MediaArea(workout: workout, exercise: exercise),
      _PlayerNotices(workout: workout),
    ];
    final header = <Widget>[
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 19),
        child: _ExerciseTitle(workout: workout, exercise: exercise),
      ),
      if (exercise.substitutionReason != null)
        Text(
          l10n.workoutSubstituted,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: surfaces.mutedText),
        ),
      for (final line in subline) ...<Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        Text(
          line,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: surfaces.mutedText,
          ),
        ),
      ],
      Center(child: AdjustedPlanLabel(level: workout.plan.adjustmentLevel)),
      if (loggedHere != null) ...<Widget>[
        const SizedBox(height: AzmTokens.spaceMd),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AzmTokens.spaceLg),
          child: WorkoutInfoLine(
            key: const Key('player-editing-logged'),
            icon: Icons.history,
            text: l10n.playerEditingLoggedSet,
          ),
        ),
      ],
    ];

    return SafeArea(
      bottom: false,
      child: _SetPanel(
        // The steppers start from the step's own target; a different unit
        // or mode rebuilds them.
        key: ValueKey<(int, UnitSystem, bool)>((
          workout.session.stepIndex,
          unitSystem,
          step.isTimed,
        )),
        top: top,
        header: header,
        workout: workout,
        exercise: exercise,
        step: step,
        item: item,
        controller: controller,
        unitSystem: unitSystem,
        logged: loggedHere,
        hasExternalLoad: exercise.hasExternalLoad,
        paused: paused,
      ),
    );
  }
}

/// "Skip" (SR4: the rest of this exercise is recorded as skipped and the
/// player moves to the next one): asks first only when sets of this
/// exercise are already logged as done, and says they are kept.
Future<void> _skipExercise(
  BuildContext context,
  ActiveWorkout workout,
  ActiveWorkoutController controller,
) async {
  final fromStep = workout.session.stepIndex;
  final done = workout.currentExerciseCompletedSets;
  if (done > 0) {
    final l10n = AppL10n.of(context);
    final skip = await confirmWorkoutAction(
      context,
      title: l10n.playerSkipExerciseConfirmTitle,
      body: l10n.playerSkipExerciseConfirmBody(
        done,
        workout.currentExerciseSets.length,
      ),
      confirmLabel: l10n.actionSkipExercise,
      cancelLabel: l10n.actionCancel,
    );
    if (!skip) return;
  }
  await controller.skipExercise(fromStep: fromStep);
}

/// The set under the media: [header] (the name, lines and notices), the
/// count or the timer, the 1.8.0 mode chip (p139) for an exercise that can
/// be done by reps or by time, and the control bar pinned at the bottom
/// (p097): Previous, the pill, Skip.
///
/// A counted set (reps, distance) shows "×N" between small −/+ buttons,
/// starting at the target (or at what was logged when the user came back
/// with Previous), and a loaded move adds a compact load stepper (SF3-A3,
/// SR2b); the pill (✓) logs those values. A timed set counts down and logs
/// itself at zero (BR-03); its pill pauses it and fills with the time gone.
class _SetPanel extends StatefulWidget {
  const _SetPanel({
    required this.top,
    required this.header,
    required this.workout,
    required this.exercise,
    required this.step,
    required this.item,
    required this.controller,
    required this.unitSystem,
    required this.hasExternalLoad,
    required this.paused,
    this.logged,
    super.key,
  });

  /// The media and the notices under it.
  final List<Widget> top;

  /// The name, its lines and notes, above the count or the timer.
  final List<Widget> header;
  final ActiveWorkout workout;
  final PlannedExercise exercise;
  final WorkoutStep step;
  final ItemSnapshot item;
  final ActiveWorkoutController controller;
  final UnitSystem unitSystem;
  final bool hasExternalLoad;
  final bool paused;
  final LocalSetLog? logged;

  @override
  State<_SetPanel> createState() => _SetPanelState();
}

class _SetPanelState extends State<_SetPanel> {
  late final SetEntryRanges _ranges = SetEntryRanges.forItem(
    widget.item,
    unitSystem: widget.unitSystem,
  );
  late num _primary = _ranges.primary.clamp(_initialPrimary());

  /// In the user's unit (kg or lb), not in kg.
  late num _load = _ranges.load.clamp(
    UnitConversion.entryFromKg(widget.logged?.loadKg ?? 0, widget.unitSystem),
  );
  bool _submitting = false;

  num _initialPrimary() {
    final logged = widget.logged;
    if (logged != null && logged.isCompleted) {
      final num? value = switch (widget.item.targetKind) {
        TargetKind.duration => logged.durationSeconds,
        TargetKind.distance => logged.distanceMetres,
        TargetKind.reps || TargetKind.unknown => logged.reps,
      };
      if (value != null) return value;
    }
    return widget.item.targetMin ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final kind = widget.item.targetKind;
    final timed = widget.step.isTimed;
    final showLoad = kind == TargetKind.reps && widget.hasExternalLoad;
    final String primaryLabel = switch (kind) {
      TargetKind.reps => l10n.playerRepsLabel,
      TargetKind.duration => l10n.playerDurationLabel,
      TargetKind.distance => l10n.playerDistanceLabel,
      TargetKind.unknown => l10n.playerRepsLabel,
    };
    final exercise = widget.exercise;
    // p139: the chip shows on an exercise that supports both modes.
    final timeMode = exercise.timedSeconds != null;
    final supportsModes =
        timeMode ||
        timeModeSecondsFor(
              widget.item,
              hasExternalLoad: exercise.hasExternalLoad,
            ) !=
            null;
    final remaining = widget.workout.stepRemainingSeconds ?? 0;
    final duration = widget.workout.currentStepDurationSeconds ?? 0;

    // DR5 (`p097`, `p139`, measured at 425 dp): under the media the free
    // height is shared about 92 : 66 : 68 above the name, between the name
    // and the count or timer, and above the bar, so the two sit in the lower
    // part of the screen; on a short screen or at large text the gaps shrink
    // to their minimum and the page scrolls.
    return Column(
      children: <Widget>[
        Expanded(
          child: CustomScrollView(
            key: const Key('player-work'),
            slivers: <Widget>[
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: widget.top,
                ),
              ),
              SliverFillRemaining(
                hasScrollBody: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    const SizedBox(height: AzmTokens.spaceLg),
                    const Spacer(flex: 92),
                    ...widget.header,
                    const SizedBox(height: AzmTokens.spaceMd),
                    const Spacer(flex: 66),
                    ..._count(
                      context,
                      primaryLabel,
                      kind,
                      timed,
                      showLoad,
                      supportsModes,
                      timeMode,
                      remaining,
                    ),
                    const SizedBox(height: AzmTokens.spaceMd),
                    const Spacer(flex: 68),
                  ],
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: _ControlBar(
            workout: widget.workout,
            controller: widget.controller,
            timed: timed,
            paused: widget.paused,
            progress: !timed || duration <= 0
                ? 0
                : ((duration - remaining) / duration).clamp(0.0, 1.0),
            onDone: _submitting ? null : _log,
          ),
        ),
      ],
    );
  }

  /// The count (×N between −/+) or the timer, the mode chip and the load.
  List<Widget> _count(
    BuildContext context,
    String primaryLabel,
    TargetKind kind,
    bool timed,
    bool showLoad,
    bool supportsModes,
    bool timeMode,
    int remaining,
  ) {
    final l10n = AppL10n.of(context);
    return <Widget>[
      if (timed)
        _Countdown(seconds: remaining)
      else
        _CountStepper(
          keyPrefix: 'player-primary',
          label: primaryLabel,
          prefix: kind == TargetKind.distance ? null : '×',
          suffix: kind == TargetKind.distance ? l10n.playerDistanceLabel : null,
          value: _primary,
          range: _ranges.primary,
          large: true,
          onChanged: _submitting
              ? null
              : (value) => setState(() => _primary = value),
        ),
      if (supportsModes) ...<Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        Center(
          child: _ModeChip(workout: widget.workout, time: timeMode),
        ),
      ],
      if (showLoad && !timed) ...<Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        _CountStepper(
          keyPrefix: 'player-load',
          label: switch (widget.unitSystem) {
            UnitSystem.metric => l10n.playerLoadLabel,
            UnitSystem.imperial => l10n.playerLoadLabelImperial,
          },
          value: _load,
          range: _ranges.load,
          onChanged: _submitting
              ? null
              : (value) => setState(() => _load = value),
        ),
      ],
    ];
  }

  Future<void> _log() async {
    setState(() => _submitting = true);
    // A load of 0 is "no external load": nothing is sent. The stepper counts
    // in the user's unit; the set is recorded in kg. A load the user did not
    // touch on a set logged earlier keeps its exact kg.
    final num? load = _load == 0
        ? null
        : UnitConversion.kgFromEntry(
            _load,
            widget.unitSystem,
            previousKg: widget.logged?.loadKg,
          );
    switch (widget.item.targetKind) {
      case TargetKind.reps:
      case TargetKind.unknown:
        await widget.controller.logSet(reps: _primary.round(), loadKg: load);
      case TargetKind.duration:
        await widget.controller.logSet(durationSeconds: _primary.round());
      case TargetKind.distance:
        await widget.controller.logSet(distanceMetres: _primary);
    }
  }
}

/// p139's "⇄ Reps" chip under the count (or the timer in time mode): a grey
/// outlined stadium that opens "Choose mode" (p140) with the set paused.
class _ModeChip extends ConsumerWidget {
  const _ModeChip({required this.workout, required this.time});

  final ActiveWorkout workout;
  final bool time;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final label = time ? l10n.rp3bModeTime : l10n.rp3bModeReps;
    return Semantics(
      button: true,
      label: label,
      hint: l10n.rp3bModeChipHint,
      excludeSemantics: true,
      child: Material(
        color: surfaces.surfaceMuted,
        shape: StadiumBorder(side: BorderSide(color: surfaces.divider)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('player-mode-chip'),
          onTap: () =>
              _whilePaused(ref, workout, () => showWorkoutModeSheet(context)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AzmTokens.minTapTarget,
              minWidth: 112,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.swap_horiz, size: 20, color: surfaces.mutedText),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: surfaces.mutedText),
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

/// p097/p100/p139's control bar: two 74 dp grey squares (Previous, Skip)
/// around the pill, all radius 18, 13 dp apart, 23 dp from the edges. The
/// pill is the accent colour with ✓ on a counted set (DONE logs it); on a
/// timed set its accent fill grows with the seconds gone over the track,
/// with ⏸ (PAUSE), and paused it shows ▶ (RESUME) over the same fill. The
/// fill grows from the start side (mirrored in RTL like every progress bar,
/// RP1-D05; the reference fills from the left).
class _ControlBar extends StatelessWidget {
  const _ControlBar({
    required this.workout,
    required this.controller,
    required this.timed,
    required this.paused,
    required this.progress,
    required this.onDone,
  });

  final ActiveWorkout workout;
  final ActiveWorkoutController controller;
  final bool timed;
  final bool paused;
  final double progress;
  final VoidCallback? onDone;

  /// 74 dp at 425 dp wide (`p097`: 74.6; the ✓ pill 205 dp, 48 % of the
  /// width); DR5: shrunk by the width rule on a narrower phone, never below
  /// the 48 dp target.
  static const double _height = 74;
  static const double _radius = AzmTokens.radiusCardLarge;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final height = context.azmDp(_height, floor: AzmScale.minTapTarget);
    final rtl = Directionality.of(context) == TextDirection.rtl;

    Widget square({
      required Key key,
      required IconData icon,
      required String tooltip,
      required VoidCallback? onPressed,
      String? hint,
    }) {
      // The label is the glyph's, so it is read once (not as a tooltip
      // too); the hint joins the same node.
      return Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: SizedBox.square(
          dimension: height,
          child: IconButton(
            key: key,
            onPressed: onPressed,
            style: IconButton.styleFrom(
              backgroundColor: surfaces.surfaceMuted,
              disabledBackgroundColor: surfaces.surfaceMuted,
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              disabledForegroundColor: AzmTokens.textDisabled,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(_radius),
              ),
            ),
            icon: Semantics(
              hint: hint,
              child: Icon(icon, size: 28, semanticLabel: tooltip),
            ),
          ),
        ),
      );
    }

    final String pillLabel;
    final IconData pillIcon;
    final Key pillKey;
    final VoidCallback? onPill;
    final bool solid;
    if (paused) {
      pillLabel = l10n.rp3ActionResume;
      pillIcon = Icons.play_arrow;
      pillKey = const Key('player-resume');
      onPill = controller.resume;
      solid = !timed;
    } else if (timed) {
      pillLabel = l10n.rp3ActionPause;
      pillIcon = Icons.pause;
      pillKey = const Key('player-pause-resume');
      onPill = controller.pause;
      solid = false;
    } else {
      pillLabel = l10n.rp3ActionDone;
      pillIcon = Icons.check;
      pillKey = const Key('player-log-set');
      onPill = onDone;
      solid = true;
    }
    final fill = solid ? 1.0 : progress;
    // The glyph sits in the middle: white once the fill has passed it.
    final glyph = fill >= 0.5
        ? AzmTokens.surface
        : Theme.of(context).colorScheme.onSurface;
    final percent = (progress * 100).round();

    final pill = Semantics(
      button: true,
      enabled: onPill != null,
      label: pillLabel,
      value: timed ? l10n.rp3bPillProgress(percent) : null,
      excludeSemantics: true,
      onTap: onPill,
      child: Tooltip(
        message: pillLabel,
        excludeFromSemantics: true,
        child: Material(
          key: pillKey,
          color: surfaces.track,
          borderRadius: BorderRadius.circular(_radius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPill,
            child: SizedBox(
              height: height,
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  FractionallySizedBox(
                    key: const Key('player-pill-fill'),
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: fill,
                    child: const ColoredBox(color: AzmTokens.action),
                  ),
                  Center(child: Icon(pillIcon, size: 36, color: glyph)),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(23, 0, 23, 13),
      child: Row(
        children: <Widget>[
          square(
            key: const Key('player-previous'),
            // The glyphs point back and forth in the reading direction
            // (the reference leaves them unmirrored).
            icon: rtl ? Icons.skip_next : Icons.skip_previous,
            tooltip: l10n.actionPreviousSetSemantics,
            onPressed: workout.previousStepIndex == null
                ? null
                : controller.previous,
          ),
          const SizedBox(width: 13),
          Expanded(child: pill),
          const SizedBox(width: 13),
          square(
            key: const Key('player-skip-exercise'),
            icon: rtl ? Icons.skip_previous : Icons.skip_next,
            tooltip: l10n.rp3ActionSkip,
            hint: l10n.actionSkipExerciseSemantics,
            onPressed: workout.canSkipExercise
                ? () => _skipExercise(context, workout, controller)
                : null,
          ),
        ],
      ),
    );
  }
}

/// The timer (d120 `00:11`, 56 bold): `mm:ss`, and the last three seconds
/// as one large blue digit on the same tick as the audible 3-2-1 (SF3 item
/// 2). On the rest screen ([onPrimary]) the digit sits on a white disc. The
/// box keeps one height so nothing moves under a finger at 3 s.
class _Countdown extends StatelessWidget {
  const _Countdown({required this.seconds, this.onPrimary = false});

  final int seconds;
  final bool onPrimary;

  static const double _finalSize = AzmTokens.textSizeDisplay * 2;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The box follows the text scale (up to 1.5×) so large-text users get a
    // larger timer; the clock scales down to fit instead of wrapping.
    final box = MediaQuery.textScalerOf(context)
        .scale(_finalSize)
        .clamp(_finalSize, _finalSize * 1.5);
    final finalSeconds = seconds >= 1 && seconds <= 3;
    final ink = onPrimary ? AzmTokens.surface : theme.colorScheme.onSurface;
    final Widget child;
    if (!finalSeconds) {
      child = Text(
        formatTimer(seconds),
        key: const Key('player-countdown'),
        style: theme.textTheme.displayLarge?.copyWith(color: ink),
      );
    } else {
      child = Container(
        key: const Key('player-countdown-final'),
        width: box,
        height: box,
        alignment: Alignment.center,
        decoration: onPrimary
            ? const BoxDecoration(
                color: AzmTokens.surface,
                shape: BoxShape.circle,
              )
            : null,
        child: Text(
          '$seconds',
          key: const Key('player-countdown'),
          textScaler: TextScaler.noScaling,
          style: theme.textTheme.displayLarge?.copyWith(
            fontSize: box * 0.8,
            height: 1,
            color: onPrimary ? AzmTokens.action : context.azmSurfaces.accent,
          ),
        ),
      );
    }
    return SizedBox(
      height: box,
      child: Center(
        child: FittedBox(fit: BoxFit.scaleDown, child: child),
      ),
    );
  }
}

/// The count with its correction (SF3b, DEF-17: the player never opens a
/// keyboard): "×N" (d034, 56 bold) between two small −/+ discs, or the
/// compact load stepper. A tap moves one [StepperRange.step]; holding
/// repeats, and after about a second each repeat moves five steps; the value
/// stays inside [range] (addendum A2). Keys: `<keyPrefix>-value`,
/// `-increase`, `-decrease`.
class _CountStepper extends StatefulWidget {
  const _CountStepper({
    required this.keyPrefix,
    required this.label,
    required this.value,
    required this.range,
    required this.onChanged,
    this.prefix,
    this.suffix,
    this.large = false,
  });

  final String keyPrefix;
  final String label;
  final num value;
  final StepperRange range;
  final String? prefix;
  final String? suffix;
  final bool large;

  /// Null disables both buttons (the set is being logged).
  final ValueChanged<num>? onChanged;

  @override
  State<_CountStepper> createState() => _CountStepperState();
}

class _CountStepperState extends State<_CountStepper> {
  static const Duration _repeatEvery = Duration(milliseconds: 100);
  static const int _accelerateAfter = 10;

  Timer? _repeat;
  int _repeats = 0;

  /// The value the repeat timer moves from: [_CountStepper.value] only
  /// catches up on the parent's next build.
  late num _current = widget.value;

  @override
  void didUpdateWidget(_CountStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    _current = widget.value;
    if (widget.onChanged == null) _stopRepeat();
  }

  @override
  void dispose() {
    _stopRepeat();
    super.dispose();
  }

  void _nudge({required bool up}) {
    final onChanged = widget.onChanged;
    final next = up
        ? widget.range.increment(_current)
        : widget.range.decrement(_current);
    if (onChanged == null || next == _current) {
      _stopRepeat();
      return;
    }
    _current = next;
    onChanged(next);
  }

  void _startRepeat({required bool up}) {
    _stopRepeat();
    _repeats = 0;
    _nudge(up: up);
    _repeat = Timer.periodic(_repeatEvery, (_) {
      _repeats++;
      final steps = _repeats > _accelerateAfter ? 5 : 1;
      for (var i = 0; i < steps && _repeat != null; i++) {
        _nudge(up: up);
      }
    });
  }

  void _stopRepeat() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final range = widget.range;
    final value = widget.value;
    final enabled = widget.onChanged != null;
    final buttonSize = widget.large ? 44.0 : 40.0;

    Widget button({required bool up}) {
      final active =
          enabled &&
          (up ? range.canIncrement(value) : range.canDecrement(value));
      // No `tooltip`: a Tooltip's own long-press would compete with the
      // hold-to-repeat gesture. The icon carries the spoken label instead.
      return GestureDetector(
        onLongPressStart: active ? (_) => _startRepeat(up: up) : null,
        onLongPressEnd: active ? (_) => _stopRepeat() : null,
        onLongPressCancel: active ? _stopRepeat : null,
        child: IconButton(
          key: Key('${widget.keyPrefix}-${up ? 'increase' : 'decrease'}'),
          style: IconButton.styleFrom(
            backgroundColor: surfaces.surfaceMuted,
            foregroundColor: theme.colorScheme.onSurface,
            disabledBackgroundColor: surfaces.surfaceMuted,
            disabledForegroundColor: AzmTokens.textDisabled,
            fixedSize: Size.square(buttonSize),
            minimumSize: Size.square(buttonSize),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          onPressed: active ? () => _nudge(up: up) : null,
          icon: Icon(
            up ? Icons.add : Icons.remove,
            semanticLabel: up
                ? l10n.playerStepperIncrease(widget.label)
                : l10n.playerStepperDecrease(widget.label),
          ),
        ),
      );
    }

    final shown = formatNumber(value);
    final style = widget.large
        ? theme.textTheme.displayLarge?.copyWith(height: 1)
        : theme.textTheme.titleLarge;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (!widget.large)
          Text(
            widget.label,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: surfaces.mutedText,
            ),
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            button(up: false),
            const SizedBox(width: AzmTokens.spaceSm),
            Flexible(
              child: Semantics(
                container: true,
                label: widget.label,
                value: shown,
                increasedValue: formatNumber(range.increment(value)),
                decreasedValue: formatNumber(range.decrement(value)),
                onIncrease: enabled && range.canIncrement(value)
                    ? () => _nudge(up: true)
                    : null,
                onDecrease: enabled && range.canDecrement(value)
                    ? () => _nudge(up: false)
                    : null,
                excludeSemantics: true,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minWidth: widget.large ? 140 : 72,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: <Widget>[
                        if (widget.prefix != null)
                          Text(widget.prefix!, style: style),
                        Text(
                          shown,
                          key: Key('${widget.keyPrefix}-value'),
                          style: style,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AzmTokens.spaceSm),
            button(up: true),
          ],
        ),
      ],
    );
  }
}

// --- Rest (d035, d037) --------------------------------------------------

/// WKO-16 on the reference's blue screen: the next exercise's media on a
/// white card with rounded lower corners, "NEXT n/N", its name with "?" and
/// its target at the end, then REST and the timer, "+20s" (the current rest
/// only, WKO-17) and SKIP. The voice coach says what comes next.
class _RestView extends ConsumerWidget {
  const _RestView({required this.workout});

  final ActiveWorkout workout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final controller = ref.read(activeWorkoutControllerProvider.notifier);
    final plan = workout.plan;
    final index = workout.session.stepIndex;
    final nextIndex = plan.nextWorkStepIndex(index);
    final nextStep = nextIndex == null ? null : plan.steps[nextIndex];
    final nextExercise = nextStep == null
        ? null
        : plan.exercises[nextStep.exerciseIndex];
    final paused = workout.phase == WorkoutPhase.paused;
    final extension = workout.session.restExtensionSeconds;
    final remaining = workout.stepRemainingSeconds ?? 0;
    final size = MediaQuery.sizeOf(context);
    final cardHeight = (size.height * 0.3988).clamp(140.0, 364.0);
    const white = AzmTokens.surface;

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: AzmTokens.primaryScreenGradient,
      ),
      // DR5 (`p098`, measured at 425 dp): the card and the next row at the
      // top, "Rest" and the timer in the middle, "+20s" and SKIP (158 ×
      // 57 dp, 42 dp from the sides) pinned at the bottom; the page scrolls
      // only when it does not fit.
      child: CustomScrollView(
        key: const Key('player-rest'),
        slivers: <Widget>[
          SliverToBoxAdapter(
            child: Container(
              decoration: BoxDecoration(
                color: context.azmSurfaces.card,
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(AzmTokens.radiusCardLarge),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
              child: SizedBox(
                height: cardHeight,
                child: Stack(
                  children: <Widget>[
                    Positioned.fill(
                      child: WorkoutExerciseMedia(
                        exercise: nextExercise?.exercise,
                        padding: const EdgeInsets.all(AzmTokens.spaceLg),
                        // DR2-F03 (MEDIA1): the rest card shows a still.
                        role: AzmMediaRole.poster,
                      ),
                    ),
                    PositionedDirectional(
                      start: 8,
                      top: 8,
                      child: _RoundMediaButton(
                        key: const Key('player-abandon'),
                        icon: Icons.arrow_back,
                        tooltip: l10n.actionEndWorkout,
                        onPressed: () => openQuitOverlay(context, ref),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AzmTokens.spaceMd,
                AzmTokens.spaceMd,
                AzmTokens.spaceMd,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _RestNotices(workout: workout),
                  if (nextExercise != null && nextIndex != null) ...<Widget>[
                    Container(
                      key: const Key('player-rest-next'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            l10n.rp3RestNext(
                              plan.visitOrdinal(nextIndex),
                              plan.visitCount,
                            ),
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: white,
                            ),
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: <Widget>[
                              Expanded(
                                child: _ExerciseTitle(
                                  workout: workout,
                                  exercise: nextExercise,
                                  color: white,
                                  textAlign: TextAlign.start,
                                ),
                              ),
                              const SizedBox(width: AzmTokens.spaceSm),
                              Text(
                                compactTarget(l10n, nextExercise.item),
                                key: const Key('player-rest-next-target'),
                                // "×8–12" reads left to right in Arabic too.
                                textDirection: TextDirection.ltr,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: white,
                                ),
                              ),
                            ],
                          ),
                          if (nextExercise.item.sets > 1)
                            Text(
                              l10n.rp3SetOf(
                                nextStep!.setNumber,
                                nextExercise.item.sets,
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: white,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: AzmTokens.spaceXl),
                  const Spacer(flex: 83),
                  Text(
                    l10n.rp3RestTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: white,
                    ),
                  ),
                  Semantics(
                    container: true,
                    liveRegion: true,
                    label: l10n.rp3RestSemantics(remaining),
                    excludeSemantics: true,
                    child: _Countdown(seconds: remaining, onPrimary: true),
                  ),
                  if (extension > 0)
                    Text(
                      l10n.playerRestExtended(extension),
                      key: const Key('player-rest-extended'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(color: white),
                    ),
                  const SizedBox(height: AzmTokens.spaceSm),
                  // p098: "Edit rest time", a wash stadium under the timer
                  // (152 × 43 dp), opening the rest sheet (p099). DR5: drawn
                  // 43 dp in the 48 dp target; the label stays 19 bold, not
                  // the reference's 15 regular, because white on the wash is
                  // 3.7:1 (WCAG AA large text).
                  Center(
                    child: FilledButton(
                      key: const Key('player-edit-rest'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(152, 43),
                        tapTargetSize: MaterialTapTargetSize.padded,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AzmTokens.spaceLg,
                        ),
                        backgroundColor: AzmTokens.onPrimaryWash,
                        foregroundColor: white,
                        textStyle: theme.textTheme.titleLarge,
                      ),
                      onPressed: () => _whilePaused(
                        ref,
                        workout,
                        () => showRestTimerSheet(context),
                      ),
                      child: Text(l10n.rp3bRestEdit),
                    ),
                  ),
                  const SizedBox(height: AzmTokens.spaceXl),
                  const Spacer(flex: 93),
                  // p098: "+20s" (wash) and SKIP (white) side by side, 158 ×
                  // 57 dp, 42 dp from the screen sides, 24 dp apart.
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 26),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: paused
                              ? AzmInversePillButton(
                                  key: const Key('player-resume'),
                                  minHeight: 57,
                                  tone: AzmInversePillTone.solid,
                                  icon: Icons.play_arrow,
                                  label: l10n.rp3ActionResume,
                                  onPressed: controller.resume,
                                )
                              : Tooltip(
                                  message: l10n.actionExtendRestSemantics,
                                  child: AzmInversePillButton(
                                    key: const Key('player-extend-rest'),
                                    minHeight: 57,
                                    tone: AzmInversePillTone.wash,
                                    label: l10n.actionExtendRest,
                                    onPressed: () => controller.extendRest(20),
                                  ),
                                ),
                        ),
                        const SizedBox(width: AzmTokens.spaceLg),
                        Expanded(
                          child: AzmInversePillButton(
                            key: const Key('player-skip-rest'),
                            minHeight: 57,
                            tone: paused
                                ? AzmInversePillTone.wash
                                : AzmInversePillTone.solid,
                            label: l10n.rp3RestSkip,
                            onPressed: controller.skipRest,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 21 + MediaQuery.paddingOf(context).bottom),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The notices on the blue rest screen: the same quiet cards, which carry
/// their own fill.
class _RestNotices extends StatelessWidget {
  const _RestNotices({required this.workout});

  final ActiveWorkout workout;

  @override
  Widget build(BuildContext context) => _SyncBanner(workout: workout);
}

/// The notices under the media on the white pages: sync problems (never a
/// "synced" badge, DEF-11) and the resumed line.
class _PlayerNotices extends StatelessWidget {
  const _PlayerNotices({required this.workout});

  final ActiveWorkout workout;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AzmTokens.spaceMd,
        AzmTokens.spaceSm,
        AzmTokens.spaceMd,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _SyncBanner(workout: workout),
          if (workout.resumedFromStorage)
            WorkoutInfoLine(
              icon: Icons.history,
              text: l10n.playerResumedNotice,
            ),
        ],
      ),
    );
  }
}

/// Sync state of the whole session, rendered with an icon and text, never
/// colour alone. Silent while pending: the reference player shows nothing,
/// and the result screen states the sync.
class _SyncBanner extends ConsumerWidget {
  const _SyncBanner({required this.workout});

  final ActiveWorkout workout;

  /// The workouts whose `ENTITLEMENT_REQUIRED` already opened the paywall
  /// in this run: it opens by itself once, then from the notice's button.
  static final Set<String> _paywallOpenedFor = <String>{};

  void _openPaywallOnce(
    BuildContext context,
    WidgetRef ref,
    String clientSessionId,
  ) {
    if (!_paywallOpenedFor.add(clientSessionId)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      // The answer is authoritative: re-read the premium state (1.0.6).
      ref.read(premiumRefreshTickProvider.notifier).state++;
      showPaywall(context, ref, serverRefused: true);
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final controller = ref.read(activeWorkoutControllerProvider.notifier);
    final failure = workout.failure;

    if (workout.conflictingClientSessionId != null) {
      return WorkoutNoticeCard(
        key: const Key('player-conflict'),
        icon: Icons.warning_amber_outlined,
        message: l10n.playerConflictOtherSession,
        actionLabel: l10n.actionEndOtherWorkout,
        onAction: controller.resolveConflictByAbandoningOther,
      );
    }
    if (workout.startRefused && failure != null) {
      // The server refused `start_workout` for good (enrollment left or
      // completed elsewhere, day or release gone, entitlement lapsed): no
      // retry can record this workout, so the user is told why and may drop
      // it. Home re-reads the enrollment afterwards. SP1b: a lapsed
      // entitlement opens the paywall once instead of the generic error.
      final entitlement = failure.code == AzmErrorCode.entitlementRequired;
      if (entitlement) {
        _openPaywallOnce(context, ref, workout.session.clientSessionId);
      }
      return WorkoutNoticeCard(
        key: Key(
          entitlement ? 'player-start-entitlement' : 'player-start-refused',
        ),
        icon: entitlement
            ? Icons.workspace_premium_outlined
            : Icons.block_outlined,
        message: entitlement
            ? l10n.paywallOfferPlayerLocked
            // CW1b-2 (rpc-workout-runtime 1.4.0 recovery notes): a custom
            // run refused for an exercise that left the library.
            : failure.code == AzmErrorCode.customExerciseUnavailable
            ? l10n.cw1b2StartUnavailable
            : l10n.playerStartRefusedNotice(failure.localizedMessage(l10n)),
        secondaryActionLabel: entitlement ? l10n.paywallOfferSeePlans : null,
        onSecondaryAction: entitlement
            ? () => showPaywall(context, ref, serverRefused: true)
            : null,
        actionLabel: l10n.actionDiscardUnsynced,
        onAction: () async {
          final discard = await confirmWorkoutAction(
            context,
            title: l10n.summaryDiscardConfirmTitle,
            body: l10n.summaryDiscardConfirmBody,
            confirmLabel: l10n.actionDiscardUnsynced,
            cancelLabel: l10n.actionCancel,
          );
          if (!discard) return;
          await controller.discardRefusedStart();
          if (context.mounted) context.go(AzmRoutes.homePath);
        },
      );
    }
    if (workout.isOffline) {
      return WorkoutNoticeCard(
        key: const Key('player-offline'),
        icon: Icons.cloud_off_outlined,
        message: l10n.playerOfflineNotice,
        actionLabel: l10n.actionRetrySync,
        onAction: controller.retrySync,
      );
    }
    if (workout.syncState == WorkoutSyncState.syncFailed && failure != null) {
      return WorkoutNoticeCard(
        key: const Key('player-sync-failed'),
        icon: Icons.sync_problem,
        message: l10n.playerSyncFailedNotice(failure.localizedMessage(l10n)),
        actionLabel: l10n.actionRetrySync,
        onAction: controller.retrySync,
      );
    }
    return const SizedBox.shrink();
  }
}
