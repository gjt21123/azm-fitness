import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/state/unit_system.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/core/ui/azm_list_row.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/profile/presentation/profile_dialogs.dart';
import 'package:azm_app/features/profile/presentation/profile_screen.dart';
import 'package:azm_app/features/workout/application/voice_coach.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/sound_preference_store.dart';
import 'package:azm_app/features/workout/data/workout_settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// UI-15: the Settings tab, rebuilt to the reference (RP5: d077, d078,
/// d086b; RP5b: 1.8.0 p117, p121, p125, p126), and its sub-screens (SET-03/05/07/08/11/12/13, TRN-02), in both
/// locales.
void main() {
  late InMemoryDeviceProfileStore deviceStore;
  late InMemoryWorkoutSettingsStore settingsStore;
  late RecordingVoiceCoach voice;

  ProviderContainer containerWith(
    MockBackend backend, {
    Locale? locale,
    LocaleStore? localeStore,
  }) {
    deviceStore = InMemoryDeviceProfileStore();
    settingsStore = InMemoryWorkoutSettingsStore();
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
        mockBackendProvider.overrideWithValue(backend),
        localeStoreProvider.overrideWithValue(
          localeStore ?? InMemoryLocaleStore(),
        ),
        deviceProfileStoreProvider.overrideWithValue(deviceStore),
        workoutSettingsStoreProvider.overrideWithValue(settingsStore),
        soundPreferenceStoreProvider.overrideWithValue(
          InMemorySoundPreferenceStore(),
        ),
        voiceCoachProvider.overrideWithValue(voice),
      ],
    );
    if (locale != null) {
      container.read(localeControllerProvider.notifier).select(locale);
    }
    return container;
  }

  Future<void> pumpProfile(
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

  /// [ListView] only builds elements near the viewport, so a plain
  /// `ensureVisible` cannot find a row far below the fold (it has no
  /// element yet to scroll to). Nudge the scrollable down first, a bounded
  /// number of times, until the target actually exists.
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    for (
      var attempt = 0;
      attempt < 10 && finder.evaluate().isEmpty;
      attempt++
    ) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
      await tester.pump();
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openGeneral(WidgetTester tester) async {
    await tapVisible(tester, find.byKey(const Key('settings-general')));
    expect(find.byKey(const Key('general-settings-list')), findsOneWidget);
  }

  testWidgets('the tab shows the 1.8.0 list: account line, workout, '
      'general, voice, suggest, language, then share, rate, feedback, '
      'privacy, about, version (English)', (tester) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpProfile(tester, container);

    expect(find.text('SETTINGS'), findsOneWidget);
    expect(find.text('Sara'), findsOneWidget);
    expect(find.textContaining('Mock'), findsWidgets);
    expect(find.text('Workout settings'), findsOneWidget);
    expect(find.text('General settings'), findsOneWidget);
    expect(find.text('Voice options (TTS)'), findsOneWidget);
    expect(find.text('Suggest a feature'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    // RP5b (p117): Gender and Birth year left the main list (RP3b).
    expect(find.byKey(const Key('settings-gender')), findsNothing);
    expect(find.byKey(const Key('settings-birth-year')), findsNothing);
    // D-044: no Premium pill, no "Remove Ads".
    expect(find.textContaining('PREMIUM'), findsNothing);
    expect(find.textContaining('Ads'), findsNothing);
    await tapVisible(tester, find.text('Version 0.1'));
    // PF6 (p117): the second group opens with Share, Rate us, Feedback.
    expect(find.text('Share AZM with friends'), findsOneWidget);
    expect(find.text('Rate AZM'), findsOneWidget);
    expect(find.text('Send feedback'), findsOneWidget);
    expect(find.text('Privacy & your data'), findsOneWidget);
    expect(find.text('About AZM'), findsOneWidget);
  });

  testWidgets('the main rows carry the 1.8.0 tile colours (p117)', (
    tester,
  ) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpProfile(tester, container);

    Color? tileOf(String key) =>
        tester.widget<AzmListRow>(find.byKey(Key(key))).iconTileColor;
    expect(tileOf('settings-workout'), const Color(0xFF67AD5B));
    expect(tileOf('settings-general'), const Color(0xFF4995ED));
    expect(tileOf('settings-voice'), const Color(0xFFF2A33A));
    expect(tileOf('settings-suggest'), const Color(0xFF58C0D6));
    expect(tileOf('settings-language'), const Color(0xFF613CB0));
    expect(tileOf('settings-share'), const Color(0xFF667C89));
    expect(tileOf('settings-rate'), const Color(0xFF667C89));
    expect(tileOf('settings-feedback'), const Color(0xFF667C89));
    expect(tileOf('settings-privacy'), const Color(0xFF667C89));
    final rows = <String>[
      'settings-workout',
      'settings-general',
      'settings-voice',
      'settings-suggest',
      'settings-language',
      'settings-share',
      'settings-rate',
      'settings-feedback',
      'settings-privacy',
    ].map((key) => tester.getTopLeft(find.byKey(Key(key))).dy).toList();
    expect(rows, orderedEquals(List<double>.of(rows)..sort()));
    expect(
      tester.getSize(find.byKey(const Key('settings-general'))).height,
      AzmTokens.listRowHeight,
    );
  });

  testWidgets('the tab renders in Arabic RTL and names the active language', (
    tester,
  ) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.arabic);
    addTearDown(container.dispose);
    await pumpProfile(tester, container);

    expect(find.text('الإعدادات'), findsWidgets);
    expect(find.text('العربية'), findsOneWidget);
    expect(find.text('خيارات الصوت (TTS)'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('الإعدادات العامة'))),
      TextDirection.rtl,
    );
    // RTL: the tile sits at the right edge, as in p117.
    final width = tester.getSize(find.byType(MaterialApp)).width;
    final tile = find.descendant(
      of: find.byKey(const Key('settings-general')),
      matching: find.byIcon(Icons.settings),
    );
    expect(tester.getCenter(tile).dx, greaterThan(width / 2));
  });

  testWidgets('General Settings holds the p121 rows, then the weekly goal '
      'and theme, and "back" returns to Settings', (tester) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpProfile(tester, container);
    await openGeneral(tester);

    expect(find.byKey(const Key('settings-reminders')), findsOneWidget);
    expect(find.text('Metric & Imperial Units'), findsOneWidget);
    expect(find.text('Keep the screen on all the time'), findsOneWidget);
    expect(find.byKey(const Key('settings-privacy-policy')), findsOneWidget);
    expect(find.text('Manage account'), findsOneWidget);
    expect(find.text('3 days'), findsOneWidget);
    // RP5b: the cue tones moved to Voice Options → Sound options.
    expect(find.byKey(const Key('settings-sounds')), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('SETTINGS'), findsOneWidget);
  });

  testWidgets('"Keep the screen on" drives the player\'s setting (p121)', (
    tester,
  ) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpProfile(tester, container);
    await openGeneral(tester);

    final keepOn = find.byKey(const Key('settings-keep-screen-on'));
    final before = container.read(workoutSettingsControllerProvider);
    expect(tester.widget<Switch>(keepOn).value, before.keepScreenOn);
    await tapVisible(tester, keepOn);
    expect(
      container.read(workoutSettingsControllerProvider).keepScreenOn,
      !before.keepScreenOn,
    );
    expect(settingsStore.value?.keepScreenOn, !before.keepScreenOn);
  });

  testWidgets('"Manage account" opens the account screen', (tester) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpProfile(tester, container);
    await openGeneral(tester);

    await tapVisible(tester, find.byKey(const Key('settings-manage-account')));
    expect(find.text('Manage data and delete account'), findsOneWidget);
  });

  testWidgets('the units page (p125) drives the unit system every screen '
      'reads (SR2), weight and height together', (tester) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpProfile(tester, container);
    await openGeneral(tester);
    expect(container.read(unitSystemProvider), UnitSystem.metric);

    await tapVisible(tester, find.byKey(const Key('settings-units')));
    expect(find.text('Weight unit'), findsOneWidget);
    expect(find.text('kg'), findsOneWidget);
    expect(find.text('Height unit'), findsOneWidget);
    expect(find.text('cm'), findsOneWidget);
    expect(find.text('Weight and height change together.'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('settings-units-weight')));
    await tapVisible(tester, find.byKey(const Key('settings-units-imperial')));
    expect(container.read(unitSystemProvider), UnitSystem.imperial);
    expect(find.text('lb'), findsOneWidget);
    expect(find.text('ft, in'), findsOneWidget);

    await tapVisible(tester, find.byKey(const Key('settings-units-height')));
    await tapVisible(tester, find.byKey(const Key('settings-units-metric')));
    expect(container.read(unitSystemProvider), UnitSystem.metric);
    expect(find.text('kg'), findsOneWidget);
  });

  group('Voice Options (TTS), p126', () {
    testWidgets('the device engine is the one, selected choice; no human '
        'voice (RP5b-D03)', (tester) async {
      final container = containerWith(
        MockBackend(),
        locale: AzmLocales.english,
      );
      addTearDown(container.dispose);
      await pumpProfile(tester, container);
      await tapVisible(tester, find.byKey(const Key('settings-voice')));

      expect(find.text('Voice options (TTS)'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(const Key('voice-engine-device'))),
        isSemantics(
          label: 'Device TTS engine',
          isSelected: true,
          isInMutuallyExclusiveGroup: true,
        ),
      );
      expect(find.textContaining('Human'), findsNothing);
      expect(find.text('English, as the app'), findsOneWidget);
      await tester.dragUntilVisible(
        find.byKey(const Key('voice-device-note')),
        find.byType(Scrollable).first,
        const Offset(0, -200),
      );
      expect(find.byKey(const Key('voice-device-note')), findsOneWidget);
    });

    testWidgets('"Test voice" speaks one line in the app language', (
      tester,
    ) async {
      final container = containerWith(MockBackend(), locale: AzmLocales.arabic);
      addTearDown(container.dispose);
      await pumpProfile(tester, container);
      await tapVisible(tester, find.byKey(const Key('settings-voice')));

      await tapVisible(tester, find.byKey(const Key('voice-test')));
      expect(voice.spoken, <String>['استعد. التمرين التالي، ثلاثون ثانية.']);
      expect(voice.languages, <String>['ar-SA']);
      expect(
        Directionality.of(tester.element(find.text('اختبار الصوت'))),
        TextDirection.rtl,
      );
    });

    testWidgets('"Sound options" opens RP3\'s voice-guide and sound dialog', (
      tester,
    ) async {
      final container = containerWith(
        MockBackend(),
        locale: AzmLocales.english,
      );
      addTearDown(container.dispose);
      await pumpProfile(tester, container);
      await tapVisible(tester, find.byKey(const Key('settings-voice')));

      await tapVisible(tester, find.byKey(const Key('voice-sound-options')));
      expect(find.text('Voice guide'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('sound-options-ok')));
      expect(find.byKey(const Key('voice-options')), findsOneWidget);
    });
  });

  group('device-only profile editors (RP3b shows them in p118)', () {
    Future<WidgetRef> settingsRef(WidgetTester tester) async =>
        tester.element(find.byType(ProfileScreen)) as WidgetRef;

    testWidgets('gender is chosen in its dialog and kept on the device (F23)', (
      tester,
    ) async {
      final container = containerWith(
        MockBackend(),
        locale: AzmLocales.english,
      );
      addTearDown(container.dispose);
      await pumpProfile(tester, container);
      final ref = await settingsRef(tester);

      unawaited(
        editDeviceGender(tester.element(find.byType(ProfileScreen)), ref),
      );
      await tester.pumpAndSettle();
      expect(find.text('Saved on this phone only.'), findsOneWidget);
      await tapVisible(tester, find.byKey(const Key('settings-gender-female')));
      await tapVisible(tester, find.byKey(const Key('settings-dialog-set')));

      final userId = container.read(sessionControllerProvider).profile!.userId;
      expect(deviceStore.entries[userId]!.gender, AzmGender.female);
      expect(
        container.read(deviceProfileControllerProvider).gender,
        AzmGender.female,
      );
    });

    testWidgets('the birth year stops at 18 years ago (D-041) and is kept on '
        'the device', (tester) async {
      final container = containerWith(
        MockBackend(),
        locale: AzmLocales.english,
      );
      addTearDown(container.dispose);
      await pumpProfile(tester, container);
      final (_, latest) = DeviceProfile.birthYearRange(DateTime.now());
      final ref = await settingsRef(tester);

      unawaited(
        editDeviceBirthYear(tester.element(find.byType(ProfileScreen)), ref),
      );
      await tester.pumpAndSettle();
      for (var tap = 0; tap < 15; tap++) {
        await tester.tap(find.byKey(const Key('settings-birth-year-later')));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('$latest'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const Key('settings-birth-year-later')),
            )
            .onPressed,
        isNull,
      );
      await tapVisible(tester, find.byKey(const Key('settings-dialog-set')));

      final userId = container.read(sessionControllerProvider).profile!.userId;
      expect(deviceStore.entries[userId]!.birthYear, latest);
    });

    testWidgets('a stored profile is restored for its user and preselected', (
      tester,
    ) async {
      final container = containerWith(
        MockBackend(),
        locale: AzmLocales.english,
      );
      addTearDown(container.dispose);
      await container.read(sessionControllerProvider.notifier).signIn();
      final userId = container.read(sessionControllerProvider).profile!.userId;
      deviceStore.entries[userId] = const DeviceProfile(
        gender: AzmGender.male,
        birthYear: 1990,
      );
      await pumpProfile(tester, container);

      expect(container.read(deviceProfileControllerProvider).birthYear, 1990);
      unawaited(
        editDeviceBirthYear(
          tester.element(find.byType(ProfileScreen)),
          await settingsRef(tester),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1990'), findsOneWidget);
    });
  });

  test('the device profile key is inside the account-deletion sweep', () {
    expect(SharedPreferencesDeviceProfileStore.keyPrefix, startsWith('azm.'));
    final json = const DeviceProfile(
      gender: AzmGender.female,
      birthYear: 1988,
      focusAreas: <AzmFocusArea>{AzmFocusArea.abs},
      activityLevel: AzmActivityLevel.veryActive,
      firstDayOfWeek: DateTime.saturday,
      weightKg: 61.5,
      heightCm: 165,
    ).toJson();
    final back = DeviceProfile.fromJson(json);
    expect(back.gender, AzmGender.female);
    expect(back.birthYear, 1988);
    expect(back.focusAreas, <AzmFocusArea>{AzmFocusArea.abs});
    expect(back.activityLevel, AzmActivityLevel.veryActive);
    expect(back.firstDayOfWeek, DateTime.saturday);
    expect(back.weightKg, 61.5);
    expect(back.heightCm, 165);
  });

  testWidgets('the language choice is written to the store (SR2)', (
    tester,
  ) async {
    final store = InMemoryLocaleStore();
    final container = containerWith(
      MockBackend(),
      locale: AzmLocales.english,
      localeStore: store,
    );
    addTearDown(container.dispose);
    await pumpProfile(tester, container);

    await tapVisible(tester, find.text('Language'));
    // PF5 (p128): a tap on the radio row applies the language.
    await tapVisible(tester, find.text('العربية'));

    expect(container.read(localeControllerProvider), AzmLocales.arabic);
    expect(store.value, AzmLocales.arabic);
  });

  testWidgets('the unit system is metric while signed out (SR2)', (
    tester,
  ) async {
    final container = containerWith(MockBackend());
    addTearDown(container.dispose);
    expect(container.read(unitSystemProvider), UnitSystem.metric);
  });

  testWidgets('the weekly goal screen edits training_days_per_week', (
    tester,
  ) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpProfile(tester, container);
    await openGeneral(tester);

    await tapVisible(tester, find.text('Weekly goal'));
    expect(
      find.text(
        'Choose how many days you want to train each week. '
        'You can change this later.',
      ),
      findsOneWidget,
    );

    await tapVisible(tester, find.widgetWithText(ChoiceChip, '5 days'));
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Save goal'));

    expect(
      container.read(sessionControllerProvider).profile!.trainingDaysPerWeek,
      5,
    );
    expect(find.text('5 days'), findsOneWidget);
  });

  testWidgets('the language screen switches the active locale', (tester) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpProfile(tester, container);

    await tapVisible(tester, find.text('Language'));
    // PF5 (p128): a tap on the radio row applies the language.
    await tapVisible(tester, find.text('العربية'));

    expect(container.read(localeControllerProvider), AzmLocales.arabic);
  });

  testWidgets('the account screen has no guest mode or social sign-in (D-001/'
      'D-015/D-019) and links to the deletion request', (tester) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpProfile(tester, container);

    await tapVisible(tester, find.text('Sara'));

    expect(find.textContaining('Google'), findsNothing);
    expect(find.textContaining('Apple'), findsNothing);
    expect(find.text('Manage data and delete account'), findsOneWidget);

    await tapVisible(tester, find.text('Manage data and delete account'));

    // SB2: the in-app deletion flow, with the support email kept as help.
    expect(find.text('Delete account'), findsWidgets);
    expect(find.text('Delete my account'), findsOneWidget);
    expect(find.textContaining('support@azm.app'), findsOneWidget);
  });

  testWidgets('the privacy & terms screen lists the onboarding legal copy', (
    tester,
  ) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpProfile(tester, container);

    await tapVisible(tester, find.text('Privacy & your data'));

    expect(find.text('Terms of use'), findsOneWidget);
    expect(find.text('Privacy policy'), findsOneWidget);
    expect(find.text('Health notice'), findsOneWidget);

    await tapVisible(tester, find.text('Privacy policy'));
    expect(
      find.text('How we collect, use and protect your data.'),
      findsOneWidget,
    );
  });

  testWidgets('the about screen shows version, support and licenses', (
    tester,
  ) async {
    final container = containerWith(MockBackend(), locale: AzmLocales.english);
    addTearDown(container.dispose);
    await pumpProfile(tester, container);

    await tapVisible(tester, find.text('About AZM'));

    expect(find.text('0.1'), findsOneWidget);
    expect(find.text('support@azm.app'), findsOneWidget);
    expect(find.text('Licenses'), findsOneWidget);
  });
}
