import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../app/state/app_providers.dart';
import '../domain/workout_settings.dart';
import 'workout_music_controller.dart';
import 'workout_preferences.dart';

/// The moments the player signals without the user looking at the screen
/// (D-027, DEF-09). One cue per transition; the controller decides which.
///
/// | Cue | When | Tone | Haptic |
/// |---|---|---|---|
/// | [setStart] | a work step begins (start, skip rest, previous, a set with no rest after it) | `set_start.wav` | heavy |
/// | [countdown] | each of the last three seconds of a timed step | `tick.wav` | selection click |
/// | [go] | a rest counts down to zero and the next set begins (the "rest end" cue) | `go.wav` | heavy |
/// | [restStart] | a rest begins after a set | `rest_start.wav` | medium |
/// | [complete] | the workout is complete | `complete.wav` | vibrate |
enum WorkoutCue {
  setStart('set_start.wav'),
  countdown('tick.wav'),
  go('go.wav'),
  restStart('rest_start.wav'),
  complete('complete.wav');

  const WorkoutCue(this.asset);

  /// The bundled tone, under `assets/audio/`.
  final String asset;
}

/// Plays one [WorkoutCue]. A cue must never break or delay the workout, so
/// implementations swallow their own failures.
abstract interface class WorkoutCuePlayer {
  void play(WorkoutCue cue);

  /// Loads the tones ahead of the first cue, so the first "go" is not late.
  void prepare();
}

/// Haptics through [HapticFeedback] (no dependency) and the bundled tones
/// through `audioplayers`, the one audio dependency D-027 allows.
///
/// PF3: [_toneVolume] says how loud each tone plays (0..1), or null for no
/// tone ([workoutToneVolume]: the Sounds switch, the master mute, the
/// effects slider and the tick rule of REA4 C14); haptics
/// follow the phone's own touch-feedback setting, which [HapticFeedback]
/// already respects. The audio context keeps the tones on the media stream
/// on Android (the media volume rules them) and in the ambient category on
/// iOS (the ringer switch silences them), and both mix with the user's own
/// music instead of stopping it.
class DeviceWorkoutCuePlayer implements WorkoutCuePlayer {
  DeviceWorkoutCuePlayer(
    this._toneVolume, {
    @visibleForTesting Future<void> Function(WorkoutCue cue)? haptic,
    @visibleForTesting
    Future<void> Function(WorkoutCue cue, double volume)? tone,
  }) : _hapticOverride = haptic,
       _toneOverride = tone;

  final double? Function(WorkoutCue cue) _toneVolume;
  final Future<void> Function(WorkoutCue cue)? _hapticOverride;
  final Future<void> Function(WorkoutCue cue, double volume)? _toneOverride;
  final Map<WorkoutCue, Future<AudioPlayer>> _players =
      <WorkoutCue, Future<AudioPlayer>>{};
  Future<void>? _globalContext;

  /// The ambient category already mixes with other audio and honours the
  /// ringer switch; `audioplayers` refuses an explicit `mixWithOthers` on it.
  @visibleForTesting
  static final AudioContext audioContext = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.sonification,
      usageType: AndroidUsageType.media,
      audioFocus: AndroidAudioFocus.gainTransientMayDuck,
    ),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  @override
  void play(WorkoutCue cue) {
    unawaited((_hapticOverride ?? _haptic)(cue));
    final volume = _toneVolume(cue);
    if (volume != null) unawaited((_toneOverride ?? _tone)(cue, volume));
  }

  Future<void> _haptic(WorkoutCue cue) async {
    try {
      switch (cue) {
        case WorkoutCue.setStart:
        case WorkoutCue.go:
          await HapticFeedback.heavyImpact();
        case WorkoutCue.countdown:
          await HapticFeedback.selectionClick();
        case WorkoutCue.restStart:
          await HapticFeedback.mediumImpact();
        case WorkoutCue.complete:
          await HapticFeedback.vibrate();
      }
    } on Object catch (error) {
      debugPrint('workout cue haptic failed: $error');
    }
  }

  @override
  void prepare() {
    if (_toneOverride != null) return;
    for (final cue in WorkoutCue.values) {
      unawaited(_playerFor(cue).then<void>((_) {}, onError: _report));
    }
  }

  /// One loaded player per tone, created once with its source already
  /// prepared: on the first device run a lazily created player sounded the
  /// first "go" ~3.6 s after its haptic. No position updater: the default
  /// one schedules a frame callback for as long as a player "plays", and the
  /// tones never read a position (with SoundPool's low-latency mode, which
  /// reports no completion, it kept the UI drawing forever on the device).
  /// The context is per player as well as global: on Android it is a
  /// per-player attribute, and the global call alone left the default
  /// music/full-focus one.
  Future<AudioPlayer> _playerFor(WorkoutCue cue) {
    return _players.putIfAbsent(cue, () async {
      await (_globalContext ??= AudioPlayer.global.setAudioContext(
        audioContext,
      ));
      final player = AudioPlayer(playerId: 'azm-cue-${cue.name}')
        ..positionUpdater = null;
      await player.setAudioContext(audioContext);
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setSource(AssetSource('audio/${cue.asset}'));
      return player;
    });
  }

  Future<void> _tone(WorkoutCue cue, double volume) async {
    try {
      final player = await _playerFor(cue);
      await player.stop();
      await player.setVolume(volume);
      await player.resume();
    } on Object catch (error) {
      _report(error);
    }
  }

  static void _report(Object error) {
    debugPrint('workout cue tone failed: $error');
  }

  void dispose() {
    for (final player in _players.values) {
      unawaited(player.then((p) => p.dispose(), onError: _report));
    }
    _players.clear();
  }
}

/// Keeps the screen on while a workout runs in the player (SF3 addendum A1).
abstract interface class ScreenWake {
  void keepOn(bool on);
}

class DeviceScreenWake implements ScreenWake {
  const DeviceScreenWake();

  @override
  void keepOn(bool on) {
    unawaited(
      WakelockPlus.toggle(enable: on).catchError((Object error) {
        debugPrint('wakelock toggle failed: $error');
      }),
    );
  }
}

/// How loud [cue] plays, or null for no tone (PF3, REA4 C14/C15):
/// - nothing while the Sounds switch ([soundsOn]) is off or [settings]
///   mutes everything;
/// - the countdown ticks only while the voice guide is silent, unless
///   [WorkoutSettings.ticksWithVoice] keeps them under the voice too;
/// - otherwise the effects slider; a slider at 0 plays no tone.
double? workoutToneVolume(
  WorkoutCue cue, {
  required bool soundsOn,
  required WorkoutSettings settings,
}) {
  if (!soundsOn || settings.muteAll) return null;
  if (cue == WorkoutCue.countdown &&
      settings.voiceOn &&
      !settings.ticksWithVoice) {
    return null;
  }
  final volume = settings.effectsVolume;
  return volume <= 0 ? null : volume;
}

/// The cue player the controller signals. Overridden in tests. MUS1: the
/// in-workout music ducks under every audible tone.
final workoutCuePlayerProvider = Provider<WorkoutCuePlayer>((ref) {
  double? volumeOf(WorkoutCue cue) => workoutToneVolume(
    cue,
    soundsOn: ref.read(soundEnabledControllerProvider),
    settings: ref.read(workoutSettingsControllerProvider),
  );
  bool audible(WorkoutCue cue) => volumeOf(cue) != null;
  final player = DeviceWorkoutCuePlayer(volumeOf);
  ref.onDispose(player.dispose);
  return DuckingWorkoutCuePlayer(
    player,
    (hold) => ref.read(workoutMusicControllerProvider.notifier).duck(hold),
    audible,
  );
});

/// The screen wake lock the player holds. Overridden in tests.
final screenWakeProvider = Provider<ScreenWake>(
  (ref) => const DeviceScreenWake(),
);

/// Test doubles: record instead of touching a plugin.
class RecordingWorkoutCuePlayer implements WorkoutCuePlayer {
  final List<WorkoutCue> played = <WorkoutCue>[];

  int prepared = 0;

  @override
  void play(WorkoutCue cue) => played.add(cue);

  @override
  void prepare() => prepared++;
}

class RecordingScreenWake implements ScreenWake {
  final List<bool> calls = <bool>[];

  bool get isOn => calls.isNotEmpty && calls.last;

  @override
  void keepOn(bool on) => calls.add(on);
}
