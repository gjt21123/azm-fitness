import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// PF6 (p126, p127): the voice the coach speaks with, chosen in Voice
/// Options. Both parts are device preferences, never synced.
///
/// - [engine]: the Android TTS engine's package; `null` is the phone's
///   default engine.
/// - [languageTag]: a BCP 47 tag such as `ar-EG`; `null` follows the app's
///   language (`voiceLanguageTag`). AZM speaks its own lines in the app's
///   language, so a stored tag only applies to lines of the same language
///   ([resolve]): it picks the regional voice, never a foreign one.
@immutable
class VoiceSelection {
  const VoiceSelection({this.engine, this.languageTag});

  final String? engine;
  final String? languageTag;

  /// The tag to speak [requested] with: the chosen voice when it is of the
  /// same language, otherwise [requested].
  String resolve(String requested) {
    final chosen = languageTag;
    if (chosen == null) return requested;
    return _primary(chosen) == _primary(requested) ? chosen : requested;
  }

  static String _primary(String tag) => tag.split(RegExp('[-_]')).first;

  VoiceSelection withLanguage(String? languageTag) =>
      VoiceSelection(engine: engine, languageTag: languageTag);

  @override
  bool operator ==(Object other) =>
      other is VoiceSelection &&
      other.engine == engine &&
      other.languageTag == languageTag;

  @override
  int get hashCode => Object.hash(engine, languageTag);
}

/// Where [VoiceSelection] lives between launches.
abstract interface class VoiceSelectionStore {
  Future<VoiceSelection?> read();

  Future<void> write(VoiceSelection selection);
}

/// The device store, one versioned key (swept with the other `azm.` keys
/// when the account is deleted).
class SharedPreferencesVoiceSelectionStore implements VoiceSelectionStore {
  const SharedPreferencesVoiceSelectionStore();

  static const String key = 'azm.voice_selection.v1';

  @override
  Future<VoiceSelection?> read() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(key);
    if (raw == null) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, Object?>) return null;
    return VoiceSelection(
      engine: decoded['engine'] as String?,
      languageTag: decoded['language'] as String?,
    );
  }

  @override
  Future<void> write(VoiceSelection selection) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      key,
      jsonEncode(<String, Object?>{
        'engine': selection.engine,
        'language': selection.languageTag,
      }),
    );
  }
}

/// The test double: same contract, no plugin.
class InMemoryVoiceSelectionStore implements VoiceSelectionStore {
  InMemoryVoiceSelectionStore([this.value]);

  VoiceSelection? value;

  @override
  Future<VoiceSelection?> read() async => value;

  @override
  Future<void> write(VoiceSelection selection) async => value = selection;
}

/// Where [VoiceSelectionStore] comes from. Overridden in tests.
final voiceSelectionStoreProvider = Provider<VoiceSelectionStore>(
  (ref) => const SharedPreferencesVoiceSelectionStore(),
);

/// The current [VoiceSelection]: the default until the store is read, then
/// the stored choice; every change is written back. A store that cannot be
/// read or written keeps the in-memory choice (the voice must never break a
/// workout).
class VoiceSelectionController extends Notifier<VoiceSelection> {
  bool _changed = false;

  @override
  VoiceSelection build() {
    unawaited(_restore());
    return const VoiceSelection();
  }

  VoiceSelectionStore get _store => ref.read(voiceSelectionStoreProvider);

  Future<void> _restore() async {
    try {
      final stored = await _store.read();
      if (stored != null && !_changed) state = stored;
    } on Object catch (error) {
      debugPrint('voice selection read failed: $error');
    }
  }

  /// Voices belong to an engine, so a new engine starts on the default
  /// voice of the app's language.
  Future<void> setEngine(String? engine) =>
      _save(VoiceSelection(engine: engine));

  Future<void> setLanguage(String? languageTag) =>
      _save(state.withLanguage(languageTag));

  Future<void> _save(VoiceSelection next) async {
    _changed = true;
    state = next;
    try {
      await _store.write(next);
    } on Object catch (error) {
      debugPrint('voice selection write failed: $error');
    }
  }
}

final voiceSelectionControllerProvider =
    NotifierProvider<VoiceSelectionController, VoiceSelection>(
      VoiceSelectionController.new,
    );
