import 'dart:convert';

import 'package:azm_app/features/workout/domain/workout_music.dart';
import 'package:flutter_test/flutter_test.dart';

/// MUS1: the device-only music document.
void main() {
  const a = MusicTrack(id: 'a', name: 'Alpha', path: '/music/a.mp3');
  const b = MusicTrack(id: 'b', name: 'Bravo', path: '/music/b.mp3');

  test('defaults: on, an empty playlist, no current track', () {
    const library = WorkoutMusicLibrary();
    expect(library.enabled, isTrue);
    expect(library.tracks, isEmpty);
    expect(library.current, isNull);
    expect(library.volume, WorkoutMusicLibrary.defaultVolume);
  });

  test('a JSON round trip keeps everything', () {
    final library = const WorkoutMusicLibrary().copyWith(
      enabled: false,
      volume: 0.25,
      tracks: <MusicTrack>[a, b],
      currentIndex: 1,
    );
    final json =
        jsonDecode(jsonEncode(library.toJson())) as Map<String, dynamic>;
    final back = WorkoutMusicLibrary.fromJson(json);
    expect(back.enabled, isFalse);
    expect(back.volume, 0.25);
    expect(back.tracks, <MusicTrack>[a, b]);
    expect(back.current, b);
  });

  test('a damaged document keeps defaults and drops bad tracks', () {
    final back = WorkoutMusicLibrary.fromJson(<String, dynamic>{
      'enabled': 'yes',
      'volume': 7,
      'current_index': 9,
      'tracks': <Object?>[
        a.toJson(),
        <String, Object?>{'id': 'x'},
        'nonsense',
        <String, Object?>{'id': '', 'name': 'n', 'path': '/p'},
      ],
    });
    expect(back.enabled, isTrue);
    expect(back.volume, 1.0, reason: 'clamped');
    expect(back.tracks, <MusicTrack>[a]);
    expect(back.currentIndex, 0, reason: 'clamped to the list');
  });

  test('a track is listed by its file name without the extension', () {
    expect(musicTrackName('Morning Run.mp3'), 'Morning Run');
    expect(musicTrackName('/storage/x/موسيقى التمرين.m4a'), 'موسيقى التمرين');
    expect(musicTrackName('.hidden'), '.hidden');
    expect(musicTrackName('no-extension'), 'no-extension');
  });
}
