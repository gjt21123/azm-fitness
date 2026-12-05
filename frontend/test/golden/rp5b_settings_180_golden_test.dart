import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/profile/data/device_settings.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:azm_app/features/workout/application/voice_coach.dart';
import 'package:azm_app/features/workout/application/voice_selection.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/workout_settings_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/reminder_test_support.dart';

/// RP5b (D-048): the 1.8.0 Settings screens beside
/// the private design captures at the reference phone's 1264 × 2736
/// px and density 476, in Arabic RTL and English LTR: the main list
/// (p117/p134), General Settings (p121/p136), units (p125), Voice Options
/// (p126) with PF6's engine and phone-TTS rows, the voice-language dialog
/// (p127, PF6), the reminder card list (p123) and the notification primer
/// (p122). PF6 adds Suggest, Share, Rate us and Feedback to the main list.
/// Rendered on Windows (flutter.yml golden policy).
void main() {
  setUpAll(loadAzmGoldenFonts);

  ProviderContainer container(
    Locale locale, {
    InMemoryReminderStore? reminders,
    FakeReminderScheduler? scheduler,
  }) {
    final c = ProviderContainer(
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
        voiceCoachProvider.overrideWithValue(RecordingVoiceCoach()),
        // PF6: a phone with two engines and three voices per language.
        deviceSettingsProvider.overrideWithValue(
          FakeDeviceSettings(
            engines: const <TtsEngine>[
              TtsEngine(
                name: 'com.google.android.tts',
                label: 'Speech Services by Google',
              ),
              TtsEngine(name: 'com.example.tts', label: 'Example TTS'),
            ],
            defaultEngine: 'com.google.android.tts',
            languages: const <String>[
              'ar-SA',
              'ar-EG',
              'ar-AE',
              'en-US',
              'en-GB',
              'en-NG',
            ],
          ),
        ),
        voiceSelectionStoreProvider.overrideWithValue(
          InMemoryVoiceSelectionStore(),
        ),
        ...reminderOverrides(
          store: reminders ?? InMemoryReminderStore(),
          scheduler: scheduler ?? FakeReminderScheduler(enabled: true),
        ),
      ],
    );
    c.read(localeControllerProvider.notifier).select(locale);
    return c;
  }

  Future<void> pumpAt(
    WidgetTester tester,
    ProviderContainer c,
    String location,
  ) async {
    tester.view.physicalSize = const Size(1264, 2736);
    tester.view.devicePixelRatio = 476 / 160;
    addTearDown(tester.view.reset);
    await c.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    c.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  String oneReminder() => storedReminders(<Reminder>[
    Reminder(
      id: 'r1',
      minuteOfDay: 21 * 60,
      weekdays: <int>[1, 2, 3, 4, 5, 6, 7],
    ),
    Reminder(id: 'r2', minuteOfDay: 7 * 60, weekdays: <int>[6, 1, 3]),
  ], permissionAsked: true);

  for (final (locale, label) in <(Locale, String)>[
    (AzmLocales.arabic, 'ar'),
    (AzmLocales.english, 'en'),
  ]) {
    Future<void> shot(WidgetTester tester, String name) => expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/rp5b_${name}_$label.png'),
    );

    testWidgets('settings tab, p117 ($label)', (tester) async {
      final c = container(locale);
      addTearDown(c.dispose);
      await pumpAt(tester, c, AzmRoutes.profilePath);
      await shot(tester, 'settings');
    });

    testWidgets('general settings, p121 ($label)', (tester) async {
      final c = container(locale);
      addTearDown(c.dispose);
      await pumpAt(tester, c, AzmRoutes.profilePath);
      await tapKey(tester, 'settings-general');
      await shot(tester, 'general');
    });

    testWidgets('units, p125 ($label)', (tester) async {
      final c = container(locale);
      addTearDown(c.dispose);
      await pumpAt(tester, c, AzmRoutes.profilePath);
      await tapKey(tester, 'settings-general');
      await tapKey(tester, 'settings-units');
      await shot(tester, 'units');
    });

    testWidgets('voice options, p126 ($label)', (tester) async {
      final c = container(locale);
      addTearDown(c.dispose);
      await pumpAt(tester, c, AzmRoutes.profilePath);
      await tapKey(tester, 'settings-voice');
      await shot(tester, 'voice');
    });

    testWidgets('voice language dialog, p127 ($label)', (tester) async {
      final c = container(locale);
      addTearDown(c.dispose);
      await pumpAt(tester, c, AzmRoutes.profilePath);
      await tapKey(tester, 'settings-voice');
      await tapKey(tester, 'voice-language');
      await shot(tester, 'voice_language');
    });

    testWidgets('reminder cards, p123 ($label)', (tester) async {
      final c = container(
        locale,
        reminders: InMemoryReminderStore(oneReminder()),
      );
      addTearDown(c.dispose);
      await pumpAt(tester, c, AzmRoutes.remindersFullPath);
      await shot(tester, 'reminders');
    });

    testWidgets('notification primer, p122 ($label)', (tester) async {
      final c = container(locale, scheduler: FakeReminderScheduler());
      addTearDown(c.dispose);
      await pumpAt(tester, c, AzmRoutes.remindersFullPath);
      await shot(tester, 'primer');
    });
  }
}
