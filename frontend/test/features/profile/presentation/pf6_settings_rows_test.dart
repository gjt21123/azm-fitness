import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/profile/data/device_settings.dart';
import 'package:azm_app/features/profile/presentation/profile_screen.dart';
import 'package:azm_app/features/review/application/review_prompt_controller.dart';
import 'package:azm_app/features/review/data/review_gate.dart';
import 'package:azm_app/features/workout/application/voice_coach.dart';
import 'package:azm_app/features/workout/application/voice_selection.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/sound_preference_store.dart';
import 'package:azm_app/features/workout/data/workout_settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// PF6 (D-056 Q6; p117, p126, p127, p134): Settings' Suggest, Share, Rate
/// and Feedback rows, and Voice Options' engine, language and phone-TTS
/// rows, against fakes of the platform intents and the SR5 review gate.
void main() {
  late FakeDeviceSettings device;
  late FakeReviewGate review;
  late InMemoryVoiceSelectionStore voiceStore;
  late RecordingVoiceCoach voice;

  const google = TtsEngine(
    name: 'com.google.android.tts',
    label: 'Speech Services by Google',
  );
  const samsung = TtsEngine(
    name: 'com.samsung.SMT',
    label: 'Samsung text-to-speech',
  );

  ProviderContainer containerWith(Locale locale, {FakeDeviceSettings? fake}) {
    device =
        fake ??
        FakeDeviceSettings(
          engines: <TtsEngine>[google, samsung],
          defaultEngine: google.name,
          languages: <String>['en-US', 'ar-EG', 'tr-TR', 'ar-SA', 'en-NG'],
        );
    review = FakeReviewGate();
    voiceStore = InMemoryVoiceSelectionStore();
    voice = RecordingVoiceCoach();
    final container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(MockBackend()),
        deviceProfileStoreProvider.overrideWithValue(
          InMemoryDeviceProfileStore(),
        ),
        workoutSettingsStoreProvider.overrideWithValue(
          InMemoryWorkoutSettingsStore(),
        ),
        soundPreferenceStoreProvider.overrideWithValue(
          InMemorySoundPreferenceStore(),
        ),
        voiceCoachProvider.overrideWithValue(voice),
        deviceSettingsProvider.overrideWithValue(device),
        reviewGateProvider.overrideWithValue(review),
        voiceSelectionStoreProvider.overrideWithValue(voiceStore),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    return container;
  }

  Future<void> pumpSettings(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    await container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(AzmRoutes.profilePath);
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.dragUntilVisible(
      finder,
      find.byType(Scrollable).first,
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('Settings rows (p117, p134)', () {
    testWidgets('Feedback opens a mail to support with only a subject', (
      tester,
    ) async {
      final c = containerWith(AzmLocales.english);
      addTearDown(c.dispose);
      await pumpSettings(tester, c);

      await tapVisible(tester, find.byKey(const Key('settings-feedback')));
      expect(device.calls, <String>[
        'sendEmail:support@azm.app:AZM feedback (version 0.1)',
      ]);
      expect(find.byKey(const Key('settings-mail-fallback')), findsNothing);
    });

    testWidgets('Suggest a feature mails support, in Arabic RTL', (
      tester,
    ) async {
      final c = containerWith(AzmLocales.arabic);
      addTearDown(c.dispose);
      await pumpSettings(tester, c);

      final row = find.byKey(const Key('settings-suggest'));
      expect(find.text('اقترح ميزة جديدة'), findsOneWidget);
      expect(Directionality.of(tester.element(row)), TextDirection.rtl);
      // p117: between Voice and Language.
      expect(
        tester.getTopLeft(row).dy,
        greaterThan(
          tester.getTopLeft(find.byKey(const Key('settings-voice'))).dy,
        ),
      );
      expect(
        tester.getTopLeft(row).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const Key('settings-language'))).dy,
        ),
      );
      await tapVisible(tester, row);
      expect(device.calls, <String>[
        'sendEmail:support@azm.app:اقتراح ميزة لعزم (الإصدار 0.1)',
      ]);
    });

    testWidgets('without a mail app, a dialog shows the address and copies '
        'it', (tester) async {
      final c = containerWith(
        AzmLocales.english,
        fake: FakeDeviceSettings(opens: false),
      );
      addTearDown(c.dispose);
      final copied = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') copied.add(call.arguments);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await pumpSettings(tester, c);

      await tapVisible(tester, find.byKey(const Key('settings-feedback')));
      expect(find.byKey(const Key('settings-mail-fallback')), findsOneWidget);
      expect(
        find.text(
          'No mail app opened on this phone. You can write to us at '
          'support@azm.app.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('settings-mail-copy')));
      await tester.pumpAndSettle();
      expect(copied, <Object?>[
        <String, Object?>{'text': 'support@azm.app'},
      ]);
      expect(find.text('Address copied'), findsOneWidget);
      expect(find.byKey(const Key('settings-mail-fallback')), findsNothing);
    });

    testWidgets('Rate us asks the SR5 store review and opens nothing else', (
      tester,
    ) async {
      final c = containerWith(AzmLocales.english);
      addTearDown(c.dispose);
      await pumpSettings(tester, c);

      await tapVisible(tester, find.byKey(const Key('settings-rate')));
      expect(review.requestCount, 1);
      expect(device.calls, isEmpty);
    });

    testWidgets('Rate us opens the store page when the review is '
        'unavailable, and says so when that fails too', (tester) async {
      final c = containerWith(AzmLocales.english);
      addTearDown(c.dispose);
      await pumpSettings(tester, c);
      review.available = false;

      await tapVisible(tester, find.byKey(const Key('settings-rate')));
      expect(review.requestCount, 0);
      expect(device.calls, <String>['openStoreListing']);
      expect(find.text("Rating isn't available on this phone."), findsNothing);

      review
        ..available = true
        ..failure = StateError('no store');
      device.opens = false;
      await tapVisible(tester, find.byKey(const Key('settings-rate')));
      expect(device.calls.last, 'openStoreListing');
      expect(
        find.text("Rating isn't available on this phone."),
        findsOneWidget,
      );
    });

    testWidgets('Share hands a line and the store link to the share sheet', (
      tester,
    ) async {
      final c = containerWith(AzmLocales.english);
      addTearDown(c.dispose);
      await pumpSettings(tester, c);

      await tapVisible(tester, find.byKey(const Key('settings-share')));
      expect(device.calls, <String>[
        'share:I work out at home with AZM. Try it: $azmStoreLinkPlaceholder',
      ]);

      device.opens = false;
      await tapVisible(tester, find.byKey(const Key('settings-share')));
      expect(find.text("Sharing isn't available right now."), findsOneWidget);
    });
  });

  group('Voice Options (p126, p127)', () {
    Future<void> openVoice(WidgetTester tester, ProviderContainer c) async {
      await pumpSettings(tester, c);
      await tapVisible(tester, find.byKey(const Key('settings-voice')));
    }

    testWidgets("the rows follow p126's order and name the default engine", (
      tester,
    ) async {
      final c = containerWith(AzmLocales.english);
      addTearDown(c.dispose);
      await openVoice(tester, c);

      final order = <String>[
        'voice-test',
        'voice-engine',
        'voice-engine-download',
        'voice-language',
        'voice-data',
        'voice-phone-settings',
        'voice-sound-options',
      ];
      final tops = <double>[
        for (final key in order) tester.getTopLeft(find.byKey(Key(key))).dy,
      ];
      expect(tops, orderedEquals(List<double>.of(tops)..sort()));
      expect(find.text('Speech Services by Google'), findsOneWidget);
      expect(find.text('English, as the app'), findsOneWidget);
    });

    testWidgets('Choose engine stores the pick and resets the voice', (
      tester,
    ) async {
      final c = containerWith(AzmLocales.english);
      addTearDown(c.dispose);
      voiceStore.value = const VoiceSelection(languageTag: 'en-NG');
      await openVoice(tester, c);
      expect(find.text('English - NG'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('voice-engine')));
      expect(find.byKey(const Key('voice-engine-dialog')), findsOneWidget);
      expect(
        tester
            .widget<RadioGroup<String>>(find.byType(RadioGroup<String>))
            .groupValue,
        google.name,
      );
      await tester.tap(find.byKey(Key('voice-engine-${samsung.name}')));
      await tester.pumpAndSettle();

      expect(voiceStore.value, VoiceSelection(engine: samsung.name));
      expect(find.text('Samsung text-to-speech'), findsOneWidget);
      expect(find.text('English, as the app'), findsOneWidget);
    });

    testWidgets('the engine list has empty and error states', (tester) async {
      final fake = FakeDeviceSettings(failure: StateError('channel'));
      final c = containerWith(AzmLocales.english, fake: fake);
      addTearDown(c.dispose);
      await openVoice(tester, c);
      expect(find.text('Phone default'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('voice-engine')));
      expect(find.byKey(const Key('voice-engine-error')), findsOneWidget);
      fake.failure = null;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('voice-engine-empty')), findsOneWidget);
      expect(
        find.text(
          'No voice engine is installed. Download one, then come back.',
        ),
        findsOneWidget,
      );
    });

    testWidgets("Voice language lists only the app language's voices and "
        'stores the pick (Arabic RTL)', (tester) async {
      final c = containerWith(AzmLocales.arabic);
      addTearDown(c.dispose);
      await openVoice(tester, c);

      await tapVisible(tester, find.byKey(const Key('voice-language')));
      expect(find.byKey(const Key('voice-language-dialog')), findsOneWidget);
      expect(device.calls, contains('ttsLanguages:null'));
      expect(find.byKey(const Key('voice-language-ar-EG')), findsOneWidget);
      expect(find.byKey(const Key('voice-language-ar-SA')), findsOneWidget);
      expect(find.byKey(const Key('voice-language-en-US')), findsNothing);
      expect(find.byKey(const Key('voice-language-tr-TR')), findsNothing);
      expect(
        Directionality.of(tester.element(find.text('العربية - EG'))),
        TextDirection.rtl,
      );

      await tester.tap(find.byKey(const Key('voice-language-ar-EG')));
      await tester.pumpAndSettle();
      expect(voiceStore.value, const VoiceSelection(languageTag: 'ar-EG'));
      expect(find.text('العربية - EG'), findsOneWidget);

      await tapVisible(tester, find.byKey(const Key('voice-language')));
      await tester.tap(find.byKey(const Key('voice-language-app')));
      await tester.pumpAndSettle();
      expect(voiceStore.value, const VoiceSelection());
      expect(find.text('العربية، مثل التطبيق'), findsOneWidget);
    });

    testWidgets('the language list has empty and error states', (tester) async {
      final fake = FakeDeviceSettings(languages: <String>['tr-TR']);
      final c = containerWith(AzmLocales.english, fake: fake);
      addTearDown(c.dispose);
      await openVoice(tester, c);

      await tapVisible(tester, find.byKey(const Key('voice-language')));
      expect(find.byKey(const Key('voice-language-empty')), findsOneWidget);
      expect(find.byKey(const Key('voice-language-app')), findsOneWidget);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();

      fake.failure = StateError('channel');
      await tapVisible(tester, find.byKey(const Key('voice-language')));
      expect(find.byKey(const Key('voice-language-error')), findsOneWidget);
    });

    testWidgets('the engine download, voice data and phone settings rows '
        'open their intents, with a note when the phone has none', (
      tester,
    ) async {
      final c = containerWith(AzmLocales.english);
      addTearDown(c.dispose);
      await openVoice(tester, c);

      await tapVisible(tester, find.byKey(const Key('voice-engine-download')));
      await tapVisible(tester, find.byKey(const Key('voice-data')));
      await tapVisible(tester, find.byKey(const Key('voice-phone-settings')));
      expect(
        device.calls,
        containsAllInOrder(<String>[
          'findTtsEngines',
          'installTtsData:null',
          'openTtsSettings',
        ]),
      );
      expect(find.text('This phone has no screen for that.'), findsNothing);

      device.opens = false;
      await tapVisible(tester, find.byKey(const Key('voice-phone-settings')));
      expect(find.text('This phone has no screen for that.'), findsOneWidget);
    });

    testWidgets('"Test voice" still speaks in the app language', (
      tester,
    ) async {
      final c = containerWith(AzmLocales.english);
      addTearDown(c.dispose);
      await openVoice(tester, c);

      await tapVisible(tester, find.byKey(const Key('voice-test')));
      expect(voice.languages, <String>['en-US']);
    });
  });
}
