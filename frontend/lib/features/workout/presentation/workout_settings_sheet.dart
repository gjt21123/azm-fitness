import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/state/app_providers.dart';
import '../../../app/theme/azm_scale.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_controls.dart';
import '../application/voice_coach.dart';
import '../application/workout_preferences.dart';
import '../domain/workout_settings.dart';
import 'workout_music_sheet.dart';

// ---------------------------------------------------------------------------
// RP3b: the 1.8.0 workout-settings sheet and its pickers (p033–p037, p095,
// p099, p140), reachable from the preview, the player and the rest screen.
// MUS1 adds the music card on top; the coach video is not built (VID1).
// ---------------------------------------------------------------------------

/// Opens a 1.8.0 sheet: the page grey under white cards (p033) or the white
/// sheet (p036, p140), with the 18 dp top radius, full width, taking the
/// height it needs.
Future<T?> _showSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool onPage = false,
}) {
  final surfaces = context.azmSurfaces;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: onPage
        ? Theme.of(context).scaffoldBackgroundColor
        : surfaces.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AzmTokens.radiusCardLarge),
      ),
    ),
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      child: SafeArea(top: false, child: builder(context)),
    ),
  );
}

/// The sheets' title row (p033 "إعدادات التمارين", p036): 21 bold at
/// 21 dp from the start, and on p033 the round close button at the end.
class _SheetTitle extends StatelessWidget {
  const _SheetTitle({required this.title, this.onClose});

  final String title;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(21, 21, 8, 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ),
          if (onClose != null)
            IconButton(
              key: const Key('workout-settings-sheet-close'),
              tooltip: l10n.rp3bSettingsClose,
              onPressed: onClose,
              style: IconButton.styleFrom(
                backgroundColor: context.azmSurfaces.surfaceMuted,
                foregroundColor: context.azmSurfaces.mutedText,
                fixedSize: const Size.square(32),
                minimumSize: const Size.square(32),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              icon: const Icon(Icons.close, size: 20),
            ),
        ],
      ),
    );
  }
}

/// The sheets' bottom pill (p033 "تم"), 21 dp from the edges: the solid
/// blue sheet confirm (DR1, D-060 Q3).
class _SheetDone extends StatelessWidget {
  const _SheetDone({required this.onPressed, required this.buttonKey});

  final VoidCallback onPressed;
  final Key buttonKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(21, 8, 21, 13),
      child: AzmPrimaryButton(
        key: buttonKey,
        solid: true,
        label: AppL10n.of(context).rp3bSettingsDone,
        onPressed: onPressed,
      ),
    );
  }
}

// --- The settings sheet (p033, p095) ---------------------------------------

/// "Workout settings" (p033 from the preview, p095 from the player): the
/// music card (MUS1), sound options, the rest timer and the get-ready timer
/// as white 80 dp cards on the page grey, each with its value and ›, then
/// "Done". Every change is saved as it is made; the player applies it from
/// the next rest and the next "get ready" (the rest counting down takes a
/// new length at once). PF3 (`p033`): the music card has its transport here
/// too; closed outside a workout, the music stops (PF3-D04). [inPlayer] is
/// kept for the callers and changes nothing since PF3.
Future<void> showWorkoutSettingsSheet(
  BuildContext context, {
  bool inPlayer = false,
}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  await _showSheet<void>(
    context,
    onPage: true,
    builder: (context) => const _WorkoutSettingsSheet(),
  );
  stopMusicOutsideWorkout(container);
}

class _WorkoutSettingsSheet extends ConsumerWidget {
  const _WorkoutSettingsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final settings = ref.watch(workoutSettingsControllerProvider);
    final close = Navigator.of(context).pop;
    return Column(
      key: const Key('workout-settings-sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SheetTitle(title: l10n.rp3bSettingsSheetTitle, onClose: close),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: <Widget>[
              WorkoutMusicCard(
                onOpenPlaylist: () => showWorkoutPlaylistSheet(context),
              ),
              _SettingsCard(
                key: const Key('workout-settings-sheet-sound'),
                title: l10n.rp3SoundOptions,
                onTap: () => showSoundOptionsSheet(context),
              ),
              _SettingsCard(
                key: const Key('workout-settings-sheet-rest'),
                title: l10n.rp3bRestTimer,
                value: restTimerValue(l10n, settings),
                onTap: () => showRestTimerSheet(context),
              ),
              _SettingsCard(
                key: const Key('workout-settings-sheet-get-ready'),
                title: l10n.rp3bGetReadyTimer,
                value: l10n.rp3SecondsValue(settings.getReadySeconds),
                onTap: () => showGetReadyTimerSheet(context),
              ),
            ],
          ),
        ),
        _SheetDone(
          buttonKey: const Key('workout-settings-sheet-done'),
          onPressed: close,
        ),
      ],
    );
  }
}

/// The rest timer's value as the rows show it: "25 secs", or "Off".
String restTimerValue(AppL10n l10n, WorkoutSettings settings) =>
    settings.restEnabled
    ? l10n.rp3SecondsValue(settings.effectiveRestSeconds)
    : l10n.rp3bRestOff;

/// p033's card: white, radius 18, 80 dp, the title 17 at 21 dp from the
/// start, the value in grey and the chevron at the end.
class _SettingsCard extends StatelessWidget {
  const _SettingsCard({
    required this.title,
    required this.onTap,
    this.value,
    super.key,
  });

  final String title;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
      child: Material(
        color: surfaces.card,
        borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 80),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(21, 12, 21, 12),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(title, style: theme.textTheme.bodyLarge),
                  ),
                  if (value != null)
                    Text(
                      value!,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: surfaces.mutedText,
                      ),
                    ),
                  const SizedBox(width: 4),
                  Icon(
                    rtl ? Icons.chevron_left : Icons.chevron_right,
                    color: surfaces.mutedText,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// --- The wheel (p036, p037, p106) ------------------------------------------

/// Default callers retain the DR1 grey band. The p106 clock opts into thin
/// blue rules and compact, regular-weight numerals.
enum WorkoutWheelPresentation { band, clock }

/// The 1.8.0 number wheel: the chosen value 24 bold in the accent colour on
/// a rounded grey band, its neighbours grey above and below, 62 dp apart.
/// A screen reader hears one adjustable slider ([label], the value, swipe
/// up or down to change it).
class WorkoutWheel extends StatefulWidget {
  const WorkoutWheel({
    required this.values,
    required this.value,
    required this.labelOf,
    required this.onChanged,
    required this.label,
    this.width,
    this.itemExtent = 62,
    this.visibleItems = 3,
    this.presentation = WorkoutWheelPresentation.band,
    this.looping = false,
    super.key,
  });

  final List<int> values;
  final int value;
  final String Function(int value) labelOf;
  final ValueChanged<int> onChanged;
  final String label;

  /// The wheel's width. Null is the reference band, 318 dp at 425 dp wide,
  /// shrunk by `AzmScale` on a narrower screen (DR1).
  final double? width;
  final double itemExtent;
  final int visibleItems;
  final WorkoutWheelPresentation presentation;

  /// p106 numeric clocks wrap at midnight/minute zero; default wheels remain
  /// finite, including the clock's two AM/PM choices.
  final bool looping;

  @override
  State<WorkoutWheel> createState() => _WorkoutWheelState();
}

class _WorkoutWheelState extends State<WorkoutWheel> {
  late int _index = _indexOf(widget.value);
  late final FixedExtentScrollController _controller =
      FixedExtentScrollController(initialItem: _index);

  int _indexOf(int value) {
    final exact = widget.values.indexOf(value);
    if (exact >= 0) return exact;
    // The nearest value, for a stored value off the wheel's grid.
    var best = 0;
    for (var i = 1; i < widget.values.length; i++) {
      if ((widget.values[i] - value).abs() <
          (widget.values[best] - value).abs()) {
        best = i;
      }
    }
    return best;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _moveTo(int index) {
    if (!widget.looping && (index < 0 || index >= widget.values.length)) return;
    unawaited(
      _controller.animateToItem(
        index,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final values = widget.values;
    final current = values[_index];
    final clock = widget.presentation == WorkoutWheelPresentation.clock;
    Widget item(int index) => Center(
      child: Text(
        widget.labelOf(values[index]),
        textScaler: clock
            ? MediaQuery.textScalerOf(context)
            : MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6),
        style: clock
            ? theme.textTheme.bodyMedium?.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w400,
                color: index == _index
                    ? theme.colorScheme.onSurface
                    : surfaces.tertiaryText,
              )
            : theme.textTheme.headlineSmall?.copyWith(
                color: index == _index
                    ? surfaces.accent
                    : surfaces.tertiaryText,
              ),
      ),
    );
    final canIncrease = widget.looping || _index + 1 < values.length;
    final canDecrease = widget.looping || _index > 0;
    int scrollIndex() => widget.looping && _controller.hasClients
        ? _controller.selectedItem
        : _index;
    final width = widget.width ?? context.azmDp(AzmTokens.wheelBandWidth);
    return Semantics(
      container: true,
      slider: true,
      label: widget.label,
      value: widget.labelOf(current),
      increasedValue: canIncrease
          ? widget.labelOf(values[(_index + 1) % values.length])
          : null,
      decreasedValue: canDecrease
          ? widget.labelOf(values[(_index - 1) % values.length])
          : null,
      onIncrease: canIncrease ? () => _moveTo(scrollIndex() + 1) : null,
      onDecrease: canDecrease ? () => _moveTo(scrollIndex() - 1) : null,
      child: ExcludeSemantics(
        child: SizedBox(
          width: width,
          height: widget.itemExtent * widget.visibleItems,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              // DR1 (p036): the band is one item tall, radius 18, and on
              // the full-width wheels inset 53 dp from each side of a
              // 425 dp sheet (its width shrinks with `AzmScale`).
              Container(
                width: width,
                height: widget.itemExtent,
                decoration: BoxDecoration(
                  color: clock ? null : surfaces.surfaceMuted,
                  border: clock
                      ? Border(
                          top: BorderSide(color: surfaces.accent, width: 0.7),
                          bottom: BorderSide(
                            color: surfaces.accent,
                            width: 0.7,
                          ),
                        )
                      : null,
                  borderRadius: clock
                      ? null
                      : BorderRadius.circular(
                          width < widget.itemExtent * 2
                              ? AzmTokens.radiusCard
                              : AzmTokens.wheelBandRadius,
                        ),
                ),
              ),
              ListWheelScrollView.useDelegate(
                controller: _controller,
                itemExtent: widget.itemExtent,
                physics: const FixedExtentScrollPhysics(),
                diameterRatio: clock ? 100 : 3,
                onSelectedItemChanged: (index) {
                  final normalized = index % values.length;
                  setState(() => _index = normalized);
                  widget.onChanged(values[normalized]);
                },
                childDelegate: widget.looping
                    ? ListWheelChildLoopingListDelegate(
                        children: <Widget>[
                          for (var i = 0; i < values.length; i++) item(i),
                        ],
                      )
                    : ListWheelChildBuilderDelegate(
                        childCount: values.length,
                        builder: (context, index) => item(index),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- Rest timer (p036, p099) -----------------------------------------------

/// The seconds the rest wheel offers: 5–180 in steps of 5 (d080's range;
/// p036 shows 20s, 25s, 30s; LG1, REA4 C5).
final List<int> restWheelValues = <int>[
  for (
    var s = WorkoutSettings.minRestSeconds;
    s <= WorkoutSettings.maxRestSeconds;
    s += WorkoutSettings.restStepSeconds
  )
    s,
];

/// "Rest timer" (p036 from the settings sheet, p099 from the rest screen):
/// "Default" | "Custom" tabs, the "Enable rest" switch and, on Custom, the
/// seconds wheel; "Done" saves, a dismiss changes nothing. It sets the rest
/// between two different exercises (RP3-D01), which the sheet says.
Future<void> showRestTimerSheet(BuildContext context) {
  return _showSheet<void>(
    context,
    builder: (context) => const _RestTimerSheet(),
  );
}

class _RestTimerSheet extends ConsumerStatefulWidget {
  const _RestTimerSheet();

  @override
  ConsumerState<_RestTimerSheet> createState() => _RestTimerSheetState();
}

class _RestTimerSheetState extends ConsumerState<_RestTimerSheet> {
  late final WorkoutSettings _initial = ref.read(
    workoutSettingsControllerProvider,
  );
  late bool _custom = _initial.restCustom;
  late bool _enabled = _initial.restEnabled;
  late int _seconds = _initial.restSeconds;

  Future<void> _save() async {
    final controller = ref.read(workoutSettingsControllerProvider.notifier);
    Navigator.of(context).pop();
    if (_custom) {
      await controller.setRestSeconds(_seconds);
    } else {
      await controller.setRestCustom(false);
    }
    await controller.setRestEnabled(_enabled);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    return Column(
      key: const Key('rest-timer-sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SheetTitle(title: l10n.rp3bRestTimer),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 21),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 8),
                _SegmentedTabs(
                  first: l10n.rp3bRestDefault,
                  second: l10n.rp3bRestCustom,
                  secondSelected: _custom,
                  firstKey: const Key('rest-timer-default'),
                  secondKey: const Key('rest-timer-custom'),
                  onChanged: (custom) => setState(() => _custom = custom),
                ),
                const SizedBox(height: 12),
                MergeSemantics(
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          l10n.rp3bRestEnable,
                          style: theme.textTheme.bodyLarge,
                        ),
                      ),
                      AzmSwitch(
                        switchKey: const Key('rest-timer-enabled'),
                        value: _enabled,
                        onChanged: (value) => setState(() => _enabled = value),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AnimatedOpacity(
                  duration: const Duration(milliseconds: 150),
                  opacity: _enabled ? 1 : 0.4,
                  child: IgnorePointer(
                    ignoring: !_enabled,
                    child: _custom
                        ? WorkoutWheel(
                            key: const Key('rest-timer-wheel'),
                            values: restWheelValues,
                            value: _seconds,
                            label: l10n.rp3bWheelLabel,
                            labelOf: (value) => l10n.rp3bSecondsShort(value),
                            onChanged: (value) => _seconds = value,
                          )
                        : SizedBox(
                            height: 62 * 3,
                            child: Center(
                              child: Text(
                                l10n.rp3bRestDefaultBody(
                                  WorkoutSettings.defaultRestSeconds,
                                ),
                                key: const Key('rest-timer-default-value'),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: surfaces.accent,
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
                Text(
                  l10n.rp3bRestScope,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: surfaces.mutedText,
                  ),
                ),
              ],
            ),
          ),
        ),
        _SheetDone(
          buttonKey: const Key('rest-timer-done'),
          onPressed: () => unawaited(_save()),
        ),
      ],
    );
  }
}

/// p036's tabs: a 43 dp grey track (`chipFill`) with the chosen half a white
/// pill; a radio pair to a screen reader.
class _SegmentedTabs extends StatelessWidget {
  const _SegmentedTabs({
    required this.first,
    required this.second,
    required this.secondSelected,
    required this.onChanged,
    required this.firstKey,
    required this.secondKey,
  });

  final String first;
  final String second;
  final bool secondSelected;
  final ValueChanged<bool> onChanged;
  final Key firstKey;
  final Key secondKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    Widget tab(String label, bool selected, bool value, Key key) {
      return Expanded(
        child: Semantics(
          inMutuallyExclusiveGroup: true,
          checked: selected,
          button: true,
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
            onTap: () => onChanged(value),
            child: Container(
              constraints: const BoxConstraints(
                minHeight: AzmTokens.minTapTarget,
              ),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? surfaces.card : null,
                borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
              ),
              child: Text(
                label,
                style: theme.textTheme.bodyLarge?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                  color: selected ? null : surfaces.mutedText,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: surfaces.chipFill,
        borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
      ),
      child: Row(
        children: <Widget>[
          tab(first, !secondSelected, false, firstKey),
          tab(second, secondSelected, true, secondKey),
        ],
      ),
    );
  }
}

// --- Get-ready timer (p037) ------------------------------------------------

/// "Get-ready timer" (p037): the title and, PF3, its subtitle "Set the
/// get-ready time before the exercises", the 3–15 s wheel (LG1), then
/// "Done".
Future<void> showGetReadyTimerSheet(BuildContext context) {
  return _showSheet<void>(
    context,
    builder: (context) => const _GetReadySheet(),
  );
}

class _GetReadySheet extends ConsumerStatefulWidget {
  const _GetReadySheet();

  @override
  ConsumerState<_GetReadySheet> createState() => _GetReadySheetState();
}

class _GetReadySheetState extends ConsumerState<_GetReadySheet> {
  late int _seconds = ref
      .read(workoutSettingsControllerProvider)
      .getReadySeconds;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return Column(
      key: const Key('get-ready-sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SheetTitle(title: l10n.rp3bGetReadyTimer),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(21, 0, 21, 12),
          child: Text(
            l10n.pf3GetReadySubtitle,
            key: const Key('get-ready-subtitle'),
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: context.azmSurfaces.mutedText),
          ),
        ),
        WorkoutWheel(
          key: const Key('get-ready-wheel'),
          values: <int>[
            for (
              var s = WorkoutSettings.minGetReadySeconds;
              s <= WorkoutSettings.maxGetReadySeconds;
              s++
            )
              s,
          ],
          value: _seconds,
          label: l10n.rp3bWheelLabel,
          labelOf: (value) => l10n.rp3bSecondsShort(value),
          onChanged: (value) => _seconds = value,
        ),
        _SheetDone(
          buttonKey: const Key('get-ready-done'),
          onPressed: () {
            Navigator.of(context).pop();
            unawaited(
              ref
                  .read(workoutSettingsControllerProvider.notifier)
                  .setGetReadySeconds(_seconds),
            );
          },
        ),
      ],
    );
  }
}

// --- Choose mode (p140) ----------------------------------------------------

/// "Choose mode" (p140): reps mode or time mode as two cards (the chosen one
/// solid accent with a check), the note that it applies to every exercise
/// that supports both modes, then "Confirm". A dismiss changes nothing.
Future<void> showWorkoutModeSheet(BuildContext context) {
  return _showSheet<void>(context, builder: (context) => const _ModeSheet());
}

class _ModeSheet extends ConsumerStatefulWidget {
  const _ModeSheet();

  @override
  ConsumerState<_ModeSheet> createState() => _ModeSheetState();
}

class _ModeSheetState extends ConsumerState<_ModeSheet> {
  late bool _time = ref.read(workoutSettingsControllerProvider).timeMode;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    return Column(
      key: const Key('workout-mode-sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SheetTitle(title: l10n.rp3bModeSheetTitle),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 21),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  l10n.rp3bModeSheetBody,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: surfaces.mutedText,
                  ),
                ),
                const SizedBox(height: 24),
                _ModeOption(
                  key: const Key('workout-mode-reps'),
                  title: l10n.rp3bModeRepsTitle,
                  body: l10n.rp3bModeRepsBody,
                  selected: !_time,
                  onTap: () => setState(() => _time = false),
                ),
                const SizedBox(height: 16),
                _ModeOption(
                  key: const Key('workout-mode-time'),
                  title: l10n.rp3bModeTimeTitle,
                  body: l10n.rp3bModeTimeBody,
                  selected: _time,
                  onTap: () => setState(() => _time = true),
                ),
                const SizedBox(height: 24),
                Text(
                  l10n.rp3bModeNote,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: surfaces.mutedText,
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(21, 16, 21, 13),
          child: AzmPrimaryButton(
            key: const Key('workout-mode-confirm'),
            solid: true,
            label: l10n.rp3bModeConfirm,
            onPressed: () {
              Navigator.of(context).pop();
              unawaited(
                ref
                    .read(workoutSettingsControllerProvider.notifier)
                    .setTimeMode(_time),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// p140's option card: 383 × 97 dp, radius 18; chosen = the accent fill,
/// white text and a check disc at the end; otherwise white with a 1 dp
/// outline.
class _ModeOption extends StatelessWidget {
  const _ModeOption({
    required this.title,
    required this.body,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String title;
  final String body;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final ink = selected ? AzmTokens.surface : theme.colorScheme.onSurface;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      button: true,
      child: Material(
        color: selected ? AzmTokens.action : surfaces.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
          side: selected
              ? BorderSide.none
              : BorderSide(color: surfaces.divider),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 97),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 21, vertical: 16),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          body,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: selected ? ink : surfaces.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (selected)
                    const Icon(
                      Icons.check_circle,
                      color: AzmTokens.surface,
                      size: 32,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// --- Sound options (d082, d122; 1.8.0 p035, p120) -------------------------

/// Kept for the callers before PF3 (Voice options, PF6): opens
/// [showSoundOptionsSheet].
Future<void> showSoundOptionsDialog(BuildContext context) =>
    showSoundOptionsSheet(context);

/// "Sound options" (PF3, `p035`/`p120`): a bottom sheet on the page grey
/// with white cards: "Mute" (silences everything and keeps the switches,
/// REA4 C15), the voice guide with its volume, the sound effects (D-027's
/// Sounds switch) with their volume, then AZM's two rows for REA4 C12 and
/// C14 (coach tips; ticks under the voice), and "Done". Every change is
/// saved as it is made and applies at once.
Future<void> showSoundOptionsSheet(BuildContext context) {
  return _showSheet<void>(
    context,
    onPage: true,
    builder: (context) => const _SoundOptionsSheet(),
  );
}

class _SoundOptionsSheet extends ConsumerWidget {
  const _SoundOptionsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final settings = ref.watch(workoutSettingsControllerProvider);
    final sounds = ref.watch(soundEnabledControllerProvider);
    final controller = ref.read(workoutSettingsControllerProvider.notifier);
    final muted = settings.muteAll;
    final voiceOn = settings.voiceOn;
    final effectsOn = sounds && !muted;

    void stopVoice() => ref.read(voiceCoachProvider).stop();

    return Column(
      key: const Key('sound-options-sheet'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _SheetTitle(title: l10n.rp3SoundOptions),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: <Widget>[
              _SoundCard(
                child: _SwitchLine(
                  switchKey: const Key('sound-mute-switch'),
                  label: l10n.pf3SoundMute,
                  value: muted,
                  onChanged: (value) {
                    unawaited(controller.setMuteAll(value));
                    if (value) stopVoice();
                  },
                ),
              ),
              _SoundCard(
                child: Column(
                  children: <Widget>[
                    _SwitchLine(
                      switchKey: const Key('sound-voice-switch'),
                      label: l10n.rp3VoiceGuide,
                      value: voiceOn,
                      onChanged: (value) {
                        unawaited(controller.setVoiceEnabled(value));
                        if (!value) stopVoice();
                      },
                    ),
                    _VolumeLine(
                      sliderKey: const Key('sound-voice-volume'),
                      label: l10n.pf3SoundVoiceVolume,
                      value: settings.voiceVolume,
                      enabled: voiceOn,
                      onChanged: (value) =>
                          controller.previewVolumes(voice: value),
                      onChangeEnd: (value) =>
                          unawaited(controller.setVoiceVolume(value)),
                    ),
                  ],
                ),
              ),
              _SoundCard(
                child: Column(
                  children: <Widget>[
                    _SwitchLine(
                      switchKey: const Key('sound-effects-switch'),
                      label: l10n.rp3SoundEffects,
                      value: effectsOn,
                      onChanged: (value) {
                        if (value && muted) {
                          unawaited(controller.setMuteAll(false));
                        }
                        ref
                            .read(soundEnabledControllerProvider.notifier)
                            .select(value);
                      },
                    ),
                    _VolumeLine(
                      sliderKey: const Key('sound-effects-volume'),
                      label: l10n.pf3SoundEffectsVolume,
                      value: settings.effectsVolume,
                      enabled: effectsOn,
                      onChanged: (value) =>
                          controller.previewVolumes(effects: value),
                      onChangeEnd: (value) =>
                          unawaited(controller.setEffectsVolume(value)),
                    ),
                  ],
                ),
              ),
              _SoundCard(
                child: Column(
                  children: <Widget>[
                    _SwitchLine(
                      switchKey: const Key('sound-coach-tips-switch'),
                      label: l10n.pf3SoundCoachTips,
                      hint: l10n.pf3SoundCoachTipsHint,
                      value: settings.coachTips && !muted,
                      onChanged: voiceOn || muted
                          ? (value) => unawaited(controller.setCoachTips(value))
                          : null,
                    ),
                    _SwitchLine(
                      switchKey: const Key('sound-ticks-switch'),
                      label: l10n.pf3SoundTicks,
                      hint: l10n.pf3SoundTicksHint,
                      value: settings.ticksWithVoice,
                      onChanged: voiceOn && effectsOn
                          ? (value) =>
                                unawaited(controller.setTicksWithVoice(value))
                          : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _SheetDone(
          buttonKey: const Key('sound-options-ok'),
          onPressed: Navigator.of(context).pop,
        ),
      ],
    );
  }
}

/// `p120`'s white card: full width, radius 18, 21 dp inside, 10 dp apart.
class _SoundCard extends StatelessWidget {
  const _SoundCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: context.azmSurfaces.card,
        borderRadius: BorderRadius.circular(AzmTokens.radiusCardLarge),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(21, 12, 13, 12),
          child: child,
        ),
      ),
    );
  }
}

/// A label (with an optional grey hint) and its switch at the end, one
/// toggle to a screen reader; [onChanged] null greys it out.
class _SwitchLine extends StatelessWidget {
  const _SwitchLine({
    required this.switchKey,
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
  });

  final Key switchKey;
  final String label;
  final String? hint;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = context.azmSurfaces.mutedText;
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    label,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: onChanged == null ? muted : null,
                    ),
                  ),
                  if (hint != null)
                    Text(
                      hint!,
                      style: theme.textTheme.bodySmall?.copyWith(color: muted),
                    ),
                ],
              ),
            ),
            AzmSwitch(switchKey: switchKey, value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

/// `p120`'s slider between a low and a high speaker; disabled (grey) while
/// its sound is off. A screen reader hears [label] and a percentage.
class _VolumeLine extends StatelessWidget {
  const _VolumeLine({
    required this.sliderKey,
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final Key sliderKey;
  final String label;
  final double value;
  final bool enabled;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final muted = context.azmSurfaces.mutedText;
    return Row(
      children: <Widget>[
        ExcludeSemantics(child: Icon(Icons.volume_mute, color: muted)),
        Expanded(
          child: Semantics(
            label: label,
            child: Slider(
              key: sliderKey,
              value: value,
              semanticFormatterCallback: (value) => '${(value * 100).round()}%',
              onChanged: enabled ? onChanged : null,
              onChangeEnd: enabled ? onChangeEnd : null,
            ),
          ),
        ),
        ExcludeSemantics(child: Icon(Icons.volume_up, color: muted)),
      ],
    );
  }
}
