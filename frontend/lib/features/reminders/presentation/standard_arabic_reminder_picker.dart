import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'large_text_reminder_picker.dart' show ReminderDialGeometry;

// Coordinator-approved B67 standard Arabic24h portrait presentation.
// The shared reminder entry limits this to the measured normal-size layouts;
// B65 large-text and all retained Material routes remain separate.
class StandardReminderDialGeometry extends ReminderDialGeometry {
  const StandardReminderDialGeometry(super.size);
  @override
  double get outerRadius => faceRadius - 28;
  @override
  double get innerRadius => outerRadius - 28;
  @override
  Offset point(int value, {required bool hours}) => super.point(
    hours && value == 0
        ? 12
        : hours && value == 12
        ? 0
        : value,
    hours: hours,
  );
}

Future<TimeOfDay?> showStandardArabicReminderPicker(
  BuildContext context,
  TimeOfDay initial,
) => showDialog<TimeOfDay>(
  context: context,
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
    child: StandardArabicReminderPicker(initial: initial),
  ),
);

class StandardArabicReminderPicker extends StatefulWidget {
  const StandardArabicReminderPicker({required this.initial, super.key});
  final TimeOfDay initial;
  @override
  State<StandardArabicReminderPicker> createState() =>
      _StandardArabicReminderPickerState();
}

class _StandardArabicReminderPickerState
    extends State<StandardArabicReminderPicker> {
  late TimeOfDay _time = widget.initial;
  late final _hour = TextEditingController(), _minute = TextEditingController();
  bool _hours = true, _input = false, _error = false, _closing = false;
  void _dismiss([TimeOfDay? value]) {
    if (_closing) return;
    _closing = true;
    Navigator.pop(context, value);
  }

  final _hourFocus = FocusNode(), _minuteFocus = FocusNode();
  @override
  void initState() {
    super.initState();
    for (final pair in [(_hourFocus, _hour), (_minuteFocus, _minute)]) {
      pair.$1.addListener(() {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _hourFocus.dispose();
    _minuteFocus.dispose();
    _hour.dispose();
    _minute.dispose();
    super.dispose();
  }

  void _select(int value, {bool advance = false}) => setState(() {
    _time = _hours
        ? _time.replacing(hour: value)
        : _time.replacing(minute: value);
    if (_hours && advance) _hours = false;
  });
  void _enterInput() {
    final l = MaterialLocalizations.of(context);
    setState(() {
      final h = l.formatHour(_time, alwaysUse24HourFormat: true),
          m = l.formatMinute(_time);
      // Keep the user's selection when returning to an unchanged numeric draft.
      if (_hour.text != h) _hour.text = h;
      if (_minute.text != m) _minute.text = m;
      _input = true;
      _error = false;
    });
  }

  bool _read() {
    final h = int.tryParse(_hour.text), m = int.tryParse(_minute.text);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      setState(() => _error = true);
      return false;
    }
    _time = TimeOfDay(hour: h, minute: m);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context),
        l = MaterialLocalizations.of(context),
        scheme = theme.colorScheme;
    // Measured normal100% portrait bounds. A vertical viewport keeps draft
    // controls reachable if a keyboard or rotation reduces the available height.
    final style = theme.textTheme.displayLarge!;
    Widget header(bool hour) => Expanded(
      child: Semantics(
        key: Key(
          hour
              ? 'reminder-standard-hour-control'
              : 'reminder-standard-minute-control',
        ),
        button: true,
        label: hour ? l.timePickerHourLabel : l.timePickerMinuteLabel,
        value: hour
            ? l.formatHour(_time, alwaysUse24HourFormat: true)
            : l.formatMinute(_time),
        increasedValue: hour
            ? l.formatHour(
                _time.replacing(hour: (_time.hour + 1) % 24),
                alwaysUse24HourFormat: true,
              )
            : l.formatMinute(_time.replacing(minute: (_time.minute + 1) % 60)),
        decreasedValue: hour
            ? l.formatHour(
                _time.replacing(hour: (_time.hour + 23) % 24),
                alwaysUse24HourFormat: true,
              )
            : l.formatMinute(_time.replacing(minute: (_time.minute + 59) % 60)),
        selected: _hours == hour,
        excludeSemantics: true,
        onTap: () => setState(() => _hours = hour),
        onIncrease: () => setState(
          () => _time = hour
              ? _time.replacing(hour: (_time.hour + 1) % 24)
              : _time.replacing(minute: (_time.minute + 1) % 60),
        ),
        onDecrease: () => setState(
          () => _time = hour
              ? _time.replacing(hour: (_time.hour + 23) % 24)
              : _time.replacing(minute: (_time.minute + 59) % 60),
        ),
        child: SizedBox(
          height: 80,
          child: Material(
            color: _hours == hour
                ? scheme.primaryContainer
                : scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => setState(() => _hours = hour),
              onDoubleTap: _enterInput,
              child: Center(
                child: Text(
                  hour
                      ? l.formatHour(_time, alwaysUse24HourFormat: true)
                      : l.formatMinute(_time),
                  textDirection: TextDirection.ltr,
                  style: style.copyWith(
                    color: _hours == hour
                        ? scheme.onPrimaryContainer
                        : scheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Widget separator() => SizedBox(
      width: 24,
      child: Center(
        child: Text(
          ':',
          textDirection: TextDirection.ltr,
          style: style.copyWith(height: 1),
        ),
      ),
    );
    bool invalid(bool hour) {
      final v = int.tryParse((hour ? _hour : _minute).text);
      return v == null || v < 0 || v > (hour ? 23 : 59);
    }

    Widget field(bool hour) {
      final focused = (hour ? _hourFocus : _minuteFocus).hasFocus,
          bad = _error && invalid(hour);
      return Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              key: Key(
                hour
                    ? 'reminder-standard-input-hour-sem'
                    : 'reminder-standard-input-minute-sem',
              ),
              label: hour ? l.timePickerHourLabel : l.timePickerMinuteLabel,
              child: SizedBox(
                height: 72,
                child: TextField(
                  key: Key(
                    hour
                        ? 'reminder-standard-input-hour'
                        : 'reminder-standard-input-minute',
                  ),
                  controller: hour ? _hour : _minute,
                  focusNode: hour ? _hourFocus : _minuteFocus,
                  textInputAction: hour
                      ? TextInputAction.next
                      : TextInputAction.done,
                  style: theme.textTheme.displayMedium!.copyWith(
                    color: focused
                        ? scheme.onPrimaryContainer
                        : scheme.onSurface,
                  ),
                  cursorColor: bad ? scheme.error : scheme.primary,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.number,
                  maxLength: 2,
                  decoration: InputDecoration(
                    counterText: '',
                    filled: true,
                    fillColor: focused
                        ? Color.alphaBlend(
                            scheme.onPrimaryContainer.withValues(
                              alpha: 26 / 255,
                            ),
                            scheme.primaryContainer,
                          )
                        : scheme.surfaceContainerHighest,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: bad
                          ? BorderSide(color: scheme.error)
                          : BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: bad ? scheme.error : scheme.primary,
                        width: 2,
                      ),
                    ),
                  ),
                  onChanged: (text) {
                    final v = int.tryParse(text);
                    if (hour &&
                        text.length == 2 &&
                        v != null &&
                        v >= 0 &&
                        v < 24) {
                      _minuteFocus.requestFocus();
                    }
                    if (_error) {
                      setState(() => _error = invalid(true) || invalid(false));
                    }
                  },
                  onEditingComplete: () {
                    if (hour) {
                      _minuteFocus.requestFocus();
                    } else {
                      _minuteFocus.unfocus();
                    }
                  },
                ),
              ),
            ),
            if (!_error) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: ExcludeSemantics(
                  child: Text(
                    hour ? l.timePickerHourLabel : l.timePickerMinuteLabel,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    final actions = SizedBox(
      height: 48,
      child: Row(
        children: [
          IconButton(
            key: const Key('reminder-standard-entry-toggle'),
            tooltip: _input
                ? l.dialModeButtonLabel
                : l.inputTimeModeButtonLabel,
            icon: Icon(_input ? Icons.access_time : Icons.keyboard_outlined),
            onPressed: () {
              if (!_input) {
                _enterInput();
              } else if (_read()) {
                setState(() => _input = false);
              }
            },
          ),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    key: const Key('reminder-standard-cancel'),
                    onPressed: () => _dismiss(),
                    child: Text(l.cancelButtonLabel),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    key: const Key('reminder-standard-confirm'),
                    onPressed: () {
                      if (!_input || _read()) _dismiss(_time);
                    },
                    child: Text(l.okButtonLabel),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return Dialog(
      key: const Key('reminder-standard-dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      backgroundColor: scheme.surfaceContainerHigh,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: SizedBox(
            width: _input ? 248 : 310,
            height: _input ? 216 : 468,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: _input ? 43 : 35,
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: Text(
                      _input
                          ? l.timePickerInputHelpText
                          : l.timePickerDialHelpText,
                    ),
                  ),
                ),
                if (_input) ...[
                  Row(
                    textDirection: TextDirection.ltr,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      field(true),
                      SizedBox(width: 24, height: 72, child: separator()),
                      field(false),
                    ],
                  ),
                  if (_error) ...[
                    const SizedBox(height: 10),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        l.invalidTimeLabel,
                        style: theme.textTheme.bodyMedium!.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                ] else ...[
                  Semantics(
                    key: const Key('reminder-standard-header'),
                    container: true,
                    label: l.formatTimeOfDay(
                      _time,
                      alwaysUse24HourFormat: true,
                    ),
                    child: Row(
                      textDirection: TextDirection.ltr,
                      children: [header(true), separator(), header(false)],
                    ),
                  ),
                  const SizedBox(height: 28),
                  Expanded(
                    child: Center(
                      child: StandardArabicReminderDial(
                        time: _time,
                        hours: _hours,
                        onChanged: (v) => _select(v),
                        onSelected: (v) => _select(v, advance: true),
                        onSelectionEnd: () => setState(() => _hours = false),
                      ),
                    ),
                  ),
                ],
                actions,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class StandardArabicReminderDial extends StatelessWidget {
  const StandardArabicReminderDial({
    required this.time,
    required this.hours,
    required this.onChanged,
    required this.onSelected,
    required this.onSelectionEnd,
    super.key,
  });
  final TimeOfDay time;
  final bool hours;
  final ValueChanged<int> onChanged, onSelected;
  final VoidCallback onSelectionEnd;
  static const geometry = StandardReminderDialGeometry(Size.square(256));
  static const diskRadius = 16.0;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context),
        l = MaterialLocalizations.of(context),
        s = theme.colorScheme;
    final values = hours
            ? List.generate(24, (i) => i)
            : List.generate(12, (i) => i * 5),
        chosen = hours ? time.hour : time.minute;
    final texts = <int, String>{
      for (final v in values)
        v: hours
            ? (v == 0
                  ? l.formatHour(
                      const TimeOfDay(hour: 0, minute: 0),
                      alwaysUse24HourFormat: true,
                    )
                  : l.formatDecimal(v))
            : l.formatMinute(TimeOfDay(hour: 0, minute: v)),
    };
    final rectangles = <int, Rect>{};
    for (final v in values) {
      final p = TextPainter(
        text: TextSpan(text: texts[v], style: theme.textTheme.bodyLarge),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      rectangles[v] = Rect.fromCenter(
        center: geometry.point(v, hours: hours),
        width: p.width,
        height: p.height,
      );
      p.dispose();
    }
    return GestureDetector(
      key: const Key('reminder-standard-dial'),
      excludeFromSemantics: true,
      onTapUp: (e) =>
          onSelected(geometry.valueAt(e.localPosition, hours: hours)),
      onPanStart: (e) =>
          onChanged(geometry.valueAt(e.localPosition, hours: hours)),
      onPanUpdate: (e) =>
          onChanged(geometry.valueAt(e.localPosition, hours: hours)),
      onPanEnd: (_) => onSelectionEnd(),
      child: SizedBox.square(
        dimension: 256,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: StandardReminderSelection(
                  geometry: geometry,
                  value: chosen,
                  hours: hours,
                  face: theme.brightness == Brightness.light
                      ? const Color(0xffeeeeee)
                      : s.surfaceContainerHighest,
                  accent: s.primary,
                  avoid: [
                    for (final v in values)
                      if (v != chosen) rectangles[v]!.inflate(1),
                  ],
                ),
              ),
            ),
            for (final v in values)
              Positioned(
                left: geometry.point(v, hours: hours).dx - 24,
                top: geometry.point(v, hours: hours).dy - 24,
                width: 48,
                height: 48,
                child: Semantics(
                  key: Key('reminder-standard-label-$v'),
                  label: hours
                      ? l.timePickerHourLabel
                      : l.timePickerMinuteLabel,
                  value: texts[v],
                  button: true,
                  selected: v == chosen,
                  inMutuallyExclusiveGroup: true,
                  excludeSemantics: true,
                  onTap: () => onSelected(v),
                  child: Center(
                    child: OverflowBox(
                      minWidth: 0,
                      maxWidth: double.infinity,
                      minHeight: 0,
                      maxHeight: double.infinity,
                      child: Builder(
                        builder: (context) {
                          final label = Text(
                            texts[v]!,
                            textDirection: TextDirection.ltr,
                            style: theme.textTheme.bodyLarge!.copyWith(
                              color: v == chosen ? s.onPrimary : s.onSurface,
                            ),
                          );
                          if (hours ||
                              v == chosen ||
                              !rectangles[v]!.overlaps(
                                Rect.fromCircle(
                                  center: geometry.point(chosen, hours: false),
                                  radius: diskRadius,
                                ),
                              )) {
                            return label;
                          }
                          final offset =
                              geometry.point(chosen, hours: false) -
                              geometry.point(v, hours: false);
                          // Between five-minute labels the disk may cover only
                          // part of a neighbor. Keep its ink contrasting on each
                          // background without moving or enlarging the glyph.
                          return ShaderMask(
                            blendMode: BlendMode.srcIn,
                            shaderCallback: (bounds) => ui.Gradient.radial(
                              bounds.center + offset,
                              diskRadius,
                              [s.onPrimary, s.onSurface],
                              [1.0, 1.0],
                            ),
                            child: label,
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// Original app-owned drawing. The complete radial hand is interrupted only
// inside neighboring label rectangles, so it cannot repaint their ink/counters.
// A measured16dp disk covers selected full17sp ink, staying clear of neighbors.
class StandardReminderSelection extends CustomPainter {
  const StandardReminderSelection({
    required this.geometry,
    required this.value,
    required this.hours,
    required this.face,
    required this.accent,
    required this.avoid,
  });
  final StandardReminderDialGeometry geometry;
  final int value;
  final bool hours;
  final Color face, accent;
  final List<Rect> avoid;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      geometry.center,
      geometry.faceRadius,
      Paint()..color = face,
    );
    final hand = Path()..addRect(Offset.zero & size);
    for (final r in avoid) {
      hand.addRect(r);
    }
    hand.fillType = PathFillType.evenOdd;
    final target = geometry.point(value, hours: hours);
    canvas.save();
    canvas.clipPath(hand);
    canvas.drawLine(
      geometry.center,
      target,
      Paint()
        ..color = accent
        ..strokeWidth = 2,
    );
    canvas.restore();
    canvas.drawCircle(geometry.center, 3, Paint()..color = accent);
    canvas.drawCircle(
      target,
      StandardArabicReminderDial.diskRadius,
      Paint()..color = accent,
    );
  }

  @override
  bool shouldRepaint(StandardReminderSelection old) =>
      old.value != value ||
      old.hours != hours ||
      old.face != face ||
      old.accent != accent;
}
