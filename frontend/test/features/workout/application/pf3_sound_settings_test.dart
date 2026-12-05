import 'package:azm_app/features/workout/application/workout_feedback.dart';
import 'package:azm_app/features/workout/application/workout_music_controller.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/music_file_importer.dart';
import 'package:azm_app/features/workout/data/music_library_store.dart';
import 'package:azm_app/features/workout/data/workout_settings_store.dart';
import 'package:azm_app/features/workout/domain/workout_music.dart';
import 'package:azm_app/features/workout/domain/workout_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// PF3 (`p120`, REA4 C12, C14, C15): the sound settings, the tone rule and
/// the music repeat modes and "Play sound from other apps".
void main() {
  group('WorkoutSettings sound fields', () {
    test('defaults: not muted, coach tips on, ticks only without the voice, '
        'full volumes', () {
      const settings = WorkoutSettings();
      expect(settings.muteAll, isFalse);
      expect(settings.coachTips, isTrue);
      expect(settings.ticksWithVoice, isFalse);
      expect(settings.voiceVolume, 1);
      expect(settings.effectsVolume, 1);
      expect(settings.voiceOn, isTrue);
      expect(settings.coachTipsOn, isTrue);
    });

    test('mute silences the voice and the tips without changing their '
        'switches', () {
      const muted = WorkoutSettings(muteAll: true);
      expect(muted.voiceEnabled, isTrue);
      expect(muted.coachTips, isTrue);
      expect(muted.voiceOn, isFalse);
      expect(muted.coachTipsOn, isFalse);
      expect(muted.copyWith(muteAll: false).voiceOn, isTrue);
      expect(
        const WorkoutSettings(voiceEnabled: false).coachTipsOn,
        isFalse,
        reason: 'no tips without the voice',
      );
    });

    test('round-trips; an old document reads the defaults; volumes are '
        'clamped', () {
      const settings = WorkoutSettings(
        muteAll: true,
        coachTips: false,
        ticksWithVoice: true,
        voiceVolume: 0.4,
        effectsVolume: 0.2,
      );
      expect(WorkoutSettings.fromJson(settings.toJson()), settings);
      expect(
        WorkoutSettings.fromJson(<String, dynamic>{'rest_seconds': 25}),
        const WorkoutSettings(),
      );
      final damaged = WorkoutSettings.fromJson(<String, dynamic>{
        'voice_volume': 7,
        'effects_volume': 'loud',
        'mute_all': 'yes',
      });
      expect(damaged.voiceVolume, 1);
      expect(damaged.effectsVolume, WorkoutSettings.defaultEffectsVolume);
      expect(damaged.muteAll, isFalse);
      expect(
        const WorkoutSettings().copyWith(effectsVolume: -1).effectsVolume,
        0,
      );
    });
  });

  group('workoutToneVolume (C14, C15)', () {
    double? volume(
      WorkoutCue cue, {
      bool soundsOn = true,
      WorkoutSettings settings = const WorkoutSettings(),
    }) => workoutToneVolume(cue, soundsOn: soundsOn, settings: settings);

    test('the effects slider sets every tone', () {
      const settings = WorkoutSettings(effectsVolume: 0.3);
      expect(volume(WorkoutCue.go, settings: settings), 0.3);
      expect(volume(WorkoutCue.complete, settings: settings), 0.3);
    });

    test('the Sounds switch, the mute and a slider at 0 silence them', () {
      expect(volume(WorkoutCue.go, soundsOn: false), isNull);
      expect(
        volume(WorkoutCue.go, settings: const WorkoutSettings(muteAll: true)),
        isNull,
      );
      expect(
        volume(
          WorkoutCue.go,
          settings: const WorkoutSettings(effectsVolume: 0),
        ),
        isNull,
      );
    });

    test('ticks only while the voice is silent, unless the option keeps '
        'them', () {
      expect(volume(WorkoutCue.countdown), isNull, reason: 'the voice counts');
      expect(
        volume(
          WorkoutCue.countdown,
          settings: const WorkoutSettings(voiceEnabled: false),
        ),
        1,
      );
      expect(
        volume(
          WorkoutCue.countdown,
          settings: const WorkoutSettings(ticksWithVoice: true),
        ),
        1,
      );
    });

    test('the device cue player plays at that volume and keeps the haptic', () {
      final played = <String>[];
      final player = DeviceWorkoutCuePlayer(
        (cue) => cue == WorkoutCue.countdown ? null : 0.5,
        haptic: (cue) async => played.add('haptic:${cue.name}'),
        tone: (cue, v) async => played.add('tone:${cue.name}:$v'),
      );
      player.play(WorkoutCue.countdown);
      player.play(WorkoutCue.go);
      expect(played, <String>['haptic:countdown', 'haptic:go', 'tone:go:0.5']);
    });
  });

  group('WorkoutSettingsController sound setters', () {
    late ProviderContainer container;
    late InMemoryWorkoutSettingsStore store;

    setUp(() {
      store = InMemoryWorkoutSettingsStore();
      container = ProviderContainer(
        overrides: <Override>[
          workoutSettingsStoreProvider.overrideWithValue(store),
        ],
      );
    });
    tearDown(() => container.dispose());

    WorkoutSettingsController controller() =>
        container.read(workoutSettingsControllerProvider.notifier);

    test('a switch turned on ends the mute; the others come back', () async {
      await controller().setVoiceEnabled(false);
      await controller().setMuteAll(true);
      expect(store.value?.muteAll, isTrue);
      await controller().setVoiceEnabled(true);
      expect(store.value?.muteAll, isFalse);
      expect(store.value?.coachTipsOn, isTrue);
      await controller().setMuteAll(true);
      await controller().setCoachTips(false);
      expect(store.value?.muteAll, isTrue, reason: 'off keeps the mute');
      await controller().setCoachTips(true);
      expect(store.value?.muteAll, isFalse);
    });

    test('a slider previews without storing, then stores on release', () async {
      await controller().setTicksWithVoice(true);
      controller().previewVolumes(voice: 0.3);
      expect(
        container.read(workoutSettingsControllerProvider).voiceVolume,
        0.3,
      );
      expect(store.value?.voiceVolume, 1);
      await controller().setVoiceVolume(0.3);
      await controller().setEffectsVolume(0.6);
      expect(store.value?.voiceVolume, 0.3);
      expect(store.value?.effectsVolume, 0.6);
      expect(store.value?.ticksWithVoice, isTrue);
    });
  });

  group('music repeat and other apps', () {
    const a = MusicTrack(id: 'a', name: 'Alpha', path: '/music/a.mp3');
    const b = MusicTrack(id: 'b', name: 'Bravo', path: '/music/b.mp3');
    const c = MusicTrack(id: 'c', name: 'Charlie', path: '/music/c.mp3');
    late RecordingMusicEngine engine;
    late InMemoryMusicLibraryStore store;
    late ProviderContainer container;

    Future<WorkoutMusicController> build(WorkoutMusicLibrary stored) async {
      engine = RecordingMusicEngine();
      store = InMemoryMusicLibraryStore(stored);
      container = ProviderContainer(
        overrides: <Override>[
          musicEngineProvider.overrideWithValue(engine),
          musicLibraryStoreProvider.overrideWithValue(store),
          musicFileImporterProvider.overrideWithValue(FakeMusicFileImporter()),
        ],
      );
      container.read(workoutMusicControllerProvider);
      await pumpEventQueue();
      return container.read(workoutMusicControllerProvider.notifier);
    }

    WorkoutMusicLibrary library() =>
        container.read(workoutMusicControllerProvider).library;

    tearDown(() => container.dispose());

    test('the button cycles all → one → shuffle → all and is stored', () async {
      final music = await build(const WorkoutMusicLibrary());
      expect(library().repeat, MusicRepeat.all);
      await music.cycleRepeat();
      expect(store.value?.repeat, MusicRepeat.one);
      await music.cycleRepeat();
      expect(store.value?.repeat, MusicRepeat.shuffle);
      await music.cycleRepeat();
      expect(store.value?.repeat, MusicRepeat.all);
      expect(
        WorkoutMusicLibrary.fromJson(<String, dynamic>{
          'repeat': 'shuffle',
          'mix_with_others': true,
        }).repeat,
        MusicRepeat.shuffle,
      );
      expect(
        WorkoutMusicLibrary.fromJson(<String, dynamic>{'repeat': 'x'}).repeat,
        MusicRepeat.all,
      );
    });

    test('repeat one plays the same track again at its end', () async {
      final music = await build(
        const WorkoutMusicLibrary(
          tracks: <MusicTrack>[a, b],
          repeat: MusicRepeat.one,
        ),
      );
      await music.startForWorkout();
      engine.endTrack();
      await pumpEventQueue();
      expect(engine.calls, <String>['play:a', 'play:a']);
    });

    test('shuffle plays another track at the end and on next', () async {
      final music = await build(
        const WorkoutMusicLibrary(
          tracks: <MusicTrack>[a, b, c],
          repeat: MusicRepeat.shuffle,
        ),
      );
      await music.startForWorkout();
      engine.endTrack();
      await pumpEventQueue();
      await music.next();
      final plays = engine.calls.where((call) => call.startsWith('play'));
      expect(plays, hasLength(3));
      final list = plays.toList();
      expect(list[1], isNot(list[0]));
      expect(list[2], isNot(list[1]));
    });

    test('"Play sound from other apps" is stored and given to the engine, '
        'also when read back', () async {
      final music = await build(const WorkoutMusicLibrary());
      expect(engine.mix, isFalse);
      await music.setMixWithOthers(true);
      expect(store.value?.mixWithOthers, isTrue);
      expect(engine.mix, isTrue);
      container.dispose();
      await build(const WorkoutMusicLibrary(mixWithOthers: true));
      expect(engine.mix, isTrue);
    });
  });
}
