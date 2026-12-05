import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:share_plus/share_plus.dart';

/// One installed text-to-speech engine: its Android package and the name
/// the phone shows for it.
@immutable
class TtsEngine {
  const TtsEngine({required this.name, required this.label});

  final String name;
  final String label;
}

/// PF6 (D-056 Q6, p117/p126): what Settings and Voice Options hand to the
/// phone. Feedback and Suggest open the mail app on the support address,
/// Rate us falls back to the store page, Share opens the system share
/// sheet, and the voice rows list the phone's engines and languages and
/// open its own TTS screens. AZM stores and sends nothing itself: a stored
/// feedback form needs a privacy RFC (Q6).
///
/// Every call answers `false` or an empty list instead of throwing, so a
/// missing app, another platform or a failed channel only shows the
/// caller's fallback.
abstract interface class DeviceSettings {
  /// The installed TTS engines (Android); empty elsewhere.
  Future<List<TtsEngine>> ttsEngines();

  /// The phone's default engine, or `null`.
  Future<String?> defaultTtsEngine();

  /// The BCP 47 tags [engine] (or the current one) can speak.
  Future<List<String>> ttsLanguages({String? engine});

  /// The phone's "Text-to-speech output" settings.
  Future<bool> openTtsSettings();

  /// The engine's own voice-data installer.
  Future<bool> installTtsData({String? engine});

  /// The store's search for TTS engines.
  Future<bool> findTtsEngines();

  /// A new mail to [address] with [subject] in the user's mail app.
  Future<bool> sendEmail({required String address, required String subject});

  /// AZM's page in the store.
  Future<bool> openStoreListing();

  /// The system share sheet with [text].
  Future<bool> shareText(String text);
}

/// [DeviceSettings] on AZM's `com.azm.fit/device_settings` channel
/// (`DeviceSettingsChannel.kt`), `flutter_tts` for the language list and
/// `share_plus` for the share sheet.
class PlatformDeviceSettings implements DeviceSettings {
  PlatformDeviceSettings();

  static const MethodChannel _channel = MethodChannel(
    'com.azm.fit/device_settings',
  );

  FlutterTts? _tts;

  bool get _android =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> _call(String method, [Map<String, Object?>? arguments]) async {
    if (!_android) return false;
    try {
      return await _channel.invokeMethod<bool>(method, arguments) ?? false;
    } on Object catch (error) {
      debugPrint('device settings $method failed: $error');
      return false;
    }
  }

  @override
  Future<List<TtsEngine>> ttsEngines() async {
    if (!_android) return const <TtsEngine>[];
    try {
      final raw = await _channel.invokeListMethod<Object?>('ttsEngines');
      return <TtsEngine>[
        for (final entry in raw ?? const <Object?>[])
          if (entry case {'name': final String name, 'label': final String l})
            TtsEngine(name: name, label: l.isEmpty ? name : l),
      ];
    } on Object catch (error) {
      debugPrint('device settings ttsEngines failed: $error');
      return const <TtsEngine>[];
    }
  }

  @override
  Future<String?> defaultTtsEngine() async {
    if (!_android) return null;
    try {
      return await _channel.invokeMethod<String>('defaultTtsEngine');
    } on Object catch (error) {
      debugPrint('device settings defaultTtsEngine failed: $error');
      return null;
    }
  }

  @override
  Future<List<String>> ttsLanguages({String? engine}) async {
    try {
      final tts = _tts ??= FlutterTts();
      if (engine != null && _android) await tts.setEngine(engine);
      final raw = await tts.getLanguages;
      return <String>[
        if (raw is List)
          for (final tag in raw)
            if (tag is String && tag.isNotEmpty) tag,
      ];
    } on Object catch (error) {
      debugPrint('device settings ttsLanguages failed: $error');
      return const <String>[];
    }
  }

  @override
  Future<bool> openTtsSettings() => _call('openTtsSettings');

  @override
  Future<bool> installTtsData({String? engine}) =>
      _call('installTtsData', <String, Object?>{'engine': engine});

  @override
  Future<bool> findTtsEngines() => _call('findTtsEngines');

  @override
  Future<bool> sendEmail({required String address, required String subject}) =>
      _call('sendEmail', <String, Object?>{
        'address': address,
        'subject': subject,
      });

  @override
  Future<bool> openStoreListing() => _call('openStoreListing');

  @override
  Future<bool> shareText(String text) async {
    try {
      // Android reports no outcome for a share (`unavailable`), so any
      // answer means the sheet opened.
      await SharePlus.instance.share(ShareParams(text: text));
      return true;
    } on Object catch (error) {
      debugPrint('device settings share failed: $error');
      return false;
    }
  }
}

/// Where [DeviceSettings] comes from. Overridden in tests.
final deviceSettingsProvider = Provider<DeviceSettings>(
  (ref) => PlatformDeviceSettings(),
);

/// Test double: records every call and answers what it is given.
class FakeDeviceSettings implements DeviceSettings {
  FakeDeviceSettings({
    this.engines = const <TtsEngine>[],
    this.defaultEngine,
    this.languages = const <String>[],
    this.opens = true,
    this.failure,
  });

  List<TtsEngine> engines;
  String? defaultEngine;
  List<String> languages;

  /// What every open/send/share call answers.
  bool opens;

  /// Thrown by [ttsEngines] and [ttsLanguages] when set (the error state).
  Object? failure;

  final List<String> calls = <String>[];

  bool _answer(String call) {
    calls.add(call);
    return opens;
  }

  @override
  Future<List<TtsEngine>> ttsEngines() async {
    calls.add('ttsEngines');
    if (failure case final Object error) throw error;
    return engines;
  }

  @override
  Future<String?> defaultTtsEngine() async => defaultEngine;

  @override
  Future<List<String>> ttsLanguages({String? engine}) async {
    calls.add('ttsLanguages:$engine');
    if (failure case final Object error) throw error;
    return languages;
  }

  @override
  Future<bool> openTtsSettings() async => _answer('openTtsSettings');

  @override
  Future<bool> installTtsData({String? engine}) async =>
      _answer('installTtsData:$engine');

  @override
  Future<bool> findTtsEngines() async => _answer('findTtsEngines');

  @override
  Future<bool> sendEmail({
    required String address,
    required String subject,
  }) async => _answer('sendEmail:$address:$subject');

  @override
  Future<bool> openStoreListing() async => _answer('openStoreListing');

  @override
  Future<bool> shareText(String text) async => _answer('share:$text');
}
