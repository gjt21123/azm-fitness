import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/state/app_providers.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/models/profile.dart';
import '../../../core/ui/azm_controls.dart';
import '../../../core/ui/azm_list_row.dart';
import '../../../core/ui/azm_text.dart';
import '../../auth/application/session_controller.dart';
import '../../health_connect/application/health_connect_controller.dart';
import '../../health_connect/presentation/health_connect_widgets.dart';
import '../../home/presentation/weekly_goal_editor.dart'
    show weeklyGoalDefaultDays;
import '../../paywall/application/premium_providers.dart';
import '../../paywall/presentation/founders_card.dart';
import '../../reminders/application/reminders_controller.dart';
import '../../review/application/review_prompt_controller.dart';
import '../../workout/presentation/workout_settings_screen.dart';
import '../../workout/application/workout_preferences.dart';
import '../application/device_profile.dart';
import '../data/device_settings.dart';
import 'profile_dialogs.dart';
import 'settings_screens.dart' show azmSupportEmail, showLanguageDialog;
import 'voice_options_screen.dart';

/// UI-15: the Settings tab, rebuilt to the reference (RP5, D-043: d077,
/// d078; ANALYSIS.md F23–F28), then to 1.8.0 (RP5b, D-048: p117, p134).
///
/// The page (`AzmTokens.page`) carries two white groups: the first, under
/// the 56 dp "SETTINGS" bar, holds the account line (p117's account row)
/// and the main 63 dp rows with p117's coloured 32 dp tiles; the second,
/// 37 dp lower, the app rows; then the version line. D-044 shows no
/// Premium surface.
///
/// Rows, in p117's order:
/// - Workout Settings (p118): RP3's screen; RP3b moves Gender and Birth
///   year there ([editDeviceGender], [editDeviceBirthYear]);
/// - General Settings (p121, [GeneralSettingsScreen]);
/// - Voice Options (TTS) (p126, [VoiceOptionsScreen]);
/// - Language Options, with the current language under the title;
/// - Sync to Health Connect (HC1, RFC-0006 §G, D-047): p117's switch row
///   with its white tile, hidden behind the flag or without Health Connect;
/// - Suggest a feature (PF6) between Voice and Language, as in p117;
/// - then p117's second group, Share with friends, Rate us and Feedback
///   (PF6, D-056 Q6), followed by AZM's Privacy & your data (SB3b/SB3d),
///   About AZM and sign-out. Suggest and Feedback open a mail to the
///   support address, Rate us is SR5's store review, and Share hands
///   [azmStoreLinkPlaceholder] to the share sheet. Nothing is stored: a
///   feedback form needs a privacy RFC.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final config = ref.watch(appConfigProvider);
    final locale = ref.watch(localeControllerProvider);
    final session = ref.watch(sessionControllerProvider);
    // Keeps the device-only profile read and restored while Settings is
    // open, so its editors ([editDeviceGender]) start from the stored
    // answers.
    ref.watch(deviceProfileControllerProvider);
    final surfaces = context.azmSurfaces;
    final healthConnectShown =
        ref.watch(healthConnectFlagProvider) &&
        ref.watch(healthConnectControllerProvider).row !=
            HealthConnectRowState.hidden;
    const groupRadius = Radius.circular(AzmTokens.radiusCardLarge);

    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? null
          : AzmTokens.page,
      body: SafeArea(
        child: ListView(
          key: const Key('settings-list'),
          children: <Widget>[
            Material(
              color: surfaces.card,
              borderRadius: const BorderRadius.vertical(bottom: groupRadius),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SizedBox(
                    height: 56,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AzmTokens.spaceMd,
                      ),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Semantics(
                          header: true,
                          child: Text(
                            l10n.rp5SettingsTitle,
                            // DR10b (DR1-F01): p117's 21 dp tab title.
                            style: Theme.of(context).textTheme.tabTitle,
                          ),
                        ),
                      ),
                    ),
                  ),
                  _AccountLine(
                    title: session.profile?.displayName?.isNotEmpty ?? false
                        ? session.profile!.displayName!
                        : l10n.settingsAccountCardTitle,
                    subtitle: session.isGuest
                        ? l10n.settingsAccountGuestBadge
                        : l10n.settingsAccountSignedInBadge,
                    // DEF-11: the production backend's name never surfaces;
                    // the mock indicator stays for development and QA.
                    backendLabel: config.usesMocks
                        ? l10n.foundationBackendMock
                        : null,
                    onTap: () =>
                        _goProfile(context, AzmRoutes.profileAccountPath),
                  ),
                  // ADR-0009 §5 rule 5: the founders' end date, and in its
                  // last 7 days the pre-expiry notice; neither during free
                  // access (D-044).
                  if (ref.watch(premiumStateProvider).isFounder &&
                      ref.watch(premiumSurfacesVisibleProvider))
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: FoundersCard(),
                    ),
                  // RP3 (p118): rest, countdown, voice and sound; first in
                  // this group.
                  AzmListRow(
                    key: const Key('settings-workout'),
                    icon: Icons.water_drop,
                    iconTileColor: AzmSettingsTileColors.workout,
                    title: l10n.rp3SettingsRow,
                    onTap: () => openWorkoutSettings(context),
                  ),
                  AzmListRow(
                    key: const Key('settings-general'),
                    icon: Icons.settings,
                    iconTileColor: AzmSettingsTileColors.general,
                    title: l10n.rp5SettingsGeneral,
                    onTap: () =>
                        Navigator.of(context, rootNavigator: true).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const GeneralSettingsScreen(),
                          ),
                        ),
                  ),
                  AzmListRow(
                    key: const Key('settings-voice'),
                    icon: Icons.mic,
                    iconTileColor: AzmSettingsTileColors.voice,
                    title: l10n.rp5bSettingsVoice,
                    onTap: () => openVoiceOptions(context),
                  ),
                  // PF6 (p117): "Suggest other features", a mail to support.
                  AzmListRow(
                    key: const Key('settings-suggest'),
                    icon: Icons.chat_bubble,
                    iconTileColor: AzmSettingsTileColors.suggest,
                    title: l10n.pf6SettingsSuggest,
                    onTap: () => _mailSupport(
                      context,
                      ref,
                      l10n.pf6SuggestSubject(l10n.settingsAboutVersionValue),
                    ),
                  ),
                  AzmListRow(
                    key: const Key('settings-language'),
                    icon: Icons.language,
                    iconTileColor: AzmSettingsTileColors.language,
                    title: l10n.settingsRowLanguage,
                    // PF5-F02 (PRG2): the chosen language, or "System
                    // default" when none is chosen (p117 "افتراضي").
                    subtitle: switch (locale?.languageCode) {
                      null => l10n.pf5LanguageSystemDefault,
                      'ar' => l10n.languageArabic,
                      _ => l10n.languageEnglish,
                    },
                    // p128: the modal radio list, not a page.
                    onTap: () => showLanguageDialog(context),
                    showDivider: healthConnectShown,
                  ),
                  // HC1 (D-047): "Sync to Health Connect", p117's last row of
                  // the group, with its switch.
                  const HealthConnectRow(),
                ],
              ),
            ),
            const SizedBox(height: 37),
            Material(
              color: surfaces.card,
              borderRadius: const BorderRadius.vertical(top: groupRadius),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // PF6 (p117): Share with friends, Rate us and Feedback
                  // open p117's second group.
                  AzmListRow(
                    key: const Key('settings-share'),
                    icon: Icons.share,
                    iconTileColor: AzmSettingsTileColors.neutral,
                    title: l10n.pf6SettingsShare,
                    onTap: () => _shareApp(context, ref),
                  ),
                  AzmListRow(
                    key: const Key('settings-rate'),
                    icon: Icons.star,
                    iconTileColor: AzmSettingsTileColors.neutral,
                    title: l10n.pf6SettingsRate,
                    onTap: () => _rateApp(context, ref),
                  ),
                  AzmListRow(
                    key: const Key('settings-feedback'),
                    icon: Icons.edit,
                    iconTileColor: AzmSettingsTileColors.neutral,
                    title: l10n.pf6SettingsFeedback,
                    onTap: () => _mailSupport(
                      context,
                      ref,
                      l10n.pf6FeedbackSubject(l10n.settingsAboutVersionValue),
                    ),
                  ),
                  AzmListRow(
                    key: const Key('settings-privacy'),
                    icon: Icons.shield,
                    iconTileColor: AzmSettingsTileColors.neutral,
                    title: l10n.privacyTitle,
                    onTap: () =>
                        _goProfile(context, AzmRoutes.profilePrivacyPath),
                  ),
                  AzmListRow(
                    key: const Key('settings-about'),
                    icon: Icons.info,
                    iconTileColor: AzmSettingsTileColors.neutral,
                    title: l10n.settingsRowAbout,
                    onTap: () =>
                        _goProfile(context, AzmRoutes.profileAboutPath),
                  ),
                  AzmListRow(
                    key: const Key('settings-sign-out'),
                    icon: Icons.logout,
                    iconTileColor: AzmSettingsTileColors.neutral,
                    title: l10n.actionSignOut,
                    showDivider: false,
                    onTap: () =>
                        ref.read(sessionControllerProvider.notifier).signOut(),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
                    child: Text(
                      l10n.rp5SettingsVersion(l10n.settingsAboutVersionValue),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(color: surfaces.mutedText),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// PF6: the store link Share with friends sends. A **placeholder**: AZM has
/// no store listing yet and its application id is provisional (D-008), so
/// the owner confirms or replaces this before release.
const String azmStoreLinkPlaceholder =
    'https://play.google.com/store/apps/details?id=com.azm.fit';

/// PF6 (Q6): a new mail to [azmSupportEmail] with [subject] and no body, so
/// nothing about the user is added. Without a mail app, a dialog shows the
/// address with a copy action.
Future<void> _mailSupport(
  BuildContext context,
  WidgetRef ref,
  String subject,
) async {
  final opened = await ref
      .read(deviceSettingsProvider)
      .sendEmail(address: azmSupportEmail, subject: subject);
  if (opened || !context.mounted) return;
  final l10n = AppL10n.of(context);
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const Key('settings-mail-fallback'),
      title: Text(l10n.pf6MailFallbackTitle),
      content: Text(l10n.pf6MailFallbackBody(azmSupportEmail)),
      actions: <Widget>[
        TextButton(
          key: const Key('settings-mail-copy'),
          onPressed: () {
            unawaited(
              Clipboard.setData(const ClipboardData(text: azmSupportEmail)),
            );
            Navigator.of(dialogContext).pop();
            ScaffoldMessenger.maybeOf(context)
                ?.showSnackBar(SnackBar(content: Text(l10n.pf6AddressCopied)));
          },
          child: Text(l10n.pf6CopyAddress),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(l10n.pf6ActionClose),
        ),
      ],
    ),
  );
}

/// PF6: Rate us asks SR5's store review ([reviewGateProvider], the OS
/// decides whether it shows); when the device cannot show it, AZM's store
/// page opens instead. The automatic once-only prompt (D-034) is unchanged.
Future<void> _rateApp(BuildContext context, WidgetRef ref) async {
  final gate = ref.read(reviewGateProvider);
  try {
    if (await gate.isAvailable()) {
      await gate.requestReview();
      return;
    }
  } on Object {
    // Fall through to the store page.
  }
  final opened = await ref.read(deviceSettingsProvider).openStoreListing();
  if (opened || !context.mounted) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(content: Text(AppL10n.of(context).pf6RateUnavailable)),
  );
}

/// PF6: the system share sheet with a short line and the store link.
Future<void> _shareApp(BuildContext context, WidgetRef ref) async {
  final text = AppL10n.of(context).pf6ShareText(azmStoreLinkPlaceholder);
  final shared = await ref.read(deviceSettingsProvider).shareText(text);
  if (shared || !context.mounted) return;
  ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(AppL10n.of(context).pf6ShareFailed)));
}

/// d077's account line (where the reference has "Backup & Restore"): the
/// account name in `titleLarge`, its state in `bodyMedium` grey, 19 dp in,
/// and a chevron; opens Settings → Account (SET-08).
class _AccountLine extends StatelessWidget {
  const _AccountLine({
    required this.title,
    required this.subtitle,
    required this.backendLabel,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String? backendLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = context.azmSurfaces.mutedText;
    return Semantics(
      button: true,
      child: InkWell(
        key: const Key('settings-account'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(19, 10, 12, 16),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title, style: text.titleLarge),
                    Text(
                      subtitle,
                      style: text.bodyMedium?.copyWith(color: muted),
                    ),
                    if (backendLabel != null)
                      Text(
                        backendLabel!,
                        style: text.bodySmall?.copyWith(color: muted),
                      ),
                  ],
                ),
              ),
              Icon(
                Icons.account_circle,
                size: 32,
                color: context.azmSurfaces.accent,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// p121 "General Settings": a white page under a 56 dp bar, p121's
/// grey-glyph 63 dp rows (reminders, units, keep the screen on, privacy,
/// manage account), then AZM's weekly goal and theme (RP5b-D04).
///
/// Pushed on the shell's navigator: the router has no `/profile/general`
/// route yet (`app_router.dart` is outside the row's paths, RP5-D06), so the
/// rows push their own routes on top of it and "back" returns here.
class GeneralSettingsScreen extends ConsumerWidget {
  const GeneralSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final session = ref.watch(sessionControllerProvider);
    final surfaces = context.azmSurfaces;

    return Scaffold(
      backgroundColor: surfaces.card,
      appBar: AppBar(
        title: Text(l10n.rp5SettingsGeneral),
        backgroundColor: surfaces.card,
        shape: Border(bottom: BorderSide(color: surfaces.divider)),
      ),
      body: SafeArea(
        child: ListView(
          key: const Key('general-settings-list'),
          children: <Widget>[
            // SR6/RFC-0002: SET-04 workout reminders. The value doubles as
            // the "revoked later" badge: saved reminders the OS silences.
            _RemindersRow(
              state: ref.watch(remindersControllerProvider),
              onTap: () =>
                  _pushProfile(context, AzmRoutes.profileRemindersPath),
            ),
            // p121 → p125: weight and height units on their own page.
            AzmListRow(
              key: const Key('settings-units'),
              icon: Icons.straighten,
              title: l10n.rp5SettingsUnits,
              onTap: () => Navigator.of(context, rootNavigator: true).push(
                MaterialPageRoute<void>(builder: (_) => const UnitsScreen()),
              ),
            ),
            // p121: the reference's switch; the player reads the same
            // setting (RP3, SF3 addendum A1). Closes RP5-D07.
            AzmListRow(
              icon: Icons.smartphone,
              title: l10n.rp5bKeepScreenOnAlways,
              // DR10b (DR1-F01): the reference's compact switch.
              trailing: AzmSwitch(
                switchKey: const Key('settings-keep-screen-on'),
                value: ref.watch(
                  workoutSettingsControllerProvider.select(
                    (settings) => settings.keepScreenOn,
                  ),
                ),
                onChanged: ref
                    .read(workoutSettingsControllerProvider.notifier)
                    .setKeepScreenOn,
              ),
            ),
            AzmListRow(
              key: const Key('settings-privacy-policy'),
              icon: Icons.visibility,
              title: l10n.privacyTitle,
              onTap: () => _pushProfile(context, AzmRoutes.profilePrivacyPath),
            ),
            AzmListRow(
              key: const Key('settings-manage-account'),
              icon: Icons.manage_accounts_outlined,
              title: l10n.rp5bManageAccount,
              onTap: () => _pushProfile(context, AzmRoutes.profileAccountPath),
            ),
            // AZM's own rows after p121's: the weekly goal (also edited
            // from Home) and the theme (DEF-03).
            AzmListRow(
              key: const Key('settings-weekly-goal'),
              icon: Icons.calendar_today_outlined,
              title: l10n.settingsRowWeeklyGoal,
              value: l10n.daysPerWeekValue(
                session.profile?.trainingDaysPerWeek ?? weeklyGoalDefaultDays,
              ),
              onTap: () =>
                  _pushProfile(context, AzmRoutes.profileWeeklyGoalPath),
            ),
            // PF3 (PRG2-F02): Restart progress moved to Workout settings,
            // where the reference has it (p118/p135); it is not repeated
            // here (PF3-D01).
            AzmListRow(
              icon: Icons.brightness_6_outlined,
              title: l10n.settingsRowTheme,
              showDivider: false,
              // The switch reflects the **effective** brightness, not the
              // stored `ThemeMode` (DEF-03); flipping it stores an explicit
              // light/dark choice that survives the process.
              trailing: AzmSwitch(
                value: Theme.of(context).brightness == Brightness.dark,
                onChanged: (value) => ref
                    .read(themeModeControllerProvider.notifier)
                    .select(value ? ThemeMode.dark : ThemeMode.light),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// p125 "Metric & Imperial Units": two 72 dp rows 19 dp in, the unit name
/// (17) over its value (15, grey). AZM keeps one unit system for both
/// (RP5-D04), so either row's choice moves both; a note says so.
class UnitsScreen extends ConsumerWidget {
  const UnitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final unitSystem =
        ref.watch(sessionControllerProvider).profile?.unitSystem ??
        UnitSystem.metric;
    final metric = unitSystem == UnitSystem.metric;
    return Scaffold(
      backgroundColor: surfaces.card,
      appBar: AppBar(
        title: Text(l10n.rp5SettingsUnits),
        backgroundColor: surfaces.card,
        shape: Border(bottom: BorderSide(color: surfaces.divider)),
      ),
      body: SafeArea(
        child: ListView(
          key: const Key('units-list'),
          padding: const EdgeInsets.only(top: 10),
          children: <Widget>[
            _UnitRow(
              key: const Key('settings-units-weight'),
              title: l10n.rp5bWeightUnit,
              value: metric ? l10n.rp5bUnitKg : l10n.rp5bUnitLb,
              onTap: () => _editUnits(
                context,
                ref,
                unitSystem,
                title: l10n.rp5bWeightUnit,
                metricLabel: l10n.rp5bUnitKg,
                imperialLabel: l10n.rp5bUnitLb,
              ),
            ),
            _UnitRow(
              key: const Key('settings-units-height'),
              title: l10n.rp5bHeightUnit,
              value: metric ? l10n.rp5bUnitCm : l10n.rp5bUnitFtIn,
              onTap: () => _editUnits(
                context,
                ref,
                unitSystem,
                title: l10n.rp5bHeightUnit,
                metricLabel: l10n.rp5bUnitCm,
                imperialLabel: l10n.rp5bUnitFtIn,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(19, 12, 19, 0),
              child: Text(
                l10n.rp5bUnitsTogether,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: surfaces.mutedText),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnitRow extends StatelessWidget {
  const _UnitRow({
    required this.title,
    required this.value,
    required this.onTap,
    super.key,
  });

  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final surfaces = context.azmSurfaces;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 19),
          child: Container(
            constraints: const BoxConstraints(minHeight: 72),
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: surfaces.divider)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(title, style: text.bodyLarge),
                Text(
                  value,
                  style: text.bodyMedium?.copyWith(color: surfaces.mutedText),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RemindersRow extends StatelessWidget {
  const _RemindersRow({required this.state, required this.onTap});

  final RemindersState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    return AzmListRow(
      key: const Key('settings-reminders'),
      icon: state.silenced ? Icons.notifications_off_outlined : Icons.alarm,
      title: l10n.reminderSettingsRow,
      value: state.silenced
          ? l10n.reminderSettingsValueSilenced
          : state.reminders.any((r) => r.enabled)
          ? l10n.reminderSettingsValueOn
          : l10n.reminderSettingsValueOff,
      onTap: onTap,
    );
  }
}

/// p125's choice, in the d088 dialog shape: one unit system for weight and
/// height (RP5-D04), with the labels of the row that opened it.
Future<void> _editUnits(
  BuildContext context,
  WidgetRef ref,
  UnitSystem current, {
  required String title,
  required String metricLabel,
  required String imperialLabel,
}) async {
  final chosen = await showDialog<UnitSystem>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(title, textAlign: TextAlign.center),
      children: <Widget>[
        RadioGroup<UnitSystem>(
          groupValue: current,
          onChanged: (value) => Navigator.of(context).pop(value),
          child: Column(
            children: <Widget>[
              for (final system in UnitSystem.values)
                RadioListTile<UnitSystem>(
                  key: Key('settings-units-${system.name}'),
                  value: system,
                  title: Text(
                    system == UnitSystem.metric ? metricLabel : imperialLabel,
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
  if (chosen == null || chosen == current) return;
  _saveUnitSystem(ref, chosen);
}

void _saveUnitSystem(WidgetRef ref, UnitSystem unitSystem) {
  final profile = ref.read(sessionControllerProvider).profile;
  if (profile == null) return;
  final backend = ref.read(backendProvider);
  unawaited(
    backend
        .upsertProfilePreferences(
          locale: profile.locale,
          timezone: profile.timezone,
          unitSystem: unitSystem,
          fitnessLevel: profile.fitnessLevel ?? FitnessLevel.beginner,
          trainingDaysPerWeek:
              profile.trainingDaysPerWeek ?? weeklyGoalDefaultDays,
          preferredSessionDurationSeconds:
              profile.preferredSessionDurationSeconds ?? 1800,
          displayName: profile.displayName,
        )
        .then(
          (_) => ref.read(sessionControllerProvider.notifier).refreshProfile(),
        ),
  );
}

/// Navigates to [child] under `/profile` (the tab's own rows), matching the
/// `context.go` pattern the rest of the app uses for nested routes.
void _goProfile(BuildContext context, String child) {
  GoRouter.of(context).go('${AzmRoutes.profilePath}/$child');
}

/// From [GeneralSettingsScreen], which is not a route of its own: pushes
/// [child] so "back" returns to General Settings.
void _pushProfile(BuildContext context, String child) {
  unawaited(GoRouter.of(context).push('${AzmRoutes.profilePath}/$child'));
}
