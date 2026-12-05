import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'voice_selection.dart';
import 'workout_music_controller.dart';
import 'workout_preferences.dart';

/// The player's voice coach (RP3, reference F5 "Device TTS Engine"): speaks
/// the exercise names, the counts and what comes next through the phone's
/// own text-to-speech engine. Nothing is downloaded and nothing leaves the
/// device. Like the cue tones, a voice line must never break or delay the
/// workout, so implementations swallow their own failures.
abstract interface class VoiceCoach {
  /// Speaks [text] in [languageTag] (a BCP 47 tag such as `ar-SA`),
  /// interrupting whatever the coach was still saying.
  void speak(String text, {required String languageTag});

  /// Stops speaking (pause, quit, leaving the player).
  void stop();
}

/// [VoiceCoach] on `flutter_tts`, the one TTS dependency RP3 adds. The
/// engine is created on first use. On iOS the ambient category mixes with the user's own music and
/// honours the ringer switch, as the cue tones do.
///
/// PF6: [selection] is the engine and regional voice chosen in Voice
/// Options; the engine is switched before the next line when it changes.
///
/// PF3 (`p120`, REA4 C15): [volume] is the voice slider (0..1), set on the
/// engine before every line, under the phone's media volume.
class DeviceVoiceCoach implements VoiceCoach {
  DeviceVoiceCoach({
    VoiceSelection Function()? selection,
    double Function()? volume,
  }) : _selection = selection ?? (() => const VoiceSelection()),
       _volume = volume ?? (() => 1.0);

  final VoiceSelection Function() _selection;
  final double Function() _volume;
  FlutterTts? _tts;
  Future<void>? _ready;
  String? _engineName;
  double? _engineVolume;

  Future<FlutterTts> _engine() async {
    final tts = _tts ??= FlutterTts();
    await (_ready ??= () async {
      await tts.awaitSpeakCompletion(false);
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.ambient,
          <IosTextToSpeechAudioCategoryOptions>[
            IosTextToSpeechAudioCategoryOptions.mixWithOthers,
          ],
        );
      }
    }());
    return tts;
  }

  @override
  void speak(String text, {required String languageTag}) {
    unawaited(_speak(text, languageTag));
  }

  Future<void> _speak(String text, String languageTag) async {
    try {
      final tts = await _engine();
      final selection = _selection();
      final engine = selection.engine;
      if (engine != null &&
          engine != _engineName &&
          defaultTargetPlatform == TargetPlatform.android) {
        await tts.setEngine(engine);
        _engineName = engine;
      }
      // PF6: set before every line, because Voice Options' language list
      // re-binds the engine, which drops the language it had.
      await tts.setLanguage(selection.resolve(languageTag));
      final volume = _volume().clamp(0.0, 1.0);
      if (volume != _engineVolume) {
        await tts.setVolume(volume);
        _engineVolume = volume;
      }
      await tts.stop();
      await tts.speak(text);
    } on Object catch (error) {
      debugPrint('voice coach failed: $error');
    }
  }

  @override
  void stop() {
    final tts = _tts;
    if (tts == null) return;
    unawaited(
      tts.stop().then<void>(
        (_) {},
        onError: (Object error) => debugPrint('voice coach stop: $error'),
      ),
    );
  }
}

/// The voice coach the player speaks through. Overridden in tests. MUS1:
/// the in-workout music ducks under every line. PF3: at the voice slider's
/// volume.
final voiceCoachProvider = Provider<VoiceCoach>((ref) {
  final coach = DeviceVoiceCoach(
    selection: () => ref.read(voiceSelectionControllerProvider),
    volume: () => ref.read(workoutSettingsControllerProvider).voiceVolume,
  );
  ref.onDispose(coach.stop);
  return DuckingVoiceCoach(
    coach,
    (hold) => ref.read(workoutMusicControllerProvider.notifier).duck(hold),
  );
});

/// Test double: records instead of touching the plugin.
class RecordingVoiceCoach implements VoiceCoach {
  final List<String> spoken = <String>[];
  final List<String> languages = <String>[];
  int stops = 0;

  @override
  void speak(String text, {required String languageTag}) {
    spoken.add(text);
    languages.add(languageTag);
  }

  @override
  void stop() => stops++;
}
