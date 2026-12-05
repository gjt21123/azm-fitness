import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/domain/auth_event.dart';
import '../../features/auth/domain/auth_failure.dart';
import '../../features/paywall/domain/premium.dart';
import '../config/app_config.dart';
import '../deeplinks/azm_deep_links.dart';
import '../errors/azm_error.dart';
import '../errors/error_mapper.dart';
import '../models/catalog.dart';
import '../models/content_section.dart';
import '../models/custom_workout.dart';
import '../models/data_rights.dart';
import '../models/enrollment.dart';
import '../models/free_workout.dart';
import '../models/legal_document.dart';
import '../models/metrics.dart';
import '../models/profile.dart';
import '../models/program_listing.dart';
import '../models/reference_option.dart';
import '../models/workout.dart';
import '../models/workout_release.dart';
import 'azm_backend.dart';

/// The real backend: direct PostgREST reads plus the six contracted RPCs.
///
/// It is deliberately thin. Every call goes through [_guard], so no Supabase
/// exception escapes this file and everything above the boundary sees only
/// [AzmFailure]. Mocks stay the default backend; this class is reached only
/// when the build was given a project URL and a publishable key
/// (`AppConfig.fromEnvironment`, `frontend/config/development.json`).
class SupabaseBackend implements AzmBackend {
  SupabaseBackend(this._client, {this.mapper = const AzmErrorMapper()}) {
    // Seeded before the subscription so [lastAuthEvent] is truthful the
    // instant this object exists, for any synchronous reader.
    //
    // The comment that stood here until SF0 claimed `onAuthStateChange`
    // "replays nothing to a late listener". That is wrong for gotrue 2.27.2:
    // the stream is backed by a `ReplaySubject`, and `Supabase.initialize`
    // emits `initialSession` into it *before* this constructor runs, so the
    // event does arrive — one microtask late. `bootstrap.dart` has already
    // called `SessionController.restore()` by then and nothing consumed the
    // late event, so a restored session was thrown away on every cold start
    // and the router redirected to `/auth` (DEF-04, field test 2026-09-10).
    final restored = _client.auth.currentSession;
    _lastAuthEvent = AuthEvent(
      AuthEventKind.initialSession,
      hasSession: restored != null,
    );
    // Still subscribed in the constructor rather than lazily so
    // [lastAuthEvent] tracks the deep-link events a screen may mount after.
    _authSubscription = _client.auth.onAuthStateChange.listen(
      (state) {
        final event = _toAuthEvent(state);
        _lastAuthEvent = event;
        if (_authEvents.hasListener) _authEvents.add(event);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!_authEvents.hasListener) return;
        _authEvents.addError(
          error is AuthException
              ? _mapAuthException(error)
              : const AuthFailure(AuthFailureReason.unknown),
          stackTrace,
        );
      },
    );
  }

  final SupabaseClient _client;
  final AzmErrorMapper mapper;

  final StreamController<AuthEvent> _authEvents =
      StreamController<AuthEvent>.broadcast();
  StreamSubscription<AuthState>? _authSubscription;
  AuthEvent? _lastAuthEvent;

  /// Releases the auth subscription. Called by `backendProvider`'s dispose.
  Future<void> dispose() async {
    await _authSubscription?.cancel();
    await _authEvents.close();
  }

  // --- Auth: email/password (D-001) ------------------------------------------

  @override
  Stream<AuthEvent> get authEvents => _authEvents.stream;

  @override
  AuthEvent? get lastAuthEvent => _lastAuthEvent;

  @override
  bool get hasCurrentSession => _client.auth.currentSession != null;

  @override
  Future<void> handleAuthDeepLink(Uri uri) async {
    // The app disables `supabase_flutter`'s own deep-link observer
    // (`bootstrap.dart`) and does the exchange here instead, so there is
    // exactly one `app_links` subscription in the process. `getSessionFromUrl`
    // is the same call that observer makes; it emits `signedIn` or
    // `passwordRecovery` on [authEvents].
    //
    // Only the PKCE `?code=` form is exchanged (S19-F12). gotrue 2.27.2 folds
    // the fragment into the query and, even under PKCE, installs any
    // `access_token` it finds there, so a crafted implicit-flow link would
    // sign the user into someone else's account. [AzmDeepLinks.parse] refuses
    // such a link, and the fragment is stripped before the call as well.
    final link = AzmDeepLinks.parse(uri);
    if (link == null || !link.carriesSession) {
      // An error link carries its reason in the route's `error_code`; there is
      // nothing to exchange and `getSessionFromUrl` would only rephrase it.
      return;
    }
    try {
      await _client.auth.getSessionFromUrl(uri.removeFragment());
    } on AuthException catch (error, stackTrace) {
      // For example a link opened on a different device from the one that
      // started the flow: PKCE keeps the code verifier in local storage.
      if (_authEvents.hasListener) {
        _authEvents.addError(_mapAuthException(error), stackTrace);
      }
    } catch (error, stackTrace) {
      if (_authEvents.hasListener) {
        _authEvents.addError(
          const AuthFailure(AuthFailureReason.unknown),
          stackTrace,
        );
      }
    }
  }

  @override
  Future<void> signUpWithPassword({
    required String email,
    required String password,
  }) {
    return _guardAuth(
      () => _client.auth.signUp(
        email: email,
        password: password,
        emailRedirectTo: AzmDeepLinks.confirm,
      ),
    );
  }

  @override
  Future<Profile?> signInWithPassword({
    required String email,
    required String password,
  }) {
    return _guardAuth(() async {
      await _client.auth.signInWithPassword(email: email, password: password);
      return fetchProfile();
    });
  }

  @override
  Future<void> signOut() {
    return _guardAuth(() => _client.auth.signOut());
  }

  @override
  Future<void> resendConfirmationEmail({required String email}) {
    return _guardAuth(
      () => _client.auth.resend(
        type: OtpType.signup,
        email: email,
        emailRedirectTo: AzmDeepLinks.confirm,
      ),
    );
  }

  @override
  Future<void> requestPasswordReset({required String email}) {
    return _guardAuth(
      () => _client.auth.resetPasswordForEmail(
        email,
        redirectTo: AzmDeepLinks.reset,
      ),
    );
  }

  @override
  Future<void> updatePassword({required String newPassword}) {
    return _guardAuth(
      () => _client.auth.updateUser(UserAttributes(password: newPassword)),
    );
  }

  // --- Guest identity and account linking (auth-guest.v1) --------------------

  @override
  bool get currentSessionIsGuest =>
      _client.auth.currentSession != null &&
      (_client.auth.currentUser?.isAnonymous ?? false);

  @override
  Future<void> signInAsGuest() {
    return _guardAuth(() => _client.auth.signInAnonymously());
  }

  @override
  Future<void> linkEmail({required String email}) {
    return _guardAuth(
      () => _client.auth.updateUser(
        UserAttributes(email: email),
        emailRedirectTo: AzmDeepLinks.confirm,
      ),
    );
  }

  @override
  Future<void> linkGoogle({required String idToken, String? accessToken}) {
    return _guardAuth(
      () => _client.auth.linkIdentityWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      ),
    );
  }

  @override
  Future<Profile?> signInWithGoogle({
    required String idToken,
    String? accessToken,
  }) {
    return _guardAuth(() async {
      await _client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: accessToken,
      );
      return fetchProfile();
    });
  }

  // --- Legal documents and reference data -------------------------------------

  @override
  Future<List<Goal>> fetchGoals({required String locale}) {
    return _guard(() async {
      final rows = await _client
          .from('goals')
          .select('id,code,translations:goal_translations(name)')
          .eq('is_active', true)
          .eq('goal_translations.locale', locale)
          .order('sort_order');
      return rows
          .map(_flattenReferenceRow)
          .map(Goal.fromJson)
          .toList(growable: false);
    });
  }

  @override
  Future<List<EquipmentOption>> fetchEquipment({required String locale}) {
    return _guard(() async {
      final rows = await _client
          .from('equipment')
          .select('id,code,translations:equipment_translations(name)')
          .eq('is_active', true)
          .eq('equipment_translations.locale', locale)
          .order('sort_order');
      return rows
          .map(_flattenReferenceRow)
          .map(EquipmentOption.fromJson)
          .toList(growable: false);
    });
  }

  @override
  Future<List<MuscleGroupOption>> fetchMuscleGroups({required String locale}) {
    return _guard(() async {
      final rows = await _client
          .from('muscle_groups')
          .select('id,code,translations:muscle_group_translations(name)')
          .eq('is_active', true)
          .eq('muscle_group_translations.locale', locale)
          .order('sort_order');
      return rows
          .map(_flattenReferenceRow)
          .map(MuscleGroupOption.fromJson)
          .toList(growable: false);
    });
  }

  @override
  Future<List<LegalDocumentVersion>> fetchCurrentLegalDocuments({
    required String locale,
  }) {
    return _guard(() async {
      final rows = await _client
          .from('legal_document_versions')
          .select()
          .eq('is_current', true)
          .eq('locale', locale);
      return rows.map(LegalDocumentVersion.fromJson).toList(growable: false);
    });
  }

  static Map<String, dynamic> _flattenReferenceRow(Map<String, dynamic> row) {
    final translations = row['translations'] as List<dynamic>?;
    final name = translations != null && translations.isNotEmpty
        ? (translations.first as Map<String, dynamic>)['name'] as String
        : row['code'] as String;
    return <String, dynamic>{
      'id': row['id'],
      'code': row['code'],
      'name': name,
    };
  }

  @override
  Future<Profile?> fetchProfile() {
    return _guard(() async {
      final row = await _client.from('profiles').select().maybeSingle();
      if (row == null) return null;
      return Profile.fromJson(row);
    });
  }

  @override
  Future<CatalogPage> fetchExerciseReleases(CatalogQuery query) {
    return _guard(() async {
      if (query.limit < 1 || query.limit > AppConfig.maxCatalogPageSize) {
        throw AzmFailure.code(
          AzmErrorCode.invalidArgument,
          details: <String, Object?>{'field': 'limit'},
        );
      }

      var filter = _client
          .from('exercise_releases')
          .select(catalogSelect(query))
          .eq('status', 'published')
          .eq('exercise_translations.locale', query.locale);

      final search = query.normalizedSearch;
      if (search != null) {
        // Scoped to the translations embed, which is `!inner` exactly when a
        // search term exists, so a non-matching release drops out of the
        // result instead of returning with an empty embed. data-access
        // 1.8.0: `search_text` holds the normalised name, summary and
        // aliases, and the term carries the same normalisation.
        final pattern = searchPattern(search);
        filter = filter.or(
          'search_text.ilike.$pattern',
          referencedTable: 'translations',
        );
      }
      final difficulty = query.difficulty?.wireValue;
      if (difficulty != null) {
        filter = filter.eq('difficulty', difficulty);
      }
      if (query.muscleCode != null) {
        filter = filter.eq('mfilter.muscle_groups.code', query.muscleCode!);
      }
      if (query.equipmentCode != null) {
        filter = filter.eq('efilter.equipment.code', query.equipmentCode!);
      }

      final response = await filter
          .order('release_number', ascending: false)
          .order('id', ascending: true)
          .range(query.offset, query.offset + query.limit - 1)
          .count(CountOption.exact);

      final releases = response.data
          .map(ExerciseReleaseSummary.fromJson)
          .toList(growable: false);
      return CatalogPage(
        releases: releases,
        total: response.count,
        hasMore: query.offset + releases.length < response.count,
      );
    });
  }

  @override
  Future<ExerciseReleaseSummary?> fetchExerciseRelease({
    required String locale,
    required String exerciseReleaseId,
  }) {
    return _guard(() async {
      final row = await _client
          .from('exercise_releases')
          .select(exerciseDetailSelect)
          .eq('id', exerciseReleaseId)
          .eq('exercise_translations.locale', locale)
          .eq('alternatives.alternative.releases.status', 'published')
          .eq('alternatives.alternative.releases.translations.locale', locale)
          .order('sort_order', ascending: true, referencedTable: 'alternatives')
          .maybeSingle();
      if (row == null) return null;
      return ExerciseReleaseSummary.fromJson(row);
    });
  }

  @override
  Future<List<ExerciseWorkoutView>> fetchWorkoutsWithExercise({
    required String locale,
    required String exerciseReleaseId,
  }) {
    return _guard(() async {
      // D-028 (`data-access.v1.md` 1.2.2): the two `!inner` embeds make the
      // item filter select the parent workout releases, not just narrow the
      // embedded rows (the 1.0.4 goal-filter rule). `days` is filtered to
      // published programme releases through its own `!inner` embed, which
      // narrows the days only. Executed by SF2b on the development project.
      final rows = await _client
          .from('workout_releases')
          .select(workoutsWithExerciseSelect)
          .eq('status', 'published')
          .eq('blocks.items.exercise_release_id', exerciseReleaseId)
          .eq('translations.locale', locale)
          .eq('days.program.status', 'published')
          .order('id', ascending: true)
          .range(0, AppConfig.maxCatalogPageSize - 1);
      return rows.map(ExerciseWorkoutView.fromJson).toList(growable: false);
    });
  }

  /// Wraps an already-normalized term in wildcards as one quoted `ilike`
  /// value.
  ///
  /// The `LIKE` metacharacters are removed upstream by
  /// [CatalogQuery.normalizedSearch], because they cannot be escaped through
  /// PostgREST: S12 sent both `\%` and `\_` to the development project and
  /// each still behaved as a wildcard. What is left for this method is the
  /// `or=(...)` grammar — a comma or a parenthesis in the term would close the
  /// group early and change the query's shape, and double-quoting the whole
  /// value prevents that. Visible for testing.
  static String searchPattern(String value) =>
      '"*${value.replaceAll('"', r'\"')}*"';

  @override
  Future<ProgramEnrollmentView?> fetchActiveEnrollment({
    required String locale,
  }) {
    return _guard(() async {
      // `release.days.order=week_number.asc,day_number.asc`: without it the
      // days arrive in heap order (`data-access.v1.md` 1.0.4, proven by S14).
      // `ascending: true` is spelled out because `postgrest` defaults `order`
      // to descending, which S15 found on the wire.
      final row = await _client
          .from('program_enrollments')
          .select(activeEnrollmentSelect)
          .eq('status', 'active')
          .eq('program_releases.program_translations.locale', locale)
          .eq('release.days.workout.translations.locale', locale)
          .order(
            'week_number',
            ascending: true,
            referencedTable: 'release.days',
          )
          .order('day_number', ascending: true, referencedTable: 'release.days')
          .maybeSingle();
      if (row == null) return null;
      return ProgramEnrollmentView.fromJson(row);
    });
  }

  @override
  Future<List<ProgramReleaseView>> fetchPublishedProgramReleases({
    required String locale,
  }) async {
    final listings = await fetchProgramListings(locale: locale);
    return <ProgramReleaseView>[
      for (final listing in listings) listing.release,
    ];
  }

  @override
  Future<List<ProgramListing>> fetchProgramListings({required String locale}) {
    return _guard(
      () => _readMembership((select, modern) async {
        // CL1b (CNT6-F2, PI1a-F01): `program_releases` stays the parent, so
        // the 1.0.4/1.2.2 `translations` and `days` embeds are unchanged
        // (S12 lesson 1: each reaches the release by one foreign key), and the
        // listing joins through `program:programs!inner(listing:
        // program_listings!inner(…))` — the 1.10.0 search shape. The `!inner`
        // embeds drop a programme with no listed row; `personal_level=is.null`
        // drops the twelve personal-plan templates. The list order is the
        // listing's `sort_order`, applied below on the client (an order by a
        // two-level embed is not a contracted spelling); `id` keeps the read
        // total. Days keep `week_number.asc,day_number.asc`.
        final rows = await _client
            .from('program_releases')
            .select(select)
            .eq('status', 'published')
            .isFilter('program.listing.personal_level', null)
            .eq('program_translations.locale', locale)
            .eq('days.workout.translations.locale', locale)
            .order('id', ascending: true)
            .order('week_number', ascending: true, referencedTable: 'days')
            .order('day_number', ascending: true, referencedTable: 'days')
            .range(0, AppConfig.maxCatalogPageSize - 1);
        return sortProgramListings(<ProgramListing>[
          for (final row in rows)
            if (ProgramListing.fromReleaseRow(row, requireMembership: modern)
                case final listing? when !listing.isPersonalPlan)
              listing,
        ]);
      }),
    );
  }

  /// Downgrade only for a confirmed missing additive field/relation. No
  /// capability or failed response is persisted; a later request probes again.
  Future<T> _readMembership<T>(Future<T> Function(String, bool) read) async {
    try {
      return await read(programListingMembershipSelect, true);
    } on PostgrestException catch (error) {
      final text = '${error.message} ${error.details} ${error.hint}';
      final missing = const [
        'PGRST200',
        'PGRST204',
        '42703',
      ].contains(error.code);
      if (!missing ||
          !(text.contains('tab_membership_version') ||
              text.contains('program_listing_tab_memberships'))) {
        rethrow;
      }
      return read(programListingSelect, false);
    }
  }

  /// The catalog order: `sort_order`, then the release id. Visible for
  /// testing.
  static List<ProgramListing> sortProgramListings(
    List<ProgramListing> listings,
  ) => listings
    ..sort((a, b) {
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      return byOrder != 0 ? byOrder : a.release.id.compareTo(b.release.id);
    });

  @override
  Future<ProgramListing?> fetchPersonalPlanListing({
    required String locale,
    required String level,
    required String focus,
  }) {
    return _guard(
      () => _readMembership((select, modern) async {
        // data-access 1.10.0 "Customised for you": one row by its pair. The
        // same release-parent shape as the catalog, so the card and the plan
        // page decode it with the same model.
        final rows = await _client
            .from('program_releases')
            .select(select)
            .eq('status', 'published')
            .eq('program.listing.personal_level', level)
            .eq('program.listing.personal_focus', focus)
            .eq('program_translations.locale', locale)
            .eq('days.workout.translations.locale', locale)
            .order('id', ascending: true)
            .order('week_number', ascending: true, referencedTable: 'days')
            .order('day_number', ascending: true, referencedTable: 'days')
            .limit(1);
        if (rows.isEmpty) return null;
        return ProgramListing.fromReleaseRow(
          rows.first,
          requireMembership: modern,
        );
      }),
    );
  }

  @override
  Future<List<ContentSection>> fetchContentSections({
    required SectionSurface surface,
    required String locale,
  }) {
    return _guard(() async {
      // data-access 1.8.0 "Sections": both translations are read (two rows
      // per section) so a missing locale falls back to the other; items in
      // `sort_order`. RLS returns listed sections only.
      final rows = await _client
          .from('content_sections')
          .select(contentSectionSelect)
          .eq('surface', surface.wireValue)
          .order('sort_order', ascending: true)
          .order('sort_order', ascending: true, referencedTable: 'items');
      return <ContentSection>[
        for (final row in rows) ContentSection.fromJson(row, locale),
      ];
    });
  }

  @override
  Future<WorkoutReleaseView?> fetchWorkoutRelease({
    required String locale,
    required String workoutReleaseId,
  }) {
    return _guard(() async {
      // `blocks.order=sort_order.asc&blocks.items.order=sort_order.asc`
      // (`data-access.v1.md` 1.0.4, "Workout detail"); the alias filter on the
      // nested exercise translations is the spelling S14 proved.
      final row = await _client
          .from('workout_releases')
          .select(workoutReleaseSelect)
          .eq('id', workoutReleaseId)
          .eq('workout_release_translations.locale', locale)
          .eq('blocks.items.exercise.translations.locale', locale)
          .eq(
            'blocks.items.exercise.alternatives.alternative.releases.status',
            'published',
          )
          .eq(
            'blocks.items.exercise.alternatives.alternative.releases.translations.locale',
            locale,
          )
          .order('sort_order', ascending: true, referencedTable: 'blocks')
          .order('sort_order', ascending: true, referencedTable: 'blocks.items')
          .order(
            'sort_order',
            ascending: true,
            referencedTable: 'blocks.items.exercise.alternatives',
          )
          .maybeSingle();
      if (row == null) return null;
      return WorkoutReleaseView.fromJson(row);
    });
  }

  @override
  Future<List<WorkoutSessionSummary>> fetchEnrollmentSessions({
    required String enrollmentId,
  }) {
    return _guard(() async {
      // Own rows only (RLS). Paged at the contract's client cap of 50 with the
      // total order `started_at.desc,id.asc`, and accumulated until a page
      // comes back short: a long program has more sessions than one page.
      final sessions = <WorkoutSessionSummary>[];
      var offset = 0;
      while (true) {
        final rows = await _client
            .from('workout_sessions')
            .select(
              'id,client_session_id,program_day_id,status,started_at,finished_at',
            )
            .eq('enrollment_id', enrollmentId)
            .order('started_at', ascending: false)
            .order('id', ascending: true)
            .range(offset, offset + AppConfig.maxCatalogPageSize - 1);
        sessions.addAll(rows.map(WorkoutSessionSummary.fromJson));
        if (rows.length < AppConfig.maxCatalogPageSize) return sessions;
        offset += rows.length;
      }
    });
  }

  @override
  Future<List<WorkoutSessionSummary>> fetchSessionHistory() {
    return _guard(() async {
      // Own rows only (RLS), across every enrollment the caller has ever had.
      // `program_days` is reachable from `workout_sessions` by exactly one
      // foreign key (`program_day_id`), so the embed needs no disambiguation
      // — verified against the development project, not assumed (S12-D01).
      // Same total order and paging rule as `fetchEnrollmentSessions`.
      final history = <WorkoutSessionSummary>[];
      var offset = 0;
      while (true) {
        final rows = await _client
            .from('workout_sessions')
            .select(
              'id,client_session_id,enrollment_id,program_day_id,status,'
              'started_at,finished_at,finished_local_date,'
              // data-access 1.5.0 (RFC-0007 §D.3): time and the calorie
              // estimate's input.
              'active_duration_seconds,'
              // data-access 1.6.0 (RFC-0008, CW1b-2): a custom row has no
              // release; it is labelled by its title and opens its
              // definition while it exists.
              'custom_workout_id,custom_title,'
              // data-access 1.9.0 (RFC-0010, PRG1): "x %" from the
              // exercises' log counts and Continue from the resume link.
              // The self-referencing key takes the column hint; the
              // constraint-name hint answers PGRST200 (BEP2-D11).
              'resumes_session_id,resume_from_sort_order,'
              'exercises:session_exercises(sort_order,logs:set_logs(count)),'
              'resumed_by:workout_sessions!resumes_session_id(id,status),'
              'day:program_days(id,week_number,day_number,workout_release_id),'
              // data-access 1.1.0: labels a free row (null enrolment and
              // day). Every locale is selected (at most two rows) so the
              // screen picks the active one; the contract's example filters
              // one locale, which this read does not need. 1.5.0 adds the
              // release's `workout_id`, which matches a listing.
              'workout_release:workout_releases(id,workout_id,'
              'translations:workout_release_translations(locale,title))',
            )
            .order('started_at', ascending: false)
            .order('id', ascending: true)
            .range(offset, offset + AppConfig.maxCatalogPageSize - 1);
        history.addAll(rows.map(WorkoutSessionSummary.fromJson));
        if (rows.length < AppConfig.maxCatalogPageSize) return history;
        offset += rows.length;
      }
    });
  }

  @override
  Future<List<FreeWorkoutListing>> fetchFreeWorkoutListings({
    required String locale,
  }) {
    return _guard(() async {
      // data-access 1.1.0, "Free workouts": one unpaged call in the total
      // order of the unique key; RLS returns listed rows only.
      final rows = await _client
          .from('free_workout_listings')
          .select(
            // data-access 1.5.0: `area` and the release's item count;
            // 1.8.0 (PI2): the listing's topics.
            'workout_id,focus,difficulty,sort_order,area,'
            'topics:free_workout_listing_topics(topic),'
            'entitlement:entitlement_definitions(key),'
            'workout:workouts(slug,releases:workout_releases('
            'id,estimated_duration_seconds,'
            'translations:workout_release_translations(locale,title),'
            'blocks:workout_blocks(block_kind,items:workout_items(count))))',
          )
          .eq('workout.releases.status', 'published')
          .eq('workout.releases.translations.locale', locale)
          .order('focus', ascending: true)
          .order('difficulty', ascending: true)
          .order('sort_order', ascending: true);
      return rows
          .map(FreeWorkoutListing.fromJson)
          .whereType<FreeWorkoutListing>()
          .toList(growable: false);
    });
  }

  @override
  Future<List<ProgramListingRow>> fetchProgramListingRows() {
    return _guard(() async {
      // data-access 1.10.0 (PI1a): RLS returns listed rows only, the twelve
      // personal-plan templates with their markers among them; about 40
      // rows, one call in the unique `sort_order`. The nested filter keeps
      // only each programme's published release.
      final rows = await _client
          .from('program_listings')
          .select(
            'program_id,family_key,level,personal_level,personal_focus,'
            'program:programs(releases:program_releases(id,status))',
          )
          .eq('program.releases.status', 'published')
          .order('sort_order', ascending: true)
          .range(0, 199);
      return rows.map(ProgramListingRow.fromJson).toList(growable: false);
    });
  }

  // --- Custom workouts (data-access 1.6.0, RFC-0008) ------------------------

  @override
  Future<List<CustomLibraryEntry>> fetchCustomLibrary({
    required String locale,
  }) {
    return _guard(() async {
      // data-access 1.6.0, "The library": RLS returns listed rows only;
      // about 30 rows, not paged.
      final rows = await _client
          .from('custom_library_entries')
          .select(customLibrarySelect)
          .eq('exercise.releases.status', 'published')
          .eq('exercise.releases.translations.locale', locale)
          .order('recommended_rank', ascending: true, nullsFirst: false)
          .order('exercise_id', ascending: true);
      return rows
          .map(CustomLibraryEntry.fromJson)
          .whereType<CustomLibraryEntry>()
          .toList(growable: false);
    });
  }

  @override
  Future<List<ExerciseMediaSlot>> fetchExerciseMediaSlots({
    required String exerciseId,
  }) {
    return _guard(() async {
      // data-access 1.8.0, "Media keys and slots": the approved files bound
      // to the stable exercise (RLS: while it has a published release).
      // Empty on development until ART2/SF4i bind one.
      final rows = await _client
          .from('exercise_media_slots')
          .select(exerciseMediaSlotsSelect)
          .eq('exercise_id', exerciseId)
          .order('model_variant', ascending: true)
          .order('media_role', ascending: true);
      return rows.map(ExerciseMediaSlot.fromJson).toList(growable: false);
    });
  }

  /// Visible for the shape tests in `test/core/backend`.
  static const String exerciseMediaSlotsSelect =
      'model_variant,media_role,'
      'asset:media_assets(storage_provider,object_path,placeholder_key,'
      'media_kind,mime_type)';

  @override
  Future<List<CustomWorkout>> fetchCustomWorkouts() {
    return _guard(() async {
      // data-access 1.6.0, "Definitions": owner-only by RLS; at most 50.
      final rows = await _client
          .from('custom_workouts')
          .select(customWorkoutsSelect)
          .order('updated_at', ascending: false)
          .order('id', ascending: true)
          .order('sort_order', referencedTable: 'items', ascending: true);
      return rows.map(CustomWorkout.fromJson).toList(growable: false);
    });
  }

  @override
  Future<CustomWorkout> saveCustomWorkout({
    required String customWorkoutId,
    required int? baseRevision,
    required String name,
    required int restSeconds,
    required List<CustomWorkoutItem> items,
  }) {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'save_custom_workout',
        params: <String, dynamic>{
          'p_custom_workout_id': customWorkoutId,
          'p_base_revision': baseRevision,
          'p_name': name,
          'p_rest_seconds': restSeconds,
          'p_items': <Map<String, dynamic>>[
            for (final item in items) item.toSaveJson(),
          ],
        },
      );
      return CustomWorkout.fromJson(result);
    });
  }

  @override
  Future<void> deleteCustomWorkout(String customWorkoutId) {
    return _guard(() async {
      // `Prefer: return=minimal` is the client's default for a delete; RLS
      // makes another user's id, or a second call, delete zero rows.
      await _client.from('custom_workouts').delete().eq('id', customWorkoutId);
    });
  }

  @override
  Future<StartWorkoutResult> startCustomWorkout({
    required String clientSessionId,
    required String customWorkoutId,
    required String title,
    required int restSeconds,
    required List<CustomWorkoutStartItem> items,
    required DateTime startedAt,
  }) {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'start_custom_workout',
        params: <String, dynamic>{
          'p_client_session_id': clientSessionId,
          'p_custom_workout_id': customWorkoutId,
          'p_title': title,
          'p_rest_seconds': restSeconds,
          'p_items': <Map<String, dynamic>>[
            for (final item in items) item.toJson(),
          ],
          'p_started_at': startedAt.toUtc().toIso8601String(),
        },
      );
      return StartWorkoutResult.fromJson(result);
    });
  }

  // --- Progress metrics (metrics contract v1) -------------------------------

  @override
  Future<MetricsTotals> fetchMetricsTotals() {
    return _guard(() async {
      // Always exactly one row (`metrics.v1.md`, `metrics_totals`).
      final row = await _client.from('metrics_totals').select().single();
      return MetricsTotals.fromJson(row);
    });
  }

  @override
  Future<MetricsWeeklyGoal?> fetchMetricsWeeklyGoal() {
    return _guard(() async {
      // No row at all when the caller has no `profiles` row yet.
      final row = await _client
          .from('metrics_weekly_goal')
          .select()
          .maybeSingle();
      if (row == null) return null;
      return MetricsWeeklyGoal.fromJson(row);
    });
  }

  @override
  Future<List<MetricsProgramProgress>> fetchMetricsProgramProgress() {
    return _guard(() async {
      // One row per enrollment ever held; newest first, the same ordering
      // convention `data-access.v1.md`'s own history reads use. `started_on`
      // alone is **not** a total order — a caller who enrolls twice on one
      // day (leaving one program and joining another is a single tap) gets
      // two rows with the same key, and PostgREST is then free to return
      // them in either order between calls. `enrollment_id` breaks the tie,
      // the same fix S12-D03 made for the catalog's `release_number`.
      final rows = await _client
          .from('metrics_program_progress')
          .select()
          .order('started_on', ascending: false)
          .order('enrollment_id', ascending: true);
      return rows.map(MetricsProgramProgress.fromJson).toList(growable: false);
    });
  }

  @override
  Future<CurrentStreak> fetchCurrentStreak() {
    return _guard(() async {
      // `metrics_current_streak()` is declared `returns table(...)`, so
      // PostgREST answers a one-element JSON array rather than a bare
      // object; the contract guarantees exactly one row.
      final dynamic result = await _client.rpc(
        'metrics_current_streak',
        params: const <String, dynamic>{},
      );
      final Map<String, dynamic> row = result is List
          ? Map<String, dynamic>.from(result.first as Map)
          : Map<String, dynamic>.from(result as Map);
      return CurrentStreak.fromJson(row);
    });
  }

  @override
  Future<BestStreak> fetchBestStreak() {
    return _guard(() async {
      // `returns table(...)` like the current streak: a one-element array.
      final dynamic result = await _client.rpc(
        'metrics_best_streak',
        params: const <String, dynamic>{},
      );
      final Map<String, dynamic> row = result is List
          ? Map<String, dynamic>.from(result.first as Map)
          : Map<String, dynamic>.from(result as Map);
      return BestStreak.fromJson(row);
    });
  }

  // --- Body measurements (data-access 1.5.0) --------------------------------

  static const String _bodyMeasurementColumns =
      'id,local_date,measured_at,weight_kg,height_m';

  @override
  Future<List<BodyMeasurementRow>> fetchWeightMeasurements() {
    return _guard(() async {
      // Own rows only (RLS); one row per day bounds it at about 365 a year,
      // so the series is one unpaged read like the contract's example.
      final rows = await _client
          .from('body_measurements')
          .select(_bodyMeasurementColumns)
          .not('weight_kg', 'is', null)
          .order('local_date', ascending: true)
          .order('id', ascending: true);
      return rows.map(BodyMeasurementRow.fromJson).toList(growable: false);
    });
  }

  @override
  Future<BodyMeasurementRow?> fetchLatestHeightMeasurement() {
    return _guard(() async {
      final row = await _client
          .from('body_measurements')
          .select(_bodyMeasurementColumns)
          .not('height_m', 'is', null)
          .order('local_date', ascending: false)
          .order('id', ascending: true)
          .limit(1)
          .maybeSingle();
      return row == null ? null : BodyMeasurementRow.fromJson(row);
    });
  }

  @override
  Future<BodyMeasurementRow> upsertBodyMeasurement({
    required String clientMeasurementId,
    required DateTime measuredAt,
    double? weightKg,
    double? heightM,
  }) {
    assert(
      (weightKg == null) != (heightM == null),
      'exactly one of weightKg and heightM',
    );
    return _guard(() async {
      final userId = _client.auth.currentUser!.id;
      // A one-element list makes postgrest-dart send `columns=` with exactly
      // these keys, so the conflict update touches only the sent value and a
      // weight and a height of one day merge (RFC-0007 §C.1). `local_date`
      // is never sent: the server derives it (a client value is `42501`).
      // PostgREST answers 201 when it inserted and 200 when it merged; both
      // are 2xx, so neither throws.
      final rows = await _client
          .from('body_measurements')
          .upsert(<Map<String, dynamic>>[
            <String, dynamic>{
              'user_id': userId,
              'client_measurement_id': clientMeasurementId,
              'measured_at': measuredAt.toUtc().toIso8601String(),
              'weight_kg': ?weightKg,
              'height_m': ?heightM,
            },
          ], onConflict: 'user_id,local_date')
          .select(_bodyMeasurementColumns);
      return BodyMeasurementRow.fromJson(rows.first);
    });
  }

  @override
  Future<EnrollInProgramResult> enrollInProgram({
    required String clientEnrollmentId,
    required String programReleaseId,
  }) {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'enroll_in_program',
        params: <String, dynamic>{
          'p_client_enrollment_id': clientEnrollmentId,
          'p_program_release_id': programReleaseId,
        },
      );
      return EnrollInProgramResult.fromJson(result);
    });
  }

  @override
  Future<LeaveProgramResult> leaveProgram({required String enrollmentId}) {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'leave_program',
        params: <String, dynamic>{'p_enrollment_id': enrollmentId},
      );
      return LeaveProgramResult.fromJson(result);
    });
  }

  @override
  Future<ProgramRestartResult> restartProgram({
    required String enrollmentId,
    required String clientEnrollmentId,
  }) {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'restart_program',
        params: <String, dynamic>{
          'p_enrollment_id': enrollmentId,
          'p_client_enrollment_id': clientEnrollmentId,
        },
      );
      return ProgramRestartResult.fromJson(result);
    });
  }

  @override
  Future<StartWorkoutResult> startWorkout({
    required String clientSessionId,
    required String enrollmentId,
    required String programDayId,
    required DateTime startedAt,
    List<WorkoutSubstitution> substitutions = const <WorkoutSubstitution>[],
  }) {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'start_workout',
        params: <String, dynamic>{
          'p_client_session_id': clientSessionId,
          'p_enrollment_id': enrollmentId,
          'p_program_day_id': programDayId,
          'p_started_at': startedAt.toUtc().toIso8601String(),
          'p_substitutions': substitutions
              .map((substitution) => substitution.toJson())
              .toList(),
        },
      );
      return StartWorkoutResult.fromJson(result);
    });
  }

  @override
  Future<StartWorkoutResult> startFreeWorkout({
    required String clientSessionId,
    required String workoutReleaseId,
    required DateTime startedAt,
    List<WorkoutSubstitution> substitutions = const <WorkoutSubstitution>[],
  }) {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'start_free_workout',
        params: <String, dynamic>{
          'p_client_session_id': clientSessionId,
          'p_workout_release_id': workoutReleaseId,
          'p_started_at': startedAt.toUtc().toIso8601String(),
          'p_substitutions': substitutions
              .map((substitution) => substitution.toJson())
              .toList(),
        },
      );
      return StartWorkoutResult.fromJson(result);
    });
  }

  @override
  Future<WorkoutSessionSummary?> fetchSessionByClientId(
    String clientSessionId,
  ) {
    return _guard(() async {
      // `(user_id, client_session_id)` is unique and RLS scopes to the
      // caller, so the answer is zero or one row (data-access 1.1.0).
      final rows = await _client
          .from('workout_sessions')
          .select(
            'id,client_session_id,enrollment_id,program_day_id,'
            'workout_release_id,status,started_at,finished_at,'
            'finished_local_date,custom_workout_id,custom_title',
          )
          .eq('client_session_id', clientSessionId);
      return rows.isEmpty ? null : WorkoutSessionSummary.fromJson(rows.first);
    });
  }

  @override
  Future<RecordSetLogsResult> recordSetLogs({
    required String clientSessionId,
    required List<SetLogInput> sets,
  }) {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'record_set_logs',
        params: <String, dynamic>{
          'p_client_session_id': clientSessionId,
          'p_sets': sets.map((set) => set.toJson()).toList(),
        },
      );
      return RecordSetLogsResult.fromJson(result);
    });
  }

  @override
  Future<CompleteWorkoutResult> completeWorkout({
    required String clientSessionId,
    required DateTime finishedAt,
    required int activeDurationSeconds,
  }) {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'complete_workout',
        params: <String, dynamic>{
          'p_client_session_id': clientSessionId,
          'p_finished_at': finishedAt.toUtc().toIso8601String(),
          'p_active_duration_seconds': activeDurationSeconds,
        },
      );
      return CompleteWorkoutResult.fromJson(result);
    });
  }

  @override
  Future<AbandonWorkoutResult> abandonWorkout({
    required String clientSessionId,
    required DateTime finishedAt,
    int? activeDurationSeconds,
  }) {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'abandon_workout',
        params: <String, dynamic>{
          'p_client_session_id': clientSessionId,
          'p_finished_at': finishedAt.toUtc().toIso8601String(),
          // rpc-workout-runtime 1.6.0: the three-argument form; null is the
          // deprecated fallback and is not sent.
          'p_active_duration_seconds': ?activeDurationSeconds,
        },
      );
      return AbandonWorkoutResult.fromJson(result);
    });
  }

  @override
  Future<StartWorkoutResult> resumeWorkout({
    required String clientSessionId,
    required String sourceClientSessionId,
    required DateTime startedAt,
  }) {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'resume_workout',
        params: <String, dynamic>{
          'p_client_session_id': clientSessionId,
          'p_source_client_session_id': sourceClientSessionId,
          'p_started_at': startedAt.toUtc().toIso8601String(),
        },
      );
      return StartWorkoutResult.fromJson(result);
    });
  }

  // --- Session feedback (data-access 1.2.0, RFC-0004) ----------------------

  @override
  Future<void> upsertSessionFeedback({
    required String sessionId,
    String? feel,
    String? quitReason,
  }) {
    return _guard(() async {
      // `user_id` is server-stamped and must not be named (a payload naming
      // it answers `403 42501`); without `.select()` PostgREST answers
      // `return=minimal`, `201` the first time and `200` after.
      await _client.from('session_feedback').upsert(<String, dynamic>{
        'session_id': sessionId,
        'feel': ?feel,
        'quit_reason': ?quitReason,
      }, onConflict: 'session_id');
    });
  }

  @override
  Future<List<SessionFeedbackRow>> fetchSessionFeedback() {
    return _guard(() async {
      final rows = await _client
          .from('session_feedback')
          .select('session_id,feel,quit_reason,created_at')
          .order('created_at', ascending: false)
          .order('session_id', ascending: true);
      return rows.map(SessionFeedbackRow.fromJson).toList(growable: false);
    });
  }

  // --- Difficulty level (RFC-0004 §C.3, §D.3) ------------------------------

  @override
  Future<EnrollmentAdjustment?> fetchCurrentAdjustment({
    required String enrollmentId,
  }) {
    return _guard(() async {
      // data-access 1.2.0, "Current level and history": the unique
      // `sequence_number` is the total order; an empty array is level 0.
      final rows = await _client
          .from('program_enrollment_adjustments')
          .select(
            'id,sequence_number,level,previous_level,source,rule_version,'
            'created_at',
          )
          .eq('enrollment_id', enrollmentId)
          .order('sequence_number', ascending: false)
          .limit(1);
      return rows.isEmpty ? null : EnrollmentAdjustment.fromJson(rows.first);
    });
  }

  @override
  Future<EnrollmentAdjustment> adjustProgramDifficulty({
    required String clientAdjustmentId,
    required String enrollmentId,
    required int level,
    required AdjustmentSource source,
  }) {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'adjust_program_difficulty',
        params: <String, dynamic>{
          'p_client_adjustment_id': clientAdjustmentId,
          'p_enrollment_id': enrollmentId,
          // A JSON integer, as the contract asks.
          'p_level': level,
          'p_source': source.wireName,
        },
      );
      return EnrollmentAdjustment.fromJson(result);
    });
  }

  @override
  Future<Map<String, int>> fetchSessionAdjustmentLevels() {
    return _guard(() async {
      // Every row of a session started at a non-zero level carries the same
      // `adjustment.level` (rpc-workout-runtime 1.2.0), so the first row of
      // each session is enough. Same total order and paging as the history.
      final levels = <String, int>{};
      var offset = 0;
      while (true) {
        final rows = await _client
            .from('workout_sessions')
            .select(
              'id,exercises:session_exercises('
              'adjustment:prescription->adjustment)',
            )
            .order('started_at', ascending: false)
            .order('id', ascending: true)
            .order('sort_order', ascending: true, referencedTable: 'exercises')
            .limit(1, referencedTable: 'exercises')
            .range(offset, offset + AppConfig.maxCatalogPageSize - 1);
        for (final row in rows) {
          final exercises = row['exercises'] as List<dynamic>? ?? const [];
          if (exercises.isEmpty) continue;
          final adjustment = SnapshotAdjustment.maybeFromJson(
            (exercises.first as Map<String, dynamic>)['adjustment'],
          );
          if (adjustment != null && adjustment.level != 0) {
            levels[row['id'] as String] = adjustment.level;
          }
        }
        if (rows.length < AppConfig.maxCatalogPageSize) return levels;
        offset += rows.length;
      }
    });
  }

  // --- Onboarding write sequence (data access contract v1, "Onboarding
  // completion sequence") --------------------------------------------------

  @override
  Future<void> upsertProfilePreferences({
    required String locale,
    required String timezone,
    required UnitSystem unitSystem,
    required FitnessLevel fitnessLevel,
    required int trainingDaysPerWeek,
    required int preferredSessionDurationSeconds,
    String? displayName,
    int? weekStartsOn,
  }) {
    return _guard(() async {
      final userId = _client.auth.currentUser!.id;
      await _client.from('profiles').upsert(<String, dynamic>{
        'user_id': userId,
        'locale': locale,
        'timezone': timezone,
        'unit_system': unitSystem.name,
        'fitness_level': fitnessLevel.name,
        'training_days_per_week': trainingDaysPerWeek,
        'preferred_session_duration_seconds': preferredSessionDurationSeconds,
        'display_name': ?displayName,
        'week_starts_on': ?weekStartsOn,
      }, onConflict: 'user_id');
    });
  }

  @override
  Future<void> updateWeekStartsOn(int weekStartsOn) {
    return _guard(() async {
      final userId = _client.auth.currentUser!.id;
      await _client
          .from('profiles')
          .update(<String, dynamic>{'week_starts_on': weekStartsOn})
          .eq('user_id', userId);
    });
  }

  @override
  Future<void> replaceUserGoals(List<String> goalIds) {
    return _guard(() async {
      final userId = _client.auth.currentUser!.id;
      await _client.from('user_goals').delete().eq('user_id', userId);
      if (goalIds.isEmpty) return;
      await _client
          .from('user_goals')
          .insert(
            goalIds
                .map(
                  (goalId) => <String, dynamic>{
                    'user_id': userId,
                    'goal_id': goalId,
                  },
                )
                .toList(),
          );
    });
  }

  @override
  Future<void> replaceUserEquipment(List<String> equipmentIds) {
    return _guard(() async {
      final userId = _client.auth.currentUser!.id;
      await _client.from('user_equipment').delete().eq('user_id', userId);
      if (equipmentIds.isEmpty) return;
      await _client
          .from('user_equipment')
          .insert(
            equipmentIds
                .map(
                  (equipmentId) => <String, dynamic>{
                    'user_id': userId,
                    'equipment_id': equipmentId,
                  },
                )
                .toList(),
          );
    });
  }

  @override
  Future<void> insertConsents(List<String> legalDocumentVersionIds) {
    return _guard(() async {
      final userId = _client.auth.currentUser!.id;
      // `on_conflict` must name the natural key: PostgREST otherwise resolves
      // duplicates on the surrogate primary key `id`, so a retried insert
      // still fails with `23505` (data access v1 1.0.1, proven by S08).
      await _client
          .from('user_consents')
          .upsert(
            legalDocumentVersionIds
                .map(
                  (versionId) => <String, dynamic>{
                    'user_id': userId,
                    'legal_document_version_id': versionId,
                  },
                )
                .toList(),
            onConflict: 'user_id,legal_document_version_id',
            ignoreDuplicates: true,
          )
          .select();
    });
  }

  @override
  Future<Profile> completeOnboarding() {
    return _guard(() async {
      final userId = _client.auth.currentUser!.id;
      final row = await _client
          .from('profiles')
          .update(<String, dynamic>{
            // Any non-null value: the server trigger overwrites it with
            // `now()` on the first transition (data access contract v1).
            'onboarding_completed_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('user_id', userId)
          .select()
          .single();
      return Profile.fromJson(row);
    });
  }

  /// The fixed confirmation token of `delete_my_account`
  /// (`rpc-account.v1.md`); never localized.
  static const String accountDeletionToken = 'DELETE_MY_ACCOUNT';

  @override
  Future<void> deleteMyAccount() async {
    try {
      await _guard(
        () => _client.rpc<dynamic>(
          'delete_my_account',
          params: <String, dynamic>{'p_confirm': accountDeletionToken},
        ),
      );
    } on AzmFailure catch (failure) {
      // A retry after a delete whose answer was lost: the access token
      // outlived its user (rpc-account.v1 "Retry and idempotency").
      if (failure.code != AzmErrorCode.authRequired) rethrow;
    }
    // The refresh token died with the user, so only the local session is
    // removed; a global sign-out would call GoTrue for a user that is gone.
    try {
      await _client.auth.signOut(scope: SignOutScope.local);
    } on Object {
      // The session is already unusable; the local wipe follows regardless.
    }
  }

  /// The fixed confirmation tokens of `change_consent` (a withdrawal) and
  /// `delete_training_history` (`rpc-account.v1.md` 1.1.0); never localized.
  static const String healthNoticeWithdrawalToken = 'WITHDRAW_HEALTH_NOTICE';
  static const String trainingHistoryDeletionToken = 'DELETE_TRAINING_HISTORY';

  /// `reset_progress`'s fixed confirmation token (`rpc-account.v1.md`
  /// 1.2.0); never localized.
  static const String progressResetToken = 'RESET_PROGRESS';

  @override
  Future<List<ConsentGrant>> fetchConsentStatus() {
    return _guard(() async {
      // `data-access.v1.md` 1.3.0, "Consent status", verbatim; RLS returns
      // own rows only.
      final rows = await _client
          .from('user_consents')
          .select(
            'id,accepted_at,'
            'version:legal_document_versions(document_kind,locale,'
            'version_label,is_current),'
            'changes:user_consent_changes(change,sequence_number,changed_at)',
          )
          .order(
            'sequence_number',
            ascending: false,
            referencedTable: 'changes',
          )
          .order('accepted_at', ascending: true);
      return rows.map(ConsentGrant.fromJson).toList();
    });
  }

  @override
  Future<ConsentChangeResult> changeHealthNoticeConsent({
    required String clientChangeId,
    required ConsentChangeKind change,
  }) {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'change_consent',
        params: <String, dynamic>{
          'p_client_change_id': clientChangeId,
          'p_document_kind': LegalDocumentKind.healthNotice.wireName,
          'p_change': change.wireName,
          if (change == ConsentChangeKind.withdrawn)
            'p_confirm': healthNoticeWithdrawalToken,
        },
      );
      return ConsentChangeResult.fromJson(result);
    });
  }

  @override
  Future<DeletedTrainingRecords> deleteTrainingHistory() {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'delete_training_history',
        params: <String, dynamic>{'p_confirm': trainingHistoryDeletionToken},
      );
      return DeletedTrainingRecords.fromJson(
        result['deleted'] as Map<String, dynamic>,
      );
    });
  }

  @override
  Future<ProgressResetResult> resetProgress({required String clientRequestId}) {
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'reset_progress',
        params: <String, dynamic>{
          'p_client_request_id': clientRequestId,
          'p_confirm': progressResetToken,
        },
      );
      return ProgressResetResult.fromJson(result);
    });
  }

  @override
  Future<DataExportPage> exportMyDataPage({
    required String clientRequestId,
    required List<String> sections,
    String? afterSessionId,
  }) {
    // data-export 1.1.0: a page is at most 100 sessions, well inside the 8 s
    // statement timeout; a `500` `57014` is still possible and the mapper
    // makes it a retryable `server` failure.
    return _guard(() async {
      final result = await _client.rpc<Map<String, dynamic>>(
        'export_my_data',
        params: <String, dynamic>{
          'p_client_request_id': clientRequestId,
          'p_sections': sections,
          'p_after_session_id': ?afterSessionId,
        },
      );
      return DataExportPage.fromJson(Map<String, Object?>.from(result));
    });
  }

  @override
  Future<List<PremiumGrant>> fetchOwnPremiumGrants() {
    return _guard(() async {
      // `data-access.v1.md` 1.0.6, "Own premium state", verbatim; RLS
      // (`user_entitlement_grants_select_own`) returns own rows only.
      final rows = await _client
          .from('user_entitlement_grants')
          .select(
            'source_type,source_reference,valid_from,valid_until,revoked_at,'
            'entitlement_definitions!inner(key)',
          )
          .eq('entitlement_definitions.key', 'premium')
          .isFilter('revoked_at', null)
          .order('valid_until', ascending: false, nullsFirst: true);
      return rows.map(PremiumGrant.fromJson).toList(growable: false);
    });
  }

  @override
  Future<DateTime?> fetchFreeAccessUntil() {
    return _guard(() async {
      // `metrics.v1.md`, "free_access_state": a singleton row readable to
      // every authenticated caller (guests included), `T-122`.
      final row = await _client
          .from('free_access_state')
          .select('free_access_until')
          .maybeSingle();
      final until = row?['free_access_until'] as String?;
      return until == null ? null : DateTime.parse(until).toUtc();
    });
  }

  @override
  Future<Set<String>> fetchGatedProgramReleaseIds() {
    return _guard(() async {
      // `program_release_entitlements` is readable to every session
      // (`program_release_entitlements_select_authenticated`, `T-021`) and
      // holds at most one requirement per release (ADR-0009 §1). The launch
      // content has a handful of rows, so one unpaged read is enough. Not yet
      // written into data-access (SP1 handoff, backend follow-up).
      final rows = await _client
          .from('program_release_entitlements')
          .select('program_release_id')
          .range(0, AppConfig.maxCatalogPageSize - 1);
      return <String>{
        for (final row in rows) row['program_release_id'] as String,
      };
    });
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on AzmFailure {
      rethrow;
    } catch (error, stackTrace) {
      throw mapper.map(error, stackTrace);
    }
  }

  Future<T> _guardAuth<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on AuthFailure {
      rethrow;
    } on AuthException catch (error) {
      throw _mapAuthException(error);
    } catch (error) {
      throw const AuthFailure(AuthFailureReason.unknown);
    }
  }

  static AuthEvent _toAuthEvent(AuthState state) {
    final kind = switch (state.event) {
      AuthChangeEvent.initialSession => AuthEventKind.initialSession,
      AuthChangeEvent.signedIn => AuthEventKind.signedIn,
      AuthChangeEvent.signedOut => AuthEventKind.signedOut,
      AuthChangeEvent.passwordRecovery => AuthEventKind.passwordRecovery,
      AuthChangeEvent.tokenRefreshed => AuthEventKind.tokenRefreshed,
      AuthChangeEvent.userUpdated => AuthEventKind.userUpdated,
      _ => AuthEventKind.other,
    };
    return AuthEvent(kind, hasSession: state.session != null);
  }

  static AuthFailure _mapAuthException(AuthException error) {
    switch (error.code) {
      case 'invalid_credentials':
        return const AuthFailure(AuthFailureReason.invalidCredentials);
      case 'user_already_exists':
      case 'email_exists':
        return const AuthFailure(AuthFailureReason.emailAlreadyRegistered);
      // auth-guest.v1: linking a Google identity owned by another account,
      // and Google switched off on the server (measured `400`).
      case 'identity_already_exists':
        return const AuthFailure(AuthFailureReason.identityAlreadyExists);
      case 'provider_disabled':
        return const AuthFailure(AuthFailureReason.providerDisabled);
      // Guest sign-in switched off on the server (the ADR-0008 rollback):
      // nothing the user can fix, so it reads as a server problem.
      case 'anonymous_provider_disabled':
        return const AuthFailure(AuthFailureReason.server);
      case 'email_not_confirmed':
        return const AuthFailure(AuthFailureReason.emailNotConfirmed);
      case 'weak_password':
        return const AuthFailure(AuthFailureReason.weakPassword);
      case 'validation_failed':
      case 'email_address_invalid':
        return const AuthFailure(AuthFailureReason.invalidEmail);
      case 'otp_expired':
      // `getSessionFromUrl` reports the deep link's `error` as `code` and its
      // `error_code` as `statusCode`, so an expired link surfaces here as
      // `access_denied`.
      case 'access_denied':
        return const AuthFailure(AuthFailureReason.linkExpired);
      case 'otp_disabled':
        return const AuthFailure(AuthFailureReason.linkInvalid);
      case 'over_request_rate_limit':
      case 'over_email_send_rate_limit':
        return const AuthFailure(AuthFailureReason.tooManyRequests);
    }

    final status = int.tryParse(error.statusCode ?? '');
    if (status == null) {
      return const AuthFailure(AuthFailureReason.network);
    }
    if (status >= 500) return const AuthFailure(AuthFailureReason.server);
    if (status == 429) {
      return const AuthFailure(AuthFailureReason.tooManyRequests);
    }
    return const AuthFailure(AuthFailureReason.unknown);
  }

  /// Signed URL for a `supabase_storage` asset. Never persisted
  /// (data access contract v1).
  Future<String> signedMediaUrl(String objectPath) {
    return _guard(
      () => _client.storage
          .from('exercise-media')
          .createSignedUrl(objectPath, AppConfig.signedUrlTtl.inSeconds),
    );
  }

  @override
  Future<String?> resolveMediaUrl(MediaAsset asset) {
    // A bundled placeholder is local and an unknown provider has no rule in
    // this build; neither is ever signed. Only `supabase_storage` is.
    if (asset.storageProvider != MediaStorageProvider.supabaseStorage) {
      return Future<String?>.value();
    }
    final objectPath = asset.objectPath;
    if (objectPath == null || objectPath.isEmpty) {
      return Future<String?>.error(
        AzmFailure.code(
          AzmErrorCode.invalidArgument,
          details: <String, Object?>{'field': 'object_path'},
        ),
      );
    }
    return signedMediaUrl(objectPath).then<String?>((url) => url);
  }

  /// `exercises` is reachable from `exercise_releases` twice — directly and
  /// through `exercise_alternatives` — so the embed must name the foreign key
  /// or PostgREST answers `300 PGRST201` and refuses to guess. The 1.0.2
  /// contract example omitted this and was therefore never executable; S12
  /// proved it against the development project and 1.0.3 corrects it.
  static const String _exerciseFk =
      'exercises!exercise_releases_exercise_id_fkey';

  /// `exercise_equipment`, factored out so the player's item embed can reuse
  /// it without the rest of [_sharedEmbeds] (SF3-A3: it already selects
  /// `exercise`/`translations`/`media` of its own).
  static const String _equipmentEmbed =
      'equipment:exercise_equipment(requirement,equipment:equipment(code))';

  /// The embeds shared by the list and the detail read. The display embeds are
  /// deliberately **not** `!inner`: a filtered card still shows every muscle
  /// and every piece of equipment of that exercise, not only the matched row.
  static const String _sharedEmbeds =
      '''
exercise:$_exerciseFk(slug),
muscles:exercise_muscles(role,muscle_group:muscle_groups(code)),
$_equipmentEmbed,
media:exercise_media(media_role,asset:media_assets(storage_provider,object_path,placeholder_key,media_kind,mime_type))''';

  /// Visible for the shape tests in `test/core/backend`.
  /// The custom library read of data-access 1.6.0 ("The library"), with two
  /// additive reads of existing columns (CW1b-C01): the release's
  /// `exercise_id` and `release_number` and the translation's
  /// `instruction_steps`/`coaching_cues`, as the catalog detail and the
  /// workout item embed already read them, so an entry decodes as the full
  /// catalog row the exercise sheet and the player show.
  ///
  /// CL1a reads data-access 1.8.0's stored `library_area` and both defaults,
  /// the exercise's `media_key`, the release's `per_side` (1.7.0) and the
  /// translation's normalised `search_text`, which the add sheet's search
  /// matches on the device. HLD1 adds the release's stored `hold`
  /// (data-access 1.11.0, D-058), as on every `exercise_releases` read.
  static const String customLibrarySelect =
      'exercise_id,library_kind,library_area,default_target_kind,'
      'default_target,default_reps,default_duration_seconds,'
      'recommended_rank,'
      'exercise:exercises(slug,media_key,'
      'releases:exercise_releases!exercise_releases_exercise_id_fkey('
      'id,exercise_id,release_number,difficulty,per_side,hold,'
      'translations:exercise_translations(name,summary,instruction_steps,'
      'coaching_cues,search_text),'
      'muscles:exercise_muscles(role,muscle_group:muscle_groups(code,'
      'sort_order)),'
      '$_equipmentEmbed,'
      'media:exercise_media(media_role,asset:media_assets(storage_provider,'
      'object_path,placeholder_key,media_kind,mime_type))))';

  /// Visible for the shape tests in `test/core/backend`.
  /// The owner's definitions with their items (data-access 1.6.0,
  /// "Definitions").
  static const String customWorkoutsSelect =
      'id,name,rest_seconds,revision,updated_at,'
      'items:custom_workout_items(sort_order,exercise_id,target_kind,'
      'target_value)';

  /// The list select. The translations embed becomes `!inner` only while a
  /// search term is present, and each active filter adds one aliased `!inner`
  /// embed whose only job is to select parent rows; the client ignores the
  /// `mfilter`/`efilter` keys after decoding
  /// (`data-access.v1.md` 1.0.3, "Catalog list query semantics").
  /// HLD1: `hold` (data-access 1.11.0, D-058). Visible for the shape tests.
  static String catalogSelect(CatalogQuery query) {
    final buffer =
        StringBuffer('id,exercise_id,release_number,difficulty,per_side,hold,')
          ..write(
            query.hasSearch
                ? 'translations:exercise_translations!inner(name,summary),'
                : 'translations:exercise_translations(name,summary),',
          )
          ..write(_sharedEmbeds);
    if (query.muscleCode != null) {
      buffer.write(
        ',mfilter:exercise_muscles!inner(muscle_groups!inner(code))',
      );
    }
    if (query.equipmentCode != null) {
      buffer.write(',efilter:exercise_equipment!inner(equipment!inner(code))');
    }
    return buffer.toString();
  }

  /// The alternatives of a release, each **named** (SF2c, DEF-07;
  /// `data-access.v1.md` 1.2.3): the alternative exercise through its own
  /// foreign key, and that exercise's release through
  /// `exercise_releases_exercise_id_fkey` (`exercise_alternatives` also makes
  /// `exercises` and `exercise_releases` a many-to-many, so the hint is
  /// required). The release carries the catalog row plus the player's
  /// instructions, so it decodes as `ExerciseReleaseSummary` and can replace
  /// the prescribed exercise in the player. The reader filters
  /// `<path>.alternative.releases.status=eq.published` (the only kind
  /// `start_workout` accepts) and the nested translations by locale, and
  /// orders `<path>.order=sort_order.asc`.
  static const String _alternativesEmbed = '''
alternatives:exercise_alternatives(sort_order,alternative_exercise_id,
  alternative:exercises!exercise_alternatives_alternative_exercise_id_fkey(slug,
    releases:exercise_releases!exercise_releases_exercise_id_fkey(id,exercise_id,release_number,difficulty,hold,
      translations:exercise_translations(name,summary,instruction_steps,coaching_cues),
      $_sharedEmbeds)))''';

  /// Visible for the shape tests. HLD1 reads the stored `hold` here, on each
  /// named alternative ([_alternativesEmbed]) and on the workout item's
  /// exercise (data-access 1.11.0, D-058), so a replacement keeps its unit.
  static const String exerciseDetailSelect =
      '''
id,exercise_id,release_number,difficulty,hold,
translations:exercise_translations(name,summary,instruction_steps,coaching_cues),
$_alternativesEmbed,
$_sharedEmbeds''';

  /// The schedule read of `data-access.v1.md` 1.0.4 plus the release's
  /// `status`: a release retired after enrollment keeps serving it
  /// (S14-D06, owner-accepted 2026-09-06) and the client tells the user the
  /// program was updated without asking them to re-enroll. `status` is a
  /// column of the same table the embed already reads, so no grant changes.
  static const String activeEnrollmentSelect = '''
id,status,started_on,
release:program_releases(id,status,duration_weeks,sessions_per_week,difficulty,
  translations:program_translations(title,description),
  days:program_days($_programDayColumns))''';

  /// Visible for the shape tests in `test/core/backend`.
  /// The browsing shape of `program_releases`: the same columns and embeds
  /// the enrollment's `release` embed carries, so one model serves both.
  static const String programReleaseSelect = '''
id,status,duration_weeks,sessions_per_week,difficulty,
translations:program_translations(title,description),
days:program_days($_programDayColumns)''';

  /// CL1b: the catalog read (data-access 1.10.0) — [programReleaseSelect]
  /// plus `program_id`, the release's goal code (the goal tabs, RFC-0009
  /// §B.3) and the programme's listing through two `!inner` embeds.
  static const String programListingSelect =
      '''
$programReleaseSelect,program_id,goal:goals(code),
program:programs!inner(id,slug,listing:program_listings!inner(family_key,level,focus,map_style,sort_order,personal_level,personal_focus))''';

  /// CT24 v1: a left embed keeps programmes whose decisions are unknown.
  static final String programListingMembershipSelect = programListingSelect
      .replaceFirst(
        'personal_focus))',
        'personal_focus,tab_membership_version,tab_memberships:program_listing_tab_memberships(tab,decision)))',
      );

  /// data-access 1.8.0 "Sections".
  static const String contentSectionSelect =
      'id,key,layout,sort_order,parent_section_id,'
      'translations:content_section_translations(locale,title,subtitle),'
      'items:content_section_items(sort_order,workout_id,program_id,workout_area)';

  /// A programme day with its workout summary (SF2b, DEF-13;
  /// `data-access.v1.md` 1.2.2): the title for the locale (filtered by
  /// `days.workout.translations.locale`), the estimated duration and one
  /// `count` per block of the day's workout items, summed by
  /// `ProgramDayWorkout`. The foreign key is named per the contract's
  /// convention, although `program_days` reaches `workout_releases` by one.
  static const String _programDayColumns =
      'id,week_number,day_number,workout_release_id,'
      'workout:workout_releases!program_days_workout_release_id_fkey('
      'estimated_duration_seconds,'
      'translations:workout_release_translations(title),'
      'blocks:workout_blocks(block_kind,items:workout_items(count)))';

  /// D-028: published workout releases containing an exercise release
  /// (`data-access.v1.md` 1.2.2), with the published programme releases
  /// that schedule each one.
  static const String workoutsWithExerciseSelect =
      'id,estimated_duration_seconds,'
      'translations:workout_release_translations(title),'
      'blocks:workout_blocks!inner(items:workout_items!inner(id)),'
      'days:program_days(program_release_id,'
      'program:program_releases!inner(status))';

  /// `workout_releases` by id with blocks, items and each item's exercise
  /// release. The nested `exercises` embed names its foreign key for the same
  /// reason the catalog does (S12 lesson 1): `exercise_alternatives` gives
  /// `exercise_releases` a second path to `exercises`. The item's exercise
  /// embed selects the catalog list columns so it decodes as
  /// `ExerciseReleaseSummary`.
  ///
  /// Executed against the development project by S15 (S12 lesson 3): the
  /// nested `exercises` hint and the alias filter
  /// `blocks.items.exercise.translations.locale` both answer `200` with the
  /// blocks and items in `sort_order` (`data-access.v1.md` 1.0.4).
  ///
  /// `instruction_steps`/`coaching_cues` added (SD3c, WKO-15): both columns
  /// have been on `exercise_translations` since S06 and are already covered
  /// by `data-access.v1.md` 1.0.3 ("no separate instructions resource and no
  /// schema change") — SD3b's own catalog detail query already selects them,
  /// this is the same additive read applied to the player's item embed.
  ///
  /// `equipment` added (SF3-A3): the player needs it to decide whether a set
  /// of the item's exercise can carry a load
  /// ([ExerciseReleaseSummary.hasExternalLoad]). The same column, grant and
  /// policy the catalog detail already reads (`data-access.v1.md`,
  /// "Readable resources", `exercise_releases` row); no schema, grant or RLS
  /// change. SF3-A3's brief scoped this file out of its allowed paths before
  /// finding that the prescribed exercise otherwise carries no equipment at
  /// all here (unlike a named alternative, whose release already goes through
  /// `_alternativesEmbed`'s `_sharedEmbeds`) — without this, every
  /// non-substituted real-backend item would decode `equipment: []` and the
  /// load stepper would hide for every loaded move the user has not
  /// substituted. Recorded as a one-file, read-only scope widening in the
  /// SF3-A3 handoff rather than leaving the feature silently wrong on a real
  /// backend.
  static const String workoutReleaseSelect =
      '''
id,release_number,estimated_duration_seconds,
translations:workout_release_translations(title,notes),
blocks:workout_blocks(id,sort_order,block_kind,rounds,rest_between_rounds_seconds,
  items:workout_items(id,sort_order,exercise_release_id,target_kind,target_min,target_max,sets,rest_seconds,tempo,per_side,target_rpe,
    exercise:exercise_releases(id,exercise_id,release_number,difficulty,per_side,hold,
      exercise:$_exerciseFk(slug),
      translations:exercise_translations(name,summary,instruction_steps,coaching_cues),
      media:exercise_media(media_role,asset:media_assets(storage_provider,object_path,placeholder_key,media_kind,mime_type)),
      $_equipmentEmbed,
      $_alternativesEmbed)))''';
}
