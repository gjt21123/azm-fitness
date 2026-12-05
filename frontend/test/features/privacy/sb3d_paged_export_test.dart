import 'dart:async';
import 'dart:io';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/data_rights.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/privacy/application/data_export_controller.dart';
import 'package:azm_app/features/privacy/data/data_export_files.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/privacy_test_support.dart';
import '../../support/reminder_test_support.dart';

/// Holds chosen calls (1-based, in arrival order) until the test releases
/// them, so progress, cancel and a change between pages can be seen.
class _PageHoldingBackend extends MockBackend {
  final Map<int, Completer<void>> holds = <int, Completer<void>>{};
  int _calls = 0;

  Completer<void> hold(int call) => holds[call] = Completer<void>();

  @override
  Future<DataExportPage> exportMyDataPage({
    required String clientRequestId,
    required List<String> sections,
    String? afterSessionId,
  }) async {
    final hold = holds.remove(++_calls);
    if (hold != null) await hold.future;
    return super.exportMyDataPage(
      clientRequestId: clientRequestId,
      sections: sections,
      afterSessionId: afterSessionId,
    );
  }
}

/// SB3d: the "Export my data" client on data-export 1.1.0's paged form. The
/// first call names every section, then `workout_sessions` is paged by
/// `next_after_session_id` until it is null, all with one request id (one
/// daily slot); a server error on a page is asked again for that page.
void main() {
  const email = 'sb3d@example.test';
  const timeout = AzmFailure(
    kind: AzmErrorKind.server,
    sqlState: '57014',
    httpStatus: 500,
  );
  final l10n = lookupAppL10n(AzmLocales.english);

  late _PageHoldingBackend backend;
  late FakeDataExportFiles files;
  late FakeExportSharer sharer;

  String seededId(int n) =>
      '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

  setUpAll(() async {
    // The summary formats dates; the widget tests get this from the app.
    await initializeDateFormatting('ar');
    await initializeDateFormatting('en');
  });

  setUp(() async {
    backend = _PageHoldingBackend()..addConfirmedAccount(email);
    await backend.signInWithPassword(email: email, password: 'password-123');
    files = FakeDataExportFiles();
    sharer = FakeExportSharer();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  List<Override> overrides() => <Override>[
    appConfigProvider.overrideWithValue(
      const AppConfig(
        backendMode: BackendMode.mock,
        supabaseUrl: '',
        supabasePublishableKey: '',
      ),
    ),
    mockBackendProvider.overrideWithValue(backend),
    workoutSessionStoreProvider.overrideWithValue(
      InMemoryWorkoutSessionStore(),
    ),
    themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
    dataExportFilesProvider.overrideWithValue(files),
    exportSharerProvider.overrideWithValue(sharer),
    ...reminderOverrides(
      store: InMemoryReminderStore(),
      scheduler: FakeReminderScheduler(),
    ),
  ];

  group('controller', () {
    late ProviderContainer container;
    late List<DataExportState> states;

    setUp(() {
      container = ProviderContainer(overrides: overrides());
      states = <DataExportState>[];
      container.listen<DataExportState>(
        dataExportControllerProvider,
        (_, next) => states.add(next),
        fireImmediately: true,
      );
    });

    tearDown(() => container.dispose());

    DataExportController controller() =>
        container.read(dataExportControllerProvider.notifier);

    DataExportPhase phase() =>
        container.read(dataExportControllerProvider).phase;

    List<String> writtenSessionIds() => <String>[
      for (final row
          in files.writes.single.export['workout_sessions']! as List<Object?>)
        (row! as Map<String, Object?>)['id']! as String,
    ];

    test(
      'a 1000-session export is ten pages, one request id, one file',
      () async {
        backend.seedExportSessions(1000);
        await controller().start(l10n, 'en');

        final calls = backend.exportPageCalls;
        expect(calls, hasLength(10));
        expect(calls.map((call) => call.requestId).toSet(), hasLength(1));
        expect(calls.first.sections, dataExportSections);
        expect(calls.first.afterSessionId, isNull);
        for (var page = 1; page < 10; page++) {
          expect(calls[page].sections, <String>['workout_sessions']);
          expect(calls[page].afterSessionId, seededId(page * 100));
        }

        final export = files.writes.single.export;
        expect(export.containsKey('page'), isFalse);
        expect(export.keys.toList(), <String>[
          'format',
          'format_version',
          'generated_at',
          'user_id',
          'locale',
          ...dataExportSections,
        ]);
        expect(writtenSessionIds(), <String>[
          for (var n = 1; n <= 1000; n++) seededId(n),
        ]);
        final sets = (export['workout_sessions']! as List<Object?>).fold<int>(
          0,
          (sum, row) =>
              sum +
              ((((row! as Map<String, Object?>)['exercises']! as List<Object?>)
                              .single!
                          as Map<String, Object?>)['set_logs']!
                      as List<Object?>)
                  .length,
        );
        expect(sets, 3000);
        // One slot: the file lists this one request.
        expect(export['export_requests'], hasLength(1));
        expect(
          (export['consents']! as List<Object?>),
          isNotEmpty,
          reason: 'the other sections come whole from the first call',
        );

        // Progress after each page but the last.
        expect(
          <int>[
            for (final state in states)
              if (state.phase == DataExportPhase.preparing) state.sessions,
          ],
          <int>[0, 100, 200, 300, 400, 500, 600, 700, 800, 900],
        );
        expect(phase(), DataExportPhase.shared);
        expect(files.present, isEmpty);
      },
    );

    test('an account with up to 100 sessions is one call', () async {
      backend.seedExportSessions(100);
      await controller().start(l10n, 'en');
      expect(backend.exportPageCalls, hasLength(1));
      expect(writtenSessionIds(), hasLength(100));
    });

    test(
      'a 57014 on a middle page is asked again for that page at once',
      () async {
        backend
          ..seedExportSessions(1000)
          ..failExportPage(5, timeout);
        await controller().start(l10n, 'en');

        final calls = backend.exportPageCalls;
        expect(calls, hasLength(11));
        expect(calls[4].afterSessionId, seededId(400));
        expect(calls[5].afterSessionId, seededId(400), reason: 'same page');
        expect(calls.map((call) => call.requestId).toSet(), hasLength(1));
        expect(
          states
              .where((state) => state.retrying)
              .map((state) => state.sessions),
          <int>[400],
        );
        expect(writtenSessionIds(), <String>[
          for (var n = 1; n <= 1000; n++) seededId(n),
        ]);
        expect(phase(), DataExportPhase.shared);
      },
    );

    test('a page failing twice stops; "Try again" continues from it', () async {
      backend
        ..seedExportSessions(1000)
        ..failExportPage(5, timeout, times: 2);
      await controller().start(l10n, 'en');

      final failed = container.read(dataExportControllerProvider);
      expect(failed.phase, DataExportPhase.failed);
      expect(failed.serverError, isTrue);
      expect(files.writes, isEmpty);
      expect(backend.exportPageCalls, hasLength(6));

      await controller().start(l10n, 'en');
      final calls = backend.exportPageCalls;
      expect(calls, hasLength(12));
      expect(
        calls[6].afterSessionId,
        seededId(400),
        reason: 'resumes at the failed page, not the first',
      );
      expect(calls.where((call) => call.afterSessionId == null), hasLength(1));
      expect(calls.map((call) => call.requestId).toSet(), hasLength(1));
      expect(writtenSessionIds(), <String>[
        for (var n = 1; n <= 1000; n++) seededId(n),
      ]);
      expect(phase(), DataExportPhase.shared);
    });

    test('a failed file write retries without asking again', () async {
      backend.seedExportSessions(250);
      files.failNextWrite = const FileSystemException('disk full');
      await controller().start(l10n, 'en');
      expect(phase(), DataExportPhase.failed);
      expect(backend.exportPageCalls, hasLength(3));

      await controller().start(l10n, 'en');
      expect(backend.exportPageCalls, hasLength(3), reason: 'pages kept');
      expect(writtenSessionIds(), hasLength(250));
      expect(phase(), DataExportPhase.shared);
    });

    test(
      'offline on a middle page sends nothing more; retry resumes',
      () async {
        backend
          ..seedExportSessions(250)
          ..failExportPage(2, const AzmFailure(kind: AzmErrorKind.network));
        await controller().start(l10n, 'en');
        expect(phase(), DataExportPhase.offline);
        expect(backend.exportPageCalls, hasLength(2), reason: 'no auto retry');

        await controller().start(l10n, 'en');
        final calls = backend.exportPageCalls;
        expect(calls.skip(2).map((call) => call.afterSessionId), <String>[
          seededId(100),
          seededId(200),
        ]);
        expect(writtenSessionIds(), hasLength(250));
      },
    );

    test('RATE_LIMITED on the first call is shown and not retried', () async {
      for (final id in <String>['e-1', 'e-2', 'e-3']) {
        await backend.exportMyDataPage(
          clientRequestId: id,
          sections: dataExportSections,
        );
      }
      await controller().start(l10n, 'en');
      final state = container.read(dataExportControllerProvider);
      expect(state.phase, DataExportPhase.rateLimited);
      expect(state.retryAfter, isNotNull);
      expect(backend.exportPageCalls, hasLength(4));
      expect(files.writes, isEmpty);
    });

    test(
      'cancel between pages asks no further page and writes nothing',
      () async {
        backend.seedExportSessions(500);
        final held = backend.hold(3);
        final running = controller().start(l10n, 'en');
        await pumpEventQueue();
        expect(container.read(dataExportControllerProvider).sessions, 200);

        controller().cancel();
        held.complete();
        await running;
        expect(phase(), DataExportPhase.intro);
        expect(backend.exportPageCalls, hasLength(3));
        expect(files.writes, isEmpty);

        // A later start begins again with the same request id: a free replay.
        await controller().start(l10n, 'en');
        final calls = backend.exportPageCalls;
        expect(calls[3].afterSessionId, isNull);
        expect(calls, hasLength(8));
        expect(calls.map((call) => call.requestId).toSet(), hasLength(1));
        expect(writtenSessionIds(), hasLength(500));
        expect(phase(), DataExportPhase.shared);
      },
    );

    test(
      'a cursor gone between pages restarts once with the same id',
      () async {
        backend.seedExportSessions(300);
        final held = backend.hold(2);
        final running = controller().start(l10n, 'en');
        await pumpEventQueue();
        // "Reset progress" on another device between pages.
        await backend.deleteTrainingHistory();
        held.complete();
        await running;

        final calls = backend.exportPageCalls;
        expect(calls.map((call) => call.afterSessionId), <String?>[
          null,
          seededId(100),
          null,
        ]);
        expect(calls.map((call) => call.requestId).toSet(), hasLength(1));
        expect(writtenSessionIds(), isEmpty);
        expect(phase(), DataExportPhase.shared);
      },
    );
  });

  group('mock refusals (data-export 1.1.0)', () {
    Matcher invalid(String field) => isA<AzmFailure>()
        .having((f) => f.code, 'code', AzmErrorCode.invalidArgument)
        .having((f) => f.details['field'], 'field', field);

    test('empty or unknown sections, and a cursor without sessions', () async {
      backend.seedExportSessions(150);
      await expectLater(
        backend.exportMyDataPage(clientRequestId: 'e-1', sections: const []),
        throwsA(invalid('p_sections')),
      );
      await expectLater(
        backend.exportMyDataPage(
          clientRequestId: 'e-1',
          sections: const <String>['account', 'passwords'],
        ),
        throwsA(invalid('p_sections')),
      );
      await expectLater(
        backend.exportMyDataPage(
          clientRequestId: 'e-1',
          sections: const <String>['account'],
          afterSessionId: seededId(100),
        ),
        throwsA(invalid('p_after_session_id')),
      );
      await expectLater(
        backend.exportMyDataPage(
          clientRequestId: 'e-1',
          sections: const <String>['workout_sessions'],
          afterSessionId: 'not-a-session',
        ),
        throwsA(invalid('p_after_session_id')),
      );
      // None took a slot: three new exports still fit.
      for (final id in <String>['e-1', 'e-2', 'e-3']) {
        final page = await backend.exportMyDataPage(
          clientRequestId: id,
          sections: const <String>['workout_sessions'],
        );
        expect(page.sessions, hasLength(100));
        expect(page.nextAfterSessionId, seededId(100));
        expect(page.body.keys, isNot(contains('account')));
      }
    });
  });

  group('progress line', () {
    /// Opens Privacy & your data, then the export sheet, and starts the
    /// export; returns with the first pages answered.
    Future<void> openAndStart(WidgetTester tester, Locale locale) async {
      final container = ProviderContainer(overrides: overrides());
      addTearDown(container.dispose);
      container.read(localeControllerProvider.notifier).select(locale);
      await container
          .read(sessionControllerProvider.notifier)
          .signInWithPassword(email: email, password: 'password-123');
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const AzmApp()),
      );
      await tester.pumpAndSettle();
      container
          .read(routerProvider)
          .go('${AzmRoutes.profilePath}/${AzmRoutes.profilePrivacyPath}');
      await tester.pumpAndSettle();
      for (final key in <String>['privacy-export', 'privacy-export-start']) {
        final finder = find.byKey(Key(key));
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        if (key == 'privacy-export') await tester.pumpAndSettle();
      }
      // The spinner never settles while a page is held.
      await tester.pump();
      await tester.pump();
    }

    for (final locale in AzmLocales.supported) {
      final arabic = locale.languageCode == 'ar';
      testWidgets('counts the sessions received (${locale.languageCode})', (
        tester,
      ) async {
        backend.seedExportSessions(250);
        final held = backend.hold(2);
        await openAndStart(tester, locale);

        expect(
          find.text(
            arabic
                ? 'جارٍ تجهيز ملفك… 100 تمرين حتى الآن'
                : 'Preparing your file… 100 workouts so far',
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('privacy-export-cancel')), findsOneWidget);

        held.complete();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('privacy-export-shared')), findsOneWidget);
        expect(files.writes.single.export['workout_sessions'], hasLength(250));
      });
    }

    testWidgets('a retried page says so', (tester) async {
      backend
        ..seedExportSessions(150)
        ..failExportPage(2, timeout);
      final held = backend.hold(3);
      await openAndStart(tester, AzmLocales.english);

      expect(
        find.text(
          'Part of your file is taking longer than usual. '
          'Trying that part again…',
        ),
        findsOneWidget,
      );
      held.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('privacy-export-shared')), findsOneWidget);
    });
  });
}
