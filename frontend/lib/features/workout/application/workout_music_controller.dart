import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/music_file_importer.dart';
import '../data/music_library_store.dart';
import '../domain/workout_music.dart';
import 'voice_coach.dart';
import 'workout_feedback.dart';

// ---------------------------------------------------------------------------
// MUS1 (D-048, 1.8.0 `p033`/`p039`/`p095`): in-workout music from files the
// user imports. Local only: the playlist, the copies and the settings stay
// on the device; nothing is uploaded, synced or exported.
// ---------------------------------------------------------------------------

/// Plays one imported track at a time. Like the cue tones, music must never
/// break the workout, so the controller catches what an engine throws.
abstract interface class MusicEngine {
  Future<void> play(MusicTrack track, {required double volume});

  Future<void> pause();

  Future<void> resume();

  Future<void> stop();

  Future<void> setVolume(double volume);

  /// PF3: true asks for no audio focus, so another app's audio keeps
  /// playing alongside (`p033` "Play sound from other apps").
  Future<void> setMixWithOthers(bool mix);

  /// Fires when the playing track reaches its end.
  Stream<void> get trackEnded;

  Future<void> dispose();
}

/// [MusicEngine] on `audioplayers`, the app's one audio dependency (D-027).
///
/// The player is created on the first play, so a user with no playlist
/// never touches the plugin. On Android the music takes the media stream
/// with full audio focus (another app's music stops, as when a music app
/// starts); the cue tones ask for "may duck" focus, so the system lowers
/// the music under them as well as [WorkoutMusicController.duck] does. On
/// iOS it stays in the ambient category the cue tones and the voice coach
/// already share (the session category is app-wide), so the ringer switch
/// silences it.
class DeviceMusicEngine implements MusicEngine {
  DeviceMusicEngine();

  @visibleForTesting
  static final AudioContext audioContext = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.music,
      usageType: AndroidUsageType.media,
      audioFocus: AndroidAudioFocus.gain,
    ),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  /// PF3: "Play sound from other apps" on. Android asks for no focus, so
  /// another app's music is neither stopped nor lowered; iOS's ambient
  /// category already mixes.
  @visibleForTesting
  static final AudioContext mixingAudioContext = AudioContext(
    android: const AudioContextAndroid(
      contentType: AndroidContentType.music,
      usageType: AndroidUsageType.media,
      audioFocus: AndroidAudioFocus.none,
    ),
    iOS: AudioContextIOS(category: AVAudioSessionCategory.ambient),
  );

  bool _mix = false;
  AudioPlayer? _player;
  StreamSubscription<void>? _completions;
  final StreamController<void> _ended = StreamController<void>.broadcast();

  Future<AudioPlayer> _ready() async {
    final existing = _player;
    if (existing != null) return existing;
    final player = AudioPlayer(playerId: 'azm-workout-music');
    _player = player;
    await player.setAudioContext(_mix ? mixingAudioContext : audioContext);
    await player.setReleaseMode(ReleaseMode.stop);
    _completions = player.onPlayerComplete.listen((_) => _ended.add(null));
    return player;
  }

  @override
  Future<void> play(MusicTrack track, {required double volume}) async {
    final player = await _ready();
    await player.stop();
    await player.setVolume(volume);
    await player.play(DeviceFileSource(track.path));
  }

  @override
  Future<void> pause() async => _player?.pause();

  @override
  Future<void> resume() async => _player?.resume();

  @override
  Future<void> stop() async => _player?.stop();

  @override
  Future<void> setVolume(double volume) async => _player?.setVolume(volume);

  @override
  Future<void> setMixWithOthers(bool mix) async {
    if (mix == _mix) return;
    _mix = mix;
    await _player?.setAudioContext(mix ? mixingAudioContext : audioContext);
  }

  @override
  Stream<void> get trackEnded => _ended.stream;

  @override
  Future<void> dispose() async {
    await _completions?.cancel();
    final player = _player;
    _player = null;
    await player?.dispose();
    await _ended.close();
  }
}

/// Where the music plays. Overridden in tests.
final musicEngineProvider = Provider<MusicEngine>((ref) {
  final engine = DeviceMusicEngine();
  ref.onDispose(() => unawaited(engine.dispose().catchError(_report)));
  return engine;
});

/// Where the music settings and playlist are persisted. Overridden in tests.
final musicLibraryStoreProvider = Provider<MusicLibraryStore>(
  (ref) => const SharedPreferencesMusicLibraryStore(),
);

/// The system file picker for importing tracks. Overridden in tests.
final musicFileImporterProvider = Provider<MusicFileImporter>(
  (ref) => const DeviceMusicFileImporter(),
);

enum MusicPlayback { stopped, playing, paused }

enum MusicFailure {
  /// The picker or a copy failed; nothing was added.
  importFailed,

  /// A track could not be played (its copy is gone or unreadable).
  playbackFailed,
}

/// What the music sheet shows.
@immutable
class WorkoutMusicState {
  const WorkoutMusicState({
    this.library = const WorkoutMusicLibrary(),
    this.restored = false,
    this.playback = MusicPlayback.stopped,
    this.importing = false,
    this.failure,
    this.ducked = false,
  });

  final WorkoutMusicLibrary library;

  /// False until the stored playlist was read (the sheet's loading state).
  final bool restored;
  final MusicPlayback playback;
  final bool importing;
  final MusicFailure? failure;

  /// True while a cue tone or a voice line holds the music down.
  final bool ducked;

  bool get isPlaying => playback == MusicPlayback.playing;

  WorkoutMusicState copyWith({
    WorkoutMusicLibrary? library,
    bool? restored,
    MusicPlayback? playback,
    bool? importing,
    MusicFailure? failure,
    bool clearFailure = false,
    bool? ducked,
  }) {
    return WorkoutMusicState(
      library: library ?? this.library,
      restored: restored ?? this.restored,
      playback: playback ?? this.playback,
      importing: importing ?? this.importing,
      failure: clearFailure ? null : (failure ?? this.failure),
      ducked: ducked ?? this.ducked,
    );
  }
}

/// The in-workout music: the playlist, play/pause/next/previous, the volume,
/// ducking under AZM's cue tones and voice coach, and the player's start and
/// stop. Follows the device stores' pattern (`WorkoutSettingsController`):
/// defaults at once, the stored library read on first use, a change made
/// before that read wins, and a store that cannot be reached never fails
/// the player.
class WorkoutMusicController extends Notifier<WorkoutMusicState> {
  /// How far the music drops under a cue or a voice line (of its volume).
  static const double duckFactor = 0.25;

  bool _chosen = false;
  final math.Random _random = math.Random();

  /// The player opened before the stored playlist was read.
  bool _startWhenRestored = false;
  StreamSubscription<void>? _ended;
  Timer? _duckTimer;

  MusicEngine get _engine => ref.read(musicEngineProvider);
  MusicLibraryStore get _store => ref.read(musicLibraryStoreProvider);

  @override
  WorkoutMusicState build() {
    // Captured: a disposing container can no longer be read.
    final engine = _engine;
    _ended = engine.trackEnded.listen((_) => unawaited(_onTrackEnded()));
    ref.onDispose(() {
      _duckTimer?.cancel();
      unawaited(_ended?.cancel());
      if (state.playback != MusicPlayback.stopped) {
        unawaited(engine.stop().catchError(_report));
      }
    });
    unawaited(_restore());
    return const WorkoutMusicState();
  }

  Future<void> _restore() async {
    WorkoutMusicLibrary? stored;
    try {
      stored = await _store.read();
    } on Object {
      // Keep the defaults; a missing store is not a failure.
    }
    if (_chosen) {
      state = state.copyWith(restored: true);
    } else {
      state = state.copyWith(library: stored, restored: true);
    }
    await _guard(() => _engine.setMixWithOthers(state.library.mixWithOthers));
    if (_startWhenRestored) {
      _startWhenRestored = false;
      await startForWorkout();
    }
  }

  /// The "Music" switch: off stops the music and keeps it off in the
  /// player; on plays it from the next workout (or at once, mid-workout,
  /// when [playNow]).
  Future<void> setEnabled(bool enabled, {bool playNow = false}) async {
    await _save(state.library.copyWith(enabled: enabled));
    if (!enabled) {
      await _stopEngine();
    } else if (playNow) {
      await startForWorkout();
    }
  }

  /// PF3: the card's repeat button moves to the next [MusicRepeat].
  Future<void> cycleRepeat() =>
      _save(state.library.copyWith(repeat: state.library.repeat.next));

  /// PF3: "Play sound from other apps".
  Future<void> setMixWithOthers(bool mix) async {
    await _save(state.library.copyWith(mixWithOthers: mix));
    await _guard(() => _engine.setMixWithOthers(mix));
  }

  /// The slider while it moves: the music follows, nothing is stored.
  void previewVolume(double volume) {
    final library = state.library.copyWith(volume: volume);
    state = state.copyWith(library: library);
    if (!state.ducked) unawaited(_guard(() => _engine.setVolume(volume)));
  }

  /// The slider's final value, stored.
  Future<void> setVolume(double volume) async {
    previewVolume(volume);
    await _save(state.library);
  }

  /// "Import": the system picker, audio files only; the picked tracks join
  /// the end of the playlist. A cancel changes nothing.
  Future<void> importTracks() async {
    if (state.importing) return;
    state = state.copyWith(importing: true, clearFailure: true);
    try {
      final picked = await ref.read(musicFileImporterProvider).pick();
      state = state.copyWith(importing: false);
      if (picked.isEmpty) return;
      await _save(
        state.library.copyWith(
          tracks: <MusicTrack>[...state.library.tracks, ...picked],
        ),
      );
    } on Object catch (error) {
      _report(error);
      state = state.copyWith(
        importing: false,
        failure: MusicFailure.importFailed,
      );
    }
  }

  /// Removes a track from the playlist and AZM's copy of it from the
  /// device. Removing the playing track stops the music.
  Future<void> remove(String trackId) async {
    final tracks = state.library.tracks;
    final index = tracks.indexWhere((track) => track.id == trackId);
    if (index < 0) return;
    final removed = tracks[index];
    final current = state.library.currentIndex;
    final wasCurrent = index == current;
    if (wasCurrent) await _stopEngine();
    await _save(
      state.library.copyWith(
        tracks: <MusicTrack>[...tracks]..removeAt(index),
        currentIndex: index < current ? current - 1 : current,
      ),
    );
    await ref.read(musicFileImporterProvider).delete(removed);
  }

  /// A playlist row: that track plays.
  Future<void> playTrack(int index) async {
    if (index < 0 || index >= state.library.tracks.length) return;
    await _save(state.library.copyWith(currentIndex: index));
    await _playCurrent();
  }

  /// The round play/pause button.
  Future<void> togglePlay() async {
    switch (state.playback) {
      case MusicPlayback.playing:
        state = state.copyWith(playback: MusicPlayback.paused);
        await _guard(_engine.pause);
      case MusicPlayback.paused:
        state = state.copyWith(playback: MusicPlayback.playing);
        await _guard(_engine.resume);
      case MusicPlayback.stopped:
        await _playCurrent();
    }
  }

  /// Next: a random other track in shuffle, else the following one.
  Future<void> next() =>
      state.library.repeat == MusicRepeat.shuffle ? _shuffle() : _step(1);

  Future<void> previous() => _step(-1);

  /// The player opened: the music starts when it is on and the playlist
  /// has a track (`p095`: it plays from "get ready" on).
  Future<void> startForWorkout() async {
    if (!state.restored) {
      _startWhenRestored = true;
      return;
    }
    final library = state.library;
    if (!library.enabled || library.tracks.isEmpty) return;
    if (state.playback != MusicPlayback.stopped) return;
    await _playCurrent();
  }

  /// The workout ended, was abandoned or the player closed.
  Future<void> stopForWorkout() {
    _startWhenRestored = false;
    return _stopEngine();
  }

  /// Lowers the music for [hold] under a cue tone or a voice line, then
  /// brings it back; a second call while ducked extends the hold.
  void duck(Duration hold) {
    if (state.playback != MusicPlayback.playing) return;
    _duckTimer?.cancel();
    _duckTimer = Timer(hold, _unduck);
    if (state.ducked) return;
    state = state.copyWith(ducked: true);
    unawaited(
      _guard(() => _engine.setVolume(state.library.volume * duckFactor)),
    );
  }

  void _unduck() {
    _duckTimer = null;
    if (!state.ducked) return;
    state = state.copyWith(ducked: false);
    if (state.playback == MusicPlayback.stopped) return;
    unawaited(_guard(() => _engine.setVolume(state.library.volume)));
  }

  Future<void> _step(int delta) async {
    final tracks = state.library.tracks;
    if (tracks.isEmpty) return;
    final index = (state.library.currentIndex + delta) % tracks.length;
    await _save(state.library.copyWith(currentIndex: index));
    if (state.playback != MusicPlayback.stopped) await _playCurrent();
  }

  /// What follows a track's end (PF3 [MusicRepeat]): the next track, the
  /// last one's end playing the first again; the same track; or a random
  /// other one.
  Future<void> _onTrackEnded() async {
    if (state.playback != MusicPlayback.playing) return;
    switch (state.library.repeat) {
      case MusicRepeat.all:
        await _step(1);
      case MusicRepeat.one:
        await _playCurrent();
      case MusicRepeat.shuffle:
        await _shuffle();
    }
  }

  Future<void> _shuffle() async {
    final count = state.library.tracks.length;
    if (count < 2) return _step(1);
    final offset = 1 + _random.nextInt(count - 1);
    return _step(offset);
  }

  Future<void> _playCurrent() async {
    final track = state.library.current;
    if (track == null) return;
    _duckTimer?.cancel();
    _duckTimer = null;
    state = state.copyWith(
      playback: MusicPlayback.playing,
      ducked: false,
      clearFailure: true,
    );
    try {
      await _engine.play(track, volume: state.library.volume);
    } on Object catch (error) {
      _report(error);
      state = state.copyWith(
        playback: MusicPlayback.stopped,
        failure: MusicFailure.playbackFailed,
      );
    }
  }

  Future<void> _stopEngine() async {
    _duckTimer?.cancel();
    _duckTimer = null;
    final wasStopped = state.playback == MusicPlayback.stopped;
    state = state.copyWith(playback: MusicPlayback.stopped, ducked: false);
    if (!wasStopped) await _guard(_engine.stop);
  }

  Future<void> _save(WorkoutMusicLibrary next) async {
    _chosen = true;
    state = state.copyWith(library: next);
    try {
      await _store.write(next);
    } on Object {
      // The change still applies to this run.
    }
  }

  Future<void> _guard(Future<void> Function() call) async {
    try {
      await call();
    } on Object catch (error) {
      _report(error);
    }
  }
}

void _report(Object error) => debugPrint('workout music failed: $error');

final workoutMusicControllerProvider =
    NotifierProvider<WorkoutMusicController, WorkoutMusicState>(
      WorkoutMusicController.new,
    );

// --- Ducking -----------------------------------------------------------------

/// How long the music stays down under one cue tone (the longest bundled
/// tone, `complete.wav`, is under a second).
const Duration musicCueDuck = Duration(milliseconds: 900);

/// How long the music stays down under a voice line: the TTS engine reports
/// no reliable end on every phone, so the hold follows the line's length
/// (about 14 characters a second), between 1.5 and 8 seconds.
Duration musicVoiceDuck(String text) =>
    Duration(milliseconds: (800 + text.length * 70).clamp(1500, 8000).toInt());

/// Ducks the music under each audible cue tone, then plays it.
class DuckingWorkoutCuePlayer implements WorkoutCuePlayer {
  const DuckingWorkoutCuePlayer(this._inner, this._duck, this._audible);

  final WorkoutCuePlayer _inner;
  final void Function(Duration hold) _duck;

  /// Whether [WorkoutCue] makes a sound (PF3 `workoutToneVolume`): a silent
  /// cue (haptic only) leaves the music alone.
  final bool Function(WorkoutCue cue) _audible;

  @override
  void play(WorkoutCue cue) {
    if (_audible(cue)) _duck(musicCueDuck);
    _inner.play(cue);
  }

  @override
  void prepare() => _inner.prepare();
}

/// Ducks the music under each voice line, then speaks it.
class DuckingVoiceCoach implements VoiceCoach {
  const DuckingVoiceCoach(this._inner, this._duck);

  final VoiceCoach _inner;
  final void Function(Duration hold) _duck;

  @override
  void speak(String text, {required String languageTag}) {
    _duck(musicVoiceDuck(text));
    _inner.speak(text, languageTag: languageTag);
  }

  @override
  void stop() => _inner.stop();
}

/// Test double: records instead of touching the plugin.
class RecordingMusicEngine implements MusicEngine {
  final List<String> calls = <String>[];
  final List<double> volumes = <double>[];
  final StreamController<void> _ended = StreamController<void>.broadcast();

  /// Set to make the next [play] fail.
  Object? failNextPlay;

  /// The last track [play] was given.
  MusicTrack? playing;

  @override
  Future<void> play(MusicTrack track, {required double volume}) async {
    final failure = failNextPlay;
    if (failure != null) {
      failNextPlay = null;
      throw failure;
    }
    playing = track;
    volumes.add(volume);
    calls.add('play:${track.id}');
  }

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> resume() async => calls.add('resume');

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Future<void> setVolume(double volume) async {
    volumes.add(volume);
    calls.add('volume');
  }

  /// The last [setMixWithOthers] value.
  bool mix = false;

  @override
  Future<void> setMixWithOthers(bool mix) async => this.mix = mix;

  /// Simulates the playing track reaching its end.
  void endTrack() => _ended.add(null);

  @override
  Stream<void> get trackEnded => _ended.stream;

  @override
  Future<void> dispose() async => _ended.close();
}
