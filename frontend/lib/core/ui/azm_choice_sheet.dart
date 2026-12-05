import 'package:flutter/material.dart';

import '../../app/theme/azm_surfaces.dart';
import '../../app/theme/azm_tokens.dart';
import 'azm_buttons.dart';

/// One row of an [AzmWheelChoiceSheet].
class AzmWheelChoice<T> {
  const AzmWheelChoice({required this.value, required this.label, this.key});

  final T value;
  final String label;

  /// The row's key, for tests and the flows that keep their old keys.
  final Key? key;
}

/// The reference's wheel sheets (1.8.0 `p010` "first day of the week",
/// `p141` "choose the challenge level"): a white sheet with the 18 dp top
/// radius, the title at the reading start, the choices centred in 48 dp
/// rows with the selected one in the outlined tinted pill, then the
/// buttons (Save with Cancel beside it in `p010`, one Done in `p141`).
///
/// By default AZM draws every choice as a selectable button row (the
/// five-level picker). With [wheel] (PF4, `p010`) the choices scroll on a
/// wheel, three rows tall, the centred one on the grey pill: a tap on a
/// visible row centres it, and screen readers get one adjustable control
/// (swipe up or down to change the value) instead of the rows the wheel
/// hides. [confirmLabel] returns the selected value, [cancelLabel] (or a
/// tap outside) returns null.
class AzmWheelChoiceSheet<T> extends StatefulWidget {
  const AzmWheelChoiceSheet({
    required this.title,
    required this.choices,
    required this.initial,
    required this.confirmLabel,
    super.key,
    this.icon,
    this.cancelLabel,
    this.confirmKey,
    this.cancelKey,
    this.wheel = false,
  });

  final String title;
  final IconData? icon;
  final List<AzmWheelChoice<T>> choices;
  final T initial;
  final String confirmLabel;
  final String? cancelLabel;
  final Key? confirmKey;
  final Key? cancelKey;

  /// PF4: a scrolling wheel instead of the button rows.
  final bool wheel;

  @override
  State<AzmWheelChoiceSheet<T>> createState() => _AzmWheelChoiceSheetState<T>();
}

class _AzmWheelChoiceSheetState<T> extends State<AzmWheelChoiceSheet<T>> {
  late T _selected = widget.initial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    // DR1 (D-060 Q3): a sheet's confirm is the solid blue.
    final confirm = AzmPrimaryButton(
      key: widget.confirmKey,
      solid: true,
      minHeight: azmProminentButtonHeight,
      label: widget.confirmLabel,
      onPressed: () => Navigator.of(context).pop(_selected),
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(21, 36, 21, 21),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Row(
                children: <Widget>[
                  Flexible(
                    child: Text(
                      widget.title,
                      style: theme.textTheme.headlineSmall,
                    ),
                  ),
                  if (widget.icon != null) ...<Widget>[
                    const SizedBox(width: AzmTokens.spaceSmMd),
                    ExcludeSemantics(
                      child: Icon(widget.icon, color: surfaces.accent),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AzmTokens.spaceLg),
            if (widget.wheel)
              _ScrollingWheel<T>(
                choices: widget.choices,
                selected: _selected,
                onChanged: (value) => setState(() => _selected = value),
              )
            else
              for (final choice in widget.choices)
                _WheelRow(
                  key: choice.key,
                  label: choice.label,
                  selected: choice.value == _selected,
                  onTap: () => setState(() => _selected = choice.value),
                ),
            const SizedBox(height: AzmTokens.spaceLg),
            if (widget.cancelLabel == null)
              confirm
            else
              Row(
                children: <Widget>[
                  Expanded(
                    child: AzmSecondaryButton(
                      key: widget.cancelKey,
                      minHeight: azmProminentButtonHeight,
                      label: widget.cancelLabel!,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 17),
                  Expanded(child: confirm),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// PF4 (`p010`, dump `ui/p010`): the scrolling wheel, three 56 dp rows (48
/// at the reference's size, grown so a row stays a 48 dp target with its
/// padding), the centred row on the 48 dp grey pill in the primary text
/// colour, the others in the secondary grey (the reference's lighter wheel
/// grey fails WCAG AA). The rows grow with the text scale.
class _ScrollingWheel<T> extends StatefulWidget {
  const _ScrollingWheel({
    required this.choices,
    required this.selected,
    required this.onChanged,
  });

  final List<AzmWheelChoice<T>> choices;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  State<_ScrollingWheel<T>> createState() => _ScrollingWheelState<T>();
}

class _ScrollingWheelState<T> extends State<_ScrollingWheel<T>> {
  late final FixedExtentScrollController _controller =
      FixedExtentScrollController(initialItem: _indexOf(widget.selected));

  int _indexOf(T value) {
    final index = widget.choices.indexWhere((choice) => choice.value == value);
    return index < 0 ? 0 : index;
  }

  void _moveTo(int index) => _controller.animateToItem(
    index,
    duration: AzmTokens.shortMotion,
    curve: Curves.easeOut,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final extent = MediaQuery.textScalerOf(context).scale(56);
    final index = _indexOf(widget.selected);
    final choices = widget.choices;
    return Semantics(
      key: const Key('azm-wheel'),
      container: true,
      slider: true,
      value: choices[index].label,
      increasedValue: index + 1 < choices.length
          ? choices[index + 1].label
          : null,
      decreasedValue: index > 0 ? choices[index - 1].label : null,
      onIncrease: index + 1 < choices.length ? () => _moveTo(index + 1) : null,
      onDecrease: index > 0 ? () => _moveTo(index - 1) : null,
      child: ExcludeSemantics(
        child: SizedBox(
          height: extent * 3,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Container(
                height: extent - 8,
                margin: const EdgeInsets.symmetric(horizontal: 30),
                decoration: BoxDecoration(
                  color: surfaces.surfaceMuted,
                  borderRadius: BorderRadius.circular(AzmTokens.radiusPill),
                ),
              ),
              ListWheelScrollView.useDelegate(
                controller: _controller,
                itemExtent: extent,
                diameterRatio: 3,
                physics: const FixedExtentScrollPhysics(),
                onSelectedItemChanged: (i) =>
                    widget.onChanged(choices[i].value),
                childDelegate: ListWheelChildBuilderDelegate(
                  childCount: choices.length,
                  builder: (context, i) {
                    final selected = choices[i].value == widget.selected;
                    return GestureDetector(
                      key: choices[i].key,
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _moveTo(i),
                      child: Center(
                        child: Text(
                          choices[i].label,
                          maxLines: 1,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w400,
                            color: selected
                                ? theme.colorScheme.onSurface
                                : surfaces.mutedText,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A wheel row: 48 dp, the label centred; selected, the 1.5 dp primary
/// outline on the primary tint with the label in the accent (`p141`),
/// otherwise the secondary grey (the reference's lighter wheel grey fails
/// WCAG AA for text).
class _WheelRow extends StatelessWidget {
  const _WheelRow({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final radius = BorderRadius.circular(AzmTokens.radiusCard);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: radius,
              // The tint over the card, so it holds in the dark theme too.
              color: selected
                  ? Color.alphaBlend(
                      surfaces.accent.withValues(alpha: 0.1),
                      surfaces.card,
                    )
                  : null,
              border: selected
                  ? Border.all(color: surfaces.accent, width: 1.5)
                  : null,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AzmTokens.minTapTarget + 12,
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AzmTokens.spaceMd,
                    vertical: AzmTokens.spaceSm,
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: selected ? surfaces.accent : surfaces.mutedText,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens an [AzmWheelChoiceSheet] above the tab shell and returns the
/// confirmed value, or null.
Future<T?> showAzmWheelChoiceSheet<T>({
  required BuildContext context,
  required String title,
  required List<AzmWheelChoice<T>> choices,
  required T initial,
  required String confirmLabel,
  IconData? icon,
  String? cancelLabel,
  Key? sheetKey,
  Key? confirmKey,
  Key? cancelKey,
  bool wheel = false,
}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: false,
  builder: (_) => AzmWheelChoiceSheet<T>(
    key: sheetKey,
    title: title,
    icon: icon,
    choices: choices,
    initial: initial,
    confirmLabel: confirmLabel,
    cancelLabel: cancelLabel,
    confirmKey: confirmKey,
    cancelKey: cancelKey,
    wheel: wheel,
  ),
);
