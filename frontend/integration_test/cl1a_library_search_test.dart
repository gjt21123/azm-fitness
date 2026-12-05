import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// CL1a on the device, on contract mocks (RFC-0009 §I): the custom-workout
/// add sheet finds an exercise by an alias with diacritics, marks per-side
/// targets, and the filter's leg tile reads the stored area, in Arabic RTL
/// and English LTR. The live leg against development (344 library entries,
/// Arabic `search_text`) is the coordinator's follow-up (DV3).
///
///   flutter test integration_test/cl1a_library_search_test.dart -d DEVICE
///
/// Each `SHOT <name>` line is followed by a hold so the host can take an
/// `adb exec-out screencap` of that screen.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const hold = Duration(seconds: 5);

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    mark('SHOT $name');
    await tester.pump(hold);
  }

  final deadBug = CustomWorkoutFixtures.exerciseIdOf('dead-bug')!;
  final squat = CustomWorkoutFixtures.exerciseIdOf('bodyweight-squat')!;

  for (final locale in AzmLocales.supported) {
    final code = locale.languageCode;

    testWidgets('CL1a library search, per side and stored area ($code)', (
      tester,
    ) async {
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
      container.read(localeControllerProvider.notifier).select(locale);
      await container.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      container.read(routerProvider).go(AzmRoutes.customWorkoutEditLocation());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-add-sheet')), findsOneWidget);

      final search = find.byKey(const Key('custom-add-search'));
      await tester.enterText(
        search,
        code == 'ar' ? 'الحَشَرة الميتة' : 'deadbug',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(Key('custom-add-per-side-$deadBug')), findsWidgets);
      await shot(tester, 'cl1a_per_side_$code');

      await tester.enterText(search, code == 'ar' ? 'قُرْفُصاء' : 'air squat');
      await tester.pumpAndSettle();
      expect(find.byKey(Key('custom-add-all-$squat')), findsOneWidget);
      await shot(tester, 'cl1a_alias_$code');

      await tester.enterText(search, '');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('custom-add-filter')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('custom-filter-area-legs')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-filter-count')), findsOneWidget);
      await shot(tester, 'cl1a_filter_legs_$code');
    });
  }
}
