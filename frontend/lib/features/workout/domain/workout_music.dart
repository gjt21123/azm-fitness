/// MUS1 (D-048, 1.8.0 `p033`/`p039`/`p095`): the in-workout music the user
/// imports from the phone. AZM ships no music; the playlist starts empty.
/// Everything here stays on the device (RFC-0007 §E device-only list).
library;

/// One imported audio file: AZM's private copy of it and the name shown.
class MusicTrack {
  const MusicTrack({required this.id, required this.name, required this.path});

  /// A client id, stable across launches.
  final String id;

  /// The file's name without its extension, as the playlist shows it.
  final String name;

  /// AZM's private copy on the device (application support storage).
  final String path;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'path': path,
  };

  static MusicTrack? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = json['id'];
    final name = json['name'];
    final path = json['path'];
    if (id is! String || name is! String || path is! String) return null;
    if (id.isEmpty || path.isEmpty) return null;
    return MusicTrack(id: id, name: name, path: path);
  }

  @override
  bool operator ==(Object other) =>
      other is MusicTrack &&
      other.id == id &&
      other.name == name &&
      other.path == path;

  @override
  int get hashCode => Object.hash(id, name, path);
}

/// PF3 (`p033`/`p095`, REA4 B.4 "repeat modes 0/1/2"): what plays when a
/// track ends. The order of the three modes is an assumption until REA3
/// captures the button (PF3-D05).
enum MusicRepeat {
  /// The playlist repeats: the last track's end plays the first again.
  all,

  /// The track repeats.
  one,

  /// A random other track of the playlist.
  shuffle;

  /// The mode the repeat button moves to.
  MusicRepeat get next => MusicRepeat.values[(index + 1) % 3];
}

/// The stored music settings and playlist: the "Music" switch (on by
/// default, as `p095`), the music volume and the tracks in play order. PF3
/// adds the repeat mode and "Play sound from other apps".
class WorkoutMusicLibrary {
  const WorkoutMusicLibrary({
    this.enabled = true,
    this.volume = defaultVolume,
    this.tracks = const <MusicTrack>[],
    this.currentIndex = 0,
    this.repeat = MusicRepeat.all,
    this.mixWithOthers = false,
  });

  static const double defaultVolume = 0.6;

  final bool enabled;

  /// 0..1, the music player's own volume under the phone's media volume.
  final double volume;
  final List<MusicTrack> tracks;

  /// The track that plays next or is playing; 0 when the list is empty.
  final int currentIndex;

  /// PF3: what plays when a track ends.
  final MusicRepeat repeat;

  /// PF3 (`p033` "Play sound from other apps"): AZM's music asks for no
  /// audio focus, so another app's music keeps playing with it (PF3-D06).
  final bool mixWithOthers;

  MusicTrack? get current =>
      tracks.isEmpty ? null : tracks[currentIndex.clamp(0, tracks.length - 1)];

  WorkoutMusicLibrary copyWith({
    bool? enabled,
    double? volume,
    List<MusicTrack>? tracks,
    int? currentIndex,
    MusicRepeat? repeat,
    bool? mixWithOthers,
  }) {
    final nextTracks = tracks ?? this.tracks;
    final index = currentIndex ?? this.currentIndex;
    return WorkoutMusicLibrary(
      enabled: enabled ?? this.enabled,
      volume: (volume ?? this.volume).clamp(0.0, 1.0),
      tracks: List<MusicTrack>.unmodifiable(nextTracks),
      currentIndex: nextTracks.isEmpty
          ? 0
          : index.clamp(0, nextTracks.length - 1),
      repeat: repeat ?? this.repeat,
      mixWithOthers: mixWithOthers ?? this.mixWithOthers,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'enabled': enabled,
    'volume': volume,
    'current_index': currentIndex,
    'repeat': repeat.name,
    'mix_with_others': mixWithOthers,
    'tracks': <Object?>[for (final track in tracks) track.toJson()],
  };

  /// Tolerant: an unreadable field keeps its default, a bad track is
  /// dropped.
  factory WorkoutMusicLibrary.fromJson(Map<String, dynamic> json) {
    final rawTracks = json['tracks'];
    final tracks = <MusicTrack>[
      if (rawTracks is List)
        for (final raw in rawTracks) ?MusicTrack.fromJson(raw),
    ];
    final enabled = json['enabled'];
    final volume = json['volume'];
    final index = json['current_index'];
    final repeat = json['repeat'];
    final mix = json['mix_with_others'];
    return const WorkoutMusicLibrary().copyWith(
      repeat: MusicRepeat.values.where((m) => m.name == repeat).firstOrNull,
      mixWithOthers: mix is bool ? mix : null,
      enabled: enabled is bool ? enabled : null,
      volume: volume is num ? volume.toDouble() : null,
      tracks: tracks,
      currentIndex: index is int ? index : 0,
    );
  }
}

/// The name a picked file is listed under: its base name without the
/// extension (`Morning Run.mp3` → `Morning Run`).
String musicTrackName(String fileName) {
  final base = fileName.split(RegExp(r'[/\\]')).last;
  final dot = base.lastIndexOf('.');
  final name = dot > 0 ? base.substring(0, dot) : base;
  return name.trim().isEmpty ? base : name.trim();
}
