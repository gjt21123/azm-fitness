import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_scale.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../reminders/application/reminders_controller.dart';
import '../../reminders/data/reminder_scheduler.dart';
import '../../reminders/domain/reminder.dart';
import '../application/active_workout_controller.dart';
import 'workout_settings_sheet.dart';

/// RP3b (1.8.0 `p106`): after the user's **first** confirmed completed
/// workout (SR6's count is one), the result page opens "Set your next
/// workout time". The count only grows, so the sheet comes once per
/// install; SR6b's reminder card still comes from the second workout when
/// no reminder was set (SR6b-D03). It is part of the result page, as in
/// 1.8.0, not one of SP1b-D01's offer slots: the store review, the reminder
/// card and the paywall offer keep their order (RP3b-D07).
///
/// Every unknown fails closed, as SR6b's gate does: a reminder document not
/// read yet (never awaited) or unreadable, a reminder already set, or a
/// count other than one means no sheet.
///
/// The state is the `clientSessionId` of the summary showing the sheet.
class NextWorkoutPromptController extends Notifier<String?> {
  final Map<String, Future<bool>> _claims = <String, Future<bool>>{};

  @override
  String? build() => null;

  /// Whether the summary of [clientSessionId] opens the sheet; decided once
  /// per session, so a rebuild never asks twice.
  Future<bool> claim(String clientSessionId) =>
      _claims.putIfAbsent(clientSessionId, () => _decide(clientSessionId));

  Future<bool> _decide(String clientSessionId) async {
    try {
      // The app starts the reminders on launch (`reminder_triggers.dart`);
      // a document not read yet is an unknown, and an unknown never waits.
      if (ref.read(remindersControllerProvider).status !=
          RemindersStatus.ready) {
        return false;
      }
      final reminders = ref.read(remindersControllerProvider.notifier);
      // The app-level trigger and SR6b's gate count this completion too;
      // the controller counts a session once, whichever call comes first.
      await reminders.recordCompletion(clientSessionId);
      final current = ref.read(remindersControllerProvider);
      if (current.status != RemindersStatus.ready || current.unreadable) {
        return false;
      }
      if (current.reminders.isNotEmpty) return false;
      if (current.document.completedWorkouts != 1) return false;
      state = clientSessionId;
      return true;
    } on Object {
      return false;
    }
  }

  /// The sheet closed.
  void dismiss() => state = null;
}

final nextWorkoutPromptControllerProvider =
    NotifierProvider<NextWorkoutPromptController, String?>(
      NextWorkoutPromptController.new,
    );

/// Opens the sheet once when [NextWorkoutPromptController] granted it to
/// the summary of [clientSessionId]; renders nothing.
class NextWorkoutPrompt extends ConsumerStatefulWidget {
  const NextWorkoutPrompt({required this.clientSessionId, super.key});

  final String clientSessionId;

  @override
  ConsumerState<NextWorkoutPrompt> createState() => _NextWorkoutPromptState();
}

class _NextWorkoutPromptState extends ConsumerState<NextWorkoutPrompt> {
  bool _opened = false;

  @override
  Widget build(BuildContext context) {
    final claimed = ref.watch(nextWorkoutPromptControllerProvider);
    if (claimed == widget.clientSessionId && !_opened) {
      _opened = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        final controller = ref.read(
          nextWorkoutPromptControllerProvider.notifier,
        );
        await showNextWorkoutSheet(context);
        controller.dismiss();
      });
    }
    return const SizedBox.shrink();
  }
}

/// "Set your next workout time" (`p106`): hour, minute and AM/PM wheels
/// (or 24-hour wheels when the phone uses them), 9:00 PM to start with,
/// "Done" and "Don't remind me". RM2 (C34): Done saves a reminder on all
/// seven days on this phone (RFC-0002, SR6), once per time: an existing
/// every-day reminder at that time is switched on instead of copied, and a
/// full list says so. Without notifications it follows the reference
/// (C36): never asked yet, AZM's Reminders page, whose primer explains and
/// asks first (RFC-0002 principle 3); asked and refused, the app's
/// notification settings, where the OS no longer shows a dialog. A dismiss
/// or "Don't remind me" saves nothing.
Future<void> showNextWorkoutSheet(BuildContext context) async {
  final minute = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: context.azmSurfaces.card,
    builder: (context) => const _NextWorkoutSheet(),
  );
  if (minute == null || !context.mounted) return;
  final container = ProviderScope.containerOf(context, listen: false);
  final reminders = container.read(remindersControllerProvider.notifier);
  final l10n = AppL10n.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final router = GoRouter.maybeOf(context);
  final time = MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay(hour: minute ~/ 60, minute: minute % 60),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  try {
    await reminders.start();
    await reminders.save(
      nextWorkoutReminder(
        container.read(remindersControllerProvider).reminders,
        minute,
        newId: reminders.newReminderId,
      ),
    );
  } on ReminderLimitException {
    messenger?.showSnackBar(
      SnackBar(
        key: const Key('next-workout-limit'),
        content: Text(l10n.reminderLimitReached),
      ),
    );
    return;
  } on Object {
    // The device store failed; the Reminders page shows it and retries.
  }
  final permission = container.read(remindersControllerProvider).permission;
  if (permission == ReminderPermission.granted) {
    messenger?.showSnackBar(SnackBar(content: Text(l10n.rp3bNextSaved(time))));
    return;
  }
  if (permission == ReminderPermission.denied) {
    // C36: refused before; the reminder is saved and waits for the switch.
    messenger?.showSnackBar(
      SnackBar(
        key: const Key('next-workout-settings'),
        content: Text(l10n.pf5NextOpenSettings(time)),
      ),
    );
    await reminders.openNotificationSettings();
    return;
  }
  // AZM's own primer: the Reminders page's panel ("Turn on reminders"), as
  // the summary's reminder offer does. The result is confirmed, so leaving
  // drops nothing unsynced.
  await container.read(activeWorkoutControllerProvider.notifier).dismiss();
  router?.go(AzmRoutes.remindersFullPath);
}

/// The every-day reminder the sheet saves at [minute] (RM2, C34): the one
/// already set for every day at that time, switched on, or a new one.
Reminder nextWorkoutReminder(
  List<Reminder> existing,
  int minute, {
  required String Function() newId,
}) {
  for (final reminder in existing) {
    if (reminder.minuteOfDay == minute && reminder.weekdays.length == 7) {
      return reminder.copyWith(enabled: true);
    }
  }
  return Reminder(
    id: newId(),
    minuteOfDay: minute,
    weekdays: const <int>[1, 2, 3, 4, 5, 6, 7],
  );
}

class _NextWorkoutSheet extends StatefulWidget {
  const _NextWorkoutSheet();

  @override
  State<_NextWorkoutSheet> createState() => _NextWorkoutSheetState();
}

class _NextWorkoutSheetState extends State<_NextWorkoutSheet> {
  int _hour = 21;
  int _minute = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    final surfaces = context.azmSurfaces;
    final twentyFour = MediaQuery.alwaysUse24HourFormatOf(context);
    final pm = _hour >= 12;
    final hour12 = _hour % 12 == 0 ? 12 : _hour % 12;
    String two(int value) => value.toString().padLeft(2, '0');
    // p106 XML: 826 px / (476/160) high, seven rows; columns 119/119/139
    // px with 45/89 px gaps. D-060 Q2 scales geometry only below 425 dp.
    // Grow rows/columns for large text instead of clipping the chosen time.
    final textHeight = MediaQuery.textScalerOf(context).scale(18);
    final rowExtent = math.max(
      context.azmDp(826 * 160 / 476 / 7),
      textHeight * 1.4,
    );
    final numberWidth = math.max(context.azmDp(40), textHeight * 1.6);
    final periodWidth = math.max(
      context.azmDp(139 * 160 / 476),
      textHeight * 2,
    );
    // Layout regions from p106's XML on the 1264 × 2736 capture canvas.
    // Reserve the reference title/opt-out slots while allowing 48 dp controls;
    // their extra tap height comes out of the adjoining whitespace. Large
    // translated text can still grow the regions and the outer view scrolls.
    double capture(double pixels) => context.azmDp(pixels * 160 / 476);
    final titleHeight = capture(1365 - 1246);
    final headerHeight = math.max(48.0, titleHeight);
    final headerExtra = headerHeight - titleHeight;
    final confirmHeight = math.max(48.0, capture(2509 - 2350));
    final optOutHeight = math.max(48.0, capture(2657 - 2522));
    final targetExtra =
        (confirmHeight - capture(2509 - 2350)) +
        (optOutHeight - capture(2657 - 2522));
    final safePadding = MediaQuery.paddingOf(context);
    final footerInset = math.max(
      safePadding.bottom,
      capture(2736 - 2657) - targetExtra,
    );
    final footerSides = EdgeInsets.only(
      left: math.max(capture(51), safePadding.left),
      right: math.max(capture(51), safePadding.right),
    );
    // p106: the wheels read left to right as a clock in both directions.
    final wheels = Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          WorkoutWheel(
            key: const Key('next-workout-hour'),
            width: numberWidth,
            visibleItems: 7,
            itemExtent: rowExtent,
            presentation: WorkoutWheelPresentation.clock,
            looping: true,
            values: twentyFour
                ? <int>[for (var h = 0; h < 24; h++) h]
                : <int>[for (var h = 1; h <= 12; h++) h],
            value: twentyFour ? _hour : hour12,
            label: l10n.rp3bNextHour,
            labelOf: (value) => twentyFour ? two(value) : '$value',
            onChanged: (value) => setState(() {
              _hour = twentyFour ? value : (value % 12) + (pm ? 12 : 0);
            }),
          ),
          SizedBox(width: context.azmDp(45 * 160 / 476)),
          WorkoutWheel(
            key: const Key('next-workout-minute'),
            width: numberWidth,
            visibleItems: 7,
            itemExtent: rowExtent,
            presentation: WorkoutWheelPresentation.clock,
            looping: true,
            values: <int>[for (var m = 0; m < 60; m++) m],
            value: _minute,
            label: l10n.rp3bNextMinute,
            labelOf: two,
            onChanged: (value) => setState(() => _minute = value),
          ),
          if (!twentyFour) ...<Widget>[
            SizedBox(width: context.azmDp(89 * 160 / 476)),
            WorkoutWheel(
              key: const Key('next-workout-period'),
              width: periodWidth,
              visibleItems: 7,
              itemExtent: rowExtent,
              presentation: WorkoutWheelPresentation.clock,
              values: const <int>[0, 1],
              value: pm ? 1 : 0,
              label: l10n.rp3bNextPeriod,
              labelOf: (value) => value == 0 ? l10n.rp3bAm : l10n.rp3bPm,
              onChanged: (value) => setState(() {
                _hour = (_hour % 12) + (value == 1 ? 12 : 0);
              }),
            ),
          ],
        ],
      ),
    );
    return SingleChildScrollView(
      key: const Key('next-workout-sheet'),
      padding: EdgeInsets.only(bottom: footerInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(
              math.max(capture(63), safePadding.left),
              math.max(0, capture(1246 - 1183) - headerExtra / 2),
              math.max(capture(51), safePadding.right),
              math.max(0, capture(1428 - 1365) - headerExtra / 2),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: headerHeight),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: ConstrainedBox(
                        key: const Key('next-workout-title-slot'),
                        constraints: BoxConstraints(minHeight: titleHeight),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          heightFactor: 1,
                          child: Text(
                            l10n.rp3bNextTitle,
                            style: theme.textTheme.headlineSmall,
                          ),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('next-workout-info'),
                    tooltip: l10n.rp3bNextNote,
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        content: Text(l10n.rp3bNextNote),
                        actions: <Widget>[
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: Text(
                              MaterialLocalizations.of(context)
                                  .closeButtonLabel,
                            ),
                          ),
                        ],
                      ),
                    ),
                    icon: const Icon(Icons.info_outline),
                  ),
                ],
              ),
            ),
          ),
          wheels,
          SizedBox(height: capture(2317 - 2254)),
          Container(
            key: const Key('next-workout-divider'),
            height: capture(2318 - 2317),
            color: surfaces.divider,
          ),
          SizedBox(height: capture(2350 - 2318)),
          Padding(
            padding: footerSides,
            child: AzmPrimaryButton(
              key: const Key('next-workout-done'),
              minHeight: confirmHeight,
              solid: true,
              label: l10n.rp3bNextDone,
              onPressed: () => Navigator.of(context).pop(_hour * 60 + _minute),
            ),
          ),
          SizedBox(height: capture(2522 - 2509)),
          Center(
            child: TextButton(
              key: const Key('next-workout-no-reminder'),
              style: TextButton.styleFrom(
                foregroundColor: surfaces.mutedText,
                minimumSize: Size(48, optOutHeight),
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                l10n.rp3bNextNoReminder,
                style: theme.textTheme.bodyMedium?.copyWith(
                  decoration: TextDecoration.underline,
                  color: surfaces.mutedText,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
