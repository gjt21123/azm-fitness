import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_surfaces.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/free_workout_fixtures.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/free_workout.dart';
import 'package:azm_app/core/ui/azm_state_view.dart';
import 'package:azm_app/core/models/workout_release.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/catalog/presentation/free_workout_screens.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/discover_test_helpers.dart';
import '../../../support/semantics_actions.dart';
import '../../../support/workout_test_harness.dart';

/// UI-18 (FW2b, RFC-0003 §3.4): every Discover list state — loading, empty,
/// empty cell, error, offline, success — the Premium lock, and the route to
/// the free preview.
const String _listPath =
    '${AzmRoutes.exercisesPath}/${AzmRoutes.freeWorkoutsPath}';

/// Holds the listing read open until [release], so the loading state can be
/// seen without a backend-wide latency (which would also hold sign-in).
class _HeldListingBackend extends MockBackend {
  final Completer<void> gate = Completer<void>();

  @override
  Future<List<FreeWorkoutListing>> fetchFreeWorkoutListings({
    required String locale,
  }) async {
    await gate.future;
    return super.fetchFreeWorkoutListings(locale: locale);
  }
}

class _EmptyListingBackend extends MockBackend {
  @override
  Future<List<FreeWorkoutListing>> fetchFreeWorkoutListings({
    required String locale,
  }) async => const <FreeWorkoutListing>[];
}

void main() {
  late WorkoutHarness h;

  tearDown(() => h.dispose());

  Future<void> open(
    WidgetTester tester, {
    MockBackend? backend,
    Locale locale = AzmLocales.english,
    bool settle = true,
  }) async {
    h = WorkoutHarness(backend: backend);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      // DR4 (D-060 Q8): body focus is now on Home's first screen, so a held
      // listing read keeps its spinner turning and Home never settles.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
    h.container.read(routerProvider).go(_listPath);
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  testWidgets('Discover shows the entry and it opens the list', (tester) async {
    await open(tester);
    h.container.read(routerProvider).go(AzmRoutes.exercisesPath);
    await tester.pumpAndSettle();

    await openFreeWorkoutsFromDiscover(tester);
    expect(find.byKey(const Key('free-workouts-list')), findsOneWidget);
  });

  testWidgets('loading shows the skeleton', (tester) async {
    final backend = _HeldListingBackend();
    await open(tester, backend: backend, settle: false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(const Key('free-workouts-list')), findsNothing);
    // DR3: the list opens on the root navigator, over the Discover tab
    // (which loads the same read), so look inside the list page only.
    expect(
      find.descendant(
        of: find.byType(FreeWorkoutListScreen),
        matching: find.byType(AzmSkeleton),
      ),
      findsOneWidget,
    );

    backend.gate.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('free-workouts-list')), findsOneWidget);
  });

  testWidgets('success lists the full-body cell; a free row opens the '
      'UI-10 preview with Start enabled (FW2a)', (tester) async {
    await open(tester);

    expect(find.text('Full body A'), findsOneWidget);
    expect(find.text('Full body B'), findsOneWidget);
    expect(find.text('Full-body circuit'), findsOneWidget);
    // PF4 (p092): the list rows give minutes and level, as the
    // reference's; the count stays in the preview and in Search.
    expect(find.text('17 min · Beginner'), findsOneWidget);
    // Only the Premium row carries the lock.
    expect(
      find.byKey(const Key('free-workout-lock-full-body-circuit')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('free-workout-lock-full-body-a')),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('free-workout-full-body-a')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workout-preview')), findsOneWidget);
    expect(find.text('Full body A'), findsOneWidget);
    expect(find.byKey(const Key('workout-start')), findsOneWidget);
  });

  testWidgets('QA2-F01: a screen reader can open a row', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester);

    await semanticsTap(
      tester,
      find.byKey(const Key('free-workout-full-body-a')),
    );
    expect(find.byKey(const Key('workout-preview')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a Premium row opens the paywall instead of the preview (FW2a)', (
    tester,
  ) async {
    await open(tester);
    final row = find.byKey(const Key('free-workout-full-body-circuit'));
    await scrollFreeWorkoutListTo(tester, row);
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('workout-preview')), findsNothing);
    expect(find.byKey(const Key('paywall')), findsOneWidget);
  });

  testWidgets('focus and level select a cell; an empty cell offers the '
      'nearest level', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('free-workout-focus-upperBody')));
    await tester.pumpAndSettle();
    expect(find.text('Upper-body bodyweight'), findsOneWidget);
    expect(find.text('Full body A'), findsNothing);

    await tester.tap(find.byKey(const Key('free-workout-level-beginner')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('free-workouts-empty-cell')), findsOneWidget);
    expect(find.text('No workout at this level yet'), findsOneWidget);

    await tester.ensureVisible(find.text('Show Intermediate'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show Intermediate'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('free-workouts-empty-cell')), findsNothing);
    expect(find.text('Upper-body bodyweight'), findsOneWidget);
    expect(find.text('Dumbbell upper body'), findsOneWidget);
  });

  testWidgets('no listing at all shows the empty state', (tester) async {
    await open(tester, backend: _EmptyListingBackend());
    expect(find.byKey(const Key('free-workouts-empty')), findsOneWidget);
  });

  testWidgets('a server error shows the error state and retries', (
    tester,
  ) async {
    // RP2: Home's level tabs read the same listing first, so the failure is
    // armed once the app is up and the shared read is asked again.
    await open(tester);
    h.backend.failNextWithKind(
      MockOperation.fetchFreeWorkoutListings,
      AzmErrorKind.server,
    );
    h.container.invalidate(freeWorkoutListingsProvider('en'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('free-workouts-error')), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('free-workouts-list')), findsOneWidget);
  });

  testWidgets('offline shows the offline state and retries', (tester) async {
    // RP2: Home's level tabs read the same listing first, so the failure is
    // armed once the app is up and the shared read is asked again.
    await open(tester);
    h.backend.failNextWithKind(
      MockOperation.fetchFreeWorkoutListings,
      AzmErrorKind.network,
    );
    h.container.invalidate(freeWorkoutListingsProvider('en'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('free-workouts-offline')), findsOneWidget);
    expect(find.text("You're offline"), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('free-workouts-list')), findsOneWidget);
  });

  testWidgets('Arabic renders right to left with Arabic titles', (
    tester,
  ) async {
    await open(tester, locale: AzmLocales.arabic);
    expect(find.text('الجسم كاملاً أ'), findsOneWidget);
    expect(find.text('التمارين الجاهزة'), findsWidgets);
    expect(find.text('بريميوم'), findsOneWidget);
    expect(
      Directionality.of(
        tester.element(find.byKey(const Key('free-workouts-list'))),
      ),
      TextDirection.rtl,
    );
  });

  testWidgets('an unknown release id shows not-found in the preview', (
    tester,
  ) async {
    await open(tester);
    h.container
        .read(routerProvider)
        .go(AzmRoutes.freeWorkoutPreviewLocation('no-such-release'));
    await tester.pumpAndSettle();
    expect(find.text('This workout is no longer available.'), findsOneWidget);
    expect(
      AzmRoutes.freeWorkoutPreviewLocation(
        FreeWorkoutFixtures.fullBodyAReleaseId,
      ),
      '/workout?release=${FreeWorkoutFixtures.fullBodyAReleaseId}',
    );
  });

  group('UX2', () {
    testWidgets('QA2-F22: an empty read has its own message and no retry', (
      tester,
    ) async {
      await open(tester, backend: _EmptyListingBackend());
      final empty = find.byKey(const Key('free-workouts-empty'));
      expect(empty, findsOneWidget);
      expect(
        find.descendant(
          of: empty,
          matching: find.text('No free workouts are available right now.'),
        ),
        findsOneWidget,
      );
      expect(
        find.text('Pick a body area and level and train without a programme'),
        findsNothing,
      );
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('QA2-F16: an Arabic row label uses the Arabic comma', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await open(tester, locale: AzmLocales.arabic);
      final label = tester
          .getSemantics(find.byKey(const Key('free-workout-full-body-a')))
          .label;
      expect(label, startsWith('الجسم كاملاً أ، '));
      expect(label, isNot(contains(', ')));
      handle.dispose();
    });

    testWidgets('QA2-F31: a selected chip draws its selection', (tester) async {
      await open(tester);
      ChoiceChip chip(String key) =>
          tester.widget<ChoiceChip>(find.byKey(Key(key)));
      final surfaces = AzmSurfaces.light;
      final selected = chip('free-workout-focus-fullBody');
      expect(selected.selected, isTrue);
      expect(selected.side?.color, surfaces.accent);
      expect(selected.selectedColor, isNotNull);
      expect(selected.selectedColor, isNot(AzmTokens.surface));
      final other = chip('free-workout-focus-upperBody');
      expect(other.selected, isFalse);
      expect(other.side?.color, surfaces.cardBorder);
    });

    testWidgets('QA2-F26: the free preview shows its loading state', (
      tester,
    ) async {
      final release = Completer<WorkoutReleaseView?>();
      h = WorkoutHarness(
        overrides: <Override>[
          workoutReleaseProvider.overrideWith((ref, id) => release.future),
        ],
      );
      await h.container.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      );
      await tester.pumpAndSettle();
      h.container
          .read(routerProvider)
          .go(
            AzmRoutes.freeWorkoutPreviewLocation(
              FreeWorkoutFixtures.fullBodyAReleaseId,
            ),
          );
      await tester.pump();
      await tester.pump();
      expect(find.text('Loading…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byKey(const Key('workout-start')), findsNothing);
    });
  });
}
