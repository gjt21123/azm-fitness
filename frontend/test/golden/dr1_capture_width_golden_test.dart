import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';
import '../support/workout_test_harness.dart';

/// DR1 (D-060 Q2): a representative set at the reference's capture width,
/// 425 dp (the 425 dp test phone, 1264 × 2736 px at density 476), where the
/// reference's dp apply unscaled: Home (p002), Discover (p087/p132), the
/// workout preview (p093/p137), the player (p097), Settings (p117/p134)
/// and the rest-timer sheet (p036: the wheel band, the compact switch and
/// the solid confirm), in Arabic RTL and English LTR. The 360 dp goldens
/// of the same screens stay the narrow-phone check. Rendered on Windows
/// (`flutter.yml` golden policy); no PNG is committed from Linux.
void main() {
  setUpAll(loadAzmGoldenFonts);

  late WorkoutHarness h;

  Future<void> pumpApp(WidgetTester tester, Locale locale) async {
    useAzmGoldenWidth(tester, AzmGoldenWidth.capture);
    h.container.read(localeControllerProvider.notifier).select(locale);
    await h.container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: h.container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> go(WidgetTester tester, String location) async {
    h.container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> shot(String name) => expectLater(
    find.byType(AzmApp),
    matchesGoldenFile('goldens/dr1_${name}_425.png'),
  );

  for (final locale in AzmLocales.supported) {
    final l = locale.languageCode;

    group('DR1 at 425 dp ($l)', () {
      setUp(() => h = WorkoutHarness());
      tearDown(() => h.dispose());

      testWidgets('the view is the capture width', (tester) async {
        await pumpApp(tester, locale);
        final context = tester.element(find.byType(Scaffold).first);
        expect(MediaQuery.sizeOf(context).width, closeTo(424.9, 0.1));
      });

      testWidgets('Home', (tester) async {
        await h.enroll();
        await pumpApp(tester, locale);
        await go(tester, AzmRoutes.homePath);
        await shot('home_$l');
      });

      testWidgets('Discover', (tester) async {
        await pumpApp(tester, locale);
        await go(tester, AzmRoutes.exercisesPath);
        await shot('discover_$l');
      });

      testWidgets('workout preview', (tester) async {
        await h.enroll();
        await pumpApp(tester, locale);
        await go(tester, workoutPreviewLocation(Fixture.dayTwo));
        await shot('preview_$l');
      });

      testWidgets('rest-timer sheet, custom', (tester) async {
        await h.enroll();
        await pumpApp(tester, locale);
        await go(tester, workoutPreviewLocation(Fixture.dayTwo));
        await tap(tester, 'workout-preview-settings');
        await tap(tester, 'workout-settings-sheet-rest');
        await tap(tester, 'rest-timer-custom');
        await shot('rest_sheet_$l');
      });

      testWidgets('player, timed set half done', (tester) async {
        await h.enroll();
        await pumpApp(tester, locale);
        await go(tester, workoutPreviewLocation(Fixture.dayTwo));
        await tap(tester, 'workout-start');
        for (var i = 0; i < 30; i++) {
          h.clock.advance(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
        }
        await tester.pump();
        await shot('player_$l');
        await h.settle();
        h.dispose();
      });

      testWidgets('Settings', (tester) async {
        await pumpApp(tester, locale);
        await go(tester, AzmRoutes.profilePath);
        await shot('settings_$l');
      });
    });
  }
}
