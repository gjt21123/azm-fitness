import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Coordinator-approved public-API large-text24h fallback. The shared entry
/// point retains Material below its calibrated boundary and for12h clocks.
Future<TimeOfDay?> showLargeTextReminderPicker(
  BuildContext context,
  TimeOfDay initial,
) => showDialog<TimeOfDay>(
  context: context,
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
    child: LargeTextReminderPicker(initial: initial),
  ),
);

/// One geometry for label placement, selection and nearest-center pointer input.
/// 256dp face; measured hypothesis outer+3 / inner-4 from native 100/72 radii.
class ReminderDialGeometry {
  const ReminderDialGeometry(this.size);
  final Size size;
  Offset get center => size.center(Offset.zero);
  double get faceRadius => size.shortestSide / 2;
  double get outerRadius => faceRadius - 25;
  double get innerRadius => outerRadius - 35;

  Offset point(int value, {required bool hours}) {
    final slot = hours ? value % 12 : value / 5;
    final angle = slot * math.pi / 6 - math.pi / 2;
    final radius = hours && value >= 12 ? innerRadius : outerRadius;
    return center + Offset(math.cos(angle), math.sin(angle)) * radius;
  }

  int valueAt(Offset position, {required bool hours}) {
    if (hours) {
      var nearest = 0, distance = double.infinity;
      for (var hour = 0; hour < 24; hour++) {
        final candidate = (point(hour, hours: true) - position).distanceSquared;
        if (candidate < distance) {
          nearest = hour;
          distance = candidate;
        }
      }
      return nearest;
    }
    final offset = position - center;
    final angle =
        (math.atan2(offset.dy, offset.dx) + math.pi / 2) % (2 * math.pi);
    return (angle / (2 * math.pi) * 60).round() % 60;
  }
}

class LargeTextReminderPicker extends StatefulWidget {
  const LargeTextReminderPicker({required this.initial, super.key});
  final TimeOfDay initial;
  @override
  State<LargeTextReminderPicker> createState() =>
      _LargeTextReminderPickerState();
}

class _LargeTextReminderPickerState extends State<LargeTextReminderPicker> {
  late TimeOfDay _time = widget.initial;
  late final _hour = TextEditingController(text: '${_time.hour}');
  late final _minute = TextEditingController(text: '${_time.minute}');
  final _form = GlobalKey<FormState>();
  bool _hours = true, _input = false;

  @override
  void dispose() {
    _hour.dispose();
    _minute.dispose();
    super.dispose();
  }

  int? _number(String? text) => int.tryParse(
    String.fromCharCodes(
      (text ?? '').runes.map(
        (r) => r >= 0x660 && r <= 0x669
            ? r - 0x660 + 48
            : r >= 0x6f0 && r <= 0x6f9
            ? r - 0x6f0 + 48
            : r,
      ),
    ),
  );

  bool _readInput() {
    if (!_form.currentState!.validate()) return false;
    _time = TimeOfDay(
      hour: _number(_hour.text)!,
      minute: _number(_minute.text)!,
    );
    return true;
  }

  void _choose(int value, {bool advance = false}) => setState(() {
    _time = _hours
        ? _time.replacing(hour: value)
        : _time.replacing(minute: value);
    if (_hours && advance) _hours = false;
  });

  @override
  Widget build(BuildContext context) {
    final l = MaterialLocalizations.of(context), theme = Theme.of(context);
    final hourText = l.formatHour(_time, alwaysUse24HourFormat: true);
    final minuteText = l.formatMinute(_time);
    final face = theme.brightness == Brightness.light
        ? const Color(0xffeeeeee)
        : theme.colorScheme.surfaceContainerHighest;
    Widget field(bool hour) => Expanded(
      child: TextFormField(
        key: Key(hour ? 'b65-input-hour' : 'b65-input-minute'),
        controller: hour ? _hour : _minute,
        keyboardType: TextInputType.number,
        textDirection: TextDirection.ltr,
        maxLength: 2,
        decoration: InputDecoration(
          labelText: hour ? l.timePickerHourLabel : l.timePickerMinuteLabel,
          counterText: '',
          errorMaxLines: 3,
        ),
        validator: (text) {
          final value = _number(text);
          return value == null || value < 0 || value > (hour ? 23 : 59)
              ? l.invalidTimeLabel
              : null;
        },
      ),
    );
    Widget header(bool hour) => Expanded(
      child: Semantics(
        key: Key(hour ? 'b65-hour-control' : 'b65-minute-control'),
        label: hour ? l.timePickerHourLabel : l.timePickerMinuteLabel,
        button: true,
        excludeSemantics: true,
        onTap: () => setState(() => _hours = hour),
        value: hour ? hourText : minuteText,
        increasedValue: hour
            ? l.formatHour(
                _time.replacing(hour: (_time.hour + 1) % 24),
                alwaysUse24HourFormat: true,
              )
            : l.formatMinute(_time.replacing(minute: (_time.minute + 1) % 60)),
        decreasedValue: hour
            ? l.formatHour(
                _time.replacing(hour: (_time.hour - 1) % 24),
                alwaysUse24HourFormat: true,
              )
            : l.formatMinute(_time.replacing(minute: (_time.minute - 1) % 60)),
        onIncrease: () => setState(
          () => _time = hour
              ? _time.replacing(hour: (_time.hour + 1) % 24)
              : _time.replacing(minute: (_time.minute + 1) % 60),
        ),
        onDecrease: () => setState(
          () => _time = hour
              ? _time.replacing(hour: (_time.hour - 1) % 24)
              : _time.replacing(minute: (_time.minute - 1) % 60),
        ),
        child: TextButton(
          onPressed: () => setState(() => _hours = hour),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                hour ? l.timePickerHourLabel : l.timePickerMinuteLabel,
                style: theme.textTheme.labelLarge,
              ),
              Text(
                hour ? hourText : minuteText,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: _hours == hour
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Dialog(
      key: const Key('b65-prototype-dialog'),
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _input ? l.timePickerInputHelpText : l.timePickerDialHelpText,
                ),
                const SizedBox(height: 12),
                if (_input)
                  Form(
                    key: _form,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        field(true),
                        const SizedBox(width: 12),
                        field(false),
                      ],
                    ),
                  )
                else ...[
                  Row(children: [header(true), header(false)]),
                  const SizedBox(height: 12),
                  ReminderLargeTextDial(
                    time: _time,
                    hours: _hours,
                    face: face,
                    onChanged: (v) => _choose(v),
                    onSelected: (v) => _choose(v, advance: true),
                    onSelectionEnd: () => setState(() => _hours = false),
                  ),
                ],
                const SizedBox(height: 12),
                OverflowBar(
                  spacing: 8,
                  overflowSpacing: 8,
                  children: [
                    IconButton(
                      key: const Key('b65-entry-toggle'),
                      tooltip: _input
                          ? l.dialModeButtonLabel
                          : l.inputTimeModeButtonLabel,
                      icon: Icon(
                        _input ? Icons.access_time : Icons.keyboard_outlined,
                      ),
                      onPressed: () {
                        if (_input && !_readInput()) return;
                        setState(() {
                          _input = !_input;
                          _hour.text = '${_time.hour}';
                          _minute.text = '${_time.minute}';
                        });
                      },
                    ),
                    TextButton(
                      key: const Key('b65-cancel'),
                      onPressed: () => Navigator.pop(context),
                      child: Text(l.cancelButtonLabel),
                    ),
                    TextButton(
                      key: const Key('b65-confirm'),
                      onPressed: () {
                        if (_input && !_readInput()) return;
                        Navigator.pop(context, _time);
                      },
                      child: Text(l.okButtonLabel),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// No filled selection disk: it recolored neighboring full-size numerals.
/// Selected ink uses the AA primary color; a short hand and an adjacent underline
/// identify the selected hour without painting behind/over any numeral. Minutes
/// retain an open rim arc, including values between the printed five-minute labels. Native clock values
/// and this geometry also drive all individually actionable semantics nodes.
class ReminderLargeTextDial extends StatelessWidget {
  const ReminderLargeTextDial({
    required this.time,
    required this.hours,
    required this.face,
    required this.onChanged,
    required this.onSelected,
    required this.onSelectionEnd,
    super.key,
  });
  final TimeOfDay time;
  final bool hours;
  final Color face;
  final ValueChanged<int> onChanged, onSelected;
  final VoidCallback onSelectionEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), l = MaterialLocalizations.of(context);
    const geometry = ReminderDialGeometry(Size.square(256));
    final selected = hours ? time.hour : time.minute;
    final values = hours
        ? List<int>.generate(24, (i) => i)
        : List<int>.generate(12, (i) => i * 5);
    final style = theme.textTheme.bodyLarge!;
    final scaler = MediaQuery.textScalerOf(context);
    String label(int value) => hours
        ? value == 0
              ? l.formatHour(
                  const TimeOfDay(hour: 0, minute: 0),
                  alwaysUse24HourFormat: true,
                )
              : l.formatDecimal(value)
        : l.formatMinute(TimeOfDay(hour: 0, minute: value));
    Offset? marker;
    if (hours) {
      final selectedText = TextPainter(
        text: TextSpan(text: label(selected), style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      marker =
          geometry.point(selected, hours: true) +
          Offset(
            0,
            -selectedText.height / 2 +
                selectedText.computeDistanceToActualBaseline(
                  TextBaseline.alphabetic,
                ) +
                3,
          );
      selectedText.dispose();
    }
    return GestureDetector(
      key: const Key('b65-dial'),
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
                painter: ReminderDialDecoration(
                  geometry: geometry,
                  value: selected,
                  hours: hours,
                  face: face,
                  accent: theme.colorScheme.primary,
                  marker: marker,
                ),
              ),
            ),
            for (final value in values)
              Builder(
                builder: (context) {
                  final text = label(value);
                  final center = geometry.point(value, hours: hours);
                  return Positioned(
                    left: center.dx - 24,
                    top: center.dy - 24,
                    width: 48,
                    height: 48,
                    child: Semantics(
                      key: Key('b65-label-$value'),
                      label: text,
                      button: true,
                      selected: value == selected,
                      inMutuallyExclusiveGroup: true,
                      onTap: () => onSelected(value),
                      excludeSemantics: true,
                      child: Center(
                        child: OverflowBox(
                          minWidth: 0,
                          maxWidth: double.infinity,
                          minHeight: 0,
                          maxHeight: double.infinity,
                          child: Text(
                            text,
                            textDirection: TextDirection.ltr,
                            style: style.copyWith(
                              color: value == selected
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class ReminderDialDecoration extends CustomPainter {
  const ReminderDialDecoration({
    required this.geometry,
    required this.value,
    required this.hours,
    required this.face,
    required this.accent,
    this.marker,
  });
  final ReminderDialGeometry geometry;
  final int value;
  final bool hours;
  final Color face, accent;
  final Offset? marker;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      geometry.center,
      geometry.faceRadius,
      Paint()..color = face,
    );
    final target = geometry.point(value, hours: hours),
        direction = target - geometry.center;
    final paint = Paint()
      ..color = accent
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    // Stop inside the central clear region; do not cross inner-ring text.
    canvas.drawLine(
      geometry.center,
      geometry.center +
          direction / direction.distance * (geometry.innerRadius - 30),
      paint,
    );
    canvas.drawCircle(geometry.center, 3, Paint()..color = accent);
    final indicator = marker;
    if (indicator != null) {
      // A baseline-anchored underline identifies the actual selected ring even
      // without hue. It stays beside the glyph; no disk recolors its neighbors.
      canvas.drawLine(
        indicator - const Offset(4, 0),
        indicator + const Offset(4, 0),
        paint,
      );
    } else {
      final angle = math.atan2(direction.dy, direction.dx);
      canvas.drawArc(
        Rect.fromCircle(
          center: geometry.center,
          radius: geometry.faceRadius - 2,
        ),
        angle - .10,
        .20,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(ReminderDialDecoration old) =>
      old.value != value ||
      old.hours != hours ||
      old.face != face ||
      old.accent != accent ||
      old.marker != marker;
}
