import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/ui/azm_controls.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../../core/ui/azm_card.dart';
import '../../../core/ui/azm_state_view.dart';
import '../../auth/application/session_controller.dart';
import '../application/first_weekday.dart';
import '../application/reminders_controller.dart';
import '../data/reminder_scheduler.dart';
import '../domain/reminder.dart';
import 'large_text_reminder_picker.dart';
import 'standard_arabic_reminder_picker.dart';

/// The seven ISO weekdays from [first] (PF5, Q12: the user's first day of
/// the week, [userFirstWeekdayProvider], not the locale's).
List<int> weekdaysFrom(int first) => <int>[
  for (var i = 0; i < 7; i++) ((first - 1 + i) % 7) + 1,
];

/// Weekday name for an ISO weekday; 2024-01-01 was a Monday.
String weekdayName(BuildContext context, int isoWeekday, {bool short = false}) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  final date = DateTime(2024, 1, isoWeekday);
  return (short ? DateFormat.E(locale) : DateFormat.EEEE(locale)).format(date);
}

/// PF5 (p123/p124): reminder times follow the language's clock. Arabic
/// reads 24-hour ("21:00"), as the reference's list and dial do; English
/// follows the phone's 12/24-hour setting (12-hour by default).
bool reminderUses24Hour(BuildContext context) =>
    MediaQuery.alwaysUse24HourFormatOf(context) ||
    Localizations.localeOf(context).languageCode == 'ar';

/// A reminder time in the clock [reminderUses24Hour] picks.
String formatReminderMinute(BuildContext context, int minuteOfDay) {
  return MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay(hour: minuteOfDay ~/ 60, minute: minuteOfDay % 60),
    alwaysUse24HourFormat: reminderUses24Hour(context),
  );
}

String _formatMinute(BuildContext context, int minuteOfDay) =>
    formatReminderMinute(context, minuteOfDay);

// Native-control fixtures override this locally; production uses the measured
// adaptive presentation by default. This is not a user or remote feature flag.
final reminderAdaptiveDialEnabledProvider = Provider<bool>((ref) => true);
const reminderLargeTextScaleBoundary = 1.6;

// B66: the pinned Material portrait period column is 52dp with no public
// size slot. Fit only overflowing EN12 labels through its public text-style
// slot; keep the glyph size, font, weight and live scaler. The 50dp target
// leaves 1dp per side. English AM/PM each have two tracking advances.
TextStyle? _reminderPeriodStyle(BuildContext context) {
  final base =
      TimePickerTheme.of(context).dayPeriodTextStyle ??
      Theme.of(context).textTheme.titleMedium!;
  final labels = MaterialLocalizations.of(context);
  // Match Material's existing period-label cap for measurement only. The
  // MediaQuery and TextScaler passed to the dialog are never changed.
  final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 2);
  TextStyle fit(Set<WidgetState> states) {
    final style = WidgetStateProperty.resolveAs<TextStyle>(base, states);
    var width = 0.0;
    for (final label in [
      labels.anteMeridiemAbbreviation,
      labels.postMeridiemAbbreviation,
    ]) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout();
      if (painter.width > width) width = painter.width;
      painter.dispose();
    }
    if (width <= 52) return style;
    return style.copyWith(
      letterSpacing: (style.letterSpacing ?? 0) - (width - 50) / 2,
      // B66 R1: the 36dp input segment clips PM with inherited 1.35 leading.
      // Measured 1.28 keeps full-size ink inside the original rounded shape;
      // normal text and numeric-field styles remain unchanged.
      height: 1.28,
    );
  }

  if (identical(fit(<WidgetState>{}), base)) return null;
  return WidgetStateTextStyle.resolveWith(fit);
}

// B67's reviewed model covers normal100% portrait layouts from360dp. Other
// scales/layouts retain their existing Material control; B65 still starts160%.
// This is an eligibility check, not a replacement/clamp for the live TextScaler.
bool _standardArabicPickerSupported(BuildContext context) {
  final m = MediaQuery.of(context), s = m.textScaler;
  bool unchanged(double size) => (s.scale(size) - size).abs() < .001;
  return Localizations.localeOf(context).languageCode == 'ar' &&
      m.orientation == Orientation.portrait &&
      m.size.width - m.viewPadding.horizontal >= 360 &&
      m.size.height - m.viewPadding.vertical - m.viewInsets.vertical >= 564 &&
      unchanged(17) &&
      unchanged(44) &&
      unchanged(56);
}

/// The reminder clock: measured standard-AR24, B65 large24h, or Material.
Future<int?> pickReminderMinute(BuildContext context, int minuteOfDay) async {
  final twentyFour = reminderUses24Hour(context);
  // Preserve Material below the measured collision guard and for 12h clocks.
  // Public Material APIs do not expose its private ring geometry; the large24h
  // fallback owns its dialog and preserves actual system text enlargement.
  if (twentyFour &&
      MediaQuery.textScalerOf(context).scale(17) >=
          17 * reminderLargeTextScaleBoundary &&
      ProviderScope.containerOf(
        context,
        listen: false,
      ).read(reminderAdaptiveDialEnabledProvider)) {
    final value = await showLargeTextReminderPicker(
      context,
      TimeOfDay(hour: minuteOfDay ~/ 60, minute: minuteOfDay % 60),
    );
    return value == null ? null : value.hour * 60 + value.minute;
  }
  if (_standardArabicPickerSupported(context) &&
      ProviderScope.containerOf(
        context,
        listen: false,
      ).read(reminderAdaptiveDialEnabledProvider)) {
    final value = await showStandardArabicReminderPicker(
      context,
      TimeOfDay(hour: minuteOfDay ~/ 60, minute: minuteOfDay % 60),
    );
    return value == null ? null : value.hour * 60 + value.minute;
  }
  final picked = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: minuteOfDay ~/ 60, minute: minuteOfDay % 60),
    builder: (context, child) {
      var theme = TimePickerTheme.of(context);
      if (Theme.of(context).brightness == Brightness.light) {
        // B64: accepted picker-local neutral light face; dark stays inherited.
        theme = theme.copyWith(dialBackgroundColor: const Color(0xFFEEEEEE));
      }
      if (!twentyFour && Localizations.localeOf(context).languageCode == 'en') {
        final style = _reminderPeriodStyle(context);
        if (style != null) theme = theme.copyWith(dayPeriodTextStyle: style);
      }
      return MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(alwaysUse24HourFormat: twentyFour),
        child: TimePickerTheme(data: theme, child: child!),
      );
    },
  );
  return picked == null ? null : picked.hour * 60 + picked.minute;
}

String _weekdaySummary(BuildContext context, int first, Reminder reminder) {
  final l10n = AppL10n.of(context);
  if (reminder.weekdays.length == 7) return l10n.reminderEveryDay;
  return weekdaysFrom(first)
      .where(reminder.weekdays.contains)
      .map((day) => weekdayName(context, day, short: true))
      .join(l10n.reminderListSeparator);
}

void _goReminders(BuildContext context, [String? child]) {
  GoRouter.of(context).go(
    child == null
        ? AzmRoutes.remindersFullPath
        : '${AzmRoutes.remindersFullPath}/$child',
  );
}

/// SET-04 (`18:179`) as a list (RFC-0002 §8, reference F24): every saved
/// reminder with its time, weekdays, switch, delete action and next
/// occurrence. States: loading, store error, empty, denied/revoked
/// (STATE-04 panel), scheduler failure, success.
class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  /// RP5b (p122): the primer opens by itself once per visit while the OS
  /// has never been asked; "Maybe later" leaves the list as it is.
  bool _primerShown = false;

  @override
  void initState() {
    super.initState();
    unawaited(ref.read(remindersControllerProvider.notifier).start());
  }

  RemindersController get _controller =>
      ref.read(remindersControllerProvider.notifier);

  void _add(RemindersState state) {
    if (state.permission == ReminderPermission.notDetermined) {
      unawaited(_openPrimer(addAfterGrant: true));
    } else {
      _goReminders(context, AzmRoutes.reminderEditPath);
    }
  }

  /// Shows [ReminderPrimerSheet]. A grant from the list's "+" goes on to
  /// the editor; a grant from the automatic primer stays on the list.
  Future<void> _openPrimer({required bool addAfterGrant}) async {
    _primerShown = true;
    final granted = await showReminderPrimerSheet(context);
    if (!mounted || granted != true) return;
    if (addAfterGrant ||
        ref.read(remindersControllerProvider).reminders.isEmpty) {
      _goReminders(context, AzmRoutes.reminderEditPath);
    }
  }

  void _maybeShowPrimer(RemindersState state) {
    if (_primerShown ||
        state.status != RemindersStatus.ready ||
        state.permission != ReminderPermission.notDetermined) {
      return;
    }
    _primerShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Not over the editor or the primer page, which sit on top of the
      // list in the router's stack.
      if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
      unawaited(_openPrimer(addAfterGrant: false));
    });
  }

  Future<void> _delete(String id) async {
    try {
      await _controller.delete(id);
    } on Object {
      if (!mounted) return;
      _showSaveError();
    }
  }

  Future<void> _toggle(String id, bool enabled) async {
    try {
      await _controller.setEnabled(id, enabled);
    } on ReminderLimitException catch (error) {
      if (!mounted) return;
      final day = error.weekday;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            day == null
                ? AppL10n.of(context).reminderLimitReached
                : AppL10n.of(context)
                      .reminderEditorDayFull(weekdayName(context, day)),
          ),
        ),
      );
    } on Object {
      if (!mounted) return;
      _showSaveError();
    }
  }

  /// PF5 (p124): the time on a card opens the dial straight away; the new
  /// time is saved on the same reminder, its days and switch kept.
  Future<void> _changeTime(Reminder reminder) async {
    final minute = await pickReminderMinute(context, reminder.minuteOfDay);
    if (minute == null || minute == reminder.minuteOfDay || !mounted) return;
    try {
      await _controller.save(reminder.copyWith(minuteOfDay: minute));
    } on ReminderLimitException catch (error) {
      if (!mounted) return;
      final day = error.weekday;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            day == null
                ? AppL10n.of(context).reminderLimitReached
                : AppL10n.of(context)
                      .reminderEditorDayFull(weekdayName(context, day)),
          ),
        ),
      );
    } on Object {
      if (!mounted) return;
      _showSaveError();
    }
  }

  void _showSaveError() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppL10n.of(context).reminderSaveError)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final state = ref.watch(remindersControllerProvider);
    _maybeShowPrimer(state);
    final ready = state.status == RemindersStatus.ready;
    final atLimit = state.reminders.length >= maxReminders;
    final surfaces = context.azmSurfaces;
    return Scaffold(
      backgroundColor: surfaces.card,
      appBar: AppBar(
        // PF5 (p123): «ضبط التذكير».
        title: Text(l10n.pf5ReminderListTitle),
        backgroundColor: surfaces.card,
        shape: Border(bottom: BorderSide(color: surfaces.divider)),
        leading: BackButton(
          onPressed: () => GoRouter.of(context).go(AzmRoutes.profilePath),
        ),
      ),
      body: SafeArea(child: _body(context, state)),
      // p123: the 62 dp blue "+" 16 dp above the bottom, centred. At the
      // RFC-0002 limit it turns grey and the list says why.
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: ready
          ? SizedBox.square(
              dimension: 62,
              child: FloatingActionButton(
                key: const Key('reminders-add'),
                tooltip: l10n.reminderAddAction,
                shape: const CircleBorder(),
                elevation: atLimit ? 0 : 4,
                backgroundColor: atLimit
                    ? AzmTokens.disabled
                    : AzmTokens.action,
                foregroundColor: AzmTokens.surface,
                onPressed: atLimit ? null : () => _add(state),
                child: const Icon(Icons.add, size: 30),
              ),
            )
          : null,
    );
  }

  Widget _body(BuildContext context, RemindersState state) {
    final l10n = AppL10n.of(context);
    switch (state.status) {
      case RemindersStatus.loading:
        return Semantics(
          key: const Key('reminders-loading'),
          label: l10n.stateLoading,
          child: const _ReminderSkeleton(),
        );
      case RemindersStatus.failed:
        return Center(
          child: SingleChildScrollView(
            child: AzmStateView(
              key: const Key('reminders-error'),
              icon: Icons.error_outline,
              tone: AzmStateTone.danger,
              title: l10n.reminderLoadErrorTitle,
              message: l10n.reminderLoadErrorBody,
              primaryActionLabel: l10n.actionRetry,
              onPrimaryAction: () => unawaited(_controller.load()),
            ),
          ),
        );
      case RemindersStatus.ready:
        break;
    }

    final muted = TextStyle(color: context.azmSurfaces.mutedText);
    final atLimit = state.reminders.length >= maxReminders;
    final showPanel =
        state.permission == ReminderPermission.denied || state.silenced;
    return ListView(
      // p123: the cards sit 5 dp from the edges and under the bar.
      padding: const EdgeInsets.fromLTRB(5, 5, 5, 0),
      children: <Widget>[
        if (showPanel) ...<Widget>[
          ReminderDeniedPanel(
            onAction: state.permission == ReminderPermission.notDetermined
                ? () => unawaited(_openPrimer(addAfterGrant: false))
                : () => unawaited(_controller.openNotificationSettings()),
            actionLabel: state.permission == ReminderPermission.notDetermined
                ? l10n.reminderExplainEnable
                : l10n.reminderOpenSettingsAction,
          ),
          const SizedBox(height: AzmTokens.spaceMd),
        ],
        if (state.unreadable) ...<Widget>[
          _Note(
            Text(
              l10n.reminderUnreadableNotice,
              key: const Key('reminders-unreadable'),
              style: muted,
            ),
          ),
          const SizedBox(height: AzmTokens.spaceMd),
        ],
        if (state.reminders.isEmpty)
          AzmCard(
            key: const Key('reminders-empty'),
            padding: const EdgeInsets.all(AzmTokens.spaceLg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  Icons.notifications_none_outlined,
                  color: context.azmSurfaces.accent,
                ),
                const SizedBox(height: AzmTokens.spaceSm),
                Text(
                  l10n.reminderEmptyTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AzmTokens.spaceXs),
                Text(l10n.reminderEmptyBody, style: muted),
              ],
            ),
          )
        else
          for (final reminder in state.reminders)
            _ReminderRow(
              reminder: reminder,
              next: state.nextByReminder[reminder.id],
              notScheduled: state.scheduleFailed && reminder.enabled,
              onTap: () => GoRouter.of(context).go(
                Uri(
                  path:
                      '${AzmRoutes.remindersFullPath}/${AzmRoutes.reminderEditPath}',
                  queryParameters: <String, String>{
                    AzmRoutes.reminderIdParameter: reminder.id,
                  },
                ).toString(),
              ),
              onTime: () => unawaited(_changeTime(reminder)),
              onToggle: (value) => unawaited(_toggle(reminder.id, value)),
              onDelete: () => unawaited(_delete(reminder.id)),
              onRetry: () => unawaited(_controller.reconcile()),
            ),
        if (atLimit) ...<Widget>[
          const SizedBox(height: AzmTokens.spaceSm),
          _Note(
            Text(
              l10n.reminderLimitReached,
              key: const Key('reminders-limit'),
              style: muted,
            ),
          ),
        ],
        const SizedBox(height: AzmTokens.spaceLg),
        _Note(Text(l10n.reminderAroundNote, style: muted)),
        const SizedBox(height: AzmTokens.spaceSm),
        _Note(Text(l10n.reminderOemHelp, style: muted)),
        // Room for the floating "+" so it never covers the last line.
        const SizedBox(height: 62 + AzmTokens.spaceLg),
      ],
    );
  }
}

/// A line of text under the cards, at the cards' content inset (19 dp).
class _Note extends StatelessWidget {
  const _Note(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    child: child,
  );
}

class _ReminderSkeleton extends StatelessWidget {
  const _ReminderSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(AzmTokens.spaceLg),
      child: Column(
        children: <Widget>[
          AzmSkeletonBox(height: 88, radius: AzmTokens.radiusCard),
          SizedBox(height: AzmTokens.spaceSmMd),
          AzmSkeletonBox(height: 88, radius: AzmTokens.radiusCard),
          SizedBox(height: AzmTokens.spaceLg),
          AzmSkeletonBox(height: 48),
        ],
      ),
    );
  }
}

class _ReminderRow extends ConsumerWidget {
  const _ReminderRow({
    required this.reminder,
    required this.next,
    required this.notScheduled,
    required this.onTap,
    required this.onTime,
    required this.onToggle,
    required this.onDelete,
    required this.onRetry,
  });

  final Reminder reminder;
  final DateTime? next;
  final bool notScheduled;
  final VoidCallback onTap;

  /// The time itself: the dial (PF5, p124). The rest of the card opens the
  /// editor for the days.
  final VoidCallback onTime;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final time = _formatMinute(context, reminder.minuteOfDay);
    final days = _weekdaySummary(
      context,
      ref.watch(userFirstWeekdayProvider),
      reminder,
    );
    final at = next;
    String? nextLine;
    if (at != null && reminder.enabled && !notScheduled) {
      final wall = ref.read(reminderWallClockProvider).wallClockOf(at);
      final date = DateTime(wall.date.year, wall.date.month, wall.date.day);
      nextLine = l10n.reminderNextLabel(
        l10n.ux2ReminderNextWhen(
          MaterialLocalizations.of(context).formatMediumDate(date),
          _formatMinute(context, wall.minuteOfDay),
        ),
      );
    }
    final theme = Theme.of(context);
    final muted = surfaces.mutedText;
    // p123: a raised white card 5 dp from the edges; the time (24, regular)
    // with its switch on the first line, 36 dp lower "Repeat" over the
    // weekdays with the delete glyph at the end. AZM adds the next
    // occurrence and the scheduler-failure line under the weekdays.
    return Padding(
      key: Key('reminder-row-${reminder.id}'),
      padding: const EdgeInsets.only(bottom: AzmTokens.spaceSm),
      child: Card(
        margin: EdgeInsets.zero,
        color: surfaces.card,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AzmTokens.radiusControl / 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 18, 2, 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Semantics(
                          button: true,
                          label: l10n.reminderEditorChangeTime(time),
                          excludeSemantics: true,
                          onTap: onTime,
                          child: InkWell(
                            key: Key('reminder-time-${reminder.id}'),
                            onTap: onTime,
                            borderRadius: BorderRadius.circular(
                              AzmTokens.radiusControl / 2,
                            ),
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minHeight: AzmTokens.minTapTarget,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  widthFactor: 1,
                                  child: Text(
                                    time,
                                    style: theme.textTheme.headlineSmall
                                        ?.copyWith(fontWeight: FontWeight.w400),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // QA2-F18: time and days tell two rows apart.
                    Semantics(
                      label: l10n.ux2ReminderSwitchFor(time, days),
                      // DR4 (DR10b-F01): the reference's compact switch.
                      child: AzmSwitch(
                        switchKey: Key('reminder-switch-${reminder.id}'),
                        value: reminder.enabled,
                        onChanged: onToggle,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AzmTokens.spaceLg),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            l10n.rp5bReminderRepeat,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontSize: AzmTokens.textSizeCardTitle,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            days,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: muted,
                            ),
                          ),
                          if (nextLine != null)
                            Text(
                              nextLine,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: muted,
                              ),
                            ),
                          if (notScheduled)
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: <Widget>[
                                Icon(
                                  Icons.warning_amber_outlined,
                                  size: 18,
                                  color: theme.colorScheme.error,
                                ),
                                const SizedBox(width: AzmTokens.spaceXs),
                                Text(
                                  l10n.reminderNotScheduled,
                                  key: Key(
                                    'reminder-not-scheduled-${reminder.id}',
                                  ),
                                ),
                                TextButton(
                                  onPressed: onRetry,
                                  child: Text(l10n.actionRetry),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: Key('reminder-delete-${reminder.id}'),
                      tooltip: l10n.ux2ReminderDeleteFor(time, days),
                      icon: Icon(Icons.delete, color: muted),
                      onPressed: onDelete,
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

/// STATE-04 (`20:38`) as an inline panel: reminders are saved but silent.
/// Text and an icon, never colour alone. On return from system settings the
/// app's resume re-reads the OS state and reconciles.
class ReminderDeniedPanel extends StatelessWidget {
  const ReminderDeniedPanel({
    required this.onAction,
    required this.actionLabel,
    super.key,
  });

  final VoidCallback onAction;
  final String actionLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);
    return AzmCard(
      key: const Key('reminders-denied'),
      padding: const EdgeInsets.all(AzmTokens.spaceLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Icon(
            Icons.notifications_off_outlined,
            size: 40,
            color: theme.colorScheme.error,
          ),
          const SizedBox(height: AzmTokens.spaceSm),
          Text(
            l10n.reminderDeniedTitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: AzmTokens.spaceXs),
          Text(
            l10n.reminderDeniedBody,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.azmSurfaces.mutedText),
          ),
          const SizedBox(height: AzmTokens.spaceMd),
          AzmPrimaryButton(
            key: const Key('reminders-denied-action'),
            label: actionLabel,
            onPressed: onAction,
          ),
        ],
      ),
    );
  }
}

/// RP5b (p122): opens the notification primer as a sheet over the list.
/// Resolves to true when the OS (or an earlier grant) allows notifications,
/// false or null otherwise. The OS dialog only appears after "Allow"
/// (RFC-0002 principle 3).
Future<bool?> showReminderPrimerSheet(BuildContext context) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: context.azmSurfaces.card,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(AzmTokens.radiusCardLarge),
      ),
    ),
    builder: (sheetContext) => ReminderPrimer(
      onGranted: () => Navigator.of(sheetContext).pop(true),
      onLater: () => Navigator.of(sheetContext).pop(false),
    ),
  );
}

/// ONB-13 (`80:162`) as a page: the explanation that comes **before** the OS
/// prompt (RFC-0002 principle 3, reference F4), laid out as the 1.8.0
/// primer (p122) at the foot of a white page. Reached from the reminder
/// offer (SR6b); the list opens the same primer as a sheet. Not placed in
/// onboarding (D-032).
class ReminderExplainScreen extends StatelessWidget {
  const ReminderExplainScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.azmSurfaces.card,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  ReminderPrimer(
                    onGranted: () =>
                        _goReminders(context, AzmRoutes.reminderEditPath),
                    onLater: () => _goReminders(context),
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

/// The p122 primer: a 209 dp illustration of the app's notification switch
/// (drawn by AZM, `#F5F5FD` behind it, a close glyph 17 dp in), 30 dp lower
/// the centred `headlineMedium` title, the 17 sp body, the 60 dp gradient
/// "Allow" pill 27 dp from the edges and the grey "Maybe later" link.
///
/// "Allow" asks the OS only when it has not been asked; a refusal shows the
/// STATE-04 panel in place, an OS failure the error with a retry. RM2
/// (C36): once the OS has answered no, Android shows no second dialog, so
/// the panel's action opens the app's notification settings; when the app
/// resumes with notifications on, the primer counts it as a grant.
class ReminderPrimer extends ConsumerStatefulWidget {
  const ReminderPrimer({
    required this.onGranted,
    required this.onLater,
    super.key,
  });

  final VoidCallback onGranted;
  final VoidCallback onLater;

  @override
  ConsumerState<ReminderPrimer> createState() => _ReminderPrimerState();
}

class _ReminderPrimerState extends ConsumerState<ReminderPrimer> {
  bool _busy = false;
  bool _finished = false;
  bool _failed = false;
  bool _denied = false;

  /// "Allow" opened the system settings; a grant on resume closes it.
  bool _awaitingSettings = false;

  RemindersController get _controller =>
      ref.read(remindersControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    unawaited(_controller.start());
  }

  // A popped route can remain mounted during its exit animation. A covered
  // primer must also never use its callback to close the current destination.
  bool get _ownsRoute =>
      mounted && !_finished && (ModalRoute.of(context)?.isCurrent ?? false);

  void _finish(VoidCallback action) {
    if (!_ownsRoute) return;
    _finished = true;
    _awaitingSettings = false;
    action();
  }

  void _later() {
    if (_busy) return;
    _finish(widget.onLater);
  }

  Future<void> _enable() async {
    // Guard the still-painted Allow and Retry callbacks before any await.
    if (_busy || !_ownsRoute) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final permission = ref.read(remindersControllerProvider).permission;
    if (permission == ReminderPermission.granted) {
      _finish(widget.onGranted);
      return;
    }

    try {
      final result = await _controller.requestPermission();
      if (!mounted) return;
      _busy = false;
      if (result == ReminderPermission.granted) {
        _finish(widget.onGranted);
        return;
      }
      setState(() => _denied = true);
    } on Object {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final state = ref.watch(remindersControllerProvider);
    final theme = Theme.of(context);
    final muted = context.azmSurfaces.mutedText;
    final reading = state.status == RemindersStatus.loading;
    final denied = _denied || state.permission == ReminderPermission.denied;
    if (_awaitingSettings && state.permission == ReminderPermission.granted) {
      _awaitingSettings = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _finish(widget.onGranted);
      });
    }

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Stack(
            children: <Widget>[
              const _PrimerIllustration(),
              PositionedDirectional(
                top: 4,
                end: 4,
                child: IconButton(
                  key: const Key('reminder-explain-close'),
                  tooltip: l10n.rp5bPrimerClose,
                  onPressed: _busy || _finished ? null : _later,
                  icon: const Icon(Icons.cancel, color: Color(0xFFC4C6CC)),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(27, 30, 27, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // QA2-F21: the primer's title is a heading.
                Semantics(
                  header: true,
                  child: Text(
                    l10n.rp5bPrimerTitle,
                    key: const Key('reminder-explain-title'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                const SizedBox(height: AzmTokens.spaceSmMd),
                Text(
                  l10n.rp5bPrimerBody,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: AzmTokens.spaceSm),
                Text(
                  l10n.reminderExplainBody,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                ),
                const SizedBox(height: AzmTokens.spaceLg),
                if (_failed)
                  AzmStateView(
                    key: const Key('reminder-explain-error'),
                    icon: Icons.error_outline,
                    tone: AzmStateTone.danger,
                    title: l10n.reminderPermissionErrorTitle,
                    message: l10n.reminderPermissionErrorBody,
                    primaryActionLabel: l10n.actionRetry,
                    onPrimaryAction: _busy || _finished
                        ? null
                        : () => unawaited(_enable()),
                  )
                else if (denied)
                  ReminderDeniedPanel(
                    actionLabel: l10n.reminderOpenSettingsAction,
                    onAction: () {
                      setState(() => _awaitingSettings = true);
                      unawaited(_controller.openNotificationSettings());
                    },
                  )
                else
                  AzmPrimaryButton(
                    key: const Key('reminder-explain-enable'),
                    label: l10n.rp5bPrimerAllow,
                    minHeight: azmProminentButtonHeight,
                    onPressed: reading || _busy || _finished
                        ? null
                        : () => unawaited(_enable()),
                  ),
                const SizedBox(height: AzmTokens.spaceXs),
                Center(
                  child: AzmTextAction(
                    key: const Key('reminder-explain-not-now'),
                    label: l10n.rp5bPrimerLater,
                    onPressed: _busy || _finished ? null : _later,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// AZM's own drawing of p122's picture: the top of a phone on `#F5F5FD`
/// with "‹ App notifications" and the app's row, and a white card that
/// floats over its edge with "Show notifications" and a switch turned on.
/// One semantics label; nothing in it is interactive.
class _PrimerIllustration extends StatelessWidget {
  const _PrimerIllustration();

  static const Color _backdrop = Color(0xFFF5F5FD);
  static const Color _frame = Color(0xFFCACBCD);

  /// The drawing is always light, as in the reference, in both themes.
  static const Color _ink = AzmTokens.textPrimary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final text = Theme.of(context).textTheme;
    return Semantics(
      key: const Key('reminder-explain-preview'),
      image: true,
      label: l10n.rp5bPrimerIllustrationLabel,
      // A picture: its text keeps its drawn size at any text scale; the
      // label above is what a reader gets.
      child: ExcludeSemantics(
        child: MediaQuery.withNoTextScaling(
          child: _illustration(context, l10n, text),
        ),
      ),
    );
  }

  Widget _illustration(BuildContext context, AppL10n l10n, TextTheme text) {
    return Container(
      height: 209,
      color: _backdrop,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: <Widget>[
          PositionedDirectional(
            top: 24,
            start: 56,
            end: 56,
            bottom: -24,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFF1F2F4),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: _frame, width: 6),
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(18, 26, 18, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        const Icon(Icons.chevron_left, size: 16, color: _ink),
                        Flexible(
                          child: Text(
                            l10n.rp5bPrimerAppNotifications,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodySmall?.copyWith(color: _ink),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AzmTokens.spaceMd),
                    Row(
                      children: <Widget>[
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: AzmTokens.action,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Icon(
                            Icons.fitness_center,
                            size: 15,
                            color: AzmTokens.surface,
                          ),
                        ),
                        const SizedBox(width: AzmTokens.spaceSmMd),
                        Flexible(
                          child: Text(
                            l10n.appTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodySmall?.copyWith(color: _ink),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          PositionedDirectional(
            top: 120,
            start: 16,
            end: 16,
            child: Container(
              height: 54,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(
                color: AzmTokens.surface,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const <BoxShadow>[
                  BoxShadow(color: Color(0x14000000), blurRadius: 12),
                ],
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      l10n.rp5bPrimerShowNotifications,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodyLarge?.copyWith(color: _ink),
                    ),
                  ),
                  const _DrawnSwitch(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A switch drawn in its "on" state (the illustration is not a control).
class _DrawnSwitch extends StatelessWidget {
  const _DrawnSwitch();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 46,
      height: 27,
      child: Stack(
        alignment: AlignmentDirectional.centerEnd,
        children: <Widget>[
          Container(
            height: 16,
            decoration: BoxDecoration(
              color: AzmTokens.action.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          Container(
            width: 24,
            height: 24,
            decoration: const BoxDecoration(
              color: AzmTokens.action,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }
}

/// SET-04 (`18:179`) editor: weekdays and a time. Quiet hours and the
/// "after a break" reminder on the frame are not built (RFC-0002 §7,
/// non-goals); the enable switch lives on the list row.
class ReminderEditorScreen extends ConsumerStatefulWidget {
  const ReminderEditorScreen({this.reminderId, super.key});

  /// Null adds a reminder.
  final String? reminderId;

  @override
  ConsumerState<ReminderEditorScreen> createState() =>
      _ReminderEditorScreenState();
}

class _ReminderEditorScreenState extends ConsumerState<ReminderEditorScreen> {
  /// Null until the controller is ready and the defaults are applied.
  int? _minuteOfDay;
  Set<int> _weekdays = <int>{};
  Reminder? _existing;
  String? _error;
  bool _saving = false;

  RemindersController get _controller =>
      ref.read(remindersControllerProvider.notifier);

  @override
  void initState() {
    super.initState();
    unawaited(_controller.start());
  }

  /// RFC-0002 §8 defaults: 18:00 on `training_days_per_week` days spread
  /// from the locale's first day (3 when unknown).
  void _initialize(BuildContext context, RemindersState state) {
    final id = widget.reminderId;
    final existing = id == null
        ? null
        : state.reminders.where((r) => r.id == id).firstOrNull;
    _existing = existing;
    if (existing != null) {
      _minuteOfDay = existing.minuteOfDay;
      _weekdays = existing.weekdays.toSet();
      return;
    }
    _minuteOfDay = 18 * 60;
    _weekdays = defaultWeekdays(
      ref.read(sessionControllerProvider).profile?.trainingDaysPerWeek,
      ref.read(userFirstWeekdayProvider),
    ).toSet();
  }

  Future<void> _pickTime() async {
    final picked = await pickReminderMinute(context, _minuteOfDay ?? 18 * 60);
    if (picked == null || !mounted) return;
    setState(() => _minuteOfDay = picked);
  }

  Future<void> _save() async {
    final l10n = AppL10n.of(context);
    if (_weekdays.isEmpty) {
      setState(() => _error = l10n.reminderEditorNoDays);
      return;
    }
    final reminder = Reminder(
      id: _existing?.id ?? _controller.newReminderId(),
      minuteOfDay: _minuteOfDay!,
      weekdays: _weekdays,
      // RV1-F05: an edit keeps the switch as the user left it.
      enabled: _existing?.enabled ?? true,
    );
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _controller.save(reminder);
      if (!mounted) return;
      _goReminders(context);
    } on ReminderLimitException catch (error) {
      if (!mounted) return;
      final day = error.weekday;
      setState(() {
        _saving = false;
        _error = day == null
            ? l10n.reminderLimitReached
            : l10n.reminderEditorDayFull(weekdayName(context, day));
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = l10n.reminderSaveError;
      });
    }
  }

  Future<void> _delete() async {
    final existing = _existing;
    if (existing == null) return;
    setState(() => _saving = true);
    try {
      await _controller.delete(existing.id);
      if (!mounted) return;
      _goReminders(context);
    } on Object {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = AppL10n.of(context).reminderSaveError;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final state = ref.watch(remindersControllerProvider);
    final theme = Theme.of(context);
    final ready = state.status == RemindersStatus.ready;
    if (ready && _minuteOfDay == null) _initialize(context, state);
    final minute = _minuteOfDay;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _existing == null
              ? l10n.reminderEditorNewTitle
              : l10n.reminderEditorEditTitle,
        ),
        leading: BackButton(onPressed: () => _goReminders(context)),
      ),
      body: SafeArea(
        child: state.status == RemindersStatus.failed && minute == null
            // QA2-F05: a device store that fails before the editor is
            // initialised would otherwise leave the skeleton up for good.
            ? Center(
                child: SingleChildScrollView(
                  child: AzmStateView(
                    key: const Key('reminder-editor-error'),
                    icon: Icons.error_outline,
                    tone: AzmStateTone.danger,
                    title: l10n.reminderLoadErrorTitle,
                    message: l10n.reminderLoadErrorBody,
                    primaryActionLabel: l10n.actionRetry,
                    onPrimaryAction: () => unawaited(_controller.load()),
                  ),
                ),
              )
            : minute == null
            ? Semantics(
                key: const Key('reminder-editor-loading'),
                label: l10n.stateLoading,
                child: const _ReminderSkeleton(),
              )
            : ListView(
                padding: const EdgeInsets.all(AzmTokens.spaceLg),
                children: <Widget>[
                  Text(
                    l10n.reminderEditorDays,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: AzmTokens.spaceSm),
                  Wrap(
                    spacing: AzmTokens.spaceSm,
                    runSpacing: AzmTokens.spaceSm,
                    children: <Widget>[
                      for (final day in weekdaysFrom(
                        ref.watch(userFirstWeekdayProvider),
                      ))
                        _WeekdayToggle(
                          day: day,
                          selected: _weekdays.contains(day),
                          onChanged: (selected) => setState(() {
                            _error = null;
                            selected
                                ? _weekdays.add(day)
                                : _weekdays.remove(day);
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: AzmTokens.spaceLg),
                  Text(
                    l10n.reminderEditorTime,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: AzmTokens.spaceSm),
                  Semantics(
                    button: true,
                    enabled: !_saving,
                    label: l10n.reminderEditorChangeTime(
                      _formatMinute(context, minute),
                    ),
                    // QA2-F01: excludeSemantics drops the InkWell's own tap
                    // action, so the node has to carry it.
                    onTap: _saving ? null : () => unawaited(_pickTime()),
                    excludeSemantics: true,
                    child: Material(
                      color: context.azmSurfaces.card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AzmTokens.radiusCard,
                        ),
                        side: BorderSide(color: context.azmSurfaces.cardBorder),
                      ),
                      child: InkWell(
                        key: const Key('reminder-editor-time'),
                        borderRadius: BorderRadius.circular(
                          AzmTokens.radiusCard,
                        ),
                        onTap: _saving ? null : () => unawaited(_pickTime()),
                        child: Padding(
                          padding: const EdgeInsets.all(AzmTokens.spaceLg),
                          child: Text(
                            _formatMinute(context, minute),
                            textAlign: TextAlign.center,
                            // The body family, not the timer digits' Inter,
                            // so the Arabic day-period marker renders.
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontSize: AzmTokens.textSizeH1 + 8,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AzmTokens.spaceSm),
                  Text(
                    l10n.reminderEditorTimeHint,
                    style: TextStyle(color: context.azmSurfaces.mutedText),
                  ),
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: AzmTokens.spaceMd),
                    Row(
                      children: <Widget>[
                        Icon(
                          Icons.error_outline,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(width: AzmTokens.spaceSm),
                        Expanded(
                          // QA2-F20: announced when it appears.
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _error!,
                              key: const Key('reminder-editor-error'),
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: AzmTokens.spaceLg),
                  AzmPrimaryButton(
                    key: const Key('reminder-editor-save'),
                    label: l10n.reminderEditorSave,
                    minHeight: azmProminentButtonHeight,
                    onPressed: _saving ? null : () => unawaited(_save()),
                  ),
                  if (_existing != null) ...<Widget>[
                    const SizedBox(height: AzmTokens.spaceSmMd),
                    AzmSecondaryButton(
                      key: const Key('reminder-editor-delete'),
                      label: l10n.reminderDeleteAction,
                      icon: Icons.delete_outline,
                      onPressed: _saving ? null : () => unawaited(_delete()),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

/// One weekday toggle: a 48 dp circle labelled "Saturday, selected".
class _WeekdayToggle extends StatelessWidget {
  const _WeekdayToggle({
    required this.day,
    required this.selected,
    required this.onChanged,
  });

  final int day;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final name = weekdayName(context, day);
    return Semantics(
      key: Key('reminder-weekday-$day'),
      button: true,
      selected: selected,
      // QA2-F19: `selected` already makes the reader say "selected"; the
      // label only adds "not selected", which no flag announces.
      label: selected ? name : l10n.reminderWeekdayNotSelected(name),
      // QA2-F01: excludeSemantics drops the InkWell's own tap action.
      onTap: () => onChanged(!selected),
      excludeSemantics: true,
      child: Material(
        color: selected ? AzmTokens.action : surfaces.card,
        shape: CircleBorder(
          side: BorderSide(
            color: selected ? AzmTokens.action : surfaces.cardBorder,
          ),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => onChanged(!selected),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: AzmTokens.minTapTarget,
              minHeight: AzmTokens.minTapTarget,
            ),
            child: Padding(
              padding: const EdgeInsets.all(AzmTokens.spaceSm),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  // The frame's single-letter labels; the full name is the
                  // semantics label above.
                  MaterialLocalizations.of(context).narrowWeekdays[day % 7],
                  style: TextStyle(
                    color: selected ? AzmTokens.surface : null,
                    fontWeight: selected ? FontWeight.w700 : null,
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
