/// RFC-0002 (D-032): the device-local reminder schedule. Nothing here ever
/// leaves the device: it is stored under one versioned `shared_preferences`
/// key and turned into local notifications by the planner.
library;

/// The most reminders a user can keep (RFC-0002 §2, TM-31).
const int maxReminders = 5;

/// The most occurrences any one local day may carry (RFC-0002 §2, TM-31).
const int maxOccurrencesPerDay = 3;

/// A calendar date on the device's wall clock, without a time zone.
class LocalDate implements Comparable<LocalDate> {
  const LocalDate(this.year, this.month, this.day);

  /// Parses `yyyy-mm-dd`; null for anything else.
  static LocalDate? tryParse(Object? value) {
    if (value is! String) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (match == null) return null;
    final date = LocalDate(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
    final check = DateTime.utc(date.year, date.month, date.day);
    if (check.year != date.year ||
        check.month != date.month ||
        check.day != date.day) {
      return null;
    }
    return date;
  }

  final int year;
  final int month;
  final int day;

  /// ISO weekday: 1 = Monday … 7 = Sunday.
  int get weekday => DateTime.utc(year, month, day).weekday;

  LocalDate addDays(int days) {
    final next = DateTime.utc(year, month, day + days);
    return LocalDate(next.year, next.month, next.day);
  }

  @override
  int compareTo(LocalDate other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

  @override
  bool operator ==(Object other) =>
      other is LocalDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-'
      '${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';
}

/// One reminder: a wall-clock time on chosen ISO weekdays.
class Reminder {
  Reminder({
    required this.id,
    required this.minuteOfDay,
    required Iterable<int> weekdays,
    this.enabled = true,
  }) : weekdays = (weekdays.toSet().toList()..sort()) {
    if (minuteOfDay < 0 || minuteOfDay > 1439) {
      throw ArgumentError.value(minuteOfDay, 'minuteOfDay');
    }
    if (this.weekdays.isEmpty || this.weekdays.any((d) => d < 1 || d > 7)) {
      throw ArgumentError.value(weekdays, 'weekdays');
    }
  }

  final String id;

  /// Local wall-clock time, 0–1439.
  final int minuteOfDay;

  /// Sorted, distinct ISO weekdays (1 = Monday … 7 = Sunday).
  final List<int> weekdays;
  final bool enabled;

  int get hour => minuteOfDay ~/ 60;
  int get minute => minuteOfDay % 60;

  Reminder copyWith({
    int? minuteOfDay,
    Iterable<int>? weekdays,
    bool? enabled,
  }) {
    return Reminder(
      id: id,
      minuteOfDay: minuteOfDay ?? this.minuteOfDay,
      weekdays: weekdays ?? this.weekdays,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'minuteOfDay': minuteOfDay,
    'weekdays': weekdays,
    'enabled': enabled,
  };

  static Reminder fromJson(Object? json) {
    if (json is! Map) throw const FormatException('reminder');
    final id = json['id'];
    final minute = json['minuteOfDay'];
    final weekdays = json['weekdays'];
    final enabled = json['enabled'];
    if (id is! String ||
        id.isEmpty ||
        minute is! int ||
        weekdays is! List ||
        enabled is! bool ||
        weekdays.any((d) => d is! int)) {
      throw const FormatException('reminder');
    }
    try {
      return Reminder(
        id: id,
        minuteOfDay: minute,
        weekdays: weekdays.cast<int>(),
        enabled: enabled,
      );
    } on ArgumentError {
      throw const FormatException('reminder');
    }
  }

  @override
  bool operator ==(Object other) =>
      other is Reminder &&
      other.id == id &&
      other.minuteOfDay == minuteOfDay &&
      other.enabled == enabled &&
      _sameList(other.weekdays, weekdays);

  @override
  int get hashCode =>
      Object.hash(id, minuteOfDay, enabled, Object.hashAll(weekdays));
}

/// Thrown when an edit would break a cap of RFC-0002 §7.
class ReminderLimitException implements Exception {
  const ReminderLimitException(this.kind, {this.weekday});

  final ReminderLimit kind;

  /// The ISO weekday that would exceed [maxOccurrencesPerDay].
  final int? weekday;

  @override
  String toString() => 'ReminderLimitException($kind, weekday: $weekday)';
}

enum ReminderLimit { tooManyReminders, tooManyOnOneDay }

/// The whole stored document, `azm.reminders.v1` (RFC-0002 §2).
class ReminderDocument {
  ReminderDocument({
    List<Reminder> reminders = const <Reminder>[],
    this.lastTrainedOn,
    this.offerShown = false,
    this.permissionAsked = false,
    this.completedWorkouts = 0,
    this.lastCompletedSessionId,
  }) : reminders = List<Reminder>.unmodifiable(reminders) {
    if (this.reminders.length > maxReminders) {
      throw const ReminderLimitException(ReminderLimit.tooManyReminders);
    }
    final day = overloadedWeekday(this.reminders);
    if (day != null) {
      throw ReminderLimitException(ReminderLimit.tooManyOnOneDay, weekday: day);
    }
  }

  static const int version = 1;

  final List<Reminder> reminders;

  /// The local date of the last confirmed **completed** workout (D-033: an
  /// abandoned one never counts). The planner drops that day's occurrences.
  final LocalDate? lastTrainedOn;

  /// The post-workout offer is a one-time event per install (SR6b shows it).
  final bool offerShown;

  /// Our explanation was shown and the OS asked. The OS state itself is
  /// always read from the OS, never inferred from this flag.
  final bool permissionAsked;

  /// Confirmed completed workouts counted on this device since SR6, for the
  /// SR6-D02 offer rule ([shouldOfferReminder]).
  final int completedWorkouts;

  /// The last session counted in [completedWorkouts], so a summary that is
  /// shown again (resume, restart) never counts twice.
  final String? lastCompletedSessionId;

  ReminderDocument copyWith({
    List<Reminder>? reminders,
    LocalDate? lastTrainedOn,
    bool? offerShown,
    bool? permissionAsked,
    int? completedWorkouts,
    String? lastCompletedSessionId,
  }) {
    return ReminderDocument(
      reminders: reminders ?? this.reminders,
      lastTrainedOn: lastTrainedOn ?? this.lastTrainedOn,
      offerShown: offerShown ?? this.offerShown,
      permissionAsked: permissionAsked ?? this.permissionAsked,
      completedWorkouts: completedWorkouts ?? this.completedWorkouts,
      lastCompletedSessionId:
          lastCompletedSessionId ?? this.lastCompletedSessionId,
    );
  }

  /// Adds or replaces [reminder] by id. Throws [ReminderLimitException].
  ReminderDocument upsert(Reminder reminder) {
    final index = reminders.indexWhere((r) => r.id == reminder.id);
    final next = List<Reminder>.of(reminders);
    if (index < 0) {
      next.add(reminder);
    } else {
      next[index] = reminder;
    }
    return copyWith(reminders: next);
  }

  ReminderDocument remove(String id) =>
      copyWith(reminders: reminders.where((r) => r.id != id).toList());

  /// A fresh id, unique within this document.
  String nextReminderId() {
    var n = 1;
    final taken = reminders.map((r) => r.id).toSet();
    while (taken.contains('r$n')) {
      n++;
    }
    return 'r$n';
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'version': version,
    'reminders': reminders.map((r) => r.toJson()).toList(),
    if (lastTrainedOn != null) 'lastTrainedOn': lastTrainedOn.toString(),
    'offerShown': offerShown,
    'permissionAsked': permissionAsked,
    'completedWorkouts': completedWorkouts,
    if (lastCompletedSessionId != null)
      'lastCompletedSessionId': lastCompletedSessionId,
  };

  /// Throws [FormatException] for anything but a well-formed version-1
  /// document, including one that breaks a cap.
  static ReminderDocument fromJson(Object? json) {
    if (json is! Map || json['version'] != version) {
      throw const FormatException('reminders document');
    }
    final list = json['reminders'];
    if (list is! List) throw const FormatException('reminders');
    final reminders = list.map(Reminder.fromJson).toList();
    if (reminders.map((r) => r.id).toSet().length != reminders.length) {
      throw const FormatException('duplicate reminder id');
    }
    final trained = json['lastTrainedOn'];
    final completed = json['completedWorkouts'] ?? 0;
    final sessionId = json['lastCompletedSessionId'];
    if (completed is! int || completed < 0) {
      throw const FormatException('completedWorkouts');
    }
    if (sessionId != null && sessionId is! String) {
      throw const FormatException('lastCompletedSessionId');
    }
    try {
      return ReminderDocument(
        reminders: reminders,
        lastTrainedOn: trained == null
            ? null
            : (LocalDate.tryParse(trained) ??
                  (throw const FormatException('lastTrainedOn'))),
        offerShown: json['offerShown'] == true,
        permissionAsked: json['permissionAsked'] == true,
        completedWorkouts: completed,
        lastCompletedSessionId: sessionId as String?,
      );
    } on ReminderLimitException {
      throw const FormatException('reminders over a cap');
    }
  }
}

/// The ISO weekday on which the **enabled** reminders exceed
/// [maxOccurrencesPerDay], or null.
int? overloadedWeekday(Iterable<Reminder> reminders) {
  final counts = <int, int>{};
  for (final reminder in reminders.where((r) => r.enabled)) {
    for (final day in reminder.weekdays) {
      final count = (counts[day] ?? 0) + 1;
      if (count > maxOccurrencesPerDay) return day;
      counts[day] = count;
    }
  }
  return null;
}

/// SR6-D02 (coordinator addition 2, D-033, D-034): the reminder offer and
/// SR5's store-review prompt never share a summary. SR5 asks for a review on
/// the first confirmed completed workout, so the reminder offer waits for the
/// second one (counted after the current completion was recorded), and is
/// shown at most once per install.
bool shouldOfferReminder(ReminderDocument document) =>
    !document.offerShown && document.completedWorkouts >= 2;

/// RFC-0002 §8 default weekdays: [daysPerWeek] days spread as evenly as
/// possible over the week, starting from the locale's [firstWeekday] (ISO).
/// A value outside 1–7 falls back to 3.
List<int> defaultWeekdays(int? daysPerWeek, int firstWeekday) {
  final count = daysPerWeek == null || daysPerWeek < 1 || daysPerWeek > 7
      ? 3
      : daysPerWeek;
  final days = <int>{
    for (var i = 0; i < count; i++)
      ((firstWeekday - 1 + (i * 7) ~/ count) % 7) + 1,
  };
  return days.toList()..sort();
}

bool _sameList(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
