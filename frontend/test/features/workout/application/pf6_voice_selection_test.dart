import 'package:azm_app/features/workout/application/voice_coach.dart';
import 'package:azm_app/features/workout/application/voice_selection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// PF6 (p126, p127): the stored engine and voice, and how the device coach
/// applies them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('VoiceSelection.resolve', () {
    test('follows the app language until a voice is chosen', () {
      expect(const VoiceSelection().resolve('ar-SA'), 'ar-SA');
    });

    test('uses the chosen voice for lines of its language only', () {
      const selection = VoiceSelection(languageTag: 'ar-EG');
      expect(selection.resolve('ar-SA'), 'ar-EG');
      expect(selection.resolve('en-US'), 'en-US');
      expect(
        const VoiceSelection(languageTag: 'en_NG').resolve('en-US'),
        'en_NG',
      );
    });
  });

  group('VoiceSelectionController', () {
    test('restores the stored choice and writes every change', () async {
      final store = InMemoryVoiceSelectionStore(
        const VoiceSelection(engine: 'e1', languageTag: 'ar-EG'),
      );
      final c = ProviderContainer(
        overrides: <Override>[
          voiceSelectionStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(c.dispose);
      expect(c.read(voiceSelectionControllerProvider), const VoiceSelection());
      await pumpEventQueue();
      expect(
        c.read(voiceSelectionControllerProvider),
        const VoiceSelection(engine: 'e1', languageTag: 'ar-EG'),
      );

      final notifier = c.read(voiceSelectionControllerProvider.notifier);
      await notifier.setLanguage('ar-SA');
      expect(
        store.value,
        const VoiceSelection(engine: 'e1', languageTag: 'ar-SA'),
      );
      // A new engine starts on the app language's default voice.
      await notifier.setEngine('e2');
      expect(store.value, const VoiceSelection(engine: 'e2'));
      expect(c.read(voiceSelectionControllerProvider), store.value);
    });

    test('an unreadable store keeps the default', () async {
      final c = ProviderContainer(
        overrides: <Override>[
          voiceSelectionStoreProvider.overrideWithValue(_FailingStore()),
        ],
      );
      addTearDown(c.dispose);
      c.read(voiceSelectionControllerProvider);
      await pumpEventQueue();
      expect(c.read(voiceSelectionControllerProvider), const VoiceSelection());
      await c
          .read(voiceSelectionControllerProvider.notifier)
          .setLanguage('en-GB');
      expect(
        c.read(voiceSelectionControllerProvider),
        const VoiceSelection(languageTag: 'en-GB'),
      );
    });
  });

  test('the device store round-trips under a swept azm. key', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    const store = SharedPreferencesVoiceSelectionStore();
    expect(await store.read(), isNull);
    await store.write(const VoiceSelection(engine: 'e', languageTag: 'en-NG'));
    expect(
      await store.read(),
      const VoiceSelection(engine: 'e', languageTag: 'en-NG'),
    );
    expect(SharedPreferencesVoiceSelectionStore.key, startsWith('azm.'));
  });

  group('DeviceVoiceCoach', () {
    const channel = MethodChannel('flutter_tts');
    late List<MethodCall> calls;

    setUp(() {
      calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            return 1;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    List<String> spoken() => <String>[
      for (final call in calls)
        if (call.method != 'awaitSpeakCompletion')
          '${call.method}:${call.arguments}',
    ];

    test(
      'switches to the chosen engine once and speaks the chosen voice',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        var selection = const VoiceSelection(
          engine: 'com.example.tts',
          languageTag: 'ar-EG',
        );
        final coach = DeviceVoiceCoach(selection: () => selection);

        coach.speak('one', languageTag: 'ar-SA');
        await pumpEventQueue();
        coach.speak('two', languageTag: 'en-US');
        await pumpEventQueue();
        expect(spoken(), <String>[
          'setEngine:com.example.tts',
          'setLanguage:ar-EG',
          'setVolume:1.0',
          'stop:null',
          'speak:one',
          'setLanguage:en-US',
          'stop:null',
          'speak:two',
        ]);

        calls.clear();
        selection = const VoiceSelection();
        coach.speak('three', languageTag: 'ar-SA');
        await pumpEventQueue();
        expect(spoken(), <String>[
          'setLanguage:ar-SA',
          'stop:null',
          'speak:three',
        ]);
      },
    );

    test('without a choice it never sets an engine', () async {
      final coach = DeviceVoiceCoach();
      coach.speak('one', languageTag: 'en-US');
      await pumpEventQueue();
      expect(spoken(), <String>[
        'setLanguage:en-US',
        'setVolume:1.0',
        'stop:null',
        'speak:one',
      ]);
    });

    test(
      'PF3: the voice slider is set before a line when it changed',
      () async {
        var volume = 0.5;
        final coach = DeviceVoiceCoach(volume: () => volume);
        coach.speak('one', languageTag: 'en-US');
        await pumpEventQueue();
        coach.speak('two', languageTag: 'en-US');
        await pumpEventQueue();
        volume = 2;
        coach.speak('three', languageTag: 'en-US');
        await pumpEventQueue();
        expect(spoken().where((call) => call.startsWith('setVolume')), <String>[
          'setVolume:0.5',
          'setVolume:1.0',
        ]);
      },
    );
  });
}

class _FailingStore implements VoiceSelectionStore {
  @override
  Future<VoiceSelection?> read() async => throw StateError('unreadable');

  @override
  Future<void> write(VoiceSelection selection) async =>
      throw StateError('unwritable');
}
