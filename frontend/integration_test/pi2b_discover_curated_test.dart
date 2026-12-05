import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/presentation/free_workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

FreeWorkoutListing _row(String slug, {WorkoutArea? area}) => FreeWorkoutListing(
  workoutId: 'w-$slug',
  focus: WorkoutFocus.core,
  difficulty: ExerciseDifficulty.beginner,
  sortOrder: 1,
  slug: slug,
  area: area,
  workoutReleaseId: 'r-$slug',
  estimatedDurationSeconds: 900,
  title: slug,
);

final List<FreeWorkoutListing> _rows = <FreeWorkoutListing>[
  _row('core-finisher-3'),
  _row('dumbbell-core'),
  _row('full-body-stretch'),
  _row('arm-beginner', area: WorkoutArea.arm),
  _row('forearm-beginner', area: WorkoutArea.forearm),
  _row('shoulder-back-beginner', area: WorkoutArea.shoulderBack),
  _row('glute-beginner', area: WorkoutArea.glute),
  _row('leg-beginner', area: WorkoutArea.leg),
  _row('chest-beginner', area: WorkoutArea.chest),
  _row('abs-beginner', area: WorkoutArea.abs),
];

Map<String, dynamic> _section(
  int id,
  String key,
  String layout,
  String title, {
  List<String> workouts = const <String>[],
  List<String> areas = const <String>[],
}) => <String, dynamic>{
  'id': 'c7000000-0000-4000-8000-${id.toString().padLeft(12, '0')}',
  'key': key,
  'layout': layout,
  'sort_order': id,
  'parent_section_id': null,
  'translations': <Map<String, dynamic>>[
    <String, dynamic>{'locale': 'ar', 'title': title, 'subtitle': null},
    <String, dynamic>{'locale': 'en', 'title': title, 'subtitle': null},
  ],
  'items': <Map<String, dynamic>>[
    for (final (i, slug) in workouts.indexed)
      <String, dynamic>{
        'sort_order': i + 1,
        'workout_id': 'w-$slug',
        'program_id': null,
        'workout_area': null,
      },
    for (final (i, area) in areas.indexed)
      <String, dynamic>{
        'sort_order': i + 1,
        'workout_id': null,
        'program_id': null,
        'workout_area': area,
      },
  ],
};

/// PI2b on the device, on contract mocks (awaiting device, DV3): Discover
/// drawn from curated sections (1.8.0 `p087`–`p091`), the With equipment
/// list (`p089`) and the combined arm & shoulder area page (`p092`, PI3),
/// in Arabic RTL and English LTR.
///
///   flutter test integration_test/pi2b_discover_curated_test.dart -d DEVICE
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const hold = Duration(seconds: 5);

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    mark('SHOT $name');
    await tester.pump(hold);
  }

  for (final locale in AzmLocales.supported) {
    final code = locale.languageCode;

    testWidgets('PI2b curated Discover and area page ($code)', (tester) async {
      final backend = MockBackend()
        ..freeAccessUntil = DateTime.utc(2099)
        ..discoverSections = <Map<String, dynamic>>[
          _section(
            1,
            'discover-featured',
            'banner',
            'Featured',
            workouts: <String>['core-finisher-3'],
          ),
          _section(
            7,
            'discover-with-equipment',
            'banner',
            'With equipment',
            workouts: <String>['dumbbell-core', 'core-finisher-3'],
          ),
          _section(
            8,
            'discover-stretch',
            'grid',
            'Stretching',
            workouts: <String>['full-body-stretch'],
          ),
          _section(
            9,
            'discover-body-focus',
            'tiles',
            'Body focus',
            areas: <String>['chest', 'arm', 'glute', 'abs'],
          ),
        ]
        ..topicSections = <Map<String, dynamic>>[
          _section(
            21,
            'topic-area-arm-shoulder',
            'rows',
            'Arm & shoulder',
            workouts: <String>[
              'arm-beginner',
              'forearm-beginner',
              'shoulder-back-beginner',
            ],
          ),
        ];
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
          freeWorkoutListingsProvider.overrideWith(
            (ref, locale) async => _rows,
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(localeControllerProvider.notifier).select(locale);
      await container.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      container.read(routerProvider).go(AzmRoutes.exercisesPath);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('discover-featured')), findsOneWidget);
      await shot(tester, '${code}_pi2b_discover_top');

      await revealInDiscover(
        tester,
        find.byKey(const Key('discover-body-focus')),
      );
      await shot(tester, '${code}_pi2b_discover_tiles');
      await tapReliably(
        tester,
        find.byKey(const Key('discover-group-armShoulder')),
        until: () => find
            .byKey(const Key('free-workouts-area-header'))
            .evaluate()
            .isNotEmpty,
      );
      expect(
        find.byKey(const Key('free-workout-forearm-beginner')),
        findsOneWidget,
      );
      await shot(tester, '${code}_pi2b_area_arm_shoulder');
    });
  }
}
