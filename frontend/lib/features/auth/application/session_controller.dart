import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/state/app_providers.dart';
import '../../../core/backend/azm_backend.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/models/legal_document.dart';
import '../../../core/models/profile.dart';
import '../../workout/application/active_workout_controller.dart';
import '../data/google_identity_source.dart';

/// Where the launch flow currently is (UI-01 in `docs/design/UI_CONTRACT.md`).
enum SessionStatus {
  /// Session restore has not finished. The launch screen is showing.
  restoring,

  /// No session. The catalog is not browsable signed out (D-015).
  signedOut,

  /// A session exists; [AppSession.profile] decides onboarding.
  signedIn,

  /// Session restore failed with a recoverable error.
  restoreFailed,
}

/// The app-wide session snapshot the router redirects on.
class AppSession {
  const AppSession({
    required this.status,
    this.profile,
    this.failure,
    this.isGuest = false,
  });

  const AppSession.restoring()
    : status = SessionStatus.restoring,
      profile = null,
      failure = null,
      isGuest = false;

  final SessionStatus status;
  final Profile? profile;
  final AzmFailure? failure;

  /// The session belongs to a guest, an anonymous Supabase user (D-029). It
  /// owns its rows like any account; it is asked to save its progress after
  /// a completed workout (ADR-0008 §1).
  final bool isGuest;

  bool get isSignedIn => status == SessionStatus.signedIn;

  /// Onboarding is complete only when the server stamped
  /// `onboarding_completed_at`; the client never infers it.
  bool get isOnboarded => profile?.isOnboarded ?? false;

  AppSession copyWith({
    SessionStatus? status,
    Profile? profile,
    AzmFailure? failure,
    bool clearProfile = false,
    bool clearFailure = false,
    bool? isGuest,
  }) {
    return AppSession(
      status: status ?? this.status,
      profile: clearProfile ? null : (profile ?? this.profile),
      failure: clearFailure ? null : (failure ?? this.failure),
      isGuest: isGuest ?? this.isGuest,
    );
  }
}

/// Owns session restore and sign-in/sign-out for the shell.
class SessionController extends Notifier<AppSession> {
  @override
  AppSession build() => const AppSession.restoring();

  AzmBackend get _backend => ref.read(backendProvider);

  /// Restore whatever session exists and load the profile behind it.
  ///
  /// [signedIn] forces the answer; without it the backend decides. On
  /// Supabase that is the session `supabase_flutter` restored from local
  /// storage before the first frame; on mocks there is none, so the app opens
  /// signed out exactly as it did before.
  ///
  /// The question is put to [AzmBackend.hasCurrentSession], not to the last
  /// delivered auth event: on a cold start the event that announces the
  /// restored session is replayed a microtask *after* `bootstrap.dart` calls
  /// this, so reading `lastAuthEvent` here answered "signed out" for a user
  /// who was signed in and sent every relaunch to `/auth` (DEF-04).
  Future<void> restore({bool? signedIn}) async {
    state = const AppSession.restoring();
    final hasSession = signedIn ?? _backend.hasCurrentSession;
    if (!hasSession) {
      state = const AppSession(status: SessionStatus.signedOut);
      return;
    }
    await _loadProfile();
  }

  /// Mark the session signed in without going through
  /// [signInWithPassword]: the confirmation deep link already established the
  /// session, so only the profile is missing. Every S05 router test drives
  /// the state machine with this too, so its behaviour is unchanged.
  Future<void> signIn() => _loadProfile();

  /// The real email/password sign-in (UI-02, D-001).
  ///
  /// Throws `AuthFailure` on failure and leaves the state untouched so the
  /// auth screen can show the error inline; the session only becomes
  /// [SessionStatus.signedIn] once the backend confirms the credentials.
  Future<void> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final profile = await _backend.signInWithPassword(
      email: email,
      password: password,
    );
    state = AppSession(status: SessionStatus.signedIn, profile: profile);
  }

  /// The end of the "before you start" screen (ADR-0008 §5): sign in as a
  /// guest only now that the four consents were given, then record them at
  /// once in the existing `on_conflict` shape. Throws `AuthFailure` or
  /// `AzmFailure` and leaves the state signed out, so the screen stays and
  /// offers a retry; nothing is kept on the device as a stand-in for consent.
  ///
  /// A retry after a sign-in that worked but whose consent write failed
  /// reuses that guest instead of creating a second one.
  Future<void> startAsGuest({
    required String locale,
    required Set<LegalDocumentKind> consentedKinds,
  }) async {
    if (!_backend.hasCurrentSession) await _backend.signInAsGuest();
    final documents = await _backend.fetchCurrentLegalDocuments(locale: locale);
    await _backend.insertConsents(
      documents
          .where(
            (document) =>
                document.isCurrent &&
                consentedKinds.contains(document.documentKind),
          )
          .map((document) => document.id)
          .toList(growable: false),
    );
    await _loadProfile();
  }

  /// Save progress with an email: GoTrue emails a confirmation link; the
  /// guest stays a guest until it is used (`auth-guest.v1`).
  Future<void> linkEmail(String email) => _backend.linkEmail(email: email);

  /// Save progress with Google on the same user id. Throws `AuthFailure`
  /// (`cancelled`, `identityAlreadyExists`, `providerDisabled`, …).
  Future<void> linkGoogle() async {
    final credential = await ref
        .read(googleIdentitySourceProvider)
        .obtainCredential();
    await _backend.linkGoogle(
      idToken: credential.idToken,
      accessToken: credential.accessToken,
    );
    state = state.copyWith(isGuest: _backend.currentSessionIsGuest);
  }

  /// Returning user with Google. Like [signInWithPassword] the state only
  /// changes once the backend confirms.
  Future<void> signInWithGoogle() async {
    final credential = await ref
        .read(googleIdentitySourceProvider)
        .obtainCredential();
    final profile = await _backend.signInWithGoogle(
      idToken: credential.idToken,
      accessToken: credential.accessToken,
    );
    state = AppSession(
      status: SessionStatus.signedIn,
      profile: profile,
      isGuest: _backend.currentSessionIsGuest,
    );
  }

  /// Ends the session. The active workout is flushed once under the outgoing
  /// token and then dropped from the device, so it is never resumed or
  /// replayed under the next account (S19-F05). If the backend refuses the
  /// sign-out, the session and the workout both stay.
  Future<void> signOut() async {
    final workout = ref.read(activeWorkoutControllerProvider.notifier);
    await workout.flushBeforeSignOut();
    await _backend.signOut();
    await workout.forgetForSignOut();
    state = const AppSession(status: SessionStatus.signedOut);
  }

  /// After an account deletion (SB2): the backend already ended the session
  /// and the device was wiped, so there is nothing left to sign out of.
  /// Reminders see the same signed-in → signed-out transition as a sign-out
  /// (`watchReminderTriggers`).
  void endDeletedSession() {
    state = const AppSession(status: SessionStatus.signedOut);
  }

  /// Re-read the profile, e.g. after onboarding completes.
  Future<void> refreshProfile() => _loadProfile();

  Future<void> _loadProfile() async {
    state = const AppSession.restoring();
    try {
      final profile = await _backend.fetchProfile();
      state = AppSession(
        status: SessionStatus.signedIn,
        profile: profile,
        isGuest: _backend.currentSessionIsGuest,
      );
    } on AzmFailure catch (failure) {
      // An expired session is a sign-out, not a restore failure.
      if (failure.kind == AzmErrorKind.authExpired) {
        state = AppSession(status: SessionStatus.signedOut, failure: failure);
        return;
      }
      state = AppSession(status: SessionStatus.restoreFailed, failure: failure);
    }
  }
}

final sessionControllerProvider =
    NotifierProvider<SessionController, AppSession>(SessionController.new);
