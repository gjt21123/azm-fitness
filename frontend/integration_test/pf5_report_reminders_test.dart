import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart';
import 'package:azm_app/features/profile/presentation/settings_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/e2e_support.dart';

/// PF5 on the device (D-056), on contract mocks: the Report with nothing
/// logged and no weight log kept (p114/p115), "Log" explaining instead of
/// opening a sheet, the reminders page title, card styling and its clock
/// (p123), the dial from the card (p124), and the language dialog (p128),
/// in Arabic RTL and English LTR. The real notification permission flows
/// (RM2: "Later" on a posted notification, the app settings after a
/// permanent denial) are manual device steps in the PF5 handoff.
///
///   flutter test integration_test/pf5_report_reminders_test.dart -d DEVICE
///
/// Each `SHOT <name>` line is followed by a hold so the host can take an
/// `adb exec-out screencap` of that screen for the side-by-side.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const hold = Duration(seconds: 5);

  Future<ProviderContainer> boot(Locale locale) async {
    final container = ProviderContainer(
      overrides: <Override>[
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        mockBackendProvider.overrideWithValue(MockBackend()),
        bodyMetricsAccessProvider.overrideWithValue(BodyMetricsAccess.device),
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

  for (final locale in AzmLocales.supported) {
    final code = locale.languageCode;

    testWidgets('PF5 Report, reminders and language ($code)', (tester) async {
      final container = await boot(locale);
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();

      container.read(routerProvider).go(AzmRoutes.progressPath);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('progress-totals-section')), findsOneWidget);
      await shot(tester, 'pf5_report_top_$code');
      await tester.ensureVisible(find.byKey(const Key('report-bmi-card')));
      await shot(tester, 'pf5_report_scrolled_$code');
      await tester.ensureVisible(find.byKey(const Key('report-weight-log')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('report-weight-log')));
      await tester.pumpAndSettle();
      // BOD1a (RFC-0007 A1 §2): a guest's sheet opens and keeps the value
      // on this phone.
      expect(find.byKey(const Key('weight-log-sheet')), findsOneWidget);
      await shot(tester, 'pf5_report_log_guest_$code');
      await tester.tap(find.byKey(const Key('body-metric-save')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weight-log-sheet')), findsNothing);
      await shot(tester, 'bod1a_report_guest_saved_$code');

      container.read(routerProvider).go(AzmRoutes.remindersFullPath);
      await tester.pumpAndSettle();
      // The primer opens by itself while the OS was never asked.
      final later = find.byKey(const Key('reminder-explain-not-now'));
      if (later.evaluate().isNotEmpty) {
        await tester.tap(later);
        await tester.pumpAndSettle();
      }
      await shot(tester, 'pf5_reminders_$code');

      unawaitedDialog(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('language-dialog')), findsOneWidget);
      await shot(tester, 'pf5_language_dialog_$code');
      await tester.tap(find.byKey(Key('language-option-$code')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('language-dialog')), findsNothing);
    });
  }
}

/// Opens the language dialog over the current page.
void unawaitedDialog(WidgetTester tester) {
  // ignore: discarded_futures
  showLanguageDialog(tester.element(find.byType(Scaffold).last)).ignore();
}
