import 'dart:convert';
import 'dart:io';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/privacy/data/data_export_files.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

import 'support/e2e_support.dart';

/// Reads the JSON file from the device's cache when it is shared.
class _ReadingSharer implements ExportSharer {
  Map<String, Object?>? export;
  int htmlBytes = 0;

  @override
  Future<ExportShareOutcome> share(
    List<String> paths, {
    String? subject,
  }) async {
    final json = paths.singleWhere((path) => path.endsWith('.json'));
    export =
        jsonDecode(await File(json).readAsString()) as Map<String, Object?>;
    htmlBytes = await File(paths.singleWhere((path) => path.endsWith('.html')))
        .length();
    return ExportShareOutcome.shared;
  }
}

/// SB3d on the device, on contract mocks (data-export 1.1.0):
///
///   flutter test integration_test/sb3d_paged_export_test.dart -d DEVICE
///
/// A 1000-session account is exported in Arabic RTL as ten paged calls with
/// one request id; the progress line counts the sessions; the JSON written
/// by the real `path_provider` holds all 1000 in order, and the files are
/// gone afterwards. `SHOT <name>` lines hold for a host screencap. Written
/// and compiled in SB3d; awaiting the batched device round DV3.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const email = 'sb3d-device@example.test';
  const location = '${AzmRoutes.profilePath}/${AzmRoutes.profilePrivacyPath}';

  testWidgets('a 1000-session export pages, assembles and is removed', (
    tester,
  ) async {
    final backend = MockBackend(latency: const Duration(milliseconds: 300))
      ..addConfirmedAccount(email)
      ..seedExportSessions(1000);
    final sharer = _ReadingSharer();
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
        exportSharerProvider.overrideWithValue(sharer),
      ],
    );
    addTearDown(container.dispose);
    container
        .read(localeControllerProvider.notifier)
        .select(const Locale('ar'));
    await container
        .read(sessionControllerProvider.notifier)
        .signInWithPassword(email: email, password: 'password-123');
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    container.read(routerProvider).go(location);
    await tester.pumpAndSettle();

    for (final key in <String>['privacy-export', 'privacy-export-start']) {
      final finder = find.byKey(Key(key));
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      if (key == 'privacy-export') await tester.pumpAndSettle();
    }
    await pumpUntil(
      tester,
      () => find.textContaining('500').evaluate().isNotEmpty,
      reason: 'the progress line to count 500 sessions',
    );
    mark('SHOT sb3d_export_progress_ar');
    await pumpUntil(
      tester,
      () =>
          find.byKey(const Key('privacy-export-shared')).evaluate().isNotEmpty,
      reason: 'the export to finish',
    );

    final calls = backend.exportPageCalls;
    expect(calls, hasLength(10));
    expect(calls.map((call) => call.requestId).toSet(), hasLength(1));
    final sessions = sharer.export!['workout_sessions']! as List<Object?>;
    expect(sessions, hasLength(1000));
    expect(sharer.export!.containsKey('page'), isFalse);
    expect(sharer.htmlBytes, greaterThan(0));
    final cache = (await getTemporaryDirectory()).path;
    final folder = Directory('$cache/${DataExportFiles.folderName}');
    expect(folder.existsSync(), isFalse, reason: 'removed after sharing');
  });
}
