import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:azm_app/features/workout/presentation/workout_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/golden_harness.dart';

/// SF2c goldens, Arabic RTL and English LTR, on a short phone viewport
/// (360 × 560 logical): the programme detail with its enrol action pinned
/// as a footer under the scrolling plan (SF2b finding 3), and the workout
/// preview with one exercise swapped for its named alternative (DEF-07)
/// and the sheet ⇄ opens (PF1: the RX1 replace sheet).
void main() {
  setUpAll(loadAzmGoldenFonts);

  const warmupItem = 'c1000000-0000-4000-8000-000000000041';
  const pushUpRelease = '5f1e9b1c-2c1a-4f5e-9d4b-0f9e6f0a1a02';

  ProviderContainer container(Locale locale, MockBackend backend) {
    final c = ProviderContainer(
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
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
        // PRG2-F04: the fixture previews day 2 directly (the mock does not
        // enforce the sequence either).
        previewSequenceLockProvider.overrideWithValue(false),
      ],
    );
    c.read(localeControllerProvider.notifier).select(locale);
    return c;
  }

  Future<ProviderContainer> pumpApp(
    WidgetTester tester,
    Locale locale, {
    bool enrolled = false,
  }) async {
    tester.view.physicalSize = const Size(1080, 1680);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final backend = MockBackend();
    if (enrolled) {
      await backend.enrollInProgram(
        clientEnrollmentId: '3c2c7e1e-8f3a-4b7d-9a1e-6c5d4b3a2f10',
        programReleaseId: MockBackend.knownProgramReleaseId,
      );
    }
    final c = container(locale, backend);
    addTearDown(c.dispose);
    await c.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    return c;
  }

  for (final locale in AzmLocales.supported) {
    final label = locale.languageCode;

    testWidgets('programme detail, pinned enrol footer ($label)', (
      tester,
    ) async {
      final c = await pumpApp(tester, locale);
      c
          .read(routerProvider)
          .go(programDetailLocation(MockBackend.knownProgramReleaseId));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('program-action-footer')), findsOneWidget);

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/sf2c_program_footer_$label.png'),
      );
    });

    testWidgets('workout preview, one exercise swapped ($label)', (
      tester,
    ) async {
      final c = await pumpApp(tester, locale, enrolled: true);
      c
          .read(routerProvider)
          .go(workoutPreviewLocation('d1000000-0000-4000-8000-000000000002'));
      await tester.pumpAndSettle();
      // RP3b (p093): the taller sheet header puts the rows lower.
      await tester.scrollUntilVisible(
        find.byKey(const Key('workout-preview-substitute-$warmupItem')),
        100,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('workout-preview')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('workout-preview-substitute-$warmupItem')),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/sf2c_substitution_sheet_$label.png'),
      );

      // PF1: ⇄ opens the RX1 replace sheet; the push-up is found by name
      // and, as the squat's named alternative, stays an SF2c substitution.
      await tester.tap(find.byKey(const Key('replace-clear')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('replace-search')), 'push');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('replace-all-$pushUpRelease')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('workout-preview-item-$warmupItem')),
      );
      await tester.pumpAndSettle();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/sf2c_preview_swapped_$label.png'),
      );
    });
  }
}
