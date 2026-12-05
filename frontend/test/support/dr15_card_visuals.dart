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
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'content_backed.dart';
import 'ct24_membership.dart';
import 'golden_harness.dart';
import 'workout_test_harness.dart';

/// The existing content mock serves the catalog but inherits a template lookup
/// that returns null. Exercise the real marked releases for this presentation.
class Dr15ContentBackend extends ContentMockBackend {
  Dr15ContentBackend(
    super.content, {
    this.personalReleaseId,
    this.approvedMembership = false,
  });

  final String? personalReleaseId;
  final bool approvedMembership;

  @override
  Future<ProgramListing?> fetchPersonalPlanListing({
    required String locale,
    required String level,
    required String focus,
  }) async {
    for (final listing in content.programListings(
      locale,
      withTemplates: true,
    )) {
      if (personalReleaseId != null
          ? listing.release.id == personalReleaseId
          : listing.personalLevel == level && listing.personalFocus == focus) {
        if (approvedMembership &&
            listing.personalLevel == 'beginner' &&
            listing.personalFocus == 'full_body') {
          // Apply only D-062's accepted delta through the wire decoder.
          final row = Map<String, dynamic>.from(
            (ct24Fixture()['rows'] as List)[2] as Map,
          );
          return ProgramListing.fromReleaseRow(
            ct24Wire(row, base: listing),
            requireMembership: true,
          );
        }
        return listing;
      }
    }
    return null;
  }
}

/// Shared PNG-free measurements and Windows capture: real personalised Home.
Future<void> exerciseDr15PersonalCard(
  WidgetTester tester,
  Locale locale, {
  double scale = 1,
  String? personalReleaseId,
  bool approvedMembership = false,
  ProgramTab? listTab,
  AzmGoldenWidth width = AzmGoldenWidth.capture,
  Future<void> Function()? capture,
}) async {
  final content = AzmContent.load();
  final h = WorkoutHarness(
    backend: Dr15ContentBackend(
      content,
      personalReleaseId: personalReleaseId,
      approvedMembership: approvedMembership,
    )..freeAccessUntil = DateTime.utc(2099),
    overrides: <Override>[
      launchPromoStoreProvider.overrideWithValue(MemoryLaunchPromoStore()),
    ],
  );
  addTearDown(h.dispose);
  useAzmGoldenWidth(tester, width);
  h.container.read(localeControllerProvider.notifier).select(locale);
  await h.container.read(sessionControllerProvider.notifier).signIn();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: h.container,
      child: MediaQuery(
        data: MediaQueryData.fromView(tester.view)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: const AzmApp(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  h.container.read(routerProvider).go(AzmRoutes.homePath);
  await tester.pumpAndSettle();
  if (find.byKey(const Key('home-promo-close')).evaluate().isNotEmpty) {
    await tester.tap(find.byKey(const Key('home-promo-close')));
    await tester.pumpAndSettle();
  }
  await tester.scrollUntilVisible(
    find.byKey(const Key('home-challenges-more')),
    150,
    scrollable: find
        .descendant(
          of: find.byKey(const Key('home')),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
  final cards = tester.widgetList<ProgramChallengeCard>(
    find.byType(ProgramChallengeCard),
  );
  final personal = cards.singleWhere((card) => card.forYouLabel != null);
  var card = find.byKey(Key('home-challenge-${personal.release.id}'));
  var prefix = 'home-challenge';
  await Scrollable.ensureVisible(tester.element(card), alignment: 0.2);
  await tester.pumpAndSettle();
  if (listTab != null) {
    // Real signed-in profile -> production Home More -> authored template.
    // No forced release is used by these list acceptance cases.
    expect(personalReleaseId, isNull);
    await tester.ensureVisible(find.byKey(const Key('home-challenges-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-challenges-more')));
    await tester.pumpAndSettle();
    expect(
      h.container
          .read(routerProvider)
          .routerDelegate
          .currentConfiguration
          .last
          .matchedLocation,
      AzmRoutes.homeChallengesLocation,
    );
    expect(find.byType(BackButton), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    final filter = find.byKey(Key('program-filter-${listTab.name}'));
    await tester.ensureVisible(filter);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    prefix = 'program-card';
    card = find.byKey(Key('$prefix-${personal.release.id}'));
    final shown = tester
        .widgetList<ProgramChallengeCard>(find.byType(ProgramChallengeCard))
        .toList();
    final personalListing = (await h.backend.fetchPersonalPlanListing(
      locale: locale.languageCode,
      level: 'beginner',
      focus: 'full_body',
    ))!;
    final personalMatches = listTab.matches(personalListing);
    if (personalMatches) {
      expect(shown.first.release.id, personal.release.id);
      expect(shown.where((entry) => entry.forYouLabel != null), hasLength(1));
    } else {
      // Missing membership retains legacy filtering; this is not approved p057.
      expect(listTab, ProgramTab.muscleBuilding);
      expect(personalListing.isPersonalPlan, isTrue);
      expect(personalListing.goalCode, 'general_fitness');
      expect(shown.every((entry) => entry.forYouLabel == null), isTrue);
      expect(
        shown.any((entry) => entry.release.id == personal.release.id),
        isFalse,
      );
    }
    expect(shown, isNotEmpty);
    if (scale == 1) {
      expect(shown.where((entry) => entry.forYouLabel == null), isNotEmpty);
    }
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key as ValueKey<String>).value.startsWith(
              'program-for-you-',
            ),
      ),
      personalMatches ? findsOneWidget : findsNothing,
    );

    final listings = content.programListings(
      locale.languageCode,
      withTemplates: true,
    );
    for (final entry in shown) {
      expect(entry.locked, isFalse);
      expect(entry.premiumBadge, isFalse);
      final listing = listings.singleWhere(
        (row) => row.release.id == entry.release.id,
      );
      expect(
        listTab.matches(
          entry.release.id == personal.release.id ? personalListing : listing,
        ),
        isTrue,
      );
      final action = find.byKey(Key('$prefix-cta-${entry.release.id}'));
      final button = tester.widget<FilledButton>(
        find.descendant(of: action, matching: find.byType(FilledButton)),
      );
      expect(button.onPressed, isNotNull);
      final start = AppL10n.of(tester.element(action)).rp2bChallengeStartDay(1);
      expect(
        find.descendant(
          of: action,
          matching: find.text(
            locale.languageCode == 'en' ? start.toUpperCase() : start,
          ),
        ),
        findsOneWidget,
      );
      if (scale > 1.3) {
        final entryCard = find.byWidget(entry);
        final rawTitle = entry.release.translations.first.title;
        final titleNode = find.descendant(
          of: entryCard,
          matching: find.text(
            locale.languageCode == 'en' ? rawTitle.toUpperCase() : rawTitle,
          ),
        );
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: titleNode, matching: find.byType(RichText)),
        );
        expect(paragraph.maxLines, isNull);
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason:
              'Complete ${entry.forYouLabel == null ? 'ordinary' : 'personal'} title: $rawTitle',
        );
        expect(
          tester.getRect(titleNode).bottom,
          lessThanOrEqualTo(tester.getRect(action).top),
        );
        for (final node
            in find
                .descendant(of: action, matching: find.byType(RichText))
                .evaluate()) {
          expect(
            (node.renderObject! as RenderParagraph).didExceedMaxLines,
            isFalse,
          );
        }
        expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
        expect(
          tester.getRect(action).bottom,
          lessThanOrEqualTo(tester.getRect(entryCard).bottom),
        );
      }
      if (entry.forYouLabel == null) {
        final ordinary = find.byWidget(entry);
        final ink = tester.widget<Ink>(
          find.descendant(of: ordinary, matching: find.byType(Ink)).first,
        );
        expect(
          (ink.decoration as BoxDecoration).gradient,
          AzmTokens.challengeCardGradientFor(
            entry.release.id,
            familyKey: listing.familyKey,
          ),
        );
        expect(
          find.byKey(Key('program-for-you-${entry.release.id}')),
          findsNothing,
        );
        expect(
          find.byKey(Key('$prefix-facts-${entry.release.id}')),
          findsNothing,
        );
      }
    }
    expect(
      find.byType(ProgramFactGrid),
      personalMatches ? findsOneWidget : findsNothing,
    );
    if (!personalMatches) {
      final selected = find.byKey(const Key('program-filter-muscleBuilding'));
      final semantics = tester.ensureSemantics();
      expect(
        tester.getSemantics(selected).flagsCollection.isSelected,
        Tristate.isTrue,
      );
      expect(
        tester.getSemantics(selected).label,
        programTabLabel(
          AppL10n.of(tester.element(selected)),
          ProgramTab.muscleBuilding,
        ),
      );
      semantics.dispose();
      expect(tester.takeException(), isNull);
      await capture?.call();
      // Verify the actual eligible card's free map, then that the real
      // personalised template remains available on All after filtering it out.
      final release = shown.first.release;
      final arrow = find.byKey(Key('$prefix-map-${release.id}'));
      await tester.ensureVisible(arrow);
      await tester.pumpAndSettle();
      await tester.tap(arrow);
      await tester.pumpAndSettle();
      final router = h.container.read(routerProvider);
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        programDetailLocation(release.id),
      );
      expect(find.byKey(const Key('program-paywall')), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        AzmRoutes.homeChallengesLocation,
      );
      final listScroll = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(const Key('program-list')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      listScroll.position.jumpTo(0);
      await tester.pumpAndSettle();
      final returnedSemantics = tester.ensureSemantics();
      expect(
        tester.getSemantics(selected).flagsCollection.isSelected,
        Tristate.isTrue,
      );
      returnedSemantics.dispose();
      await tester.ensureVisible(find.byKey(const Key('program-filter-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('program-filter-all')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(Key('program-for-you-${personal.release.id}')),
        findsOneWidget,
      );
      expect(find.byType(ProgramFactGrid), findsOneWidget);
      expect(
        tester
            .widgetList<ProgramChallengeCard>(find.byType(ProgramChallengeCard))
            .first
            .release
            .id,
        personal.release.id,
      );
      return;
    }
  }
  final badge = find.byKey(Key('program-for-you-${personal.release.id}'));
  final facts = find.byKey(Key('$prefix-facts-${personal.release.id}'));
  expect(badge, findsOneWidget);
  expect(facts, findsOneWidget);
  final l10n = AppL10n.of(tester.element(card));
  expect(personal.forYouLabel, l10n.cl1bForYouPersonalised);
  final text = tester.widget<Text>(
    find.descendant(of: badge, matching: find.byType(Text)),
  );
  expect(text.semanticsLabel, l10n.cl1bForYouPersonalised);
  final cardRect = tester.getRect(card);
  final badgeRect = tester.getRect(badge);
  final inset = locale.languageCode == 'ar'
      ? cardRect.right - badgeRect.right
      : badgeRect.left - cardRect.left;
  expect(inset, closeTo(14, 0.1));
  expect(badgeRect.top, closeTo(cardRect.top - 11, 0.1));
  expect(badgeRect.left, greaterThanOrEqualTo(cardRect.left));
  expect(badgeRect.right, lessThanOrEqualTo(cardRect.right));
  final titleLabel = personal.release.translations.first.title;
  final title = find.descendant(
    of: card,
    matching: find.text(
      locale.languageCode == 'en' ? titleLabel.toUpperCase() : titleLabel,
    ),
  );
  expect(tester.getRect(title).top, greaterThanOrEqualTo(badgeRect.bottom));
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: title, matching: find.byType(RichText)),
  );
  if (scale > 1.3 ||
      (approvedMembership && listTab == ProgramTab.muscleBuilding)) {
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: 'Full visible identifying personal title: $titleLabel',
    );
    expect(paragraph.maxLines, isNull);
    final titleRect = tester.getRect(title);
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(
        baseOffset: 0,
        extentOffset: paragraph.text.toPlainText().length,
      ),
    );
    expect(boxes, isNotEmpty);
    for (final box in boxes) {
      final rect = box.toRect().shift(titleRect.topLeft);
      expect(rect.left, greaterThanOrEqualTo(cardRect.left));
      expect(rect.right, lessThanOrEqualTo(cardRect.right));
      expect(rect.top, greaterThanOrEqualTo(badgeRect.bottom));
      expect(rect.bottom, lessThanOrEqualTo(tester.getRect(facts).top));
    }
    // The arrow no longer steals width from long words at large text.
    final arrow = find.byKey(Key('$prefix-map-${personal.release.id}'));
    expect(tester.getRect(arrow).top, greaterThanOrEqualTo(titleRect.bottom));
    expect(
      tester.getRect(arrow).bottom,
      lessThanOrEqualTo(tester.getRect(facts).top),
    );
  } else {
    expect(paragraph.maxLines, 1, reason: 'Accepted normal-scale title cap');
  }

  final cta = find.byKey(Key('$prefix-cta-${personal.release.id}'));
  expect(tester.getSize(cta).height, greaterThanOrEqualTo(48));
  expect(tester.getRect(cta).bottom, lessThanOrEqualTo(cardRect.bottom));
  expect(
    tester.getRect(facts).bottom,
    lessThanOrEqualTo(tester.getRect(cta).top),
  );
  expect(
    find.byKey(Key('program-premium-badge-${personal.release.id}')),
    findsNothing,
  );
  final material = tester.widget<Material>(
    find.ancestor(of: card, matching: find.byType(Material)).first,
  );
  expect((material.child as Ink).decoration, isA<BoxDecoration>());
  expect(
    ((material.child as Ink).decoration as BoxDecoration).gradient,
    AzmTokens.personalProgramGradient,
  );
  final actionText = find.descendant(of: cta, matching: find.byType(RichText));
  for (final node in actionText.evaluate()) {
    expect(
      (node.renderObject! as RenderParagraph).didExceedMaxLines,
      isFalse,
      reason: 'Complete localized action at the requested text scale',
    );
  }
  final semanticsHandle = tester.ensureSemantics();
  expect(tester.getSemantics(title).label, contains(titleLabel));
  expect(
    tester.getSemantics(badge).label,
    contains(l10n.cl1bForYouPersonalised),
  );
  expect(
    tester
        .getSemantics(
          find.descendant(of: cta, matching: find.byType(FilledButton)),
        )
        .flagsCollection
        .isButton,
    isTrue,
  );
  expect(
    tester
        .getSemantics(
          find.descendant(of: cta, matching: find.byType(FilledButton)),
        )
        .flagsCollection
        .isEnabled,
    Tristate.isTrue,
  );
  semanticsHandle.dispose();
  expect(tester.takeException(), isNull);
  await capture?.call();
  if (listTab != null) {
    final arrow = find.byKey(Key('$prefix-map-${personal.release.id}'));
    await tester.ensureVisible(arrow);
    await tester.pumpAndSettle();
    await tester.tap(arrow);
    await tester.pumpAndSettle();
    final router = h.container.read(routerProvider);
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      programDetailLocation(personal.release.id),
    );
    expect(find.byKey(const Key('program-paywall')), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.last.matchedLocation,
      AzmRoutes.homeChallengesLocation,
    );
    final listScroll = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(const Key('program-list')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    listScroll.position.jumpTo(0);
    await tester.pumpAndSettle();
    final selected = find.byKey(Key('program-filter-${listTab.name}'));
    final semantics = tester.ensureSemantics();
    expect(
      tester.getSemantics(selected).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    semantics.dispose();
    expect(badge, findsOneWidget);
  }
}
