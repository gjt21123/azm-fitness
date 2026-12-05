import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/application/session_controller.dart';
import '../../features/auth/presentation/save_progress_sheet.dart';
import '../../features/workout/application/active_workout_controller.dart';

/// Whether the "save your progress" sheet is waiting to be shown.
///
/// ADR-0008 §1: a guest is asked after a completed workout, at most once per
/// completed workout, and can dismiss it; it never blocks a workout. The
/// completion screen belongs to `features/workout`, which this session may not
/// edit, so the ask is raised here when that screen is closed and shown on the
/// next shell screen (Home, where the summary's "Done" goes).
class SaveProgressPromptController extends Notifier<bool> {
  @override
  bool build() => false;

  void request() => state = true;

  /// Called by [SaveProgressPromptHost] when it shows the sheet.
  void consume() => state = false;
}

final saveProgressPromptProvider =
    NotifierProvider<SaveProgressPromptController, bool>(
      SaveProgressPromptController.new,
    );

/// Raises the prompt when a guest's **completed** workout is dismissed from
/// the summary (`phase == completed`, then no active workout). An abandoned
/// workout, including D-033's zero-set end, never asks. Called once by the
/// router provider so it lives as long as the app.
void watchCompletedGuestWorkouts(Ref ref) {
  ref.listen<ActiveWorkout?>(activeWorkoutControllerProvider, (previous, next) {
    if (previous?.phase != WorkoutPhase.completed || next != null) return;
    if (!ref.read(sessionControllerProvider).isGuest) return;
    ref.read(saveProgressPromptProvider.notifier).request();
  });
}

/// Shows the sheet over the shell once a prompt is pending, including one
/// raised while the shell was not mounted (the workout routes sit outside it).
class SaveProgressPromptHost extends ConsumerStatefulWidget {
  const SaveProgressPromptHost({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<SaveProgressPromptHost> createState() =>
      _SaveProgressPromptHostState();
}

class _SaveProgressPromptHostState
    extends ConsumerState<SaveProgressPromptHost> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showIfPending());
  }

  void _showIfPending() {
    if (!mounted || !ref.read(saveProgressPromptProvider)) return;
    ref.read(saveProgressPromptProvider.notifier).consume();
    // A guest who already saved (or signed out) in between is not asked.
    if (!ref.read(sessionControllerProvider).isGuest) return;
    showSaveProgressSheet(context);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(saveProgressPromptProvider, (_, pending) {
      if (pending) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _showIfPending());
      }
    });
    return widget.child;
  }
}
