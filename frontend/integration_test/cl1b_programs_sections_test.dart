import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/mocks/program_listing_fixtures.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// CL1b on the device, on contract mocks (RFC-0009 §I): the challenge list
/// with its goal tabs and the "Customised for you" card, the level picker
/// before enrolment, and a level switch of the enrolled plan, in Arabic RTL
/// and English LTR. The live leg against development (26 catalog rows, no
/// template in the list, the lookup by pair, the Home sections) is the
/// coordinator's follow-up (DV3, CL1b-F01).
///
///   flutter test integration_test/cl1b_programs_sections_test.dart -d DEVICE
///
/// Each `SHOT <name>` line is followed by a hold so the host can take an
/// `adb exec-out screencap` of that screen.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const hold = Duration(seconds: 5);

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    mark('SHOT $name');
    await tester.pump(hold);
  }

  Future<void> pickLevel(WidgetTester tester, String level) async {
    await tester.tap(find.byKey(const Key('program-level-entry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('program-level-option-$level')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('program-level-done')));
    await tester.pumpAndSettle();
  }

  for (final locale in AzmLocales.supported) {
    final code = locale.languageCode;

    testWidgets('CL1b challenge list, level picker and switch ($code)', (
      tester,
    ) async {
      final backend = MockBackend(programLevels: true);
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
      addTearDown(container.dispose);
      container.read(localeControllerProvider.notifier).select(locale);
      await container.read(sessionControllerProvider.notifier).signIn();
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();

      container.read(routerProvider).go(AzmRoutes.programsPath);
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          Key(
            'program-for-you-${ProgramListingFixtures.personalPlanReleaseId}',
          ),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('program-filter-fullBody')), findsOneWidget);
      await shot(tester, 'cl1b_challenge_list_$code');

      container
          .read(routerProvider)
          .go(programDetailLocation(MockBackend.knownProgramReleaseId));
      await tester.pumpAndSettle();
      await pickLevel(tester, 'advanced');
      expect(
        container
            .read(routerProvider)
            .routerDelegate
            .currentConfiguration
            .uri
            .toString(),
        programDetailLocation(
          ProgramListingFixtures.homeStartAdvancedReleaseId,
        ),
      );
      await shot(tester, 'cl1b_sibling_map_$code');

      await backend.enrollInProgram(
        clientEnrollmentId: '7d6c5b4a-0000-4000-8000-0000000001b1',
        programReleaseId: MockBackend.knownProgramReleaseId,
      );
      container
          .read(routerProvider)
          .go(programScheduleLocation(MockBackend.knownProgramReleaseId));
      await tester.pumpAndSettle();
      await pickLevel(tester, 'intermediate');
      final active = await backend.fetchActiveEnrollment(locale: code);
      expect(
        active?.release.id,
        ProgramListingFixtures.homeStartIntermediateReleaseId,
      );
      await shot(tester, 'cl1b_switched_$code');
    });
  }
}
