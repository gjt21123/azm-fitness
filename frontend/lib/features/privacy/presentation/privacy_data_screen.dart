import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/ids/client_ids.dart';
import '../../../core/models/data_rights.dart';
import '../../../core/models/legal_document.dart';
import '../../../core/ui/azm_bottom_sheet.dart';
import '../../catalog/application/exercise_catalog_controller.dart'
    show activeContentLocaleProvider;
import '../../health_connect/application/health_connect_controller.dart';
import '../../health_connect/presentation/health_connect_widgets.dart';
import '../../onboarding/domain/legal_document_copy.dart';
import '../../profile/presentation/settings_screens.dart' show azmSupportEmail;
import '../application/data_export_controller.dart';
import '../application/privacy_controller.dart';
import '../data/data_export_files.dart';

/// SET-11 (`85:124`) as "Privacy & your data" (RFC-0005 §E.1, the functional
/// wireframe approved under D-042 Q-10): the four documents with their status,
/// "Your data" (download, delete training history: SET-10 `85:108`) and
/// "Your consents" (stop or resume recording; withdrawing the other three
/// documents means deleting the account, SET-12).
///
/// Every row has its loading, error, offline and success states (§E.2). Offline
/// disables each action with a "connect" line; nothing is ever queued (§E.3).
class PrivacyDataScreen extends ConsumerStatefulWidget {
  const PrivacyDataScreen({super.key});

  static const List<LegalDocumentKind> documentKinds = <LegalDocumentKind>[
    LegalDocumentKind.terms,
    LegalDocumentKind.privacy,
    LegalDocumentKind.healthNotice,
    LegalDocumentKind.ageEligibility,
  ];

  @override
  ConsumerState<PrivacyDataScreen> createState() => _PrivacyDataScreenState();
}

class _PrivacyDataScreenState extends ConsumerState<PrivacyDataScreen> {
  @override
  void initState() {
    super.initState();
    // Backstop (RFC-0005 §D.4): an export file left by an earlier run that
    // ended before its share sheet returned.
    Future<void>.microtask(() => ref.read(dataExportFilesProvider).deleteAll());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final state = ref.watch(privacyControllerProvider);
    final controller = ref.read(privacyControllerProvider.notifier);
    final locale = ref.watch(activeContentLocaleProvider);
    final overview = state.overview;
    final offline = state.offline;
    final recording = overview?.recordingTraining;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.privacyTitle)),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: controller.load,
          // Every row is built (no lazy list): the screen is short, and the
          // settings screens all scroll one column.
          child: SingleChildScrollView(
            key: const Key('privacy-list'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AzmTokens.spaceLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (offline)
                  _OfflineNote(onRetry: controller.load)
                else if (state.load == PrivacyLoad.failed)
                  _LoadFailedNote(onRetry: controller.load),
                _SectionHeader(l10n.privacySectionDocuments),
                for (final kind in PrivacyDataScreen.documentKinds)
                  _PrivacyRow(
                    key: Key('privacy-document-${kind.wireName}'),
                    icon: Icons.description_outlined,
                    title: LegalDocumentCopy.of(kind, locale).title,
                    subtitle: _statusLine(l10n, state, kind),
                    loading:
                        overview == null && state.load == PrivacyLoad.loading,
                    onTap: () => _openDocument(context, kind),
                  ),
                const SizedBox(height: AzmTokens.spaceMd),
                _SectionHeader(l10n.privacySectionData),
                _PrivacyRow(
                  key: const Key('privacy-export'),
                  icon: Icons.download_outlined,
                  title: l10n.privacyExportRow,
                  subtitle: offline
                      ? l10n.privacyExportOffline
                      : l10n.privacyExportHint,
                  onTap: offline ? null : () => showDataExportSheet(context),
                ),
                _PrivacyRow(
                  key: const Key('privacy-reset'),
                  icon: Icons.delete_sweep_outlined,
                  title: l10n.privacyResetRow,
                  subtitle: offline
                      ? l10n.privacyResetOffline
                      : l10n.privacyResetHint,
                  destructive: true,
                  onTap: offline
                      ? null
                      : () => showAzmBottomSheet<void>(
                          context: context,
                          builder: (_) => const _ResetSheet(),
                        ),
                ),
                const SizedBox(height: AzmTokens.spaceMd),
                _SectionHeader(l10n.privacySectionConsents),
                _PrivacyRow(
                  key: const Key('privacy-recording'),
                  icon: recording == false
                      ? Icons.play_circle_outline
                      : Icons.pause_circle_outline,
                  title: recording == false
                      ? l10n.privacyResumeRecordingRow
                      : l10n.privacyStopRecordingRow,
                  subtitle: offline
                      ? l10n.privacyConsentOffline
                      : switch (recording) {
                          true => l10n.privacyRecordingOnHint,
                          false => l10n.privacyRecordingOffHint,
                          null => _statusLine(
                            l10n,
                            state,
                            LegalDocumentKind.healthNotice,
                          ),
                        },
                  loading:
                      overview == null && state.load == PrivacyLoad.loading,
                  destructive: recording == true,
                  onTap: offline || recording == null
                      ? null
                      : () => _openRecordingSheet(context, recording),
                ),
                _PrivacyRow(
                  key: const Key('privacy-withdraw-others'),
                  icon: Icons.person_remove_outlined,
                  title: l10n.privacyWithdrawOthersRow,
                  subtitle: l10n.privacyWithdrawOthersHint,
                  onTap: () => _openWithdrawOthers(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _statusLine(AppL10n l10n, PrivacyState state, LegalDocumentKind kind) {
    final overview = state.overview;
    if (overview == null) {
      return state.load == PrivacyLoad.loading
          ? l10n.privacyStatusLoading
          : l10n.privacyStatusLoadFailed;
    }
    return privacyStatusText(context, l10n, overview.of(kind));
  }

  void _openDocument(BuildContext context, LegalDocumentKind kind) {
    showAzmBottomSheet<void>(
      context: context,
      builder: (_) => _DocumentSheet(kind: kind),
    );
  }

  void _openRecordingSheet(BuildContext context, bool recording) {
    showAzmBottomSheet<void>(
      context: context,
      builder: (_) =>
          recording ? const _WithdrawHealthSheet() : const _RenewHealthSheet(),
    );
  }

  void _openWithdrawOthers(BuildContext context) {
    showAzmBottomSheet<void>(
      context: context,
      builder: (_) => const _WithdrawOthersSheet(),
    );
  }
}

/// "Accepted 22 Oct 2026", "Withdrawn 23 Oct 2026" or "Not accepted", in the
/// device's calendar with Western digits (the app-wide date convention).
String privacyStatusText(
  BuildContext context,
  AppL10n l10n,
  DocumentConsentStatus status,
) {
  final since = status.since;
  if (since == null || status.state == ConsentState.notAccepted) {
    return l10n.privacyStatusNotAccepted;
  }
  final date = (DateFormat.yMMMd(
    Localizations.localeOf(context).toLanguageTag(),
  )..useNativeDigits = false).format(since.toLocal());
  return status.state == ConsentState.accepted
      ? l10n.privacyStatusAccepted(date)
      : l10n.privacyStatusWithdrawn(date);
}

/// Opens the "Download my data" sheet (RFC-0005 §D.4).
Future<void> showDataExportSheet(BuildContext context) {
  return showAzmBottomSheet<void>(
    context: context,
    builder: (_) => const _ExportSheet(),
  );
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: context.azmSurfaces.mutedText),
        ),
      ),
    );
  }
}

/// A Settings row with a status line: the `18:4` list-row family, plus the
/// second line and the disabled look the privacy actions need offline.
class _PrivacyRow extends StatelessWidget {
  const _PrivacyRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    super.key,
    this.onTap,
    this.loading = false,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  /// The status is still loading: a skeleton bar instead of the line.
  final bool loading;

  /// The action destroys data: its icon takes the action (error) colour.
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    final theme = Theme.of(context);
    final enabled = onTap != null;
    return Semantics(
      button: enabled,
      enabled: enabled,
      label: '$title, $subtitle',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AzmTokens.spaceSmMd),
        child: Material(
          color: surfaces.card,
          borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
          child: InkWell(
            borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(
                minHeight: AzmTokens.minTapTarget,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AzmTokens.spaceMd,
                vertical: AzmTokens.spaceSmMd,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
                border: Border.all(color: surfaces.cardBorder),
              ),
              child: Opacity(
                opacity: enabled || loading ? 1 : 0.6,
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: surfaces.surfaceMuted,
                        borderRadius: BorderRadius.circular(
                          AzmTokens.radiusControl,
                        ),
                      ),
                      child: Icon(
                        icon,
                        color: destructive
                            ? theme.colorScheme.error
                            : surfaces.accent,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: AzmTokens.spaceMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(title, style: theme.textTheme.titleSmall),
                          const SizedBox(height: AzmTokens.spaceXs),
                          if (loading)
                            Container(
                              key: const Key('privacy-row-skeleton'),
                              width: 120,
                              height: 12,
                              decoration: BoxDecoration(
                                color: surfaces.surfaceMuted,
                                borderRadius: BorderRadius.circular(
                                  AzmTokens.radiusControl,
                                ),
                              ),
                            )
                          else
                            Text(
                              subtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: surfaces.mutedText,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (enabled) ...<Widget>[
                      const SizedBox(width: AzmTokens.spaceSm),
                      Icon(Icons.chevron_right, color: surfaces.mutedText),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OfflineNote extends StatelessWidget {
  const _OfflineNote({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return _Note(
      key: const Key('privacy-offline'),
      icon: Icons.wifi_off,
      text: l10n.privacyOfflineNote,
      actionLabel: l10n.actionRetry,
      onAction: onRetry,
    );
  }
}

class _LoadFailedNote extends StatelessWidget {
  const _LoadFailedNote({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return _Note(
      key: const Key('privacy-load-failed'),
      icon: Icons.error_outline,
      text: l10n.privacyLoadFailedNote,
      actionLabel: l10n.actionRetry,
      onAction: onRetry,
      error: true,
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({
    required this.icon,
    required this.text,
    required this.actionLabel,
    required this.onAction,
    super.key,
    this.error = false,
  });

  final IconData icon;
  final String text;
  final String actionLabel;
  final Future<void> Function() onAction;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = error
        ? theme.colorScheme.error
        : context.azmSurfaces.mutedText;
    return Padding(
      padding: const EdgeInsets.only(bottom: AzmTokens.spaceMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(icon, color: color),
                const SizedBox(width: AzmTokens.spaceSm),
                Expanded(child: Text(text)),
              ],
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(onPressed: onAction, child: Text(actionLabel)),
          ),
        ],
      ),
    );
  }
}

/// A document's summary and its status, with what can be done about it: the
/// health notice can be withdrawn or renewed here; the three others only by
/// deleting the account (RFC-0005 §C.2).
class _DocumentSheet extends ConsumerWidget {
  const _DocumentSheet({required this.kind});

  final LegalDocumentKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final state = ref.watch(privacyControllerProvider);
    final copy = LegalDocumentCopy.of(
      kind,
      ref.watch(activeContentLocaleProvider),
    );
    final overview = state.overview;
    final status = overview?.of(kind);
    return AzmBottomSheetScaffold(
      title: copy.title,
      bodyKey: Key('privacy-document-sheet-${kind.wireName}'),
      children: <Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        Text(copy.summary),
        const SizedBox(height: AzmTokens.spaceMd),
        Text(
          status == null
              ? l10n.privacyStatusLoadFailed
              : privacyStatusText(context, l10n, status),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: AzmTokens.spaceMd),
        if (kind == LegalDocumentKind.healthNotice) ...<Widget>[
          if (status != null)
            _FullWidthButton(
              key: const Key('privacy-document-health-action'),
              label: status.state == ConsentState.accepted
                  ? l10n.privacyStopRecordingRow
                  : l10n.privacyResumeRecordingRow,
              onPressed: state.offline
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      showAzmBottomSheet<void>(
                        context: context,
                        builder: (_) => status.state == ConsentState.accepted
                            ? const _WithdrawHealthSheet()
                            : const _RenewHealthSheet(),
                      );
                    },
            ),
          if (state.offline) _ConnectLine(l10n.privacyConsentOffline),
        ] else ...<Widget>[
          Text(l10n.privacyWithdrawMeansDeletion),
          const SizedBox(height: AzmTokens.spaceMd),
          _GoToDeleteAccountButton(),
        ],
      ],
    );
  }
}

class _GoToDeleteAccountButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      key: const Key('privacy-go-to-delete-account'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
      ),
      onPressed: () {
        final router = GoRouter.of(context);
        Navigator.of(context).pop();
        router.go(
          '${AzmRoutes.profilePath}/${AzmRoutes.profileAccountPath}'
          '/${AzmRoutes.profileAccountDeletePath}',
        );
      },
      child: Text(AppL10n.of(context).privacyGoToDeleteAccount),
    );
  }
}

/// RFC-0005 §C.2: withdrawing the terms, the privacy notice or the age
/// confirmation is account deletion; one tap to SET-12.
class _WithdrawOthersSheet extends StatelessWidget {
  const _WithdrawOthersSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return AzmBottomSheetScaffold(
      title: l10n.privacyWithdrawOthersTitle,
      bodyKey: const Key('privacy-withdraw-others-sheet'),
      children: <Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        Text(l10n.privacyWithdrawOthersBody),
        const SizedBox(height: AzmTokens.spaceMd),
        _GoToDeleteAccountButton(),
        const SizedBox(height: AzmTokens.spaceSm),
        _CancelButton(onPressed: () => Navigator.of(context).pop()),
      ],
    );
  }
}

/// Where a confirmation sheet is.
enum _SheetPhase { confirm, working, done }

/// The shared body of the three confirmation sheets: an explanation, an
/// explicit checkbox, the action (destructive or not), its error line, and a
/// success view. The client id is created once per sheet so every retry
/// replays the same write.
///
/// [_HealthConnectStep] says which RFC-0006 §F.3 step follows the server
/// action.
enum _HealthConnectStep { reset, withdrawal }

class _ConfirmSheet extends ConsumerStatefulWidget {
  const _ConfirmSheet({
    required this.sheetKey,
    required this.title,
    required this.body,
    required this.confirmLabel,
    required this.actionLabel,
    required this.doneTitle,
    required this.doneBody,
    required this.run,
    this.destructive = true,
    this.offerExport = false,
    this.rateLimitedText,
    this.healthConnect,
  });

  final String sheetKey;
  final String title;
  final List<String> body;
  final String confirmLabel;
  final String actionLabel;
  final String doneTitle;
  final String doneBody;
  final bool destructive;
  final bool offerExport;

  /// The text of `RATE_LIMITED`, from its retry-after hours.
  final String Function(int hours)? rateLimitedText;

  /// RFC-0006 §F.3 (HC1): the Health Connect step that follows a confirmed
  /// reset or withdrawal, with the unticked removal checkbox; null for none.
  final _HealthConnectStep? healthConnect;

  final Future<PrivacyActionResult> Function(
    PrivacyController controller,
    String clientId,
  )
  run;

  @override
  ConsumerState<_ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends ConsumerState<_ConfirmSheet> {
  final String _clientId = ClientIds.newId();
  _SheetPhase _phase = _SheetPhase.confirm;
  bool _confirmed = false;
  String? _error;
  bool _removeFromHealthConnect = false;
  HealthConnectRemoval? _healthConnectRemoval;

  Future<void> _submit() async {
    final l10n = AppL10n.of(context);
    setState(() {
      _phase = _SheetPhase.working;
      _error = null;
    });
    final healthConnect = ref.read(healthConnectControllerProvider.notifier);
    final result = await widget.run(
      ref.read(privacyControllerProvider.notifier),
      _clientId,
    );
    // §F.3: Health Connect only after the server confirmed; its failure
    // never undoes the server action.
    if (result is PrivacyActionDone) {
      final remove = _removeFromHealthConnect;
      _healthConnectRemoval = switch (widget.healthConnect) {
        null => null,
        _HealthConnectStep.reset => await healthConnect.afterTrainingReset(
          removeRecords: remove,
        ),
        _HealthConnectStep.withdrawal =>
          await healthConnect.afterHealthNoticeWithdrawn(removeRecords: remove),
      };
    }
    if (!mounted) return;
    setState(() {
      switch (result) {
        case PrivacyActionDone():
          _phase = _SheetPhase.done;
        case PrivacyActionOffline():
          _phase = _SheetPhase.confirm;
        case PrivacyActionRateLimited(:final retryAfter):
          _phase = _SheetPhase.confirm;
          final text = widget.rateLimitedText ?? l10n.privacyRateLimited;
          _error = text(_hoursOf(retryAfter));
        case PrivacyActionStateChanged():
          _phase = _SheetPhase.confirm;
          _error = l10n.privacyStateChanged;
        case PrivacyActionFailed(:final failure):
          _phase = _SheetPhase.confirm;
          _error = l10n.privacyActionFailed(failure.localizedMessage(l10n));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final offline = ref.watch(privacyControllerProvider).offline;
    if (_phase == _SheetPhase.done) {
      final healthConnectLine = healthConnectRemovalMessage(
        l10n,
        _healthConnectRemoval,
      );
      return AzmBottomSheetScaffold(
        title: widget.doneTitle,
        bodyKey: Key('${widget.sheetKey}-done'),
        children: <Widget>[
          const SizedBox(height: AzmTokens.spaceSm),
          Semantics(liveRegion: true, child: Text(widget.doneBody)),
          if (healthConnectLine != null) ...<Widget>[
            const SizedBox(height: AzmTokens.spaceSm),
            Text(
              healthConnectLine,
              key: Key('${widget.sheetKey}-health-connect'),
            ),
          ],
          const SizedBox(height: AzmTokens.spaceMd),
          FilledButton(
            key: Key('${widget.sheetKey}-close'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.actionDone),
          ),
        ],
      );
    }
    final working = _phase == _SheetPhase.working;
    final error = _error;
    return PopScope(
      canPop: !working,
      child: AzmBottomSheetScaffold(
        title: widget.title,
        bodyKey: Key(widget.sheetKey),
        children: <Widget>[
          for (final paragraph in widget.body) ...<Widget>[
            const SizedBox(height: AzmTokens.spaceSm),
            Text(paragraph),
          ],
          if (widget.offerExport)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: Key('${widget.sheetKey}-export-first'),
                onPressed: working || offline
                    ? null
                    : () => showDataExportSheet(context),
                icon: const Icon(Icons.download_outlined),
                label: Text(l10n.privacyExportFirst),
              ),
            ),
          CheckboxListTile(
            key: Key('${widget.sheetKey}-confirm'),
            value: _confirmed,
            onChanged: working
                ? null
                : (value) => setState(() => _confirmed = value ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(widget.confirmLabel),
          ),
          if (widget.healthConnect != null)
            HealthConnectRemovalCheckbox(
              value: _removeFromHealthConnect,
              onChanged: (value) =>
                  setState(() => _removeFromHealthConnect = value),
              enabled: !working,
            ),
          if (offline)
            _ConnectLine(l10n.privacyConnectToContinue)
          else if (error != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
                child: Text(
                  error,
                  key: Key('${widget.sheetKey}-error'),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ),
          FilledButton(
            key: Key('${widget.sheetKey}-submit'),
            style: FilledButton.styleFrom(
              backgroundColor: widget.destructive
                  ? theme.colorScheme.error
                  : null,
              foregroundColor: widget.destructive
                  ? theme.colorScheme.onError
                  : null,
              minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
            ),
            onPressed: _confirmed && !working && !offline ? _submit : null,
            child: working
                ? Semantics(
                    label: l10n.privacyWorking,
                    child: const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : Text(
                    offline
                        ? l10n.privacyConnectAction
                        : error != null
                        ? l10n.actionRetry
                        : widget.actionLabel,
                  ),
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          _CancelButton(
            onPressed: working ? null : () => Navigator.of(context).pop(),
          ),
          if (offline)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: Key('${widget.sheetKey}-retry-connection'),
                onPressed: ref.read(privacyControllerProvider.notifier).load,
                child: Text(l10n.actionRetry),
              ),
            ),
        ],
      ),
    );
  }
}

int _hoursOf(Duration? retryAfter) {
  final seconds = retryAfter?.inSeconds ?? 0;
  final hours = (seconds / 3600).ceil();
  return hours < 1 ? 1 : hours;
}

/// RFC-0005 §C.5: "Stop recording my training". The server destroys the
/// training and body records with the withdrawal; this device then drops
/// its copies.
class _WithdrawHealthSheet extends StatelessWidget {
  const _WithdrawHealthSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return _ConfirmSheet(
      sheetKey: 'privacy-withdraw-sheet',
      title: l10n.privacyWithdrawTitle,
      body: <String>[
        l10n.privacyWithdrawStops,
        l10n.privacyWithdrawDestroys,
        l10n.privacyWithdrawKeeps,
      ],
      offerExport: true,
      confirmLabel: l10n.privacyWithdrawConfirm,
      actionLabel: l10n.privacyWithdrawAction,
      doneTitle: l10n.privacyWithdrawDoneTitle,
      doneBody: l10n.privacyWithdrawDoneBody,
      rateLimitedText: l10n.privacyChangeRateLimited,
      healthConnect: _HealthConnectStep.withdrawal,
      run: (controller, id) => controller.withdrawHealthNotice(id),
    );
  }
}

/// RFC-0005 §C.5: "Resume recording" (the re-consent sheet), with the
/// health notice summary and an unticked checkbox.
class _RenewHealthSheet extends ConsumerWidget {
  const _RenewHealthSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final copy = LegalDocumentCopy.of(
      LegalDocumentKind.healthNotice,
      ref.watch(activeContentLocaleProvider),
    );
    return _ConfirmSheet(
      sheetKey: 'privacy-renew-sheet',
      title: l10n.privacyRenewTitle,
      body: <String>[copy.summary, l10n.privacyRenewBody],
      destructive: false,
      confirmLabel: l10n.privacyRenewConfirm,
      actionLabel: l10n.privacyRenewAction,
      doneTitle: l10n.privacyRenewDoneTitle,
      doneBody: l10n.privacyRenewDoneBody,
      rateLimitedText: l10n.privacyChangeRateLimited,
      run: (controller, id) => controller.renewHealthNotice(id),
    );
  }
}

/// SET-10 "Reset Progress Confirmation" (`85:108`, un-deferred by D-042 Q-6).
class _ResetSheet extends StatelessWidget {
  const _ResetSheet();

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return _ConfirmSheet(
      sheetKey: 'privacy-reset-sheet',
      title: l10n.privacyResetTitle,
      body: <String>[l10n.privacyResetBody, l10n.privacyResetKeeps],
      offerExport: true,
      confirmLabel: l10n.privacyResetConfirm,
      actionLabel: l10n.privacyResetAction,
      doneTitle: l10n.privacyResetDoneTitle,
      doneBody: l10n.privacyResetDoneBody,
      healthConnect: _HealthConnectStep.reset,
      run: (controller, _) => controller.deleteTrainingHistory(),
    );
  }
}

/// RFC-0005 §D.4: "Download my data".
class _ExportSheet extends ConsumerStatefulWidget {
  const _ExportSheet();

  @override
  ConsumerState<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends ConsumerState<_ExportSheet> {
  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(dataExportControllerProvider);
    final controller = ref.read(dataExportControllerProvider.notifier);
    final language = Localizations.localeOf(context).languageCode;
    void start() => controller.start(l10n, language);
    void close() {
      controller.finish();
      Navigator.of(context).pop();
    }

    final busy =
        state.phase == DataExportPhase.preparing ||
        state.phase == DataExportPhase.sharing;

    final List<Widget> children = switch (state.phase) {
      DataExportPhase.intro => <Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        Text(l10n.privacyExportIncluded),
        const SizedBox(height: AzmTokens.spaceSm),
        Text(l10n.privacyExportExcluded),
        const SizedBox(height: AzmTokens.spaceSm),
        Text(l10n.privacyExportFiles),
        const SizedBox(height: AzmTokens.spaceSm),
        Text(
          l10n.privacyExportWarning,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AzmTokens.spaceMd),
        _FullWidthButton(
          key: const Key('privacy-export-start'),
          label: l10n.privacyExportAction,
          onPressed: start,
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        _CancelButton(onPressed: close),
      ],
      DataExportPhase.preparing || DataExportPhase.sharing => <Widget>[
        const SizedBox(height: AzmTokens.spaceMd),
        Semantics(
          liveRegion: true,
          child: Row(
            key: const Key('privacy-export-preparing'),
            children: <Widget>[
              const SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              const SizedBox(width: AzmTokens.spaceMd),
              Expanded(
                child: Text(switch (state) {
                  DataExportState(phase: DataExportPhase.sharing) =>
                    l10n.privacyExportSharing,
                  DataExportState(retrying: true) => l10n.exportPageRetrying,
                  DataExportState(sessions: 0) => l10n.privacyExportPreparing,
                  _ => l10n.exportPagePreparingSessions(state.sessions),
                }),
              ),
            ],
          ),
        ),
        const SizedBox(height: AzmTokens.spaceMd),
        if (state.phase == DataExportPhase.preparing)
          _CancelButton(
            key: const Key('privacy-export-cancel'),
            onPressed: controller.cancel,
          ),
      ],
      DataExportPhase.ready => <Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        Semantics(
          liveRegion: true,
          child: Text(
            l10n.privacyExportReadyBody,
            key: const Key('privacy-export-ready'),
          ),
        ),
        const SizedBox(height: AzmTokens.spaceMd),
        _FullWidthButton(
          key: const Key('privacy-export-share-again'),
          label: l10n.privacyExportShareAgain,
          onPressed: () => controller.shareAgain(l10n),
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        _DoneButton(onPressed: close),
      ],
      DataExportPhase.shared => <Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        Semantics(
          liveRegion: true,
          child: Text(
            l10n.privacyExportSharedBody,
            key: const Key('privacy-export-shared'),
          ),
        ),
        const SizedBox(height: AzmTokens.spaceMd),
        _DoneButton(onPressed: close),
      ],
      DataExportPhase.offline => <Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        _ConnectLine(
          l10n.privacyExportOffline,
          key: const Key('privacy-export-offline'),
        ),
        _FullWidthButton(
          key: const Key('privacy-export-retry'),
          label: l10n.actionRetry,
          onPressed: start,
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        _CancelButton(onPressed: close),
      ],
      DataExportPhase.rateLimited => <Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        Semantics(
          liveRegion: true,
          child: Text(
            l10n.privacyExportRateLimited(_hoursOf(state.retryAfter)),
            key: const Key('privacy-export-rate-limited'),
          ),
        ),
        const SizedBox(height: AzmTokens.spaceMd),
        _DoneButton(onPressed: close),
      ],
      DataExportPhase.tooLarge => <Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        Semantics(
          liveRegion: true,
          child: Text(
            l10n.privacyExportTooLarge(azmSupportEmail),
            key: const Key('privacy-export-too-large'),
          ),
        ),
        const SizedBox(height: AzmTokens.spaceMd),
        _DoneButton(onPressed: close),
      ],
      DataExportPhase.failed => <Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        Semantics(
          liveRegion: true,
          child: Text(
            state.serverError
                ? l10n.privacyExportTimedOut
                : l10n.privacyExportFailed(
                    state.failure!.localizedMessage(l10n),
                  ),
            key: const Key('privacy-export-failed'),
            style: TextStyle(color: theme.colorScheme.error),
          ),
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        Text(
          l10n.privacyExportSupport(azmSupportEmail),
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.azmSurfaces.mutedText,
          ),
        ),
        const SizedBox(height: AzmTokens.spaceMd),
        _FullWidthButton(
          key: const Key('privacy-export-retry'),
          label: l10n.actionRetry,
          onPressed: start,
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        _CancelButton(onPressed: close),
      ],
    };

    return PopScope(
      canPop: !busy,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) controller.finish();
      },
      child: AzmBottomSheetScaffold(
        title: switch (state.phase) {
          DataExportPhase.ready => l10n.privacyExportReadyTitle,
          DataExportPhase.shared => l10n.privacyExportSharedTitle,
          _ => l10n.privacyExportTitle,
        },
        bodyKey: const Key('privacy-export-sheet'),
        children: children,
      ),
    );
  }
}

class _ConnectLine extends StatelessWidget {
  const _ConnectLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final muted = context.azmSurfaces.mutedText;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.wifi_off, color: muted),
            const SizedBox(width: AzmTokens.spaceSm),
            Expanded(child: Text(text)),
          ],
        ),
      ),
    );
  }
}

class _FullWidthButton extends StatelessWidget {
  const _FullWidthButton({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
      ),
      onPressed: onPressed,
      child: Text(label),
    );
  }
}

class _CancelButton extends StatelessWidget {
  const _CancelButton({required this.onPressed, super.key});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
      ),
      onPressed: onPressed,
      child: Text(AppL10n.of(context).actionCancel),
    );
  }
}

class _DoneButton extends StatelessWidget {
  const _DoneButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      key: const Key('privacy-export-done'),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
      ),
      onPressed: onPressed,
      child: Text(AppL10n.of(context).actionDone),
    );
  }
}
