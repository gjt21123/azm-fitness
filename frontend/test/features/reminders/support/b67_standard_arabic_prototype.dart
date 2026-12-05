import 'package:flutter/material.dart';
import 'package:azm_app/features/reminders/presentation/large_text_reminder_picker.dart'
    show ReminderDialGeometry, ReminderDialDecoration;

// TEST ONLY: B67 feasibility model, never imported by shipping lib/.
// Dialog/input mechanics derive from AZM's original B65 component at 833b7602.
// No Flutter SDK or reference implementation/assets are copied. This deliberately
// exposes the whole-dialog/header/indicator tradeoff before an activation decision.
Future<TimeOfDay?> showB67Prototype(BuildContext context, TimeOfDay initial) =>
    showDialog<TimeOfDay>(
      context: context,
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: B67Picker(initial: initial),
      ),
    );

// Native standard-size radii, with only midnight/noon exchanging radial slots.
// The base nearest-center algorithm dispatches through this point() override;
// painting, pointer input and semantic node placement therefore agree.
class B67Geometry extends ReminderDialGeometry {
  const B67Geometry(super.size);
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

class B67Picker extends StatefulWidget {
  const B67Picker({required this.initial, super.key});
  final TimeOfDay initial;
  @override
  State<B67Picker> createState() => _B67PickerState();
}

class _B67PickerState extends State<B67Picker> {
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
        key: Key(hour ? 'b67-input-hour' : 'b67-input-minute'),
        controller: hour ? _hour : _minute,
        style: theme.textTheme.displayMedium,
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
        key: Key(hour ? 'b67-hour-control' : 'b67-minute-control'),
        label: hour ? l.timePickerHourLabel : l.timePickerMinuteLabel,
        selected: _hours == hour,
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
                style: theme.textTheme.displayLarge?.copyWith(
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
      key: const Key('b67-prototype-dialog'),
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
                  B67Dial(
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
                      key: const Key('b67-entry-toggle'),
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
                      key: const Key('b67-cancel'),
                      onPressed: () => Navigator.pop(context),
                      child: Text(l.cancelButtonLabel),
                    ),
                    TextButton(
                      key: const Key('b67-confirm'),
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

class B67Dial extends StatelessWidget {
  const B67Dial({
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
    const geometry = B67Geometry(Size.square(256));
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
      key: const Key('b67-dial'),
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
                      key: Key('b67-label-$value'),
                      label: hours
                          ? l.timePickerHourLabel
                          : l.timePickerMinuteLabel,
                      value: text,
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
