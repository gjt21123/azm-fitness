import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/state/app_providers.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/backend/azm_backend.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ui/azm_state_view.dart';
import '../application/session_controller.dart';
import '../data/google_identity_source.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_failure_messages.dart';

enum _AuthMode { signIn, signUp, forgotPassword, confirmationPending }

/// UI-02: sign-in for a returning user.
///
/// Email/password (D-001) plus, under D-029, Google when this build has a
/// client ID (`signInWithIdToken`); OTP, magic links and phone stay out of
/// scope. A new user starts as a guest on `/welcome` instead and saves their
/// progress later. Covers sign-in, sign-up, the confirmation-pending panel and
/// the forgot-password request; the emailed links themselves land on
/// [AuthConfirmScreen]/[AuthResetScreen].
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  _AuthMode _mode = _AuthMode.signIn;
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _submitting = false;
  Object? _error;

  /// DEF-19: after the first submit the form re-validates as the user types,
  /// so a field error disappears as soon as the value is fixed instead of
  /// staying until the next submit.
  bool _attempted = false;
  String? _pendingEmail;
  bool _confirmationResent = false;
  bool _resetRequested = false;

  AzmBackend get _backend => ref.read(backendProvider);

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _switchMode(_AuthMode mode) {
    setState(() {
      _mode = mode;
      _error = null;
      _attempted = false;
      _confirmationResent = false;
      _resetRequested = false;
    });
    _formKey.currentState?.reset();
  }

  /// DEF-19: the server error banner refers to the values that were sent;
  /// the first edit of any field makes it stale, so it goes.
  void _onFieldChanged(String _) {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (!_attempted) setState(() => _attempted = true);
    if (!(_formKey.currentState?.validate() ?? true)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submitSignIn() => _run(() async {
    await ref
        .read(sessionControllerProvider.notifier)
        .signInWithPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
  });

  /// Google needs no form, so it bypasses [_run]'s validation. A closed
  /// picker is not an error.
  Future<void> _submitGoogle() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref.read(sessionControllerProvider.notifier).signInWithGoogle();
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      if (failure.reason != AuthFailureReason.cancelled) {
        setState(() => _error = failure);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submitSignUp() => _run(() async {
    final email = _emailController.text.trim();
    await _backend.signUpWithPassword(
      email: email,
      password: _passwordController.text,
    );
    if (!mounted) return;
    setState(() {
      _pendingEmail = email;
      _mode = _AuthMode.confirmationPending;
    });
  });

  Future<void> _submitForgotPassword() => _run(() async {
    await _backend.requestPasswordReset(email: _emailController.text.trim());
    if (!mounted) return;
    setState(() => _resetRequested = true);
  });

  Future<void> _resendConfirmation() => _run(() async {
    await _backend.resendConfirmationEmail(email: _pendingEmail!);
    if (!mounted) return;
    setState(() => _confirmationResent = true);
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(_titleFor(_mode, l10n))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AzmTokens.spaceLg),
          child: Form(
            key: _formKey,
            autovalidateMode: _attempted
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: switch (_mode) {
              _AuthMode.signIn => _signInForm(l10n),
              _AuthMode.signUp => _signUpForm(l10n),
              _AuthMode.forgotPassword => _forgotPasswordForm(l10n),
              _AuthMode.confirmationPending => _confirmationPendingPanel(l10n),
            },
          ),
        ),
      ),
    );
  }

  static String _titleFor(_AuthMode mode, AppL10n l10n) {
    switch (mode) {
      case _AuthMode.signIn:
        return l10n.screenAuth;
      case _AuthMode.signUp:
        return l10n.authTitleSignUp;
      case _AuthMode.forgotPassword:
        return l10n.authTitleForgotPassword;
      case _AuthMode.confirmationPending:
        return l10n.authTitleConfirmationPending;
    }
  }

  Widget _signInForm(AppL10n l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _errorBanner(l10n),
        _emailField(l10n),
        const SizedBox(height: AzmTokens.spaceMd),
        _passwordField(l10n, label: l10n.authFieldPassword),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: _submitting
                ? null
                : () => _switchMode(_AuthMode.forgotPassword),
            child: Text(l10n.authLinkForgotPassword),
          ),
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        _submitButton(l10n.actionSignIn, _submitSignIn),
        if (ref.watch(googleIdentitySourceProvider).isConfigured) ...<Widget>[
          const SizedBox(height: AzmTokens.spaceMd),
          OutlinedButton.icon(
            key: const Key('auth-google'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
            ),
            onPressed: _submitting ? null : _submitGoogle,
            icon: const Icon(Icons.account_circle_outlined),
            label: Text(l10n.authActionContinueWithGoogle),
          ),
        ],
        const SizedBox(height: AzmTokens.spaceMd),
        _ModeSwitchCard(
          label: l10n.authLinkCreateAccount,
          onTap: _submitting ? null : () => _switchMode(_AuthMode.signUp),
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        Center(
          child: TextButton(
            key: const Key('auth-start-as-guest'),
            onPressed: _submitting
                ? null
                : () => context.go(AzmRoutes.welcomePath),
            child: Text(l10n.authLinkStartAsGuest),
          ),
        ),
      ],
    );
  }

  Widget _signUpForm(AppL10n l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _errorBanner(l10n),
        _emailField(l10n),
        const SizedBox(height: AzmTokens.spaceMd),
        _passwordField(l10n, label: l10n.authFieldPassword),
        const SizedBox(height: AzmTokens.spaceMd),
        _confirmPasswordField(l10n),
        const SizedBox(height: AzmTokens.spaceLg),
        _submitButton(l10n.authActionCreateAccount, _submitSignUp),
        const SizedBox(height: AzmTokens.spaceMd),
        _ModeSwitchCard(
          label: l10n.authLinkHaveAccount,
          onTap: _submitting ? null : () => _switchMode(_AuthMode.signIn),
        ),
      ],
    );
  }

  Widget _forgotPasswordForm(AppL10n l10n) {
    if (_resetRequested) {
      // Restyled to the shared State layout (`docs/design/TOKENS.md`, State
      // screen family) instead of a bespoke icon/text/button block, per
      // "one onboarding/auth error state" adopting `AzmStateView`.
      return AzmStateView(
        icon: Icons.mark_email_read_outlined,
        title: l10n.authResetRequestedTitle,
        message: l10n.authResetRequestedNotice,
        primaryActionLabel: l10n.authLinkBackToSignIn,
        onPrimaryAction: () => _switchMode(_AuthMode.signIn),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _errorBanner(l10n),
        Text(l10n.authForgotPasswordBody),
        const SizedBox(height: AzmTokens.spaceMd),
        _emailField(l10n),
        const SizedBox(height: AzmTokens.spaceLg),
        _submitButton(l10n.authActionSendResetLink, _submitForgotPassword),
        const SizedBox(height: AzmTokens.spaceMd),
        Center(
          child: TextButton(
            onPressed: _submitting ? null : () => _switchMode(_AuthMode.signIn),
            child: Text(l10n.authLinkBackToSignIn),
          ),
        ),
      ],
    );
  }

  Widget _confirmationPendingPanel(AppL10n l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _errorBanner(l10n),
        const Icon(Icons.mark_email_unread_outlined, size: 40),
        const SizedBox(height: AzmTokens.spaceSm),
        Text(
          l10n.authConfirmationPendingBody(_pendingEmail ?? ''),
          textAlign: TextAlign.center,
        ),
        if (_confirmationResent) ...<Widget>[
          const SizedBox(height: AzmTokens.spaceSm),
          Text(
            l10n.authConfirmationResentNotice,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.azmSurfaces.mutedText),
          ),
        ],
        const SizedBox(height: AzmTokens.spaceLg),
        _submitButton(l10n.authActionResendConfirmation, _resendConfirmation),
        const SizedBox(height: AzmTokens.spaceMd),
        Center(
          child: TextButton(
            onPressed: _submitting ? null : () => _switchMode(_AuthMode.signIn),
            child: Text(l10n.authLinkBackToSignIn),
          ),
        ),
      ],
    );
  }

  Widget _emailField(AppL10n l10n) {
    return TextFormField(
      controller: _emailController,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const <String>[AutofillHints.email],
      decoration: InputDecoration(labelText: l10n.authFieldEmail),
      onChanged: _onFieldChanged,
      validator: (value) => _validateEmail(value, l10n),
    );
  }

  Widget _passwordField(AppL10n l10n, {required String label}) {
    return TextFormField(
      controller: _passwordController,
      obscureText: true,
      autofillHints: const <String>[AutofillHints.password],
      decoration: InputDecoration(labelText: label),
      onChanged: _onFieldChanged,
      validator: (value) => _validatePassword(value, l10n),
    );
  }

  Widget _confirmPasswordField(AppL10n l10n) {
    return TextFormField(
      controller: _confirmPasswordController,
      obscureText: true,
      decoration: InputDecoration(labelText: l10n.authFieldConfirmPassword),
      onChanged: _onFieldChanged,
      validator: (value) {
        if (value != _passwordController.text) {
          return l10n.validationPasswordMismatch;
        }
        return null;
      },
    );
  }

  Widget _submitButton(String label, Future<void> Function() onPressed) {
    return FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
      ),
      onPressed: _submitting ? null : onPressed,
      child: _submitting
          ? const SizedBox(
              height: 20,
              width: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(label),
    );
  }

  Widget _errorBanner(AppL10n l10n) {
    final error = _error;
    if (error == null) return const SizedBox.shrink();
    final String message;
    if (error is AuthFailure) {
      message = error.localizedMessage(l10n);
    } else if (error is AzmFailure) {
      message = error.localizedMessage(l10n);
    } else {
      message = l10n.error_kind_unknown;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AzmTokens.spaceMd),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error),
          const SizedBox(width: AzmTokens.spaceSm),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}

/// The sign-in/sign-up mode switch, restyled with the option-card visual
/// language from the ONB layout (`7:21` unselected, `7:23` selected fill) —
/// UI-02 has no Figma frame, so this is a "no fidelity claim" token-level
/// restyle of the existing link, not a copy of a specific node.
class _ModeSwitchCard extends StatelessWidget {
  const _ModeSwitchCard({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    return Material(
      color: surfaces.card,
      borderRadius: BorderRadius.circular(AzmTokens.radiusButton),
      child: InkWell(
        borderRadius: BorderRadius.circular(AzmTokens.radiusButton),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            vertical: AzmTokens.spaceMd,
            horizontal: AzmTokens.spaceMd,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AzmTokens.radiusButton),
            border: Border.all(color: surfaces.cardBorder),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            textAlign: TextAlign.center,
            // SDN pinned this label to `AzmTokens.ink` because the card
            // above it was a fixed white `AzmTokens.card` in both themes, so
            // the ambient theme colour resolved to near-white on white in
            // dark mode. SF0 removes the cause instead: the card now follows
            // the theme (`surfaces.card`), so the label can go back to the
            // theme's own `onSurface` and reads in both — ink on white in
            // light, near-white on `inkElevated` in dark. The two SDN
            // contrast tests in `auth_screen_test.dart` still guard it.
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}

String? _validateEmail(String? value, AppL10n l10n) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) return l10n.validationEmailRequired;
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed)) {
    return l10n.validationEmailInvalid;
  }
  return null;
}

String? _validatePassword(String? value, AppL10n l10n) {
  final password = value ?? '';
  if (password.isEmpty) return l10n.validationPasswordRequired;
  if (password.length < 8) return l10n.validationPasswordTooShort;
  return null;
}
