import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/domain/workout_music.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// MUS1 (D-048): the player's music sheet (`p095`/`p039`), empty and with
/// an imported playlist playing, in Arabic RTL and English LTR at a
/// 360 × 780 dp phone (100 %; the playlist also at 200 %). Rendered on
/// Windows (`flutter.yml` golden policy); no PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  late WorkoutHarness h;

  Future<void> openSheet(
    WidgetTester tester,
    Locale locale, {
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    await h.enroll();
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(tester.view)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    h.container.read(routerProvider).go(workoutPreviewLocation(Fixture.dayTwo));
    await tester.pumpAndSettle();
    for (final key in <String>['workout-start', 'player-music']) {
      final finder = find.byKey(Key(key));
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }
  }

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/mus1_$name.png'),
  );

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    group('MUS1 ($l)', () {
      setUp(() => h = WorkoutHarness());
      tearDown(() => h.dispose());

      testWidgets('music sheet, empty playlist', (tester) async {
        await openSheet(tester, locale);
        await shot('music_sheet_empty_${l}_100');
        await h.settle();
      });

      for (final scale in <double>[1, 2]) {
        final s = scale == 1 ? '100' : '200';
        testWidgets('music sheet, playlist playing ($s %)', (tester) async {
          h.musicStore.value = const WorkoutMusicLibrary(
            tracks: <MusicTrack>[
              MusicTrack(id: 'a', name: 'Morning Run', path: '/m/a.mp3'),
              MusicTrack(id: 'b', name: 'إيقاع التمرين', path: '/m/b.mp3'),
              MusicTrack(id: 'c', name: 'Cool Down Mix', path: '/m/c.mp3'),
            ],
          );
          await openSheet(tester, locale, textScale: scale);
          await shot('music_sheet_playing_${l}_$s');
          await h.settle();
        });
      }
    });
  }
}
