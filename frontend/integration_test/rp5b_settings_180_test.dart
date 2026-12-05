import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// RP5b on a device (awaiting DV3): the 1.8.0 Settings screens against the
/// contract mocks, in Arabic RTL and English LTR, with the phone's own TTS
/// engine, notification permission and `SharedPreferences`.
///
/// The `AZM-RP5B:SHOT` marks are for the host to take screenshots beside
/// the private design captures (p117, p121, p122, p123, p125, p126);
/// the pauses are not waits the flow needs. Run it on a fresh install so
/// the notification permission has not been asked (the primer shows).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const hold = Duration(seconds: 4);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, String name) async {
    // ignore: avoid_print
    print('AZM-RP5B:SHOT $name');
    await tester.pump(hold);
  }

  for (final locale in AzmLocales.supported) {
    final code = locale.languageCode;

    testWidgets('Settings, General, units, voice and reminders ($code)', (
      tester,
    ) async {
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
        ],
      );
      addTearDown(c.dispose);
      c.read(localeControllerProvider.notifier).select(locale);
      await c.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(container: c, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      c.read(routerProvider).go(AzmRoutes.profilePath);
      await tester.pumpAndSettle();
      await shot(tester, 'settings_$code');

      // p126: the phone's engine speaks the sample line.
      await tap(tester, find.byKey(const Key('settings-voice')));
      await shot(tester, 'voice_$code');
      await tap(tester, find.byKey(const Key('voice-test')));
      await tester.pump(const Duration(seconds: 3));
      await tester.pageBack();
      await tester.pumpAndSettle();

      // p121 and p125.
      await tap(tester, find.byKey(const Key('settings-general')));
      await shot(tester, 'general_$code');
      final keepOn = c.read(workoutSettingsControllerProvider).keepScreenOn;
      await tap(tester, find.byKey(const Key('settings-keep-screen-on')));
      expect(c.read(workoutSettingsControllerProvider).keepScreenOn, !keepOn);
      await tap(tester, find.byKey(const Key('settings-keep-screen-on')));
      await tap(tester, find.byKey(const Key('settings-units')));
      await shot(tester, 'units_$code');
      await tester.pageBack();
      await tester.pumpAndSettle();

      // p122 → p123: the primer, "Maybe later", then the card list.
      await tap(tester, find.byKey(const Key('settings-reminders')));
      if (find
          .byKey(const Key('reminder-explain-not-now'))
          .evaluate()
          .isNotEmpty) {
        await shot(tester, 'primer_$code');
        await tap(tester, find.byKey(const Key('reminder-explain-not-now')));
      }
      await shot(tester, 'reminders_$code');
      expect(find.byKey(const Key('reminders-add')), findsOneWidget);
    });
  }
}
