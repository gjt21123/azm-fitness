import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/custom_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/custom_workout.dart';
import 'package:azm_app/core/models/workout.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/workout_test_harness.dart';
import '../../support/golden_harness.dart';

/// CW1b (RFC-0008 §D, §I.2 criteria 1–2): every state of the list, the add
/// sheet, the filter sheet and the builder, through the real router on the
/// contract mock, in English and Arabic: loading, empty, error, offline,
/// success, saving, conflict, not found, unavailable, limit; create, add
/// with filter and search, targets, reorder by drag and by TalkBack, remove
/// with undo, edit, delete.
void main() {
  setUpAll(loadAzmGoldenFonts);
  late WorkoutHarness h;

  setUp(() => h = WorkoutHarness());
  tearDown(() => h.dispose());

  final squat = CustomWorkoutFixtures.exerciseIdOf('bodyweight-squat')!;
  final gluteBridge = CustomWorkoutFixtures.exerciseIdOf('glute-bridge')!;
  final plank = CustomWorkoutFixtures.exerciseIdOf('plank')!;
  final jumpingJack = CustomWorkoutFixtures.exerciseIdOf('jumping-jack')!;

  Future<void> pumpApp(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
  }) async {
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  void go(String location) => h.container.read(routerProvider).go(location);

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    if (finder.evaluate().isEmpty && key.startsWith('custom-add-')) {
      await tester.scrollUntilVisible(
        finder,
        -150,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('custom-add-sheet')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  CustomWorkout stored(
    String id,
    String name, {
    List<(String, TargetKind, int)>? items,
    int revision = 1,
  }) => CustomWorkout(
    id: id,
    name: name,
    restSeconds: 20,
    revision: revision,
    updatedAt: DateTime.utc(2026, 10, 29, 8),
    items: <CustomWorkoutItem>[
      for (final (index, (exerciseId, kind, value))
          in (items ??
                  <(String, TargetKind, int)>[
                    (squat, TargetKind.reps, 12),
                    (plank, TargetKind.duration, 30),
                  ])
              .indexed)
        CustomWorkoutItem(
          sortOrder: index + 1,
          exerciseId: exerciseId,
          targetKind: kind,
          targetValue: value,
        ),
    ],
  );

  /// Opens the list, then the builder of [id] from its card's preview
  /// (CW1b-2: the card opens the custom preview, whose Edit opens the
  /// builder).
  Future<void> openBuilder(WidgetTester tester, String id) async {
    await pumpApp(tester);
    go(AzmRoutes.customWorkoutsPath);
    await tester.pumpAndSettle();
    await tap(tester, 'custom-card-$id');
    await tap(tester, 'custom-preview-edit');
    expect(find.byKey(const Key('custom-builder')), findsOneWidget);
  }

  Future<void> saveAndAcknowledge(WidgetTester tester) async {
    await tap(tester, 'custom-builder-save');
    if (find.byKey(const Key('custom-safety-sheet')).evaluate().isNotEmpty) {
      await tap(tester, 'custom-safety-ack');
    }
  }

  group('list', () {
    testWidgets('Home opens the empty list (p080) with the create pill', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.scrollUntilVisible(
        find.byKey(const Key('home-custom-workouts')),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('home')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Create your own plan'), findsOneWidget);
      // PI2a: the card is no longer the last item, so show it whole.
      await tester.ensureVisible(find.byKey(const Key('home-custom-workouts')));
      await tester.pumpAndSettle();
      await tester.tap(
        // DR4: the blue hero's "Go" pill.
        find.byKey(const Key('home-custom-workouts-go')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Custom workouts'), findsOneWidget);
      expect(find.byKey(const Key('custom-list-empty')), findsOneWidget);
      expect(
        find.text('You can design your own plans to match your goals.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('custom-create')), findsOneWidget);
    });

    testWidgets('Arabic mirrors the list and pluralises the summary', (
      tester,
    ) async {
      h.backend.putCustomWorkout(stored('w-1', 'تمريني الصباحي'));
      await pumpApp(tester, locale: AzmLocales.arabic);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pumpAndSettle();
      expect(find.text('تدريب مخصص'), findsOneWidget);
      expect(find.text('تمريني الصباحي'), findsOneWidget);
      expect(find.text('تمرينان · ~2 د'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.byKey(const Key('custom-list')))),
        TextDirection.rtl,
      );
    });

    testWidgets('loading, then the cards newest first with their summary', (
      tester,
    ) async {
      final backend = _GatedBackend()..listGate = Completer<void>();
      h.dispose();
      h = WorkoutHarness(backend: backend);
      h.backend
        ..putCustomWorkout(stored('w-1', 'Legs'))
        ..putCustomWorkout(
          CustomWorkout(
            id: 'w-2',
            name: 'Core',
            restSeconds: 0,
            revision: 1,
            updatedAt: DateTime.utc(2026, 10, 29, 8, 30),
            items: <CustomWorkoutItem>[
              CustomWorkoutItem(
                sortOrder: 1,
                exerciseId: plank,
                targetKind: TargetKind.duration,
                targetValue: 20,
              ),
            ],
          ),
        );
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('custom-list-loading')), findsOneWidget);
      backend.listGate!.complete();
      await tester.pumpAndSettle();
      final core = tester.getTopLeft(find.byKey(const Key('custom-card-w-2')));
      final legs = tester.getTopLeft(find.byKey(const Key('custom-card-w-1')));
      expect(core.dy, lessThan(legs.dy), reason: 'newest first');
      // 12 reps × 3 + 30 s + (20 + 10) = 96 s → 2 min.
      expect(find.text('2 exercises · ~2 min'), findsOneWidget);
      expect(find.text('1 exercise · ~1 min'), findsOneWidget);
    });

    testWidgets('a server error offers retry', (tester) async {
      h.backend.failNextWithKind(
        MockOperation.fetchCustomWorkouts,
        AzmErrorKind.server,
      );
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-list-error')), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-list-empty')), findsOneWidget);
    });

    testWidgets('offline with nothing on the phone', (tester) async {
      h.backend.failNextWithKind(
        MockOperation.fetchCustomWorkouts,
        AzmErrorKind.network,
      );
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-list-offline')), findsOneWidget);
      expect(
        find.text('Connect to the internet to see your custom workouts.'),
        findsOneWidget,
      );
    });

    testWidgets('offline with a copy: the banner, and creation, edit and '
        'delete disabled', (tester) async {
      await h.customWorkoutsStore.writeWorkouts(<CustomWorkout>[
        stored('w-1', 'Legs'),
      ]);
      h.backend.failNextWithKind(
        MockOperation.fetchCustomWorkouts,
        AzmErrorKind.network,
      );
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-offline-banner')), findsOneWidget);
      expect(find.text('Legs'), findsOneWidget);
      final create = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('custom-create')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(create.onPressed, isNull);
      final menu = tester.widget<PopupMenuButton<Object?>>(
        find.byKey(const Key('custom-card-menu-w-1')),
      );
      expect(menu.enabled, isFalse);
    });

    testWidgets('at 50 the create pill is disabled with the limit note', (
      tester,
    ) async {
      for (var index = 0; index < 50; index++) {
        h.backend.putCustomWorkout(stored('w-$index', 'W $index'));
      }
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('custom-limit-note')),
        500,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('custom-list')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(
        find.text('You can keep up to 50 custom workouts.'),
        findsOneWidget,
      );
      final create = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('custom-create')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(create.onPressed, isNull);
    });

    testWidgets('delete asks, keeps the history and removes the card', (
      tester,
    ) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pumpAndSettle();
      await tap(tester, 'custom-card-menu-w-1');
      await tap(tester, 'custom-card-delete');
      expect(find.text('Delete this workout?'), findsOneWidget);
      expect(find.text('Your history stays.'), findsOneWidget);
      await tap(tester, 'custom-delete-confirm');
      expect(find.text('Workout deleted'), findsOneWidget);
      expect(find.byKey(const Key('custom-card-w-1')), findsNothing);
      expect(await h.backend.fetchCustomWorkouts(), isEmpty);
    });

    testWidgets('a failed delete keeps the card and says why', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pumpAndSettle();
      h.backend.failNextWithKind(
        MockOperation.deleteCustomWorkout,
        AzmErrorKind.network,
      );
      await tap(tester, 'custom-card-menu-w-1');
      await tap(tester, 'custom-card-delete');
      await tap(tester, 'custom-delete-confirm');
      expect(find.byKey(const Key('custom-card-w-1')), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });

  group('create and the add sheet', () {
    testWidgets('create opens the builder and the add sheet (p077); two '
        'chosen (p079) are appended with their defaults; save shows the '
        'safety sheet once', (tester) async {
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pumpAndSettle();
      await tap(tester, 'custom-create');
      expect(find.byKey(const Key('custom-add-sheet')), findsOneWidget);
      expect(find.text('All areas (29)'), findsOneWidget);
      expect(find.text('Recommended'), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);

      await tap(tester, 'custom-add-toggle-recommended-$squat');
      expect(find.text('Add 1 exercise'), findsOneWidget);
      await tap(tester, 'custom-add-toggle-recommended-$gluteBridge');
      expect(find.text('Add 2 exercises'), findsOneWidget);
      await tap(tester, 'custom-add-submit');

      expect(find.byKey(const Key('custom-add-sheet')), findsNothing);
      expect(find.text('Custom workout 1'), findsOneWidget);
      expect(find.text('Bodyweight Squat'), findsOneWidget);
      expect(find.text('Glute Bridge'), findsOneWidget);
      expect(find.text('×10'), findsNWidgets(2));
      // 10 × 3 + 10 × 3 + (20 + 10) = 90 s.
      expect(find.text('2 exercises · ~2 min'), findsOneWidget);
      expect(find.byKey(const Key('custom-hint-warmup')), findsOneWidget);

      await tap(tester, 'custom-builder-save');
      expect(find.byKey(const Key('custom-safety-sheet')), findsOneWidget);
      expect(
        find.textContaining("AZM's coaches have not reviewed"),
        findsOneWidget,
      );
      await tap(tester, 'custom-safety-ack');

      expect(find.byKey(const Key('custom-list')), findsOneWidget);
      expect(find.text('Custom workout 1'), findsOneWidget);
      final saved = (await h.backend.fetchCustomWorkouts()).single;
      expect(saved.items.map((i) => i.exerciseId), <String>[
        squat,
        gluteBridge,
      ]);
      expect(saved.restSeconds, 20);
      expect(h.customWorkoutsStore.safetyAcknowledged, isTrue);

      // The second create gets the next free name and no safety sheet.
      await tap(tester, 'custom-create');
      await tap(tester, 'custom-add-toggle-recommended-$plank');
      await tap(tester, 'custom-add-submit');
      expect(find.text('Custom workout 2'), findsOneWidget);
      await tap(tester, 'custom-builder-save');
      expect(find.byKey(const Key('custom-safety-sheet')), findsNothing);
      expect(await h.backend.fetchCustomWorkouts(), hasLength(2));
    });

    testWidgets('closing the sheet with nothing chosen leaves an empty '
        'builder whose save is disabled', (tester) async {
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutEditLocation());
      await tester.pumpAndSettle();
      await tap(tester, 'custom-add-close');
      expect(find.byKey(const Key('custom-builder-empty')), findsOneWidget);
      final save = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('custom-builder-save')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(save.onPressed, isNull);
    });

    testWidgets('search with no match offers clearing; the filter (p078) '
        'counts live and applies on save', (tester) async {
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutEditLocation());
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('custom-add-search')), 'zzz');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-add-empty')), findsOneWidget);
      expect(find.text('No exercises match.'), findsOneWidget);
      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      expect(find.text('Recommended'), findsOneWidget);

      await tap(tester, 'custom-add-filter');
      expect(find.text('All exercises'), findsOneWidget);
      expect(find.text('29 exercises'), findsOneWidget);
      // CL1a: the stored areas of content 2.0.0 (high knees and jump rope
      // are full body, the reverse lunge is legs).
      await tap(tester, 'custom-filter-area-legs');
      expect(find.text('8 exercises'), findsOneWidget);
      await tap(tester, 'custom-filter-area-glutes');
      expect(find.text('10 exercises'), findsOneWidget);
      await tester.dragUntilVisible(
        find.byKey(const Key('custom-filter-equipment-none')),
        find.byKey(const Key('custom-filter-sheet')),
        const Offset(0, -100),
      );
      expect(
        find.byKey(const Key('custom-filter-type-warmup')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('custom-filter-type-stretch')),
        findsNothing,
        reason: 'no stretch entry in content 1.0.0',
      );
      await tester.tap(find.byKey(const Key('custom-filter-equipment-none')));
      await tester.pumpAndSettle();
      expect(find.text('8 exercises'), findsOneWidget);
      await tap(tester, 'custom-filter-save');
      expect(find.text('Filtered (8)'), findsOneWidget);
      expect(find.bySemanticsLabel('Remove the filter Legs'), findsOneWidget);
      expect(find.byKey(Key('custom-add-recommended-$squat')), findsOneWidget);
      expect(find.byKey(Key('custom-add-all-$plank')), findsNothing);
    });

    testWidgets('the library\'s error and offline states', (tester) async {
      h.backend.failNextWithKind(
        MockOperation.fetchCustomLibrary,
        AzmErrorKind.server,
      );
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutEditLocation());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-add-error')), findsOneWidget);
      h.backend.failNextWithKind(
        MockOperation.fetchCustomLibrary,
        AzmErrorKind.network,
      );
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-add-offline')), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Recommended'), findsOneWidget);
    });

    testWidgets('the row body opens the exercise sheet', (tester) async {
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutEditLocation());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bodyweight Squat').first);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNWidgets(2));
    });
  });

  for (final locale in AzmLocales.supported) {
    for (final width in <double>[320, 425]) {
      for (final probe in [
        'normal',
        if (locale.languageCode == 'en' && width == 425) ...[
          'same-frame',
          'stale',
        ],
      ]) {
        testWidgets(
          'p077 criteria contract ${locale.languageCode} $width $probe',
          (tester) async {
            tester.view.physicalSize = Size(width, width == 320 ? 568 : 920);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);
            final scale = width == 320 ? 2.0 : 1.0;
            h.container.read(localeControllerProvider.notifier).select(locale);
            await h.container.read(sessionControllerProvider.notifier).signIn();
            await tester.pumpWidget(
              MediaQuery(
                data: MediaQueryData.fromView(tester.view)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: UncontrolledProviderScope(
                  container: h.container,
                  child: const AzmApp(),
                ),
              ),
            );
            await tester.pumpAndSettle();
            go(AzmRoutes.customWorkoutEditLocation());
            await tester.pumpAndSettle();
            expect(
              find.byKey(const Key('custom-applied-area-legs')),
              findsNothing,
            );
            await tap(tester, 'custom-add-toggle-recommended-$squat');
            await tester.scrollUntilVisible(
              find.byKey(const Key('custom-add-search')),
              -150,
              scrollable: find
                  .descendant(
                    of: find.byKey(const Key('custom-add-sheet')),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            );
            await tester.pumpAndSettle();
            await tester.enterText(
              find.byKey(const Key('custom-add-search')),
              'zzz',
            );
            await tap(tester, 'custom-add-filter');
            await tap(tester, 'custom-filter-area-legs');
            await tap(tester, 'custom-filter-area-glutes');
            await tap(tester, 'custom-filter-difficulty-beginner');
            await tap(tester, 'custom-filter-type-training');
            await tap(tester, 'custom-filter-equipment-none');
            await tap(tester, 'custom-filter-save');
            await tester.scrollUntilVisible(
              find.byKey(const Key('custom-add-empty')),
              150,
              scrollable: find
                  .descendant(
                    of: find.byKey(const Key('custom-add-sheet')),
                    matching: find.byType(Scrollable),
                  )
                  .first,
            );
            expect(find.byKey(const Key('custom-add-empty')), findsOneWidget);
            await tester.drag(
              find.byKey(const Key('custom-add-sheet')),
              const Offset(0, 2000),
            );
            await tester.pumpAndSettle();
            final leg = find.byKey(const Key('custom-applied-area-legs'));
            await tester.ensureVisible(leg);
            await tester.pumpAndSettle();
            final semantics = tester.ensureSemantics();
            final remove = locale.languageCode == 'ar'
                ? 'إزالة المرشح الساقين'
                : 'Remove the filter Legs';
            expect(find.bySemanticsLabel(remove), findsOneWidget);
            expect(tester.getSize(leg).height, greaterThanOrEqualTo(48));
            expect(tester.getSize(leg).width, greaterThanOrEqualTo(48));
            final callbacks = <String, VoidCallback>{};
            final semanticCallbacks = <String, VoidCallback>{};
            if (probe != 'normal') {
              for (final key in [
                'area-legs',
                'area-glutes',
                'difficulty-beginner',
                'type-training',
                'equipment-none',
              ]) {
                final button = find.byKey(Key('custom-applied-$key'));
                callbacks[key] = tester.widget<TextButton>(button).onPressed!;
                semanticCallbacks[key] = tester
                    .widget<Semantics>(
                      find
                          .ancestor(
                            of: button,
                            matching: find.byType(Semantics),
                          )
                          .first,
                    )
                    .properties
                    .onTap!;
              }
            }
            // Tap the label end of the whole chip, away from its trailing glyph.
            final rect = tester.getRect(leg);
            await tester.tapAt(
              Offset(
                locale.languageCode == 'ar' ? rect.right - 18 : rect.left + 18,
                rect.center.dy,
              ),
            );
            if (probe != 'normal') {
              // Two physical taps from the same build, with no pump between them.
              await tester.tap(
                find.byKey(const Key('custom-applied-area-glutes')),
              );
            }
            await tester.pumpAndSettle();
            expect(leg, findsNothing);
            if (probe != 'normal') {
              expect(
                find.byKey(const Key('custom-applied-area-glutes')),
                findsNothing,
              );
            }
            for (final key in [
              if (probe == 'normal') 'area-glutes',
              'difficulty-beginner',
              'type-training',
              'equipment-none',
            ]) {
              expect(find.byKey(Key('custom-applied-$key')), findsOneWidget);
            }
            expect(
              tester
                  .widget<TextField>(find.byKey(const Key('custom-add-search')))
                  .controller!
                  .text,
              'zzz',
            );
            if (probe == 'stale') {
              // Retain callbacks from the original build across later rebuilds.
              for (final key in callbacks.keys) {
                expect(semanticCallbacks[key], same(callbacks[key]));
                for (final activate in [
                  semanticCallbacks[key]!,
                  callbacks[key]!,
                ]) {
                  activate();
                  await tester.pumpAndSettle();
                  for (final removed in callbacks.keys.takeWhile(
                    (value) => value != key,
                  )) {
                    expect(
                      find.byKey(Key('custom-applied-$removed')),
                      findsNothing,
                    );
                  }
                  expect(find.byKey(Key('custom-applied-$key')), findsNothing);
                  for (final pending
                      in callbacks.keys
                          .skipWhile((value) => value != key)
                          .skip(1)) {
                    if (pending != 'area-glutes') {
                      expect(
                        find.byKey(Key('custom-applied-$pending')),
                        findsOneWidget,
                      );
                    }
                  }
                  expect(
                    tester
                        .widget<TextField>(
                          find.byKey(const Key('custom-add-search')),
                        )
                        .controller!
                        .text,
                    'zzz',
                  );
                }
              }
            }
            await tap(tester, 'custom-add-filter');
            await tap(tester, 'custom-filter-area-legs');
            await tap(tester, 'custom-filter-cancel');
            expect(leg, findsNothing);
            await tap(tester, 'custom-add-filter');
            await tap(tester, 'custom-filter-area-legs');
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(leg, findsNothing);
            for (final key in [
              'difficulty-beginner',
              'type-training',
              'equipment-none',
              'area-glutes',
            ]) {
              if (probe != 'stale' &&
                  (key != 'area-glutes' || probe == 'normal')) {
                await tap(tester, 'custom-applied-$key');
              }
            }
            expect(
              tester
                  .widget<TextField>(find.byKey(const Key('custom-add-search')))
                  .controller!
                  .text,
              'zzz',
            );
            await tester.enterText(
              find.byKey(const Key('custom-add-search')),
              '',
            );
            await tester.pumpAndSettle();
            expect(find.byKey(const Key('custom-add-empty')), findsNothing);
            await tap(tester, 'custom-add-submit');
            expect(
              find.byKey(const Key('custom-row-target-0')),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);
            semantics.dispose();
          },
        );
      }
    }
  }

  group('builder', () {
    testWidgets('targets: the reps/seconds switch starts from the authored '
        'default of the other kind (CL1a); the rest steps by 5', (
      tester,
    ) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await openBuilder(tester, 'w-1');
      await tap(tester, 'custom-row-target-0');
      expect(find.byKey(const Key('custom-target-sheet')), findsOneWidget);
      expect(find.text('×12'), findsWidgets);
      await tester.tap(find.text('Seconds'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-stepper-value')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('custom-stepper-value'))).data,
        // data-access 1.8.0 `default_duration_seconds` of the squat.
        '00:30',
      );
      await tap(tester, 'custom-stepper-increase');
      await tap(tester, 'custom-target-done');
      expect(find.text('00:35'), findsOneWidget);

      await tap(tester, 'custom-builder-rest');
      await tap(tester, 'custom-stepper-decrease');
      await tap(tester, 'custom-rest-done');
      expect(find.text('15 s'), findsOneWidget);

      await saveAndAcknowledge(tester);
      final saved = (await h.backend.fetchCustomWorkouts()).single;
      expect(saved.revision, 2);
      expect(saved.restSeconds, 15);
      expect(saved.items.first.targetKind, TargetKind.duration);
      expect(saved.items.first.targetValue, 35);
    });

    testWidgets('reorder with the TalkBack actions, remove with undo', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      h.backend.putCustomWorkout(
        stored(
          'w-1',
          'Legs',
          items: <(String, TargetKind, int)>[
            (squat, TargetKind.reps, 12),
            (plank, TargetKind.duration, 30),
            (jumpingJack, TargetKind.duration, 30),
          ],
        ),
      );
      await openBuilder(tester, 'w-1');

      final node = tester.getSemantics(find.byKey(const Key('custom-row-2')));
      final down = CustomSemanticsAction.getIdentifier(
        const CustomSemanticsAction(label: 'Move down'),
      );
      final up = CustomSemanticsAction.getIdentifier(
        const CustomSemanticsAction(label: 'Move up'),
      );
      expect(node.getSemanticsData().customSemanticsActionIds, contains(up));
      expect(
        node.getSemanticsData().customSemanticsActionIds,
        isNot(contains(down)),
        reason: 'the last row cannot move down',
      );
      node.owner!.performAction(node.id, SemanticsAction.customAction, up);
      await tester.pumpAndSettle();
      final moved = tester.getSemantics(find.byKey(const Key('custom-row-2')));
      moved.owner!.performAction(moved.id, SemanticsAction.customAction, up);
      await tester.pumpAndSettle();
      final top = tester.getTopLeft(find.byKey(const Key('custom-row-2')));
      final second = tester.getTopLeft(find.byKey(const Key('custom-row-0')));
      expect(top.dy, lessThan(second.dy));
      expect(find.byKey(const Key('custom-hint-warmup')), findsNothing);

      await tap(tester, 'custom-row-remove-1');
      expect(find.byKey(const Key('custom-row-1')), findsNothing);
      expect(find.text('Plank removed'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-row-1')), findsOneWidget);

      await saveAndAcknowledge(tester);
      final saved = (await h.backend.fetchCustomWorkouts()).single;
      expect(saved.items.map((i) => i.exerciseId), <String>[
        jumpingJack,
        squat,
        plank,
      ]);
      handle.dispose();
    });

    testWidgets('reorder by dragging the handle', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await openBuilder(tester, 'w-1');
      final handle = find.descendant(
        of: find.byKey(const Key('custom-row-0')),
        matching: find.byIcon(Icons.drag_indicator),
      );
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await tester.pump(const Duration(milliseconds: 100));
      for (var step = 0; step < 10; step++) {
        await gesture.moveBy(const Offset(0, 15));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      final squatRow = tester.getTopLeft(find.byKey(const Key('custom-row-0')));
      final plankRow = tester.getTopLeft(find.byKey(const Key('custom-row-1')));
      expect(squatRow.dy, greaterThan(plankRow.dy));
    });

    testWidgets('rename, and back with unsaved changes asks first', (
      tester,
    ) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await openBuilder(tester, 'w-1');
      await tap(tester, 'custom-builder-rename');
      await tester.enterText(
        find.byKey(const Key('custom-rename-field')),
        '  Morning  ',
      );
      await tap(tester, 'custom-rename-save');
      expect(find.text('Morning'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tap(tester, 'custom-discard-primary');
      expect(find.byKey(const Key('custom-builder')), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, 'custom-discard-secondary');
      // CW1b-2: the builder was opened from the preview.
      expect(find.byKey(const Key('custom-preview')), findsOneWidget);
      expect((await h.backend.fetchCustomWorkouts()).single.name, 'Legs');
    });

    testWidgets('saving shows the spinner', (tester) async {
      final backend = _GatedBackend();
      h.dispose();
      h = WorkoutHarness(backend: backend);
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await h.customWorkoutsStore.writeSafetyAcknowledged();
      await openBuilder(tester, 'w-1');
      await tap(tester, 'custom-builder-rest');
      await tap(tester, 'custom-stepper-increase');
      await tap(tester, 'custom-rest-done');
      backend.saveGate = Completer<void>();
      await tester.tap(find.byKey(const Key('custom-builder-save')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('custom-builder-saving')), findsOneWidget);
      expect(find.bySemanticsLabel('Saving'), findsOneWidget);
      backend.saveGate!.complete();
      await tester.pumpAndSettle();
      // CW1b-2 (§D.7): an edit returns to the preview.
      expect(find.byKey(const Key('custom-preview')), findsOneWidget);
    });

    testWidgets('conflict: keep mine re-saves on the current revision', (
      tester,
    ) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await openBuilder(tester, 'w-1');
      await tap(tester, 'custom-builder-rest');
      await tap(tester, 'custom-stepper-increase');
      await tap(tester, 'custom-rest-done');
      h.backend.editCustomWorkoutElsewhere('w-1', name: 'Theirs');
      await saveAndAcknowledge(tester);
      expect(
        find.text('This workout changed on another device'),
        findsOneWidget,
      );
      await tap(tester, 'custom-conflict-primary');
      final saved = (await h.backend.fetchCustomWorkouts()).single;
      expect(saved.revision, 3);
      expect(saved.name, 'Legs');
      expect(saved.restSeconds, 25);
      expect(h.backend.customSaveCalls.map((c) => c.$2), <int?>[1, 2]);
    });

    testWidgets('conflict: load latest replaces the draft', (tester) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await h.customWorkoutsStore.writeSafetyAcknowledged();
      await openBuilder(tester, 'w-1');
      await tap(tester, 'custom-builder-rest');
      await tap(tester, 'custom-stepper-increase');
      await tap(tester, 'custom-rest-done');
      h.backend.editCustomWorkoutElsewhere('w-1', name: 'Theirs');
      await tap(tester, 'custom-builder-save');
      await tap(tester, 'custom-conflict-secondary');
      expect(find.text('Theirs'), findsOneWidget);
      expect(find.text('20 s'), findsOneWidget);
    });

    testWidgets('not found: save as new creates another definition', (
      tester,
    ) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await h.customWorkoutsStore.writeSafetyAcknowledged();
      await openBuilder(tester, 'w-1');
      await tap(tester, 'custom-builder-rest');
      await tap(tester, 'custom-stepper-increase');
      await tap(tester, 'custom-rest-done');
      h.backend.deleteCustomWorkoutElsewhere('w-1');
      await tap(tester, 'custom-builder-save');
      expect(
        find.text('This workout was deleted on another device'),
        findsOneWidget,
      );
      await tap(tester, 'custom-not-found-primary');
      final saved = (await h.backend.fetchCustomWorkouts()).single;
      expect(saved.id, isNot('w-1'));
      expect(saved.revision, 1);
      expect(h.backend.customSaveCalls.last.$2, isNull);
      // CW1b-2: the new definition's preview, not the deleted one's.
      expect(find.byKey(const Key('custom-preview')), findsOneWidget);
      expect(find.byKey(const Key('custom-preview-title')), findsOneWidget);
    });

    testWidgets('unavailable: the row is marked and must be removed', (
      tester,
    ) async {
      h.backend.putCustomWorkout(stored('w-1', 'Legs'));
      await h.customWorkoutsStore.writeSafetyAcknowledged();
      await openBuilder(tester, 'w-1');
      await tap(tester, 'custom-builder-rest');
      await tap(tester, 'custom-stepper-increase');
      await tap(tester, 'custom-rest-done');
      h.backend.unlistCustomExercise(plank);
      await tap(tester, 'custom-builder-save');
      expect(find.byKey(const Key('custom-row-unavailable-1')), findsOneWidget);
      expect(
        find.text('Remove the exercises marked “No longer available” to save.'),
        findsOneWidget,
      );
      final save = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('custom-builder-save')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(save.onPressed, isNull);
      await tap(tester, 'custom-row-remove-1');
      await tap(tester, 'custom-builder-save');
      expect(
        (await h.backend.fetchCustomWorkouts()).single.items,
        hasLength(1),
      );
    });

    testWidgets('limit and network failure stay in the builder', (
      tester,
    ) async {
      for (var index = 0; index < 49; index++) {
        h.backend.putCustomWorkout(stored('w-$index', 'W $index'));
      }
      await h.customWorkoutsStore.writeSafetyAcknowledged();
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pumpAndSettle();
      go(AzmRoutes.customWorkoutEditLocation());
      await tester.pumpAndSettle();
      await tap(tester, 'custom-add-toggle-recommended-$squat');
      await tap(tester, 'custom-add-submit');
      // Another phone fills the 50th slot meanwhile.
      h.backend.putCustomWorkout(stored('w-49', 'W 49'));
      await tap(tester, 'custom-builder-save');
      expect(find.byKey(const Key('custom-limit-snackbar')), findsOneWidget);
      expect(find.byKey(const Key('custom-builder')), findsOneWidget);

      h.backend.deleteCustomWorkoutElsewhere('w-49');
      h.backend.failNextWithKind(
        MockOperation.saveCustomWorkout,
        AzmErrorKind.network,
      );
      await tap(tester, 'custom-builder-save');
      expect(find.byKey(const Key('custom-save-failed')), findsOneWidget);
      expect(
        find.text("Couldn't save. Check your connection and try again."),
        findsOneWidget,
      );
      final ids = h.backend.customSaveCalls.map((c) => c.$1).toSet();
      expect(ids, hasLength(1), reason: 'every retry keeps the id');
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-list')), findsOneWidget);
      expect(await h.backend.fetchCustomWorkouts(), hasLength(50));
    });

    testWidgets('a definition that is gone shows its own state', (
      tester,
    ) async {
      await pumpApp(tester);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pumpAndSettle();
      go(AzmRoutes.customWorkoutEditLocation('missing'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('custom-builder-missing')), findsOneWidget);
      expect(find.text('This workout no longer exists.'), findsOneWidget);
    });

    testWidgets('Arabic builder: RTL, Arabic names and plurals', (
      tester,
    ) async {
      h.backend.putCustomWorkout(stored('w-1', 'تمرين الساقين'));
      await pumpApp(tester, locale: AzmLocales.arabic);
      go(AzmRoutes.customWorkoutsPath);
      await tester.pumpAndSettle();
      await tap(tester, 'custom-card-w-1');
      await tap(tester, 'custom-preview-edit');
      expect(find.text('تمرين الساقين'), findsOneWidget);
      expect(find.text('سكوات بوزن الجسم'), findsOneWidget);
      expect(find.text('حفظ'), findsOneWidget);
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('custom-builder'))),
        ),
        TextDirection.rtl,
      );
      await tap(tester, 'custom-builder-add');
      expect(find.text('أضف تمرينات'), findsWidgets);
      await tap(tester, 'custom-add-toggle-recommended-$gluteBridge');
      expect(find.text('أضف تمرينًا واحدًا'), findsOneWidget);
      await tap(tester, 'custom-add-toggle-recommended-$plank');
      expect(find.text('أضف تمرينين'), findsOneWidget);
    });
  });
}

/// The mock with a gate on the list read and the save, so the loading and
/// saving states can be seen before the answer.
class _GatedBackend extends MockBackend {
  Completer<void>? listGate;
  Completer<void>? saveGate;

  @override
  Future<List<CustomWorkout>> fetchCustomWorkouts() async {
    await listGate?.future;
    return super.fetchCustomWorkouts();
  }

  @override
  Future<CustomWorkout> saveCustomWorkout({
    required String customWorkoutId,
    required int? baseRevision,
    required String name,
    required int restSeconds,
    required List<CustomWorkoutItem> items,
  }) async {
    await saveGate?.future;
    return super.saveCustomWorkout(
      customWorkoutId: customWorkoutId,
      baseRevision: baseRevision,
      name: name,
      restSeconds: restSeconds,
      items: items,
    );
  }
}
