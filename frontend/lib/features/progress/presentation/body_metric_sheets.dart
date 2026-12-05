import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/state/unit_system.dart';
import '../../../app/theme/azm_scale.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/models/profile.dart';
import '../../../core/ui/azm_bottom_sheet.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../privacy/presentation/privacy_data_screen.dart';
import '../../health_connect/application/health_connect_controller.dart'
    show healthConnectImportedWeightDaysProvider;
import '../../health_connect/domain/health_connect_document.dart'
    show healthConnectLocalDate;
import '../application/body_metrics.dart';
import '../application/report_math.dart';
import 'report_widgets.dart';

// ---------------------------------------------------------------------------
// RP4 (D-043, d066): the weight log sheet and the height sheet. The value is
// picked on a ruler under a big figure; Cancel and Save are the two 60 dp
// pills at the bottom (176 dp each, 16 dp apart, 21 dp in). Values are kept
// in kg and cm (AGENTS.md canonical units); lb and ft/in are display only.
// PF5 (p116): both sheets open over the whole app, the bottom bar dimmed
// under the scrim, and Cancel is the grey filled pill.
// BOD1a (RFC-0007 A1 §2): both sheets open for everyone and save through
// [bodyMetricsWriterProvider], the one storage gate. While the health notice
// is withdrawn they show [_RecordingStoppedPanel] instead of the ruler, and
// a save the account refuses (the notice withdrawn elsewhere) switches to it.
// ---------------------------------------------------------------------------

/// The weight the sheet starts at when none is logged (p116: "75.0 kg").
const double weightSheetDefaultKg = 75;

/// Opens the weight sheet for [initialDay]; true when a weight was saved.
Future<bool?> showWeightLogSheet(
  BuildContext context, {
  required DateTime today,
  double? initialKg,
}) => showAzmBottomSheet<bool>(
  context: context,
  useRootNavigator: true,
  builder: (context) => _WeightLogSheet(
    today: dateOnly(today),
    initialKg: initialKg ?? weightSheetDefaultKg,
  ),
);

/// Opens the height sheet; true when a height was saved.
Future<bool?> showHeightSheet(BuildContext context, {double? initialCm}) =>
    showAzmBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      builder: (context) => _HeightSheet(initialCm: initialCm ?? 170),
    );

/// The height the BMI sheet starts at when none is saved (p109: "175 cm").
const double bmiSheetDefaultCm = 175;

/// PF2 (1.8.0 `p109`, `p110`): the result's "BMI" sheet, opened from "Tap
/// here to enter your height" and the height pencil. Weight (kg | lbs, its
/// ruler) over height (cm | ft, its ruler), "BMI ?" at the top, and Cancel
/// and Save. Save keeps both values through [bodyMetricsWriterProvider]
/// (the weight on [today]); true when both were saved.
Future<bool?> showBmiSheet(
  BuildContext context, {
  required DateTime today,
  double? initialKg,
  double? initialCm,
}) => showAzmBottomSheet<bool>(
  context: context,
  useRootNavigator: true,
  tall: true,
  builder: (context) => _BmiSheet(
    today: dateOnly(today),
    initialKg: initialKg ?? weightSheetDefaultKg,
    initialCm: initialCm ?? bmiSheetDefaultCm,
  ),
);

class _BmiSheet extends ConsumerStatefulWidget {
  const _BmiSheet({
    required this.today,
    required this.initialKg,
    required this.initialCm,
  });

  final DateTime today;
  final double initialKg;
  final double initialCm;

  @override
  ConsumerState<_BmiSheet> createState() => _BmiSheetState();
}

class _BmiSheetState extends ConsumerState<_BmiSheet> {
  late UnitSystem _weightUnit = ref.read(unitSystemProvider);
  late UnitSystem _heightUnit = ref.read(unitSystemProvider);
  late double _kg = widget.initialKg.clamp(minWeightKg, maxWeightKg);
  late double _cm = widget.initialCm
      .clamp(minHeightCm, maxHeightCm)
      .roundToDouble();
  bool _help = false;
  bool _saving = false;
  bool _failed = false;
  bool _stopped = false;

  final GlobalKey _stackKey = GlobalKey();
  final GlobalKey _helpKey = GlobalKey();

  /// The (?)'s centre in the sheet's stack, read when the help opens.
  Offset? _helpCentre;

  void _toggleHelp() {
    if (_help) {
      setState(() => _help = false);
      return;
    }
    final stack = _stackKey.currentContext?.findRenderObject();
    final button = _helpKey.currentContext?.findRenderObject();
    Offset? centre;
    if (stack is RenderBox && button is RenderBox) {
      centre = button.localToGlobal(
        button.size.center(Offset.zero),
        ancestor: stack,
      );
    }
    setState(() {
      _help = true;
      _helpCentre = centre ?? const Offset(40, 40);
    });
  }

  /// p110 (`triangleView` 19 × 10 dp, the text box from 17 dp in): the
  /// pointer 18 dp under the (?)'s centre, the bubble right under it.
  List<Widget> _helpBubble(BuildContext context, Offset centre) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    const pointer = Size(19, 10);
    final top = centre.dy + 18;
    return <Widget>[
      Positioned(
        left: centre.dx - pointer.width / 2,
        top: top,
        child: CustomPaint(
          key: const Key('bmi-sheet-help-pointer'),
          size: pointer,
          painter: const _BubblePointerPainter(color: AzmTokens.inkControl),
        ),
      ),
      Positioned(
        left: 17,
        right: 17,
        top: top + pointer.height,
        child: Semantics(
          liveRegion: true,
          child: GestureDetector(
            onTap: () => setState(() => _help = false),
            child: Container(
              key: const Key('bmi-sheet-help-text'),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: AzmTokens.inkControl,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                l10n.pf2BmiHelp,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AzmTokens.surface,
                ),
              ),
            ),
          ),
        ),
      ),
    ];
  }

  double get _shownWeight => _weightUnit == UnitSystem.imperial
      ? (UnitConversion.kgToLb(_kg) * 10).round() / 10
      : (_kg * 10).round() / 10;

  /// The height ruler moves by whole inches in ft mode.
  double get _shownHeight => _heightUnit == UnitSystem.imperial
      ? (_cm / 2.54).roundToDouble()
      : _cm.roundToDouble();

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    final writer = ref.read(bodyMetricsWriterProvider);
    var result = await writer.logWeight(
      day: widget.today,
      kg: (_kg * 100).round() / 100,
    );
    if (result == BodyMetricsSaveResult.saved) {
      result = await writer.setHeight(cm: (_cm * 10).round() / 10);
    }
    if (!mounted) return;
    switch (result) {
      case BodyMetricsSaveResult.saved:
        Navigator.of(context).pop(true);
      case BodyMetricsSaveResult.notRecording:
        setState(() {
          _saving = false;
          _stopped = true;
        });
      case BodyMetricsSaveResult.failed:
        setState(() {
          _saving = false;
          _failed = true;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_stopped || _recordingStopped(ref)) {
      return const _RecordingStoppedPanel();
    }
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final lb = _weightUnit == UnitSystem.imperial;
    final ft = _heightUnit == UnitSystem.imperial;
    final weightUnit = weightUnitLabel(l10n, _weightUnit);
    final minWeight = lb
        ? UnitConversion.kgToLb(minWeightKg).ceilToDouble()
        : minWeightKg;
    final maxWeight = lb
        ? UnitConversion.kgToLb(maxWeightKg).floorToDouble()
        : maxWeightKg;
    final minHeight = ft ? (minHeightCm / 2.54).ceilToDouble() : minHeightCm;
    final maxHeight = ft ? (maxHeightCm / 2.54).floorToDouble() : maxHeightCm;
    final heightText = formatHeight(l10n, _cm, _heightUnit);
    // DR8 (p109): the section labels are 19 bold.
    final label = theme.textTheme.titleLarge;
    final help = Semantics(
      key: const Key('bmi-sheet-help'),
      button: true,
      expanded: _help,
      label: l10n.pf2BmiHelpLabel,
      excludeSemantics: true,
      onTap: _toggleHelp,
      child: IconButton(
        key: _helpKey,
        tooltip: l10n.pf2BmiHelpLabel,
        onPressed: _toggleHelp,
        color: surfaces.mutedText,
        icon: const Icon(Icons.help, size: 20),
      ),
    );
    return Stack(
      key: _stackKey,
      children: <Widget>[
        _SheetFrame(
          key: const Key('bmi-sheet'),
          title: l10n.rp4BmiTitle,
          titleTrailing: help,
          failed: _failed,
          saving: _saving,
          onSave: _save,
          children: <Widget>[
            Text(l10n.rp4WeightTitle, style: label),
            const SizedBox(height: 12),
            Center(
              child: _UnitToggle(
                keyPrefix: 'bmi-weight-unit',
                labels: <String>[l10n.rp4UnitKg, l10n.rp4UnitLb],
                selected: lb ? 1 : 0,
                onSelected: (index) => setState(
                  () => _weightUnit = index == 1
                      ? UnitSystem.imperial
                      : UnitSystem.metric,
                ),
              ),
            ),
            const SizedBox(height: 8),
            _BigValue(
              value: _shownWeight.toStringAsFixed(1),
              unit: weightUnit,
              valueKey: const Key('bmi-sheet-weight'),
              accent: true,
            ),
            const SizedBox(height: _valueToRuler),
            MeasureRuler(
              key: ValueKey<String>('bmi-weight-${_weightUnit.name}'),
              min: minWeight,
              max: maxWeight,
              step: 0.1,
              value: _shownWeight.clamp(minWeight, maxWeight),
              semanticLabel: (value) =>
                  '${l10n.rp4WeightTitle} ${value.toStringAsFixed(1)} '
                  '$weightUnit',
              onChanged: (value) => setState(
                () => _kg = lb ? UnitConversion.lbToKg(value) : value,
              ),
            ),
            const SizedBox(height: _rulerToNext),
            Text(l10n.rp4Height, style: label),
            const SizedBox(height: 12),
            Center(
              child: _UnitToggle(
                keyPrefix: 'bmi-height-unit',
                labels: <String>[l10n.rp4UnitCm, l10n.rp5UnitFt],
                selected: ft ? 1 : 0,
                onSelected: (index) => setState(
                  () => _heightUnit = index == 1
                      ? UnitSystem.imperial
                      : UnitSystem.metric,
                ),
              ),
            ),
            const SizedBox(height: 8),
            _BigValue(
              value: ft ? heightText : '${_cm.round()}',
              unit: ft ? '' : l10n.rp4UnitCm,
              valueKey: const Key('bmi-sheet-height'),
              accent: true,
            ),
            const SizedBox(height: _valueToRuler),
            MeasureRuler(
              key: ValueKey<String>('bmi-height-${_heightUnit.name}'),
              min: minHeight,
              max: maxHeight,
              step: 1,
              value: _shownHeight.clamp(minHeight, maxHeight),
              semanticLabel: (value) =>
                  '${l10n.rp4Height} '
                  '${formatHeight(l10n, ft ? value * 2.54 : value, _heightUnit)}',
              onChanged: (value) => setState(
                () => _cm = ft
                    ? (value * 2.54).clamp(minHeightCm, maxHeightCm)
                    : value,
              ),
            ),
          ],
        ),
        // p110 (DR8): the explanation floats over the sheet in a rounded
        // dark bubble whose pointer sits under the (?), 17 dp from the
        // sheet's edges.
        if (_help && _helpCentre != null) ..._helpBubble(context, _helpCentre!),
      ],
    );
  }
}

/// p110's pointer: a triangle pointing up at the (?).
class _BubblePointerPainter extends CustomPainter {
  const _BubblePointerPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BubblePointerPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _WeightLogSheet extends ConsumerStatefulWidget {
  const _WeightLogSheet({required this.today, required this.initialKg});

  final DateTime today;
  final double initialKg;

  @override
  ConsumerState<_WeightLogSheet> createState() => _WeightLogSheetState();
}

class _WeightLogSheetState extends ConsumerState<_WeightLogSheet> {
  late DateTime _day = widget.today;
  late UnitSystem _unit = ref.read(unitSystemProvider);

  /// The value in kg, to one decimal of the shown unit.
  late double _kg = widget.initialKg.clamp(minWeightKg, maxWeightKg);
  bool _saving = false;
  bool _failed = false;
  bool _stopped = false;

  double get _shown => _unit == UnitSystem.imperial
      ? (UnitConversion.kgToLb(_kg) * 10).round() / 10
      : (_kg * 10).round() / 10;

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(widget.today.year - 5),
      lastDate: widget.today,
    );
    if (picked != null && mounted) setState(() => _day = dateOnly(picked));
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    final result = await ref
        .read(bodyMetricsWriterProvider)
        .logWeight(day: _day, kg: (_kg * 100).round() / 100);
    if (!mounted) return;
    switch (result) {
      case BodyMetricsSaveResult.saved:
        Navigator.of(context).pop(true);
      case BodyMetricsSaveResult.notRecording:
        setState(() {
          _saving = false;
          _stopped = true;
        });
      case BodyMetricsSaveResult.failed:
        setState(() {
          _saving = false;
          _failed = true;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_stopped || _recordingStopped(ref)) {
      return const _RecordingStoppedPanel();
    }
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final imperial = _unit == UnitSystem.imperial;
    final unitLabel = weightUnitLabel(l10n, _unit);
    final minShown = imperial
        ? UnitConversion.kgToLb(minWeightKg).ceilToDouble()
        : minWeightKg;
    final maxShown = imperial
        ? UnitConversion.kgToLb(maxWeightKg).floorToDouble()
        : maxWeightKg;
    final date = formatDateWithYear(context, _day);
    return _SheetFrame(
      key: const Key('weight-log-sheet'),
      title: l10n.rp4WeightTitle,
      headerAction: Semantics(
        button: true,
        label: l10n.rp4PickDate(date),
        excludeSemantics: true,
        onTap: _pickDate,
        child: Material(
          color: context.azmSurfaces.surfaceMuted,
          shape: const StadiumBorder(),
          child: InkWell(
            key: const Key('weight-log-date'),
            customBorder: const StadiumBorder(),
            onTap: _pickDate,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 38, minWidth: 120),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  widthFactor: 1,
                  child: Text(date, style: theme.textTheme.bodyLarge),
                ),
              ),
            ),
          ),
        ),
      ),
      failed: _failed,
      saving: _saving,
      onSave: _save,
      children: <Widget>[
        Center(
          child: _UnitToggle(
            labels: <String>[l10n.rp4UnitKg, l10n.rp4UnitLb],
            selected: imperial ? 1 : 0,
            onSelected: (index) => setState(
              () =>
                  _unit = index == 1 ? UnitSystem.imperial : UnitSystem.metric,
            ),
          ),
        ),
        const SizedBox(height: 16),
        _BigValue(value: _shown.toStringAsFixed(1), unit: unitLabel),
        // HC2 (RFC-0006 A1 §E.3): the day's weight came from Health
        // Connect; saving it here makes it AZM's.
        if (ref
            .watch(healthConnectImportedWeightDaysProvider)
            .contains(healthConnectLocalDate(_day)))
          Text(
            l10n.hc2FromHealthConnect,
            key: const Key('weight-log-from-health-connect'),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.azmSurfaces.mutedText,
            ),
          ),
        const SizedBox(height: _valueToRuler),
        MeasureRuler(
          key: ValueKey<UnitSystem>(_unit),
          min: minShown,
          max: maxShown,
          step: 0.1,
          value: _shown.clamp(minShown, maxShown),
          semanticLabel: (value) =>
              '${l10n.rp4WeightTitle} ${value.toStringAsFixed(1)} $unitLabel',
          onChanged: (value) => setState(
            () => _kg = imperial ? UnitConversion.lbToKg(value) : value,
          ),
        ),
      ],
    );
  }
}

class _HeightSheet extends ConsumerStatefulWidget {
  const _HeightSheet({required this.initialCm});

  final double initialCm;

  @override
  ConsumerState<_HeightSheet> createState() => _HeightSheetState();
}

class _HeightSheetState extends ConsumerState<_HeightSheet> {
  late double _cm = widget.initialCm
      .clamp(minHeightCm, maxHeightCm)
      .roundToDouble();
  bool _saving = false;
  bool _failed = false;
  bool _stopped = false;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    final result = await ref.read(bodyMetricsWriterProvider).setHeight(cm: _cm);
    if (!mounted) return;
    switch (result) {
      case BodyMetricsSaveResult.saved:
        Navigator.of(context).pop(true);
      case BodyMetricsSaveResult.notRecording:
        setState(() {
          _saving = false;
          _stopped = true;
        });
      case BodyMetricsSaveResult.failed:
        setState(() {
          _saving = false;
          _failed = true;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_stopped || _recordingStopped(ref)) {
      return const _RecordingStoppedPanel();
    }
    final l10n = AppL10n.of(context);
    final unit = ref.watch(unitSystemProvider);
    final shown = formatHeight(l10n, _cm, unit);
    return _SheetFrame(
      key: const Key('height-sheet'),
      title: l10n.rp4Height,
      failed: _failed,
      saving: _saving,
      onSave: _save,
      children: <Widget>[
        _BigValue(
          value: unit == UnitSystem.imperial ? shown : '${_cm.round()}',
          unit: unit == UnitSystem.imperial ? '' : l10n.rp4UnitCm,
        ),
        const SizedBox(height: _valueToRuler),
        MeasureRuler(
          min: minHeightCm,
          max: maxHeightCm,
          step: 1,
          value: _cm,
          semanticLabel: (value) =>
              '${l10n.rp4Height} ${formatHeight(l10n, value, unit)}',
          onChanged: (value) => setState(() => _cm = value),
        ),
      ],
    );
  }
}

/// DR8 (`p108`/`p109`, measured at 425 dp): 10 dp from the value to the
/// needle's top, 34 dp from the ruler to the next label or the pills.
const double _valueToRuler = 10;
const double _rulerToNext = 34;

/// Whether the health notice is withdrawn or not accepted, so nothing can be
/// kept (RFC-0007 A1 §2, row 3).
bool _recordingStopped(WidgetRef ref) =>
    bodyMetricsStorageFor(ref.watch(bodyMetricsAccessProvider)) ==
    BodyMetricsStorage.none;

/// RFC-0007 A1 §2 (row 3): what the weight and height sheets show while the
/// health notice is withdrawn. It says nothing is kept, on the phone or in
/// the account, and offers "Resume recording", which opens Privacy & your
/// data, where RFC-0005 §C.5's re-consent sheet lives; it never asks for
/// consent itself. Close dismisses it. Nothing is written from here.
class _RecordingStoppedPanel extends StatelessWidget {
  const _RecordingStoppedPanel();

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final navigator = Navigator.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        key: const Key('body-metric-recording-stopped'),
        padding: const EdgeInsets.fromLTRB(21, 18, 21, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                l10n.bod1aStoppedTitle,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontSize: AzmTokens.textSizeDialogTitle,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(l10n.bod1aStoppedBody, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 28),
            AzmPrimaryButton(
              key: const Key('body-metric-resume-recording'),
              label: l10n.privacyResumeRecordingRow,
              minHeight: AzmTokens.buttonHeightLarge,
              onPressed: () {
                navigator.pop(false);
                navigator.push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PrivacyDataScreen(),
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
            _GreyPillButton(
              key: const Key('body-metric-close'),
              label: l10n.bod1aClose,
              onPressed: () => navigator.pop(false),
            ),
          ],
        ),
      ),
    );
  }
}

/// The sheet's frame: title row, body, the inline failure line and the two
/// pills.
class _SheetFrame extends StatelessWidget {
  const _SheetFrame({
    required this.title,
    required this.children,
    required this.failed,
    required this.saving,
    required this.onSave,
    super.key,
    this.headerAction,
    this.titleTrailing,
  });

  final String title;
  final List<Widget> children;
  final bool failed;
  final bool saving;
  final VoidCallback onSave;
  final Widget? headerAction;

  /// PF2 (p109): a widget right after the title ("BMI ?").
  final Widget? titleTrailing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(21, 18, 21, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            LayoutBuilder(
              builder: (context, constraints) => Row(
                children: <Widget>[
                  Expanded(
                    child: Row(
                      children: <Widget>[
                        Flexible(
                          child: Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontSize: AzmTokens.textSizeDialogTitle,
                              ),
                            ),
                          ),
                        ),
                        ?titleTrailing,
                      ],
                    ),
                  ),
                  // PF7 (PF2-F03): the date pill takes at most 60 % of the
                  // line and wraps inside it at 200 %; at 100 % it is
                  // unchanged.
                  if (headerAction case final action?)
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * 0.6,
                      ),
                      child: action,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            ...children,
            if (failed) ...<Widget>[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  l10n.rp4SaveFailed,
                  key: const Key('body-metric-save-failed'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ],
            const SizedBox(height: _rulerToNext),
            Row(
              children: <Widget>[
                Expanded(
                  child: _GreyPillButton(
                    key: const Key('body-metric-cancel'),
                    label: l10n.actionCancel,
                    onPressed: saving
                        ? null
                        : () => Navigator.of(context).pop(false),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: AzmPrimaryButton(
                    key: const Key('body-metric-save'),
                    label: l10n.rp4Save,
                    // DR1-F02, D-060 Q3: a sheet confirm is solid blue.
                    solid: true,
                    minHeight: AzmTokens.buttonHeightLarge,
                    onPressed: saving ? null : onSave,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// p116's "إلغاء": a grey filled pill with the theme's text colour, the
/// same height and label as the Save pill beside it.
class _GreyPillButton extends StatelessWidget {
  const _GreyPillButton({
    required this.label,
    required this.onPressed,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size(
            AzmTokens.minTapTarget,
            AzmTokens.buttonHeightLarge,
          ),
          backgroundColor: context.azmSurfaces.surfaceMuted,
          foregroundColor: theme.colorScheme.onSurface,
          shape: const StadiumBorder(),
          // PF7 (PF2-F03): 12 dp, so "Cancel" stays one word at 200 % on
          // a half-width pill; the label is centred, so 100 % is unchanged.
          padding: const EdgeInsets.symmetric(horizontal: AzmTokens.spaceSmMd),
          textStyle: theme.textTheme.titleMedium,
        ),
        child: Text(label),
      ),
    );
  }
}

class _BigValue extends StatelessWidget {
  const _BigValue({
    required this.value,
    required this.unit,
    this.valueKey = const Key('body-metric-value'),
    this.accent = false,
  });

  final String value;
  final String unit;
  final Key valueKey;

  /// DR8: the BMI sheet's values are blue (p109); the weight log's is the
  /// body colour (p108, p116).
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // PF7 (PF2-F03): at 200 % on a narrow phone the number and its unit
    // shrink to the sheet's width rather than overflow. The ruler below
    // carries the value for screen readers, so nothing is lost.
    return ExcludeSemantics(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            Text(
              value,
              key: valueKey,
              style: accent
                  ? text.displayMedium?.copyWith(
                      color: context.azmSurfaces.accent,
                    )
                  : text.displayMedium,
            ),
            if (unit.isNotEmpty) ...<Widget>[
              const SizedBox(width: 6),
              Text(unit, style: text.bodyLarge),
            ],
          ],
        ),
      ),
    );
  }
}

/// The kg/lb switch (d066): two 64 × 32 segments in a grey pill, the
/// selected one solid blue with a white label.
class _UnitToggle extends StatelessWidget {
  const _UnitToggle({
    required this.labels,
    required this.selected,
    required this.onSelected,
    this.keyPrefix = 'weight-unit',
  });

  final String keyPrefix;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    return Container(
      decoration: ShapeDecoration(
        color: surfaces.surfaceMuted,
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (var i = 0; i < labels.length; i++)
            Semantics(
              button: true,
              selected: i == selected,
              label: labels[i],
              excludeSemantics: true,
              onTap: () => onSelected(i),
              child: InkWell(
                key: Key('$keyPrefix-$i'),
                customBorder: const StadiumBorder(),
                onTap: () => onSelected(i),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 64,
                    minHeight: AzmTokens.minTapTarget,
                  ),
                  child: Center(
                    widthFactor: 1,
                    child: Container(
                      // Grows with large text instead of clipping (PF2).
                      constraints: const BoxConstraints(
                        minWidth: 64,
                        minHeight: 32,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      decoration: ShapeDecoration(
                        color: i == selected ? AzmTokens.action : null,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        labels[i],
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: i == selected
                              ? AzmTokens.surface
                              : surfaces.mutedText,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A horizontal ruler picker (d066 `weightRuler`; DR8, 1.8.0 `p108`/`p109`):
/// a tick every [step], a long tick and its value every ten, the ticks
/// standing on the ruler's bottom edge, and the blue needle from above the
/// values to the bottom edge. Drag to choose; it settles on the nearest tick.
/// It reads left to right in both directions (a number line). For screen
/// readers it is one slider that steps by [step] (RP4-D07).
///
/// DR8 geometry, measured at 425 dp: a tick every 8.5 dp (85 dp a unit, so
/// 73–77 show around 75.0), scaled by the width rule below 425 (D-060 Q2);
/// long ticks 30 dp, short ticks 14 dp; the needle's centre is the selected
/// tick's centre (the list's padding is `half − spacing / 2`, PAR2 p108);
/// the value under the needle is not labelled, as in the reference.
class MeasureRuler extends StatefulWidget {
  const MeasureRuler({
    required this.min,
    required this.max,
    required this.step,
    required this.value,
    required this.onChanged,
    required this.semanticLabel,
    super.key,
  });

  final double min;
  final double max;
  final double step;
  final double value;
  final ValueChanged<double> onChanged;
  final String Function(double value) semanticLabel;

  /// The tick spacing at the 425 dp capture width.
  static const double referenceSpacing = 8.5;

  /// The tick spacing on a screen [width] dp wide (D-060 Q2).
  static double spacingFor(double width) =>
      AzmScale.forWidth(width).dp(referenceSpacing);

  @override
  State<MeasureRuler> createState() => _MeasureRulerState();
}

class _MeasureRulerState extends State<MeasureRuler> {
  /// The spacing the controller's offsets were computed with; it follows
  /// the screen width.
  double _spacing = MeasureRuler.referenceSpacing;
  ScrollController? _controllerOrNull;

  ScrollController get _controller => _controllerOrNull!;

  /// The width a tick's label may take: the ten ticks to the next label,
  /// less a small gap (PF7, PF2-F03).
  double get _labelWidth => _spacing * 10 - 6;

  int get _ticks => ((widget.max - widget.min) / widget.step).round();

  double _offsetFor(double value) =>
      ((value - widget.min) / widget.step).round() * _spacing;

  double _valueFor(double offset) {
    final index = (offset / _spacing).round().clamp(0, _ticks);
    return widget.min + index * widget.step;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final spacing = MeasureRuler.spacingFor(MediaQuery.sizeOf(context).width);
    if (_controllerOrNull == null) {
      _spacing = spacing;
      _controllerOrNull = ScrollController(
        initialScrollOffset: _offsetFor(widget.value),
      );
    } else if (spacing != _spacing) {
      _spacing = spacing;
      final offset = _offsetFor(widget.value);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.hasClients) _controller.jumpTo(offset);
      });
    }
  }

  void _nudge(int by) {
    final next = (_valueFor(_controller.offset) + by * widget.step).clamp(
      widget.min,
      widget.max,
    );
    _controller.jumpTo(_offsetFor(next));
    widget.onChanged(_round(next));
  }

  double _round(double value) =>
      widget.step < 1 ? (value * 10).round() / 10 : value.roundToDouble();

  @override
  void dispose() {
    _controllerOrNull?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final current = widget.value;
    final labelStyle = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: surfaces.mutedText);
    // PF7 (PF2-F03): the label row grows with the text scale and a label
    // may use the gap to its neighbours (ten ticks), on one line, so at
    // 200 % the values no longer wrap into the ticks or into each other.
    // DR8 (p108, `wIndicator` 74 dp): at 100 % the needle starts at the
    // top, the values sit 17 dp under it in a 20 dp row, 7 dp above the
    // long ticks, and the ticks end on the bottom edge: 74 dp in all.
    final labelSize = labelStyle?.fontSize ?? 14;
    final labelHeight = math.max(
      20.0,
      20 * MediaQuery.textScalerOf(context).scale(labelSize) / labelSize,
    );
    const needleOverhang = 17.0;
    final rulerHeight = needleOverhang + labelHeight + 7 + 30;
    final currentIndex = ((current - widget.min) / widget.step).round();
    // The label within this many ticks of the needle is left out (p108
    // shows 73, 74, 76 and 77 around 75.0).
    final hideWithin = (14 / _spacing).ceil();
    return Semantics(
      slider: true,
      label: l10n.rp4RulerSemantics(widget.semanticLabel(current)),
      value: widget.semanticLabel(current),
      increasedValue: widget.semanticLabel(
        _round((current + widget.step).clamp(widget.min, widget.max)),
      ),
      decreasedValue: widget.semanticLabel(
        _round((current - widget.step).clamp(widget.min, widget.max)),
      ),
      onIncrease: () => _nudge(1),
      onDecrease: () => _nudge(-1),
      textDirection: Directionality.of(context),
      excludeSemantics: true,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          height: rulerHeight,
          child: _SheetBleed(
            child: ShaderMask(
              // p108: the ticks fade out towards both edges.
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                colors: <Color>[
                  Color(0x00000000),
                  Color(0x00000000),
                  Color(0xFF000000),
                  Color(0xFF000000),
                  Color(0x00000000),
                  Color(0x00000000),
                ],
                stops: <double>[0, 0.03, 0.17, 0.83, 0.97, 1],
              ).createShader(bounds),
              child: _rulerBody(
                context,
                rulerHeight,
                labelHeight,
                labelStyle,
                currentIndex,
                hideWithin,
                surfaces,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _rulerBody(
    BuildContext context,
    double rulerHeight,
    double labelHeight,
    TextStyle? labelStyle,
    int currentIndex,
    int hideWithin,
    AzmSurfaces surfaces,
  ) {
    const longTick = 30.0;
    const shortTick = 14.0;
    const labelGap = 7.0;
    return SizedBox(
      key: const Key('measure-ruler'),
      height: rulerHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final half = constraints.maxWidth / 2;
          return Stack(
            alignment: Alignment.center,
            children: <Widget>[
              NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification is ScrollUpdateNotification) {
                    final value = _round(_valueFor(_controller.offset));
                    if (value != widget.value) widget.onChanged(value);
                  } else if (notification is ScrollEndNotification) {
                    final snapped = _offsetFor(_valueFor(_controller.offset));
                    if ((snapped - _controller.offset).abs() > 0.5) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (_controller.hasClients) {
                          _controller.animateTo(
                            snapped,
                            duration: AzmTokens.shortMotion,
                            curve: Curves.easeOut,
                          );
                        }
                      });
                    }
                  }
                  return false;
                },
                child: ListView.builder(
                  controller: _controller,
                  scrollDirection: Axis.horizontal,
                  // DR8 (PAR2 p108): each item centres its tick, so the
                  // list starts half a spacing early and tick i sits
                  // exactly under the needle at offset i × spacing.
                  padding: EdgeInsets.symmetric(
                    horizontal: half - _spacing / 2,
                  ),
                  itemExtent: _spacing,
                  itemCount: _ticks + 1,
                  itemBuilder: (context, index) {
                    final major = index % 10 == 0;
                    final labelled =
                        major && (index - currentIndex).abs() > hideWithin;
                    return OverflowBox(
                      maxWidth: _labelWidth,
                      alignment: Alignment.bottomCenter,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          SizedBox(
                            height: labelHeight,
                            child: labelled
                                ? Text(
                                    _tickLabel(
                                      widget.min + index * widget.step,
                                    ),
                                    key: const Key('measure-ruler-label'),
                                    style: labelStyle,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.visible,
                                  )
                                : null,
                          ),
                          const SizedBox(height: labelGap),
                          SizedBox(
                            height: longTick,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                key: index == currentIndex
                                    ? const Key('measure-ruler-current')
                                    : null,
                                width: 1,
                                height: major ? longTick : shortTick,
                                color: major
                                    ? surfaces.mutedText
                                    : surfaces.tertiaryText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              IgnorePointer(
                child: Container(
                  key: const Key('measure-ruler-needle'),
                  width: 2,
                  height: rulerHeight,
                  color: AzmTokens.action,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Every tenth tick is a whole kg, lb or ten cm.
  String _tickLabel(double value) => value.round().toString();
}

/// DR8 (`p108`/`p109`: `weightRuler` spans 0–425): the ruler runs to the
/// sheet's edges through the frame's 21 dp side padding.
class _SheetBleed extends StatelessWidget {
  const _SheetBleed({required this.child});

  final Widget child;

  static const double _side = 21;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => OverflowBox(
      minWidth: constraints.maxWidth + 2 * _side,
      maxWidth: constraints.maxWidth + 2 * _side,
      child: child,
    ),
  );
}
