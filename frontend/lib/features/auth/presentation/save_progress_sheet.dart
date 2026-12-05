import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../workout/application/active_workout_controller.dart';
import '../application/session_controller.dart';
import '../data/google_identity_source.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_failure_messages.dart';

/// Opens [SaveProgressSheet] as a modal bottom sheet. Dismissible: saving
/// progress never blocks training (ADR-0008 §1).
Future<void> showSaveProgressSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const SaveProgressSheet(),
  );
}

enum _SaveMode { choose, emailSent, saved, conflict }

/// "Save your progress" for a guest (D-029, `contracts/backend/auth-guest.v1.md`).
///
/// Linking keeps the user id, so nothing is copied. Google appears only when
/// the build has a client ID. Email sends a confirmation link; the guest stays
/// a guest until it is used (real delivery waits for D-013). An identity that
/// already belongs to another account is a conflict: there is no merge, so the
/// sheet says that this device's guest progress stays behind before it offers
/// to sign in to that account, and refuses while a workout is running.
class SaveProgressSheet extends ConsumerStatefulWidget {
  const SaveProgressSheet({super.key});

  @override
  ConsumerState<SaveProgressSheet> createState() => _SaveProgressSheetState();
}

class _SaveProgressSheetState extends ConsumerState<SaveProgressSheet> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  _SaveMode _mode = _SaveMode.choose;
  bool _submitting = false;
  AuthFailure? _failure;
  bool _attempted = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _run(Future<_SaveMode> Function() action) async {
    setState(() {
      _submitting = true;
      _failure = null;
    });
    try {
      final mode = await action();
      if (!mounted) return;
      setState(() => _mode = mode);
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        if (failure.reason == AuthFailureReason.emailAlreadyRegistered ||
            failure.reason == AuthFailureReason.identityAlreadyExists) {
          _mode = _SaveMode.conflict;
        } else if (failure.reason != AuthFailureReason.cancelled) {
          _failure = failure;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _failure = const AuthFailure(AuthFailureReason.unknown));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _saveWithGoogle() => _run(() async {
    await ref.read(sessionControllerProvider.notifier).linkGoogle();
    return _SaveMode.saved;
  });

  Future<void> _saveWithEmail() async {
    if (!_attempted) setState(() => _attempted = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    await _run(() async {
      await ref
          .read(sessionControllerProvider.notifier)
          .linkEmail(_emailController.text.trim());
      return _SaveMode.emailSent;
    });
  }

  /// No merge in the MVP (ADR-0008 §1): leave the guest, then sign in.
  ///
  /// The sheet closes first: signing out sends the router to `/welcome`, which
  /// must not rebuild the pages underneath an open sheet.
  Future<void> _signInToExistingAccount() async {
    final router = GoRouter.of(context);
    final session = ref.read(sessionControllerProvider.notifier);
    Navigator.of(context).pop();
    try {
      await session.signOut();
    } on Object {
      // The guest session is still there; the user can try again from
      // Settings → Account.
      return;
    }
    router.go(AzmRoutes.authPath);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: SingleChildScrollView(
        key: const Key('save-progress'),
        padding: EdgeInsets.fromLTRB(
          AzmTokens.spaceLg,
          0,
          AzmTokens.spaceLg,
          AzmTokens.spaceLg + bottomInset,
        ),
        child: switch (_mode) {
          _SaveMode.choose => _choose(l10n),
          _SaveMode.emailSent => _result(
            l10n,
            key: const Key('save-progress-email-sent'),
            icon: Icons.mark_email_unread_outlined,
            title: l10n.saveProgressEmailSentTitle,
            body: l10n.saveProgressEmailSentBody(_emailController.text.trim()),
          ),
          _SaveMode.saved => _result(
            l10n,
            key: const Key('save-progress-saved'),
            icon: Icons.check_circle_outline,
            title: l10n.saveProgressSavedTitle,
            body: l10n.saveProgressSavedBody,
          ),
          _SaveMode.conflict => _conflict(l10n),
        },
      ),
    );
  }

  Widget _choose(AppL10n l10n) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final google = ref.watch(googleIdentitySourceProvider);
    return Form(
      key: _formKey,
      autovalidateMode: _attempted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(l10n.saveProgressTitle, style: theme.textTheme.headlineSmall),
          const SizedBox(height: AzmTokens.spaceSm),
          Text(l10n.saveProgressBody),
          const SizedBox(height: AzmTokens.spaceSm),
          Text(
            l10n.saveProgressGuestRetention,
            style: theme.textTheme.bodySmall?.copyWith(
              color: surfaces.mutedText,
            ),
          ),
          const SizedBox(height: AzmTokens.spaceLg),
          if (_failure != null) ...<Widget>[
            Row(
              key: const Key('save-progress-error'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(Icons.error_outline, color: theme.colorScheme.error),
                const SizedBox(width: AzmTokens.spaceSm),
                Expanded(child: Text(_failure!.localizedMessage(l10n))),
              ],
            ),
            const SizedBox(height: AzmTokens.spaceMd),
          ],
          if (google.isConfigured) ...<Widget>[
            OutlinedButton.icon(
              key: const Key('save-progress-google'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
              ),
              onPressed: _submitting ? null : _saveWithGoogle,
              icon: const Icon(Icons.account_circle_outlined),
              label: Text(l10n.authActionContinueWithGoogle),
            ),
            const SizedBox(height: AzmTokens.spaceMd),
            Text(
              l10n.saveProgressOrEmail,
              textAlign: TextAlign.center,
              style: TextStyle(color: surfaces.mutedText),
            ),
            const SizedBox(height: AzmTokens.spaceMd),
          ],
          TextFormField(
            key: const Key('save-progress-email-field'),
            controller: _emailController,
            enabled: !_submitting,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const <String>[AutofillHints.email],
            decoration: InputDecoration(labelText: l10n.authFieldEmail),
            onChanged: (_) {
              if (_failure != null) setState(() => _failure = null);
            },
            validator: (value) {
              final trimmed = value?.trim() ?? '';
              if (trimmed.isEmpty) return l10n.validationEmailRequired;
              if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed)) {
                return l10n.validationEmailInvalid;
              }
              return null;
            },
          ),
          const SizedBox(height: AzmTokens.spaceMd),
          FilledButton(
            key: const Key('save-progress-email'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
            ),
            onPressed: _submitting ? null : _saveWithEmail,
            child: _submitting
                ? Semantics(
                    label: l10n.stateLoading,
                    child: const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : Text(l10n.saveProgressWithEmail),
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          TextButton(
            key: const Key('save-progress-not-now'),
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            child: Text(l10n.saveProgressNotNow),
          ),
        ],
      ),
    );
  }

  Widget _result(
    AppL10n l10n, {
    required Key key,
    required IconData icon,
    required String title,
    required String body,
  }) {
    final theme = Theme.of(context);
    return Column(
      key: key,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Icon(icon, size: 40, color: context.azmSurfaces.accent),
        const SizedBox(height: AzmTokens.spaceSm),
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        Text(body, textAlign: TextAlign.center),
        const SizedBox(height: AzmTokens.spaceLg),
        FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
          ),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionDone),
        ),
      ],
    );
  }

  Widget _conflict(AppL10n l10n) {
    final theme = Theme.of(context);
    final workout = ref.watch(activeWorkoutControllerProvider);
    final workoutRunning = workout != null && workout.isRunning;
    return Column(
      key: const Key('save-progress-conflict'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Icon(
          Icons.warning_amber_outlined,
          size: 40,
          color: theme.colorScheme.error,
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        Text(
          l10n.saveProgressConflictTitle,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        Text(l10n.saveProgressConflictBody, textAlign: TextAlign.center),
        if (workoutRunning) ...<Widget>[
          const SizedBox(height: AzmTokens.spaceSm),
          Text(
            l10n.saveProgressConflictWorkoutRunning,
            key: const Key('save-progress-conflict-workout'),
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ],
        if (_failure != null) ...<Widget>[
          const SizedBox(height: AzmTokens.spaceSm),
          Text(_failure!.localizedMessage(l10n), textAlign: TextAlign.center),
        ],
        const SizedBox(height: AzmTokens.spaceLg),
        FilledButton(
          key: const Key('save-progress-conflict-sign-in'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
          ),
          onPressed: _submitting || workoutRunning
              ? null
              : _signInToExistingAccount,
          child: Text(l10n.saveProgressConflictSignIn),
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        TextButton(
          key: const Key('save-progress-conflict-keep'),
          onPressed: _submitting
              ? null
              : () => setState(() {
                  _mode = _SaveMode.choose;
                  _failure = null;
                }),
          child: Text(l10n.saveProgressConflictKeepGuest),
        ),
      ],
    );
  }
}
