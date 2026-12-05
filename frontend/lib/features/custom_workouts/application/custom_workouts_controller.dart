import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/models/custom_workout.dart';
import '../data/custom_workouts_store.dart';

/// RFC-0008 rollback (§F): the client hides the Home entry behind this flag
/// in the release that unlists the library.
const bool customWorkoutsEnabled = true;

/// Where the device copy lives. Overridden in tests.
final customWorkoutsStoreProvider = Provider<CustomWorkoutsStore>(
  (ref) => const SharedPreferencesCustomWorkoutsStore(),
);

/// The caller's definitions as the list shows them. [offline] means the read
/// failed for lack of a network and [workouts] is the device copy: creation,
/// edit and delete are disabled; starting stays possible (RFC-0008 §D.2).
class CustomWorkoutsView {
  const CustomWorkoutsView({required this.workouts, this.offline = false});

  final List<CustomWorkout> workouts;
  final bool offline;

  bool get atLimit => workouts.length >= CustomWorkoutLimits.maxWorkouts;

  CustomWorkout? byId(String id) {
    for (final workout in workouts) {
      if (workout.id == id) return workout;
    }
    return null;
  }
}

/// The list (§D.2): newest first, from the server, kept on the device so it
/// shows offline. Writes go through [applySaved] and [delete] so the list
/// and the device copy follow the server's answer.
class CustomWorkoutsController extends AsyncNotifier<CustomWorkoutsView> {
  CustomWorkoutsStore get _store => ref.read(customWorkoutsStoreProvider);

  @override
  Future<CustomWorkoutsView> build() async {
    try {
      final workouts = await ref.read(backendProvider).fetchCustomWorkouts();
      await _remember(workouts);
      return CustomWorkoutsView(workouts: workouts);
    } on AzmFailure catch (failure) {
      if (failure.kind != AzmErrorKind.network) rethrow;
      List<CustomWorkout>? cached;
      try {
        cached = await _store.readWorkouts();
      } on Object {
        cached = null;
      }
      if (cached == null) rethrow;
      return CustomWorkoutsView(workouts: cached, offline: true);
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading<CustomWorkoutsView>();
    ref.invalidateSelf();
    await future;
  }

  /// A save's answer replaces (or adds) its definition at the top.
  Future<void> applySaved(CustomWorkout saved) async {
    final current = state.valueOrNull?.workouts ?? const <CustomWorkout>[];
    final next = <CustomWorkout>[
      saved,
      for (final workout in current)
        if (workout.id != saved.id) workout,
    ];
    state = AsyncData<CustomWorkoutsView>(CustomWorkoutsView(workouts: next));
    await _remember(next);
  }

  /// Deletes on the server first (online only); throws its [AzmFailure].
  Future<void> delete(String id) async {
    await ref.read(backendProvider).deleteCustomWorkout(id);
    final next = <CustomWorkout>[
      for (final workout
          in state.valueOrNull?.workouts ?? const <CustomWorkout>[])
        if (workout.id != id) workout,
    ];
    state = AsyncData<CustomWorkoutsView>(CustomWorkoutsView(workouts: next));
    await _remember(next);
  }

  /// CW1b-2: drops [id] from the list and the device copy without a
  /// request, after the server answered that it no longer exists
  /// (`CUSTOM_WORKOUT_NOT_FOUND`), so a "Save as new" under the same name is
  /// not refused as a duplicate of a definition that is gone.
  Future<void> forget(String id) async {
    final current = state.valueOrNull;
    if (current == null || current.byId(id) == null) return;
    final next = <CustomWorkout>[
      for (final workout in current.workouts)
        if (workout.id != id) workout,
    ];
    state = AsyncData<CustomWorkoutsView>(
      CustomWorkoutsView(workouts: next, offline: current.offline),
    );
    await _remember(next);
  }

  /// Whether the one-time safety sheet (§B.5) was already acknowledged.
  Future<bool> safetyAcknowledged() async {
    try {
      return await _store.readSafetyAcknowledged();
    } on Object {
      return false;
    }
  }

  Future<void> acknowledgeSafety() async {
    try {
      await _store.writeSafetyAcknowledged();
    } on Object {
      // Unwritable storage: the sheet shows again next time.
    }
  }

  Future<void> _remember(List<CustomWorkout> workouts) async {
    try {
      await _store.writeWorkouts(workouts);
    } on Object {
      // Kept in memory for this run.
    }
  }
}

final customWorkoutsControllerProvider =
    AsyncNotifierProvider<CustomWorkoutsController, CustomWorkoutsView>(
      CustomWorkoutsController.new,
    );

/// The library in one locale. [offline] means the device copy is shown: it
/// still names the exercises of a definition, but nothing can be added.
class CustomLibraryView {
  const CustomLibraryView({required this.entries, this.offline = false});

  final List<CustomLibraryEntry> entries;
  final bool offline;

  CustomLibraryEntry? byExerciseId(String exerciseId) {
    for (final entry in entries) {
      if (entry.exerciseId == exerciseId) return entry;
    }
    return null;
  }
}

/// `fetchCustomLibrary` for a locale, kept on the device for offline names
/// (and, in CW1b-2, offline starts).
final customLibraryProvider = FutureProvider.family<CustomLibraryView, String>((
  ref,
  locale,
) async {
  final store = ref.read(customWorkoutsStoreProvider);
  try {
    final entries = await ref
        .read(backendProvider)
        .fetchCustomLibrary(locale: locale);
    try {
      await store.writeLibrary(locale, entries);
    } on Object {
      // Kept in memory.
    }
    return CustomLibraryView(entries: entries);
  } on AzmFailure catch (failure) {
    if (failure.kind != AzmErrorKind.network) rethrow;
    List<CustomLibraryEntry>? cached;
    try {
      cached = await store.readLibrary(locale);
    } on Object {
      cached = null;
    }
    if (cached == null) rethrow;
    return CustomLibraryView(entries: cached, offline: true);
  }
});
