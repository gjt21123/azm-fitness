import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/state/app_providers.dart';
import '../../../app/theme/azm_tokens.dart';
import '../application/session_controller.dart';
import '../domain/auth_event.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_failure_messages.dart';

enum _ConfirmState { verifying, success, error }

/// UI-02 deep-link entry point: the emailed account-confirmation link.
///
/// The screen never sees a token. GoTrue verifies the emailed link on its own
/// endpoint and redirects to `com.azm.fit://auth/confirm` either with a PKCE
/// `?code=` (an implicit `#access_token=…` is refused, S19-F12) or with
/// `#error=access_denied&error_code=otp_expired`
/// (`contracts/backend/auth-email.v1.md`). So this screen has exactly two
/// inputs: [errorCode], which the deep-link listener lifts out of the link,
/// and the session the backend establishes, which arrives as
/// [AuthEventKind.signedIn].
class AuthConfirmScreen extends ConsumerStatefulWidget {
  const AuthConfirmScreen({this.errorCode, super.key});

  /// GoTrue's `error_code` from the link, or null when the link carried a
  /// session to exchange.
  final String? errorCode;

  @override
  ConsumerState<AuthConfirmScreen> createState() => _AuthConfirmScreenState();
}

class _AuthConfirmScreenState extends ConsumerState<AuthConfirmScreen> {
  _ConfirmState _state = _ConfirmState.verifying;
  AuthFailure? _failure;
  StreamSubscription<AuthEvent>? _subscription;

  @override
  void initState() {
    super.initState();

    final errorCode = widget.errorCode;
    if (errorCode != null) {
      _state = _ConfirmState.error;
      _failure = authFailureForLinkErrorCode(errorCode);
      return;
    }

    final backend = ref.read(backendProvider);
    _subscription = backend.authEvents.listen(_onEvent, onError: _onError);

    // The session can be established before this route is built, and
    // `authEvents` is a broadcast stream that replays nothing.
    final last = backend.lastAuthEvent;
    if (last != null && _isConfirmed(last)) _state = _ConfirmState.success;
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  static bool _isConfirmed(AuthEvent event) =>
      event.kind == AuthEventKind.signedIn && event.hasSession;

  void _onEvent(AuthEvent event) {
    if (!mounted || !_isConfirmed(event)) return;
    setState(() {
      _state = _ConfirmState.success;
      _failure = null;
    });
  }

  void _onError(Object error) {
    if (!mounted) return;
    setState(() {
      _state = _ConfirmState.error;
      _failure = error is AuthFailure
          ? error
          : const AuthFailure(AuthFailureReason.linkInvalid);
    });
  }

  /// The account is confirmed and signed in; load the profile and let the
  /// router decide between onboarding and the shell.
  Future<void> _continue() async {
    await ref.read(sessionControllerProvider.notifier).signIn();
    if (!mounted) return;
    context.go(AzmRoutes.launchPath);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.authTitleConfirmationPending)),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AzmTokens.spaceLg),
            child: switch (_state) {
              _ConfirmState.verifying => Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const CircularProgressIndicator(),
                  const SizedBox(height: AzmTokens.spaceMd),
                  Text(l10n.authConfirmVerifying),
                  const SizedBox(height: AzmTokens.spaceLg),
                  OutlinedButton(
                    onPressed: () => context.goNamed(AzmRoutes.authName),
                    child: Text(l10n.authLinkBackToSignIn),
                  ),
                ],
              ),
              _ConfirmState.success => Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(Icons.check_circle_outline, size: 40),
                  const SizedBox(height: AzmTokens.spaceSm),
                  Text(
                    l10n.authConfirmSuccessTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AzmTokens.spaceSm),
                  Text(
                    l10n.authConfirmSuccessBody,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AzmTokens.spaceLg),
                  FilledButton(
                    onPressed: _continue,
                    child: Text(l10n.actionContinue),
                  ),
                ],
              ),
              _ConfirmState.error => Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.error_outline,
                    color: Theme.of(context).colorScheme.error,
                    size: 40,
                  ),
                  const SizedBox(height: AzmTokens.spaceSm),
                  Text(
                    l10n.authLinkProblemTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AzmTokens.spaceSm),
                  Text(
                    _failure?.localizedMessage(l10n) ??
                        l10n.authLinkMissingToken,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AzmTokens.spaceLg),
                  OutlinedButton(
                    onPressed: () => context.goNamed(AzmRoutes.authName),
                    child: Text(l10n.authLinkBackToSignIn),
                  ),
                ],
              ),
            },
          ),
        ),
      ),
    );
  }
}
