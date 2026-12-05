import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/custom_workouts/application/custom_workouts_controller.dart';
import 'package:azm_app/features/custom_workouts/data/custom_workouts_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// CW1b-1 on the device (awaiting device: DV3): create, edit and delete a
/// custom workout on the real SharedPreferences store and the contract mock,
/// in Arabic RTL; the list is read back offline by a second container (an
/// app restart with no network).
///
///   flutter test integration_test/cw1b_custom_workouts_test.dart -d DEVICE
///
/// RFC-0008 §G's run test (create → run offline → force-stop → replay →
/// history) is `cw1b2_custom_run_test.dart` (CW1b-2).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const store = SharedPreferencesCustomWorkoutsStore();
  final squat = CustomWorkoutFixtures.exerciseIdOf('bodyweight-squat')!;
  final plank = CustomWorkoutFixtures.exerciseIdOf('plank')!;

  ProviderContainer containerOn(MockBackend backend) {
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
      ],
    );
    container.read(localeControllerProvider.notifier).select(AzmLocales.arabic);
    return container;
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> pump(WidgetTester tester, ProviderContainer container) async {
    await container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(AzmRoutes.customWorkoutsPath);
    await tester.pumpAndSettle();
  }

  testWidgets('CW1b-1: create, edit, offline list, delete', (tester) async {
    await store.clear();
    final backend = MockBackend();
    final first = containerOn(backend);
    await pump(tester, first);
    expect(find.byKey(const Key('custom-list-empty')), findsOneWidget);

    await tap(tester, 'custom-create');
    await tap(tester, 'custom-add-toggle-recommended-$squat');
    await tap(tester, 'custom-add-toggle-recommended-$plank');
    await tap(tester, 'custom-add-submit');
    await tap(tester, 'custom-builder-save');
    await tap(tester, 'custom-safety-ack');
    expect(find.text('تمرين مخصص 1'), findsOneWidget);
    final id = (await backend.fetchCustomWorkouts()).single.id;

    // CW1b-2: the card opens the preview, whose Edit opens the builder.
    await tap(tester, 'custom-card-$id');
    await tap(tester, 'custom-preview-edit');
    await tap(tester, 'custom-builder-rest');
    await tap(tester, 'custom-stepper-increase');
    await tap(tester, 'custom-rest-done');
    await tap(tester, 'custom-builder-save');
    expect((await backend.fetchCustomWorkouts()).single.revision, 2);
    expect(await store.readSafetyAcknowledged(), isTrue);
    expect((await store.readWorkouts())!.single.revision, 2);

    // An app restart with no network shows the device copy.
    first.dispose();
    backend.failNextWithKind(
      MockOperation.fetchCustomWorkouts,
      AzmErrorKind.network,
    );
    final second = containerOn(backend);
    await pump(tester, second);
    expect(find.byKey(const Key('custom-offline-banner')), findsOneWidget);
    expect(find.text('تمرين مخصص 1'), findsOneWidget);

    await second.read(customWorkoutsControllerProvider.notifier).refresh();
    await tester.pumpAndSettle();
    await tap(tester, 'custom-card-menu-$id');
    await tap(tester, 'custom-card-delete');
    await tap(tester, 'custom-delete-confirm');
    expect(find.byKey(const Key('custom-list-empty')), findsOneWidget);
    expect(await store.readWorkouts(), isEmpty);
    second.dispose();
  });
}
