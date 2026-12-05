/// Time for the workout player.
///
/// `docs/design/UI_CONTRACT.md`: the timer relies on a monotonic clock during
/// the session and never trusts the visible countdown alone. [monotonic] is
/// that clock; [now] is the wall clock the RPCs need for `started_at`,
/// `performed_at` and `finished_at`. Neither is read from the UI.
abstract interface class WorkoutClock {
  /// Monotonic within one process run. Meaningless across a restart, which is
  /// why the controller restores a killed session paused instead of trusting
  /// wall-clock differences.
  Duration get monotonic;

  /// The current instant in UTC.
  DateTime now();
}

class SystemWorkoutClock implements WorkoutClock {
  const SystemWorkoutClock();

  static final Stopwatch _stopwatch = Stopwatch()..start();

  @override
  Duration get monotonic => _stopwatch.elapsed;

  @override
  DateTime now() => DateTime.now().toUtc();
}

/// A clock a test moves by hand. Both axes advance together so a timed step
/// and a `performed_at` stay consistent.
class ManualWorkoutClock implements WorkoutClock {
  ManualWorkoutClock({DateTime? start})
    : _now = (start ?? DateTime.utc(2026, 9, 2, 18, 40)).toUtc();

  Duration _monotonic = Duration.zero;
  DateTime _now;

  @override
  Duration get monotonic => _monotonic;

  @override
  DateTime now() => _now;

  void advance(Duration duration) {
    _monotonic += duration;
    _now = _now.add(duration);
  }
}
