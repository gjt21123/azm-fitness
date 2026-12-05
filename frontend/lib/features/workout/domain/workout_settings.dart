/// The player's own settings (RP3, reference F23 and BR-01/BR-02; d079):
/// the rest between exercises, the "get ready" length, the voice coach and
/// keeping the screen on; PF3 adds the sound options of `p120` (mute, the
/// two volumes) and REA4 C12/C14's coach tips and tick option. They live on the device only, like the Sounds
/// switch they sit next to (D-027); nothing here is sent to the server.
class WorkoutSettings {
  const WorkoutSettings({
    this.restSeconds = defaultRestSeconds,
    this.getReadySeconds = defaultGetReadySeconds,
    this.voiceEnabled = true,
    this.keepScreenOn = true,
    this.restCustom = false,
    this.restEnabled = true,
    this.timeMode = false,
    this.muteAll = false,
    this.coachTips = true,
    this.ticksWithVoice = false,
    this.voiceVolume = defaultVoiceVolume,
    this.effectsVolume = defaultEffectsVolume,
  });

  /// PF3 (REA4 C15, B.12 `tts_voice_volume`): the voice guide at full
  /// volume by default, as the reference.
  static const double defaultVoiceVolume = 1;

  /// PF3 (C15 `soundEffectVolume`): the reference starts its effects at 0.2
  /// of its own tones; AZM's tones keep their full level by default so an
  /// existing user hears no change (PF3-D03). 0..1, under the media volume.
  static const double defaultEffectsVolume = 1;

  /// d080 "Set duration (5 ~ 180 secs)", default 25 (BR-02). LG1 (REA4
  /// C5): the picker moves 5 s at a time, and a stored value is snapped to
  /// that grid, as the reference does when it starts.
  static const int minRestSeconds = 5;
  static const int maxRestSeconds = 180;
  static const int restStepSeconds = 5;
  static const int defaultRestSeconds = 25;

  /// Get ready, default 15 (BR-01). LG1 (REA4 C4): the picker runs 3–15 s
  /// (d081 showed 10–15 on 1.3.2; 1.8.2 allows 3).
  static const int minGetReadySeconds = 3;
  static const int maxGetReadySeconds = 15;
  static const int defaultGetReadySeconds = 15;

  /// The rest between two different exercises
  /// ([WorkoutPlanRests.isTransitionRest]); rests between sets of one
  /// exercise and between circuit rounds keep the programme's own length.
  final int restSeconds;

  /// The "get ready" countdown before the first set and on resume.
  final int getReadySeconds;

  /// The voice coach (device text-to-speech): exercise names, counts and
  /// what comes next. The cue tones are the separate Sounds switch.
  final bool voiceEnabled;

  /// Holds the screen on while the player shows a running workout (SF3
  /// addendum A1). On by default, as before this setting existed.
  final bool keepScreenOn;

  /// RP3b (1.8.0 `p036`): the rest sheet's "Default" | "Custom" tabs.
  /// Default plays [defaultRestSeconds]; Custom plays [restSeconds].
  final bool restCustom;

  /// RP3b (`p036` "Enable rest"): off skips the rests this setting governs
  /// (between two different exercises, RP3-D01) instead of playing them.
  final bool restEnabled;

  /// RP3b (`p140` "Choose mode"): play every exercise that supports both
  /// modes as a timed set instead of a count ("applies to all exercises
  /// that support both modes").
  final bool timeMode;

  /// PF3 (`p120` "Mute", C15 `all_sound_mute`): silences the voice guide,
  /// the coach tips and the cue tones without changing their own switches,
  /// so turning it off restores them as they were (PF3-D02).
  final bool muteAll;

  /// PF3 (REA4 C12): a coaching cue from the exercise's `coaching_cues` at
  /// the 7th second of a step. On by default, as the reference.
  final bool coachTips;

  /// PF3 (REA4 C14): the reference ticks the last three seconds only while
  /// the voice is off (the voice counts "3, 2, 1" itself). True keeps
  /// AZM's earlier ticks under the voice too.
  final bool ticksWithVoice;

  /// The voice guide's volume, 0..1 (the TTS engine's own volume).
  final double voiceVolume;

  /// The cue tones' volume, 0..1 (each tone player's own volume).
  final double effectsVolume;

  /// Whether the voice guide speaks: its switch, unless [muteAll].
  bool get voiceOn => voiceEnabled && !muteAll;

  /// Whether the coach tips are spoken: both switches, unless [muteAll].
  bool get coachTipsOn => coachTips && voiceOn;

  /// The length of a rest between two different exercises this setting
  /// asks for: 0 when rests are off, else the default or custom seconds.
  int get effectiveRestSeconds =>
      !restEnabled ? 0 : (restCustom ? restSeconds : defaultRestSeconds);

  /// [seconds] within 5–180 s, on the nearest multiple of
  /// [restStepSeconds] (LG1, C5).
  static int clampRest(int seconds) =>
      ((seconds / restStepSeconds).round() * restStepSeconds).clamp(
        minRestSeconds,
        maxRestSeconds,
      );

  /// A volume within 0..1.
  static double clampVolume(double volume) => volume.clamp(0.0, 1.0);

  static int clampGetReady(int seconds) =>
      seconds.clamp(minGetReadySeconds, maxGetReadySeconds);

  WorkoutSettings copyWith({
    int? restSeconds,
    int? getReadySeconds,
    bool? voiceEnabled,
    bool? keepScreenOn,
    bool? restCustom,
    bool? restEnabled,
    bool? timeMode,
    bool? muteAll,
    bool? coachTips,
    bool? ticksWithVoice,
    double? voiceVolume,
    double? effectsVolume,
  }) {
    return WorkoutSettings(
      restSeconds: clampRest(restSeconds ?? this.restSeconds),
      getReadySeconds: clampGetReady(getReadySeconds ?? this.getReadySeconds),
      voiceEnabled: voiceEnabled ?? this.voiceEnabled,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      restCustom: restCustom ?? this.restCustom,
      restEnabled: restEnabled ?? this.restEnabled,
      timeMode: timeMode ?? this.timeMode,
      muteAll: muteAll ?? this.muteAll,
      coachTips: coachTips ?? this.coachTips,
      ticksWithVoice: ticksWithVoice ?? this.ticksWithVoice,
      voiceVolume: clampVolume(voiceVolume ?? this.voiceVolume),
      effectsVolume: clampVolume(effectsVolume ?? this.effectsVolume),
    );
  }

  /// Reads a stored document; any field that is missing, of the wrong type
  /// or out of range falls back to its default, so an old or damaged value
  /// never breaks the player.
  factory WorkoutSettings.fromJson(Map<String, dynamic> json) {
    int readInt(String key, int fallback, int Function(int) clamp) {
      final value = json[key];
      return value is int ? clamp(value) : fallback;
    }

    bool readBool(String key, bool fallback) {
      final value = json[key];
      return value is bool ? value : fallback;
    }

    double readVolume(String key, double fallback) {
      final value = json[key];
      return value is num && value.isFinite
          ? clampVolume(value.toDouble())
          : fallback;
    }

    final restSeconds = readInt('rest_seconds', defaultRestSeconds, clampRest);
    return WorkoutSettings(
      restSeconds: restSeconds,
      getReadySeconds: readInt(
        'get_ready_seconds',
        defaultGetReadySeconds,
        clampGetReady,
      ),
      voiceEnabled: readBool('voice_enabled', true),
      keepScreenOn: readBool('keep_screen_on', true),
      // A document from before RP3b had no tabs: a changed rest was custom.
      restCustom: readBool('rest_custom', restSeconds != defaultRestSeconds),
      restEnabled: readBool('rest_enabled', true),
      timeMode: readBool('time_mode', false),
      muteAll: readBool('mute_all', false),
      coachTips: readBool('coach_tips', true),
      ticksWithVoice: readBool('ticks_with_voice', false),
      voiceVolume: readVolume('voice_volume', defaultVoiceVolume),
      effectsVolume: readVolume('effects_volume', defaultEffectsVolume),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'rest_seconds': restSeconds,
    'get_ready_seconds': getReadySeconds,
    'voice_enabled': voiceEnabled,
    'keep_screen_on': keepScreenOn,
    'rest_custom': restCustom,
    'rest_enabled': restEnabled,
    'time_mode': timeMode,
    'mute_all': muteAll,
    'coach_tips': coachTips,
    'ticks_with_voice': ticksWithVoice,
    'voice_volume': voiceVolume,
    'effects_volume': effectsVolume,
  };

  @override
  bool operator ==(Object other) =>
      other is WorkoutSettings &&
      other.restSeconds == restSeconds &&
      other.getReadySeconds == getReadySeconds &&
      other.voiceEnabled == voiceEnabled &&
      other.keepScreenOn == keepScreenOn &&
      other.restCustom == restCustom &&
      other.restEnabled == restEnabled &&
      other.timeMode == timeMode &&
      other.muteAll == muteAll &&
      other.coachTips == coachTips &&
      other.ticksWithVoice == ticksWithVoice &&
      other.voiceVolume == voiceVolume &&
      other.effectsVolume == effectsVolume;

  @override
  int get hashCode => Object.hash(
    restSeconds,
    getReadySeconds,
    voiceEnabled,
    keepScreenOn,
    restCustom,
    restEnabled,
    timeMode,
    muteAll,
    coachTips,
    ticksWithVoice,
    voiceVolume,
    effectsVolume,
  );
}
