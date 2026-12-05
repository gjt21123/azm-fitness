import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/media/media_disk_cache.dart';
import 'package:azm_app/core/media/media_resolver.dart';
import 'package:azm_app/core/media/media_selection.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/catalog.dart';
import 'package:azm_app/core/ui/azm_media_slot.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/home/data/launch_promo_store.dart';
import 'package:azm_app/features/workout/application/workout_clock.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/content_backed.dart';
import '../support/fake_media_slot_source.dart';
import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// MEDIA1 (RFC-0011 §C.5, DR2-F03/F04) at the capture width (425 dp, D-060
/// Q2), Arabic RTL and English LTR:
///
/// - **Unbound** (the mock source, as every build until the ART4 batches are
///   imported): the player's loop well, the rest card's poster well and the
///   info sheet's loop well still render DR2's light slot through the
///   resolver.
/// - **Bound** (a stand-in "photo" bound by stable section key): Discover's light
///   banners draw the resolved picture under DR2-F04's light scrim, so the
///   dark titles stay readable.
///
/// Rendered on Windows (`flutter.yml` golden policy); no PNG is committed
/// from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);
  final content = AzmContent.load();

  WorkoutHarness harness({List<Override> extra = const <Override>[]}) {
    final clock = ManualWorkoutClock();
    return WorkoutHarness(
      clock: clock,
      backend: MockBackend(clock: () => clock.now()),
      overrides: <Override>[
        launchPromoStoreProvider.overrideWithValue(MemoryLaunchPromoStore()),
        ...extra,
      ],
    );
  }

  /// A dark stand-in photo, the worst case for dark text.
  List<Override> boundBanners(FakeMediaSlotSource source) => <Override>[
    mediaSlotSourceProvider.overrideWithValue(source),
    mediaCacheProvider.overrideWithValue(InMemoryMediaCache()),
    mediaDownloaderProvider.overrideWithValue(
      (url) async => Uint8List.fromList(<int>[1]),
    ),
    mediaPictureBuilderProvider.overrideWithValue(
      (context, media, onError) => DecoratedBox(
        key: ValueKey(media.key),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: <Color>[Color(0xFF263238), Color(0xFF546E7A)],
          ),
        ),
      ),
    ),
  ];

  Future<void> pumpApp(
    WidgetTester tester,
    WorkoutHarness h,
    Locale locale,
  ) async {
    useAzmGoldenWidth(tester, AzmGoldenWidth.capture);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> go(
    WorkoutHarness h,
    WidgetTester tester,
    String location,
  ) async {
    h.container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Future<void> startWorkout(
    WorkoutHarness h,
    WidgetTester tester,
    Locale locale,
  ) async {
    await h.enroll();
    await pumpApp(tester, h, locale);
    await go(h, tester, workoutPreviewLocation(Fixture.dayTwo));
    final start = find.byKey(const Key('workout-start'));
    await tester.ensureVisible(start);
    await tester.pumpAndSettle();
    await tester.tap(start);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/media1_${name}_425.png'),
  );

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    group('MEDIA1 at 425 dp ($l)', () {
      testWidgets('unbound: the player loop well is the light slot', (
        tester,
      ) async {
        final h = harness();
        await startWorkout(h, tester, locale);
        expect(find.byKey(const Key('player-work')), findsOneWidget);
        await shot('player_unbound_$l');
        await h.settle();
        h.dispose();
      });

      testWidgets('unbound: the rest card poster well is the light slot', (
        tester,
      ) async {
        final h = harness();
        await startWorkout(h, tester, locale);
        // The 60 s squat completes itself; the first push-up set opens its
        // rest (as `sd3b_workout_player_golden_test.dart`).
        for (var i = 0; i < 60; i++) {
          h.clock.advance(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
        }
        await h.controller.logSet(reps: 10, loadKg: 5);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byKey(const Key('player-rest')), findsOneWidget);
        await shot('rest_unbound_$l');
        await h.settle();
        h.dispose();
      });

      testWidgets('unbound: the info sheet loop well is the light slot', (
        tester,
      ) async {
        final h = harness();
        await startWorkout(h, tester, locale);
        await tester.tap(find.byKey(const Key('player-instructions')));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await shot('info_unbound_$l');
        await h.settle();
        h.dispose();
      });

      testWidgets('bound: Discover banners under the light scrim (DR2-F04)', (
        tester,
      ) async {
        // Use the same published sections/listings as the Discover goldens.
        // Exact-key bindings must not accept translated titles or an
        // identity-free built-in collection (covered by the widget suite).
        final source = FakeMediaSlotSource(<String, List<MediaSlotFile>>{
          for (final key in <String>[
            'discover-stay-active',
            'discover-with-equipment',
          ])
            key: <MediaSlotFile>[
              MediaSlotFile(
                variant: ModelVariant.neutral,
                role: 'banner',
                objectPath: 'golden/section/$key/banner-v01.webp',
                kind: MediaKind.image,
              ),
            ],
        });
        final clock = ManualWorkoutClock();
        final h = WorkoutHarness(
          clock: clock,
          backend: ContentMockBackend(content, clock: () => clock.now()),
          overrides: <Override>[
            launchPromoStoreProvider.overrideWithValue(
              MemoryLaunchPromoStore(),
            ),
            ...boundBanners(source),
          ],
        );
        h.backend.freeAccessUntil = DateTime.utc(2099);
        addTearDown(h.dispose);
        await pumpApp(tester, h, locale);
        await go(h, tester, AzmRoutes.exercisesPath);
        await tester.pump();
        await tester.pumpAndSettle();
        // The seeded featured workout opens a first-launch offer above
        // Discover. Dismiss it before verifying the visible banner.
        final promoClose = find.byKey(const Key('home-promo-close'));
        await tester.tap(promoClose);
        await tester.pumpAndSettle();
        expect(promoClose, findsNothing);
        const mediaKey = AzmMediaKey.section('discover-stay-active');
        expect(
          find.descendant(
            of: find.byKey(const Key('discover-stay-active')),
            matching: find.byKey(const ValueKey(mediaKey)),
          ),
          findsOneWidget,
        );
        expect(
          source.reads
              .where((read) => read.$1 == AzmMediaSubject.section)
              .expand((read) => read.$2),
          contains(mediaKey.id),
        );
        await shot('discover_bound_$l');
      });
    });
  }
}
