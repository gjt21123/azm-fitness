import 'dart:async';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/reminders/presentation/reminder_screens.dart';
import 'package:azm_app/features/workout/data/sound_preference_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'reminder_test_support.dart';

/// A store whose first read never completes until [release] is called: the
/// loading state.
class PendingReminderStore extends InMemoryReminderStore {
  PendingReminderStore([super.raw]);

  final Completer<void> _gate = Completer<void>();

  void release() => _gate.complete();

  @override
  Future<ReminderStoreRead> read() async {
    await _gate.future;
    return super.read();
  }
}

/// The whole app on mocks, signed in, with fake reminder plumbing.
class ReminderAppHarness {
  ReminderAppHarness({
    InMemoryReminderStore? store,
    FakeReminderScheduler? scheduler,
    this.locale = const Locale('en'),
    bool nativeDialControl = false,
  }) : store = store ?? InMemoryReminderStore(),
       scheduler = scheduler ?? FakeReminderScheduler(enabled: true) {
    container = ProviderContainer(
      overrides: <Override>[
        if (nativeDialControl)
          reminderAdaptiveDialEnabledProvider.overrideWithValue(false),
        appConfigProvider.overrideWithValue(
          const AppConfig(
            backendMode: BackendMode.mock,
            supabaseUrl: '',
            supabasePublishableKey: '',
          ),
        ),
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        soundPreferenceStoreProvider.overrideWithValue(
          InMemorySoundPreferenceStore(),
        ),
        ...reminderOverrides(store: this.store, scheduler: this.scheduler),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
  }

  final InMemoryReminderStore store;
  final FakeReminderScheduler scheduler;
  final Locale locale;
  late final ProviderContainer container;

  Future<void> pump(
    WidgetTester tester, {
    String location = AzmRoutes.remindersFullPath,
    double textScale = 1.0,
    bool settle = true,
  }) async {
    await container.read(sessionControllerProvider.notifier).signIn();
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: UncontrolledProviderScope(
          container: container,
          child: const AzmApp(),
        ),
      ),
    );
    await tester.pump();
    container.read(routerProvider).go(location);
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
  }

  void dispose() => container.dispose();
}
