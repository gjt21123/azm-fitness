import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/state/locale_store.dart';
import 'package:azm_app/app/theme/theme_mode_store.dart';
import 'package:azm_app/core/config/app_config.dart';
import 'package:azm_app/core/errors/azm_error.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/legal_document.dart';
import 'package:azm_app/core/models/profile.dart';
import 'package:azm_app/core/ui/azm_buttons.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/auth/presentation/welcome_screen.dart';
import 'package:azm_app/features/onboarding/application/onboarding_controller.dart';
import 'package:azm_app/features/onboarding/domain/legal_document_copy.dart';
import 'package:azm_app/features/onboarding/presentation/onboarding_widgets.dart';
import 'package:azm_app/features/profile/application/device_profile.dart';
import 'package:azm_app/features/progress/application/body_metrics.dart'
    show bodyMetricsClockProvider;
import 'package:azm_app/features/reminders/application/reminders_controller.dart';
import 'package:azm_app/features/reminders/data/reminder_scheduler.dart';
import 'package:azm_app/features/reminders/data/reminder_store.dart';
import 'package:azm_app/features/workout/application/workout_preferences.dart';
import 'package:azm_app/features/workout/data/body_metrics_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// DR10 (PAR2 "First impression", D-060 Q4/Q9): the welcome gate in the
/// stepper style with every consent text unchanged, the plan step's error
/// header with START NOW off, the device-only note for guests only, and
/// AZM's colour option glyphs; in Arabic RTL and English LTR.
void main() {
  ProviderContainer containerWith(
    MockBackend backend, {
    Locale locale = AzmLocales.english,
  }) {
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
        themeModeStoreProvider.overrideWithValue(InMemoryThemeModeStore()),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()),
        reminderStoreProvider.overrideWithValue(InMemoryReminderStore()),
        reminderSchedulerProvider.overrideWithValue(
          FakeReminderScheduler(enabled: true),
        ),
        bodyMetricsStoreProvider.overrideWithValue(InMemoryBodyMetricsStore()),
        bodyMetricsClockProvider.overrideWithValue(
          () => DateTime.utc(2026, 10, 29, 9),
        ),
      ],
    );
    container.read(localeControllerProvider.notifier).select(locale);
    return container;
  }

  Future<void> pump(
    WidgetTester tester,
    ProviderContainer container, {
    bool guest = false,
    bool account = false,
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final session = container.read(sessionControllerProvider.notifier);
    if (guest) {
      await session.startAsGuest(
        locale: container.read(localeControllerProvider)!.languageCode,
        consentedKinds: LegalDocumentKind.values.toSet(),
      );
    } else if (account) {
      await session.signIn();
    } else {
      await session.restore();
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const AzmApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> goTo(
    WidgetTester tester,
    ProviderContainer container,
    OnboardingStep step,
  ) async {
    final controller = container.read(onboardingFormControllerProvider.notifier)
      ..setAgeEligible(true)
      ..selectGender(AzmGender.male)
      ..selectFitnessLevel(FitnessLevel.beginner)
      ..selectTrainingDaysPerWeek(4)
      ..toggleConsent(LegalDocumentKind.terms)
      ..toggleConsent(LegalDocumentKind.privacy)
      ..toggleConsent(LegalDocumentKind.healthNotice);
    while (container.read(onboardingFormControllerProvider).currentStep !=
        step) {
      controller.goNext();
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  FilledButton buttonOf(WidgetTester tester, String key) => tester.widget(
    find.descendant(
      of: find.byKey(Key(key)),
      matching: find.byType(FilledButton),
    ),
  );

  for (final locale in AzmLocales.supported) {
    final code = locale.languageCode;
    final label = code == 'ar' ? 'Arabic RTL' : 'English LTR';

    group('welcome gate ($label)', () {
      testWidgets('stepper style: white page, no app bar, centred headline, '
          'gradient pill, four rounded consent cards', (tester) async {
        final container = containerWith(MockBackend(), locale: locale);
        addTearDown(container.dispose);
        await pump(tester, container);

        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(find.byType(AppBar), findsNothing);
        expect(find.byType(SegmentedButton<String>), findsNothing);
        expect(find.byType(OnboardingUnitToggle), findsOneWidget);
        expect(find.byType(WelcomeConsentCard), findsNWidgets(4));
        expect(
          find.descendant(
            of: find.byKey(const Key('welcome-start')),
            matching: find.byType(AzmPrimaryButton),
            matchRoot: true,
          ),
          findsOneWidget,
        );
        final headline = tester.widget<Text>(
          find.text(
            code == 'ar'
                ? 'تمرينك الأول بلا حساب'
                : 'Your first workout, no account needed',
          ),
        );
        expect(headline.textAlign, TextAlign.center);
        final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
        expect(scaffold.backgroundColor, isNotNull);
        expect(
          Directionality.of(tester.element(find.byKey(const Key('welcome')))),
          code == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
      });

      testWidgets('every consent keeps its versioned title and summary '
          '(D-041, D-060 Q9), each its own control, none pre-ticked', (
        tester,
      ) async {
        final container = containerWith(MockBackend(), locale: locale);
        addTearDown(container.dispose);
        await pump(tester, container);

        for (final kind in welcomeConsentKinds) {
          final copy = LegalDocumentCopy.of(kind, code);
          final card = find.byKey(Key('welcome-consent-${kind.name}'));
          expect(
            find.descendant(of: card, matching: find.text(copy.title)),
            findsOneWidget,
          );
          expect(
            find.descendant(of: card, matching: find.text(copy.summary)),
            findsOneWidget,
          );
          expect(tester.widget<WelcomeConsentCard>(card).given, isFalse);
        }
        // The guest's retention disclosure stays on the screen (Q4).
        expect(
          find.textContaining(code == 'ar' ? '30 يومًا' : '30 days'),
          findsOneWidget,
        );
        expect(buttonOf(tester, 'welcome-start').onPressed, isNull);

        for (final kind in welcomeConsentKinds) {
          final card = find.byKey(Key('welcome-consent-${kind.name}'));
          await tester.ensureVisible(card);
          await tester.tap(card);
          await tester.pumpAndSettle();
          expect(tester.widget<WelcomeConsentCard>(card).given, isTrue);
        }
        expect(buttonOf(tester, 'welcome-start').onPressed, isNotNull);
      });

      testWidgets('the language switch changes the app language', (
        tester,
      ) async {
        final container = containerWith(MockBackend(), locale: locale);
        addTearDown(container.dispose);
        await pump(tester, container);

        final other = code == 'ar' ? 'English' : 'العربية';
        await tester.tap(find.text(other));
        await tester.pumpAndSettle();
        expect(
          container.read(localeControllerProvider)!.languageCode,
          code == 'ar' ? 'en' : 'ar',
        );
        expect(
          find.bySemanticsLabel(
            RegExp(code == 'ar' ? 'Content language' : 'لغة المحتوى'),
          ),
          findsWidgets,
        );
      });
    });

    group('plan and body steps ($label)', () {
      testWidgets('a failed plan read says so in the header and keeps '
          'START NOW off until the retry finds a plan', (tester) async {
        final backend = MockBackend(onboarded: false)
          ..failNextWithKind(
            MockOperation.fetchProgramListingRows,
            AzmErrorKind.network,
          );
        final container = containerWith(backend, locale: locale);
        addTearDown(container.dispose);
        await pump(tester, container, account: true);
        await goTo(tester, container, OnboardingStep.planReady);

        final title = tester.widget<Text>(
          find.byKey(const Key('onboarding-plan-title')),
        );
        expect(
          title.data,
          code == 'ar' ? 'لم تُحمَّل خطتك' : "Your plan didn't load",
        );
        expect(buttonOf(tester, 'onboarding-continue').onPressed, isNull);
        expect(
          tester
              .widget<TextButton>(find.byKey(const Key('onboarding-go-home')))
              .onPressed,
          isNotNull,
          reason: 'the homepage stays reachable',
        );

        await tester.ensureVisible(
          find.byKey(const Key('onboarding-plan-retry')),
        );
        await tester.tap(find.byKey(const Key('onboarding-plan-retry')));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<Text>(find.byKey(const Key('onboarding-plan-title')))
              .data,
          code == 'ar' ? 'خطتك جاهزة!' : 'Your plan is ready!',
        );
        expect(buttonOf(tester, 'onboarding-continue').onPressed, isNotNull);
      });

      testWidgets(
        'the plan card: full title above separate description and figure',
        (tester) async {
          final container = containerWith(
            MockBackend(onboarded: false),
            locale: locale,
          );
          addTearDown(container.dispose);
          await pump(tester, container, account: true);
          await goTo(tester, container, OnboardingStep.planReady);

          final card = tester.getRect(
            find.byKey(const Key('onboarding-plan-card')),
          );
          final title = tester.getRect(
            find.byKey(const Key('onboarding-plan-card-title')),
          );
          final body = tester.getRect(
            find.byKey(const Key('onboarding-plan-card-body')),
          );
          final figure = tester.getRect(find.byType(AzmBodyFigure));
          expect(
            tester
                .widget<Text>(
                  find.byKey(const Key('onboarding-plan-card-title')),
                )
                .maxLines,
            isNull,
          );
          expect(body.bottom, lessThan(card.bottom));
          expect(body.top, greaterThan(title.bottom));
          expect(figure.top, greaterThan(card.top), reason: 'inside (D03)');
          expect(figure.bottom, closeTo(card.bottom - 20, 1));
          if (code == 'ar') {
            expect(title.right, closeTo(card.right - 20, 1));
            expect(figure.center.dx, lessThan(card.center.dx));
          } else {
            expect(title.left, closeTo(card.left + 20, 1));
            expect(figure.center.dx, greaterThan(card.center.dx));
          }
        },
      );

      testWidgets('"Saved on this phone only." is for a guest only', (
        tester,
      ) async {
        final account = containerWith(
          MockBackend(onboarded: false),
          locale: locale,
        );
        addTearDown(account.dispose);
        await pump(tester, account, account: true);
        await goTo(tester, account, OnboardingStep.bodyMetrics);
        expect(
          find.byKey(const Key('onboarding-body-device-note')),
          findsNothing,
        );

        await tester.pumpWidget(const SizedBox.shrink());
        final guest = containerWith(
          MockBackend(onboarded: false),
          locale: locale,
        );
        addTearDown(guest.dispose);
        await pump(tester, guest, guest: true);
        await goTo(tester, guest, OnboardingStep.bodyMetrics);
        expect(
          find.byKey(const Key('onboarding-body-device-note')),
          findsOneWidget,
        );
      });

      testWidgets('level and activity options carry AZM colour glyphs, '
          'visible on the selected card', (tester) async {
        final container = containerWith(
          MockBackend(onboarded: false),
          locale: locale,
        );
        addTearDown(container.dispose);
        await pump(tester, container, account: true);
        await goTo(tester, container, OnboardingStep.fitnessLevel);

        final glyphs = tester
            .widgetList<AzmOptionGlyph>(find.byType(AzmOptionGlyph))
            .toList();
        expect(glyphs, hasLength(3));
        expect(glyphs.map((glyph) => glyph.hue).toSet(), hasLength(3));
        expect(glyphs.first.selected, isTrue, reason: 'beginner chosen');
        expect(glyphs.skip(1).every((glyph) => !glyph.selected), isTrue);

        await goTo(tester, container, OnboardingStep.activityLevel);
        final activity = tester
            .widgetList<AzmOptionGlyph>(find.byType(AzmOptionGlyph))
            .toList();
        expect(activity, hasLength(4));
        expect(activity.map((glyph) => glyph.hue).toSet(), hasLength(4));
      });
    });
  }

  test('each glyph hue holds white at 4.5:1 or more', () {
    for (final hue in <Color>[
      AzmOptionGlyph.green,
      AzmOptionGlyph.amber,
      AzmOptionGlyph.red,
      AzmOptionGlyph.purple,
      AzmOptionGlyph.teal,
      AzmOptionGlyph.rose,
      AzmOptionGlyph.orange,
      AzmOptionGlyph.blue,
    ]) {
      final ratio = 1.05 / (hue.computeLuminance() + 0.05);
      expect(ratio, greaterThanOrEqualTo(4.5), reason: '$hue');
    }
  });
}
