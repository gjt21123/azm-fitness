import 'dart:async';

import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/core/ui/azm_buttons.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/presentation/reminder_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/reminder_app_harness.dart';

class PendingPermission extends FakeReminderScheduler {
  Completer<bool> reply = Completer<bool>();

  @override
  Future<bool> requestPermission() async {
    requestCount++;
    final granted = await reply.future;
    enabled = granted;
    return granted;
  }
}

void main() {
  const allowKey = Key('reminder-explain-enable');
  const laterKey = Key('reminder-explain-not-now');
  for (final language in ['ar', 'en']) {
    for (final sheet in [true, false]) {
      final label = '$language ${sheet ? 'sheet' : 'standalone'}';
      Future<ReminderAppHarness> open(
        WidgetTester tester,
        PendingPermission port,
      ) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final h = ReminderAppHarness(scheduler: port, locale: Locale(language));
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          h.dispose();
        });
        await h.pump(
          tester,
          location: sheet
              ? AzmRoutes.remindersFullPath
              : '${AzmRoutes.remindersFullPath}/${AzmRoutes.reminderExplainPath}',
        );
        expect(find.byType(ReminderPrimer), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(ReminderPrimer))),
          language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        return h;
      }

      Future<void> tapTwice(WidgetTester tester, Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.tap(target); // Deliberately no repaint between taps.
        await tester.pump();
      }

      testWidgets('$label rapid Allow and stale Later own one transition', (
        tester,
      ) async {
        final port = PendingPermission();
        final h = await open(tester, port);
        await tester.ensureVisible(find.byKey(laterKey));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(allowKey));
        await tester.tap(find.byKey(allowKey));
        await tester.tap(find.byKey(laterKey));
        await tester.pump();
        expect(port.requestCount, 1);
        expect(find.byType(ReminderPrimer), findsOneWidget);
        port.reply.complete(true);
        await tester.pumpAndSettle();
        expect(find.byType(ReminderPrimer), findsNothing);
        expect(
          h.container
              .read(routerProvider)
              .routeInformationProvider
              .value
              .uri
              .path,
          '${AzmRoutes.remindersFullPath}/${AzmRoutes.reminderEditPath}',
        );
        expect(tester.takeException(), isNull);
      });

      testWidgets('$label failed Allow then two Retry taps request once', (
        tester,
      ) async {
        final port = PendingPermission();
        await open(tester, port);
        await tester.ensureVisible(find.byKey(allowKey));
        await tester.tap(find.byKey(allowKey));
        await tester.pump();
        port.reply.completeError(StateError('synthetic permission failure'));
        await tester.pumpAndSettle();
        final error = find.byKey(const Key('reminder-explain-error'));
        expect(error, findsOneWidget);
        final retry = find.text(AppL10n.of(tester.element(error)).actionRetry);
        port.reply = Completer<bool>();
        await tapTwice(tester, retry);
        expect(port.requestCount, 2, reason: 'one failure + one retry');
        port.reply.complete(true);
        await tester.pumpAndSettle();
        expect(port.requestCount, 2);
        expect(find.byType(ReminderPrimer), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('$label Later twice finishes once without permission', (
        tester,
      ) async {
        final port = PendingPermission();
        await open(tester, port);
        final later = find.byKey(laterKey);
        await tester.ensureVisible(later);
        await tester.pumpAndSettle();
        final staleLater = tester.widget<AzmTextAction>(later).onPressed!;
        await tester.tap(later);
        staleLater(); // A second queued activation after the route starts leaving.
        await tester.pumpAndSettle();
        expect(port.requestCount, 0);
        expect(find.byType(ReminderPrimer), findsNothing);
        expect(tester.takeException(), isNull);
      });

      for (final afterDisposal in [false, true]) {
        testWidgets(
          '$label Back pending, reply ${afterDisposal ? "after disposal" : "during exit"}',
          (tester) async {
            final port = PendingPermission();
            await open(tester, port);
            await tester.ensureVisible(find.byKey(allowKey));
            await tester.tap(find.byKey(allowKey));
            await tester.pump();
            final navigator = Navigator.of(
              tester.element(find.byType(ReminderPrimer)),
              rootNavigator: true,
            );
            await tester.binding.handlePopRoute();
            if (afterDisposal) await tester.pumpAndSettle();
            // A new destination can appear while the old route exits.
            unawaited(
              navigator.push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: Text('After Back')),
                ),
              ),
            );
            port.reply.complete(true);
            await tester.pumpAndSettle();
            expect(find.text('After Back'), findsOneWidget);
            expect(tester.takeException(), isNull);
            navigator.pop();
            await tester.pumpAndSettle();
          },
        );
      }

      testWidgets('$label covered primer cannot close another route', (
        tester,
      ) async {
        final port = PendingPermission();
        final h = await open(tester, port);
        await tester.ensureVisible(find.byKey(allowKey));
        await tester.tap(find.byKey(allowKey));
        await tester.pump();
        // Keep the primer mounted under a different route until the reply.
        final navigator = Navigator.of(
          tester.element(find.byType(ReminderPrimer)),
        );
        unawaited(
          navigator.push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('Other destination')),
            ),
          ),
        );
        await tester.pumpAndSettle();
        port.reply.complete(true);
        await tester.pumpAndSettle();
        expect(find.text('Other destination'), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(h.scheduler.requestCount, 1);
        navigator.pop();
        await tester.pumpAndSettle();
      });
    }
  }
}
