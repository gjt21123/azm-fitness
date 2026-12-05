import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/ui/azm_controls.dart';
import '../../../core/ui/azm_bottom_sheet.dart';
import '../../../core/ui/azm_card.dart';
import '../../../core/ui/azm_text.dart';
import '../../progress/application/body_metrics.dart';
import '../application/health_connect_controller.dart';
import '../domain/health_connect_document.dart';

/// 1.8.0 `p117`'s Health Connect tile, measured by HC1 in
/// `key/p117-settings-top.jpg` (RP1b left it unsampled): unlike the other
/// rows it is not a coloured tile but a white one with a hairline edge,
/// carrying Health Connect's multi-colour mark. AZM does not copy that
/// third-party mark (RFC-0006 §G.1): its own heart glyph takes the mark's
/// blue. Category colours like `AzmSettingsTileColors`: the same in both
/// themes.
abstract final class HealthConnectTileColors {
  /// The tile fill (median `#FCFCFC`–`#FFFFFF` across the tile).
  static const Color fill = Color(0xFFFFFFFF);

  /// The 1 dp edge (the ring's darkest flat pixels).
  static const Color edge = Color(0xFFEEEFF2);

  /// The glyph: the mark's blue (median of its saturated pixels).
  static const Color glyph = Color(0xFF567ED8);
}

/// RFC-0006 §G.1–§G.2: "Sync to Health Connect", the Settings row (p117:
/// the white tile, the title, the switch, and the chevron at the end) and
/// the result row (`d057`, the same row in the result card).
///
/// Hidden when the flag is off or Health Connect is unavailable
/// (`SDK_UNAVAILABLE`). The title, the switch state and the state line are
/// read in that order as one control; the state line names every state in
/// words, so nothing depends on colour.
///
/// HC2 (RFC-0006 A1 §C.2, §G): the on line says what is shared, and in
/// Settings ([offersBodyCard]) an HC1 user sees the one-time "Sync weight
/// and height too?" card under the row; the result card never shows it.
class HealthConnectRow extends ConsumerWidget {
  const HealthConnectRow({
    super.key,
    this.showDivider = false,
    this.offersBodyCard = true,
  });

  final bool showDivider;
  final bool offersBodyCard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(healthConnectFlagProvider)) return const SizedBox.shrink();
    final state = ref.watch(healthConnectControllerProvider);
    final row = state.row;
    if (row == HealthConnectRowState.hidden) return const SizedBox.shrink();

    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final dark = theme.brightness == Brightness.dark;
    final controller = ref.read(healthConnectControllerProvider.notifier);
    final loading = row == HealthConnectRowState.loading;
    final on = switch (row) {
      HealthConnectRowState.on ||
      HealthConnectRowState.onWithoutCalories ||
      HealthConnectRowState.pending ||
      HealthConnectRowState.writeFailed => true,
      _ => false,
    };
    final String? line = switch (row) {
      HealthConnectRowState.hidden || HealthConnectRowState.loading => null,
      HealthConnectRowState.installOrUpdate => l10n.healthConnectStateInstall,
      HealthConnectRowState.off ||
      HealthConnectRowState.cancelledTwice => l10n.healthConnectStateOff,
      HealthConnectRowState.on => _onLine(l10n, state),
      HealthConnectRowState.onWithoutCalories =>
        l10n.healthConnectStateNoCalories,
      HealthConnectRowState.pending => l10n.healthConnectStatePending(
        state.document.outbox.length,
      ),
      HealthConnectRowState.revoked => l10n.healthConnectStateRevoked,
      HealthConnectRowState.writeFailed => l10n.healthConnectStateFailed,
    };
    final enabled = !loading && !state.busy;
    void toggle(bool value) {
      if (!enabled) return;
      unawaited(
        value ? turnOnHealthConnect(context, ref) : _turnOff(context, ref),
      );
    }

    final tile = Container(
      width: AzmTokens.iconTileSize,
      height: AzmTokens.iconTileSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: HealthConnectTileColors.fill,
        borderRadius: BorderRadius.circular(AzmTokens.radiusControl),
        border: Border.all(color: HealthConnectTileColors.edge),
      ),
      child: const Icon(
        Icons.monitor_heart,
        color: HealthConnectTileColors.glyph,
        size: 20,
      ),
    );

    final mainRow = MergeSemantics(
      child: InkWell(
        key: const Key('health-connect-row'),
        onTap: enabled ? () => toggle(!on) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AzmTokens.spaceMd),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: AzmTokens.listRowHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AzmTokens.spaceSm),
              child: Row(
                children: <Widget>[
                  ExcludeSemantics(child: tile),
                  const SizedBox(width: AzmTokens.spaceMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          l10n.healthConnectRowLabel,
                          style: theme.textTheme.bodyLarge,
                        ),
                        if (line != null)
                          Text(
                            line,
                            key: const Key('health-connect-state'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: surfaces.mutedText,
                            ),
                          ),
                      ],
                    ),
                  ),
                  // DR4 (DR10b-F01): the reference's compact switch (p117).
                  AzmSwitch(
                    switchKey: const Key('health-connect-switch'),
                    value: on,
                    onChanged: enabled ? toggle : null,
                  ),
                  // p117 keeps its chevron beside the switch; the row is one
                  // control, so the chevron is decoration.
                  ExcludeSemantics(
                    child: Icon(
                      Icons.chevron_right,
                      color: dark ? AzmTokens.mutedOnDark : AzmTokens.chevron,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final Widget? action = switch (row) {
      HealthConnectRowState.installOrUpdate => _PanelAction(
        key: const Key('health-connect-install'),
        label: l10n.healthConnectStateInstall,
        onPressed: controller.openPlayStore,
      ),
      HealthConnectRowState.cancelledTwice => _Panel(
        key: const Key('health-connect-insufficient'),
        text: l10n.healthConnectInsufficient,
        actionLabel: l10n.healthConnectOpen,
        onPressed: controller.openHealthConnect,
      ),
      HealthConnectRowState.revoked => _PanelAction(
        key: const Key('health-connect-open'),
        label: l10n.healthConnectOpen,
        onPressed: controller.openHealthConnect,
      ),
      HealthConnectRowState.onWithoutCalories => _PanelAction(
        key: const Key('health-connect-manage'),
        label: l10n.healthConnectManage,
        onPressed: controller.openHealthConnect,
      ),
      // §C.3 step 7: a programmatic revocation shows in Health Connect only
      // after a restart, so the off state still offers its settings.
      HealthConnectRowState.off when state.exerciseGranted => _PanelAction(
        key: const Key('health-connect-manage'),
        label: l10n.healthConnectManage,
        onPressed: controller.openHealthConnect,
      ),
      HealthConnectRowState.writeFailed => _PanelAction(
        key: const Key('health-connect-dismiss'),
        label: l10n.healthConnectDismiss,
        onPressed: controller.dismissFailure,
      ),
      _ => null,
    };
    final Widget? bodyCard = offersBodyCard && state.showsBodyCard
        ? _BodyCard(
            busy: state.busy,
            onAllow: controller.allowBody,
            onNotNow: controller.dismissBodyCard,
          )
        : null;

    return Material(
      color: surfaces.card,
      child: DecoratedBox(
        decoration: showDivider
            ? BoxDecoration(
                border: Border(bottom: BorderSide(color: surfaces.divider)),
              )
            : const BoxDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[mainRow, ?action, ?bodyCard],
        ),
      ),
    );
  }

  /// A1 §C.2/§G: the on line names what is shared, replacing HC1's "On ·
  /// last saved …" (HC2-D03).
  static String _onLine(AppL10n l10n, HealthConnectState state) {
    final weight = state.shares(HealthConnectBodyType.weight);
    final height = state.shares(HealthConnectBodyType.height);
    if (weight && height) return l10n.hc2StateWorkoutsWeightHeight;
    if (weight) return l10n.hc2StateWorkoutsWeight;
    if (height) return l10n.hc2StateWorkoutsHeight;
    return l10n.hc2StateWorkoutsOnly;
  }
}

/// A1 §C.2: the one-time card for an HC1 user. "Allow weight and height"
/// opens Health Connect's screen for the four body permissions; "Not now"
/// keeps workouts only. Never a system prompt by itself.
class _BodyCard extends StatelessWidget {
  const _BodyCard({
    required this.busy,
    required this.onAllow,
    required this.onNotNow,
  });

  final bool busy;
  final Future<void> Function() onAllow;
  final Future<void> Function() onNotNow;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    return Padding(
      key: const Key('health-connect-body-card'),
      padding: const EdgeInsetsDirectional.only(
        start: AzmTokens.spaceMd * 2 + AzmTokens.iconTileSize,
        end: AzmTokens.spaceMd,
        bottom: AzmTokens.spaceSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            container: true,
            header: true,
            child: Text(
              l10n.hc2AllowBodyCardTitle,
              style: theme.textTheme.titleSmall,
            ),
          ),
          const SizedBox(height: AzmTokens.spaceXs),
          Text(l10n.hc2AllowBodyCardBody, style: theme.textTheme.bodyMedium),
          const SizedBox(height: AzmTokens.spaceXs),
          Wrap(
            spacing: AzmTokens.spaceSm,
            children: <Widget>[
              TextButton(
                key: const Key('health-connect-body-allow'),
                onPressed: busy ? null : () => unawaited(onAllow()),
                child: Text(l10n.hc2AllowBodyCardAllow),
              ),
              TextButton(
                key: const Key('health-connect-body-not-now'),
                onPressed: busy ? null : () => unawaited(onNotNow()),
                child: Text(l10n.hc2AllowBodyCardNotNow),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The result screen's card (§G.1, `d057`): [HealthConnectRow] in a card
/// under weight and BMI, with its [padding]; nothing at all when the row is
/// hidden.
class HealthConnectResultCard extends ConsumerWidget {
  const HealthConnectResultCard({required this.padding, super.key});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(healthConnectFlagProvider) ||
        ref.watch(healthConnectControllerProvider).row ==
            HealthConnectRowState.hidden) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: padding,
      child: AzmCard(
        key: const Key('summary-health-connect'),
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
          child: const HealthConnectRow(offersBodyCard: false),
        ),
      ),
    );
  }
}

/// Turning the switch on (§C.3): the explanation first when AZM has not
/// been granted, then Health Connect's own screen.
Future<void> turnOnHealthConnect(
  BuildContext context,
  WidgetRef ref, {
  bool onboarding = false,
}) async {
  final controller = ref.read(healthConnectControllerProvider.notifier);
  if (onboarding) {
    // Entering the body step is passive. Only Continue may enable syncing.
    if (!await controller.canOfferOnboarding() || !context.mounted) return;
  } else {
    final first = await controller.enable(explained: false);
    if (first != HealthConnectEnableResult.needsExplanation) return;
    if (!context.mounted) return;
  }
  // HC2: the longer A1 §G copy no longer fits above the bottom bar, so the
  // sheet opens over it (as PF5's body sheets do).
  final go = await showAzmBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    tall: onboarding,
    builder: (_) => HealthConnectExplanationSheet(onboarding: onboarding),
  );
  if (go ?? false) await controller.enable(explained: true);
}

Future<void> _turnOff(BuildContext context, WidgetRef ref) async {
  final state = ref.read(healthConnectControllerProvider);
  final controller = ref.read(healthConnectControllerProvider.notifier);
  if (!state.syncing) {
    // Nothing is held (revoked, or never granted): switch off quietly.
    await controller.disconnect(removeRecords: false);
    return;
  }
  final remove = await showAzmBottomSheet<bool>(
    context: context,
    builder: (_) => const _DisconnectSheet(),
  );
  if (remove == null) return;
  await controller.disconnect(removeRecords: remove);
}

/// §G.3: AZM's prominent disclosure, before any system screen. "Not now"
/// leaves the switch off.
///
/// HC2 (A1 §G): the body says what is written and read; account holders also
/// read where the weight log is stored.
class HealthConnectExplanationSheet extends ConsumerWidget {
  const HealthConnectExplanationSheet({super.key, this.onboarding = false});

  final bool onboarding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final account =
        ref.watch(bodyMetricsAccessProvider) != BodyMetricsAccess.device;
    const bodyKey = Key('health-connect-explanation');
    final buttonMinSize = Size.fromHeight(
      onboarding ? 63 : AzmTokens.minTapTarget,
    );
    final contents = <Widget>[
      Text(l10n.hc2ExplainBody),
      if (account) ...<Widget>[
        const SizedBox(height: AzmTokens.spaceSm),
        Text(
          l10n.hc2ExplainServerNote,
          key: const Key('health-connect-server-note'),
        ),
      ],
      const SizedBox(height: AzmTokens.spaceSm),
      Text(l10n.healthConnectExplainCalories),
      const SizedBox(height: AzmTokens.spaceSm),
      Text(l10n.healthConnectKeepNote),
      if (onboarding) ...[
        const SizedBox(height: 24),
        const _ConnectionIllustration(),
      ],
      SizedBox(height: onboarding ? 32 : AzmTokens.spaceMd),
      FilledButton(
        key: const Key('health-connect-continue'),
        style: FilledButton.styleFrom(minimumSize: buttonMinSize),
        onPressed: () => Navigator.of(context).pop(true),
        child: Text(l10n.healthConnectExplainContinue),
      ),
      SizedBox(height: onboarding ? 16 : AzmTokens.spaceSm),
      OutlinedButton(
        key: const Key('health-connect-not-now'),
        style: OutlinedButton.styleFrom(minimumSize: buttonMinSize),
        onPressed: () => Navigator.of(context).pop(false),
        child: Text(l10n.healthConnectExplainNotNow),
      ),
    ];
    if (!onboarding) {
      return AzmBottomSheetScaffold(
        title: l10n.healthConnectExplainTitle,
        bodyKey: bodyKey,
        children: contents,
      );
    }
    final media = MediaQuery.of(context);
    final compact = media.size.width < 360;
    final side = compact ? 16.0 : 27.0;
    final typography = Theme.of(context).textTheme;
    // Leave the body step visible at large type. SafeArea contributes the
    // system part of the reference's 48 dp bottom clearance.
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: math.max(0.0, media.size.height - 32),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            side,
            32,
            side,
            math.max(24.0, 48 - media.padding.bottom),
          ),
          child: Column(
            key: bodyKey,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.healthConnectExplainTitle,
                  textAlign: TextAlign.center,
                  style: compact
                      ? typography.sheetTitle
                      : typography.headlineMedium,
                ),
              ),
              const SizedBox(height: 16),
              ...contents,
            ],
          ),
        ),
      ),
    );
  }
}

/// The disclosure names both parties, so d012's connection is decorative.
class _ConnectionIllustration extends StatelessWidget {
  const _ConnectionIllustration();

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AzmTokens.radiusControl);
    return ExcludeSemantics(
      child: Row(
        key: const Key('health-connect-connection-marks'),
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 75,
            height: 75,
            decoration: BoxDecoration(
              borderRadius: radius,
              color: HealthConnectTileColors.fill,
              border: Border.all(color: HealthConnectTileColors.edge),
            ),
            child: const Icon(
              Icons.monitor_heart,
              size: 40,
              color: HealthConnectTileColors.glyph,
            ),
          ),
          const SizedBox(width: 21),
          Icon(
            Icons.swap_horiz,
            size: 25,
            color: context.azmSurfaces.mutedText,
          ),
          const SizedBox(width: 21),
          ClipRRect(
            borderRadius: radius,
            child: Image.asset(
              'assets/brand/app_icon_512.png',
              width: 75,
              height: 75,
            ),
          ),
        ],
      ),
    );
  }
}

/// §C.3 step 7: "Disconnect", with the §F.2 checkbox (unticked). Pops with
/// the checkbox value, or null when cancelled.
class _DisconnectSheet extends StatefulWidget {
  const _DisconnectSheet();

  @override
  State<_DisconnectSheet> createState() => _DisconnectSheetState();
}

class _DisconnectSheetState extends State<_DisconnectSheet> {
  bool _remove = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return AzmBottomSheetScaffold(
      title: l10n.healthConnectDisconnectTitle,
      bodyKey: const Key('health-connect-disconnect'),
      children: <Widget>[
        Text(l10n.healthConnectDisconnectBody),
        HealthConnectRemovalCheckbox.visible(
          value: _remove,
          onChanged: (value) => setState(() => _remove = value),
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        FilledButton(
          key: const Key('health-connect-disconnect-confirm'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
          ),
          onPressed: () => Navigator.of(context).pop(_remove),
          child: Text(l10n.healthConnectDisconnectAction),
        ),
        const SizedBox(height: AzmTokens.spaceSm),
        OutlinedButton(
          key: const Key('health-connect-disconnect-cancel'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(AzmTokens.minTapTarget),
          ),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionCancel),
        ),
      ],
    );
  }
}

/// §F.2/§F.3: "Also remove the workouts, weight and height AZM saved to
/// Health Connect on this phone" (A1 §F), unticked, with Health Connect's own
/// deletion path under it. With [workoutsOnly] (Restart progress, A1 §F) it
/// keeps HC1's workouts-only wording. Inside the
/// SET-12, SET-10 and withdrawal sheets it is shown only while the switch
/// is on and the exercise permission is held ([HealthConnectRemovalCheckbox]),
/// because only then can AZM delete anything.
class HealthConnectRemovalCheckbox extends ConsumerWidget {
  const HealthConnectRemovalCheckbox({
    required this.value,
    required this.onChanged,
    super.key,
    this.enabled = true,
    this.workoutsOnly = false,
  }) : _always = false;

  const HealthConnectRemovalCheckbox.visible({
    required this.value,
    required this.onChanged,
    super.key,
    this.enabled = true,
    this.workoutsOnly = false,
  }) : _always = true;

  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;
  final bool workoutsOnly;
  final bool _always;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!_always && !healthConnectOffersRemoval(ref)) {
      return const SizedBox.shrink();
    }
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    return Column(
      key: const Key('health-connect-remove'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        CheckboxListTile(
          key: const Key('health-connect-remove-checkbox'),
          value: value,
          onChanged: enabled ? (next) => onChanged(next ?? false) : null,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(
            workoutsOnly
                ? l10n.healthConnectRemoveCheckbox
                : l10n.hc2RemoveCheckboxAll,
          ),
        ),
        Text(
          l10n.healthConnectKeepNote,
          style: theme.textTheme.bodySmall?.copyWith(
            color: context.azmSurfaces.mutedText,
          ),
        ),
      ],
    );
  }
}

/// Whether the §F.2 checkbox belongs in a deletion flow right now.
bool healthConnectOffersRemoval(WidgetRef ref) =>
    ref.watch(healthConnectFlagProvider) &&
    ref.watch(healthConnectControllerProvider).offersRemoval;

/// The done copy's Health Connect line (§F.2), or null when nothing was
/// connected.
String? healthConnectRemovalMessage(
  AppL10n l10n,
  HealthConnectRemoval? removal,
) {
  return switch (removal) {
    null || HealthConnectRemoval.notConnected => null,
    HealthConnectRemoval.removed => l10n.healthConnectRemoved,
    HealthConnectRemoval.kept => l10n.healthConnectKeepNote,
    HealthConnectRemoval.failed =>
      '${l10n.healthConnectRemoveFailed} ${l10n.healthConnectKeepNote}',
  };
}

class _PanelAction extends StatelessWidget {
  const _PanelAction({required this.label, required this.onPressed, super.key});

  final String label;
  final Future<void> Function() onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: AzmTokens.spaceMd + AzmTokens.iconTileSize,
        end: AzmTokens.spaceMd,
        bottom: AzmTokens.spaceSm,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          onPressed: () => unawaited(onPressed()),
          child: Text(label),
        ),
      ),
    );
  }
}

/// §C.3 step 5: the insufficient-access panel after two cancels.
class _Panel extends StatelessWidget {
  const _Panel({
    required this.text,
    required this.actionLabel,
    required this.onPressed,
    super.key,
  });

  final String text;
  final String actionLabel;
  final Future<void> Function() onPressed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: AzmTokens.spaceMd * 2 + AzmTokens.iconTileSize,
        end: AzmTokens.spaceMd,
        bottom: AzmTokens.spaceSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(liveRegion: true, child: Text(text)),
          TextButton(
            onPressed: () => unawaited(onPressed()),
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}
