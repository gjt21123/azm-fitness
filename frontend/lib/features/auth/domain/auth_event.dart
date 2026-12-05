/// Auth state changes the app reacts to.
///
/// This is the frontend-owned mirror of GoTrue's `AuthChangeEvent`, kept
/// separate for the same reason [AuthFailure] is: nothing above
/// `AzmBackend` may see a Supabase type, and `MockBackend` has to be able to
/// emit the same events.
///
/// It matters because of the deep links in
/// `contracts/backend/auth-email.v1.md`: the emailed confirmation and reset
/// links are verified by GoTrue itself, so the only thing that reaches the app
/// is the resulting session — [AuthEventKind.signedIn] after a confirmation
/// link and [AuthEventKind.passwordRecovery] after a recovery link.
library;

enum AuthEventKind {
  /// Emitted once at startup with whatever session was restored (possibly
  /// none).
  initialSession,

  /// A session was established: sign-in, or a confirmation deep link.
  signedIn,

  /// The session ended.
  signedOut,

  /// A recovery deep link established a session for setting a new password.
  passwordRecovery,

  /// The access token was refreshed silently.
  tokenRefreshed,

  /// The user record changed (for example after `updatePassword`).
  userUpdated,

  /// Anything the app does not act on.
  other,
}

class AuthEvent {
  const AuthEvent(this.kind, {required this.hasSession});

  final AuthEventKind kind;

  /// Whether a session exists after this event.
  final bool hasSession;

  @override
  String toString() => 'AuthEvent(${kind.name}, hasSession: $hasSession)';
}
