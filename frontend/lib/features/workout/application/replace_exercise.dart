import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/config/app_config.dart';
import '../../../core/models/catalog.dart';
import '../../auth/domain/auth_event.dart';
import '../domain/exercise_replacement.dart';

/// RX1: the whole published exercise catalog in one locale, for the replace
/// sheet's recommendations, filter and search (1.8.0 `p027`/`p028`). The
/// catalog list read is paged ([AppConfig.maxCatalogPageSize] rows a page,
/// `data-access.v1.md` 1.0.3), so this reads every page; CNT1's catalog is
/// 30 exercises, one page. [maxReplaceCatalogPages] bounds a catalog that
/// grows (1 000 rows at most). The sheet filters on the device, so a filter
/// or a keystroke costs no round trip. Online only, like the catalog.
const int maxReplaceCatalogPages = 20;

final replaceCatalogProvider = FutureProvider.autoDispose
    .family<List<ExerciseReleaseSummary>, String>((ref, locale) async {
      final backend = ref.watch(backendProvider);
      final rows = <ExerciseReleaseSummary>[];
      for (var page = 0; page < maxReplaceCatalogPages; page++) {
        final result = await backend.fetchExerciseReleases(
          CatalogQuery(
            locale: locale,
            offset: rows.length,
            limit: AppConfig.maxCatalogPageSize,
          ),
        );
        rows.addAll(result.releases);
        if (result.releases.isEmpty || rows.length >= result.total) break;
      }
      return rows;
    });

/// RX2 (REA4 C39, 1.8.0 `bv1`): where "Your past choices" is kept. One JSON
/// object on this device: per planned `exercise_id`, the chosen
/// `exercise_id`s with their use count and last use. Never sent (RX2-D03,
/// like RX1's replacements, RFC-0007 P-09/P-10).
abstract interface class ReplaceHistoryStore {
  Future<ReplaceHistory> read();

  Future<void> write(ReplaceHistory history);

  /// Removes it (sign-out).
  Future<void> clear();
}

/// A corrupt document, or an entry this build cannot read, reads as no
/// past choice.
ReplaceHistory decodeReplaceHistory(String raw) {
  final result = <String, List<ReplaceChoice>>{};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) return result;
    for (final slot in decoded.entries) {
      final rows = slot.value;
      if (rows is! List<dynamic>) continue;
      final choices = <ReplaceChoice>[
        for (final row in rows)
          if (row
              case {
                'exercise_id': final String id,
                'count': final int count,
                'last_used': final String at,
              }
              when count > 0 && DateTime.tryParse(at) != null)
            ReplaceChoice(
              exerciseId: id,
              count: count,
              lastUsed: DateTime.parse(at),
            ),
      ];
      if (choices.isNotEmpty) result[slot.key] = choices;
    }
  } on FormatException {
    return result;
  }
  return result;
}

String encodeReplaceHistory(ReplaceHistory history) =>
    jsonEncode(<String, Object?>{
      for (final slot in history.entries)
        slot.key: <Object?>[
          for (final choice in slot.value)
            <String, Object?>{
              'exercise_id': choice.exerciseId,
              'count': choice.count,
              'last_used': choice.lastUsed.toUtc().toIso8601String(),
            },
        ],
    });

class SharedPreferencesReplaceHistoryStore implements ReplaceHistoryStore {
  const SharedPreferencesReplaceHistoryStore();

  static const String key = 'azm.replace_history.v1';

  @override
  Future<ReplaceHistory> read() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(key);
    return raw == null
        ? <String, List<ReplaceChoice>>{}
        : decodeReplaceHistory(raw);
  }

  @override
  Future<void> write(ReplaceHistory history) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(key, encodeReplaceHistory(history));
  }

  @override
  Future<void> clear() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(key);
  }
}

class InMemoryReplaceHistoryStore implements ReplaceHistoryStore {
  InMemoryReplaceHistoryStore([ReplaceHistory? initial])
    : value = <String, List<ReplaceChoice>>{...?initial};

  ReplaceHistory value;

  @override
  Future<ReplaceHistory> read() async => <String, List<ReplaceChoice>>{
    for (final entry in value.entries)
      entry.key: <ReplaceChoice>[...entry.value],
  };

  @override
  Future<void> write(ReplaceHistory history) async =>
      value = <String, List<ReplaceChoice>>{...history};

  @override
  Future<void> clear() async => value = <String, List<ReplaceChoice>>{};
}

/// Where the past choices are persisted. Overridden in tests.
final replaceHistoryStoreProvider = Provider<ReplaceHistoryStore>(
  (ref) => const SharedPreferencesReplaceHistoryStore(),
);

/// The past choices on this device. Dropped when the session ends
/// ([AuthEventKind.signedOut]) while the app runs; PF1-F01 asks the sign-out
/// path to clear it too.
class ReplaceHistoryController extends Notifier<ReplaceHistory> {
  bool _changed = false;

  /// The clock, for tests.
  DateTime Function() now = DateTime.now;

  @override
  ReplaceHistory build() {
    final events = ref.watch(backendProvider).authEvents.listen((event) {
      if (event.kind == AuthEventKind.signedOut) unawaited(clear());
    }, onError: (Object _) {});
    ref.onDispose(events.cancel);
    unawaited(_restore());
    return const <String, List<ReplaceChoice>>{};
  }

  ReplaceHistoryStore get _store => ref.read(replaceHistoryStoreProvider);

  Future<void> _restore() async {
    try {
      final stored = await _store.read();
      if (!_changed) state = stored;
    } on Object {
      // No past choice on this device.
    }
  }

  /// Counts [chosen] once more in [plannedExerciseId]'s slot.
  Future<void> record({
    required String plannedExerciseId,
    required String chosen,
  }) async {
    final next = recordReplaceChoice(
      state,
      plannedExerciseId: plannedExerciseId,
      chosen: chosen,
      at: now().toUtc(),
    );
    if (identical(next, state)) return;
    _changed = true;
    state = next;
    try {
      await _store.write(next);
    } on Object {
      // Kept for this run.
    }
  }

  Future<void> clear() async {
    _changed = true;
    state = const <String, List<ReplaceChoice>>{};
    try {
      await _store.clear();
    } on Object {
      // Unreachable storage: nothing more can be removed from here.
    }
  }
}

final replaceHistoryControllerProvider =
    NotifierProvider<ReplaceHistoryController, ReplaceHistory>(
      ReplaceHistoryController.new,
    );
