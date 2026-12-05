import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/ids/client_ids.dart';
import '../../../core/models/enrollment.dart';
import '../../../core/models/program_listing.dart';
import '../../../core/models/workout.dart';
import '../../../core/models/workout_release.dart';
import '../../catalog/application/exercise_catalog_controller.dart';
import 'program_catalog.dart';

/// Today's date, as a date. Overridden in tests so "today", "rest day" and
/// "upcoming" are deterministic.
///
/// The profile carries an IANA `timezone`, but the app bundles no time-zone
/// database, so the device's local date stands in for the profile date. The
/// two differ only for a user whose device zone is not their profile zone
/// around midnight; recorded as a known limitation in the S13 handoff.
final todayProvider = Provider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
});

/// The caller's active enrollment with its schedule, or null when not
/// enrolled. Re-read whenever [enrollmentRefreshTickProvider] moves.
final activeEnrollmentProvider = FutureProvider<ProgramEnrollmentView?>((ref) {
  ref.watch(enrollmentRefreshTickProvider);
  return ref
      .watch(backendProvider)
      .fetchActiveEnrollment(locale: ref.watch(activeContentLocaleProvider));
});

/// Every session of one enrollment, newest first.
final enrollmentSessionsProvider = FutureProvider.autoDispose
    .family<List<WorkoutSessionSummary>, String>((ref, enrollmentId) {
      ref.watch(enrollmentRefreshTickProvider);
      return ref
          .watch(backendProvider)
          .fetchEnrollmentSessions(enrollmentId: enrollmentId);
    });

/// Published programs for browsing (UI-07): the releases of the challenge
/// catalog (CL1b: `program_listings`, templates excluded), in `sort_order`.
/// Derived from [programListingsProvider], which a retry invalidates.
final publishedProgramsProvider =
    FutureProvider.autoDispose<List<ProgramReleaseView>>((ref) async {
      final listings = await ref.watch(programListingsProvider.future);
      return <ProgramReleaseView>[
        for (final listing in listings) listing.release,
      ];
    });

/// One workout release by id, for the preview and for starting a workout.
final workoutReleaseProvider = FutureProvider.autoDispose
    .family<WorkoutReleaseView?, String>((ref, workoutReleaseId) {
      return ref
          .watch(backendProvider)
          .fetchWorkoutRelease(
            locale: ref.watch(activeContentLocaleProvider),
            workoutReleaseId: workoutReleaseId,
          );
    });

/// How a program day stands in the enrolment's sequence (RFC-0010 §E.1,
/// D-055 C21): only a fully completed day opens the next one, and calendar
/// dates gate nothing (the map may still print them).
enum ScheduleDayState {
  /// A completed session exists for the day. It stays open (repeatable).
  completed,

  /// The frontier: the first day in `(week, day)` order without a completed
  /// session, the only new day `start_workout` accepts. A partial session
  /// does not move it.
  current,

  /// After the frontier: `start_workout` answers `PROGRAM_DAY_LOCKED`.
  locked,
}

class ScheduleDay {
  const ScheduleDay({
    required this.day,
    required this.date,
    required this.state,
    this.hasActiveSession = false,
  });

  final ProgramDayView day;

  /// `started_on` plus the day's offset in the schedule: a label only.
  final DateTime date;
  final ScheduleDayState state;

  /// A server session for this day is still `active`.
  final bool hasActiveSession;

  bool get isCompleted => state == ScheduleDayState.completed;
  bool get isCurrent => state == ScheduleDayState.current;
  bool get isLocked => state == ScheduleDayState.locked;
}

/// The schedule of the active enrollment, derived from the enrollment and
/// its sessions (the frontier), with today's date for the labels and for
/// "done today".
class ProgramSchedule {
  ProgramSchedule({
    required this.enrollment,
    required this.days,
    required this.today,
    this.completedToday = false,
  });

  /// Pure derivation, so it is unit-testable without a container.
  factory ProgramSchedule.build({
    required ProgramEnrollmentView enrollment,
    required List<WorkoutSessionSummary> sessions,
    required DateTime today,
  }) {
    final startedOn = parseDate(enrollment.startedOn) ?? today;
    final completedDayIds = <String>{};
    var completedToday = false;
    for (final session in sessions) {
      if (session.status != WorkoutSessionStatus.completed ||
          session.planDayId == null) {
        continue;
      }
      completedDayIds.add(session.planDayId!);
      final finished =
          parseDate(session.finishedLocalDate ?? '') ??
          session.finishedAt?.toLocal();
      if (finished != null && _sameDate(finished, today)) {
        completedToday = true;
      }
    }
    final activeDayIds = <String>{
      for (final session in sessions)
        if (session.status == WorkoutSessionStatus.active &&
            session.planDayId != null)
          session.planDayId!,
    };
    final ordered = <ProgramDayView>[...enrollment.release.days]
      ..sort((a, b) {
        final byWeek = a.weekNumber.compareTo(b.weekNumber);
        return byWeek != 0 ? byWeek : a.dayNumber.compareTo(b.dayNumber);
      });
    final days = <ScheduleDay>[];
    var frontierFound = false;
    for (final day in ordered) {
      final ScheduleDayState state;
      if (completedDayIds.contains(day.id)) {
        state = ScheduleDayState.completed;
      } else if (frontierFound) {
        state = ScheduleDayState.locked;
      } else {
        frontierFound = true;
        state = ScheduleDayState.current;
      }
      days.add(
        ScheduleDay(
          day: day,
          date: startedOn.add(
            Duration(days: (day.weekNumber - 1) * 7 + (day.dayNumber - 1)),
          ),
          state: state,
          hasActiveSession: activeDayIds.contains(day.id),
        ),
      );
    }
    return ProgramSchedule(
      enrollment: enrollment,
      days: days,
      today: today,
      completedToday: completedToday,
    );
  }

  final ProgramEnrollmentView enrollment;
  final List<ScheduleDay> days;
  final DateTime today;

  /// A day of this enrolment was completed today (local date): Home says so
  /// and still offers the frontier, which opens at once (§E.1).
  final bool completedToday;

  /// The frontier day, or null when every day is done (or there are none).
  ScheduleDay? get frontierDay {
    for (final day in days) {
      if (day.isCurrent) return day;
    }
    return null;
  }

  bool get allCompleted =>
      days.isNotEmpty && days.every((day) => day.isCompleted);

  int get completedCount => days.where((day) => day.isCompleted).length;

  /// Training days not done yet (the progress count, RFC-0011 §E.2's
  /// "progress"); the hero's "N days left" is [daysLeft].
  int get remainingCount => days.length - completedCount;

  /// The ids of the days with a completed session.
  Set<String> get completedDayIds => <String>{
    for (final day in days)
      if (day.isCompleted) day.day.id,
  };

  /// "N days left" (RFC-0011 §E.2, DR6): the numbered days of the map not
  /// yet passed, rest days included; one rule with the challenge card.
  int daysLeft(ProgramMapStyle style) => programDaysLeft(
    enrollment.release,
    style,
    completedDayIds: completedDayIds,
  );

  ScheduleDay? dayById(String programDayId) {
    for (final day in days) {
      if (day.day.id == programDayId) return day;
    }
    return null;
  }

  /// Days grouped by week, in order.
  Map<int, List<ScheduleDay>> get byWeek {
    final weeks = <int, List<ScheduleDay>>{};
    for (final day in days) {
      weeks.putIfAbsent(day.day.weekNumber, () => <ScheduleDay>[]).add(day);
    }
    return weeks;
  }

  /// `YYYY-MM-DD` as a local date; null when the value is not a date.
  static DateTime? parseDate(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (match == null) return null;
    return DateTime(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
  }

  static bool _sameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

// ---------------------------------------------------------------------------
// DR6 (RFC-0011 §E.1, §E.2; D-060 Q5, D-061): numbered maps. A programme day
// sits in a seven-day slot, so its ordinal is `(week − 1) × 7 + day`; every
// slot of the map's span is numbered, and a slot without a `program_days`
// row is a numbered rest day. Presentation only: no column is added.
// ---------------------------------------------------------------------------

/// The day's ordinal in its programme (§E.1): `(week − 1) × 7 + day`.
int programDayOrdinal(ProgramDayView day) =>
    (day.weekNumber - 1) * 7 + day.dayNumber;

/// The weeks a programme's map draws: the release's duration, or its last
/// day's week when a release lists more; at least one.
int planWeekCount(ProgramReleaseView release) {
  var weeks = release.durationWeeks;
  for (final day in release.days) {
    if (day.weekNumber > weeks) weeks = day.weekNumber;
  }
  return weeks < 1 ? 1 : weeks;
}

/// The numbered days a map draws (§E.2 "span"): the last day's ordinal for
/// a day list; seven a week for a grid (and for an unknown style). A day
/// list without days falls back to the grid's span.
int programSpan(ProgramReleaseView release, ProgramMapStyle style) {
  if (style == ProgramMapStyle.dayList && release.days.isNotEmpty) {
    var last = 0;
    for (final day in release.days) {
      final ordinal = programDayOrdinal(day);
      if (ordinal > last) last = ordinal;
    }
    return last;
  }
  return planWeekCount(release) * 7;
}

/// The numbered days passed (§E.2): a workout day once completed; a rest
/// day once every workout day before it is completed. A rest day is never
/// "done" (§E.4); it is only behind the user.
int programDaysPassed(
  ProgramReleaseView release,
  ProgramMapStyle style, {
  required Set<String> completedDayIds,
}) {
  final span = programSpan(release, style);
  final byOrdinal = <int, ProgramDayView>{
    for (final day in release.days) programDayOrdinal(day): day,
  };
  var passed = 0;
  var allBeforeDone = true;
  for (var ordinal = 1; ordinal <= span; ordinal++) {
    final day = byOrdinal[ordinal];
    if (day == null) {
      if (allBeforeDone) passed++;
      continue;
    }
    final done = completedDayIds.contains(day.id);
    if (done) {
      passed++;
    } else {
      allBeforeDone = false;
    }
  }
  return passed;
}

/// "N days left" (§E.2, PAR2's "one days-left rule"): span − passed. The
/// challenge card's length and the map's hero read the same numbers, so a
/// new 14-day list reads 14 in both places.
int programDaysLeft(
  ProgramReleaseView release,
  ProgramMapStyle style, {
  Set<String> completedDayIds = const <String>{},
}) {
  final span = programSpan(release, style);
  final left =
      span -
      programDaysPassed(release, style, completedDayIds: completedDayIds);
  return left < 0 ? 0 : left;
}

/// How a programme's map is drawn: its listing's `map_style`. A release
/// without a listing in [listings] (a retired release still serving an
/// enrolment, or a read that has not arrived) is drawn as a grid, the
/// style every programme had before DR6.
ProgramMapStyle programMapStyleOf(
  Iterable<ProgramListing> listings,
  String programReleaseId,
) {
  for (final listing in listings) {
    if (listing.release.id == programReleaseId) {
      return listing.mapStyle == ProgramMapStyle.dayList
          ? ProgramMapStyle.dayList
          : ProgramMapStyle.weekGrid;
    }
  }
  return ProgramMapStyle.weekGrid;
}

/// The active enrollment's schedule, or null when not enrolled.
final programScheduleProvider = FutureProvider<ProgramSchedule?>((ref) async {
  final enrollment = await ref.watch(activeEnrollmentProvider.future);
  if (enrollment == null) return null;
  final sessions = await ref.watch(
    enrollmentSessionsProvider(enrollment.id).future,
  );
  return ProgramSchedule.build(
    enrollment: enrollment,
    sessions: sessions,
    today: ref.watch(todayProvider),
  );
});

/// The enroll/leave actions and their in-flight/failed state.
class EnrollmentActionState {
  const EnrollmentActionState({this.busy = false, this.failure});

  final bool busy;
  final AzmFailure? failure;
}

/// Enrolls and leaves with idempotent client ids.
///
/// One `client_enrollment_id` is kept per program release for the life of the
/// controller, so a retry after a network failure replays the same enrollment
/// (`enroll_in_program` rule 3) instead of hitting
/// `ENROLLMENT_ACTIVE_EXISTS` on its own first attempt.
class EnrollmentActionController extends Notifier<EnrollmentActionState> {
  final Map<String, String> _clientEnrollmentIds = <String, String>{};

  @override
  EnrollmentActionState build() => const EnrollmentActionState();

  Future<bool> enroll(String programReleaseId) async {
    state = const EnrollmentActionState(busy: true);
    final clientEnrollmentId = _clientEnrollmentIds.putIfAbsent(
      programReleaseId,
      ClientIds.newId,
    );
    try {
      await ref
          .read(backendProvider)
          .enrollInProgram(
            clientEnrollmentId: clientEnrollmentId,
            programReleaseId: programReleaseId,
          );
      ref.read(enrollmentRefreshTickProvider.notifier).state++;
      state = const EnrollmentActionState();
      return true;
    } on AzmFailure catch (failure) {
      state = EnrollmentActionState(failure: failure);
      return false;
    }
  }

  Future<bool> leave(String enrollmentId) async {
    state = const EnrollmentActionState(busy: true);
    try {
      await ref.read(backendProvider).leaveProgram(enrollmentId: enrollmentId);
      ref.read(enrollmentRefreshTickProvider.notifier).state++;
      state = const EnrollmentActionState();
      return true;
    } on AzmFailure catch (failure) {
      state = EnrollmentActionState(failure: failure);
      return false;
    }
  }

  void clearFailure() => state = const EnrollmentActionState();
}

final enrollmentActionControllerProvider =
    NotifierProvider<EnrollmentActionController, EnrollmentActionState>(
      EnrollmentActionController.new,
    );
