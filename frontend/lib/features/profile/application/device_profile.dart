import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/application/session_controller.dart';

/// The reference onboarding's gender question (d002) and the Settings
/// profile (F23).
enum AzmGender { male, female }

/// The reference's focus areas on the body figure (d005), in its order.
/// `fullBody` excludes the others: choosing it clears them and choosing one
/// of them clears it (F1, [INFERRED] from d004/d005).
enum AzmFocusArea { fullBody, arm, chest, abs, leg }

/// The reference's activity question (d009), in its order.
enum AzmActivityLevel { sedentary, lightlyActive, moderatelyActive, veryActive }

/// The answers and settings the reference keeps that AZM's server does not
/// store (RP5): gender, birth year, focus areas and activity level stay
/// **on this device**, keyed by the signed-in user (RFC-0007 P-14..P-16).
///
/// BEP1c (RFC-0007 §C.1, §C.2): the first day of the week, weight and height
/// have server fields now. [firstDayOfWeek] here is only a choice not yet
/// copied to `profiles.week_starts_on`; weight and height stay here only for
/// a guest (ADR-0008 §2) and are copied up and removed once a permanent
/// account's health notice is in force (Q-6).
///
/// Units are canonical (AGENTS.md): kilograms and centimetres. Weight and
/// height are written only after the health notice is accepted (the
/// onboarding consents step comes first, SB3c), and every `azm.*` key is
/// removed by the account-deletion wipe (ADR-0010 §4).
class DeviceProfile {
  const DeviceProfile({
    this.gender,
    this.birthYear,
    this.focusAreas = const <AzmFocusArea>{},
    this.activityLevel,
    this.firstDayOfWeek,
    this.weightKg,
    this.heightCm,
  });

  factory DeviceProfile.fromJson(Map<String, Object?> json) {
    T? byName<T extends Enum>(List<T> values, Object? name) {
      for (final value in values) {
        if (value.name == name) return value;
      }
      return null;
    }

    final focus = json['focus_areas'];
    return DeviceProfile(
      gender: byName(AzmGender.values, json['gender']),
      birthYear: _int(json['birth_year']),
      focusAreas: focus is List
          ? focus
                .map((name) => byName(AzmFocusArea.values, name))
                .whereType<AzmFocusArea>()
                .toSet()
          : const <AzmFocusArea>{},
      activityLevel: byName(AzmActivityLevel.values, json['activity_level']),
      firstDayOfWeek: _int(json['first_day_of_week']),
      weightKg: _double(json['weight_kg']),
      heightCm: _double(json['height_cm']),
    );
  }

  final AzmGender? gender;

  /// A birth year that keeps the user 18 or older (D-041): see
  /// [birthYearRange].
  final int? birthYear;
  final Set<AzmFocusArea> focusAreas;
  final AzmActivityLevel? activityLevel;

  /// `DateTime.monday` (1) … `DateTime.sunday` (7).
  final int? firstDayOfWeek;
  final double? weightKg;
  final double? heightCm;

  /// The birth years Settings offers: 18 to 100 years before [now]'s year,
  /// so the year never contradicts the 18+ attestation (D-041).
  static (int, int) birthYearRange(DateTime now) =>
      (now.year - 100, now.year - 18);

  DeviceProfile copyWith({
    AzmGender? gender,
    int? birthYear,
    Set<AzmFocusArea>? focusAreas,
    AzmActivityLevel? activityLevel,
    int? firstDayOfWeek,
    double? weightKg,
    double? heightCm,
    bool clearBody = false,
  }) => DeviceProfile(
    gender: gender ?? this.gender,
    birthYear: birthYear ?? this.birthYear,
    focusAreas: focusAreas ?? this.focusAreas,
    activityLevel: activityLevel ?? this.activityLevel,
    firstDayOfWeek: firstDayOfWeek ?? this.firstDayOfWeek,
    weightKg: clearBody ? null : (weightKg ?? this.weightKg),
    heightCm: clearBody ? null : (heightCm ?? this.heightCm),
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'gender': gender?.name,
    'birth_year': birthYear,
    'focus_areas': <String>[for (final area in focusAreas) area.name],
    'activity_level': activityLevel?.name,
    'first_day_of_week': firstDayOfWeek,
    'weight_kg': weightKg,
    'height_cm': heightCm,
  };

  static int? _int(Object? value) => value is num ? value.toInt() : null;

  static double? _double(Object? value) =>
      value is num ? value.toDouble() : null;
}

/// Where [DeviceProfile] is persisted, one entry per user. Overridden in
/// tests.
abstract class DeviceProfileStore {
  Future<DeviceProfile?> read(String userId);
  Future<void> write(String userId, DeviceProfile profile);
}

class SharedPreferencesDeviceProfileStore implements DeviceProfileStore {
  const SharedPreferencesDeviceProfileStore();

  /// `azm.` keeps the key inside the account-deletion sweep.
  static const String keyPrefix = 'azm.device_profile.v1.';

  @override
  Future<DeviceProfile?> read(String userId) async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString('$keyPrefix$userId');
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    return decoded is Map<String, Object?>
        ? DeviceProfile.fromJson(decoded)
        : null;
  }

  @override
  Future<void> write(String userId, DeviceProfile profile) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      '$keyPrefix$userId',
      jsonEncode(profile.toJson()),
    );
  }
}

/// The test double: same contract, no plugin.
class InMemoryDeviceProfileStore implements DeviceProfileStore {
  final Map<String, DeviceProfile> entries = <String, DeviceProfile>{};

  @override
  Future<DeviceProfile?> read(String userId) async => entries[userId];

  @override
  Future<void> write(String userId, DeviceProfile profile) async =>
      entries[userId] = profile;
}

final deviceProfileStoreProvider = Provider<DeviceProfileStore>(
  (ref) => const SharedPreferencesDeviceProfileStore(),
);

/// The signed-in user's [DeviceProfile]. Empty while signed out, and read
/// from the store on first use for each user; a change made before that
/// read lands wins over it.
class DeviceProfileController extends Notifier<DeviceProfile> {
  String? _userId;
  bool _changed = false;

  @override
  DeviceProfile build() {
    final userId = ref.watch(
      sessionControllerProvider.select((session) => session.profile?.userId),
    );
    // A profile refresh passes through "no profile" (restoring); keep the
    // last user's answers instead of flashing them away.
    if (userId == null) {
      return _userId == null ? const DeviceProfile() : stateOrEmpty;
    }
    if (userId != _userId) {
      _userId = userId;
      _changed = false;
      unawaited(_restore(userId));
      return const DeviceProfile();
    }
    return stateOrEmpty;
  }

  DeviceProfile get stateOrEmpty {
    try {
      return state;
    } on Object {
      return const DeviceProfile();
    }
  }

  DeviceProfileStore get _store => ref.read(deviceProfileStoreProvider);

  Future<void> _restore(String userId) async {
    try {
      final stored = await _store.read(userId);
      if (stored != null && !_changed && _userId == userId) state = stored;
    } on Object {
      // Keep the empty profile; a missing store is not a failure.
    }
  }

  /// Removes weight and height, in memory and in the stored entry (the
  /// stored entry is re-read so answers not restored yet are kept): after
  /// the Q-6 copy and on a health-notice withdrawal (RFC-0005 §E.4).
  Future<void> clearBodyFields() async {
    state = state.copyWith(clearBody: true);
    await _rewriteStored((stored) => stored.copyWith(clearBody: true));
  }

  /// Drops [firstDayOfWeek] once `profiles.week_starts_on` holds it
  /// (RFC-0007 §C.2), in memory and in the stored entry.
  Future<void> clearFirstDayOfWeek() async {
    state = _withoutFirstDay(state);
    await _rewriteStored(_withoutFirstDay);
  }

  static DeviceProfile _withoutFirstDay(DeviceProfile profile) => DeviceProfile(
    gender: profile.gender,
    birthYear: profile.birthYear,
    focusAreas: profile.focusAreas,
    activityLevel: profile.activityLevel,
    weightKg: profile.weightKg,
    heightCm: profile.heightCm,
  );

  Future<void> _rewriteStored(
    DeviceProfile Function(DeviceProfile) change,
  ) async {
    final userId = _userId;
    if (userId == null) return;
    try {
      final stored = await _store.read(userId);
      if (stored != null) await _store.write(userId, change(stored));
    } on Object {
      // The change still applies to this run.
    }
  }

  /// Applies [change] and persists the result for the signed-in user.
  Future<void> update(DeviceProfile Function(DeviceProfile) change) async {
    _changed = true;
    state = change(state);
    final userId = _userId;
    if (userId == null) return;
    try {
      await _store.write(userId, state);
    } on Object {
      // The answer still applies to this run.
    }
  }
}

final deviceProfileControllerProvider =
    NotifierProvider<DeviceProfileController, DeviceProfile>(
      DeviceProfileController.new,
    );
