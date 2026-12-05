import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/data_rights.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/privacy/data/data_export_files.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/domain/reminder.dart';
import 'package:azm_app/features/workout/application/active_workout_controller.dart';
import 'package:azm_app/features/workout/data/workout_session_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/privacy_test_support.dart';
import '../../support/reminder_test_support.dart';

/// Holds the next consent read until the test releases it, so the loading
/// state can be seen.
class _HoldingBackend extends MockBackend {
  Completer<void>? holdConsents;

  @override
  Future<List<ConsentGrant>> fetchConsentStatus() async {
    final hold = holdConsents;
    holdConsents = null;
    if (hold != null) await hold.future;
    return super.fetchConsentStatus();
  }
}

class _CountingWorkoutStore extends InMemoryWorkoutSessionStore {
  int clears = 0;

  @override
  Future<void> clear() {
    clears++;
    return super.clear();
  }
}

/// SB3b (RFC-0005 §E): Settings → Privacy & your data on mocks, in Arabic
/// RTL and English LTR. Every state of §E.2: statuses, loading, error with
/// retry, offline with disabled actions that send nothing, the withdrawal
/// and its local wipe (§E.4, only after the server confirmed), renewal,
/// reset (SET-10), `CONSENT_STATE_INVALID`, `RATE_LIMITED`, and the export
/// through the share sheet with its timeout, rate-limit and size answers.
void main() {
  const location = '${AzmRoutes.profilePath}/${AzmRoutes.profilePrivacyPath}';
  const email = 'sb3b@example.test';
  const dayOne = 'd1000000-0000-4000-8000-000000000001';

  late _HoldingBackend backend;
  late InMemoryReminderStore reminderStore;
  late FakeReminderScheduler scheduler;
  late _CountingWorkoutStore workoutStore;
  late FakeDataExportFiles files;
  late FakeExportSharer sharer;

  setUp(() {
    backend = _HoldingBackend()..addConfirmedAccount(email);
    reminderStore = InMemoryReminderStore(
      encodeReminderDocument(
        ReminderDocument(
          reminders: <Reminder>[
            Reminder(id: 'r1', minuteOfDay: 18 * 60, weekdays: <int>[1, 3]),
          ],
          lastTrainedOn: const LocalDate(2026, 10, 21),
          offerShown: true,
          permissionAsked: true,
          completedWorkouts: 4,
          lastCompletedSessionId: 'old-session',
        ),
      ),
    );
    scheduler = FakeReminderScheduler();
    workoutStore = _CountingWorkoutStore();
    files = FakeDataExportFiles();
    sharer = FakeExportSharer();
    SharedPreferences.setMockInitialValues(<String, Object>{
      'azm.review_prompt_asked.v1': true,
      'azm.feedback_suggestion.v1': '{}',
    });
  });

  ProviderContainer containerFor(Locale locale) {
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
        workoutSessionStoreProvider.overrideWithValue(workoutStore),
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        dataExportFilesProvider.overrideWithValue(files),
        exportSharerProvider.overrideWithValue(sharer),
        ...reminderOverrides(store: reminderStore, scheduler: scheduler),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    return container;
  }

  Future<ProviderContainer> pumpScreen(
    WidgetTester tester, {
    Locale locale = AzmLocales.english,
    void Function()? beforeOpen,
  }) async {
    final container = containerFor(locale);
    addTearDown(container.dispose);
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
    beforeOpen?.call();
    container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    final finder = find.byKey(Key(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> enrolAndStart() async {
    final enrolment = await backend.enrollInProgram(
      clientEnrollmentId: 'sb3b-enrol',
      programReleaseId: MockBackend.knownProgramReleaseId,
    );
    await backend.startWorkout(
      clientSessionId: 'sb3b-session',
      enrollmentId: enrolment.enrollmentId,
      programDayId: dayOne,
      startedAt: DateTime.now().toUtc(),
    );
  }

  FilledButton filled(WidgetTester tester, String key) =>
      tester.widget<FilledButton>(find.byKey(Key(key)));

  for (final locale in AzmLocales.supported) {
    final label = locale.languageCode;
    testWidgets('statuses and groups render ($label)', (tester) async {
      await pumpScreen(tester, locale: locale);
      final arabic = label == 'ar';
      expect(
        find.text(arabic ? 'الخصوصية وبياناتك' : 'Privacy & your data'),
        findsOneWidget,
      );
      expect(
        Directionality.of(
          tester.element(find.byKey(const Key('privacy-list'))),
        ),
        arabic ? TextDirection.rtl : TextDirection.ltr,
      );
      expect(
        find.textContaining(arabic ? 'تمت الموافقة في' : 'Accepted '),
        findsNWidgets(4),
      );
      expect(
        find.text(
          arabic ? 'إيقاف تسجيل تمارينك' : 'Stop recording my training',
        ),
        findsOneWidget,
      );
      expect(
        find.text(arabic ? 'تنزيل بياناتي' : 'Download my data'),
        findsOneWidget,
      );
      expect(
        find.text(arabic ? 'حذف سجل تمارينك' : 'Delete my training history'),
        findsOneWidget,
      );
    });
  }

  for (final locale in AzmLocales.supported) {
    testWidgets('meets the tap-target, label and contrast guidelines '
        '(${locale.languageCode})', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpScreen(tester, locale: locale);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await tapKey(tester, 'privacy-recording');
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  }

  testWidgets('loading shows skeleton rows, then the statuses', (tester) async {
    final container = containerFor(AzmLocales.english);
    addTearDown(container.dispose);
    await container
        .read(sessionControllerProvider.notifier)
        .signInWithPassword(email: email, password: 'password-123');
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
    final hold = backend.holdConsents = Completer<void>();
    container.read(routerProvider).go(location);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('privacy-row-skeleton')), findsNWidgets(5));
    hold.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('privacy-row-skeleton')), findsNothing);
  });

  testWidgets('a failed read shows "Couldn\'t load" with a retry', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      beforeOpen: () => backend.failNextWithKind(
        MockOperation.fetchConsentStatus,
        AzmErrorKind.server,
      ),
    );
    expect(find.byKey(const Key('privacy-load-failed')), findsOneWidget);
    expect(find.text("Couldn't load"), findsWidgets);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('privacy-load-failed')),
        matching: find.byType(TextButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('privacy-load-failed')), findsNothing);
    expect(find.textContaining('Accepted '), findsNWidgets(4));
  });

  testWidgets('offline disables every action and sends nothing', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      beforeOpen: () => backend.failNextWithKind(
        MockOperation.fetchConsentStatus,
        AzmErrorKind.network,
      ),
    );
    expect(find.byKey(const Key('privacy-offline')), findsOneWidget);
    expect(
      find.text('Connect to the internet to download your data'),
      findsOneWidget,
    );
    expect(
      find.text('Connect to the internet to delete your training history'),
      findsOneWidget,
    );
    for (final key in <String>[
      'privacy-export',
      'privacy-reset',
      'privacy-recording',
    ]) {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.tap(find.byKey(Key(key)), warnIfMissed: false);
      await tester.pumpAndSettle();
    }
    expect(find.byType(BottomSheet), findsNothing);
    expect(backend.consentChangeCalls, isEmpty);
    expect(backend.exportCalls, isEmpty);
    expect(backend.trainingHistoryDeletions, 0);
  });

  testWidgets(
    'withdrawal: confirmation gates it, then the server, then the wipe',
    (tester) async {
      final container = await pumpScreen(tester);
      await enrolAndStart();

      await tapKey(tester, 'privacy-recording');
      expect(find.byKey(const Key('privacy-withdraw-sheet')), findsOneWidget);
      expect(find.text('Download my data first'), findsOneWidget);
      expect(filled(tester, 'privacy-withdraw-sheet-submit').onPressed, isNull);

      await tapKey(tester, 'privacy-withdraw-sheet-confirm');
      expect(backend.consentChangeCalls, isEmpty);
      await tapKey(tester, 'privacy-withdraw-sheet-submit');

      expect(backend.consentChangeCalls.single['change'], 'withdrawn');
      expect(backend.healthNoticeWithdrawn, isTrue);
      expect(
        find.text('Recording stopped. Your training history was deleted.'),
        findsOneWidget,
      );
      // §E.4: the training subset only.
      expect(workoutStore.clears, 1);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('azm.feedback_suggestion.v1'), isFalse);
      expect(prefs.getBool('azm.review_prompt_asked.v1'), isTrue);
      final reminders = decodeReminderDocument(reminderStore.raw).document;
      expect(reminders.reminders.single.id, 'r1');
      expect(reminders.completedWorkouts, 0);
      expect(reminders.lastTrainedOn, isNull);
      expect(reminders.lastCompletedSessionId, isNull);
      expect(reminders.offerShown, isTrue);
      expect(reminders.permissionAsked, isTrue);
      expect(container.read(activeWorkoutControllerProvider), isNull);

      await tapKey(tester, 'privacy-withdraw-sheet-close');
      expect(find.textContaining('Withdrawn '), findsOneWidget);
      expect(find.text('Resume recording'), findsOneWidget);
    },
  );

  testWidgets('a failed withdrawal wipes nothing and retries the same id', (
    tester,
  ) async {
    await pumpScreen(tester);
    backend.failNextWithKind(MockOperation.changeConsent, AzmErrorKind.server);
    await tapKey(tester, 'privacy-recording');
    await tapKey(tester, 'privacy-withdraw-sheet-confirm');
    await tapKey(tester, 'privacy-withdraw-sheet-submit');

    expect(
      find.byKey(const Key('privacy-withdraw-sheet-error')),
      findsOneWidget,
    );
    expect(workoutStore.clears, 0);
    expect(backend.healthNoticeWithdrawn, isFalse);

    await tapKey(tester, 'privacy-withdraw-sheet-submit');
    expect(backend.consentChangeCalls, hasLength(2));
    expect(
      backend.consentChangeCalls.first['client_change_id'],
      backend.consentChangeCalls.last['client_change_id'],
    );
    expect(backend.healthNoticeWithdrawn, isTrue);
    expect(workoutStore.clears, 1);
  });

  testWidgets('offline during a withdrawal queues nothing', (tester) async {
    await pumpScreen(tester);
    backend.failNextWithKind(MockOperation.changeConsent, AzmErrorKind.network);
    await tapKey(tester, 'privacy-recording');
    await tapKey(tester, 'privacy-withdraw-sheet-confirm');
    await tapKey(tester, 'privacy-withdraw-sheet-submit');

    expect(
      find.text('Connect to the internet to continue. Nothing has changed.'),
      findsOneWidget,
    );
    expect(filled(tester, 'privacy-withdraw-sheet-submit').onPressed, isNull);
    expect(workoutStore.clears, 0);
    expect(backend.healthNoticeWithdrawn, isFalse);
  });

  testWidgets('CONSENT_STATE_INVALID refreshes the status', (tester) async {
    await pumpScreen(tester);
    await tapKey(tester, 'privacy-recording');
    // Another device withdrew meanwhile.
    await backend.changeHealthNoticeConsent(
      clientChangeId: 'other-device',
      change: ConsentChangeKind.withdrawn,
    );
    await tapKey(tester, 'privacy-withdraw-sheet-confirm');
    await tapKey(tester, 'privacy-withdraw-sheet-submit');
    expect(
      find.text(
        'This changed on another device. The status is now up to date.',
      ),
      findsOneWidget,
    );
    expect(workoutStore.clears, 0);
  });

  testWidgets('RATE_LIMITED says when to try again', (tester) async {
    await pumpScreen(tester);
    backend.failNext(
      MockOperation.changeConsent,
      AzmErrorCode.rateLimited,
      details: const <String, Object?>{'retry_after_seconds': 7000},
    );
    await tapKey(tester, 'privacy-recording');
    await tapKey(tester, 'privacy-withdraw-sheet-confirm');
    await tapKey(tester, 'privacy-withdraw-sheet-submit');
    expect(
      find.text(
        "You've changed your consent too often today. Try again in 2 hours.",
      ),
      findsOneWidget,
    );
  });

  testWidgets('renewal: the re-consent sheet starts recording again', (
    tester,
  ) async {
    await backend.signInWithPassword(email: email, password: 'password-123');
    await backend.changeHealthNoticeConsent(
      clientChangeId: 'w-0',
      change: ConsentChangeKind.withdrawn,
    );
    await pumpScreen(tester, locale: AzmLocales.arabic);
    expect(find.text('استئناف التسجيل'), findsOneWidget);

    await tapKey(tester, 'privacy-recording');
    expect(find.byKey(const Key('privacy-renew-sheet')), findsOneWidget);
    expect(filled(tester, 'privacy-renew-sheet-submit').onPressed, isNull);
    await tapKey(tester, 'privacy-renew-sheet-confirm');
    await tapKey(tester, 'privacy-renew-sheet-submit');

    expect(backend.healthNoticeWithdrawn, isFalse);
    expect(find.text('يمكنك بدء التمارين والبرامج مجددًا.'), findsOneWidget);
    await tapKey(tester, 'privacy-renew-sheet-close');
    expect(find.text('إيقاف تسجيل تمارينك'), findsOneWidget);
    await enrolAndStart();
  });

  testWidgets('reset progress (SET-10) deletes history and keeps consents', (
    tester,
  ) async {
    await pumpScreen(tester);
    await enrolAndStart();
    await tapKey(tester, 'privacy-reset');
    expect(find.byKey(const Key('privacy-reset-sheet')), findsOneWidget);
    expect(filled(tester, 'privacy-reset-sheet-submit').onPressed, isNull);
    await tapKey(tester, 'privacy-reset-sheet-confirm');
    await tapKey(tester, 'privacy-reset-sheet-submit');

    expect(backend.trainingHistoryDeletions, 1);
    expect(find.text('Your training history was deleted.'), findsOneWidget);
    expect(await backend.fetchSessionHistory(), isEmpty);
    expect(backend.healthNoticeWithdrawn, isFalse);
    expect(workoutStore.clears, 1);
  });

  testWidgets('the other documents lead to account deletion (SET-12)', (
    tester,
  ) async {
    final container = await pumpScreen(tester);
    await tapKey(tester, 'privacy-withdraw-others');
    expect(
      find.byKey(const Key('privacy-withdraw-others-sheet')),
      findsOneWidget,
    );
    await tapKey(tester, 'privacy-go-to-delete-account');
    expect(
      container
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration
          .uri
          .path,
      '${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}'
      '/${AzmRoutes.profileAccountDeletePath}',
    );
  });

  testWidgets('the terms sheet explains withdrawal is deletion', (
    tester,
  ) async {
    await pumpScreen(tester);
    await tapKey(tester, 'privacy-document-terms');
    expect(
      find.text(
        'Withdrawing this means deleting your account and all its data.',
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('privacy-go-to-delete-account')),
      findsOneWidget,
    );
  });

  group('export', () {
    Future<void> openAndStart(WidgetTester tester) async {
      await tapKey(tester, 'privacy-export');
      expect(find.byKey(const Key('privacy-export-sheet')), findsOneWidget);
      await tapKey(tester, 'privacy-export-start');
    }

    testWidgets('writes both files, shares them, then removes them', (
      tester,
    ) async {
      await pumpScreen(tester);
      await tapKey(tester, 'privacy-export');
      expect(
        find.text('Anyone you share these files with can read them.'),
        findsOneWidget,
      );
      await tapKey(tester, 'privacy-export-start');

      expect(backend.exportCalls, hasLength(1));
      expect(files.writes.single.export['format'], 'azm-data-export');
      expect(files.writes.single.html, contains('dir="ltr"'));
      expect(sharer.calls.single, hasLength(2));
      expect(sharer.calls.single.first, endsWith('.json'));
      expect(sharer.calls.single.last, endsWith('.html'));
      expect(files.present, isEmpty, reason: 'deleted after sharing');
      expect(find.byKey(const Key('privacy-export-shared')), findsOneWidget);
    });

    testWidgets('a dismissed share sheet leaves "File ready" until Done', (
      tester,
    ) async {
      sharer.next = ExportShareOutcome.dismissed;
      await pumpScreen(tester, locale: AzmLocales.arabic);
      await openAndStart(tester);

      expect(find.byKey(const Key('privacy-export-ready')), findsOneWidget);
      expect(files.present, hasLength(2));
      expect(files.writes.single.html, contains('dir="rtl"'));

      sharer.next = ExportShareOutcome.shared;
      await tapKey(tester, 'privacy-export-share-again');
      expect(sharer.calls, hasLength(2));
      expect(backend.exportCalls, hasLength(1), reason: 'no second request');
      expect(files.present, isEmpty);
      await tapKey(tester, 'privacy-export-done');
      expect(find.byKey(const Key('privacy-export-sheet')), findsNothing);
    });

    testWidgets('a statement timeout is retryable with the same request id', (
      tester,
    ) async {
      await pumpScreen(tester);
      // SB3a-F01: `500` `57014`, twice, since SB3d asks a page again once.
      backend.failExportPage(
        1,
        const AzmFailure(
          kind: AzmErrorKind.server,
          sqlState: '57014',
          httpStatus: 500,
        ),
        times: 2,
      );
      await openAndStart(tester);
      expect(
        find.text(
          'Preparing your file took too long. Nothing was lost; try again.',
        ),
        findsOneWidget,
      );
      expect(sharer.calls, isEmpty);

      await tapKey(tester, 'privacy-export-retry');
      expect(backend.exportCalls, hasLength(3));
      expect(backend.exportCalls.toSet(), hasLength(1));
      expect(sharer.calls, hasLength(1));
    });

    testWidgets('RATE_LIMITED says in how many hours', (tester) async {
      await pumpScreen(tester);
      backend.failNext(
        MockOperation.exportMyData,
        AzmErrorCode.rateLimited,
        details: const <String, Object?>{'retry_after_seconds': 86399},
      );
      await openAndStart(tester);
      expect(
        find.text('You can download your data again in 24 hours.'),
        findsOneWidget,
      );
      expect(files.writes, isEmpty);
    });

    testWidgets('PAYLOAD_TOO_LARGE gives the support path', (tester) async {
      await pumpScreen(tester);
      backend.failNext(
        MockOperation.exportMyData,
        AzmErrorCode.payloadTooLarge,
        details: const <String, Object?>{
          'limit_bytes': 20971520,
          'received_bytes': 21000000,
        },
      );
      await openAndStart(tester);
      expect(find.byKey(const Key('privacy-export-too-large')), findsOneWidget);
      expect(find.textContaining('support@azm.app'), findsOneWidget);
    });

    testWidgets('offline sends nothing more and offers a retry', (
      tester,
    ) async {
      await pumpScreen(tester);
      backend.failNextWithKind(
        MockOperation.exportMyData,
        AzmErrorKind.network,
      );
      await openAndStart(tester);
      expect(find.byKey(const Key('privacy-export-offline')), findsOneWidget);
      expect(files.writes, isEmpty);
      expect(sharer.calls, isEmpty);
    });

    testWidgets('the screen sweeps a stale export on open', (tester) async {
      await pumpScreen(tester);
      expect(files.deletes, greaterThanOrEqualTo(1));
    });
  });
}
