import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/state/app_providers.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/profile.dart';
import '../../../core/ui/azm_card.dart';
import '../../../core/ui/azm_list_row.dart';
import '../../../core/ui/azm_state_view.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/domain/auth_failure.dart';
import '../../auth/domain/auth_failure_messages.dart';
import '../../auth/presentation/save_progress_sheet.dart';
import '../../health_connect/application/health_connect_controller.dart';
import '../../health_connect/presentation/health_connect_widgets.dart';
import '../../home/presentation/weekly_goal_editor.dart'
    show weeklyGoalDefaultDays;
import '../application/account_deletion_controller.dart';

/// The support mailbox for SET-12's help line (SB2), the about screen
/// (SET-13, `85:163`) and the export's support line (SB3b). Static: no
/// support-ticket backend exists yet.
const String azmSupportEmail = 'support@azm.app';

class _SettingsScaffold extends StatelessWidget {
  const _SettingsScaffold({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AzmTokens.spaceLg),
          child: child,
        ),
      ),
    );
  }
}

/// The language choices (PF5, D-056 PAR1-Q5): AZM ships Arabic and English
/// only, an accepted deviation from the reference's twenty, plus "System
/// default", which follows the phone (Arabic for any other phone language).
/// Null is the system default.
const List<Locale?> _languageChoices = <Locale?>[
  null,
  AzmLocales.arabic,
  AzmLocales.english,
];

/// SET-07 as 1.8.0's language dialog (p128): a modal radio list with no
/// title or buttons; a tap applies the language and closes it. Both
/// languages are fully available (D-020). The Settings row opens this
/// (PF5-F02, PRG2); [LanguageScreen] keeps the same list for its route.
Future<void> showLanguageDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      key: const Key('language-dialog'),
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AzmTokens.spaceLg,
        vertical: AzmTokens.spaceLg,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: AzmTokens.spaceSm),
        child: _LanguageRadioList(
          onChosen: () => Navigator.of(dialogContext).pop(),
        ),
      ),
    ),
  );
}

/// The radio rows: "System default", العربية, English. Each language name
/// is written in its own language, as the reference's list is; the chosen
/// row is the stored choice (none: the system default).
class _LanguageRadioList extends ConsumerWidget {
  const _LanguageRadioList({required this.onChosen});

  /// Called after a choice is applied.
  final VoidCallback onChosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final chosen = ref.watch(localeControllerProvider)?.languageCode;
    String label(Locale? locale) => switch (locale?.languageCode) {
      null => l10n.pf5LanguageSystemDefault,
      'ar' => l10n.languageArabic,
      _ => l10n.languageEnglish,
    };
    return RadioGroup<String>(
      groupValue: chosen ?? _systemValue,
      onChanged: (value) {
        if (value == null) return;
        ref
            .read(localeControllerProvider.notifier)
            .select(value == _systemValue ? null : Locale(value));
        onChosen();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final locale in _languageChoices)
            RadioListTile<String>(
              key: Key('language-option-${locale?.languageCode ?? 'system'}'),
              value: locale?.languageCode ?? _systemValue,
              title: Text(
                label(locale),
                // A name in the other script keeps its own direction.
                textDirection: switch (locale?.languageCode) {
                  'ar' => TextDirection.rtl,
                  'en' => TextDirection.ltr,
                  _ => null,
                },
              ),
            ),
        ],
      ),
    );
  }
}

const String _systemValue = 'system';

/// SET-07 (`85:59`) as a page, for the route the Settings row still opens:
/// the same radio list as [showLanguageDialog]; a tap applies the language
/// and goes back. D-020: both languages are fully available.
class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsRowLanguage)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: AzmTokens.spaceSm),
          child: _LanguageRadioList(
            onChosen: () {
              final router = GoRouter.of(context);
              if (router.canPop()) router.pop();
            },
          ),
        ),
      ),
    );
  }
}

/// SET-13 (`85:163`): about AZM.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return _SettingsScaffold(
      title: l10n.settingsRowAbout,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AzmListRow(
            icon: Icons.tag_outlined,
            title: l10n.settingsAboutVersionRow,
            value: l10n.settingsAboutVersionValue,
          ),
          AzmListRow(
            icon: Icons.mail_outline,
            title: l10n.settingsAboutSupportRow,
            value: l10n.settingsAboutSupportValue,
          ),
          AzmListRow(
            icon: Icons.badge_outlined,
            title: l10n.settingsAboutLicensesRow,
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'AZM',
              applicationVersion: l10n.settingsAboutVersionValue,
            ),
          ),
          AzmListRow(
            icon: Icons.public,
            title: l10n.settingsAboutWebsiteRow,
            value: l10n.settingsAboutWebsiteComingSoon,
          ),
        ],
      ),
    );
  }
}

/// SET-08 (`85:75`), simplified to the account/session card and the deletion
/// entry point: D-001/D-015/D-019 keep email/password only, so the frame's
/// guest-mode banner and Google/Apple buttons are rejected
/// (`docs/design/UI_CONTRACT.md`, screen disposition table), and the cloud
/// sync card names a sync status this app does not track — omitted rather
/// than fabricated.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final config = ref.watch(appConfigProvider);
    final session = ref.watch(sessionControllerProvider);
    final surfaces = context.azmSurfaces;
    final danger = _DangerCard.of(context);
    return _SettingsScaffold(
      title: l10n.settingsRowAccount,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AzmCard(
            // SF1/D-025: reverted from `AzmTokens.ink` — this is the
            // account-screen header named in the ink-surfaces audit, not the
            // Home hero or the player.
            radius: AzmTokens.radiusCardLarge,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  session.isGuest
                      ? l10n.settingsAccountGuestBadge
                      : l10n.settingsAccountSignedInBadge,
                  key: const Key('account-badge'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: AzmTokens.spaceXs),
                Text(
                  session.profile?.displayName?.isNotEmpty ?? false
                      ? session.profile!.displayName!
                      : l10n.settingsNoDisplayName,
                  style: TextStyle(color: surfaces.mutedText),
                ),
                // DEF-11: the production backend's name never surfaces in
                // the UI; the mock indicator stays (meaningful in dev/QA).
                if (config.usesMocks) ...<Widget>[
                  const SizedBox(height: AzmTokens.spaceXs),
                  Text(
                    l10n.foundationBackendMock,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: surfaces.mutedText),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AzmTokens.spaceLg),
          // D-029 (ADR-0008 §1): Settings → Account is the second place a
          // guest can save its progress; a permanent account can set its
          // password, which is how an email linked to a guest gets one.
          if (session.isGuest) ...<Widget>[
            Text(l10n.saveProgressBody),
            const SizedBox(height: AzmTokens.spaceSm),
            FilledButton(
              key: const Key('account-save-progress'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
              ),
              onPressed: () => showSaveProgressSheet(context),
              child: Text(l10n.saveProgressTitle),
            ),
          ] else
            OutlinedButton(
              key: const Key('account-set-password'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
              ),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => const _SetPasswordDialog(),
              ),
              child: Text(l10n.settingsAccountSetPassword),
            ),
          const SizedBox(height: AzmTokens.spaceLg),
          Material(
            color: danger.fill,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
              side: danger.edge,
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
              onTap: () => GoRouter.of(context).go(
                '${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}'
                '/${AzmRoutes.profileAccountDeletePath}',
              ),
              child: Padding(
                padding: const EdgeInsets.all(AzmTokens.spaceMd),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      l10n.settingsAccountDeleteRowTitle,
                      style: TextStyle(
                        color: danger.text,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AzmTokens.spaceXs),
                    Text(
                      l10n.settingsAccountDeleteRowSubtitle,
                      style: TextStyle(color: danger.text),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sets the password of the signed-in account (`PUT /auth/v1/user`). The
/// step that completes an email linked to a guest: GoTrue refuses a password
/// before the email is confirmed (`422 validation_failed`, measured by SA1f).
class _SetPasswordDialog extends ConsumerStatefulWidget {
  const _SetPasswordDialog();

  @override
  ConsumerState<_SetPasswordDialog> createState() => _SetPasswordDialogState();
}

class _SetPasswordDialogState extends ConsumerState<_SetPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _submitting = false;
  AuthFailure? _failure;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _failure = null;
    });
    try {
      await ref
          .read(backendProvider)
          .updatePassword(newPassword: _password.text);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppL10n.of(context).settingsAccountPasswordSaved),
        ),
      );
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _failure = failure);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return AlertDialog(
      title: Text(l10n.settingsAccountSetPassword),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (_failure != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
                child: Text(
                  _failure!.localizedMessage(l10n),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            TextFormField(
              controller: _password,
              obscureText: true,
              decoration: InputDecoration(labelText: l10n.authFieldPassword),
              validator: (value) {
                final password = value ?? '';
                if (password.isEmpty) return l10n.validationPasswordRequired;
                if (password.length < 8) {
                  return l10n.validationPasswordTooShort;
                }
                return null;
              },
            ),
            TextFormField(
              controller: _confirm,
              obscureText: true,
              decoration: InputDecoration(
                labelText: l10n.authFieldConfirmPassword,
              ),
              validator: (value) => value != _password.text
                  ? l10n.validationPasswordMismatch
                  : null,
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: _submitting ? null : _submit,
          child: Text(l10n.settingsAccountSavePassword),
        ),
      ],
    );
  }
}

/// SET-12 (`85:144`), SB2 / ADR-0010: in-app account deletion for permanent
/// users and guests alike. The frame's danger card and "continue deletion" /
/// "cancel" pair are kept; its "wipe this device only" option is not offered,
/// because a deletion is always full (ADR-0010 §1) and leaving the device is
/// what sign-out already does. Every phase of [AccountDeletionController] has
/// its own state: checking, offline ("connect to delete", nothing queued),
/// ready, deleting, failed with retry, deleted.
class DeleteDataScreen extends ConsumerStatefulWidget {
  const DeleteDataScreen({super.key});

  @override
  ConsumerState<DeleteDataScreen> createState() => _DeleteDataScreenState();
}

class _DeleteDataScreenState extends ConsumerState<DeleteDataScreen> {
  bool _confirmed = false;
  bool _deleted = false;
  late final SessionController _session;

  /// RFC-0006 §F.2 (HC1): the unticked "also remove from Health Connect"
  /// choice, and what the Health Connect step did once the account was gone.
  bool _removeFromHealthConnect = false;
  HealthConnectRemoval? _healthConnectRemoval;

  @override
  void initState() {
    super.initState();
    _session = ref.read(sessionControllerProvider.notifier);
    Future<void>.microtask(
      () => ref.read(accountDeletionControllerProvider.notifier).check(),
    );
  }

  @override
  void dispose() {
    // Left the deleted state some other way than "Continue" (a deep link;
    // DR3: no tab bar shows under this page any more): the account is gone,
    // so the session ends anyway.
    if (_deleted) Future<void>.microtask(_session.endDeletedSession);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final deletion = ref.watch(accountDeletionControllerProvider);
    final controller = ref.read(accountDeletionControllerProvider.notifier);
    // §F.2 order: the server deletion first, then (only once it succeeded)
    // Health Connect: the optional removal and the revocation. A failure
    // there never undoes or blocks the deletion; the done copy says so.
    ref.listen<AccountDeletionState>(accountDeletionControllerProvider, (
      previous,
      next,
    ) {
      if (next.phase != AccountDeletionPhase.deleted ||
          previous?.phase == AccountDeletionPhase.deleted) {
        return;
      }
      final remove = _removeFromHealthConnect;
      ref
          .read(healthConnectControllerProvider.notifier)
          .afterAccountDeletion(removeRecords: remove)
          .then((removal) {
            if (mounted) setState(() => _healthConnectRemoval = removal);
          });
    });
    final healthConnectLine = healthConnectRemovalMessage(
      l10n,
      _healthConnectRemoval,
    );
    final phase = deletion.phase;
    _deleted = phase == AccountDeletionPhase.deleted;
    final busy =
        phase == AccountDeletionPhase.deleting ||
        phase == AccountDeletionPhase.deleted;
    final Widget body = switch (phase) {
      AccountDeletionPhase.checking => Center(
        key: const Key('account-deletion-checking'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const CircularProgressIndicator(),
            const SizedBox(height: AzmTokens.spaceMd),
            Text(l10n.accountDeletionChecking),
          ],
        ),
      ),
      AccountDeletionPhase.deleted => SingleChildScrollView(
        key: const Key('account-deletion-done'),
        child: AzmStateView(
          icon: Icons.check_circle_outline,
          title: l10n.accountDeletionDoneTitle,
          message: healthConnectLine == null
              ? l10n.accountDeletionDoneBody
              : '${l10n.accountDeletionDoneBody}\n\n$healthConnectLine',
          primaryActionLabel: l10n.actionContinue,
          onPrimaryAction: controller.finish,
        ),
      ),
      // QA2-F30 (ADR-0010 §4): offline keeps the form, with the action
      // disabled as "Connect to delete" and a retry; nothing is queued.
      _ => _DeletionForm(
        deleting: phase == AccountDeletionPhase.deleting,
        offline: phase == AccountDeletionPhase.offline,
        onRetry: controller.check,
        failure: deletion.failure,
        confirmed: _confirmed,
        onConfirmedChanged: (value) => setState(() => _confirmed = value),
        removeFromHealthConnect: _removeFromHealthConnect,
        onRemoveFromHealthConnectChanged: (value) =>
            setState(() => _removeFromHealthConnect = value),
        onDelete: controller.delete,
      ),
    };
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.accountDeletionTitle),
          automaticallyImplyLeading: !busy,
        ),
        body: SafeArea(child: body),
      ),
    );
  }
}

class _DeletionForm extends StatelessWidget {
  const _DeletionForm({
    required this.deleting,
    required this.offline,
    required this.onRetry,
    required this.failure,
    required this.confirmed,
    required this.onConfirmedChanged,
    required this.removeFromHealthConnect,
    required this.onRemoveFromHealthConnectChanged,
    required this.onDelete,
  });

  final bool deleting;
  final bool offline;
  final VoidCallback onRetry;
  final AzmFailure? failure;
  final bool confirmed;
  final ValueChanged<bool> onConfirmedChanged;
  final bool removeFromHealthConnect;
  final ValueChanged<bool> onRemoveFromHealthConnectChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final danger = _DangerCard.of(context);
    final failure = this.failure;
    return SingleChildScrollView(
      key: const Key('account-deletion-form'),
      padding: const EdgeInsets.all(AzmTokens.spaceLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(AzmTokens.spaceMd),
            decoration: BoxDecoration(
              color: danger.fill,
              borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
              border: Border.fromBorderSide(danger.edge),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.accountDeletionWarningTitle,
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: danger.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AzmTokens.spaceXs),
                Text(
                  l10n.accountDeletionWarningBody,
                  style: TextStyle(color: danger.text),
                ),
              ],
            ),
          ),
          const SizedBox(height: AzmTokens.spaceMd),
          AzmCard(
            radius: AzmTokens.radiusCardLarge,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.accountDeletionScopeTitle,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AzmTokens.spaceXs),
                Text(
                  l10n.accountDeletionScopeBody,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: surfaces.mutedText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          CheckboxListTile(
            key: const Key('account-deletion-confirm'),
            value: confirmed,
            onChanged: deleting
                ? null
                : (value) => onConfirmedChanged(value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.accountDeletionConfirm),
          ),
          // RFC-0006 §F.2: only while Health Connect sync is on and held.
          HealthConnectRemovalCheckbox(
            value: removeFromHealthConnect,
            onChanged: onRemoveFromHealthConnectChanged,
            enabled: !deleting,
          ),
          if (offline) ...<Widget>[
            const SizedBox(height: AzmTokens.spaceSm),
            Semantics(
              key: const Key('account-deletion-offline'),
              liveRegion: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(Icons.wifi_off, color: surfaces.mutedText),
                  const SizedBox(width: AzmTokens.spaceSm),
                  Expanded(child: Text(l10n.accountDeletionOfflineBody)),
                ],
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const Key('account-deletion-retry'),
                onPressed: onRetry,
                child: Text(l10n.actionRetry),
              ),
            ),
          ] else if (failure != null) ...<Widget>[
            const SizedBox(height: AzmTokens.spaceSm),
            Semantics(
              liveRegion: true,
              child: Text(
                l10n.ux2AccountDeletionFailed(failure.localizedMessage(l10n)),
                key: const Key('account-deletion-error'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          ],
          const SizedBox(height: AzmTokens.spaceMd),
          FilledButton(
            key: const Key('account-deletion-submit'),
            style: FilledButton.styleFrom(
              // QA2-F08: the theme's error pair (light: the same red and
              // white; dark: the dark-theme red with navy text).
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
              minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
            ),
            onPressed: confirmed && !deleting && !offline ? onDelete : null,
            child: deleting
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: AzmTokens.spaceSm),
                      Flexible(child: Text(l10n.accountDeletionDeleting)),
                    ],
                  )
                : Text(
                    offline
                        ? l10n.accountDeletionOfflineTitle
                        : failure != null
                        ? l10n.actionRetry
                        : l10n.accountDeletionAction,
                  ),
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          OutlinedButton(
            key: const Key('account-deletion-cancel'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
            ),
            onPressed: deleting ? null : () => Navigator.of(context).maybePop(),
            child: Text(l10n.actionCancel),
          ),
          const _DeletionHelpLine(),
        ],
      ),
    );
  }
}

/// QA2-F08: the danger card through theme roles. Light keeps the tint with
/// the light red; dark puts the dark-theme red on the navy card with a red
/// edge, instead of a light-pink card on navy.
class _DangerCard {
  const _DangerCard({
    required this.fill,
    required this.text,
    required this.edge,
  });

  factory _DangerCard.of(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    return _DangerCard(
      fill: light ? AzmTokens.dangerTint : context.azmSurfaces.card,
      text: theme.colorScheme.error,
      edge: light
          ? BorderSide.none
          : BorderSide(color: theme.colorScheme.error),
    );
  }

  final Color fill;
  final Color text;
  final BorderSide edge;
}

/// SD2b's email-support line, kept as secondary help (SB2 brief).
class _DeletionHelpLine extends StatelessWidget {
  const _DeletionHelpLine();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AzmTokens.spaceMd),
      child: Text(
        AppL10n.of(context).accountDeletionHelp(azmSupportEmail),
        key: const Key('account-deletion-help'),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: context.azmSurfaces.mutedText),
      ),
    );
  }
}

/// TRN-02 (`86:2`), count only per `docs/design/UI_CONTRACT.md`'s screen
/// disposition table: this session edits `training_days_per_week`, not
/// specific weekdays or a reminder time (D-021 hides notifications).
class WeeklyGoalScreen extends ConsumerStatefulWidget {
  const WeeklyGoalScreen({super.key});

  @override
  ConsumerState<WeeklyGoalScreen> createState() => _WeeklyGoalScreenState();
}

class _WeeklyGoalScreenState extends ConsumerState<WeeklyGoalScreen> {
  /// Null until the user taps a count; `build` falls back to the profile's
  /// current value (same reason as [_LanguageScreenState._selected]: `ref`
  /// is not attached yet at field-initializer time).
  int? _days;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final current =
        _days ??
        ref.watch(sessionControllerProvider).profile?.trainingDaysPerWeek ??
        weeklyGoalDefaultDays;
    return _SettingsScaffold(
      title: l10n.settingsRowWeeklyGoal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            l10n.settingsWeeklyGoalHint,
            style: TextStyle(color: context.azmSurfaces.mutedText),
          ),
          const SizedBox(height: AzmTokens.spaceMd),
          Wrap(
            spacing: AzmTokens.spaceSm,
            runSpacing: AzmTokens.spaceSm,
            children: List<Widget>.generate(7, (index) {
              final day = index + 1;
              return ChoiceChip(
                label: Text(l10n.daysPerWeekValue(day)),
                selected: current == day,
                onSelected: (_) => setState(() => _days = day),
              );
            }),
          ),
          const SizedBox(height: AzmTokens.spaceLg),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.actionSaveGoal),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    final profile = ref.read(sessionControllerProvider).profile;
    if (profile == null) return;
    setState(() => _saving = true);
    final backend = ref.read(backendProvider);
    await backend.upsertProfilePreferences(
      locale: profile.locale,
      timezone: profile.timezone,
      unitSystem: profile.unitSystem,
      fitnessLevel: profile.fitnessLevel ?? FitnessLevel.beginner,
      trainingDaysPerWeek:
          _days ?? profile.trainingDaysPerWeek ?? weeklyGoalDefaultDays,
      preferredSessionDurationSeconds:
          profile.preferredSessionDurationSeconds ?? 1800,
      displayName: profile.displayName,
    );
    await ref.read(sessionControllerProvider.notifier).refreshProfile();
    if (!mounted) return;
    setState(() => _saving = false);
    GoRouter.of(context).pop();
  }
}
