import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/catalog/application/exercise_catalog_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// DEF-12: muscle and equipment labels survive a failed refresh and are
/// never rendered as raw codes.
void main() {
  late MockBackend backend;
  late ProviderContainer container;

  setUp(() {
    backend = MockBackend();
    container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(backend),
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
      ],
    );
  });
  tearDown(() => container.dispose());

  /// Opens a "screen" on the labels: keeps the autoDispose providers alive
  /// and waits until both reference reads have settled, either way.
  Future<ProviderSubscription<CatalogReferenceLabels>> open() async {
    final subscription = container.listen(
      catalogReferenceLabelsProvider('en'),
      (_, _) {},
    );
    for (final future in <Future<Object?>>[
      container.read(catalogMuscleOptionsProvider('en').future),
      container.read(catalogEquipmentOptionsProvider('en').future),
    ]) {
      try {
        await future;
      } on AzmFailure {
        // The failed refresh under test.
      }
    }
    return subscription;
  }

  CatalogReferenceLabels labels() =>
      container.read(catalogReferenceLabelsProvider('en'));

  test('a failed refresh keeps the last good labels', () async {
    final first = await open();
    expect(
      labels().muscleNames(<String>['chest', 'triceps']),
      'Chest · Triceps',
    );
    expect(labels().equipmentNames(<String>['dumbbells']), 'Dumbbells');

    // Leave the screen: the autoDispose option providers are dropped.
    first.close();
    await container.pump();

    // Come back offline: both reference reads fail this time.
    backend
      ..failNextWithKind(MockOperation.fetchMuscleGroups, AzmErrorKind.network)
      ..failNextWithKind(MockOperation.fetchEquipment, AzmErrorKind.network);
    final second = await open();
    expect(
      container.read(catalogMuscleOptionsProvider('en')).hasError,
      isTrue,
      reason: 'the refresh really failed',
    );
    expect(
      labels().muscleNames(<String>['chest', 'triceps']),
      'Chest · Triceps',
    );
    expect(labels().equipmentNames(<String>['dumbbells']), 'Dumbbells');
    second.close();
  });

  test(
    'with no label ever loaded, a neutral placeholder, never a code',
    () async {
      backend
        ..failNextWithKind(
          MockOperation.fetchMuscleGroups,
          AzmErrorKind.network,
        )
        ..failNextWithKind(MockOperation.fetchEquipment, AzmErrorKind.network);
      final subscription = await open();
      final names = labels().muscleNames(<String>['quadriceps', 'glutes']);
      expect(names, CatalogReferenceLabels.placeholder);
      expect(names, isNot(contains('quadriceps')));
      expect(
        labels().equipmentNames(<String>['resistance_band']),
        CatalogReferenceLabels.placeholder,
      );
      subscription.close();
    },
  );

  test(
    'a code the reference list does not know is left out, not printed',
    () async {
      final subscription = await open();
      expect(
        labels().muscleNames(<String>['chest', 'not_a_real_group']),
        'Chest',
      );
      subscription.close();
    },
  );
}
