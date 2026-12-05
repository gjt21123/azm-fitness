import 'dart:ui' show Tristate;

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/router/routes.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/app/theme/azm_tokens.dart';
import 'package:azm_app/core/models/program_listing.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/home/data/launch_promo_store.dart';
import 'package:azm_app/features/programs/presentation/program_cards.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'content_backed.dart';
import 'golden_harness.dart';
import 'workout_test_harness.dart';

/// Shared by the Windows DR4 goldens and PNG-free cloud assertions.
/// Uses the real Home More action, including its pushed navigation and Home restoration.
Future<void> exerciseDr23ChallengeList(
  WidgetTester tester,
  Locale locale,
  ProgramTab tab, {
  Future<void> Function()? capture,
}) async {
  final content = AzmContent.load();
  final h = WorkoutHarness(
    backend: ContentMockBackend(content)..freeAccessUntil = DateTime.utc(2099),
    overrides: <Override>[
      launchPromoStoreProvider.overrideWithValue(MemoryLaunchPromoStore()),
    ],
  );
  addTearDown(h.dispose);
  useAzmGoldenWidth(tester, AzmGoldenWidth.capture);
  h.container.read(localeControllerProvider.notifier).select(locale);
  await h.container.read(sessionControllerProvider.notifier).signIn();
  await tester.pumpWidget(
    UncontrolledProviderScope(container: h.container, child: const AzmApp()),
  );
  await tester.pumpAndSettle();
  if (find.byKey(const Key('home-promo-close')).evaluate().isNotEmpty) {
    await tester.tap(find.byKey(const Key('home-promo-close')));
    await tester.pumpAndSettle();
  }
  expect(find.byKey(const Key('home')), findsOneWidget);
  await Scrollable.ensureVisible(
    tester.element(find.byKey(const Key('home-challenges-more'))),
    // Keep a nonzero body offset with the DR18 header outside the viewport.
    alignment: 0.1,
  );
  await tester.pumpAndSettle();
  final carousel = find.byKey(const Key('home-challenges'));
  await tester.drag(
    carousel,
    Offset(locale.languageCode == 'ar' ? 150 : -150, 0),
  );
  await tester.pumpAndSettle();
  final carouselScroll = tester.state<ScrollableState>(
    find.descendant(of: carousel, matching: find.byType(Scrollable)).first,
  );
  final carouselOffset = carouselScroll.position.pixels;
  expect(carouselOffset, greaterThan(0));
  final homeElement = tester.element(find.byKey(const Key('home')));
  final homeScroll = tester.state<ScrollableState>(
    find
        .descendant(
          of: find.byKey(const Key('home')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  final homeOffset = homeScroll.position.pixels;
  expect(homeOffset, greaterThan(0));
  await tester.tap(find.byKey(const Key('home-challenges-more')));
  await tester.pumpAndSettle();
  final router = h.container.read(routerProvider);
  expect(
    router.routerDelegate.currentConfiguration.last.matchedLocation,
    AzmRoutes.homeChallengesLocation,
  );
  expect(router.canPop(), isTrue);
  expect(find.byType(BackButton), findsOneWidget);
  expect(find.byType(NavigationBar), findsNothing);
  expect(
    Directionality.of(tester.element(find.byKey(const Key('program-list')))),
    locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
  );

  final filter = find.byKey(Key('program-filter-${tab.name}'));
  await tester.ensureVisible(filter);
  await tester.tap(filter);
  await tester.pumpAndSettle();
  final semantics = tester.ensureSemantics();
  try {
    final node = tester.getSemantics(filter);
    expect(node.flagsCollection.isSelected == Tristate.isTrue, isTrue);
    expect(node.flagsCollection.isButton, isTrue);
    expect(
      node.label,
      programTabLabel(AppL10n.of(tester.element(filter)), tab),
    );
    final listings = content.programListings(
      locale.languageCode,
      withTemplates: true,
    );
    final cards = tester
        .widgetList<ProgramChallengeCard>(find.byType(ProgramChallengeCard))
        .toList();
    expect(cards, isNotEmpty);
    for (final card in cards) {
      final listing = listings.singleWhere(
        (row) => row.release.id == card.release.id,
      );
      expect(tab.matches(listing), isTrue);
      expect(card.premiumBadge, isFalse);
      expect(card.locked, isFalse);
      final ink = tester.widget<Ink>(
        find
            .descendant(of: find.byWidget(card), matching: find.byType(Ink))
            .first,
      );
      expect(
        (ink.decoration as BoxDecoration).gradient,
        AzmTokens.challengeCardGradientFor(
          card.release.id,
          familyKey: listing.familyKey,
        ),
      );
      expect(
        find.byKey(Key('program-suits-you-${card.release.id}')),
        findsNothing,
      );
      expect(
        find.byKey(Key('program-for-you-${card.release.id}')),
        findsNothing,
      );
      expect(
        find.byKey(Key('program-card-facts-${card.release.id}')),
        findsNothing,
      );
    }
    final release = cards.first.release;
    final title = release.translations.first.title;
    final shownTitle = locale.languageCode == 'en'
        ? title.toUpperCase()
        : title;
    expect(find.text(shownTitle), findsWidgets);
    final cta = find.byKey(Key('program-card-cta-${release.id}'));
    expect(cta, findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.descendant(of: cta, matching: find.byType(FilledButton)),
    );
    expect(button.onPressed, isNotNull);
    final startLabel = AppL10n.of(tester.element(cta)).rp2bChallengeStartDay(1);
    expect(
      find.descendant(
        of: cta,
        matching: find.text(
          locale.languageCode == 'en' ? startLabel.toUpperCase() : startLabel,
        ),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(Key('program-premium-badge-${release.id}')),
      findsNothing,
    );
    await capture?.call();

    // The map arrow uses the production nested route. Back must return to
    // the same selected category, rather than a newly pumped catalog.
    await tester.tap(find.byKey(Key('program-card-map-${release.id}')));
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      programDetailLocation(release.id),
    );
    expect(find.byKey(const Key('program-detail')), findsOneWidget);
    expect(find.byKey(const Key('program-paywall')), findsNothing);
    expect(
      find.textContaining(RegExp(RegExp.escape(title), caseSensitive: false)),
      findsWidgets,
    );
    expect(router.canPop(), isTrue);
    final back = find.byTooltip(
      MaterialLocalizations.of(
        tester.element(find.byKey(const Key('program-detail'))),
      ).backButtonTooltip,
    );
    expect(back, findsOneWidget);
    if (tab == ProgramTab.all) {
      await tester.tap(back);
    } else {
      await tester.binding.handlePopRoute();
    }
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      AzmRoutes.homeChallengesLocation,
    );
    expect(
      tester.getSemantics(filter).flagsCollection.isSelected == Tristate.isTrue,
      isTrue,
    );
    expect(find.text(shownTitle), findsWidgets);

    // Return from the real list to the original mounted, scrolled Home.
    if (tab == ProgramTab.all) {
      await tester.tap(find.byType(BackButton));
    } else {
      await tester.binding.handlePopRoute();
    }
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      AzmRoutes.homePath,
    );
    expect(tester.element(find.byKey(const Key('home'))), same(homeElement));
    expect(homeScroll.position.pixels, closeTo(homeOffset, 0.01));
    expect(carouselScroll.position.pixels, closeTo(carouselOffset, 0.01));
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(tester.takeException(), isNull);
  } finally {
    semantics.dispose();
  }
}
