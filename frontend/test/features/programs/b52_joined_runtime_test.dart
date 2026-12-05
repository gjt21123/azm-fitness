import 'dart:convert';
import 'dart:io';

import 'package:azm_app/app/app.dart';
import 'package:azm_app/app/l10n/app_localizations.dart';
import 'package:azm_app/app/router/app_router.dart';
import 'package:azm_app/app/state/app_providers.dart';
import 'package:azm_app/core/backend/supabase_backend.dart';
import 'package:azm_app/core/mocks/mock_backend.dart';
import 'package:azm_app/core/models/enrollment.dart';
import 'package:azm_app/core/models/program_listing.dart';
import 'package:azm_app/core/models/workout_release.dart';
import 'package:azm_app/features/auth/application/session_controller.dart';
import 'package:azm_app/features/home/data/launch_promo_store.dart';
import 'package:azm_app/features/programs/presentation/program_cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../support/workout_test_harness.dart';

// Only maps the Supabase URL prefix and supplies a local synthetic user JWT.
// Response bytes and RPC request bodies go unchanged to real PostgREST.
class LoopbackClient extends http.BaseClient {
  LoopbackClient(this.token) : inner = IOClient(HttpClient());
  final String token;
  final http.Client inner;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final uri = request.url.replace(
      path: request.url.path.replaceFirst('/rest/v1', ''),
    );
    final forwarded = http.Request(request.method, uri)
      ..headers.addAll(request.headers)
      ..headers['Authorization'] = 'Bearer $token'
      ..bodyBytes = await request.finalize().toBytes();
    return inner.send(forwarded).timeout(const Duration(seconds: 15));
  }

  @override
  void close() => inner.close();
}

// Unrelated application services retain the established mock harness. All
// catalogue, selected workout, active enrollment and enrollment RPC are real.
class JoinedBackend extends MockBackend {
  JoinedBackend(this.reader) : super(programLevels: true) {
    freeAccessUntil = DateTime.utc(2099);
  }
  final SupabaseBackend reader;
  final enrolled = <String>[];
  @override
  Future<List<ProgramListing>> fetchProgramListings({required String locale}) =>
      reader.fetchProgramListings(locale: locale);
  @override
  Future<ProgramListing?> fetchPersonalPlanListing({
    required String locale,
    required String level,
    required String focus,
  }) => reader.fetchPersonalPlanListing(
    locale: locale,
    level: level,
    focus: focus,
  );
  @override
  Future<ProgramEnrollmentView?> fetchActiveEnrollment({
    required String locale,
  }) => reader.fetchActiveEnrollment(locale: locale);
  @override
  Future<WorkoutReleaseView?> fetchWorkoutRelease({
    required String locale,
    required String workoutReleaseId,
  }) => reader.fetchWorkoutRelease(
    locale: locale,
    workoutReleaseId: workoutReleaseId,
  );
  @override
  Future<EnrollInProgramResult> enrollInProgram({
    required String clientEnrollmentId,
    required String programReleaseId,
  }) {
    enrolled.add(programReleaseId);
    return reader.enrollInProgram(
      clientEnrollmentId: clientEnrollmentId,
      programReleaseId: programReleaseId,
    );
  }
}

void main() {
  final fixturePath = Platform.environment['B52_FIXTURE'];
  if (fixturePath == null) {
    test(
      'B52 requires the isolated runtime orchestrator',
      () {},
      skip: 'Run backend/supabase/tests/b52-joined-runtime.mjs',
    );
    return;
  }
  final fixture =
      jsonDecode(File(fixturePath).readAsStringSync()) as Map<String, dynamic>;
  for (final raw in fixture['cases'] as List) {
    final scenario = raw as Map<String, dynamic>;
    final language = scenario['locale'] as String;
    final width = (scenario['width'] as num).toDouble();
    final back = scenario['back'] as String;
    testWidgets('B52 real read Muscle Start Day 1 Back $language $width $back', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 950);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final prior = HttpOverrides.current;
      HttpOverrides.global = null;
      final transport = (await tester.runAsync(
        () async => LoopbackClient(scenario['token'] as String),
      ))!;
      final client = (await tester.runAsync(
        () async => SupabaseClient(
          'http://127.0.0.1:55427',
          'sb_publishable_synthetic',
          httpClient: transport,
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      ))!;
      final reader = SupabaseBackend(client);
      final backend = JoinedBackend(reader);
      final h = WorkoutHarness(
        backend: backend,
        overrides: [
          launchPromoStoreProvider.overrideWithValue(MemoryLaunchPromoStore()),
        ],
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        h.dispose();
        await reader.dispose();
        await client.dispose();
        transport.close();
        HttpOverrides.global = prior;
      });
      final ordinary = (await tester.runAsync(
        () => reader.fetchProgramListings(locale: language),
      ))!;
      final personal = (await tester.runAsync(
        () => reader.fetchPersonalPlanListing(
          locale: language,
          level: 'beginner',
          focus: 'full_body',
        ),
      ))!;
      final expected = (fixture['rows'] as List).cast<Map<String, dynamic>>();
      final expectedPersonal = expected.singleWhere(
        (r) => r['slug'] == 'personal-plan-beginner-full-body',
      );
      expect(personal.release.id, expectedPersonal['id']);
      expect(personal.programId, expectedPersonal['program_id']);
      expect(personal.goalCode, 'general_fitness');
      expect(personal.tabMembership.decisions, {'muscle_building': true});
      expect(
        ordinary.map((r) => r.release.id),
        expected.where((r) => r['personal_level'] == null).map((r) => r['id']),
      );
      for (final listing in [...ordinary, personal]) {
        expect(fixture['hidden'], isNot(contains(listing.release.id)));
        final row = expected.singleWhere((r) => r['id'] == listing.release.id);
        final translation = (row['translations'] as List).singleWhere(
          (t) => t['locale'] == language,
        );
        expect(listing.release.translations.single.title, translation['title']);
        expect(
          listing.release.translations.single.description,
          translation['description'],
        );
        expect(
          listing.release.days.map((d) => d.id),
          (row['days'] as List).map((d) => d['id']),
        );
        for (final day in listing.release.days) {
          final sqlDay = (row['days'] as List).singleWhere(
            (d) => d['id'] == day.id,
          );
          expect(day.workoutReleaseId, sqlDay['workout']);
          expect(
            day.workout!.title,
            (sqlDay['translations'] as List).singleWhere(
              (t) => t['locale'] == language,
            )['title'],
          );
        }
      }
      expect(ordinary.every((r) => r.tabMembership.decisions.isEmpty), isTrue);
      final legacy = await tester.runAsync(
        () => reader.fetchPersonalPlanListing(
          locale: language,
          level: 'intermediate',
          focus: 'full_body',
        ),
      );
      expect(legacy!.tabMembership.decisions, isEmpty);
      h.container
          .read(localeControllerProvider.notifier)
          .select(Locale(language));
      await h.container.read(sessionControllerProvider.notifier).signIn();
      Future<void> settle() async {
        // Real sockets need real event-loop time outside the widget fake clock.
        for (var i = 0; i < 40; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const AzmApp(),
        ),
      );
      await settle();
      if (find.byKey(const Key('home-promo-close')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('home-promo-close')));
        await settle();
      }
      await tester.ensureVisible(find.byKey(const Key('home-challenges-more')));
      await tester.tap(find.byKey(const Key('home-challenges-more')));
      await settle();
      List<ProgramChallengeCard> cards() => tester
          .widgetList<ProgramChallengeCard>(find.byType(ProgramChallengeCard))
          .toList();
      final all = cards().map((c) => c.release.id).toList();
      final muscle = find.byKey(const Key('program-filter-muscleBuilding'));
      await tester.ensureVisible(muscle);
      await tester.tap(muscle);
      await settle();
      expect(cards().first.release.id, personal.release.id);
      expect(
        cards().first.forYouLabel,
        AppL10n.of(tester.element(muscle)).cl1bForYouPersonalised,
      );
      expect(
        Directionality.of(tester.element(muscle)),
        language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      );
      final catalogue = tester.element(find.byKey(const Key('program-list')));
      final start = find.byKey(Key('program-card-cta-${personal.release.id}'));
      await tester.ensureVisible(start);
      await tester.tap(start);
      await settle();
      expect(backend.enrolled, [personal.release.id]);
      final enrollment = await tester.runAsync(
        () => reader.fetchActiveEnrollment(locale: language),
      );
      expect(enrollment!.release.id, personal.release.id);
      expect(enrollment.release.days.first.id, personal.release.days.first.id);
      final router = h.container.read(routerProvider);
      expect(
        router.state.uri,
        Uri(
          path: '/workout',
          queryParameters: {'day': personal.release.days.first.id},
        ),
      );
      expect(find.byKey(const Key('workout-preview')), findsOneWidget);
      if (back == 'platform') {
        expect(await tester.binding.handlePopRoute(), isTrue);
      } else {
        await tester.tap(find.byType(BackButton));
      }
      await settle();
      expect(router.state.uri.path, '/home/challenges');
      expect(
        tester.element(find.byKey(const Key('program-list'))),
        same(catalogue),
      );
      tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(const Key('program-list')),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position
          .jumpTo(0);
      await settle();
      expect(
        tester
            .widget<Semantics>(
              find
                  .descendant(of: muscle, matching: find.byType(Semantics))
                  .first,
            )
            .properties
            .selected,
        isTrue,
      );
      expect(cards().first.release.id, personal.release.id);
      expect(backend.enrolled, [personal.release.id]);
      final allTab = find.byKey(const Key('program-filter-all'));
      await tester.ensureVisible(allTab);
      await tester.tap(allTab);
      await settle();
      expect(cards().map((c) => c.release.id), all);
      expect(tester.takeException(), isNull);
    });
  }
}
