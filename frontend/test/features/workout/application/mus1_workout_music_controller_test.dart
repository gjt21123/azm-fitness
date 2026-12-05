import 'dart:async';

import 'package:azm_app/features/workout/application/voice_coach.dart';
import 'package:azm_app/features/workout/application/workout_feedback.dart';
import 'package:azm_app/features/workout/application/workout_music_controller.dart';
import 'package:azm_app/features/workout/data/music_file_importer.dart';
import 'package:azm_app/features/workout/data/music_library_store.dart';
import 'package:azm_app/features/workout/domain/workout_music.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// MUS1: the in-workout music controller on a recording engine, an
/// in-memory store and a fake picker.
void main() {
  const a = MusicTrack(id: 'a', name: 'Alpha', path: '/music/a.mp3');
  const b = MusicTrack(id: 'b', name: 'Bravo', path: '/music/b.mp3');
  const c = MusicTrack(id: 'c', name: 'Charlie', path: '/music/c.mp3');

  late RecordingMusicEngine engine;
  late InMemoryMusicLibraryStore store;
  late FakeMusicFileImporter importer;
  late ProviderContainer container;

  ProviderContainer build([WorkoutMusicLibrary? stored]) {
    engine = RecordingMusicEngine();
    store = InMemoryMusicLibraryStore(stored);
    importer = FakeMusicFileImporter();
    return ProviderContainer(
      overrides: <Override>[
        musicEngineProvider.overrideWithValue(engine),
        musicLibraryStoreProvider.overrideWithValue(store),
        musicFileImporterProvider.overrideWithValue(importer),
      ],
    );
  }

  WorkoutMusicController music() =>
      container.read(workoutMusicControllerProvider.notifier);
  WorkoutMusicState state() => container.read(workoutMusicControllerProvider);

  Future<void> restored() async {
    container.read(workoutMusicControllerProvider);
    await pumpEventQueue();
    expect(state().restored, isTrue);
  }

  tearDown(() => container.dispose());

  test('starts empty and on: AZM ships no music', () async {
    container = build();
    expect(state().restored, isFalse, reason: 'the loading state first');
    await restored();
    expect(state().library.tracks, isEmpty);
    expect(state().library.enabled, isTrue);
    await music().startForWorkout();
    expect(engine.calls, isEmpty, reason: 'nothing to play');
  });

  test('import appends the picked tracks and stores them; a cancel changes '
      'nothing', () async {
    container = build();
    await restored();
    importer.picks.add(<MusicTrack>[a, b]);
    await music().importTracks();
    expect(state().library.tracks, <MusicTrack>[a, b]);
    expect(store.value?.tracks, <MusicTrack>[a, b]);
    await music().importTracks();
    expect(importer.pickCalls, 2);
    expect(state().library.tracks, <MusicTrack>[a, b]);
    expect(state().failure, isNull);
  });

  test('a failed import is reported and adds nothing', () async {
    container = build();
    await restored();
    importer.failWith = StateError('picker');
    await music().importTracks();
    expect(state().failure, MusicFailure.importFailed);
    expect(state().importing, isFalse);
    expect(state().library.tracks, isEmpty);
  });

  test('the player starts the stored playlist once it is read, even when it '
      'opened first', () async {
    container = build(WorkoutMusicLibrary(tracks: const <MusicTrack>[a, b]));
    container.read(workoutMusicControllerProvider);
    expect(state().restored, isFalse);
    await music().startForWorkout();
    await pumpEventQueue();
    expect(engine.calls, <String>['play:a']);
    expect(state().playback, MusicPlayback.playing);
    expect(engine.volumes.single, WorkoutMusicLibrary.defaultVolume);
  });

  test('a stop before the read cancels the pending start', () async {
    container = build(WorkoutMusicLibrary(tracks: const <MusicTrack>[a]));
    container.read(workoutMusicControllerProvider);
    // Both before the store answers.
    unawaited(music().startForWorkout());
    unawaited(music().stopForWorkout());
    await pumpEventQueue();
    expect(engine.calls, isEmpty);
  });

  test('music off: the player does not start it', () async {
    container = build(
      WorkoutMusicLibrary(enabled: false, tracks: const <MusicTrack>[a]),
    );
    await restored();
    await music().startForWorkout();
    expect(engine.calls, isEmpty);
  });

  test(
    'play, pause, resume; next and previous wrap round the playlist',
    () async {
      container = build(
        WorkoutMusicLibrary(tracks: const <MusicTrack>[a, b, c]),
      );
      await restored();
      await music().togglePlay();
      await music().togglePlay();
      expect(state().playback, MusicPlayback.paused);
      await music().togglePlay();
      expect(state().playback, MusicPlayback.playing);
      await music().previous();
      expect(state().library.current, c);
      await music().next();
      await music().next();
      expect(state().library.current, b);
      expect(engine.calls, <String>[
        'play:a',
        'pause',
        'resume',
        'play:c',
        'play:a',
        'play:b',
      ]);
      expect(store.value?.currentIndex, 1);
    },
  );

  test('next while stopped only selects', () async {
    container = build(WorkoutMusicLibrary(tracks: const <MusicTrack>[a, b]));
    await restored();
    await music().next();
    expect(state().library.current, b);
    expect(engine.calls, isEmpty);
  });

  test('a track that ends plays the next; the last plays the first', () async {
    container = build(WorkoutMusicLibrary(tracks: const <MusicTrack>[a, b]));
    await restored();
    await music().playTrack(1);
    engine.endTrack();
    await pumpEventQueue();
    expect(engine.calls, <String>['play:b', 'play:a']);
  });

  test('the switch off stops the music; on mid-workout plays it', () async {
    container = build(WorkoutMusicLibrary(tracks: const <MusicTrack>[a]));
    await restored();
    await music().startForWorkout();
    await music().setEnabled(false);
    expect(state().playback, MusicPlayback.stopped);
    expect(store.value?.enabled, isFalse);
    await music().setEnabled(true, playNow: true);
    expect(engine.calls, <String>['play:a', 'stop', 'play:a']);
  });

  test('the workout ending stops the music', () async {
    container = build(WorkoutMusicLibrary(tracks: const <MusicTrack>[a]));
    await restored();
    await music().startForWorkout();
    await music().stopForWorkout();
    expect(state().playback, MusicPlayback.stopped);
    expect(engine.calls.last, 'stop');
  });

  test('the volume follows the slider and is stored at its end', () async {
    container = build(WorkoutMusicLibrary(tracks: const <MusicTrack>[a]));
    await restored();
    await music().startForWorkout();
    music().previewVolume(0.3);
    expect(
      store.value?.volume,
      WorkoutMusicLibrary.defaultVolume,
      reason: 'not stored while it moves',
    );
    expect(engine.volumes.last, 0.3);
    await music().setVolume(0.4);
    expect(store.value?.volume, 0.4);
    expect(engine.volumes.last, 0.4);
  });

  test('removing the playing track stops it and deletes its copy', () async {
    container = build(
      WorkoutMusicLibrary(tracks: const <MusicTrack>[a, b, c], currentIndex: 1),
    );
    await restored();
    await music().togglePlay();
    await music().remove('b');
    expect(state().playback, MusicPlayback.stopped);
    expect(state().library.tracks, <MusicTrack>[a, c]);
    expect(importer.deleted, <MusicTrack>[b]);
    await music().remove('a');
    expect(state().library.current, c, reason: 'the index follows the row');
  });

  test('a track that cannot play is reported', () async {
    container = build(WorkoutMusicLibrary(tracks: const <MusicTrack>[a]));
    await restored();
    engine.failNextPlay = StateError('gone');
    await music().togglePlay();
    expect(state().playback, MusicPlayback.stopped);
    expect(state().failure, MusicFailure.playbackFailed);
  });

  test('ducking lowers the music for the hold, extends on a second call and '
      'restores it', () async {
    container = build(WorkoutMusicLibrary(tracks: const <MusicTrack>[a]));
    await restored();
    await music().startForWorkout();
    const hold = Duration(milliseconds: 200);
    music().duck(hold);
    await pumpEventQueue();
    expect(state().ducked, isTrue);
    expect(
      engine.volumes.last,
      WorkoutMusicLibrary.defaultVolume * WorkoutMusicController.duckFactor,
    );
    await Future<void>.delayed(const Duration(milliseconds: 150));
    music().duck(hold);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(state().ducked, isTrue, reason: 'the second cue extended it');
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(state().ducked, isFalse);
    expect(engine.volumes.last, WorkoutMusicLibrary.defaultVolume);
  });

  test('ducking does nothing while the music is stopped', () async {
    container = build();
    await restored();
    music().duck(const Duration(seconds: 1));
    expect(state().ducked, isFalse);
    expect(engine.calls, isEmpty);
  });

  group('ducking decorators', () {
    test('an audible cue ducks, a silent one does not; both play', () {
      container = build();
      final holds = <Duration>[];
      final inner = RecordingWorkoutCuePlayer();
      var audible = true;
      final player = DuckingWorkoutCuePlayer(inner, holds.add, (_) => audible);
      player.play(WorkoutCue.go);
      audible = false;
      player.play(WorkoutCue.countdown);
      player.prepare();
      expect(holds, <Duration>[musicCueDuck]);
      expect(inner.played, <WorkoutCue>[WorkoutCue.go, WorkoutCue.countdown]);
      expect(inner.prepared, 1);
    });

    test('a voice line ducks for its length, then is spoken', () {
      container = build();
      final holds = <Duration>[];
      final inner = RecordingVoiceCoach();
      final coach = DuckingVoiceCoach(inner, holds.add);
      coach.speak('Next: push-up', languageTag: 'en-US');
      coach.speak('x' * 400, languageTag: 'en-US');
      coach.stop();
      expect(holds, <Duration>[
        musicVoiceDuck('Next: push-up'),
        const Duration(seconds: 8),
      ]);
      expect(holds.first, const Duration(milliseconds: 1710));
      expect(inner.spoken, hasLength(2));
      expect(inner.stops, 1);
    });
  });
}
