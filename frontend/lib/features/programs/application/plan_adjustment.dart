import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/backend/azm_backend.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/ids/client_ids.dart';
import '../../../core/models/workout.dart';
import '../../../core/models/workout_release.dart';
import '../../workout/domain/prescription_adjustment.dart';
import 'program_controller.dart';

/// The build flag of RFC-0004 §D.3 ("when the build flag is off" the entry
/// is hidden). The server's approval gate (`ADJUSTMENT_UNAVAILABLE`) is the
/// other switch; rollback is either (§I.1).
const bool adjustPlanEnabled = true;

/// The newest difficulty row of an enrolment, or null for level 0.
///
/// Kept alive (not auto-disposed) so the last level read survives offline:
/// the workout's offline prediction scales with it (§C.4), and a failed
/// re-read keeps the previous value.
final currentAdjustmentProvider =
    FutureProvider.family<EnrollmentAdjustment?, String>((ref, enrollmentId) {
      ref.watch(enrollmentRefreshTickProvider);
      return ref
          .watch(backendProvider)
          .fetchCurrentAdjustment(enrollmentId: enrollmentId);
    });

/// Set once the server answers `ADJUSTMENT_UNAVAILABLE` (no coach-approved
/// rule in this environment): the entry is hidden for the rest of the run.
final adjustmentUnavailableProvider = StateProvider<bool>((ref) => false);

/// The difficulty level each history session was snapshotted at; sessions
/// at level 0 are absent. Best-effort: the history renders without it.
final sessionAdjustmentLevelsProvider =
    FutureProvider.autoDispose<Map<String, int>>((ref) {
      ref.watch(enrollmentRefreshTickProvider);
      return ref.watch(backendProvider).fetchSessionAdjustmentLevels();
    });

/// What the preview is asked to show: an absolute [level] (the sheet), or a
/// [delta] from the current level (the §D.4 suggestion's ±1).
class AdjustmentPreviewQuery {
  const AdjustmentPreviewQuery({
    required this.enrollmentId,
    this.level,
    this.delta,
  }) : assert((level == null) != (delta == null));

  final String enrollmentId;
  final int? level;
  final int? delta;

  @override
  bool operator ==(Object other) =>
      other is AdjustmentPreviewQuery &&
      other.enrollmentId == enrollmentId &&
      other.level == level &&
      other.delta == delta;

  @override
  int get hashCode => Object.hash(enrollmentId, level, delta);
}

/// One row of the before/after table: an item of a `straight` or `circuit`
/// block at the current level ([now]) and at the new one ([after]).
class AdjustmentPreviewRow {
  const AdjustmentPreviewRow({
    required this.workoutItemId,
    required this.now,
    required this.after,
    this.exerciseName,
  });

  final String workoutItemId;
  final String? exerciseName;
  final ItemSnapshot now;
  final ItemSnapshot after;
}

/// One remaining workout of the schedule, with how many remaining days use
/// it. Warm-up and cool-down rows are left out: they never change.
class AdjustmentPreviewGroup {
  const AdjustmentPreviewGroup({
    required this.workoutReleaseId,
    required this.dayCount,
    required this.rows,
    this.title,
  });

  final String workoutReleaseId;
  final String? title;
  final int dayCount;
  final List<AdjustmentPreviewRow> rows;
}

/// The preview of §D.3, computed on the device from the schedule and the
/// workout releases the schedule already reads, with the contracted rule.
class AdjustmentPreview {
  const AdjustmentPreview({
    required this.enrollmentId,
    required this.currentLevel,
    required this.targetLevel,
    required this.remainingDays,
    required this.groups,
  });

  final String enrollmentId;
  final int currentLevel;

  /// May lie outside `[-2, 2]` for a suggestion at the end of the range;
  /// [isWithinRange] is then false and Apply stays disabled.
  final int targetLevel;
  final int remainingDays;
  final List<AdjustmentPreviewGroup> groups;

  bool get isWithinRange =>
      PrescriptionAdjustmentRule.isValidLevel(targetLevel) &&
      targetLevel != currentLevel;

  /// Pure, so it is unit-testable without a container. Remaining days are
  /// the days not completed, in schedule order; each distinct workout is
  /// one group at its first remaining day.
  static AdjustmentPreview build({
    required ProgramSchedule schedule,
    required Map<String, WorkoutReleaseView> releases,
    required int currentLevel,
    required int targetLevel,
  }) {
    final remaining = schedule.days
        .where((day) => !day.isCompleted)
        .toList(growable: false);
    final dayCounts = <String, int>{};
    for (final day in remaining) {
      dayCounts.update(
        day.day.workoutReleaseId,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    final groups = <AdjustmentPreviewGroup>[];
    for (final releaseId in dayCounts.keys) {
      final release = releases[releaseId];
      if (release == null) continue;
      final rows = <AdjustmentPreviewRow>[];
      for (final block in release.orderedBlocks) {
        if (block.blockKind != BlockKind.straight &&
            block.blockKind != BlockKind.circuit) {
          continue;
        }
        for (final item in block.orderedItems) {
          final base = ItemSnapshot(
            sortOrder: item.sortOrder,
            targetKind: item.targetKind,
            targetMin: item.targetMin,
            targetMax: item.targetMax,
            sets: item.sets,
            restSeconds: item.restSeconds,
            tempo: item.tempo,
          );
          rows.add(
            AdjustmentPreviewRow(
              workoutItemId: item.id,
              exerciseName: item.exercise?.displayName,
              now: PrescriptionAdjustmentRule.adjustItem(
                level: currentLevel,
                blockKind: block.blockKind,
                item: base,
              ),
              after: PrescriptionAdjustmentRule.isValidLevel(targetLevel)
                  ? PrescriptionAdjustmentRule.adjustItem(
                      level: targetLevel,
                      blockKind: block.blockKind,
                      item: base,
                    )
                  : base,
            ),
          );
        }
      }
      // A warm-up-only workout has nothing to compare.
      if (rows.isEmpty) continue;
      groups.add(
        AdjustmentPreviewGroup(
          workoutReleaseId: releaseId,
          title: release.translation?.title,
          dayCount: dayCounts[releaseId]!,
          rows: rows,
        ),
      );
    }
    return AdjustmentPreview(
      enrollmentId: schedule.enrollment.id,
      currentLevel: currentLevel,
      targetLevel: targetLevel,
      remainingDays: remaining.length,
      groups: groups,
    );
  }
}

/// Loads what the preview needs: a fresh level read (which also proves the
/// network is there), the schedule and each remaining workout's release.
final adjustmentPreviewProvider = FutureProvider.autoDispose
    .family<AdjustmentPreview, AdjustmentPreviewQuery>((ref, query) async {
      final backend = ref.watch(backendProvider);
      final current = await backend.fetchCurrentAdjustment(
        enrollmentId: query.enrollmentId,
      );
      final schedule = await ref.watch(programScheduleProvider.future);
      if (schedule == null || schedule.enrollment.id != query.enrollmentId) {
        throw AzmFailure.code(
          AzmErrorCode.enrollmentNotActive,
          details: <String, Object?>{'enrollment_id': query.enrollmentId},
        );
      }
      final releaseIds = <String>{
        for (final day in schedule.days)
          if (!day.isCompleted) day.day.workoutReleaseId,
      };
      final releases = <String, WorkoutReleaseView>{};
      for (final id in releaseIds) {
        final release = await ref.watch(workoutReleaseProvider(id).future);
        if (release != null) releases[id] = release;
      }
      final currentLevel = current?.level ?? 0;
      return AdjustmentPreview.build(
        schedule: schedule,
        releases: releases,
        currentLevel: currentLevel,
        targetLevel: query.level ?? currentLevel + query.delta!,
      );
    });

/// The apply/undo action and its in-flight/failed state.
class PlanAdjustmentState {
  const PlanAdjustmentState({this.busy = false, this.failure});

  final bool busy;
  final AzmFailure? failure;

  /// Adjusting needs the network; it is never queued (§C.3).
  bool get isOffline => failure?.kind == AzmErrorKind.network;
}

/// Sends `adjust_program_difficulty` with an idempotent client id.
///
/// One `client_adjustment_id` is kept per intended change (enrolment, level,
/// source) until the server confirms it, so a retry after a lost answer
/// replays the same row (step 2) instead of failing `no_change` on its own
/// first attempt.
class PlanAdjustmentController extends Notifier<PlanAdjustmentState> {
  final Map<String, String> _clientIds = <String, String>{};

  @override
  PlanAdjustmentState build() => const PlanAdjustmentState();

  /// Sets [level] on [enrollmentId]. Returns the stored row, or null with
  /// the failure in the state.
  Future<EnrollmentAdjustment?> apply({
    required String enrollmentId,
    required int level,
    required AdjustmentSource source,
  }) async {
    state = const PlanAdjustmentState(busy: true);
    final key = '$enrollmentId|$level|${source.wireName}';
    final clientId = _clientIds.putIfAbsent(key, ClientIds.newId);
    try {
      final row = await ref
          .read(backendProvider)
          .adjustProgramDifficulty(
            clientAdjustmentId: clientId,
            enrollmentId: enrollmentId,
            level: level,
            source: source,
          );
      _clientIds.remove(key);
      ref.invalidate(currentAdjustmentProvider(enrollmentId));
      state = const PlanAdjustmentState();
      return row;
    } on AzmFailure catch (failure) {
      switch (failure.code) {
        case AzmErrorCode.adjustmentUnavailable:
          ref.read(adjustmentUnavailableProvider.notifier).state = true;
        case AzmErrorCode.enrollmentNotActive:
        case AzmErrorCode.enrollmentNotFound:
          // The enrolment ended elsewhere: the schedule re-reads.
          ref.read(enrollmentRefreshTickProvider.notifier).state++;
        case AzmErrorCode.adjustmentInvalid:
          // Most likely `no_change` after another device: re-read the level.
          _clientIds.remove(key);
          ref.invalidate(currentAdjustmentProvider(enrollmentId));
        default:
          break;
      }
      state = PlanAdjustmentState(failure: failure);
      return null;
    }
  }

  /// Undoes [last] (Q-9: the last change only): its `previous_level` with
  /// `p_source = 'undo'`.
  Future<EnrollmentAdjustment?> undo({
    required String enrollmentId,
    required EnrollmentAdjustment last,
  }) => apply(
    enrollmentId: enrollmentId,
    level: last.previousLevel,
    source: AdjustmentSource.undo,
  );

  void clearFailure() => state = const PlanAdjustmentState();
}

final planAdjustmentControllerProvider =
    NotifierProvider<PlanAdjustmentController, PlanAdjustmentState>(
      PlanAdjustmentController.new,
    );
