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

enum _ResetState { waiting, form, submitting, success, linkError }

/// UI-02 deep-link entry point: the emailed password-reset link.
///
/// As on [AuthConfirmScreen] there is no token: GoTrue verifies the link and
/// redirects to `com.azm.fit://auth/reset` with a recovery session, which
/// reaches the app as [AuthEventKind.passwordRecovery]. The new password is
/// then set on that session with `PUT /auth/v1/user`
/// (`AzmBackend.updatePassword`), and the user signs in again with it.
class AuthResetScreen extends ConsumerStatefulWidget {
  const AuthResetScreen({this.errorCode, super.key});

  /// GoTrue's `error_code` from the link, or null when the link carried a
  /// session to exchange.
  final String? errorCode;

  @override
  ConsumerState<AuthResetScreen> createState() => _AuthResetScreenState();
}

class _AuthResetScreenState extends ConsumerState<AuthResetScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  _ResetState _state = _ResetState.waiting;
  AuthFailure? _failure;
  StreamSubscription<AuthEvent>? _subscription;

  @override
  void initState() {
    super.initState();

    final errorCode = widget.errorCode;
    if (errorCode != null) {
      _state = _ResetState.linkError;
      _failure = authFailureForLinkErrorCode(errorCode);
      return;
    }

    final backend = ref.read(backendProvider);
    _subscription = backend.authEvents.listen(_onEvent, onError: _onError);

    final last = backend.lastAuthEvent;
    if (last != null && _isRecoverySession(last)) _state = _ResetState.form;
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  /// A recovery link normally emits [AuthEventKind.passwordRecovery]. Plain
  /// [AuthEventKind.signedIn] is accepted too: GoTrue only tags the redirect
  /// as `recovery` when it can, and the user is on this route precisely
  /// because the link's path said `reset`.
  static bool _isRecoverySession(AuthEvent event) =>
      event.hasSession &&
      (event.kind == AuthEventKind.passwordRecovery ||
          event.kind == AuthEventKind.signedIn);

  void _onEvent(AuthEvent event) {
    if (!mounted || !_isRecoverySession(event)) return;
    if (_state != _ResetState.waiting) return;
    setState(() {
      _state = _ResetState.form;
      _failure = null;
    });
  }

  void _onError(Object error) {
    if (!mounted) return;
    setState(() {
      _state = _ResetState.linkError;
      _failure = error is AuthFailure
          ? error
          : const AuthFailure(AuthFailureReason.linkInvalid);
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _state = _ResetState.submitting;
      _failure = null;
    });
    try {
      await ref
          .read(backendProvider)
          .updatePassword(newPassword: _passwordController.text);
      // Every other session was revoked by the platform; end this recovery
      // session too so the user signs in with the new password.
      await ref.read(sessionControllerProvider.notifier).signOut();
      if (!mounted) return;
      setState(() => _state = _ResetState.success);
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        // A dead link cannot be retried; anything else can, so keep the form.
        _state =
            failure.reason == AuthFailureReason.linkExpired ||
                failure.reason == AuthFailureReason.linkInvalid
            ? _ResetState.linkError
            : _ResetState.form;
        _failure = failure;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.authTitleResetPassword)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AzmTokens.spaceLg),
          child: switch (_state) {
            _ResetState.waiting => _waitingPanel(context, l10n),
            _ResetState.form || _ResetState.submitting => _form(
              l10n,
              submitting: _state == _ResetState.submitting,
            ),
            _ResetState.success => _successPanel(context, l10n),
            _ResetState.linkError => _errorPanel(context, l10n),
          },
        ),
      ),
    );
  }

  Widget _waitingPanel(BuildContext context, AppL10n l10n) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const CircularProgressIndicator(),
        const SizedBox(height: AzmTokens.spaceMd),
        Text(l10n.authResetWaiting, textAlign: TextAlign.center),
        const SizedBox(height: AzmTokens.spaceLg),
        OutlinedButton(
          onPressed: () => context.goNamed(AzmRoutes.authName),
          child: Text(l10n.authLinkBackToSignIn),
        ),
      ],
    );
  }

  Widget _form(AppL10n l10n, {required bool submitting}) {
    final failure = _failure;
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (failure != null) ...<Widget>[
            Text(
              failure.localizedMessage(l10n),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: AzmTokens.spaceMd),
          ],
          TextFormField(
            controller: _passwordController,
            obscureText: true,
            decoration: InputDecoration(labelText: l10n.authFieldPassword),
            validator: (value) {
              final password = value ?? '';
              if (password.isEmpty) return l10n.validationPasswordRequired;
              if (password.length < 8) return l10n.validationPasswordTooShort;
              return null;
            },
          ),
          const SizedBox(height: AzmTokens.spaceMd),
          TextFormField(
            controller: _confirmPasswordController,
            obscureText: true,
            decoration: InputDecoration(
              labelText: l10n.authFieldConfirmPassword,
            ),
            validator: (value) => value != _passwordController.text
                ? l10n.validationPasswordMismatch
                : null,
          ),
          const SizedBox(height: AzmTokens.spaceLg),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
            ),
            onPressed: submitting ? null : _submit,
            child: submitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.authActionSetNewPassword),
          ),
        ],
      ),
    );
  }

  Widget _successPanel(BuildContext context, AppL10n l10n) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        const Icon(Icons.check_circle_outline, size: 40),
        const SizedBox(height: AzmTokens.spaceSm),
        Text(
          l10n.authResetSuccessTitle,
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        Text(l10n.authResetSuccessBody, textAlign: TextAlign.center),
        const SizedBox(height: AzmTokens.spaceLg),
        FilledButton(
          onPressed: () => context.goNamed(AzmRoutes.authName),
          child: Text(l10n.actionSignIn),
        ),
      ],
    );
  }

  Widget _errorPanel(BuildContext context, AppL10n l10n) {
    return Column(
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
          _failure?.localizedMessage(l10n) ?? l10n.authLinkMissingToken,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AzmTokens.spaceLg),
        OutlinedButton(
          onPressed: () => context.goNamed(AzmRoutes.authName),
          child: Text(l10n.authLinkBackToSignIn),
        ),
      ],
    );
  }
}
