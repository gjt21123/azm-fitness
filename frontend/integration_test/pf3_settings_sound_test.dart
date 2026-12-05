import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/voice_coach.dart';
import 'package:azm_app/features/workout/application/workout_feedback.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/workout_settings_store.dart';
import 'package:azm_app/features/workout/domain/workout_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// PF3 on the device (awaiting device: DV3): the sound options on the real
/// SharedPreferences store and the real tone and TTS plugins, contract
/// mocks, in Arabic RTL.
///
///   flutter test integration_test/pf3_settings_sound_test.dart -d DEVICE
///
/// Workout settings shows the reference rows; "Mute" is stored and keeps
/// the switches; the effects slider at its lowest is stored; then one tone
/// and one voice line play at a set volume without an error. Loudness by
/// ear is the handoff's manual device step.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const settingsStore = SharedPreferencesWorkoutSettingsStore();

  testWidgets('PF3: sound options and Workout settings on the device', (
    tester,
  ) async {
    await settingsStore.write(const WorkoutSettings());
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
      ],
    );
    addTearDown(container.dispose);
    container.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
    await container.read(sessionControllerProvider.notifier).signIn();

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(AzmRoutes.profilePath);
    await tester.pumpAndSettle();
    await tapReliably(
      tester,
      find.byKey(const Key('settings-workout')),
      until: () =>
          find.byKey(const Key('workout-settings')).evaluate().isNotEmpty,
    );
    expect(
      find.byKey(const Key('workout-settings-restart-progress')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('workout-settings-music')), findsOneWidget);
    mark('PF3-ROWS');

    await tapReliably(
      tester,
      find.byKey(const Key('workout-settings-sound')),
      until: () =>
          find.byKey(const Key('sound-options-sheet')).evaluate().isNotEmpty,
    );
    await tapReliably(
      tester,
      find.byKey(const Key('sound-mute-switch')),
      until: () => container.read(workoutSettingsControllerProvider).muteAll,
    );
    var stored = await settingsStore.read();
    expect(stored?.muteAll, isTrue, reason: 'on the device');
    expect(stored?.voiceEnabled, isTrue, reason: 'the switch is kept');
    await tapReliably(
      tester,
      find.byKey(const Key('sound-mute-switch')),
      until: () => !container.read(workoutSettingsControllerProvider).muteAll,
    );
    await container
        .read(workoutSettingsControllerProvider.notifier)
        .setEffectsVolume(0.2);
    stored = await settingsStore.read();
    expect(stored?.effectsVolume, 0.2);
    mark('PF3-MUTE ${stored?.muteAll} ${stored?.effectsVolume}');

    // One tone and one line at a set volume on the real plugins.
    final player = DeviceWorkoutCuePlayer((_) => 0.2);
    player.prepare();
    await tester.pump(const Duration(milliseconds: 500));
    player.play(WorkoutCue.go);
    await tester.pump(const Duration(seconds: 1));
    player.dispose();
    final coach = DeviceVoiceCoach(volume: () => 0.5);
    coach.speak('مرحبا', languageTag: 'ar-SA');
    await tester.pump(const Duration(seconds: 2));
    coach.stop();
    expect(tester.takeException(), isNull);
    mark('PF3-AUDIO');

    await settingsStore.write(const WorkoutSettings());
    await tapReliably(
      tester,
      find.byKey(const Key('sound-options-ok')),
      until: () =>
          find.byKey(const Key('sound-options-sheet')).evaluate().isEmpty,
    );
  });
}
