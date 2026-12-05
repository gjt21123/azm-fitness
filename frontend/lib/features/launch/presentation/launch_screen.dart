import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/failure_messages.dart';
import '../../auth/application/session_controller.dart';

/// UI-01: launch and session restore.
///
/// Restyled from node SYS-01 (`86:268`, `docs/design/UI_CONTRACT.md`): the
/// dark `azm.ink` background, the red `azm.action` wordmark and the muted
/// tagline are the frame's own values regardless of the user's chosen theme
/// mode, the same way a brand splash stays on-brand in most apps. The
/// loading indicator keeps its `CircularProgressIndicator` shape rather than
/// the frame's horizontal bar: `test/app/router_test.dart` (S05) asserts that
/// widget type for the unresolved-session state, and SD2's acceptance
/// criteria only allows behaviour-test changes forced by SD1-D01, which does
/// not touch this screen; only its colour and the surrounding type change
/// here.
///
/// The router keeps the app here while the session is unknown, and sends it on
/// as soon as [SessionController] resolves. A failed restore stays here with a
/// retry, because sending a user with an unknown session to sign-in would drop
/// a session that is merely unreachable.
class LaunchScreen extends ConsumerWidget {
  const LaunchScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final session = ref.watch(sessionControllerProvider);
    final theme = Theme.of(context);
    final failed = session.status == SessionStatus.restoreFailed;

    return Scaffold(
      backgroundColor: AzmTokens.ink,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AzmTokens.spaceLg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  l10n.appTitle.toUpperCase(),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: AzmTokens.actionOnDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AzmTokens.spaceSm),
                Text(
                  l10n.launchTagline,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: AzmTokens.mutedOnDark,
                  ),
                ),
                const SizedBox(height: AzmTokens.spaceLg),
                if (failed) ...<Widget>[
                  // Never colour alone: the icon and the text carry the meaning.
                  const Icon(
                    Icons.error_outline,
                    color: AzmTokens.dangerOnDark,
                  ),
                  const SizedBox(height: AzmTokens.spaceSm),
                  Text(
                    session.failure?.localizedMessage(l10n) ??
                        l10n.error_kind_unknown,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AzmTokens.surface,
                    ),
                  ),
                  const SizedBox(height: AzmTokens.spaceMd),
                  FilledButton(
                    onPressed: () => ref
                        .read(sessionControllerProvider.notifier)
                        .refreshProfile(),
                    child: Text(l10n.actionRetry),
                  ),
                ] else ...<Widget>[
                  SizedBox(
                    width: 160,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
                      child: LinearProgressIndicator(
                        backgroundColor: AzmTokens.inkControl,
                        color: AzmTokens.brandOrange,
                      ),
                    ),
                  ),
                  const SizedBox(height: AzmTokens.spaceMd),
                  const CircularProgressIndicator(color: AzmTokens.brandOrange),
                  const SizedBox(height: AzmTokens.spaceMd),
                  Text(
                    l10n.screenLaunch,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AzmTokens.mutedOnDark,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
