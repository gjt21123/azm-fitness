import 'dart:convert';
import 'dart:io';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/backend/supabase_backend.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/mocks/program_listing_fixtures.dart';
import 'package:azm_app/core/models/program_listing.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/home/data/launch_promo_store.dart';
import 'package:azm_app/features/programs/application/program_catalog.dart';
import 'package:azm_app/features/programs/application/program_controller.dart';
import 'package:azm_app/features/programs/presentation/program_cards.dart';
import 'package:azm_app/features/programs/presentation/program_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../support/ct24_membership.dart';
import '../../support/workout_test_harness.dart';

class MembershipRouteBackend extends MockBackend {
  MembershipRouteBackend() : super(programLevels: true) {
    client = SupabaseClient(
      'https://example.supabase.co',
      'sb_publishable_test',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        personalReads++;
        final modern = request.url.queryParameters['select']!.contains(
          'tab_membership_version',
        );
        if (mode == 'transport') throw const SocketException('offline');
        if (mode == 'denied') {
          return http.Response(
            '{"code":"42501","message":"denied"}',
            403,
            request: request,
          );
        }
        if (mode == 'legacy' && modern) {
          return http.Response(
            '{"code":"PGRST204","message":"missing tab_membership_version"}',
            400,
            request: request,
          );
        }
        if (base == null || mode == 'absent') {
          return http.Response('[]', 200, request: request);
        }
        final row = Map<String, dynamic>.from(
          (ct24Fixture()['rows'] as List)[2] as Map,
        );
        if (mode == 'excluded') {
          row['tab_memberships'] = {'muscle_building': 'exclude'};
        }
        if (mode == 'unknown') row['tab_memberships'] = {};
        if (mode == 'malformed') row['tab_memberships'] = null;
        if (mode == 'missing') row.remove('tab_memberships');
        if (mode == 'future') row['tab_membership_version'] = 2;
        if (mode == 'legacy') {
          row.remove('tab_membership_version');
          row.remove('tab_memberships');
        }
        return http.Response(
          jsonEncode([ct24Wire(row, base: base)]),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    reader = SupabaseBackend(client);
    freeAccessUntil = DateTime.utc(2099);
  }
  late final SupabaseClient client;
  late final SupabaseBackend reader;
  String mode = 'approved';
  int personalReads = 0;
  ProgramListing? base;
  final enrolledReleaseIds = <String>[];

  @override
  Future<EnrollInProgramResult> enrollInProgram({
    required String clientEnrollmentId,
    required String programReleaseId,
  }) {
    enrolledReleaseIds.add(programReleaseId);
    return super.enrollInProgram(
      clientEnrollmentId: clientEnrollmentId,
      programReleaseId: programReleaseId,
    );
  }

  @override
  Future<ProgramEnrollmentView?> fetchActiveEnrollment({
    required String locale,
  }) async {
    final active = await super.fetchActiveEnrollment(locale: locale);
    // The base mock's legacy enrollment projection always carries Home Start.
    // Pin Strength Plus to the actual requested release for this route fixture.
    if (active == null ||
        enrolledReleaseIds.lastOrNull != MockBackend.gatedProgramReleaseId) {
      return active;
    }
    final listing = (await fetchProgramListings(locale: locale)).singleWhere(
      (row) => row.release.id == MockBackend.gatedProgramReleaseId,
    );
    return ProgramEnrollmentView(
      id: active.id,
      status: active.status,
      startedOn: active.startedOn,
      release: listing.release,
    );
  }

  @override
  Future<ProgramListing?> fetchPersonalPlanListing({
    required String locale,
    required String level,
    required String focus,
  }) async {
    base = await super.fetchPersonalPlanListing(
      locale: locale,
      level: level,
      focus: focus,
    );
    return reader.fetchPersonalPlanListing(
      locale: locale,
      level: level,
      focus: focus,
    );
  }

  Future<void> closeReader() async {
    await reader.dispose();
    await client.dispose();
  }
}

void main() {
  for (final locale in [const Locale('ar'), const Locale('en')]) {
    for (final width in [360.0, 425.0]) {
      for (final mode in [
        'approved',
        'excluded',
        'unknown',
        'legacy',
        'absent',
        'malformed',
        'transport',
        'denied',
        'missing',
        'future',
      ]) {
        testWidgets('Home More Muscle $mode ${locale.languageCode} $width', (
          tester,
        ) async {
          tester.view.physicalSize = Size(width, 950);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final backend = (await tester.runAsync(
            () async => MembershipRouteBackend(),
          ))!;
          final h = WorkoutHarness(
            backend: backend,
            overrides: [
              launchPromoStoreProvider.overrideWithValue(
                MemoryLaunchPromoStore(),
              ),
            ],
          );
          addTearDown(() async {
            await tester.pumpWidget(const SizedBox());
            h.dispose();
            await tester.runAsync(backend.closeReader);
          });
          h.container.read(localeControllerProvider.notifier).select(locale);
          await h.container.read(sessionControllerProvider.notifier).signIn();
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: h.container,
              child: const AzmApp(),
            ),
          );
          await tester.pumpAndSettle();
          if (find.byKey(const Key('home-promo-close')).evaluate().isNotEmpty) {
            await tester.tap(find.byKey(const Key('home-promo-close')));
            await tester.pumpAndSettle();
          }
          backend.mode = mode;
          h.container.invalidate(forYouPickProvider);
          await tester.ensureVisible(
            find.byKey(const Key('home-challenges-more')),
          );
          await tester.tap(find.byKey(const Key('home-challenges-more')));
          await tester.pumpAndSettle();
          // Snapshot rendered All order before switching; do not use the
          // production filtering function as the expected-order oracle.
          final originalAllIds = tester
              .widgetList<ProgramChallengeCard>(
                find.byType(ProgramChallengeCard),
              )
              .map((card) => card.release.id)
              .toList();
          final muscle = find.byKey(const Key('program-filter-muscleBuilding'));
          await tester.ensureVisible(muscle);
          await tester.tap(muscle);
          await tester.pumpAndSettle();
          expect(
            Directionality.of(
              tester.element(find.byKey(const Key('program-list'))),
            ),
            locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
          );
          List<ProgramChallengeCard> cards() => tester
              .widgetList<ProgramChallengeCard>(
                find.byType(ProgramChallengeCard),
              )
              .toList();
          if (mode == 'transport') {
            // Advance the SDK's real GET retry backoff before asserting the error.
            for (var retry = 0; retry < 4; retry++) {
              await tester.pump(const Duration(seconds: 10));
              await tester.pumpAndSettle();
            }
          }
          final failing = [
            'malformed',
            'transport',
            'denied',
            'missing',
            'future',
          ].contains(mode);
          if (failing) {
            expect(
              find.byKey(const Key('personal-plan-read-error')),
              findsOneWidget,
            );
            expect(
              find.text(
                AppL10n.of(tester.element(muscle)).ct24PersonalPlanReadError,
              ),
              findsOneWidget,
            );
            expect(cards(), isNotEmpty);
            expect(cards().every((c) => c.forYouLabel == null), isTrue);
            final ordinary = cards().first.release.id;
            await tester.ensureVisible(
              find.byKey(Key('program-card-map-$ordinary')),
            );
            await tester.tap(find.byKey(Key('program-card-map-$ordinary')));
            await tester.pumpAndSettle();
            expect(
              h.container
                  .read(routerProvider)
                  .routerDelegate
                  .currentConfiguration
                  .last
                  .matchedLocation,
              programDetailLocation(ordinary),
            );
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            final reads = backend.personalReads;
            backend.mode = 'approved';
            await tester.ensureVisible(
              find.byKey(const Key('personal-plan-retry')),
            );
            await tester.tap(find.byKey(const Key('personal-plan-retry')));
            await tester.pumpAndSettle();
            expect(backend.personalReads, greaterThan(reads));
            expect(
              find.byKey(const Key('personal-plan-read-error')),
              findsNothing,
            );
          }
          final approved = mode == 'approved' || failing;
          const id = ProgramListingFixtures.personalPlanReleaseId;
          if (approved) {
            expect(cards().first.release.id, id);
            expect(
              cards().first.forYouLabel,
              AppL10n.of(tester.element(muscle)).cl1bForYouPersonalised,
            );
            final cta = find.byKey(const Key('program-card-map-$id'));
            await tester.ensureVisible(cta);
            await tester.tap(cta);
            await tester.pumpAndSettle();
            expect(
              h.container
                  .read(routerProvider)
                  .routerDelegate
                  .currentConfiguration
                  .last
                  .matchedLocation,
              programDetailLocation(id),
            );
            await tester.binding.handlePopRoute();
            await tester.pumpAndSettle();
            expect(cards().first.release.id, id);
          } else {
            expect(cards().any((c) => c.release.id == id), isFalse);
          }
          final tab = tester.widget<Semantics>(
            find.descendant(of: muscle, matching: find.byType(Semantics)).first,
          );
          expect(tab.properties.selected, isTrue);
          if (mode == 'approved') {
            final goals = await backend.fetchGoals(locale: locale.languageCode);
            expect(goals.length, greaterThan(1));
            for (final goal in [goals.first, goals.last]) {
              await backend.replaceUserGoals([goal.id]);
              h.container.invalidate(forYouPickProvider);
              final reselected = await h.container.read(
                forYouPickProvider.future,
              );
              await tester.pumpAndSettle();
              expect(reselected!.listing.release.id, id);
              expect(reselected.listing.personalLevel, 'beginner');
              expect(reselected.listing.personalFocus, 'full_body');
              expect(cards().first.release.id, id);
            }
          }
          final all = find.byKey(const Key('program-filter-all'));
          await tester.ensureVisible(all);
          await tester.tap(all);
          await tester.pumpAndSettle();
          final pick = await h.container.read(forYouPickProvider.future);
          final expectedIds = failing
              ? [id, ...originalAllIds.where((releaseId) => releaseId != id)]
              : originalAllIds;
          expect(cards().map((card) => card.release.id), expectedIds);
          if (approved) {
            final start = find.byKey(Key('program-card-cta-$id'));
            await tester.ensureVisible(start);
            await tester.tap(start);
            await tester.pumpAndSettle();
            expect(
              (await backend.fetchActiveEnrollment(locale: locale.languageCode))
                  ?.release
                  .id,
              id,
            );
            expect(h.container.read(routerProvider).state.uri.path, '/workout');
          }
          if (mode == 'absent') expect(pick?.personalised, isNot(true));
          expect(tester.takeException(), isNull);
        });
      }
      for (final routeMode in ['approved', 'legacy']) {
        for (final scale in [1.0, 2.0]) {
          for (final backMethod in ['platform', 'toolbar']) {
            testWidgets(
              'Start from Muscle restores catalogue ${locale.languageCode} $width $backMethod $routeMode $scale',
              (tester) async {
                tester.view.physicalSize = Size(width, 950);
                tester.view.devicePixelRatio = 1;
                addTearDown(tester.view.resetPhysicalSize);
                addTearDown(tester.view.resetDevicePixelRatio);
                final backend = (await tester.runAsync(
                  () async => MembershipRouteBackend(),
                ))!;
                backend.mode = routeMode;
                final h = WorkoutHarness(
                  backend: backend,
                  overrides: [
                    launchPromoStoreProvider.overrideWithValue(
                      MemoryLaunchPromoStore(),
                    ),
                  ],
                );
                addTearDown(() async {
                  await tester.pumpWidget(const SizedBox());
                  h.dispose();
                  await tester.runAsync(backend.closeReader);
                });
                h.container
                    .read(localeControllerProvider.notifier)
                    .select(locale);
                await h.container
                    .read(sessionControllerProvider.notifier)
                    .signIn();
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
                if (find
                    .byKey(const Key('home-promo-close'))
                    .evaluate()
                    .isNotEmpty) {
                  await tester.tap(find.byKey(const Key('home-promo-close')));
                  await tester.pumpAndSettle();
                }
                Future<void> reveal(Finder target) async {
                  if (target.evaluate().isEmpty) {
                    final scroll = tester.state<ScrollableState>(
                      find
                          .descendant(
                            of: find.byKey(const Key('program-list')),
                            matching: find.byType(Scrollable),
                          )
                          .first,
                    );
                    scroll.position.jumpTo(0);
                    await tester.pumpAndSettle();
                  }
                  await Scrollable.ensureVisible(
                    tester.element(target),
                    alignment: 0.5,
                  );
                  await tester.pumpAndSettle();
                }

                final homeElement = tester.element(
                  find.byKey(const Key('home')),
                );
                await reveal(find.byKey(const Key('home-challenges-more')));
                await tester.tap(find.byKey(const Key('home-challenges-more')));
                await tester.pumpAndSettle();
                final originalAllIds = tester
                    .widgetList<ProgramChallengeCard>(
                      find.byType(ProgramChallengeCard),
                    )
                    .map((card) => card.release.id)
                    .toList();
                expect(
                  originalAllIds.first,
                  ProgramListingFixtures.personalPlanReleaseId,
                );
                final muscle = find.byKey(
                  const Key('program-filter-muscleBuilding'),
                );
                await reveal(muscle);
                await tester.tap(muscle);
                await tester.pumpAndSettle();
                final selectedTab = tester.widget<Semantics>(
                  find
                      .descendant(of: muscle, matching: find.byType(Semantics))
                      .first,
                );
                expect(selectedTab.properties.selected, isTrue);
                final personal = tester
                    .widgetList<ProgramChallengeCard>(
                      find.byType(ProgramChallengeCard),
                    )
                    .first;
                final id = personal.release.id;
                if (routeMode == 'approved') {
                  expect(id, ProgramListingFixtures.personalPlanReleaseId);
                } else {
                  expect(
                    id,
                    isNot(ProgramListingFixtures.personalPlanReleaseId),
                  );
                }
                expect(
                  personal.forYouLabel,
                  routeMode == 'approved'
                      ? AppL10n.of(tester.element(muscle))
                            .cl1bForYouPersonalised
                      : null,
                );
                final firstDay = personal.release.days.first;
                expect(
                  await backend.fetchActiveEnrollment(
                    locale: locale.languageCode,
                  ),
                  isNull,
                );
                expect(backend.enrolledReleaseIds, isEmpty);
                final catalogueElement = tester.element(
                  find.byKey(const Key('program-list')),
                );
                final router = h.container.read(routerProvider);
                final catalogueDepth =
                    router.routerDelegate.currentConfiguration.matches.length;
                // Do not switch to All or use the Map arrow before this Start.
                final start = find.byKey(Key('program-card-cta-$id'));
                await reveal(start);
                expect(start.hitTestable(), findsOneWidget);
                await tester.tap(start);
                await tester.pumpAndSettle();
                expect(backend.enrolledReleaseIds, [id]);
                final enrollment = await backend.fetchActiveEnrollment(
                  locale: locale.languageCode,
                );
                expect(enrollment!.release.id, id);
                expect(enrollment.release.days.first.id, firstDay.id);
                final destination = Uri(
                  path: '/workout',
                  queryParameters: {'day': firstDay.id},
                );
                expect(router.state.uri, destination);
                expect(
                  find.byKey(const Key('workout-preview')),
                  findsOneWidget,
                );
                expect(find.byKey(const Key('program-list')), findsNothing);
                expect(router.canPop(), isTrue);
                expect(
                  router.routerDelegate.currentConfiguration.matches.length,
                  catalogueDepth + 1,
                );
                expect(find.byType(BackButton), findsOneWidget);
                final platformCalls = <MethodCall>[];
                tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
                  SystemChannels.platform,
                  (call) async {
                    platformCalls.add(call);
                    return null;
                  },
                );
                addTearDown(
                  () => tester.binding.defaultBinaryMessenger
                      .setMockMethodCallHandler(SystemChannels.platform, null),
                );
                // Dispatch the framework event used for platform Back; this test
                // does not claim a physical device/OS navigation pass.
                if (backMethod == 'platform') {
                  expect(await tester.binding.handlePopRoute(), isTrue);
                } else {
                  await tester.tap(find.byType(BackButton));
                }
                await tester.pumpAndSettle();
                expect(
                  platformCalls.where(
                    (call) => call.method == 'SystemNavigator.pop',
                  ),
                  isEmpty,
                );
                expect(router.state.uri.path, '/home/challenges');
                expect(
                  router.routerDelegate.currentConfiguration.matches.length,
                  catalogueDepth,
                );
                expect(
                  tester.element(find.byKey(const Key('program-list'))),
                  same(catalogueElement),
                );
                await reveal(muscle);
                await tester.pumpAndSettle();
                expect(
                  tester
                      .widget<Semantics>(
                        find
                            .descendant(
                              of: muscle,
                              matching: find.byType(Semantics),
                            )
                            .first,
                      )
                      .properties
                      .selected,
                  isTrue,
                );
                expect(
                  h.container
                      .read(activeEnrollmentProvider)
                      .valueOrNull!
                      .release
                      .id,
                  id,
                );
                expect(backend.enrolledReleaseIds, [id]);
                // Opening the enrolled day reuses enrollment and pushes only one
                // preview; one Back must again expose the same catalogue instance.
                await reveal(start);
                expect(start.hitTestable(), findsOneWidget);
                await tester.tap(start);
                expect(start.hitTestable(), findsOneWidget);
                await tester.tap(start);
                await tester.pumpAndSettle();
                expect(router.state.uri, destination);
                expect(
                  router.routerDelegate.currentConfiguration.matches.length,
                  catalogueDepth + 1,
                );
                expect(backend.enrolledReleaseIds, [id]);
                await tester.tap(find.byType(BackButton));
                await tester.pumpAndSettle();
                expect(
                  tester.element(find.byKey(const Key('program-list'))),
                  same(catalogueElement),
                );
                await reveal(muscle);
                await tester.pumpAndSettle();
                expect(
                  tester
                      .widget<Semantics>(
                        find
                            .descendant(
                              of: muscle,
                              matching: find.byType(Semantics),
                            )
                            .first,
                      )
                      .properties
                      .selected,
                  isTrue,
                );
                expect(backend.enrolledReleaseIds, [id]);
                final all = find.byKey(const Key('program-filter-all'));
                await reveal(all);
                await tester.tap(all);
                await tester.pumpAndSettle();
                expect(
                  tester
                      .widgetList<ProgramChallengeCard>(
                        find.byType(ProgramChallengeCard),
                      )
                      .map((card) => card.release.id),
                  originalAllIds,
                );
                await tester.tap(find.byType(BackButton));
                await tester.pumpAndSettle();
                expect(router.state.uri.path, '/home');
                expect(
                  tester.element(find.byKey(const Key('home'))),
                  same(homeElement),
                );
                expect(router.canPop(), isFalse);
                expect(
                  platformCalls.where(
                    (call) => call.method == 'SystemNavigator.pop',
                  ),
                  isEmpty,
                );
                expect(tester.takeException(), isNull);
              },
            );
          }
        }
      }
    }
  }
}
