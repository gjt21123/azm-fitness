import 'dart:async';

import '../../features/auth/domain/auth_event.dart';
import '../../features/auth/domain/auth_failure.dart';
import '../../features/paywall/domain/premium.dart';
import '../../features/workout/domain/prescription_adjustment.dart';
import '../backend/azm_backend.dart';
import '../config/app_config.dart';
import '../deeplinks/azm_deep_links.dart';
import '../errors/azm_error.dart';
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
import 'contract_fixtures.dart';
import 'custom_workout_fixtures.dart';
import 'free_workout_fixtures.dart';
import 'program_listing_fixtures.dart';

/// The operations a test or a demo build can force to fail with an
/// [AzmFailure] via [MockBackend.failNext]/[MockBackend.failNextWithKind].
enum MockOperation {
  fetchProfile,
  fetchExerciseReleases,
  fetchActiveEnrollment,
  fetchPublishedProgramReleases,
  fetchPersonalPlanListing,
  fetchContentSections,
  fetchWorkoutRelease,
  fetchEnrollmentSessions,
  fetchSessionHistory,
  fetchMetricsTotals,
  fetchMetricsWeeklyGoal,
  fetchMetricsProgramProgress,
  fetchCurrentStreak,
  fetchOwnPremiumGrants,
  fetchGatedProgramReleaseIds,
  fetchFreeAccessUntil,
  enrollInProgram,
  leaveProgram,
  startWorkout,
  startFreeWorkout,
  fetchSessionByClientId,
  recordSetLogs,
  completeWorkout,
  abandonWorkout,
  fetchGoals,
  fetchEquipment,
  fetchMuscleGroups,
  fetchCurrentLegalDocuments,
  upsertProfilePreferences,
  replaceUserGoals,
  replaceUserEquipment,
  insertConsents,
  completeOnboarding,
  fetchFreeWorkoutListings,
  fetchWorkoutsWithExercise,
  upsertSessionFeedback,
  fetchSessionFeedback,
  fetchCurrentAdjustment,
  adjustProgramDifficulty,
  fetchSessionAdjustmentLevels,
  deleteMyAccount,
  fetchConsentStatus,
  changeConsent,
  deleteTrainingHistory,
  resetProgress,
  exportMyData,
  fetchBestStreak,
  fetchWeightMeasurements,
  fetchLatestHeightMeasurement,
  upsertBodyMeasurement,
  updateWeekStartsOn,
  fetchCustomLibrary,
  fetchExerciseMediaSlots,
  fetchCustomWorkouts,
  saveCustomWorkout,
  deleteCustomWorkout,
  startCustomWorkout,
  resumeWorkout,
  fetchProgramListingRows,
  restartProgram,
}

/// The auth operations a test can force to fail with an [AuthFailure] via
/// [MockBackend.failNextAuth]. Separate from [MockOperation] because auth
/// failures carry an [AuthFailureReason], not an [AzmErrorCode].
enum MockAuthOperation {
  signUp,
  signIn,
  signOut,
  resendConfirmationEmail,
  handleAuthDeepLink,
  requestPasswordReset,
  updatePassword,
  signInAsGuest,
  linkEmail,
  linkGoogle,
  signInWithGoogle,
}

/// An in-process backend built from the accepted contracts.
///
/// It is the default backend for every build (see `AppConfig`) and it does two
/// jobs:
///
/// 1. return the contract fixtures verbatim, so the UI is developed against
///    the shapes S06 proved on the development project (BC-06); and
/// 2. reproduce the documented ordered behaviour of each RPC — idempotent
///    replays, the conflict cases and the validation windows — so the UI can
///    be built against real state transitions rather than happy paths.
///
/// Any code the natural flow cannot reach is still reachable through
/// [failNext], so every entry of `contracts/backend/error-codes.v1.md` can be
/// rendered and tested.
class MockBackend implements AzmBackend {
  MockBackend({
    this.latency = Duration.zero,
    bool onboarded = true,
    DateTime Function()? clock,
    this.googleEnabled = false,
    this.programLevels = false,
  }) : _clock = clock ?? DateTime.now,
       _profile = onboarded ? _fixtureProfile : _notOnboardedProfile {
    // Demo seam for a device pass on mocks (SP1): a founders' grant ending in
    // this many days. 0, the default, holds no grant.
    const foundersDaysLeft = int.fromEnvironment('AZM_MOCK_FOUNDERS_DAYS_LEFT');
    if (foundersDaysLeft > 0) {
      final now = _clock().toUtc();
      premiumGrants = <PremiumGrant>[
        PremiumGrant(
          sourceType: 'promotion',
          sourceReference: 'founders-v1:mock',
          validFrom: now.subtract(const Duration(days: 30)),
          validUntil: now.add(const Duration(days: foundersDaysLeft)),
        ),
      ];
    }
  }

  /// Whether the "server" has the Google provider on. Off by default, as on
  /// the development project today: a Google call then fails with
  /// `AuthFailureReason.providerDisabled`, the mock of the measured
  /// `400 provider_disabled` (`contracts/backend/auth-guest.v1.md`).
  bool googleEnabled;

  /// The ID token the mock's Google "returns" for [email]. Test-only.
  static String googleIdTokenFor(String email) => 'mock-google-id:$email';

  /// Artificial delay so loading states are visible in a demo build.
  final Duration latency;

  /// CL1b: Home Start becomes a three-level family (two free siblings) and
  /// one personal-plan template is listed (beginner, full body), so the
  /// level selector and the "Customised for you" card are reachable. Off by
  /// default: the two contract-fixture programmes alone, each a one-level
  /// family.
  final bool programLevels;

  /// CL1b: the Home sections the mock serves (data-access 1.8.0 rows, e.g.
  /// [ProgramListingFixtures.homeSectionRows]). Empty by default, so Home
  /// shows its built-in order (RFC-0009 §C.3.4).
  List<Map<String, dynamic>> homeSections = <Map<String, dynamic>>[];

  /// PI2: the Discover and topic sections the mock serves (e.g.
  /// [ProgramListingFixtures.discoverSectionRows]). Empty by default.
  List<Map<String, dynamic>> discoverSections = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> topicSections = <Map<String, dynamic>>[];

  /// PI2: each free workout's topics by slug (data-access 1.8.0); none by
  /// default, like a 1.7.0 read.
  Map<String, List<String>> freeWorkoutTopics = <String, List<String>>{};

  final DateTime Function() _clock;

  Profile? _profile;

  /// Program releases the mock knows about, and whether they need an
  /// entitlement the user does not hold.
  static const String knownProgramReleaseId =
      '9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5d';
  static const String gatedProgramReleaseId =
      '9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5e';
  static const String retiredProgramReleaseId =
      '9a8b7c6d-5e4f-4a3b-2c1d-0e9f8a7b6c5f';

  /// The caller's own `premium` grants (`data-access.v1.md` 1.0.6). Empty by
  /// default, as for a guest or an account created outside the founders'
  /// window; a test or a demo sets a founders' grant here.
  List<PremiumGrant> premiumGrants = <PremiumGrant>[];

  /// `public.free_access_state.free_access_until`. Null by default, as at
  /// launch (ADR-0009 §1); a test sets a future value for a promotion.
  DateTime? freeAccessUntil;

  /// An effective grant, or an active free-access window: the server's
  /// access rule (`metrics.v1.md`, "Access-helper change").
  bool get _holdsPremium {
    final now = _clock().toUtc();
    final until = freeAccessUntil;
    return (until != null && now.isBefore(until)) ||
        premiumGrants.any((grant) => grant.isEffectiveAt(now));
  }

  final Map<String, _Enrollment> _enrollmentsByClientId =
      <String, _Enrollment>{};
  final Map<String, _Session> _sessionsByClientId = <String, _Session>{};

  /// `session_feedback`, keyed by server session id (RFC-0004 §B.2).
  final Map<String, _Feedback> _feedbackBySessionId = <String, _Feedback>{};

  /// Every `session_feedback` upsert the client sent, valid or not, in
  /// order. Test-only: proves the replay order and that the quit sheet's
  /// *pain* answer is never sent (RFC-0004 §E.2).
  final List<Map<String, String?>> feedbackWrites = <Map<String, String?>>[];

  /// `program_enrollment_adjustments`, append-only, in insert order
  /// (RFC-0004 §C.2).
  final List<_Adjustment> _adjustments = <_Adjustment>[];

  /// Every `adjust_program_difficulty` call the client sent, valid or not,
  /// in order. Test-only: proves idempotent retries and the `p_source`.
  final List<Map<String, Object>> adjustmentCalls = <Map<String, Object>>[];

  /// Whether a rule version is usable in this "environment" (approved by the
  /// coach, or development). False answers `ADJUSTMENT_UNAVAILABLE`, as
  /// staging and production do until the coach signs off (RFC-0004 §C.5).
  bool adjustmentAvailable = true;

  /// Releases retired after the fact through [retireProgramRelease].
  final Set<String> _retiredReleaseIds = <String>{};
  final Map<MockOperation, AzmFailure> _forcedFailures =
      <MockOperation, AzmFailure>{};
  final Map<MockAuthOperation, AuthFailureReason> _forcedAuthFailures =
      <MockAuthOperation, AuthFailureReason>{};

  /// Registered accounts, keyed by lower-cased email.
  final Map<String, _MockAccount> _accounts = <String, _MockAccount>{};
  int _tokenCounter = 0;

  final StreamController<AuthEvent> _authEvents =
      StreamController<AuthEvent>.broadcast();
  AuthEvent? _lastAuthEvent;

  /// The account key of the current session, if any.
  String? _sessionKey;

  /// The account key of a session established by a recovery deep link. Only
  /// such a session may set a new password without the old one.
  String? _recoveryKey;

  /// Guests get session keys `guest:<n>`; they have no `_accounts` entry
  /// until they link an email or Google, which keeps their data (the mock is
  /// single-user, so "same user id" means the per-user state stays).
  int _guestCounter = 0;
  static const String _guestKeyPrefix = 'guest:';

  final Set<String> _userGoalIds = <String>{};
  final Set<String> _userEquipmentIds = <String>{};
  final Set<String> _consentedLegalDocumentVersionIds = <String>{};

  /// The `id`s of the current version of every `legal_document_kind`, across
  /// both locales — the set [insertConsents] validates against.
  static final Set<String> _currentLegalDocumentVersionIds = <String>{
    ...ContractFixtures.decodeList(ContractFixtures.legalDocumentsArabicJson)
        .map((row) => row['id'] as String),
    ...ContractFixtures.decodeList(ContractFixtures.legalDocumentsEnglishJson)
        .map((row) => row['id'] as String),
  };

  static final Profile _fixtureProfile = Profile.fromJson(
    ContractFixtures.decode(ContractFixtures.profileJson),
  );

  static final Profile _notOnboardedProfile = Profile(
    userId: _fixtureProfile.userId,
    locale: _fixtureProfile.locale,
    timezone: _fixtureProfile.timezone,
    unitSystem: _fixtureProfile.unitSystem,
    displayName: _fixtureProfile.displayName,
  );

  /// Make the next call to [operation] fail with [code].
  void failNext(
    MockOperation operation,
    AzmErrorCode code, {
    Map<String, Object?> details = const <String, Object?>{},
  }) {
    _forcedFailures[operation] = AzmFailure.code(code, details: details);
  }

  /// Make the next call to [operation] fail without an AZM code, for the
  /// transport rows of the error contract (network, server, forbidden, …).
  void failNextWithKind(MockOperation operation, AzmErrorKind kind) {
    _forcedFailures[operation] = AzmFailure(kind: kind);
  }

  /// Make the next call to [operation] fail with exactly [failure], for a
  /// failure [failNext] and [failNextWithKind] cannot shape (a raw `23514`).
  void failNextWith(MockOperation operation, AzmFailure failure) {
    _forcedFailures[operation] = failure;
  }

  /// Make the next call to auth [operation] fail with [reason].
  void failNextAuth(MockAuthOperation operation, AuthFailureReason reason) {
    _forcedAuthFailures[operation] = reason;
  }

  void clearFailures() {
    _forcedFailures.clear();
    _forcedAuthFailures.clear();
  }

  /// Wipe enrollments and sessions but keep the profile.
  void resetState() {
    _enrollmentsByClientId.clear();
    _sessionsByClientId.clear();
    _feedbackBySessionId.clear();
    feedbackWrites.clear();
    _adjustments.clear();
    adjustmentCalls.clear();
    _freeReleaseRetiredAt.clear();
    _freeReleaseUnlistedAt.clear();
    _forcedFailures.clear();
    _forcedAuthFailures.clear();
    _bodyMeasurements.clear();
    bodyMeasurementWrites.clear();
    _clearCustomWorkoutState();
    _clearDataRightsState();
  }

  /// Registers a confirmed email account, as if it had signed up and used its
  /// link earlier (for example on another device). Test-only: the identity
  /// a guest's linking then conflicts with.
  void addConfirmedAccount(String email, {String password = 'password-123'}) {
    _accounts[_key(email)] = _MockAccount(email: email, password: password)
      ..confirmed = true;
  }

  /// How many guests [signInAsGuest] has created. Test-only: a retried
  /// "Start" must reuse the guest it already made.
  int get guestSignInCount => _guestCounter;

  /// The consents recorded for the current user. Test-only.
  Set<String> get consentedLegalDocumentVersionIds =>
      Set<String>.unmodifiable(_consentedLegalDocumentVersionIds);

  /// The goals recorded for the current user. Test-only.
  Set<String> get userGoalIds => Set<String>.unmodifiable(_userGoalIds);

  /// The email a guest asked to link and has not confirmed yet, or null.
  /// Test-only.
  String? get pendingLinkedEmail {
    for (final account in _accounts.values) {
      if (account.linkedGuestKey != null && !account.confirmed) {
        return account.email;
      }
    }
    return null;
  }

  /// Drop the profile so the launch flow sees a signed-in user with no row.
  void clearProfile() => _profile = null;

  void setOnboarded(bool value) =>
      _profile = value ? _fixtureProfile : _notOnboardedProfile;

  /// The token the mock "emailed" for [email]'s pending confirmation, or null
  /// if there is none. Test-only: stands in for reading the inbox.
  String? confirmationTokenFor(String email) =>
      _accounts[_key(email)]?.confirmationToken;

  /// The token the mock "emailed" for [email]'s password reset, or null if
  /// there is none. Test-only: stands in for reading the inbox.
  String? passwordResetTokenFor(String email) =>
      _accounts[_key(email)]?.passwordResetToken;

  /// The `com.azm.fit://auth/confirm` link the mock "emailed" for [email].
  ///
  /// Test-only, and deliberately faithful to
  /// `contracts/backend/auth-email.v1.md`: when there is no live confirmation
  /// token the returned link is the error link GoTrue would redirect to, not
  /// a link carrying a stale token. The app never sees a consumed token.
  Uri confirmationLinkFor(String email) {
    final token = _accounts[_key(email)]?.confirmationToken;
    if (token == null) return _expiredLink(AzmDeepLinks.confirm);
    return _sessionLink(AzmDeepLinks.confirm, token, 'signup');
  }

  /// The `com.azm.fit://auth/reset` link the mock "emailed" for [email], or
  /// the expired-link redirect when there is no live, unexpired reset token.
  Uri passwordResetLinkFor(String email) {
    final account = _accounts[_key(email)];
    final token = account?.passwordResetToken;
    final expiresAt = account?.passwordResetExpiresAt;
    if (token == null || expiresAt == null || expiresAt.isBefore(_clock())) {
      return _expiredLink(AzmDeepLinks.reset);
    }
    return _sessionLink(AzmDeepLinks.reset, token, 'recovery');
  }

  /// Back-dates the reset token's expiry so [passwordResetLinkFor] returns the
  /// expired-link redirect. Test-only.
  void expirePasswordResetToken(String email) {
    _accounts[_key(email)]?.passwordResetExpiresAt = _clock().subtract(
      const Duration(minutes: 1),
    );
  }

  /// The PKCE redirect shape (`?code=`), the only one the app accepts
  /// (S19-F12); the mock's code doubles as the emailed token.
  static Uri _sessionLink(String base, String token, String type) {
    return Uri.parse('$base?code=$token&type=$type');
  }

  static Uri _expiredLink(String base) {
    return Uri.parse(
      '$base#error=access_denied&error_code=${AzmDeepLinks.otpExpiredCode}'
      '&error_description=Email+link+is+invalid+or+has+expired',
    );
  }

  // --- Auth: email/password (D-001) ----------------------------------------

  @override
  Stream<AuthEvent> get authEvents => _authEvents.stream;

  @override
  AuthEvent? get lastAuthEvent => _lastAuthEvent;

  /// The mock keeps no device store, so "a session exists" is exactly
  /// [_sessionKey]: a fresh process starts signed out, as it always has.
  @override
  bool get hasCurrentSession => _sessionKey != null;

  @override
  Future<void> signUpWithPassword({
    required String email,
    required String password,
  }) async {
    await _gateAuth(MockAuthOperation.signUp);
    if (!_isValidEmail(email)) {
      throw const AuthFailure(AuthFailureReason.invalidEmail);
    }
    if (password.length < 8) {
      throw const AuthFailure(AuthFailureReason.weakPassword);
    }

    final key = _key(email);
    final existing = _accounts[key];
    if (existing != null && existing.confirmed) {
      // GoTrue's enumeration protection: signing up an address that already
      // has a confirmed account answers 200 with an obfuscated user and sends
      // nothing, so the client must not learn that the address is taken
      // (`contracts/backend/auth-email.v1.md`, client obligation 4).
      return;
    }

    _accounts[key] = _MockAccount(email: email, password: password)
      ..confirmationToken = _nextToken('confirm');
  }

  @override
  Future<Profile?> signInWithPassword({
    required String email,
    required String password,
  }) async {
    await _gateAuth(MockAuthOperation.signIn);
    final account = _accounts[_key(email)];
    if (account == null || account.password != password) {
      throw const AuthFailure(AuthFailureReason.invalidCredentials);
    }
    if (!account.confirmed) {
      throw const AuthFailure(AuthFailureReason.emailNotConfirmed);
    }
    _openSession(_key(email), AuthEventKind.signedIn);
    return _profile;
  }

  @override
  Future<void> signOut() async {
    await _gateAuth(MockAuthOperation.signOut);
    _sessionKey = null;
    _recoveryKey = null;
    _emit(const AuthEvent(AuthEventKind.signedOut, hasSession: false));
  }

  @override
  Future<void> resendConfirmationEmail({required String email}) async {
    await _gateAuth(MockAuthOperation.resendConfirmationEmail);
    final account = _accounts[_key(email)];
    // Never reveals whether the address has an account.
    if (account == null || account.confirmed) return;
    account.confirmationToken = _nextToken('confirm');
  }

  // --- Guest identity and account linking (auth-guest.v1) -------------------

  @override
  bool get currentSessionIsGuest =>
      _sessionKey?.startsWith(_guestKeyPrefix) ?? false;

  @override
  Future<void> signInAsGuest() async {
    await _gateAuth(MockAuthOperation.signInAsGuest);
    // A new anonymous user: a fresh id with no rows of its own.
    _startNewUser();
    _guestCounter++;
    _openSession('$_guestKeyPrefix$_guestCounter', AuthEventKind.signedIn);
  }

  @override
  Future<void> linkEmail({required String email}) async {
    await _gateAuth(MockAuthOperation.linkEmail);
    final guestKey = _sessionKey;
    if (guestKey == null || !currentSessionIsGuest) {
      throw const AuthFailure(AuthFailureReason.unknown);
    }
    if (!_isValidEmail(email)) {
      throw const AuthFailure(AuthFailureReason.invalidEmail);
    }
    final key = _key(email);
    final existing = _accounts[key];
    // `422 email_exists`, measured case-insensitively by SA1b: any other user
    // holding the address, confirmed or not, refuses the link.
    if (existing != null && existing.linkedGuestKey != guestKey) {
      throw const AuthFailure(AuthFailureReason.emailAlreadyRegistered);
    }
    _accounts[key] = _MockAccount(email: email, password: '')
      ..linkedGuestKey = guestKey
      ..confirmationToken = _nextToken('confirm');
  }

  @override
  Future<void> linkGoogle({
    required String idToken,
    String? accessToken,
  }) async {
    await _gateAuth(MockAuthOperation.linkGoogle);
    if (!googleEnabled) {
      throw const AuthFailure(AuthFailureReason.providerDisabled);
    }
    if (!currentSessionIsGuest) {
      throw const AuthFailure(AuthFailureReason.unknown);
    }
    final email = _emailFromGoogleToken(idToken);
    if (_accounts.containsKey(_key(email))) {
      throw const AuthFailure(AuthFailureReason.identityAlreadyExists);
    }
    _accounts[_key(email)] = _MockAccount(email: email, password: '')
      ..confirmed = true
      ..google = true;
    // Same user, now permanent: the session key changes, the data does not.
    _sessionKey = _key(email);
    _emit(const AuthEvent(AuthEventKind.userUpdated, hasSession: true));
  }

  @override
  Future<Profile?> signInWithGoogle({
    required String idToken,
    String? accessToken,
  }) async {
    await _gateAuth(MockAuthOperation.signInWithGoogle);
    if (!googleEnabled) {
      throw const AuthFailure(AuthFailureReason.providerDisabled);
    }
    final email = _emailFromGoogleToken(idToken);
    final key = _key(email);
    if (!_accounts.containsKey(key)) {
      // GoTrue creates the user on first Google sign-in.
      _startNewUser();
      _accounts[key] = _MockAccount(email: email, password: '')
        ..confirmed = true
        ..google = true;
    }
    _openSession(key, AuthEventKind.signedIn);
    return _profile;
  }

  static String _emailFromGoogleToken(String idToken) {
    const prefix = 'mock-google-id:';
    if (!idToken.startsWith(prefix)) {
      throw const AuthFailure(AuthFailureReason.unknown);
    }
    return idToken.substring(prefix.length);
  }

  /// Per-user state of a brand-new user (a guest or a first Google sign-in).
  void _startNewUser() {
    _profile = null;
    _enrollmentsByClientId.clear();
    _sessionsByClientId.clear();
    _userGoalIds.clear();
    _userEquipmentIds.clear();
    _consentedLegalDocumentVersionIds.clear();
    _bodyMeasurements.clear();
    _clearDataRightsState();
  }

  @override
  Future<void> handleAuthDeepLink(Uri uri) async {
    await _gateAuth(MockAuthOperation.handleAuthDeepLink);
    final link = AzmDeepLinks.parse(uri);
    if (link == null) return;
    if (link.isError) {
      // The route carries the error code; the screen renders it without
      // waiting for an event. Reported here too for a listener that is
      // already attached.
      _addError(
        link.errorCode == AzmDeepLinks.otpExpiredCode
            ? const AuthFailure(AuthFailureReason.linkExpired)
            : const AuthFailure(AuthFailureReason.linkInvalid),
      );
      return;
    }

    final token = link.uri.queryParameters['code'];
    switch (link.kind) {
      case AzmAuthDeepLinkKind.confirm:
        final account = token == null
            ? null
            : _accountByConfirmationToken(token);
        if (account == null) {
          _addError(const AuthFailure(AuthFailureReason.linkInvalid));
          return;
        }
        account
          ..confirmed = true
          ..confirmationToken = null;
        _openSession(_key(account.email), AuthEventKind.signedIn);
      case AzmAuthDeepLinkKind.reset:
        final account = token == null
            ? null
            : _accountByPasswordResetToken(token);
        if (account == null) {
          _addError(const AuthFailure(AuthFailureReason.linkInvalid));
          return;
        }
        if (account.passwordResetExpiresAt!.isBefore(_clock())) {
          _addError(const AuthFailure(AuthFailureReason.linkExpired));
          return;
        }
        _recoveryKey = _key(account.email);
        _openSession(_recoveryKey!, AuthEventKind.passwordRecovery);
    }
  }

  @override
  Future<void> requestPasswordReset({required String email}) async {
    await _gateAuth(MockAuthOperation.requestPasswordReset);
    final account = _accounts[_key(email)];
    // Never reveals whether the address has an account.
    if (account == null) return;
    account
      ..passwordResetToken = _nextToken('reset')
      ..passwordResetExpiresAt = _clock().add(const Duration(hours: 1));
  }

  @override
  Future<void> updatePassword({required String newPassword}) async {
    await _gateAuth(MockAuthOperation.updatePassword);
    final key = _recoveryKey ?? _sessionKey;
    final account = key == null ? null : _accounts[key];
    if (account == null) {
      // `PUT /auth/v1/user` without a session; the recovery link never
      // established one.
      throw const AuthFailure(AuthFailureReason.linkInvalid);
    }
    if (newPassword.length < 8) {
      throw const AuthFailure(AuthFailureReason.weakPassword);
    }
    account
      ..password = newPassword
      ..passwordResetToken = null
      ..passwordResetExpiresAt = null;
    _recoveryKey = null;
    _emit(const AuthEvent(AuthEventKind.userUpdated, hasSession: true));
  }

  // --- Legal documents and reference data -----------------------------------

  @override
  Future<List<Goal>> fetchGoals({required String locale}) async {
    await _gate(MockOperation.fetchGoals);
    return ContractFixtures.decodeList(
      locale == 'ar'
          ? ContractFixtures.goalsArabicJson
          : ContractFixtures.goalsEnglishJson,
    ).map(Goal.fromJson).toList(growable: false);
  }

  @override
  Future<List<EquipmentOption>> fetchEquipment({required String locale}) async {
    await _gate(MockOperation.fetchEquipment);
    return ContractFixtures.decodeList(
      locale == 'ar'
          ? ContractFixtures.equipmentArabicJson
          : ContractFixtures.equipmentEnglishJson,
    ).map(EquipmentOption.fromJson).toList(growable: false);
  }

  @override
  Future<List<MuscleGroupOption>> fetchMuscleGroups({
    required String locale,
  }) async {
    await _gate(MockOperation.fetchMuscleGroups);
    return ContractFixtures.decodeList(
      locale == 'ar'
          ? ContractFixtures.muscleGroupsArabicJson
          : ContractFixtures.muscleGroupsEnglishJson,
    ).map(MuscleGroupOption.fromJson).toList(growable: false);
  }

  @override
  Future<List<LegalDocumentVersion>> fetchCurrentLegalDocuments({
    required String locale,
  }) async {
    await _gate(MockOperation.fetchCurrentLegalDocuments);
    return ContractFixtures.decodeList(
      locale == 'ar'
          ? ContractFixtures.legalDocumentsArabicJson
          : ContractFixtures.legalDocumentsEnglishJson,
    ).map(LegalDocumentVersion.fromJson).toList(growable: false);
  }

  // --- Data access ---------------------------------------------------------

  @override
  Future<Profile?> fetchProfile() async {
    await _gate(MockOperation.fetchProfile);
    return _profile;
  }

  /// The catalog rows as the **list** query returns them, in the contract's
  /// total order (`release_number` descending, then `id`).
  List<ExerciseReleaseSummary> _catalogRows(String locale) {
    final isArabic = locale == 'ar';
    return <ExerciseReleaseSummary>[
      ExerciseReleaseSummary.fromJson(
        ContractFixtures.decode(
          isArabic
              ? ContractFixtures.exerciseReleaseArabicJson
              : ContractFixtures.exerciseReleaseEnglishJson,
        ),
      ),
      ExerciseReleaseSummary.fromJson(
        ContractFixtures.decode(
          isArabic
              ? ContractFixtures.secondExerciseReleaseArabicJson
              : ContractFixtures.secondExerciseReleaseEnglishJson,
        ),
      ),
    ]..sort(_byContractOrder);
  }

  /// The same rows as the **detail** query returns them.
  List<ExerciseReleaseSummary> _detailRows(String locale) {
    final isArabic = locale == 'ar';
    return <ExerciseReleaseSummary>[
      ExerciseReleaseSummary.fromJson(
        ContractFixtures.decode(
          isArabic
              ? ContractFixtures.exerciseReleaseDetailArabicJson
              : ContractFixtures.exerciseReleaseDetailEnglishJson,
        ),
      ),
      ExerciseReleaseSummary.fromJson(
        ContractFixtures.decode(
          isArabic
              ? ContractFixtures.secondExerciseReleaseDetailArabicJson
              : ContractFixtures.secondExerciseReleaseDetailEnglishJson,
        ),
      ),
    ];
  }

  static int _byContractOrder(
    ExerciseReleaseSummary a,
    ExerciseReleaseSummary b,
  ) {
    final byRelease = b.releaseNumber.compareTo(a.releaseNumber);
    return byRelease != 0 ? byRelease : a.id.compareTo(b.id);
  }

  @override
  Future<CatalogPage> fetchExerciseReleases(CatalogQuery query) async {
    await _gate(MockOperation.fetchExerciseReleases);

    if (query.limit < 1 || query.limit > AppConfig.maxCatalogPageSize) {
      // The client cap in the data access contract; a client bug, not a
      // server round trip.
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: <String, Object?>{'field': 'limit'},
      );
    }

    // Reproduces the server semantics of `data-access.v1.md` 1.0.3 so a test
    // written against mocks proves the same behaviour the project answers:
    // search over the localized name and summary only, the three filters
    // combined with AND, a total order, and a total that counts matches
    // rather than the rows in the page. Since 1.8.0 the search matches
    // `search_text`, the name and summary (the mock has no aliases)
    // normalised by the rule the query already carries.
    final search = query.normalizedSearch;
    final matches = _catalogRows(query.locale)
        .where((release) {
          final translation = release.translation;
          final matchesSearch =
              search == null ||
              (translation != null &&
                  normalizeCatalogSearch(
                    '${translation.name} ${translation.summary ?? ''}',
                  ).contains(search));
          final matchesDifficulty =
              query.difficulty == null ||
              release.difficulty == query.difficulty;
          final matchesMuscle =
              query.muscleCode == null ||
              release.muscles.any(
                (m) => m.muscleGroup.code == query.muscleCode,
              );
          final matchesEquipment =
              query.equipmentCode == null ||
              release.equipment.any(
                (e) => e.equipment.code == query.equipmentCode,
              );
          return matchesSearch &&
              matchesDifficulty &&
              matchesMuscle &&
              matchesEquipment;
        })
        .toList(growable: false);

    if (query.offset >= matches.length) {
      return CatalogPage(
        releases: const <ExerciseReleaseSummary>[],
        total: matches.length,
        hasMore: false,
      );
    }
    final end = (query.offset + query.limit) > matches.length
        ? matches.length
        : query.offset + query.limit;
    final page = matches.sublist(query.offset, end);
    return CatalogPage(
      releases: page,
      total: matches.length,
      hasMore: query.offset + page.length < matches.length,
    );
  }

  @override
  Future<ExerciseReleaseSummary?> fetchExerciseRelease({
    required String locale,
    required String exerciseReleaseId,
  }) async {
    await _gate(MockOperation.fetchExerciseReleases);
    for (final release in _detailRows(locale)) {
      if (release.id == exerciseReleaseId) return release;
    }
    return null;
  }

  @override
  Future<List<ExerciseWorkoutView>> fetchWorkoutsWithExercise({
    required String locale,
    required String exerciseReleaseId,
  }) async {
    await _gate(MockOperation.fetchWorkoutsWithExercise);
    // The server's `status=eq.published` over every workout release: the two
    // programme fixtures and the listed free releases not retired since.
    final candidates = <String>[
      workoutReleaseOneId,
      workoutReleaseTwoId,
      ...FreeWorkoutFixtures.releaseIds.where(
        (id) => !_freeReleaseRetiredAt.containsKey(id),
      ),
    ]..sort();
    final programs = _publishedProgramReleases(locale);
    final result = <ExerciseWorkoutView>[];
    for (final id in candidates) {
      final release = _workoutRelease(locale, id);
      if (release == null) continue;
      final contains = release.blocks.any(
        (block) => block.items.any(
          (item) => item.exerciseReleaseId == exerciseReleaseId,
        ),
      );
      if (!contains) continue;
      result.add(
        ExerciseWorkoutView(
          workoutReleaseId: id,
          title: release.translations.isEmpty
              ? null
              : release.translations.first.title,
          estimatedDurationSeconds: release.estimatedDurationSeconds,
          programReleaseIds: <String>[
            for (final program in programs)
              if (program.days.any((day) => day.workoutReleaseId == id))
                program.id,
          ],
        ),
      );
    }
    return result;
  }

  @override
  Future<String?> resolveMediaUrl(MediaAsset asset) async {
    switch (asset.storageProvider) {
      case MediaStorageProvider.bundledPlaceholder:
      case MediaStorageProvider.unknown:
        // Local, or a provider this build has no rule for. Neither is signed.
        return null;
      case MediaStorageProvider.supabaseStorage:
        final objectPath = asset.objectPath;
        if (objectPath == null || objectPath.isEmpty) {
          throw AzmFailure.code(
            AzmErrorCode.invalidArgument,
            details: <String, Object?>{'field': 'object_path'},
          );
        }
        // Deterministic, non-network URL for mock-backed UI tests. It is
        // deliberately returned only, never cached or written anywhere.
        return 'mock-signed://${Uri.encodeComponent(objectPath)}';
    }
  }

  @override
  Future<ProgramEnrollmentView?> fetchActiveEnrollment({
    required String locale,
  }) async {
    await _gate(MockOperation.fetchActiveEnrollment);

    final active = _activeEnrollment;
    if (active == null) return null;

    final view = ProgramEnrollmentView.fromJson(
      ContractFixtures.decode(
        locale == 'ar'
            ? ContractFixtures.activeEnrollmentArabicJson
            : ContractFixtures.activeEnrollmentJson,
      ),
    );

    // The fixture carries the canonical release and schedule; the ids come
    // from the live mock state so a replay stays consistent. A release
    // retired after enrollment still resolves through the enrollment
    // (S14-D06), carrying its `retired` status. CL1b: an enrolment on a
    // level sibling or the template ([programLevels]) pins that release.
    if (_isLevelRelease(active.programReleaseId)) {
      return ProgramEnrollmentView(
        id: active.enrollmentId,
        status: active.status,
        startedOn: active.startedOn,
        release: _levelRelease(active.programReleaseId, locale),
      );
    }
    return ProgramEnrollmentView(
      id: active.enrollmentId,
      status: active.status,
      startedOn: active.startedOn,
      release: _withDayWorkouts(
        view.release.copyWith(
          status: _retiredReleaseIds.contains(view.release.id)
              ? ReleaseStatus.retired
              : ReleaseStatus.published,
        ),
        locale,
      ),
    );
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
  Future<List<ProgramListing>> fetchProgramListings({
    required String locale,
  }) async {
    // The same gate as the release list, so `failNext` on it fails the
    // catalog read the screens now watch.
    await _gate(MockOperation.fetchPublishedProgramReleases);
    final listings = <ProgramListing>[
      for (final release in _publishedProgramReleases(locale))
        if (_listingOf(release.id) case final listing?)
          ProgramListing.fromReleaseRow(
            ProgramListingFixtures.row(release, listing),
          )!,
    ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return listings;
  }

  @override
  Future<ProgramListing?> fetchPersonalPlanListing({
    required String locale,
    required String level,
    required String focus,
  }) async {
    await _gate(MockOperation.fetchPersonalPlanListing);
    const template = ProgramListingFixtures.personalPlan;
    if (!programLevels ||
        template.personalLevel != level ||
        template.personalFocus != focus) {
      return null;
    }
    final release = _levelRelease(
      ProgramListingFixtures.personalPlanReleaseId,
      locale,
    );
    return ProgramListing.fromReleaseRow(
      ProgramListingFixtures.row(release, template),
    );
  }

  @override
  Future<List<ContentSection>> fetchContentSections({
    required SectionSurface surface,
    required String locale,
  }) async {
    await _gate(MockOperation.fetchContentSections);
    final rows = switch (surface) {
      SectionSurface.home => homeSections,
      SectionSurface.discover => discoverSections,
      SectionSurface.topic => topicSections,
      SectionSurface.search => const <Map<String, dynamic>>[],
    };
    return <ContentSection>[
      for (final row in rows) ContentSection.fromJson(row, locale),
    ];
  }

  /// The listing row of a published mock release, or null when unlisted.
  MockListing? _listingOf(String releaseId) =>
      ProgramListingFixtures.base[releaseId] ??
      (programLevels ? ProgramListingFixtures.siblings[releaseId] : null);

  /// A sibling or template release ([programLevels]), built on Home Start.
  ProgramReleaseView _levelRelease(String releaseId, String locale) {
    final homeStart = _publishedProgramReleases(
      locale,
      withLevels: false,
    ).firstWhere((release) => release.id == knownProgramReleaseId);
    return ProgramListingFixtures.releaseFor(homeStart, releaseId, locale);
  }

  /// The releases [programLevels] adds to the catalog and to enrolment.
  bool _isLevelRelease(String releaseId) =>
      programLevels &&
      (ProgramListingFixtures.siblings.containsKey(releaseId) ||
          releaseId == ProgramListingFixtures.personalPlanReleaseId);

  /// `status=eq.published`: a retired release is never listed. Each day
  /// carries its workout summary, as the 1.2.2 `days` embed does.
  List<ProgramReleaseView> _publishedProgramReleases(
    String locale, {
    bool withLevels = true,
  }) {
    final releases =
        ContractFixtures.decodeList(
              locale == 'ar'
                  ? ContractFixtures.publishedProgramReleasesArabicJson
                  : ContractFixtures.publishedProgramReleasesEnglishJson,
            )
            .map(ProgramReleaseView.fromJson)
            .where((release) => !_retiredReleaseIds.contains(release.id))
            .map((release) => _withDayWorkouts(release, locale))
            .toList();
    if (withLevels && programLevels) {
      final homeStart = releases
          .where((release) => release.id == knownProgramReleaseId)
          .firstOrNull;
      if (homeStart != null) {
        for (final id in ProgramListingFixtures.siblings.keys) {
          if (_retiredReleaseIds.contains(id)) continue;
          releases.add(
            ProgramListingFixtures.releaseFor(homeStart, id, locale),
          );
        }
      }
    }
    return List<ProgramReleaseView>.unmodifiable(releases);
  }

  /// The mock's stand-in for the `days.workout` embed (SF2b, DEF-13;
  /// `data-access.v1.md` 1.2.2): each day's workout title in [locale], its
  /// estimated duration and its number of workout items, read from the same
  /// workout fixtures the preview uses.
  ProgramReleaseView _withDayWorkouts(
    ProgramReleaseView release,
    String locale,
  ) => release.copyWith(
    days: release.days
        .map((day) {
          final workout = _workoutRelease(locale, day.workoutReleaseId);
          if (workout == null) return day;
          return day.copyWith(
            workout: ProgramDayWorkout(
              title: workout.translations.isEmpty
                  ? null
                  : workout.translations.first.title,
              estimatedDurationSeconds: workout.estimatedDurationSeconds,
              // D-060 Q7: the main part only.
              exerciseCount: workout.blocks
                  .where(
                    (block) =>
                        block.blockKind != BlockKind.warmup &&
                        block.blockKind != BlockKind.cooldown,
                  )
                  .fold<int>(0, (sum, block) => sum + block.items.length),
            ),
          );
        })
        .toList(growable: false),
  );

  /// Retires a program release after the fact, as a content correction does
  /// (S14-D04): new enrollments are refused with `RELEASE_NOT_AVAILABLE`, the
  /// catalog no longer lists it, and an enrollment already pinned to it keeps
  /// resolving and starting workouts (S14-D06). Test-only.
  void retireProgramRelease(String programReleaseId) {
    _retiredReleaseIds.add(programReleaseId);
  }

  /// Ends one of the caller's sessions from "elsewhere" (another device or
  /// session), the way `complete_workout`/`abandon_workout` would there:
  /// a later `record_set_logs` with a new item answers `SESSION_NOT_ACTIVE`
  /// and a completion replay converges through the history read. Test-only.
  void closeSessionElsewhere(
    String clientSessionId, {
    required WorkoutSessionStatus status,
  }) {
    final session = _sessionsByClientId[clientSessionId];
    if (session == null) throw StateError('unknown session $clientSessionId');
    session
      ..status = status
      ..finishedAt = _clock().toUtc();
  }

  /// Retires a listed free workout's release at [at] (default now), as a new
  /// content release would: `start_free_workout` then refuses a start whose
  /// `started_at` is not before [at] (`not_published`) and still accepts an
  /// offline start from before it (step 5). Test-only.
  void retireFreeWorkoutRelease(String workoutReleaseId, {DateTime? at}) {
    _freeReleaseRetiredAt[workoutReleaseId] = (at ?? _clock()).toUtc();
  }

  /// Unlists a free workout at [at] (default now), as curation would:
  /// `start_free_workout` refuses a start whose `started_at` is not before
  /// [at] (`not_listed`), with the same offline allowance. Test-only.
  void unlistFreeWorkout(String workoutReleaseId, {DateTime? at}) {
    _freeReleaseUnlistedAt[workoutReleaseId] = (at ?? _clock()).toUtc();
  }

  final Map<String, DateTime> _freeReleaseRetiredAt = <String, DateTime>{};
  final Map<String, DateTime> _freeReleaseUnlistedAt = <String, DateTime>{};

  /// Abandons one of the caller's enrollments from "elsewhere", as
  /// `leave_program` from another device would: a later `start_workout` on
  /// it answers `ENROLLMENT_NOT_ACTIVE`. Test-only.
  void abandonEnrollmentElsewhere(String enrollmentId) {
    final enrollment = _enrollmentById(enrollmentId);
    if (enrollment == null) {
      throw StateError('unknown enrollment $enrollmentId');
    }
    enrollment
      ..status = EnrollmentStatus.abandoned
      ..abandonedAt = _clock().toUtc();
  }

  /// `ONBOARDING_INCOMPLETE.details.missing` as `enroll_in_program` computes
  /// it: every absent prerequisite in the server's order, or
  /// `onboarding_completed_at` alone when all exist but the completion upsert
  /// never happened.
  List<String> _onboardingMissing() {
    final profile = _profile;
    final consentedKinds = _consentedLegalDocumentVersionIds
        .map(_documentKindOfVersion)
        .whereType<String>()
        .toSet();
    final missing = <String>[
      if (!consentedKinds.containsAll(_requiredConsentKinds)) 'consents',
      if (_userGoalIds.isEmpty) 'goal',
      if (profile?.fitnessLevel == null) 'fitness_level',
      if (profile?.trainingDaysPerWeek == null) 'training_days_per_week',
    ];
    if (missing.isEmpty) return const <String>['onboarding_completed_at'];
    return missing;
  }

  static const Set<String> _requiredConsentKinds = <String>{
    'terms',
    'privacy',
    'health_notice',
    'age_eligibility',
  };

  @override
  Future<WorkoutReleaseView?> fetchWorkoutRelease({
    required String locale,
    required String workoutReleaseId,
  }) async {
    await _gate(MockOperation.fetchWorkoutRelease);
    return _workoutRelease(locale, workoutReleaseId);
  }

  /// The fixture release with each item's `exercise_releases` embed attached
  /// from the catalog fixtures, as PostgREST would embed it.
  WorkoutReleaseView? _workoutRelease(String locale, String workoutReleaseId) {
    final isArabic = locale == 'ar';
    final String raw;
    if (workoutReleaseId == workoutReleaseOneId) {
      raw = isArabic
          ? ContractFixtures.workoutReleaseOneArabicJson
          : ContractFixtures.workoutReleaseOneEnglishJson;
    } else if (workoutReleaseId == workoutReleaseTwoId) {
      raw = isArabic
          ? ContractFixtures.workoutReleaseTwoArabicJson
          : ContractFixtures.workoutReleaseTwoEnglishJson;
    } else {
      return _freeWorkoutRelease(locale, workoutReleaseId);
    }
    // SD3c (WKO-15): sourced from `_detailRows`, not `_catalogRows` — the
    // player's item embed now selects `instruction_steps`/`coaching_cues`
    // (`SupabaseBackend.workoutReleaseSelect`), which only the detail
    // fixtures carry; the list fixtures deliberately omit them, matching the
    // real list query. Both fixture sets share the same release ids, so the
    // swap is exact.
    final exercises = <String, ExerciseReleaseSummary>{
      for (final release in _detailRows(locale)) release.id: release,
    };
    final view = WorkoutReleaseView.fromJson(ContractFixtures.decode(raw));
    return WorkoutReleaseView(
      id: view.id,
      releaseNumber: view.releaseNumber,
      estimatedDurationSeconds: view.estimatedDurationSeconds,
      translations: view.translations,
      blocks: view.blocks
          .map(
            (block) => WorkoutBlockView(
              id: block.id,
              sortOrder: block.sortOrder,
              blockKind: block.blockKind,
              rounds: block.rounds,
              restBetweenRoundsSeconds: block.restBetweenRoundsSeconds,
              items: block.items
                  .map(
                    (item) => WorkoutItemView(
                      id: item.id,
                      sortOrder: item.sortOrder,
                      exerciseReleaseId: item.exerciseReleaseId,
                      targetKind: item.targetKind,
                      targetMin: item.targetMin,
                      targetMax: item.targetMax,
                      sets: item.sets,
                      restSeconds: item.restSeconds,
                      tempo: item.tempo,
                      exercise: exercises[item.exerciseReleaseId],
                    ),
                  )
                  .toList(growable: false),
            ),
          )
          .toList(growable: false),
    );
  }

  @override
  Future<List<WorkoutSessionSummary>> fetchEnrollmentSessions({
    required String enrollmentId,
  }) async {
    await _gate(MockOperation.fetchEnrollmentSessions);
    final rows =
        _sessionsByClientId.values
            .where((session) => session.enrollmentId == enrollmentId)
            .map(
              (session) => WorkoutSessionSummary(
                id: session.sessionId,
                clientSessionId: session.clientSessionId,
                planDayId: session.programDayId,
                status: session.status,
                startedAt: session.startedAt,
                finishedAt: session.finishedAt,
              ),
            )
            .toList()
          ..sort((a, b) {
            final byStart = b.startedAt.compareTo(a.startedAt);
            return byStart != 0 ? byStart : a.id.compareTo(b.id);
          });
    return rows;
  }

  @override
  Future<List<WorkoutSessionSummary>> fetchSessionHistory() async {
    await _gate(MockOperation.fetchSessionHistory);
    // Every enrollment the caller has ever had, not just the active one, and
    // each row carrying the three columns the cross-enrollment read adds:
    // `enrollment_id`, the server's own `finished_local_date` stamp and the
    // scheduled day the server embeds from `program_days`.
    final rows =
        _sessionsByClientId.values
            .map(
              (session) => WorkoutSessionSummary(
                id: session.sessionId,
                clientSessionId: session.clientSessionId,
                planDayId: session.programDayId,
                status: session.status,
                startedAt: session.startedAt,
                finishedAt: session.finishedAt,
                enrollmentId: session.enrollmentId,
                // Stamped only for a completed or (1.9.0) partial session,
                // exactly as the schema's own status check requires.
                finishedLocalDate:
                    session.isCounted && session.finishedAt != null
                    ? _metricsIsoDate(_metricsLocalDate(session.finishedAt!))
                    : null,
                day: session.programDayId == null
                    ? null
                    : _programDayView(session.programDayId!),
                // data-access 1.1.0: the session's own release, every
                // locale, so a free row has a title; null for a custom
                // session (1.6.0).
                workoutRelease: session.workoutReleaseId == null
                    ? null
                    : _sessionWorkoutRelease(session.workoutReleaseId!),
                // data-access 1.5.0.
                activeDurationSeconds: session.activeDurationSeconds,
                // data-access 1.6.0.
                customWorkoutId: session.customWorkoutId,
                customTitle: session.customTitle,
                // data-access 1.9.0 (RFC-0010): the resume link and the two
                // embeds for "x %" and Continue.
                resumesSessionId: session.resumesSessionId,
                resumeFromSortOrder: session.resumeFromSortOrder,
                progressRows: session.progressRows,
                resumedBy: <ResumedByRow>[
                  for (final other in _sessionsByClientId.values)
                    if (other.resumesSessionId == session.sessionId)
                      ResumedByRow(id: other.sessionId, status: other.status),
                ],
              ),
            )
            .toList()
          ..sort((a, b) {
            final byStart = b.startedAt.compareTo(a.startedAt);
            return byStart != 0 ? byStart : a.id.compareTo(b.id);
          });
    return rows;
  }

  @override
  Future<WorkoutSessionSummary?> fetchSessionByClientId(
    String clientSessionId,
  ) async {
    await _gate(MockOperation.fetchSessionByClientId);
    final session = _sessionsByClientId[clientSessionId];
    if (session == null) return null;
    return WorkoutSessionSummary(
      id: session.sessionId,
      clientSessionId: session.clientSessionId,
      planDayId: session.programDayId,
      status: session.status,
      startedAt: session.startedAt,
      finishedAt: session.finishedAt,
      enrollmentId: session.enrollmentId,
      finishedLocalDate: session.isCounted && session.finishedAt != null
          ? _metricsIsoDate(_metricsLocalDate(session.finishedAt!))
          : null,
      // data-access 1.6.0 (CW1b-2): the resume read names the custom kind.
      customWorkoutId: session.customWorkoutId,
      customTitle: session.customTitle,
    );
  }

  // --- Session feedback (data-access 1.2.0, RFC-0004) ----------------------

  /// The `session_feedback` upsert with `private.validate_session_feedback()`
  /// in front of it (RFC-0004 §B.2): the session must be the caller's and
  /// finished, `feel` needs a `completed` session, and at least one answer
  /// is required (`23514`). The payload's columns are merged over the row.
  @override
  Future<void> upsertSessionFeedback({
    required String sessionId,
    String? feel,
    String? quitReason,
  }) async {
    feedbackWrites.add(<String, String?>{
      'session_id': sessionId,
      'feel': ?feel,
      'quit_reason': ?quitReason,
    });
    await _gate(MockOperation.upsertSessionFeedback);
    if (feel == null && quitReason == null) {
      throw const AzmFailure(
        kind: AzmErrorKind.validation,
        sqlState: '23514',
        httpStatus: 400,
        rawMessage: 'session_feedback_answer_ck',
      );
    }
    _Session? session;
    for (final candidate in _sessionsByClientId.values) {
      if (candidate.sessionId == sessionId) session = candidate;
    }
    if (session == null || session.status == WorkoutSessionStatus.active) {
      throw _feedbackInvalid('session_id');
    }
    if (feel != null && session.status != WorkoutSessionStatus.completed) {
      throw _feedbackInvalid('feel');
    }
    final now = _clock().toUtc();
    final row = _feedbackBySessionId.putIfAbsent(
      sessionId,
      () => _Feedback(sessionId: sessionId, createdAt: now),
    );
    row
      ..feel = feel ?? row.feel
      ..quitReason = quitReason ?? row.quitReason;
  }

  static AzmFailure _feedbackInvalid(String field) => AzmFailure.code(
    AzmErrorCode.feedbackInvalid,
    details: <String, Object?>{'field': field},
  );

  @override
  Future<List<SessionFeedbackRow>> fetchSessionFeedback() async {
    await _gate(MockOperation.fetchSessionFeedback);
    final rows = _feedbackBySessionId.values.toList()
      ..sort((a, b) {
        final byCreated = b.createdAt.compareTo(a.createdAt);
        return byCreated != 0 ? byCreated : a.sessionId.compareTo(b.sessionId);
      });
    return rows
        .map(
          (row) => SessionFeedbackRow(
            sessionId: row.sessionId,
            feel: row.feel,
            quitReason: row.quitReason,
            createdAt: row.createdAt,
          ),
        )
        .toList(growable: false);
  }

  // --- Difficulty level (rpc-workout-runtime 1.2.0, RFC-0004 §C.3) ---------

  _Adjustment? _latestAdjustment(String enrollmentId) {
    _Adjustment? latest;
    for (final row in _adjustments) {
      if (row.enrollmentId == enrollmentId &&
          (latest == null || row.sequenceNumber > latest.sequenceNumber)) {
        latest = row;
      }
    }
    return latest;
  }

  /// The level effective at [startedAt]: the highest `sequence_number`
  /// whose `created_at <= p_started_at` (start_workout step 9).
  _Adjustment? _adjustmentAt(String enrollmentId, DateTime startedAt) {
    _Adjustment? effective;
    for (final row in _adjustments) {
      if (row.enrollmentId == enrollmentId &&
          !row.createdAt.isAfter(startedAt.toUtc()) &&
          (effective == null ||
              row.sequenceNumber > effective.sequenceNumber)) {
        effective = row;
      }
    }
    return effective;
  }

  @override
  Future<EnrollmentAdjustment?> fetchCurrentAdjustment({
    required String enrollmentId,
  }) async {
    await _gate(MockOperation.fetchCurrentAdjustment);
    return _latestAdjustment(enrollmentId)?.toRow();
  }

  /// The ordered behaviour of `adjust_program_difficulty`, steps 1–7.
  @override
  Future<EnrollmentAdjustment> adjustProgramDifficulty({
    required String clientAdjustmentId,
    required String enrollmentId,
    required int level,
    required AdjustmentSource source,
  }) async {
    adjustmentCalls.add(<String, Object>{
      'p_client_adjustment_id': clientAdjustmentId,
      'p_enrollment_id': enrollmentId,
      'p_level': level,
      'p_source': source.wireName,
    });
    await _gate(MockOperation.adjustProgramDifficulty);
    if (clientAdjustmentId.isEmpty || enrollmentId.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: <String, Object?>{'field': 'required_parameters'},
      );
    }
    // 2. Idempotent replay.
    for (final row in _adjustments) {
      if (row.clientAdjustmentId == clientAdjustmentId) {
        if (row.enrollmentId != enrollmentId || row.level != level) {
          throw AzmFailure.code(
            AzmErrorCode.idempotencyPayloadMismatch,
            details: <String, Object?>{'existing_id': row.id},
          );
        }
        return row.toRow(created: false);
      }
    }
    // 3. Enrolment.
    final enrollment = _enrollmentById(enrollmentId);
    if (enrollment == null) {
      throw AzmFailure.code(
        AzmErrorCode.enrollmentNotFound,
        details: <String, Object?>{'enrollment_id': enrollmentId},
      );
    }
    if (enrollment.status != EnrollmentStatus.active) {
      throw AzmFailure.code(
        AzmErrorCode.enrollmentNotActive,
        details: <String, Object?>{
          'enrollment_id': enrollmentId,
          'status': enrollment.status.name,
        },
      );
    }
    // 4. Range and change.
    final current = _latestAdjustment(enrollmentId)?.level ?? 0;
    if (!PrescriptionAdjustmentRule.isValidLevel(level)) {
      throw AzmFailure.code(
        AzmErrorCode.adjustmentInvalid,
        details: const <String, Object?>{'rule': 'out_of_range'},
      );
    }
    if (level == current) {
      throw AzmFailure.code(
        AzmErrorCode.adjustmentInvalid,
        details: const <String, Object?>{'rule': 'no_change'},
      );
    }
    // 5. A usable rule version.
    if (!adjustmentAvailable) {
      throw AzmFailure.code(
        AzmErrorCode.adjustmentUnavailable,
        details: const <String, Object?>{'precondition': 'rule_approved'},
      );
    }
    // 6. At most 10 rows per enrolment per 24 hours.
    final now = _clock().toUtc();
    final recent = _adjustments.where(
      (row) =>
          row.enrollmentId == enrollmentId &&
          row.createdAt.isAfter(now.subtract(const Duration(hours: 24))),
    );
    if (recent.length >= 10) {
      throw AzmFailure.code(
        AzmErrorCode.adjustmentInvalid,
        details: const <String, Object?>{'rule': 'rate_limit'},
      );
    }
    // 7. Insert.
    final row = _Adjustment(
      id: _syntheticId('a', 0x70 + _adjustments.length),
      clientAdjustmentId: clientAdjustmentId,
      enrollmentId: enrollmentId,
      sequenceNumber:
          (_latestAdjustment(enrollmentId)?.sequenceNumber ?? 0) + 1,
      level: level,
      previousLevel: current,
      source: source,
      createdAt: now,
    );
    _adjustments.add(row);
    return row.toRow(created: true);
  }

  @override
  Future<Map<String, int>> fetchSessionAdjustmentLevels() async {
    await _gate(MockOperation.fetchSessionAdjustmentLevels);
    return <String, int>{
      for (final session in _sessionsByClientId.values)
        if (session.exercises.isNotEmpty &&
            session.exercises.first.prescription.adjustment != null)
          session.sessionId:
              session.exercises.first.prescription.adjustment!.level,
    };
  }

  /// [snapshot] at the enrolment's level effective at [startedAt], exactly
  /// as step 9 scales it; level 0 leaves it untouched.
  List<SessionExerciseSnapshot> _scaleSnapshot(
    List<SessionExerciseSnapshot> snapshot,
    String enrollmentId,
    DateTime startedAt,
  ) {
    final adjustment = _adjustmentAt(enrollmentId, startedAt);
    if (adjustment == null || adjustment.level == 0) return snapshot;
    return snapshot
        .map(
          (row) => SessionExerciseSnapshot(
            sessionExerciseId: row.sessionExerciseId,
            sortOrder: row.sortOrder,
            workoutItemId: row.workoutItemId,
            prescribedExerciseReleaseId: row.prescribedExerciseReleaseId,
            exerciseReleaseId: row.exerciseReleaseId,
            substitutionReason: row.substitutionReason,
            prescription: PrescriptionAdjustmentRule.adjustPrescription(
              PrescriptionSnapshot(
                snapshotVersion: row.prescription.snapshotVersion,
                block: row.prescription.block,
                item: row.prescription.item,
              ),
              level: adjustment.level,
              adjustmentId: adjustment.id,
            ),
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<List<FreeWorkoutListing>> fetchFreeWorkoutListings({
    required String locale,
  }) async {
    await _gate(MockOperation.fetchFreeWorkoutListings);
    final rows = FreeWorkoutFixtures.listingRows(locale);
    // data-access 1.5.0: each release's `blocks:workout_blocks(items:
    // workout_items(count))` embed, counted from the release the mock
    // serves for it. The 1.0.0 rows have no `area` (null on development
    // too).
    for (final row in rows) {
      final workout = row['workout'] as Map<String, dynamic>;
      // data-access 1.8.0 (PI2): the listing's topics embed.
      row['topics'] = <Map<String, dynamic>>[
        for (final topic
            in freeWorkoutTopics[workout['slug']] ?? const <String>[])
          <String, dynamic>{'topic': topic},
      ];
      for (final release
          in (workout['releases'] as List<dynamic>)
              .cast<Map<String, dynamic>>()) {
        final view = _workoutRelease(locale, release['id'] as String);
        if (view == null) continue;
        release['blocks'] = <Map<String, dynamic>>[
          for (final block in view.blocks)
            <String, dynamic>{
              'block_kind': switch (block.blockKind) {
                BlockKind.warmup => 'warmup',
                BlockKind.cooldown => 'cooldown',
                BlockKind.circuit => 'circuit',
                _ => 'straight',
              },
              'items': <Map<String, dynamic>>[
                <String, dynamic>{'count': block.items.length},
              ],
            },
        ];
      }
    }
    return rows
        .map(FreeWorkoutListing.fromJson)
        .whereType<FreeWorkoutListing>()
        .toList(growable: false);
  }

  /// ONB2: the listed `program_listings` rows (data-access 1.10.0). By
  /// default the two published fixture releases are the `full-body-challenge`
  /// family at beginner and intermediate, with no personal-plan template, so
  /// the plan step shows RFC-0009 Q-8's challenge; a test adds marked rows.
  List<ProgramListingRow> programListingRows = <ProgramListingRow>[
    const ProgramListingRow(
      programId: 'c1000000-0000-4000-8000-000000000001',
      familyKey: 'full-body-challenge',
      level: 'beginner',
      publishedReleaseId: knownProgramReleaseId,
    ),
    const ProgramListingRow(
      programId: 'c1000000-0000-4000-8000-000000000002',
      familyKey: 'full-body-challenge',
      level: 'intermediate',
      publishedReleaseId: gatedProgramReleaseId,
    ),
  ];

  @override
  Future<List<ProgramListingRow>> fetchProgramListingRows() async {
    await _gate(MockOperation.fetchProgramListingRows);
    return List<ProgramListingRow>.unmodifiable(programListingRows);
  }

  /// A listed free workout's release: the mock has two real release
  /// fixtures, so a listing borrows release two's blocks (several exercises,
  /// sets and rests, so the free player has something to run; FW2a) under
  /// its own id, title and duration. Null for an id the listing does not
  /// know.
  ///
  /// SF3-A3: `dumbbell-upper` borrows [_loadedWorkoutRelease] instead —
  /// release two is entirely bodyweight (both its exercises carry no
  /// equipment), so every free listing would otherwise show a hidden load
  /// stepper regardless of its own name, including the ones named for a
  /// loaded exercise. The other 10 listings are unaffected.
  WorkoutReleaseView? _freeWorkoutRelease(
    String locale,
    String workoutReleaseId,
  ) {
    final info = FreeWorkoutFixtures.releaseInfo(workoutReleaseId);
    if (info == null) return null;
    final template =
        workoutReleaseId == FreeWorkoutFixtures.dumbbellUpperReleaseId
        ? _loadedWorkoutRelease(locale)
        : _workoutRelease(locale, workoutReleaseTwoId)!;
    return WorkoutReleaseView(
      id: workoutReleaseId,
      releaseNumber: 1,
      estimatedDurationSeconds: info.$1,
      translations: <WorkoutReleaseTranslation>[
        WorkoutReleaseTranslation(title: locale == 'ar' ? info.$2 : info.$3),
      ],
      blocks: template.blocks,
    );
  }

  /// The single-item, genuinely loaded release `_freeWorkoutRelease` gives
  /// `dumbbell-upper` (SF3-A3): the push-up item's exact prescription
  /// (8-12 reps, 2 sets, 45 s rest) over a dumbbell exercise, so the player
  /// shows and sends a load. Kept apart from [_detailRows]/[_catalogRows]:
  /// the catalog still lists only the squat and the push-up.
  WorkoutReleaseView _loadedWorkoutRelease(String locale) {
    final isArabic = locale == 'ar';
    final raw = isArabic
        ? ContractFixtures.workoutReleaseLoadedArabicJson
        : ContractFixtures.workoutReleaseLoadedEnglishJson;
    final exercise = ExerciseReleaseSummary.fromJson(
      ContractFixtures.decode(
        isArabic
            ? ContractFixtures.dumbbellShoulderPressDetailArabicJson
            : ContractFixtures.dumbbellShoulderPressDetailEnglishJson,
      ),
    );
    final view = WorkoutReleaseView.fromJson(ContractFixtures.decode(raw));
    return WorkoutReleaseView(
      id: view.id,
      releaseNumber: view.releaseNumber,
      estimatedDurationSeconds: view.estimatedDurationSeconds,
      translations: view.translations,
      blocks: view.blocks
          .map(
            (block) => WorkoutBlockView(
              id: block.id,
              sortOrder: block.sortOrder,
              blockKind: block.blockKind,
              rounds: block.rounds,
              restBetweenRoundsSeconds: block.restBetweenRoundsSeconds,
              items: block.items
                  .map(
                    (item) => WorkoutItemView(
                      id: item.id,
                      sortOrder: item.sortOrder,
                      exerciseReleaseId: item.exerciseReleaseId,
                      targetKind: item.targetKind,
                      targetMin: item.targetMin,
                      targetMax: item.targetMax,
                      sets: item.sets,
                      restSeconds: item.restSeconds,
                      tempo: item.tempo,
                      exercise: item.exerciseReleaseId == exercise.id
                          ? exercise
                          : null,
                    ),
                  )
                  .toList(growable: false),
            ),
          )
          .toList(growable: false),
    );
  }

  SessionWorkoutRelease _sessionWorkoutRelease(String workoutReleaseId) {
    return SessionWorkoutRelease(
      id: workoutReleaseId,
      // data-access 1.5.0: a listed release's workout; the programme
      // fixtures carry no workout id of their own.
      workoutId: FreeWorkoutFixtures.listingOf(workoutReleaseId)?.$1,
      titles: <String, String>{
        for (final locale in const <String>['ar', 'en'])
          if (_workoutRelease(locale, workoutReleaseId)?.translations
              case final translations? when translations.isNotEmpty)
            locale: translations.first.title,
      },
    );
  }

  /// The scheduled day of the fixture release, the mock's stand-in for the
  /// server's `program_days` embed on the history read.
  ProgramDayView? _programDayView(String programDayId) {
    for (final release in ContractFixtures.decodeList(
      ContractFixtures.publishedProgramReleasesEnglishJson,
    ).map(ProgramReleaseView.fromJson)) {
      for (final day in release.days) {
        if (day.id == programDayId) return day;
      }
    }
    return null;
  }

  // --- Custom workouts (data-access 1.6.0, RFC-0008) ------------------------
  //
  // `save_custom_workout` (rpc-custom-workout 1.0.0) and
  // `start_custom_workout` (rpc-workout-runtime 1.4.0) in their ordered
  // behaviour, over the 29-entry library of `CustomWorkoutFixtures`.

  /// The caller's definitions, by id.
  final Map<String, CustomWorkout> _customWorkouts = <String, CustomWorkout>{};

  /// Definition ids that belong to **another** user. Test-only: a save with
  /// one answers `IDEMPOTENCY_PAYLOAD_MISMATCH` with empty details
  /// (CW1a-D02), a delete removes nothing and a start stores null.
  final Set<String> foreignCustomWorkoutIds = <String>{};

  /// Library entries unlisted at an instant, by exercise id.
  final Map<String, DateTime> _customUnlistedAt = <String, DateTime>{};

  /// Approved media slots by stable exercise id (data-access 1.8.0). Empty,
  /// as on development, until a test binds one. Test-only.
  final Map<String, List<ExerciseMediaSlot>> exerciseMediaSlots =
      <String, List<ExerciseMediaSlot>>{};

  /// Library releases retired at an instant, by release id.
  final Map<String, DateTime> _customReleaseRetiredAt = <String, DateTime>{};

  /// Release ids that exist but were never published (a draft). Test-only.
  final Set<String> draftCustomReleaseIds = <String>{};

  /// Every `save_custom_workout` call, in order, as `(id, base revision)`.
  /// Test-only: proves a retry keeps its id and base.
  final List<(String, int?)> customSaveCalls = <(String, int?)>[];

  /// Every `start_custom_workout` call's `p_items`, in order. Test-only.
  final List<List<CustomWorkoutStartItem>> customStartCalls =
      <List<CustomWorkoutStartItem>>[];

  void _clearCustomWorkoutState() {
    _customWorkouts.clear();
    foreignCustomWorkoutIds.clear();
    _customUnlistedAt.clear();
    exerciseMediaSlots.clear();
    _customReleaseRetiredAt.clear();
    draftCustomReleaseIds.clear();
    customSaveCalls.clear();
    customStartCalls.clear();
  }

  /// Unlists a library entry at [at] (default now), as a content import
  /// would: saves refuse it at once; a start whose `started_at` is not
  /// before [at] answers `not_in_library`. Test-only.
  void unlistCustomExercise(String exerciseId, {DateTime? at}) {
    _customUnlistedAt[exerciseId] = (at ?? _clock()).toUtc();
  }

  /// Retires a library exercise's release at [at] (default now): a start
  /// whose `started_at` is not before [at] answers `not_published`.
  /// Test-only.
  void retireCustomRelease(String releaseId, {DateTime? at}) {
    _customReleaseRetiredAt[releaseId] = (at ?? _clock()).toUtc();
  }

  /// Puts a definition on the "server" directly, as another phone's save
  /// would. Test-only.
  void putCustomWorkout(CustomWorkout workout) {
    _customWorkouts[workout.id] = workout;
  }

  /// Edits a stored definition from "another phone": its revision goes up by
  /// one. Test-only, for `CUSTOM_WORKOUT_CONFLICT`.
  void editCustomWorkoutElsewhere(String id, {String? name}) {
    final current = _customWorkouts[id];
    if (current == null) return;
    _customWorkouts[id] = CustomWorkout(
      id: id,
      name: name ?? current.name,
      restSeconds: current.restSeconds,
      revision: current.revision + 1,
      updatedAt: _clock().toUtc(),
      items: current.items,
    );
  }

  /// Deletes a definition from "another phone". Test-only.
  void deleteCustomWorkoutElsewhere(String id) => _removeCustomWorkout(id);

  void _removeCustomWorkout(String id) {
    if (_customWorkouts.remove(id) == null) return;
    // `workout_sessions_custom_fk` is `on delete set null`.
    for (final session in _sessionsByClientId.values) {
      if (session.customWorkoutId == id) session.customWorkoutId = null;
    }
  }

  /// A library entry in [locale] by exercise id, listed or not (the export
  /// names an unlisted exercise too).
  CustomLibraryEntry? _customLibraryRow(String locale, String exerciseId) {
    for (final row in CustomWorkoutFixtures.rows(locale)) {
      if (row['exercise_id'] == exerciseId) {
        return CustomLibraryEntry.fromJson(row);
      }
    }
    return null;
  }

  bool _customListed(String exerciseId) =>
      CustomWorkoutFixtures.exerciseIds.contains(exerciseId) &&
      !_customUnlistedAt.containsKey(exerciseId);

  @override
  Future<List<CustomLibraryEntry>> fetchCustomLibrary({
    required String locale,
  }) async {
    await _gate(MockOperation.fetchCustomLibrary);
    return CustomWorkoutFixtures.rows(
          locale,
          unlisted: _customUnlistedAt.keys.toSet(),
        )
        .map(CustomLibraryEntry.fromJson)
        .whereType<CustomLibraryEntry>()
        .toList(growable: false);
  }

  @override
  Future<List<ExerciseMediaSlot>> fetchExerciseMediaSlots({
    required String exerciseId,
  }) async {
    await _gate(MockOperation.fetchExerciseMediaSlots);
    return List<ExerciseMediaSlot>.unmodifiable(
      exerciseMediaSlots[exerciseId] ?? const <ExerciseMediaSlot>[],
    );
  }

  @override
  Future<List<CustomWorkout>> fetchCustomWorkouts() async {
    await _gate(MockOperation.fetchCustomWorkouts);
    return _customWorkouts.values.toList()..sort((a, b) {
      final byUpdate = b.updatedAt.compareTo(a.updatedAt);
      return byUpdate != 0 ? byUpdate : a.id.compareTo(b.id);
    });
  }

  @override
  Future<CustomWorkout> saveCustomWorkout({
    required String customWorkoutId,
    required int? baseRevision,
    required String name,
    required int restSeconds,
    required List<CustomWorkoutItem> items,
  }) async {
    await _gate(MockOperation.saveCustomWorkout);
    customSaveCalls.add((customWorkoutId, baseRevision));

    // 2. Required parameters.
    if (customWorkoutId.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: const <String, Object?>{'field': 'required_parameters'},
      );
    }

    // 3. Payload, first failure wins.
    if (items.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: const <String, Object?>{'field': 'p_items'},
      );
    }
    if (items.length > CustomWorkoutLimits.maxItems) {
      throw AzmFailure.code(
        AzmErrorCode.payloadTooLarge,
        details: <String, Object?>{
          'limit': CustomWorkoutLimits.maxItems,
          'received': items.length,
        },
      );
    }
    final trimmed = CustomWorkoutLimits.normalizedName(name);
    if (trimmed == null) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: const <String, Object?>{'field': 'p_name'},
      );
    }
    if (restSeconds < CustomWorkoutLimits.minRestSeconds ||
        restSeconds > CustomWorkoutLimits.maxRestSeconds) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: const <String, Object?>{'field': 'p_rest_seconds'},
      );
    }
    for (final (index, item) in items.indexed) {
      if (!CustomWorkoutLimits.targetInRange(
        item.targetKind,
        item.targetValue,
      )) {
        throw AzmFailure.code(
          AzmErrorCode.invalidArgument,
          details: <String, Object?>{'field': 'p_items', 'index': index},
        );
      }
    }
    for (final (index, item) in items.indexed) {
      if (!_customListed(item.exerciseId)) {
        throw AzmFailure.code(
          AzmErrorCode.customExerciseUnavailable,
          details: <String, Object?>{
            'index': index,
            'exercise_id': item.exerciseId,
            'reason': 'not_in_library',
          },
        );
      }
    }

    // 4. The lookup, under the user's lock.
    if (foreignCustomWorkoutIds.contains(customWorkoutId)) {
      throw AzmFailure.code(AzmErrorCode.idempotencyPayloadMismatch);
    }
    final ordered = <CustomWorkoutItem>[
      for (final (index, item) in items.indexed)
        CustomWorkoutItem(
          sortOrder: index + 1,
          exerciseId: item.exerciseId,
          targetKind: item.targetKind,
          targetValue: item.targetValue,
        ),
    ];
    final found = _customWorkouts[customWorkoutId];
    if (found != null) {
      if (_sameCustomContent(found, trimmed, restSeconds, ordered)) {
        return CustomWorkout(
          id: found.id,
          name: found.name,
          restSeconds: found.restSeconds,
          revision: found.revision,
          updatedAt: found.updatedAt,
          items: found.items,
          replayed: true,
        );
      }
      if (baseRevision == null) {
        throw AzmFailure.code(
          AzmErrorCode.idempotencyPayloadMismatch,
          details: <String, Object?>{'existing_id': found.id},
        );
      }
      if (found.revision != baseRevision) {
        throw AzmFailure.code(
          AzmErrorCode.customWorkoutConflict,
          details: <String, Object?>{'current_revision': found.revision},
        );
      }
    } else if (baseRevision != null) {
      throw AzmFailure.code(
        AzmErrorCode.customWorkoutNotFound,
        details: <String, Object?>{'custom_workout_id': customWorkoutId},
      );
    } else if (_customWorkouts.length >= CustomWorkoutLimits.maxWorkouts) {
      throw AzmFailure.code(
        AzmErrorCode.customWorkoutLimitReached,
        details: const <String, Object?>{
          'limit': CustomWorkoutLimits.maxWorkouts,
        },
      );
    }
    final saved = CustomWorkout(
      id: customWorkoutId,
      name: trimmed,
      restSeconds: restSeconds,
      revision: (found?.revision ?? 0) + 1,
      updatedAt: _clock().toUtc(),
      items: ordered,
    );
    _customWorkouts[customWorkoutId] = saved;
    return saved;
  }

  static bool _sameCustomContent(
    CustomWorkout stored,
    String name,
    int restSeconds,
    List<CustomWorkoutItem> items,
  ) {
    if (stored.name != name ||
        stored.restSeconds != restSeconds ||
        stored.items.length != items.length) {
      return false;
    }
    for (var index = 0; index < items.length; index++) {
      final a = stored.items[index];
      final b = items[index];
      if (a.exerciseId != b.exerciseId ||
          a.targetKind != b.targetKind ||
          a.targetValue != b.targetValue) {
        return false;
      }
    }
    return true;
  }

  @override
  Future<void> deleteCustomWorkout(String customWorkoutId) async {
    await _gate(MockOperation.deleteCustomWorkout);
    // RLS: another user's id deletes zero rows; a second call too.
    if (foreignCustomWorkoutIds.contains(customWorkoutId)) return;
    _removeCustomWorkout(customWorkoutId);
  }

  @override
  Future<StartWorkoutResult> startCustomWorkout({
    required String clientSessionId,
    required String customWorkoutId,
    required String title,
    required int restSeconds,
    required List<CustomWorkoutStartItem> items,
    required DateTime startedAt,
  }) async {
    await _gate(MockOperation.startCustomWorkout);
    customStartCalls.add(List<CustomWorkoutStartItem>.unmodifiable(items));

    // 2. Required parameters.
    if (clientSessionId.isEmpty || customWorkoutId.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: const <String, Object?>{'field': 'required_parameters'},
      );
    }

    // 3. Replay: a custom session with the same ordered items, whatever its
    // status; the definition, title and rest are not compared.
    final existing = _sessionsByClientId[clientSessionId];
    if (existing != null) {
      final stored = existing.customItems;
      if (existing.customTitle == null ||
          stored == null ||
          !_sameStartItems(stored, items)) {
        throw AzmFailure.code(
          AzmErrorCode.idempotencyPayloadMismatch,
          details: <String, Object?>{'existing_id': existing.sessionId},
        );
      }
      return existing.toStartResult(created: false);
    }

    // 4. Consents in force, as `start_free_workout` step 4.
    final consentedKinds = _consentedLegalDocumentVersionIds
        .map(_documentKindOfVersion)
        .whereType<String>()
        .toSet();
    if (!(_profile?.isOnboarded ?? false) &&
        !consentedKinds.containsAll(_requiredConsentKinds)) {
      throw AzmFailure.code(
        AzmErrorCode.onboardingIncomplete,
        details: const <String, Object?>{
          'missing': <String>['consents'],
        },
      );
    }
    _requireConsentsInForce();

    // 5. Payload.
    if (items.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: const <String, Object?>{'field': 'p_items'},
      );
    }
    if (items.length > CustomWorkoutLimits.maxItems) {
      throw AzmFailure.code(
        AzmErrorCode.payloadTooLarge,
        details: <String, Object?>{
          'limit': CustomWorkoutLimits.maxItems,
          'received': items.length,
        },
      );
    }
    final trimmed = CustomWorkoutLimits.normalizedName(title);
    if (trimmed == null) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: const <String, Object?>{'field': 'p_title'},
      );
    }
    if (restSeconds < CustomWorkoutLimits.minRestSeconds ||
        restSeconds > CustomWorkoutLimits.maxRestSeconds) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: const <String, Object?>{'field': 'p_rest_seconds'},
      );
    }
    for (final (index, item) in items.indexed) {
      if (!CustomWorkoutLimits.targetInRange(
        item.targetKind,
        item.targetValue,
      )) {
        throw AzmFailure.code(
          AzmErrorCode.invalidArgument,
          details: <String, Object?>{'field': 'p_items', 'index': index},
        );
      }
    }

    // 6. Availability per item, with the offline allowance.
    final started = startedAt.toUtc();
    final exerciseByRelease = <String, String>{
      for (final id in CustomWorkoutFixtures.exerciseIds)
        CustomWorkoutFixtures.releaseId(int.parse(id.substring(24))): id,
    };
    for (final (index, item) in items.indexed) {
      final release = item.exerciseReleaseId;
      final exercise = exerciseByRelease[release];
      final retiredAt = _customReleaseRetiredAt[release];
      final unlistedAt = exercise == null ? null : _customUnlistedAt[exercise];
      final reason =
          exercise == null && !draftCustomReleaseIds.contains(release)
          ? 'not_found'
          : draftCustomReleaseIds.contains(release) ||
                (retiredAt != null && !started.isBefore(retiredAt))
          ? 'not_published'
          : unlistedAt != null && !started.isBefore(unlistedAt)
          ? 'not_in_library'
          : null;
      if (reason != null) {
        throw AzmFailure.code(
          AzmErrorCode.customExerciseUnavailable,
          details: <String, Object?>{
            'index': index,
            'exercise_release_id': release,
            'reason': reason,
          },
        );
      }
    }

    // 8. One active session of any kind.
    final active = _activeSession;
    if (active != null) {
      throw AzmFailure.code(
        AzmErrorCode.sessionActiveExists,
        details: <String, Object?>{
          'session_id': active.sessionId,
          'client_session_id': active.clientSessionId,
        },
      );
    }

    // 9. Start window.
    final now = _clock().toUtc();
    if (started.isBefore(now.subtract(const Duration(days: 14))) ||
        started.isAfter(now.add(const Duration(minutes: 5)))) {
      throw AzmFailure.code(
        AzmErrorCode.timestampOutOfRange,
        details: const <String, Object?>{'field': 'p_started_at'},
      );
    }

    // 10. The definition is kept only when it is still the caller's.
    final ownDefinition = _customWorkouts.containsKey(customWorkoutId);

    // 11. The session and one row per item in payload order.
    final ordinal = _sessionsByClientId.length;
    final session = _Session(
      sessionId: _syntheticId('5', ordinal),
      clientSessionId: clientSessionId,
      enrollmentId: null,
      programDayId: null,
      workoutReleaseId: null,
      startedAt: started,
      customWorkoutId: ownDefinition ? customWorkoutId : null,
      customTitle: trimmed,
      customItems: List<CustomWorkoutStartItem>.unmodifiable(items),
      exercises: <SessionExerciseSnapshot>[
        for (final (index, item) in items.indexed)
          SessionExerciseSnapshot.fromJson(<String, dynamic>{
            'session_exercise_id':
                '5e${ordinal.toRadixString(16).padLeft(6, '0')}-0000-4000-8000-'
                '${(index + 1).toString().padLeft(12, '0')}',
            'sort_order': index + 1,
            'workout_item_id': null,
            'prescribed_exercise_release_id': item.exerciseReleaseId,
            'exercise_release_id': item.exerciseReleaseId,
            'substitution_reason': null,
            'prescription': customSnapshotPrescription(
              sortOrder: index + 1,
              targetKind: item.targetKind,
              targetValue: item.targetValue,
              restSeconds: restSeconds,
            ),
          }),
      ],
    );
    _sessionsByClientId[clientSessionId] = session;
    return session.toStartResult(created: true);
  }

  static bool _sameStartItems(
    List<CustomWorkoutStartItem> a,
    List<CustomWorkoutStartItem> b,
  ) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index].exerciseReleaseId != b[index].exerciseReleaseId ||
          a[index].targetKind != b[index].targetKind ||
          a[index].targetValue != b[index].targetValue) {
        return false;
      }
    }
    return true;
  }

  // --- Progress metrics ------------------------------------------------------
  //
  // Reproduces the read-only views/function of `contracts/backend/
  // metrics.v1.md` 1.0.0 over the mock's own in-memory sessions/enrollments,
  // using the same per-set formula `_Session.toCompleteResult` already uses
  // for one session, aggregated across every session the caller has ever
  // had (S17-D01).

  @override
  Future<MetricsTotals> fetchMetricsTotals() async {
    await _gate(MockOperation.fetchMetricsTotals);
    var sessionsCompleted = 0;
    var sessionsAbandoned = 0;
    var activeDurationSeconds = 0;
    var totalReps = 0;
    num totalVolumeKg = 0;
    var setsCompleted = 0;
    var setsSkipped = 0;
    for (final session in _sessionsByClientId.values) {
      if (session.status == WorkoutSessionStatus.completed) {
        sessionsCompleted++;
        activeDurationSeconds += session.activeDurationSeconds;
      } else if (session.status == WorkoutSessionStatus.partial) {
        // metrics 1.3.0 (RFC-0010 §C.6): a partial session's active time
        // counts; its counter (`sessions_partial`) is not read by this
        // client yet.
        activeDurationSeconds += session.activeDurationSeconds;
      } else if (session.status == WorkoutSessionStatus.abandoned) {
        sessionsAbandoned++;
      }
      for (final log in session.setLogs.values) {
        if (log.completionState == SetCompletionState.skipped) {
          setsSkipped++;
          continue;
        }
        setsCompleted++;
        totalReps += log.reps ?? 0;
        if (log.loadKg != null && log.reps != null) {
          totalVolumeKg += log.loadKg! * log.reps!;
        }
      }
    }
    return MetricsTotals(
      sessionsCompleted: sessionsCompleted,
      sessionsAbandoned: sessionsAbandoned,
      activeDurationSeconds: activeDurationSeconds,
      totalReps: totalReps,
      totalVolumeKg: totalVolumeKg,
      setsCompleted: setsCompleted,
      setsSkipped: setsSkipped,
    );
  }

  @override
  Future<MetricsWeeklyGoal?> fetchMetricsWeeklyGoal() async {
    await _gate(MockOperation.fetchMetricsWeeklyGoal);
    final profile = _profile;
    if (profile == null) return null;

    final today = _metricsLocalDate(_clock().toUtc());
    // metrics 1.2.0: `local_today - ((isodow - week_starts_on + 7) % 7)`.
    final weekStartsOn = profile.weekStartsOn ?? 1;
    final weekStart = today.subtract(
      Duration(days: (today.weekday - weekStartsOn + 7) % 7),
    );
    final weekEnd = weekStart.add(const Duration(days: 6));
    final completedDates = <DateTime>{};
    for (final session in _sessionsByClientId.values) {
      final finished = session.finishedAt;
      if (session.status != WorkoutSessionStatus.completed ||
          finished == null) {
        continue;
      }
      final localDate = _metricsLocalDate(finished);
      if (!localDate.isBefore(weekStart) && !localDate.isAfter(weekEnd)) {
        completedDates.add(localDate);
      }
    }
    return MetricsWeeklyGoal(
      // metrics 1.3.0 (RFC-0010 §H): a missing goal reads as 4.
      weeklyGoalTarget: profile.trainingDaysPerWeek ?? 4,
      weekStart: _metricsIsoDate(weekStart),
      weekEnd: _metricsIsoDate(weekEnd),
      completedDaysThisWeek: completedDates.length,
    );
  }

  @override
  Future<List<MetricsProgramProgress>> fetchMetricsProgramProgress() async {
    await _gate(MockOperation.fetchMetricsProgramProgress);
    final rows = _enrollmentsByClientId.values.map((enrollment) {
      final completedDayIds = <String>{
        for (final session in _sessionsByClientId.values)
          if (session.enrollmentId == enrollment.enrollmentId &&
              session.status == WorkoutSessionStatus.completed)
            // A free session has no enrolment, so the condition above
            // already excludes it (metrics 1.1.0).
            session.programDayId!,
      };
      return MetricsProgramProgress(
        enrollmentId: enrollment.enrollmentId,
        programReleaseId: enrollment.programReleaseId,
        enrollmentStatus: enrollment.status,
        startedOn: enrollment.startedOn,
        completedAt: enrollment.completedAt,
        abandonedAt: enrollment.abandonedAt,
        // The mock's only real fixture program has exactly two known days
        // (`knownProgramDayIds`); a documented simplification, since the mock
        // does not model a general program catalog the way `SupabaseBackend`
        // reads it from `program_days`.
        programTotalDays: knownProgramDayIds.length,
        completedDays: completedDayIds.length,
      );
    }).toList()..sort((a, b) => b.startedOn.compareTo(a.startedOn));
    return rows;
  }

  @override
  Future<List<PremiumGrant>> fetchOwnPremiumGrants() async {
    await _gate(MockOperation.fetchOwnPremiumGrants);
    return List<PremiumGrant>.unmodifiable(premiumGrants);
  }

  @override
  Future<Set<String>> fetchGatedProgramReleaseIds() async {
    await _gate(MockOperation.fetchGatedProgramReleaseIds);
    return const <String>{gatedProgramReleaseId};
  }

  @override
  Future<DateTime?> fetchFreeAccessUntil() async {
    await _gate(MockOperation.fetchFreeAccessUntil);
    return freeAccessUntil;
  }

  @override
  Future<CurrentStreak> fetchCurrentStreak() async {
    await _gate(MockOperation.fetchCurrentStreak);
    final today = _metricsLocalDate(_clock().toUtc());
    final timeline = _streakTimeline(today);
    return CurrentStreak(
      streakDays: timeline == null ? 0 : _currentStreakDays(today, timeline),
      asOfDate: _metricsIsoDate(today),
      completedToday: timeline?.completedDates.contains(today) ?? false,
    );
  }

  /// The run after the latest break day: the current streak.
  static int _currentStreakDays(
    DateTime today,
    ({Set<DateTime> completedDates, Set<DateTime> breakDates}) timeline,
  ) {
    final (:completedDates, :breakDates) = timeline;
    DateTime? breakDate;
    for (final day in breakDates) {
      if (breakDate == null || day.isAfter(breakDate)) breakDate = day;
    }
    final start = completedDates.isEmpty
        ? today
        : completedDates.reduce((a, b) => a.isBefore(b) ? a : b);
    final floor = breakDate ?? start.subtract(const Duration(days: 1));
    return completedDates
        .where((date) => date.isAfter(floor) && !date.isAfter(today))
        .length;
  }

  /// The caller's completed local days and every break day before [today]
  /// (shared by the current and the best streak, as the SQL shares its
  /// predicates, RFC-0007 §C.3); null when the history holds no day or
  /// starts after today.
  ({Set<DateTime> completedDates, Set<DateTime> breakDates})? _streakTimeline(
    DateTime today,
  ) {
    // Ported from `metrics_current_streak()` as the coordinator gate left it
    // (migration `20260906090004`), not the first draft in migration
    // `20260906090002`: an early version of this port counted every
    // *unscheduled* calendar day toward the streak (the exact bug S17's own
    // review pass found and fixed, `metrics.v1.md`'s two correction notes),
    // which is invisible against a fixed test clock but was caught by this
    // session's device pass, where the real wall clock runs days ahead of
    // the enrollment fixture's hard-coded `started_on`.
    //
    // `allScheduledDates` (unbounded, for the walk's floor) and
    // `boundedScheduledDates` (bounded to the local date an ended
    // enrollment finished, S17-D09 — a day scheduled by a programme already
    // left cannot be a break) are kept separate, exactly as the SQL's own
    // two queries are.
    final allScheduledDates = <DateTime>{};
    final boundedScheduledDates = <DateTime>{};
    // M2 (metrics 1.1.0, FW1-D06): each enrolment's schedule span,
    // `started_on .. least(its end local date, started_on + its last
    // schedule offset)`. The mock's fixture schedule's last offset is 3.
    final coveredSpans = <(DateTime, DateTime)>[];
    for (final enrollment in _enrollmentsByClientId.values) {
      final startedOn = _parseMetricsDate(enrollment.startedOn);
      if (startedOn == null) continue;
      final endDate = enrollment.status == EnrollmentStatus.active
          ? null
          : _metricsLocalDate(
              enrollment.completedAt ??
                  enrollment.abandonedAt ??
                  _clock().toUtc(),
            );
      for (final offset in _scheduleOffsets) {
        final date = startedOn.add(Duration(days: offset));
        allScheduledDates.add(date);
        if (endDate == null || !date.isAfter(endDate)) {
          boundedScheduledDates.add(date);
        }
      }
      final lastScheduled = startedOn.add(
        Duration(days: _scheduleOffsets.last),
      );
      coveredSpans.add((
        startedOn,
        endDate != null && endDate.isBefore(lastScheduled)
            ? endDate
            : lastScheduled,
      ));
    }
    bool isCovered(DateTime day) => coveredSpans.any(
      (span) => !day.isBefore(span.$1) && !day.isAfter(span.$2),
    );

    final completedDates = <DateTime>{
      for (final session in _sessionsByClientId.values)
        if (session.status == WorkoutSessionStatus.completed &&
            session.finishedAt != null)
          _metricsLocalDate(session.finishedAt!),
    };

    final allDates = <DateTime>{...allScheduledDates, ...completedDates};
    if (allDates.isEmpty) return null;
    final start = allDates.reduce((a, b) => a.isBefore(b) ? a : b);
    if (start.isAfter(today)) return null;

    final breakDates = <DateTime>{};
    // A scheduled (and still-live) training day, strictly before today,
    // with no completed session on it.
    for (
      var cursor = start;
      cursor.isBefore(today);
      cursor = cursor.add(const Duration(days: 1))
    ) {
      if (boundedScheduledDates.contains(cursor) &&
          !completedDates.contains(cursor)) {
        breakDates.add(cursor);
      }
    }

    // M2: outside every span, three consecutive untrained days break the
    // run. The window starts at `start + 2`, as in the SQL, so a day before
    // the caller's history never counts as untrained.
    for (
      var cursor = start.add(const Duration(days: 2));
      cursor.isBefore(today);
      cursor = cursor.add(const Duration(days: 1))
    ) {
      final gap = <int>[0, 1, 2].every((back) {
        final day = cursor.subtract(Duration(days: back));
        return !completedDates.contains(day) && !isCovered(day);
      });
      if (gap) breakDates.add(cursor);
    }
    return (completedDates: completedDates, breakDates: breakDates);
  }

  @override
  Future<BestStreak> fetchBestStreak() async {
    await _gate(MockOperation.fetchBestStreak);
    final today = _metricsLocalDate(_clock().toUtc());
    final timeline = _streakTimeline(today);
    if (timeline == null) {
      return BestStreak(
        bestStreakDays: 0,
        currentStreakDays: 0,
        asOfDate: _metricsIsoDate(today),
      );
    }
    // metrics 1.2.0: a run is the distinct trained days between two break
    // days; the longest wins, the latest on a tie.
    final (:completedDates, :breakDates) = timeline;
    final trained = completedDates.where((day) => !day.isAfter(today)).toList()
      ..sort();
    var best = 0;
    DateTime? bestEnd;
    var run = 0;
    DateTime? previous;
    for (final day in trained) {
      final broken =
          previous != null &&
          breakDates.any((b) => b.isAfter(previous!) && !b.isAfter(day));
      run = broken ? 1 : run + 1;
      if (run >= best) {
        best = run;
        bestEnd = day;
      }
      previous = day;
    }
    final current = _currentStreakDays(today, timeline);
    return BestStreak(
      bestStreakDays: best,
      bestEndedOn: bestEnd == null ? null : _metricsIsoDate(bestEnd),
      currentStreakDays: current,
      asOfDate: _metricsIsoDate(today),
    );
  }

  /// Day offsets of the fixture programme's two scheduled days (week 1
  /// days 1 and 4), in order.
  static const List<int> _scheduleOffsets = <int>[0, 3];

  /// The caller's local date (Asia/Riyadh, UTC+3 — the fixture profile's own
  /// timezone; the mock bundles no timezone database, matching
  /// `_Session.toCompleteResult`'s existing `finished_local_date`
  /// computation).
  static DateTime _metricsLocalDate(DateTime instant) {
    final local = instant.toUtc().add(const Duration(hours: 3));
    return DateTime(local.year, local.month, local.day);
  }

  static String _metricsIsoDate(DateTime date) {
    final mm = date.month.toString().padLeft(2, '0');
    final dd = date.day.toString().padLeft(2, '0');
    return '${date.year}-$mm-$dd';
  }

  static DateTime? _parseMetricsDate(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value);
    if (match == null) return null;
    return DateTime(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
  }

  // --- Enrollment RPCs -----------------------------------------------------

  @override
  Future<EnrollInProgramResult> enrollInProgram({
    required String clientEnrollmentId,
    required String programReleaseId,
  }) async {
    await _gate(MockOperation.enrollInProgram);

    // 1/INVALID_ARGUMENT: a required parameter was not supplied.
    if (clientEnrollmentId.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: <String, Object?>{'field': 'p_client_enrollment_id'},
      );
    }
    if (programReleaseId.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: <String, Object?>{'field': 'p_program_release_id'},
      );
    }

    // 2. A profile row with `onboarding_completed_at` is required. The
    // `missing` list uses the vocabulary of `error-codes.v1.md` 1.1.1 in the
    // server's order, and `onboarding_completed_at` alone when every
    // prerequisite exists but the completion upsert was never sent
    // (`rpc-program-enrollment.v1.md` 1.0.1, S14-D05, `T-108`).
    if (_profile == null || !_profile!.isOnboarded) {
      throw AzmFailure.code(
        AzmErrorCode.onboardingIncomplete,
        details: <String, Object?>{'missing': _onboardingMissing()},
      );
    }

    // 2a. With a completed profile, every consent must still be in force
    // (rpc-program-enrollment 1.1.0, SB3a-D04).
    _requireConsentsInForce();

    // 3. Idempotent replay.
    final existing = _enrollmentsByClientId[clientEnrollmentId];
    if (existing != null) {
      if (existing.programReleaseId != programReleaseId) {
        throw AzmFailure.code(
          AzmErrorCode.idempotencyPayloadMismatch,
          details: <String, Object?>{'existing_id': existing.enrollmentId},
        );
      }
      return EnrollInProgramResult(
        enrollmentId: existing.enrollmentId,
        clientEnrollmentId: existing.clientEnrollmentId,
        programReleaseId: existing.programReleaseId,
        status: existing.status,
        startedOn: existing.startedOn,
        created: false,
      );
    }

    // 4. Release availability and entitlement. Retirement blocks new
    // enrollments only; an enrollment pinned to a release retired later keeps
    // working (S14-D06, `start_workout` step 5).
    if (programReleaseId == retiredProgramReleaseId ||
        _retiredReleaseIds.contains(programReleaseId) ||
        (programReleaseId != knownProgramReleaseId &&
            programReleaseId != gatedProgramReleaseId &&
            !_isLevelRelease(programReleaseId))) {
      throw AzmFailure.code(
        AzmErrorCode.releaseNotAvailable,
        details: <String, Object?>{'program_release_id': programReleaseId},
      );
    }
    if (programReleaseId == gatedProgramReleaseId && !_holdsPremium) {
      throw AzmFailure.code(
        AzmErrorCode.entitlementRequired,
        details: <String, Object?>{
          'program_release_id': programReleaseId,
          'entitlement_key': 'premium_programs',
        },
      );
    }

    // 5. One active enrollment at a time.
    final active = _activeEnrollment;
    if (active != null) {
      throw AzmFailure.code(
        AzmErrorCode.enrollmentActiveExists,
        details: <String, Object?>{
          'active_enrollment_id': active.enrollmentId,
          'active_client_enrollment_id': active.clientEnrollmentId,
        },
      );
    }

    // 6. Insert. The first enrollment reuses the contract fixture verbatim so
    // the golden shape is what the UI is built against.
    final isFirst = _enrollmentsByClientId.isEmpty;
    final fixture = EnrollInProgramResult.fromJson(
      ContractFixtures.decode(ContractFixtures.enrollInProgramJson),
    );

    final created = _Enrollment(
      enrollmentId: isFirst
          ? fixture.enrollmentId
          : _syntheticId('e', _enrollmentsByClientId.length),
      clientEnrollmentId: clientEnrollmentId,
      programReleaseId: programReleaseId,
      status: EnrollmentStatus.active,
      // `enroll_in_program` stamps `started_on` with
      // `private.current_local_date(now(), profiles.timezone)` — the caller's
      // local date at the moment they enrol, not a constant. The mock used
      // the contract fixture's frozen `2026-09-02` for every enrollment
      // regardless of its clock, which made a second enrollment share the
      // first one's `started_on` and anchored the whole streak schedule
      // (`started_on + (week-1)*7 + (day-1)`) to a date in the past. Found by
      // S18's mock-versus-server reconciliation. With the default test clock
      // this still yields `2026-09-02`, so the golden fixture shape is
      // unchanged.
      startedOn: _metricsIsoDate(_metricsLocalDate(_clock().toUtc())),
    );
    _enrollmentsByClientId[clientEnrollmentId] = created;

    return EnrollInProgramResult(
      enrollmentId: created.enrollmentId,
      clientEnrollmentId: created.clientEnrollmentId,
      programReleaseId: created.programReleaseId,
      status: created.status,
      startedOn: created.startedOn,
      created: true,
    );
  }

  @override
  Future<LeaveProgramResult> leaveProgram({
    required String enrollmentId,
  }) async {
    await _gate(MockOperation.leaveProgram);

    if (enrollmentId.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: <String, Object?>{'field': 'p_enrollment_id'},
      );
    }

    final enrollment = _enrollmentById(enrollmentId);
    if (enrollment == null) {
      throw AzmFailure.code(
        AzmErrorCode.enrollmentNotFound,
        details: <String, Object?>{'enrollment_id': enrollmentId},
      );
    }

    if (enrollment.status == EnrollmentStatus.abandoned) {
      return LeaveProgramResult(
        enrollmentId: enrollment.enrollmentId,
        status: EnrollmentStatus.abandoned,
        abandonedAt: enrollment.abandonedAt,
        alreadyAbandoned: true,
      );
    }

    if (enrollment.status == EnrollmentStatus.completed) {
      throw AzmFailure.code(
        AzmErrorCode.enrollmentNotActive,
        details: <String, Object?>{
          'enrollment_id': enrollment.enrollmentId,
          'status': 'completed',
        },
      );
    }

    final activeSession = _activeSessionFor(enrollment.enrollmentId);
    if (activeSession != null) {
      throw AzmFailure.code(
        AzmErrorCode.sessionActiveExists,
        details: <String, Object?>{
          'session_id': activeSession.sessionId,
          'client_session_id': activeSession.clientSessionId,
        },
      );
    }

    enrollment
      ..status = EnrollmentStatus.abandoned
      ..abandonedAt = _clock().toUtc();

    return LeaveProgramResult(
      enrollmentId: enrollment.enrollmentId,
      status: EnrollmentStatus.abandoned,
      abandonedAt: enrollment.abandonedAt,
      alreadyAbandoned: false,
    );
  }

  /// Every `restart_program` call as `(enrollment id, client id)`, in call
  /// order (retries included). Test-only.
  final List<(String, String)> restartProgramCalls = <(String, String)>[];

  /// A re-released programme (RFC-0011 §E.5): the published release that
  /// replaces a retired one. `restart_program` moves an enrolment pinned to
  /// a key here onto its value (`release_changed: true`). Test-only.
  final Map<String, String> programRereleases = <String, String>{};

  /// `restart_program` (rpc-program-enrollment 1.2.0, RFC-0011 §F.3): the
  /// ordered steps, replay first.
  @override
  Future<ProgramRestartResult> restartProgram({
    required String enrollmentId,
    required String clientEnrollmentId,
  }) async {
    restartProgramCalls.add((enrollmentId, clientEnrollmentId));
    await _gate(MockOperation.restartProgram);

    // 1. Arguments.
    if (enrollmentId.isEmpty || clientEnrollmentId.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: <String, Object?>{
          'field': enrollmentId.isEmpty
              ? 'p_enrollment_id'
              : 'p_client_enrollment_id',
        },
      );
    }

    // 2. Replay first: answered although the old enrolment has ended.
    final existing = _enrollmentsByClientId[clientEnrollmentId];
    if (existing != null) {
      if (existing.restartedFromEnrollmentId != enrollmentId) {
        throw AzmFailure.code(
          AzmErrorCode.idempotencyPayloadMismatch,
          details: <String, Object?>{'existing_id': existing.enrollmentId},
        );
      }
      final old = _enrollmentById(enrollmentId);
      return _restartResult(
        existing,
        created: false,
        releaseChanged:
            old != null && old.programReleaseId != existing.programReleaseId,
      );
    }

    // 3. Consents in force.
    _requireConsentsInForce();

    // 4. The caller's enrolment and its status.
    final old = _enrollmentById(enrollmentId);
    if (old == null) {
      throw AzmFailure.code(
        AzmErrorCode.enrollmentNotFound,
        details: <String, Object?>{'enrollment_id': enrollmentId},
      );
    }
    if (old.status == EnrollmentStatus.abandoned) {
      throw AzmFailure.code(
        AzmErrorCode.enrollmentNotActive,
        details: <String, Object?>{
          'enrollment_id': old.enrollmentId,
          'status': 'abandoned',
        },
      );
    }
    final active = _activeEnrollment;
    if (old.status == EnrollmentStatus.completed && active != null) {
      throw AzmFailure.code(
        AzmErrorCode.enrollmentActiveExists,
        details: <String, Object?>{
          'active_enrollment_id': active.enrollmentId,
          'active_client_enrollment_id': active.clientEnrollmentId,
        },
      );
    }

    // 5. An open workout in this enrolment.
    final activeSession = _activeSessionFor(old.enrollmentId);
    if (activeSession != null) {
      throw AzmFailure.code(
        AzmErrorCode.sessionActiveExists,
        details: <String, Object?>{
          'session_id': activeSession.sessionId,
          'client_session_id': activeSession.clientSessionId,
        },
      );
    }

    // 6. The programme's published release, and the entitlement.
    final pinned = old.programReleaseId;
    final String target;
    if (programRereleases.containsKey(pinned)) {
      target = programRereleases[pinned]!;
    } else if (pinned == retiredProgramReleaseId ||
        _retiredReleaseIds.contains(pinned)) {
      throw AzmFailure.code(
        AzmErrorCode.releaseNotAvailable,
        details: <String, Object?>{'program_release_id': pinned},
      );
    } else {
      target = pinned;
    }
    if (target == gatedProgramReleaseId && !_holdsPremium) {
      throw AzmFailure.code(
        AzmErrorCode.entitlementRequired,
        details: <String, Object?>{
          'program_release_id': target,
          'entitlement_key': 'premium_programs',
        },
      );
    }

    // 7. An active old enrolment ends; a completed one stays completed.
    if (old.status == EnrollmentStatus.active) {
      old
        ..status = EnrollmentStatus.abandoned
        ..abandonedAt = _clock().toUtc();
    }

    // 8. The new enrolment at day 1, linked to the old one.
    final created = _Enrollment(
      enrollmentId: _syntheticId('e', _enrollmentsByClientId.length),
      clientEnrollmentId: clientEnrollmentId,
      programReleaseId: target,
      status: EnrollmentStatus.active,
      startedOn: _metricsIsoDate(_metricsLocalDate(_clock().toUtc())),
    )..restartedFromEnrollmentId = old.enrollmentId;
    _enrollmentsByClientId[clientEnrollmentId] = created;

    // 9. The enrolment.
    return _restartResult(
      created,
      created: true,
      releaseChanged: target != pinned,
    );
  }

  ProgramRestartResult _restartResult(
    _Enrollment enrollment, {
    required bool created,
    required bool releaseChanged,
  }) => ProgramRestartResult(
    enrollmentId: enrollment.enrollmentId,
    clientEnrollmentId: enrollment.clientEnrollmentId,
    programReleaseId: enrollment.programReleaseId,
    status: enrollment.status,
    startedOn: enrollment.startedOn,
    created: created,
    restartedFromEnrollmentId: enrollment.restartedFromEnrollmentId,
    releaseChanged: releaseChanged,
  );

  // --- Workout runtime RPCs ------------------------------------------------

  @override
  Future<StartWorkoutResult> startWorkout({
    required String clientSessionId,
    required String enrollmentId,
    required String programDayId,
    required DateTime startedAt,
    List<WorkoutSubstitution> substitutions = const <WorkoutSubstitution>[],
  }) async {
    await _gate(MockOperation.startWorkout);

    if (clientSessionId.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: <String, Object?>{'field': 'p_client_session_id'},
      );
    }

    // 2. Idempotent replay, whatever the session status.
    final existing = _sessionsByClientId[clientSessionId];
    if (existing != null) {
      if (existing.enrollmentId != enrollmentId ||
          existing.programDayId != programDayId) {
        throw AzmFailure.code(
          AzmErrorCode.idempotencyPayloadMismatch,
          details: <String, Object?>{'existing_id': existing.sessionId},
        );
      }
      return existing.toStartResult(created: false);
    }

    // 2a. The consent gate after the replay (rpc-workout-runtime 1.3.0).
    _requireConsentsInForce();

    // 3. Enrollment state.
    final enrollment = _enrollmentById(enrollmentId);
    if (enrollment == null) {
      throw AzmFailure.code(
        AzmErrorCode.enrollmentNotFound,
        details: <String, Object?>{'enrollment_id': enrollmentId},
      );
    }
    if (enrollment.status != EnrollmentStatus.active) {
      throw AzmFailure.code(
        AzmErrorCode.enrollmentNotActive,
        details: <String, Object?>{
          'enrollment_id': enrollmentId,
          'status': enrollment.status.name,
        },
      );
    }

    // 4. The day must belong to the enrollment's pinned release.
    if (!knownProgramDayIds.contains(programDayId)) {
      throw AzmFailure.code(
        AzmErrorCode.programDayNotFound,
        details: <String, Object?>{'program_day_id': programDayId},
      );
    }

    // 4a. RFC-0010 §E.2 (rpc-workout-runtime 1.6.0): the sequential lock.
    // The frontier is the first day, in order, without a completed session
    // of this enrolment; a later day is refused.
    if (enforceSequentialUnlock) {
      for (final dayId in knownProgramDayIds) {
        if (dayId == programDayId) break;
        final done = _sessionsByClientId.values.any(
          (session) =>
              session.enrollmentId == enrollmentId &&
              session.programDayId == dayId &&
              session.status == WorkoutSessionStatus.completed,
        );
        if (!done) {
          throw AzmFailure.code(
            AzmErrorCode.programDayLocked,
            details: <String, Object?>{
              'program_day_id': programDayId,
              'next_program_day_id': dayId,
            },
          );
        }
      }
    }

    // 6. One active session at a time.
    final active = _activeSession;
    if (active != null) {
      throw AzmFailure.code(
        AzmErrorCode.sessionActiveExists,
        details: <String, Object?>{
          'session_id': active.sessionId,
          'client_session_id': active.clientSessionId,
        },
      );
    }

    // 7. Start window: [now - 14 days, now + 5 minutes].
    final now = _clock().toUtc();
    if (startedAt.toUtc().isBefore(now.subtract(const Duration(days: 14))) ||
        startedAt.toUtc().isAfter(now.add(const Duration(minutes: 5)))) {
      throw AzmFailure.code(
        AzmErrorCode.timestampOutOfRange,
        details: <String, Object?>{'field': 'p_started_at'},
      );
    }

    // 8. Substitutions.
    final snapshot = _snapshotForDay(programDayId);
    final substituted = _checkSubstitutions(snapshot, substitutions);

    // 9/10. Insert the session and its snapshot.
    final fixture = StartWorkoutResult.fromJson(
      ContractFixtures.decode(ContractFixtures.startWorkoutJson),
    );
    final isFirst = _sessionsByClientId.isEmpty;

    final session = _Session(
      sessionId: isFirst
          ? fixture.sessionId
          : _syntheticId('5', _sessionsByClientId.length),
      clientSessionId: clientSessionId,
      enrollmentId: enrollmentId,
      programDayId: programDayId,
      workoutReleaseId: _workoutReleaseIdForDay(programDayId),
      startedAt: startedAt.toUtc(),
      exercises: _scaleSnapshot(
        _applySubstitutions(snapshot, substituted),
        enrollmentId,
        startedAt,
      ),
    );
    _sessionsByClientId[clientSessionId] = session;

    return session.toStartResult(created: true);
  }

  /// `start_workout` step 8 and `start_free_workout` step 9: at most 50
  /// substitutions, each naming an item of [snapshot] and an exercise listed
  /// in that item's `exercise_alternatives` with a published release. Answers
  /// the published release each substituted item resolves to, keyed by
  /// workout item id, as the server's substitution map does.
  Map<String, ({String releaseId, String reason})> _checkSubstitutions(
    List<SessionExerciseSnapshot> snapshot,
    List<WorkoutSubstitution> substitutions,
  ) {
    if (substitutions.length > 50) {
      throw AzmFailure.code(
        AzmErrorCode.payloadTooLarge,
        details: <String, Object?>{
          'limit': 50,
          'received': substitutions.length,
        },
      );
    }
    final details = <String, ExerciseReleaseSummary>{
      for (final release in _detailRows('en')) release.id: release,
    };
    final resolved = <String, ({String releaseId, String reason})>{};
    for (var index = 0; index < substitutions.length; index++) {
      final substitution = substitutions[index];
      SessionExerciseSnapshot? row;
      for (final exercise in snapshot) {
        if (exercise.workoutItemId == substitution.workoutItemId) {
          row = exercise;
        }
      }
      String? releaseId;
      if (row != null) {
        for (final alternative
            in details[row.prescribedExerciseReleaseId]?.namedAlternatives ??
                const <ExerciseReleaseSummary>[]) {
          if (alternative.exerciseId == substitution.exerciseId) {
            releaseId = alternative.id;
          }
        }
      }
      if (releaseId == null) {
        throw AzmFailure.code(
          AzmErrorCode.substitutionInvalid,
          details: <String, Object?>{
            'index': index,
            'reason': row == null
                ? 'item_not_in_workout'
                : 'not_a_published_alternative',
          },
        );
      }
      resolved[substitution.workoutItemId] = (
        releaseId: releaseId,
        reason: substitution.reason,
      );
    }
    return resolved;
  }

  @override
  Future<StartWorkoutResult> startFreeWorkout({
    required String clientSessionId,
    required String workoutReleaseId,
    required DateTime startedAt,
    List<WorkoutSubstitution> substitutions = const <WorkoutSubstitution>[],
  }) async {
    await _gate(MockOperation.startFreeWorkout);

    // 2. Required parameters.
    if (clientSessionId.isEmpty || workoutReleaseId.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: <String, Object?>{'field': 'required_parameters'},
      );
    }

    // 3. Idempotent replay, whatever the status; a programme session or a
    // different release under this id is a mismatch.
    final existing = _sessionsByClientId[clientSessionId];
    if (existing != null) {
      if (existing.enrollmentId != null ||
          existing.workoutReleaseId != workoutReleaseId) {
        throw AzmFailure.code(
          AzmErrorCode.idempotencyPayloadMismatch,
          details: <String, Object?>{'existing_id': existing.sessionId},
        );
      }
      return existing.toStartResult(created: false);
    }

    // 4. Consents only (RFC-0003 answer 5): goal, level and training days are
    // not required. The onboarded fixture profile stands for a caller who
    // consented during onboarding.
    final consentedKinds = _consentedLegalDocumentVersionIds
        .map(_documentKindOfVersion)
        .whereType<String>()
        .toSet();
    if (!(_profile?.isOnboarded ?? false) &&
        !consentedKinds.containsAll(_requiredConsentKinds)) {
      throw AzmFailure.code(
        AzmErrorCode.onboardingIncomplete,
        details: const <String, Object?>{
          'missing': <String>['consents'],
        },
      );
    }
    // 1.3.0: "in force" — a withdrawn health notice counts as missing.
    _requireConsentsInForce();

    // 5. Availability, with the offline allowance: a start from before a
    // retirement or an unlisting still lands.
    final started = startedAt.toUtc();
    final listing = FreeWorkoutFixtures.listingOf(workoutReleaseId);
    final retiredAt = _freeReleaseRetiredAt[workoutReleaseId];
    final unlistedAt = _freeReleaseUnlistedAt[workoutReleaseId];
    final reason = listing == null
        ? 'not_found'
        : retiredAt != null && !started.isBefore(retiredAt)
        ? 'not_published'
        : unlistedAt != null && !started.isBefore(unlistedAt)
        ? 'not_listed'
        : null;
    if (reason != null) {
      throw AzmFailure.code(
        AzmErrorCode.releaseNotAvailable,
        details: <String, Object?>{
          'workout_release_id': workoutReleaseId,
          'reason': reason,
        },
      );
    }

    // 6. The listing's own entitlement, judged now on every call.
    final entitlementKey = listing!.$2;
    if (entitlementKey != null && !_holdsPremium) {
      throw AzmFailure.code(
        AzmErrorCode.entitlementRequired,
        details: <String, Object?>{
          'workout_id': listing.$1,
          'entitlement_key': entitlementKey,
        },
      );
    }

    // 7. One active session of either kind.
    final active = _activeSession;
    if (active != null) {
      throw AzmFailure.code(
        AzmErrorCode.sessionActiveExists,
        details: <String, Object?>{
          'session_id': active.sessionId,
          'client_session_id': active.clientSessionId,
        },
      );
    }

    // 8. Start window: [now - 14 days, now + 5 minutes].
    final now = _clock().toUtc();
    if (started.isBefore(now.subtract(const Duration(days: 14))) ||
        started.isAfter(now.add(const Duration(minutes: 5)))) {
      throw AzmFailure.code(
        AzmErrorCode.timestampOutOfRange,
        details: <String, Object?>{'field': 'p_started_at'},
      );
    }

    // 9. Substitutions, as for `start_workout`.
    final snapshot = _snapshotForRelease(workoutReleaseId);
    final substituted = _checkSubstitutions(snapshot, substitutions);

    // 10/11. Insert the session with no enrolment and no day. The snapshot is
    // the one a programme start of the same release produces, at level 0
    // (FB1-D02: a free session is never scaled).
    final session = _Session(
      sessionId: _syntheticId('5', _sessionsByClientId.length),
      clientSessionId: clientSessionId,
      enrollmentId: null,
      programDayId: null,
      workoutReleaseId: workoutReleaseId,
      startedAt: started,
      exercises: _applySubstitutions(snapshot, substituted),
    );
    _sessionsByClientId[clientSessionId] = session;

    return session.toStartResult(created: true);
  }

  @override
  Future<RecordSetLogsResult> recordSetLogs({
    required String clientSessionId,
    required List<SetLogInput> sets,
  }) async {
    await _gate(MockOperation.recordSetLogs);

    final session = _sessionsByClientId[clientSessionId];
    if (session == null) {
      throw AzmFailure.code(
        AzmErrorCode.sessionNotFound,
        details: <String, Object?>{'client_session_id': clientSessionId},
      );
    }

    // 3. Batch size.
    if (sets.isEmpty || sets.length > 200) {
      throw AzmFailure.code(
        AzmErrorCode.payloadTooLarge,
        details: <String, Object?>{'limit': 200, 'received': sets.length},
      );
    }

    // 3. Per-item validation, before any write; the batch is all or nothing.
    for (var index = 0; index < sets.length; index++) {
      final field = _invalidSetField(session, sets[index]);
      if (field != null) {
        throw AzmFailure.code(
          AzmErrorCode.setLogInvalid,
          details: <String, Object?>{'index': index, 'field': field},
        );
      }
      final performedAt = sets[index].performedAt.toUtc();
      if (performedAt.isBefore(
            session.startedAt.subtract(const Duration(minutes: 5)),
          ) ||
          performedAt.isAfter(
            _clock().toUtc().add(const Duration(minutes: 5)),
          )) {
        throw AzmFailure.code(
          AzmErrorCode.timestampOutOfRange,
          details: <String, Object?>{'field': 'performed_at', 'index': index},
        );
      }
    }

    // 4/5. Resolve outcomes against the stored logs.
    final outcomes = <SetLogResult>[];
    final pending = <String, SetLogInput>{};
    for (var index = 0; index < sets.length; index++) {
      final input = sets[index];
      final stored = session.setLogs[input.clientSetId];

      if (stored == null && session.status != WorkoutSessionStatus.active) {
        throw AzmFailure.code(
          AzmErrorCode.sessionNotActive,
          details: <String, Object?>{
            'session_id': session.sessionId,
            'status': session.status.name,
          },
        );
      }

      final slotHolder = session.slotOwner(input);
      if (slotHolder != null && slotHolder != input.clientSetId) {
        throw AzmFailure.code(
          AzmErrorCode.setSlotConflict,
          details: <String, Object?>{
            'index': index,
            'existing_client_set_id': slotHolder,
          },
        );
      }

      final SetLogOutcome outcome;
      if (stored == null) {
        outcome = SetLogOutcome.created;
      } else if (_sameSet(stored, input)) {
        outcome = SetLogOutcome.unchanged;
      } else if (session.status == WorkoutSessionStatus.active) {
        outcome = SetLogOutcome.updated;
      } else {
        throw AzmFailure.code(
          AzmErrorCode.sessionNotActive,
          details: <String, Object?>{
            'session_id': session.sessionId,
            'status': session.status.name,
          },
        );
      }

      pending[input.clientSetId] = input;
      outcomes.add(
        SetLogResult(
          clientSetId: input.clientSetId,
          setLogId: session.setLogIdFor(input.clientSetId),
          outcome: outcome,
        ),
      );
    }

    session.setLogs.addAll(pending);
    return RecordSetLogsResult(sessionId: session.sessionId, results: outcomes);
  }

  @override
  Future<CompleteWorkoutResult> completeWorkout({
    required String clientSessionId,
    required DateTime finishedAt,
    required int activeDurationSeconds,
  }) async {
    await _gate(MockOperation.completeWorkout);

    final session = _sessionsByClientId[clientSessionId];
    if (session == null) {
      throw AzmFailure.code(
        AzmErrorCode.sessionNotFound,
        details: <String, Object?>{'client_session_id': clientSessionId},
      );
    }

    // 3. A completion replay converges without a second write.
    if (session.status == WorkoutSessionStatus.completed) {
      return session.toCompleteResult(
        alreadyCompleted: true,
        enrollment: _enrollmentSummaryOf(session),
      );
    }

    // 4. 1.6.0: a partial session is ended like an abandoned one.
    if (session.status == WorkoutSessionStatus.abandoned ||
        session.status == WorkoutSessionStatus.partial) {
      throw AzmFailure.code(
        AzmErrorCode.sessionNotActive,
        details: <String, Object?>{
          'session_id': session.sessionId,
          'status': session.status.name,
        },
      );
    }

    final finished = finishedAt.toUtc();
    final now = _clock().toUtc();
    if (finished.isBefore(session.startedAt) ||
        finished.isAfter(now.add(const Duration(minutes: 5)))) {
      throw AzmFailure.code(
        AzmErrorCode.timestampOutOfRange,
        details: <String, Object?>{'field': 'p_finished_at'},
      );
    }

    final elapsed = finished.difference(session.startedAt);
    if (elapsed > const Duration(hours: 24)) {
      throw AzmFailure.code(
        AzmErrorCode.sessionDurationInvalid,
        details: <String, Object?>{'field': 'finished_at'},
      );
    }
    if (activeDurationSeconds < 0 ||
        activeDurationSeconds > 86400 ||
        activeDurationSeconds > elapsed.inSeconds + 60) {
      throw AzmFailure.code(
        AzmErrorCode.sessionDurationInvalid,
        details: <String, Object?>{'field': 'p_active_duration_seconds'},
      );
    }

    // 5a. 1.6.0 (D-057): no completed set, no completion; the session stays
    // active and is ended with `abandon_workout`. Behind
    // [refuseEmptyCompletions] (PRG1-D03): the app never sends such a
    // completion (D-033's local rule), but fixtures written before 1.6.0
    // seed history by completing set-less sessions.
    if (refuseEmptyCompletions && !session.hasCompletedSet) {
      throw AzmFailure.code(
        AzmErrorCode.sessionEmpty,
        details: <String, Object?>{'session_id': session.sessionId},
      );
    }

    session
      ..status = WorkoutSessionStatus.completed
      ..finishedAt = finished
      ..activeDurationSeconds = activeDurationSeconds;

    // 7. Every day of the release completed closes the enrollment.
    final enrollment = session.enrollmentId == null
        ? null
        : _enrollmentById(session.enrollmentId!);
    if (enrollment != null && enrollment.status == EnrollmentStatus.active) {
      final completedDays = _sessionsByClientId.values
          .where(
            (s) =>
                s.enrollmentId == enrollment.enrollmentId &&
                s.status == WorkoutSessionStatus.completed,
          )
          .map((s) => s.programDayId)
          .whereType<String>()
          .toSet();
      if (completedDays.containsAll(knownProgramDayIds)) {
        enrollment
          ..status = EnrollmentStatus.completed
          ..completedAt = now;
      }
    }

    return session.toCompleteResult(
      alreadyCompleted: false,
      enrollment: _enrollmentSummaryOf(session),
    );
  }

  @override
  Future<AbandonWorkoutResult> abandonWorkout({
    required String clientSessionId,
    required DateTime finishedAt,
    int? activeDurationSeconds,
  }) async {
    await _gate(MockOperation.abandonWorkout);
    lastAbandonActiveDurationSeconds = activeDurationSeconds;

    final session = _sessionsByClientId[clientSessionId];
    if (session == null) {
      throw AzmFailure.code(
        AzmErrorCode.sessionNotFound,
        details: <String, Object?>{'client_session_id': clientSessionId},
      );
    }

    // 3. 1.6.0: a replay answers the stored verdict, whatever it sends.
    if (session.status == WorkoutSessionStatus.abandoned ||
        session.status == WorkoutSessionStatus.partial) {
      return session.toAbandonResult(
        alreadyAbandoned: true,
        localDate: _localDateOf(session),
      );
    }

    if (session.status == WorkoutSessionStatus.completed) {
      throw AzmFailure.code(
        AzmErrorCode.sessionNotActive,
        details: <String, Object?>{
          'session_id': session.sessionId,
          'status': session.status.name,
        },
      );
    }

    final finished = finishedAt.toUtc();
    if (finished.isBefore(session.startedAt) ||
        finished.isAfter(_clock().toUtc().add(const Duration(minutes: 5)))) {
      throw AzmFailure.code(
        AzmErrorCode.timestampOutOfRange,
        details: <String, Object?>{'field': 'p_finished_at'},
      );
    }

    // 5. The 24-hour cap applies to abandon as well; `started_at + 24 h`
    // exactly is accepted (`rpc-workout-runtime.v1.md` 1.0.2, S14-D07,
    // `T-109`).
    final elapsed = finished.difference(session.startedAt);
    if (elapsed > const Duration(hours: 24)) {
      throw AzmFailure.code(
        AzmErrorCode.sessionDurationInvalid,
        details: <String, Object?>{'field': 'finished_at'},
      );
    }

    // 6–8. 1.6.0 (RFC-0010 §C.1): one completed set makes it partial, with
    // its active time (the elapsed time for the deprecated null form).
    if (session.hasCompletedSet) {
      final active = activeDurationSeconds;
      if (active != null &&
          (active < 0 || active > 86400 || active > elapsed.inSeconds + 60)) {
        throw AzmFailure.code(
          AzmErrorCode.sessionDurationInvalid,
          details: <String, Object?>{'field': 'active_duration_seconds'},
        );
      }
      session
        ..status = WorkoutSessionStatus.partial
        ..finishedAt = finished
        ..activeDurationSeconds = active ?? elapsed.inSeconds.clamp(0, 86400);
    } else {
      session
        ..status = WorkoutSessionStatus.abandoned
        ..finishedAt = finished;
    }

    return session.toAbandonResult(
      alreadyAbandoned: false,
      localDate: _localDateOf(session),
    );
  }

  /// rpc-workout-runtime 1.6.0 step 5a (`SESSION_EMPTY`): on, a completion
  /// with no completed set is refused as the server refuses it. Off by
  /// default until the fixtures that complete set-less sessions to seed
  /// history log a set first (PRG1-D03, PRG1-F02).
  bool refuseEmptyCompletions = false;

  /// The active seconds the last `abandon_workout` call sent (test seam).
  int? lastAbandonActiveDurationSeconds;

  String? _localDateOf(_Session session) =>
      session.isCounted && session.finishedAt != null
      ? _metricsIsoDate(_metricsLocalDate(session.finishedAt!))
      : null;

  @override
  Future<StartWorkoutResult> resumeWorkout({
    required String clientSessionId,
    required String sourceClientSessionId,
    required DateTime startedAt,
  }) async {
    await _gate(MockOperation.resumeWorkout);

    // 1. Required parameters.
    if (clientSessionId.isEmpty || sourceClientSessionId.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: <String, Object?>{'field': 'required_parameters'},
      );
    }

    final source = _sessionsByClientId[sourceClientSessionId];

    // 2. Replay: the same pair answers the stored session.
    final existing = _sessionsByClientId[clientSessionId];
    if (existing != null) {
      if (source == null || existing.resumesSessionId != source.sessionId) {
        throw AzmFailure.code(
          AzmErrorCode.idempotencyPayloadMismatch,
          details: <String, Object?>{'existing_id': existing.sessionId},
        );
      }
      return existing.toStartResult(
        created: false,
        resume: _resumeInfoOf(existing, source),
      );
    }

    // 3. Consents in force, as every start.
    _requireConsentsInForce();

    // 4. The source and the resumable rules.
    if (source == null) {
      throw AzmFailure.code(
        AzmErrorCode.sessionNotFound,
        details: <String, Object?>{'client_session_id': sourceClientSessionId},
      );
    }
    String? reason;
    if (source.status != WorkoutSessionStatus.partial) {
      reason = 'not_partial';
    } else if (_sessionsByClientId.values.any(
      (s) => s.resumesSessionId == source.sessionId,
    )) {
      reason = 'already_resumed';
    } else if (source.enrollmentId != null &&
        _enrollmentById(source.enrollmentId!)?.status !=
            EnrollmentStatus.active) {
      reason = 'enrollment_not_active';
    }
    if (reason != null) {
      throw AzmFailure.code(
        AzmErrorCode.sessionNotResumable,
        details: <String, Object?>{
          'session_id': source.sessionId,
          'reason': reason,
        },
      );
    }

    // 6. One active session of either kind; the start window.
    final active = _activeSession;
    if (active != null) {
      throw AzmFailure.code(
        AzmErrorCode.sessionActiveExists,
        details: <String, Object?>{
          'session_id': active.sessionId,
          'client_session_id': active.clientSessionId,
        },
      );
    }
    final started = startedAt.toUtc();
    final now = _clock().toUtc();
    if (started.isBefore(now.subtract(const Duration(days: 14))) ||
        started.isAfter(now.add(const Duration(minutes: 5)))) {
      throw AzmFailure.code(
        AzmErrorCode.timestampOutOfRange,
        details: <String, Object?>{'field': 'p_started_at'},
      );
    }

    // 7–8. The linked session with a copy of the source's snapshot (new
    // ids, no set log), starting after the source's done exercises, capped
    // at the last position (BEP2-D04).
    final progress = source.progress;
    final total = source.exercises.length;
    final next = total == 0
        ? 1
        : (progress.done + 1 > total ? total : progress.done + 1);
    final ordinal = _sessionsByClientId.length;
    final session =
        _Session(
            sessionId: _syntheticId('5', ordinal),
            clientSessionId: clientSessionId,
            enrollmentId: source.enrollmentId,
            programDayId: source.programDayId,
            workoutReleaseId: source.workoutReleaseId,
            startedAt: started,
            exercises: <SessionExerciseSnapshot>[
              for (final (index, row) in source.exercises.indexed)
                SessionExerciseSnapshot(
                  sessionExerciseId: _syntheticId('7', ordinal * 100 + index),
                  sortOrder: row.sortOrder,
                  workoutItemId: row.workoutItemId,
                  prescribedExerciseReleaseId: row.prescribedExerciseReleaseId,
                  exerciseReleaseId: row.exerciseReleaseId,
                  substitutionReason: row.substitutionReason,
                  prescription: row.prescription,
                ),
            ],
            customWorkoutId: source.customWorkoutId,
            customTitle: source.customTitle,
            customItems: source.customItems,
          )
          ..resumesSessionId = source.sessionId
          ..resumeFromSortOrder = next;
    _sessionsByClientId[clientSessionId] = session;
    return session.toStartResult(
      created: true,
      resume: _resumeInfoOf(session, source),
    );
  }

  ResumeInfo _resumeInfoOf(_Session resumption, _Session source) {
    final progress = source.progress;
    return ResumeInfo(
      sourceSessionId: source.sessionId,
      nextSortOrder: resumption.resumeFromSortOrder ?? 1,
      done: progress.done,
      total: progress.total,
      percent: progress.percent,
    );
  }

  // --- Onboarding write sequence --------------------------------------------
  //
  // Mirrors the trigger `private.validate_profile()` in
  // `docs/architecture/DATA_MODEL.md`: [completeOnboarding] is the only step
  // that validates, and it validates against whatever the earlier steps left
  // behind, in whatever order they were called.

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
  }) async {
    await _gate(MockOperation.upsertProfilePreferences);
    final current = _profile;
    _profile = Profile(
      userId: current?.userId ?? _fixtureProfile.userId,
      locale: locale,
      timezone: timezone,
      unitSystem: unitSystem,
      fitnessLevel: fitnessLevel,
      trainingDaysPerWeek: trainingDaysPerWeek,
      preferredSessionDurationSeconds: preferredSessionDurationSeconds,
      displayName: displayName ?? current?.displayName,
      onboardingCompletedAt: current?.onboardingCompletedAt,
      createdAt: current?.createdAt ?? _clock().toUtc(),
      updatedAt: _clock().toUtc(),
      weekStartsOn: weekStartsOn ?? current?.weekStartsOn ?? 1,
    );
  }

  @override
  Future<void> updateWeekStartsOn(int weekStartsOn) async {
    await _gate(MockOperation.updateWeekStartsOn);
    // `check (week_starts_on between 1 and 7)` answers `23514`.
    if (weekStartsOn < 1 || weekStartsOn > 7) {
      throw const AzmFailure(
        kind: AzmErrorKind.validation,
        sqlState: '23514',
        httpStatus: 400,
      );
    }
    final current = _profile;
    // A PATCH of no row changes nothing (the caller has no profile yet).
    if (current == null) return;
    _profile = _copyProfile(current, weekStartsOn: weekStartsOn);
  }

  Profile _copyProfile(
    Profile profile, {
    int? weekStartsOn,
    DateTime? onboardingCompletedAt,
  }) => Profile(
    userId: profile.userId,
    locale: profile.locale,
    timezone: profile.timezone,
    unitSystem: profile.unitSystem,
    fitnessLevel: profile.fitnessLevel,
    trainingDaysPerWeek: profile.trainingDaysPerWeek,
    preferredSessionDurationSeconds: profile.preferredSessionDurationSeconds,
    displayName: profile.displayName,
    onboardingCompletedAt:
        onboardingCompletedAt ?? profile.onboardingCompletedAt,
    createdAt: profile.createdAt,
    updatedAt: _clock().toUtc(),
    weekStartsOn: weekStartsOn ?? profile.weekStartsOn,
  );

  @override
  Future<void> replaceUserGoals(List<String> goalIds) async {
    await _gate(MockOperation.replaceUserGoals);
    _userGoalIds
      ..clear()
      ..addAll(goalIds);
  }

  @override
  Future<void> replaceUserEquipment(List<String> equipmentIds) async {
    await _gate(MockOperation.replaceUserEquipment);
    _userEquipmentIds
      ..clear()
      ..addAll(equipmentIds);
  }

  @override
  Future<void> insertConsents(List<String> legalDocumentVersionIds) async {
    await _gate(MockOperation.insertConsents);
    for (final id in legalDocumentVersionIds) {
      if (!_currentLegalDocumentVersionIds.contains(id)) {
        throw AzmFailure.code(
          AzmErrorCode.consentVersionNotCurrent,
          details: <String, Object?>{'legal_document_version_id': id},
        );
      }
    }
    _consentedLegalDocumentVersionIds.addAll(legalDocumentVersionIds);
  }

  /// How many accounts [deleteMyAccount] deleted. Test-only.
  int deletedAccounts = 0;

  /// `delete_my_account` (`rpc-account.v1.md`): the account and every row
  /// it owns go, as the cascades do, and the session ends. Without a session
  /// the server would answer `AUTH_REQUIRED`, which [AzmBackend.deleteMyAccount]
  /// reports as already deleted, so this returns normally.
  @override
  Future<void> deleteMyAccount() async {
    await _gate(MockOperation.deleteMyAccount);
    final key = _sessionKey;
    if (key == null) return;
    _accounts.remove(key);
    _profile = _notOnboardedProfile;
    _userGoalIds.clear();
    _userEquipmentIds.clear();
    _consentedLegalDocumentVersionIds.clear();
    _enrollmentsByClientId.clear();
    _sessionsByClientId.clear();
    _feedbackBySessionId.clear();
    _clearDataRightsState();
    premiumGrants = <PremiumGrant>[];
    deletedAccounts++;
    _sessionKey = null;
    _recoveryKey = null;
    _emit(const AuthEvent(AuthEventKind.signedOut, hasSession: false));
  }

  // --- Data-subject rights (rpc-account 1.1.0, RFC-0005) --------------------
  //
  // The onboarded fixture profile stands for a caller who accepted all four
  // documents at onboarding; only the health notice can change afterwards.

  /// The `user_consent_changes` rows of the health notice grant, oldest
  /// first.
  final List<_ConsentChangeRow> _healthNoticeChanges = <_ConsentChangeRow>[];

  /// `change_consent` answers by `client_change_id`, for replays.
  final Map<String, ConsentChangeResult> _consentChangeReplies =
      <String, ConsentChangeResult>{};

  /// `private.data_export_requests`: request time by `client_request_id`.
  final Map<String, DateTime> _exportRequests = <String, DateTime>{};

  /// Every `change_consent` call, valid or not, in order. Test-only.
  final List<Map<String, String>> consentChangeCalls = <Map<String, String>>[];

  /// Every `export_my_data` request id, replays and pages included.
  /// Test-only.
  final List<String> exportCalls = <String>[];

  /// Every `export_my_data` call with its sections and cursor, in order.
  /// Test-only: proves the paging and the reused request id.
  final List<MockExportPageCall> exportPageCalls = <MockExportPageCall>[];

  /// `export_session_page_size` (data-export 1.1.0: 100).
  static const int exportSessionPageSize = 100;

  /// Synthetic `workout_sessions` export rows from [seedExportSessions].
  final List<Map<String, Object?>> _seededExportSessions =
      <Map<String, Object?>>[];

  /// Forced failures by 1-based session page: page 1 is the first call.
  final Map<int, List<AzmFailure>> _exportPageFailures =
      <int, List<AzmFailure>>{};

  /// Adds [count] completed sessions (one exercise, three set logs each) to
  /// the export only, a day apart from [from]. Test-only: a large account
  /// without running [count] workouts. [destroyTrainingRecords] removes them.
  void seedExportSessions(int count, {DateTime? from}) {
    final start = (from ?? DateTime.utc(2024)).toUtc();
    final offset = _seededExportSessions.length;
    for (var i = offset; i < offset + count; i++) {
      final id = '00000000-0000-4000-8000-${_twelveDigits(i + 1)}';
      final startedAt = start.add(Duration(days: i));
      _seededExportSessions.add(<String, Object?>{
        'id': id,
        'client_session_id': '10000000-0000-4000-8000-${_twelveDigits(i + 1)}',
        'enrollment_id': null,
        'program_day_id': null,
        'status': 'completed',
        'started_at': startedAt.toIso8601String(),
        'finished_at': startedAt
            .add(const Duration(minutes: 20))
            .toIso8601String(),
        'active_duration_seconds': 1100,
        'workout_title': null,
        'feedback': null,
        'exercises': <Map<String, Object?>>[
          <String, Object?>{
            'id': '20000000-0000-4000-8000-${_twelveDigits(i + 1)}',
            'sort_order': 1,
            'set_logs': <Map<String, Object?>>[
              for (var set = 1; set <= 3; set++)
                <String, Object?>{
                  'client_set_id': '$id-$set',
                  'round_number': 1,
                  'set_number': set,
                  'reps': 10,
                },
            ],
          },
        ],
      });
    }
  }

  /// Makes the call that answers session page [page] (1-based; page 1 is the
  /// first call of an export) fail with [failure], [times] times in a row.
  void failExportPage(int page, AzmFailure failure, {int times = 1}) {
    _exportPageFailures[page] = <AzmFailure>[
      for (var i = 0; i < times; i++) failure,
    ];
  }

  /// RFC-0010 §E.2: when set, `start_workout` refuses a day after the
  /// frontier with `PROGRAM_DAY_LOCKED`, as the server does. Off by
  /// default: many fixture flows start the richer day 2 directly, and the
  /// client never offers a locked day (PRG2's tests turn it on).
  bool enforceSequentialUnlock = false;

  /// How many times `delete_training_history` ran. Test-only.
  int trainingHistoryDeletions = 0;

  /// Every `reset_progress` request id, in call order (retries included).
  /// Test-only.
  final List<String> progressResetCalls = <String>[];

  /// `private.progress_resets`: the cutoff recorded per request id.
  final Map<String, DateTime> _progressResets = <String, DateTime>{};

  static const Duration _dataRightsWindow = Duration(hours: 24);
  static const int _exportLimit = 3;
  static const int _consentChangeLimit = 20;

  void _clearDataRightsState() {
    _healthNoticeChanges.clear();
    _consentChangeReplies.clear();
    _exportRequests.clear();
    _seededExportSessions.clear();
    _exportPageFailures.clear();
    _progressResets.clear();
  }

  bool get _healthNoticeInForce =>
      _healthNoticeChanges.isEmpty ||
      _healthNoticeChanges.last.change == ConsentChangeKind.renewed;

  /// Whether the "server" holds a consent change that withdrew the health
  /// notice and was not renewed. Test-only.
  bool get healthNoticeWithdrawn => !_healthNoticeInForce;

  void _requireConsentsInForce() {
    if (_healthNoticeInForce) return;
    throw AzmFailure.code(
      AzmErrorCode.onboardingIncomplete,
      details: const <String, Object?>{
        'missing': <String>['consents'],
      },
    );
  }

  /// The grants the caller holds, as the consent status read returns them:
  /// all four for the onboarded fixture (accepted at onboarding), otherwise
  /// one per recorded consent.
  List<ConsentGrant> _consentGrants() {
    final profile = _profile;
    final locale = profile?.locale ?? 'ar';
    final versions = ContractFixtures.decodeList(
      locale == 'en'
          ? ContractFixtures.legalDocumentsEnglishJson
          : ContractFixtures.legalDocumentsArabicJson,
    );
    final acceptedAt =
        profile?.onboardingCompletedAt ?? profile?.createdAt ?? _clock();
    final onboarded = profile?.isOnboarded ?? false;
    return <ConsentGrant>[
      for (final row in versions)
        if (onboarded ||
            _consentedLegalDocumentVersionIds.contains(row['id']) ||
            _consentedLegalDocumentVersionIds.any(
              (id) => _documentKindOfVersion(id) == row['document_kind'],
            ))
          ConsentGrant(
            id: 'c0ae0000-0000-4000-8000-${(row['id'] as String).substring(24)}',
            documentKind: LegalDocumentKind.fromWire(
              row['document_kind'] as String,
            ),
            locale: row['locale'] as String,
            versionLabel: row['version_label'] as String,
            isCurrentVersion: row['is_current'] as bool,
            acceptedAt: acceptedAt.toUtc(),
            changes: row['document_kind'] == 'health_notice'
                ? <ConsentChange>[
                    for (final change in _healthNoticeChanges.reversed)
                      ConsentChange(
                        change: change.change,
                        sequenceNumber: change.sequenceNumber,
                        changedAt: change.changedAt,
                      ),
                  ]
                : const <ConsentChange>[],
          ),
    ];
  }

  @override
  Future<List<ConsentGrant>> fetchConsentStatus() async {
    await _gate(MockOperation.fetchConsentStatus);
    return _consentGrants();
  }

  @override
  Future<ConsentChangeResult> changeHealthNoticeConsent({
    required String clientChangeId,
    required ConsentChangeKind change,
  }) async {
    consentChangeCalls.add(<String, String>{
      'client_change_id': clientChangeId,
      'change': change.wireName,
    });
    await _gate(MockOperation.changeConsent);
    if (_sessionKey == null) throw AzmFailure.code(AzmErrorCode.authRequired);
    if (clientChangeId.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: const <String, Object?>{'field': 'p_client_change_id'},
      );
    }

    // 4. Replay.
    final replay = _consentChangeReplies[clientChangeId];
    if (replay != null) {
      if (replay.change != change) {
        throw AzmFailure.code(
          AzmErrorCode.idempotencyPayloadMismatch,
          details: <String, Object?>{'existing_id': replay.changeId},
        );
      }
      return ConsentChangeResult(
        clientChangeId: clientChangeId,
        change: change,
        created: false,
        changeId: replay.changeId,
        changedAt: replay.changedAt,
      );
    }

    // 6. State checks.
    final grantInForce = _healthNoticeInForce;
    if (change == ConsentChangeKind.withdrawn && !grantInForce) {
      throw AzmFailure.code(
        AzmErrorCode.consentStateInvalid,
        details: const <String, Object?>{
          'document_kind': 'health_notice',
          'reason': 'not_in_force',
        },
      );
    }
    if (change == ConsentChangeKind.renewed && grantInForce) {
      return ConsentChangeResult(
        clientChangeId: clientChangeId,
        change: change,
        created: false,
      );
    }

    // 7. The rate limit.
    final now = _clock().toUtc();
    final recent = _healthNoticeChanges
        .where((row) => now.difference(row.changedAt) < _dataRightsWindow)
        .toList();
    if (recent.length >= _consentChangeLimit) {
      final retryAfter =
          _dataRightsWindow - now.difference(recent.first.changedAt);
      throw AzmFailure.code(
        AzmErrorCode.rateLimited,
        details: <String, Object?>{'retry_after_seconds': retryAfter.inSeconds},
      );
    }

    // 8. Write.
    final row = _ConsentChangeRow(
      changeId:
          'cc000000-0000-4000-8000-${_twelveDigits(_healthNoticeChanges.length + 1)}',
      clientChangeId: clientChangeId,
      sequenceNumber: _healthNoticeChanges.length + 1,
      change: change,
      changedAt: now,
    );
    _healthNoticeChanges.add(row);
    final deleted = change == ConsentChangeKind.withdrawn
        ? _destroyTrainingRecords()
        : null;
    final result = ConsentChangeResult(
      clientChangeId: clientChangeId,
      change: change,
      created: true,
      changeId: row.changeId,
      changedAt: now,
      deleted: deleted,
    );
    _consentChangeReplies[clientChangeId] = result;
    return result;
  }

  static String _twelveDigits(int n) => n.toString().padLeft(12, '0');

  /// `private.destroy_training_records`: every session (an active one too),
  /// every enrolment with its adjustments, every body measurement.
  DeletedTrainingRecords _destroyTrainingRecords() {
    final counts = DeletedTrainingRecords(
      sessions: _sessionsByClientId.length + _seededExportSessions.length,
      enrollments: _enrollmentsByClientId.length,
      bodyMeasurements: _bodyMeasurements.length,
    );
    _bodyMeasurements.clear();
    _sessionsByClientId.clear();
    _seededExportSessions.clear();
    _enrollmentsByClientId.clear();
    _feedbackBySessionId.clear();
    _adjustments.clear();
    return counts;
  }

  // --- Body measurements (data-access 1.5.0, RFC-0007 §C.1) ----------------

  final List<_MockBodyRow> _bodyMeasurements = <_MockBodyRow>[];

  /// Every accepted upsert, `(local date, weight kg, height m)`. Test-only.
  final List<(DateTime, double?, double?)> bodyMeasurementWrites =
      <(DateTime, double?, double?)>[];

  /// The rows the "server" holds, oldest day first. Test-only.
  List<BodyMeasurementRow> get bodyMeasurementRows => <BodyMeasurementRow>[
    for (final row in _sortedBodyRows()) row.toRow(),
  ];

  List<_MockBodyRow> _sortedBodyRows() =>
      _bodyMeasurements.toList()
        ..sort((a, b) => a.localDate.compareTo(b.localDate));

  /// The two restrictive policies: no guest (ADR-0008 §2) on any command,
  /// and an in-force health notice for inserts and updates (1.4.0).
  /// Like the mock's other data reads, a call without a session key acts as
  /// the fixture user.
  void _requireBodyAccess({required bool write}) {
    // The SB3c policy reads an in-force `health_notice` grant of the
    // current version, exactly what the consent status read reduces to.
    final notice = ConsentOverview(_consentGrants()).recordingTraining;
    if (currentSessionIsGuest || (write && !notice)) {
      throw const AzmFailure(
        kind: AzmErrorKind.forbidden,
        sqlState: '42501',
        httpStatus: 403,
      );
    }
  }

  @override
  Future<List<BodyMeasurementRow>> fetchWeightMeasurements() async {
    await _gate(MockOperation.fetchWeightMeasurements);
    // Select under the guest policy answers no rows rather than an error.
    if (currentSessionIsGuest) return const <BodyMeasurementRow>[];
    return <BodyMeasurementRow>[
      for (final row in _sortedBodyRows())
        if (row.weightKg != null) row.toRow(),
    ];
  }

  @override
  Future<BodyMeasurementRow?> fetchLatestHeightMeasurement() async {
    await _gate(MockOperation.fetchLatestHeightMeasurement);
    if (currentSessionIsGuest) return null;
    final rows = _sortedBodyRows().where((row) => row.heightM != null);
    return rows.isEmpty ? null : rows.last.toRow();
  }

  @override
  Future<BodyMeasurementRow> upsertBodyMeasurement({
    required String clientMeasurementId,
    required DateTime measuredAt,
    double? weightKg,
    double? heightM,
  }) async {
    await _gate(MockOperation.upsertBodyMeasurement);
    _requireBodyAccess(write: true);
    // The trigger's bounds: not more than 10 minutes ahead, not before 2000.
    final at = measuredAt.toUtc();
    if (at.isAfter(_clock().toUtc().add(const Duration(minutes: 10))) ||
        at.isBefore(DateTime.utc(2000))) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: const <String, Object?>{'field': 'measured_at'},
      );
    }
    final day = _metricsLocalDate(at);
    final index = _bodyMeasurements.indexWhere((row) => row.localDate == day);
    // `on_conflict=user_id,local_date` with `columns` naming the one sent
    // value: a merge updates that value, the id and the instant only.
    final previous = index < 0 ? null : _bodyMeasurements[index];
    final row = _MockBodyRow(
      id:
          previous?.id ??
          'bm000000-0000-4000-8000-${_twelveDigits(++_bodyRowCounter)}',
      clientMeasurementId: clientMeasurementId,
      measuredAt: at,
      localDate: day,
      weightKg: weightKg ?? previous?.weightKg,
      heightM: heightM ?? previous?.heightM,
    );
    if (index < 0) {
      _bodyMeasurements.add(row);
    } else {
      _bodyMeasurements[index] = row;
    }
    bodyMeasurementWrites.add((day, weightKg, heightM));
    return row.toRow();
  }

  int _bodyRowCounter = 0;

  @override
  Future<DeletedTrainingRecords> deleteTrainingHistory() async {
    await _gate(MockOperation.deleteTrainingHistory);
    if (_sessionKey == null) throw AzmFailure.code(AzmErrorCode.authRequired);
    trainingHistoryDeletions++;
    return _destroyTrainingRecords();
  }

  /// `reset_progress` (rpc-account 1.2.0): the sessions and enrolments go;
  /// body measurements and every other row stay. A retry of the same
  /// request id answers zero counts with the first call's cutoff (the mock
  /// holds nothing older than a reset after it ran).
  @override
  Future<ProgressResetResult> resetProgress({
    required String clientRequestId,
  }) async {
    progressResetCalls.add(clientRequestId);
    await _gate(MockOperation.resetProgress);
    // Like the mock's data reads, a call without a session key acts as the
    // fixture user (the reset needs no account beyond `authenticated`).
    if (clientRequestId.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: const <String, Object?>{'field': 'p_client_request_id'},
      );
    }
    final known = _progressResets[clientRequestId];
    if (known != null) {
      return ProgressResetResult(enrollments: 0, sessions: 0, resetAt: known);
    }
    final resetAt = _clock().toUtc();
    _progressResets[clientRequestId] = resetAt;
    final result = ProgressResetResult(
      enrollments: _enrollmentsByClientId.length,
      sessions: _sessionsByClientId.length + _seededExportSessions.length,
      resetAt: resetAt,
    );
    _sessionsByClientId.clear();
    _seededExportSessions.clear();
    _enrollmentsByClientId.clear();
    _feedbackBySessionId.clear();
    _adjustments.clear();
    return result;
  }

  @override
  Future<DataExportPage> exportMyDataPage({
    required String clientRequestId,
    required List<String> sections,
    String? afterSessionId,
  }) async {
    exportCalls.add(clientRequestId);
    exportPageCalls.add(
      MockExportPageCall(
        requestId: clientRequestId,
        sections: List<String>.unmodifiable(sections),
        afterSessionId: afterSessionId,
      ),
    );
    await _gate(MockOperation.exportMyData);
    if (_sessionKey == null) throw AzmFailure.code(AzmErrorCode.authRequired);
    if (clientRequestId.isEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: const <String, Object?>{'field': 'p_client_request_id'},
      );
    }
    // data-export 1.1.0 refusals: none takes a slot.
    if (sections.isEmpty ||
        sections.any((section) => !dataExportSections.contains(section))) {
      throw AzmFailure.code(
        AzmErrorCode.invalidArgument,
        details: const <String, Object?>{'field': 'p_sections'},
      );
    }
    final pagesSessions = sections.contains(dataExportSessionsSection);
    final now = _clock().toUtc();
    final document = _exportDocument(now);
    final sessions = document[dataExportSessionsSection]! as List<Object?>;
    var from = 0;
    if (afterSessionId != null) {
      final index = pagesSessions
          ? sessions.indexWhere(
              (row) => (row! as Map<String, Object?>)['id'] == afterSessionId,
            )
          : -1;
      if (index < 0) {
        throw AzmFailure.code(
          AzmErrorCode.invalidArgument,
          details: const <String, Object?>{'field': 'p_after_session_id'},
        );
      }
      from = index + 1;
    }
    if (pagesSessions) {
      final page = from ~/ exportSessionPageSize + 1;
      final failures = _exportPageFailures[page];
      if (failures != null && failures.isNotEmpty) {
        throw failures.removeAt(0);
      }
    }
    // 2. Older request rows leave the window.
    _exportRequests.removeWhere(
      (_, at) => now.difference(at) >= _dataRightsWindow,
    );
    // 3. A replay uses no slot.
    if (!_exportRequests.containsKey(clientRequestId)) {
      if (_exportRequests.length >= _exportLimit) {
        final oldest = _exportRequests.values.reduce(
          (a, b) => a.isBefore(b) ? a : b,
        );
        final retryAfter = _dataRightsWindow - now.difference(oldest);
        throw AzmFailure.code(
          AzmErrorCode.rateLimited,
          details: <String, Object?>{
            'retry_after_seconds': retryAfter.inSeconds,
          },
        );
      }
      _exportRequests[clientRequestId] = now;
    }
    // `export_requests` includes this request, so it is read after the slot.
    final body = <String, Object?>{
      for (final key in const <String>[
        'format',
        'format_version',
        'generated_at',
        'user_id',
        'locale',
      ])
        key: document[key],
      for (final section in dataExportSections)
        if (sections.contains(section))
          section: section == 'export_requests'
              ? _exportRequestRows()
              : document[section],
    };
    String? next;
    if (pagesSessions) {
      final to = from + exportSessionPageSize;
      final page = sessions.sublist(
        from,
        to < sessions.length ? to : sessions.length,
      );
      body[dataExportSessionsSection] = page;
      if (to < sessions.length) {
        next = (page.last! as Map<String, Object?>)['id']! as String;
      }
    }
    return DataExportPage(body: body, nextAfterSessionId: next);
  }

  List<Map<String, Object?>> _exportRequestRows() => <Map<String, Object?>>[
    for (final entry in _exportRequests.entries)
      <String, Object?>{
        'client_request_id': entry.key,
        'requested_at': entry.value.toIso8601String(),
      },
  ];

  /// The whole `data-export.v1.md` document built from the mock's state,
  /// which [exportMyDataPage] answers in sections and session pages. The
  /// mock does not hold every column the server has; the sections, keys and
  /// units the client reads are the contract's.
  Map<String, Object?> _exportDocument(DateTime now) {
    final profile = _profile;
    final locale = profile?.locale ?? 'ar';
    final userId = profile?.userId ?? _fixtureProfile.userId;
    final account = _sessionKey == null ? null : _accounts[_sessionKey];
    final sessions = _sessionsByClientId.values.toList();
    return <String, Object?>{
      'format': 'azm-data-export',
      'format_version': 1,
      'generated_at': now.toIso8601String(),
      'user_id': userId,
      'locale': locale,
      'account': <String, Object?>{
        'id': userId,
        'email': account?.email,
        'is_anonymous': account == null,
        'created_at': (profile?.createdAt ?? now).toUtc().toIso8601String(),
        'last_sign_in_at': now.toIso8601String(),
        'providers': <String>[if (account != null) 'email'],
      },
      'profile': profile?.toJson(),
      'goals': <Map<String, Object?>>[
        for (final id in _userGoalIds)
          <String, Object?>{'code': id, 'name': id, 'created_at': null},
      ],
      'equipment': <Map<String, Object?>>[
        for (final id in _userEquipmentIds)
          <String, Object?>{'code': id, 'name': id, 'created_at': null},
      ],
      'consents': <Map<String, Object?>>[
        for (final grant in _consentGrants())
          <String, Object?>{
            'consent_id': grant.id,
            'document_kind': grant.documentKind.wireName,
            'locale': grant.locale,
            'version_label': grant.versionLabel,
            'content_sha256': null,
            'source_url': null,
            'accepted_at': grant.acceptedAt.toIso8601String(),
            'is_current_version': grant.isCurrentVersion,
            'in_force': grant.inForce,
            'changes': <Map<String, Object?>>[
              for (final change in grant.changes.reversed)
                <String, Object?>{
                  'change': change.change.wireName,
                  'sequence_number': change.sequenceNumber,
                  'changed_at': change.changedAt.toIso8601String(),
                },
            ],
          },
      ],
      // data-export 1.2.0: every column, `local_date` included.
      'body_measurements': <Map<String, Object?>>[
        for (final row in _bodyMeasurements)
          <String, Object?>{
            'id': row.id,
            'client_measurement_id': row.clientMeasurementId,
            'measured_at': row.measuredAt.toIso8601String(),
            'local_date': _metricsIsoDate(row.localDate),
            'weight_kg': row.weightKg,
            'height_m': row.heightM,
            'waist_m': null,
            'body_fat_percent': null,
          },
      ],
      'entitlements': <Map<String, Object?>>[
        for (final grant in premiumGrants)
          <String, Object?>{
            'entitlement_key': 'premium',
            'source_type': grant.sourceType,
            'valid_from': grant.validFrom.toUtc().toIso8601String(),
            'valid_until': grant.validUntil?.toUtc().toIso8601String(),
            'revoked_at': null,
            'revoke_reason': null,
          },
      ],
      'enrollments': <Map<String, Object?>>[
        for (final enrollment in _enrollmentsByClientId.values)
          <String, Object?>{
            'id': enrollment.enrollmentId,
            'client_enrollment_id': enrollment.clientEnrollmentId,
            'program_release_id': enrollment.programReleaseId,
            'status': enrollment.status.name,
            'started_on': enrollment.startedOn,
            'adjustments': const <Object?>[],
          },
      ],
      // The file's order: `started_at`, then `id`.
      'workout_sessions': <Map<String, Object?>>[
        ..._seededExportSessions,
        for (final session in sessions)
          <String, Object?>{
            'id': session.sessionId,
            'client_session_id': session.clientSessionId,
            'enrollment_id': session.enrollmentId,
            'program_day_id': session.programDayId,
            'status': session.status.name,
            'started_at': session.startedAt.toUtc().toIso8601String(),
            'finished_at': session.finishedAt?.toUtc().toIso8601String(),
            'active_duration_seconds': session.activeDurationSeconds,
            // data-export 1.3.0: a custom session names its definition and
            // its title; `workout_key` is null.
            'custom_workout_id': session.customWorkoutId,
            'custom_title': session.customTitle,
            'workout_title': session.customTitle,
            'feedback': null,
            'exercises': <Map<String, Object?>>[
              for (final exercise in session.exercises)
                <String, Object?>{
                  'id': exercise.sessionExerciseId,
                  'sort_order': exercise.sortOrder,
                  'set_logs': <Map<String, Object?>>[
                    for (final log in session.setLogs.values)
                      if (log.sessionExerciseId == exercise.sessionExerciseId)
                        <String, Object?>{
                          'client_set_id': log.clientSetId,
                          'round_number': log.roundNumber,
                          'set_number': log.setNumber,
                        },
                  ],
                },
            ],
          },
      ]..sort(_byStartThenId),
      'export_requests': _exportRequestRows(),
      // data-export 1.3.0: the definitions, newest first, items by order;
      // the exercise key and name from the library in the export locale.
      'custom_workouts': <Map<String, Object?>>[
        for (final workout
            in _customWorkouts.values.toList()
              ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)))
          <String, Object?>{
            'id': workout.id,
            'name': workout.name,
            'rest_seconds': workout.restSeconds,
            'revision': workout.revision,
            'created_at': workout.updatedAt.toUtc().toIso8601String(),
            'updated_at': workout.updatedAt.toUtc().toIso8601String(),
            'items': <Map<String, Object?>>[
              for (final item in workout.items)
                <String, Object?>{
                  'sort_order': item.sortOrder,
                  'exercise_key': _customLibraryRow(
                    locale,
                    item.exerciseId,
                  )?.slug,
                  'exercise_name': _customLibraryRow(
                    locale,
                    item.exerciseId,
                  )?.release.displayName,
                  'target_kind': customTargetKindToWire(item.targetKind),
                  'target_value': item.targetValue,
                },
            ],
          },
      ],
    };
  }

  static int _byStartThenId(Map<String, Object?> a, Map<String, Object?> b) {
    final byStart = DateTime.parse(a['started_at']! as String)
        .compareTo(DateTime.parse(b['started_at']! as String));
    if (byStart != 0) return byStart;
    return (a['id']! as String).compareTo(b['id']! as String);
  }

  @override
  Future<Profile> completeOnboarding() async {
    await _gate(MockOperation.completeOnboarding);

    final profile = _profile;
    final missingOnboarding = <String>[
      if (profile?.fitnessLevel == null) 'fitness_level',
      if (profile?.trainingDaysPerWeek == null) 'training_days_per_week',
      if (_userGoalIds.isEmpty) 'goal',
    ];
    if (missingOnboarding.isNotEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.onboardingIncomplete,
        details: <String, Object?>{'missing': missingOnboarding},
      );
    }

    final consentedKinds = _consentedLegalDocumentVersionIds
        .map(_documentKindOfVersion)
        .whereType<String>()
        .toSet();
    const requiredKinds = <String>{
      'terms',
      'privacy',
      'health_notice',
      'age_eligibility',
    };
    final missingKinds = requiredKinds.difference(consentedKinds).toList();
    if (missingKinds.isNotEmpty) {
      throw AzmFailure.code(
        AzmErrorCode.consentsMissing,
        details: <String, Object?>{'missing_kinds': missingKinds},
      );
    }

    _profile = _copyProfile(profile!, onboardingCompletedAt: _clock().toUtc());
    return _profile!;
  }

  static String? _documentKindOfVersion(String legalDocumentVersionId) {
    for (final json in <String>[
      ContractFixtures.legalDocumentsArabicJson,
      ContractFixtures.legalDocumentsEnglishJson,
    ]) {
      for (final row in ContractFixtures.decodeList(json)) {
        if (row['id'] == legalDocumentVersionId) {
          return row['document_kind'] as String;
        }
      }
    }
    return null;
  }

  // --- Fixture-derived reference data --------------------------------------

  /// Program day ids of the fixture release, in schedule order.
  static const Set<String> knownProgramDayIds = <String>{
    'd1000000-0000-4000-8000-000000000001',
    'd1000000-0000-4000-8000-000000000002',
  };

  // --- Internals -----------------------------------------------------------

  _Enrollment? get _activeEnrollment {
    for (final enrollment in _enrollmentsByClientId.values) {
      if (enrollment.status == EnrollmentStatus.active) return enrollment;
    }
    return null;
  }

  _Enrollment? _enrollmentById(String enrollmentId) {
    for (final enrollment in _enrollmentsByClientId.values) {
      if (enrollment.enrollmentId == enrollmentId) return enrollment;
    }
    return null;
  }

  _Session? get _activeSession {
    for (final session in _sessionsByClientId.values) {
      if (session.status == WorkoutSessionStatus.active) return session;
    }
    return null;
  }

  _Session? _activeSessionFor(String enrollmentId) {
    for (final session in _sessionsByClientId.values) {
      if (session.enrollmentId == enrollmentId &&
          session.status == WorkoutSessionStatus.active) {
        return session;
      }
    }
    return null;
  }

  /// `"enrollment": null` for a free session (rpc-workout-runtime 1.1.0).
  EnrollmentStateSummary? _enrollmentSummaryOf(_Session session) {
    final enrollmentId = session.enrollmentId;
    return enrollmentId == null ? null : _enrollmentSummary(enrollmentId);
  }

  EnrollmentStateSummary _enrollmentSummary(String enrollmentId) {
    final enrollment = _enrollmentById(enrollmentId);
    return EnrollmentStateSummary(
      enrollmentId: enrollmentId,
      status: enrollment?.status ?? EnrollmentStatus.active,
      completedAt: enrollment?.completedAt,
    );
  }

  static List<SessionExerciseSnapshot> _snapshotFixture() {
    final fixture = StartWorkoutResult.fromJson(
      ContractFixtures.decode(ContractFixtures.startWorkoutJson),
    );
    return fixture.exercises;
  }

  /// Day 1 returns the contract's `start_workout` snapshot verbatim. Every
  /// other day snapshots its workout release the way step 9 of the RPC does:
  /// one `session_exercises` row per item, ordered by block then item, with
  /// the prescription copied from the block and the item.
  List<SessionExerciseSnapshot> _snapshotForDay(String programDayId) =>
      _snapshotForRelease(_workoutReleaseIdForDay(programDayId));

  /// The snapshot of [workoutReleaseId], shared by both start RPCs as on the
  /// server (one helper, RFC-0003 step 10), so a free start of a release
  /// snapshots the same rows as a programme start of it.
  List<SessionExerciseSnapshot> _snapshotForRelease(String workoutReleaseId) {
    if (workoutReleaseId == workoutReleaseOneId) return _snapshotFixture();
    final release = _workoutRelease('en', workoutReleaseId);
    if (release == null) return _snapshotFixture();
    final rows = <SessionExerciseSnapshot>[];
    var sortOrder = 0;
    for (final block in release.orderedBlocks) {
      for (final item in block.orderedItems) {
        sortOrder++;
        rows.add(
          SessionExerciseSnapshot(
            sessionExerciseId: _syntheticId('f', 0x40 + sortOrder),
            sortOrder: sortOrder,
            workoutItemId: item.id,
            prescribedExerciseReleaseId: item.exerciseReleaseId,
            exerciseReleaseId: item.exerciseReleaseId,
            prescription: PrescriptionSnapshot(
              // rpc-workout-runtime 1.5.0 (CNT3a): every new catalog
              // snapshot is version 3, carrying the item's `per_side` and
              // `target_rpe`; the mock never scales, so no `adjustment` key.
              snapshotVersion: 3,
              block: BlockSnapshot(
                sortOrder: block.sortOrder,
                kind: block.blockKind,
                rounds: block.rounds,
                restBetweenRoundsSeconds: block.restBetweenRoundsSeconds,
              ),
              item: ItemSnapshot(
                sortOrder: item.sortOrder,
                targetKind: item.targetKind,
                targetMin: item.targetMin,
                targetMax: item.targetMax,
                sets: item.sets,
                restSeconds: item.restSeconds,
                tempo: item.tempo,
                perSide: item.perSide,
                targetRpe: item.targetRpe,
              ),
            ),
          ),
        );
      }
    }
    return rows;
  }

  static List<SessionExerciseSnapshot> _applySubstitutions(
    List<SessionExerciseSnapshot> snapshot,
    Map<String, ({String releaseId, String reason})> substituted,
  ) {
    if (substituted.isEmpty) return snapshot;
    return snapshot.map((exercise) {
      final substitution = substituted[exercise.workoutItemId];
      if (substitution == null) return exercise;
      return SessionExerciseSnapshot(
        sessionExerciseId: exercise.sessionExerciseId,
        sortOrder: exercise.sortOrder,
        workoutItemId: exercise.workoutItemId,
        prescribedExerciseReleaseId: exercise.prescribedExerciseReleaseId,
        exerciseReleaseId: substitution.releaseId,
        substitutionReason: substitution.reason,
        prescription: exercise.prescription,
      );
    }).toList();
  }

  /// The two workout releases of the fixture program
  /// (`data-access.v1.md` 1.0.2 spelling).
  static const String workoutReleaseOneId =
      'b1000000-0000-4000-8000-000000000001';
  static const String workoutReleaseTwoId =
      'b1000000-0000-4000-8000-000000000002';

  static String _workoutReleaseIdForDay(String programDayId) {
    return programDayId == 'd1000000-0000-4000-8000-000000000002'
        ? workoutReleaseTwoId
        : workoutReleaseOneId;
  }

  String? _invalidSetField(_Session session, SetLogInput input) {
    if (input.clientSetId.isEmpty) return 'client_set_id';
    if (!session.exercises.any(
      (e) => e.sessionExerciseId == input.sessionExerciseId,
    )) {
      return 'session_exercise_id';
    }
    if (input.roundNumber < 1 || input.roundNumber > 50) return 'round_number';
    if (input.setNumber < 1 || input.setNumber > 99) return 'set_number';
    if (input.reps != null && (input.reps! < 0 || input.reps! > 1000)) {
      return 'reps';
    }
    if (input.durationSeconds != null &&
        (input.durationSeconds! < 0 || input.durationSeconds! > 86400)) {
      return 'duration_seconds';
    }
    if (input.distanceMetres != null &&
        (input.distanceMetres! < 0 || input.distanceMetres! > 100000)) {
      return 'distance_metres';
    }
    if (input.loadKg != null && (input.loadKg! < 0 || input.loadKg! > 1000)) {
      return 'load_kg';
    }
    if (input.rpe != null) {
      final rpe = input.rpe!.toDouble();
      if (rpe < 1.0 || rpe > 10.0 || (rpe * 2) % 1 != 0) return 'rpe';
    }
    // "a `completed` set with no value" is invalid.
    if (input.completionState == SetCompletionState.completed &&
        input.reps == null &&
        input.durationSeconds == null &&
        input.distanceMetres == null) {
      return 'reps';
    }
    return null;
  }

  static bool _sameSet(SetLogInput a, SetLogInput b) {
    return a.sessionExerciseId == b.sessionExerciseId &&
        a.roundNumber == b.roundNumber &&
        a.setNumber == b.setNumber &&
        a.completionState == b.completionState &&
        a.reps == b.reps &&
        a.durationSeconds == b.durationSeconds &&
        a.distanceMetres == b.distanceMetres &&
        a.loadKg == b.loadKg &&
        a.rpe == b.rpe &&
        a.performedAt.toUtc() == b.performedAt.toUtc();
  }

  static String _syntheticId(String prefix, int index) {
    final suffix = index.toRadixString(16).padLeft(4, '0');
    return '${prefix}0000000-0000-4000-8000-00000000$suffix';
  }

  Future<void> _gate(MockOperation operation) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    final forced = _forcedFailures.remove(operation);
    if (forced != null) throw forced;
  }

  Future<void> _gateAuth(MockAuthOperation operation) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    final forced = _forcedAuthFailures.remove(operation);
    if (forced != null) throw AuthFailure(forced);
  }

  void _openSession(String key, AuthEventKind kind) {
    _sessionKey = key;
    _emit(AuthEvent(kind, hasSession: true));
  }

  void _emit(AuthEvent event) {
    _lastAuthEvent = event;
    if (_authEvents.hasListener) _authEvents.add(event);
  }

  void _addError(AuthFailure failure) {
    if (_authEvents.hasListener) _authEvents.addError(failure);
  }

  static String _key(String email) => email.trim().toLowerCase();

  static bool _isValidEmail(String email) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim());

  String _nextToken(String purpose) {
    _tokenCounter++;
    return '${purpose}_${_tokenCounter}_${_clock().microsecondsSinceEpoch}';
  }

  _MockAccount? _accountByConfirmationToken(String token) {
    for (final account in _accounts.values) {
      if (account.confirmationToken == token) return account;
    }
    return null;
  }

  _MockAccount? _accountByPasswordResetToken(String token) {
    for (final account in _accounts.values) {
      if (account.passwordResetToken == token) return account;
    }
    return null;
  }
}

class _MockAccount {
  _MockAccount({required this.email, required this.password});

  final String email;
  String password;
  bool confirmed = false;

  /// The guest session this email was linked to (`updateUser(email)`), until
  /// its confirmation link is used. Confirming makes that guest permanent.
  String? linkedGuestKey;

  /// Created through Google: there is no password to sign in with.
  bool google = false;
  String? confirmationToken;
  String? passwordResetToken;
  DateTime? passwordResetExpiresAt;
}

class _Enrollment {
  _Enrollment({
    required this.enrollmentId,
    required this.clientEnrollmentId,
    required this.programReleaseId,
    required this.status,
    required this.startedOn,
  });

  final String enrollmentId;
  final String clientEnrollmentId;
  final String programReleaseId;
  final String startedOn;
  EnrollmentStatus status;
  DateTime? abandonedAt;
  DateTime? completedAt;

  /// `restarted_from_enrollment_id` (rpc-program-enrollment 1.2.0).
  String? restartedFromEnrollmentId;
}

class _Feedback {
  _Feedback({required this.sessionId, required this.createdAt});

  final String sessionId;
  final DateTime createdAt;
  String? feel;
  String? quitReason;
}

class _Adjustment {
  _Adjustment({
    required this.id,
    required this.clientAdjustmentId,
    required this.enrollmentId,
    required this.sequenceNumber,
    required this.level,
    required this.previousLevel,
    required this.source,
    required this.createdAt,
  });

  final String id;
  final String clientAdjustmentId;
  final String enrollmentId;
  final int sequenceNumber;
  final int level;
  final int previousLevel;
  final AdjustmentSource source;
  final DateTime createdAt;

  EnrollmentAdjustment toRow({bool? created}) => EnrollmentAdjustment(
    id: id,
    sequenceNumber: sequenceNumber,
    level: level,
    previousLevel: previousLevel,
    source: source,
    ruleVersion: PrescriptionAdjustmentRule.ruleVersion,
    createdAt: createdAt,
    created: created,
  );
}

class _Session {
  _Session({
    required this.sessionId,
    required this.clientSessionId,
    required this.enrollmentId,
    required this.programDayId,
    required this.workoutReleaseId,
    required this.startedAt,
    required this.exercises,
    this.customWorkoutId,
    this.customTitle,
    this.customItems,
  });

  final String sessionId;
  final String clientSessionId;

  /// Both null for a free session (RFC-0003), never only one.
  final String? enrollmentId;
  final String? programDayId;

  /// Null for a custom session (rpc-workout-runtime 1.4.0).
  final String? workoutReleaseId;
  final DateTime startedAt;
  final List<SessionExerciseSnapshot> exercises;
  final Map<String, SetLogInput> setLogs = <String, SetLogInput>{};

  /// A custom session (RFC-0008): the definition (null once deleted, `on
  /// delete set null`), the title at start and the items it was started
  /// with, which a replay compares.
  String? customWorkoutId;
  final String? customTitle;
  final List<CustomWorkoutStartItem>? customItems;

  WorkoutSessionStatus status = WorkoutSessionStatus.active;
  DateTime? finishedAt;
  int activeDurationSeconds = 0;

  /// rpc-workout-runtime 1.6.0: the partial session this one resumes and
  /// its first position.
  String? resumesSessionId;
  int? resumeFromSortOrder;

  /// Completed and (1.6.0) partial sessions carry a local day and count.
  bool get isCounted =>
      status == WorkoutSessionStatus.completed ||
      status == WorkoutSessionStatus.partial;

  /// D-057 / RFC-0010 §C.1: at least one `completed` set log.
  bool get hasCompletedSet => setLogs.values.any(
    (log) => log.completionState == SetCompletionState.completed,
  );

  /// The History embed: each snapshot row with its set-log count.
  List<SessionProgressRow> get progressRows => <SessionProgressRow>[
    for (final row in exercises)
      SessionProgressRow(
        sortOrder: row.sortOrder,
        logCount: setLogs.values
            .where((log) => log.sessionExerciseId == row.sessionExerciseId)
            .length,
      ),
  ];

  /// `private.session_progress` (RFC-0010 §C.4).
  SessionProgress get progress => SessionProgress.fromRows(
    progressRows,
    resumeFromSortOrder: resumeFromSortOrder,
  );

  AbandonWorkoutResult toAbandonResult({
    required bool alreadyAbandoned,
    required String? localDate,
  }) {
    final partial = status == WorkoutSessionStatus.partial;
    return AbandonWorkoutResult(
      sessionId: sessionId,
      status: status,
      finishedAt: finishedAt!,
      alreadyAbandoned: alreadyAbandoned,
      finishedLocalDate: partial ? localDate : null,
      activeDurationSeconds: partial ? activeDurationSeconds : null,
      progress: progress,
    );
  }

  /// The `client_set_id` currently holding an
  /// `(session_exercise_id, round_number, set_number)` slot, if any.
  String? slotOwner(SetLogInput input) {
    for (final entry in setLogs.entries) {
      final stored = entry.value;
      if (stored.sessionExerciseId == input.sessionExerciseId &&
          stored.roundNumber == input.roundNumber &&
          stored.setNumber == input.setNumber) {
        return entry.key;
      }
    }
    return null;
  }

  String setLogIdFor(String clientSetId) {
    final index = setLogs.keys.toList().indexOf(clientSetId);
    final ordinal = index >= 0 ? index : setLogs.length;
    return '9b000000-0000-4000-8000-0000000000${(0x51 + ordinal).toRadixString(16)}';
  }

  StartWorkoutResult toStartResult({
    required bool created,
    ResumeInfo? resume,
  }) {
    return StartWorkoutResult(
      sessionId: sessionId,
      clientSessionId: clientSessionId,
      enrollmentId: enrollmentId,
      programDayId: programDayId,
      workoutReleaseId: workoutReleaseId,
      status: status,
      startedAt: startedAt,
      created: created,
      exercises: exercises,
      customWorkoutId: customWorkoutId,
      customTitle: customTitle,
      resume: resume,
    );
  }

  CompleteWorkoutResult toCompleteResult({
    required bool alreadyCompleted,
    required EnrollmentStateSummary? enrollment,
  }) {
    final finished = finishedAt ?? startedAt;
    var completedSets = 0;
    var skippedSets = 0;
    var totalReps = 0;
    num totalVolumeKg = 0;
    var totalDurationSeconds = 0;

    for (final log in setLogs.values) {
      if (log.completionState == SetCompletionState.skipped) {
        skippedSets++;
        continue;
      }
      completedSets++;
      totalReps += log.reps ?? 0;
      totalDurationSeconds += log.durationSeconds ?? 0;
      if (log.loadKg != null && log.reps != null) {
        totalVolumeKg += log.loadKg! * log.reps!;
      }
    }

    return CompleteWorkoutResult(
      sessionId: sessionId,
      clientSessionId: clientSessionId,
      status: WorkoutSessionStatus.completed,
      startedAt: startedAt,
      finishedAt: finished,
      // `finished_at` rendered in the profile timezone. The fixture profile is
      // Asia/Riyadh (UTC+3) and the mock has no timezone database, so the
      // offset is applied directly.
      finishedLocalDate: finished
          .add(const Duration(hours: 3))
          .toIso8601String()
          .substring(0, 10),
      activeDurationSeconds: activeDurationSeconds,
      alreadyCompleted: alreadyCompleted,
      totals: WorkoutTotals(
        completedSets: completedSets,
        skippedSets: skippedSets,
        totalReps: totalReps,
        totalVolumeKg: totalVolumeKg,
        totalDurationSeconds: totalDurationSeconds,
      ),
      enrollment: enrollment,
    );
  }
}

class _ConsentChangeRow {
  const _ConsentChangeRow({
    required this.changeId,
    required this.clientChangeId,
    required this.sequenceNumber,
    required this.change,
    required this.changedAt,
  });

  final String changeId;
  final String clientChangeId;
  final int sequenceNumber;
  final ConsentChangeKind change;
  final DateTime changedAt;
}

/// One `export_my_data` call the mock received (test-only).
class MockExportPageCall {
  const MockExportPageCall({
    required this.requestId,
    required this.sections,
    this.afterSessionId,
  });

  final String requestId;
  final List<String> sections;
  final String? afterSessionId;
}

/// One `body_measurements` row of the mock.
class _MockBodyRow {
  const _MockBodyRow({
    required this.id,
    required this.clientMeasurementId,
    required this.measuredAt,
    required this.localDate,
    this.weightKg,
    this.heightM,
  });

  final String id;
  final String clientMeasurementId;
  final DateTime measuredAt;
  final DateTime localDate;
  final double? weightKg;
  final double? heightM;

  BodyMeasurementRow toRow() => BodyMeasurementRow(
    id: id,
    localDate: localDate,
    measuredAt: measuredAt,
    weightKg: weightKg,
    heightM: heightM,
  );
}
