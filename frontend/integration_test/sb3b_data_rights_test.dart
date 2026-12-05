import 'dart:io';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/errors/failure_messages.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/privacy/data/data_export_files.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import 'support/e2e_support.dart';

/// SB3b on the device, on contract mocks (RFC-0005 §I.2 client tests):
///
///   flutter test integration_test/sb3b_data_rights_test.dart -d DEVICE
///
/// 1. Export (English LTR): the two files are written by the real
///    `path_provider` into the app's cache directory, handed to the share
///    step, and gone from the device afterwards. The share step is a
///    recorder so the run needs no hand on the system sheet; set
///    `--dart-define=AZM_E2E_REAL_SHARE=true` to open the real
///    `share_plus` sheet instead (dismiss it with Back from the host:
///    `adb shell input keyevent 4`), which leaves "File ready".
/// 2. Withdraw, then re-consent (Arabic RTL): "Stop recording my training"
///    destroys the history; a start is then refused with the renew path;
///    "Resume recording" accepts the health notice again and a start works.
///
/// Each `SHOT <name>` line is followed by a hold for a host
/// `adb exec-out screencap`. Written and compiled in SB3b; awaiting the
/// batched device round DV3.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const realShare = bool.fromEnvironment('AZM_E2E_REAL_SHARE');
  const hold = Duration(seconds: 5);
  const email = 'sb3b-device@example.test';
  const location = '${AzmRoutes.profilePath}/${AzmRoutes.profilePrivacyPath}';
  const dayOne = 'd1000000-0000-4000-8000-000000000001';

  Future<ProviderContainer> boot(
    MockBackend backend,
    Locale locale, {
    ExportSharer? sharer,
  }) async {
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
        if (sharer != null) exportSharerProvider.overrideWithValue(sharer),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    await container
        .read(sessionControllerProvider.notifier)
        .signInWithPassword(email: email, password: 'password-123');
    return container;
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    mark('SHOT $name');
    await tester.pump(hold);
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('export: cache files, shared, then removed', (tester) async {
    final backend = MockBackend()..addConfirmedAccount(email);
    final recorder = _CheckingSharer();
    final container = await boot(
      backend,
      const Locale('en'),
      sharer: realShare ? null : recorder,
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(location);
    await shot(tester, 'sb3b_privacy_en');

    await tapKey(tester, 'privacy-export');
    await shot(tester, 'sb3b_export_intro_en');
    await tapKey(tester, 'privacy-export-start');
    await pumpUntil(
      tester,
      () =>
          find
              .byKey(const Key('privacy-export-shared'))
              .evaluate()
              .isNotEmpty ||
          find.byKey(const Key('privacy-export-ready')).evaluate().isNotEmpty,
      reason: 'the export to finish',
    );
    await shot(tester, 'sb3b_export_result_en');

    final cache = (await getTemporaryDirectory()).path;
    final folder = Directory('$cache/${DataExportFiles.folderName}');
    if (realShare) {
      // Dismissed from the host: "File ready" keeps both files until Done.
      expect(find.byKey(const Key('privacy-export-ready')), findsOneWidget);
      expect(folder.listSync(), hasLength(2));
      await tapKey(tester, 'privacy-export-done');
    } else {
      expect(recorder.paths, hasLength(2));
      for (final path in recorder.paths) {
        expect(path, startsWith(cache));
      }
      expect(recorder.existedWhenShared, isTrue);
      expect(find.byKey(const Key('privacy-export-shared')), findsOneWidget);
    }
    await tester.pumpAndSettle();
    expect(folder.existsSync(), isFalse, reason: 'removed after sharing');
  });

  testWidgets('withdraw stops recording; re-consent starts it again', (
    tester,
  ) async {
    final backend = MockBackend()..addConfirmedAccount(email);
    final container = await boot(backend, const Locale('ar'));
    addTearDown(container.dispose);
    final enrolment = await backend.enrollInProgram(
      clientEnrollmentId: 'sb3b-device-enrol',
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(location);
    await shot(tester, 'sb3b_privacy_ar');

    await tapKey(tester, 'privacy-recording');
    await tapKey(tester, 'privacy-withdraw-sheet-confirm');
    await shot(tester, 'sb3b_withdraw_sheet_ar');
    await tapKey(tester, 'privacy-withdraw-sheet-submit');
    await shot(tester, 'sb3b_withdraw_done_ar');
    expect(backend.healthNoticeWithdrawn, isTrue);
    await tapKey(tester, 'privacy-withdraw-sheet-close');

    // The server refuses a start; the message is the renew path.
    final l10n = await AppL10n.delegate.load(const Locale('ar'));
    try {
      await backend.startWorkout(
        clientSessionId: 'sb3b-device-session',
        enrollmentId: enrolment.enrollmentId,
        programDayId: dayOne,
        startedAt: DateTime.now().toUtc(),
      );
      fail('the start should be refused while recording is stopped');
    } on AzmFailure catch (failure) {
      expect(failure.isConsentNotInForce, isTrue);
      expect(failure.localizedMessage(l10n), l10n.privacyRecordingPausedError);
    }

    await tapKey(tester, 'privacy-recording');
    await tapKey(tester, 'privacy-renew-sheet-confirm');
    await shot(tester, 'sb3b_renew_sheet_ar');
    await tapKey(tester, 'privacy-renew-sheet-submit');
    await shot(tester, 'sb3b_renew_done_ar');
    expect(backend.healthNoticeWithdrawn, isFalse);
    await tapKey(tester, 'privacy-renew-sheet-close');

    final again = await backend.enrollInProgram(
      clientEnrollmentId: 'sb3b-device-enrol-2',
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    final started = await backend.startWorkout(
      clientSessionId: 'sb3b-device-session-2',
      enrollmentId: again.enrollmentId,
      programDayId: dayOne,
      startedAt: DateTime.now().toUtc(),
    );
    expect(started.created, isTrue);
  });
}

/// The share step as a recorder that checks both files are really on disk
/// when they are handed over.
class _CheckingSharer implements ExportSharer {
  List<String> paths = const <String>[];
  bool existedWhenShared = false;

  @override
  Future<ExportShareOutcome> share(
    List<String> paths, {
    String? subject,
  }) async {
    this.paths = List<String>.of(paths);
    existedWhenShared = paths.every((path) => File(path).existsSync());
    return ExportShareOutcome.shared;
  }
}
