import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// RP2b on the device, on contract mocks (D-048, 1.8.0): Home's streak
/// flame and screen (`p011`), search browse, a filter and no results
/// (`p012`–`p015`), the weekly-goal editor and its first-day sheet
/// (`p009`/`p010`), body focus (`p065`), the challenge list (`p016`) and
/// the plan map's level picker (`p040`/`p141`), in Arabic RTL and English
/// LTR.
///
///   flutter test integration_test/rp2b_home_plan_test.dart -d DEVICE
///
/// Each `SHOT <name>` line is followed by a hold so the host can take an
/// `adb exec-out screencap` of that screen for the side-by-side with the
/// reference.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const hold = Duration(seconds: 5);

  Future<ProviderContainer> boot(MockBackend backend, Locale locale) async {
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
        deviceProfileStoreProvider.overrideWithValue(
          InMemoryDeviceProfileStore(),
        ),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    await container.read(sessionControllerProvider.notifier).signIn();
    return container;
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    mark('SHOT $name');
    await tester.pump(hold);
  }

  Future<void> tapLocalizedBack(WidgetTester tester, String screenKey) async {
    final screen = find.byKey(Key(screenKey));
    expect(screen, findsOneWidget);
    final label = MaterialLocalizations.of(tester.element(screen))
        .backButtonTooltip;
    final back = find.descendant(of: screen, matching: find.byTooltip(label));
    expect(back, findsOneWidget);
    await tapReliably(tester, back, until: () => screen.evaluate().isEmpty);
    expect(screen, findsNothing);
  }

  for (final locale in AzmLocales.supported) {
    final code = locale.languageCode;

    testWidgets('RP2b Home, search, goal, challenges, level picker ($code)', (
      tester,
    ) async {
      final backend = MockBackend();
      await backend.enrollInProgram(
        clientEnrollmentId: 'rp2b-device-enrollment',
        programReleaseId: MockBackend.knownProgramReleaseId,
      );
      final container = await boot(backend, locale);
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      await shot(tester, '${code}_home_top');

      // Streak (p011).
      await tapReliably(tester, find.byKey(const Key('home-streak')));
      expect(find.byKey(const Key('home-streak-screen')), findsOneWidget);
      await shot(tester, '${code}_streak');
      // WidgetTester.pageBack hard-codes the English tooltip "Back".
      // Exercise this page's actual localized toolbar action in both locales.
      await tapLocalizedBack(tester, 'home-streak-screen');
      expect(find.byKey(const Key('home')), findsOneWidget);

      // Search (p012–p015).
      await tapReliably(tester, find.byKey(const Key('home-search')));
      expect(find.byKey(const Key('search-screen')), findsOneWidget);
      expect(find.byKey(const Key('search-browse')), findsOneWidget);
      await shot(tester, '${code}_search_browse');
      await tapReliably(tester, find.byKey(const Key('search-level-beginner')));
      expect(find.byKey(const Key('search-filter-results')), findsOneWidget);
      await shot(tester, '${code}_search_filter');
      await tapLocalizedBack(tester, 'search-filter-results');
      expect(find.byKey(const Key('search-screen')), findsOneWidget);
      expect(find.byKey(const Key('search-browse')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('search-field')), 'plank');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search-no-results')), findsOneWidget);
      await shot(tester, '${code}_search_no_results');
      await tapReliably(tester, find.byKey(const Key('search-cancel')));
      expect(find.byKey(const Key('search-screen')), findsNothing);
      expect(find.byKey(const Key('home')), findsOneWidget);

      // Weekly-goal editor and first-day sheet (p009/p010).
      await tapReliably(tester, find.byKey(const Key('home-weekly-goal-edit')));
      expect(find.byKey(const Key('home-goal-editor')), findsOneWidget);
      await shot(tester, '${code}_goal_editor');
      await tapReliably(tester, find.byKey(const Key('home-goal-days-4')));
      await tapReliably(tester, find.byKey(const Key('home-goal-first-day')));
      expect(
        find.byKey(const Key('home-goal-first-day-sheet')),
        findsOneWidget,
      );
      await shot(tester, '${code}_goal_first_day');
      await tapReliably(tester, find.byKey(const Key('home-goal-first-day-7')));
      await tapReliably(
        tester,
        find.byKey(const Key('home-goal-first-day-save')),
      );
      await tapReliably(tester, find.byKey(const Key('home-goal-save')));
      expect(find.byKey(const Key('home-goal-editor')), findsNothing);
      expect(
        container.read(sessionControllerProvider).profile?.trainingDaysPerWeek,
        4,
      );

      // Body focus (p065).
      await tester.scrollUntilVisible(
        find.byKey(const Key('home-levels')),
        300,
        scrollable: find
            .descendant(
              of: find.byKey(const Key('home')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await shot(tester, '${code}_body_focus');

      // Challenge list (p016) and the plan's level picker (p040/p141).
      container.read(routerProvider).go(AzmRoutes.programsPath);
      await tester.pumpAndSettle();
      await shot(tester, '${code}_challenge_list');
      container
          .read(routerProvider)
          .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('program-schedule')), findsOneWidget);
      await shot(tester, '${code}_plan_map');
      // D-063: relative difficulty is owned by the pinned Plan controls.
      await tapReliably(
        tester,
        find.byKey(const Key('schedule-plan-controls')),
      );
      expect(find.byKey(const Key('schedule-controls-sheet')), findsOneWidget);
      await tapReliably(
        tester,
        find.byKey(const Key('adjust-plan-entry')),
        until: () =>
            find.byKey(const Key('adjust-plan-sheet')).evaluate().isNotEmpty,
      );
      expect(find.byKey(const Key('adjust-plan-sheet')), findsOneWidget);
      await shot(tester, '${code}_level_picker');
    });
  }
}
