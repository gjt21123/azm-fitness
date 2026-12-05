import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/state/app_providers.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/ui/azm_list_row.dart';
import '../../workout/application/voice_coach.dart';
import '../../workout/application/voice_selection.dart';
import '../../workout/presentation/workout_settings_sheet.dart'
    show showSoundOptionsDialog;
import '../../workout/presentation/voice_cues.dart';
import '../data/device_settings.dart';

/// Opens [VoiceOptionsScreen] on the root navigator, over the shell and its
/// bar (DR3). A pushed page, so the router needs no new route (as RP3's
/// Workout Settings).
Future<void> openVoiceOptions(BuildContext context) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => const VoiceOptionsScreen(),
      settings: const RouteSettings(name: 'voice-options'),
    ),
  );
}

/// p126 "Voice Options (TTS)" on AZM's device voice (RP3's `VoiceCoach`).
///
/// The engine choice comes first: p126 offers "Human voice" (a download)
/// or "Device TTS engine"; AZM speaks only through the phone's own engine
/// (D-056 Q11), so that is the one, selected choice (RP5b-D03). Under it,
/// 54 dp in from the start as in p126, its rows in p126's order (PF6):
/// - "Test voice" speaks one line in the app's language;
/// - "Choose engine" lists the phone's engines, the chosen one under the
///   title (Android);
/// - "Download a voice engine" opens the store's TTS engines (Android);
/// - "Voice language" (p127) picks the engine's voice for the app's
///   language; "as the app" until one is chosen;
/// - "Download more voice data" opens the engine's installer and "Phone
///   voice settings" the phone's text-to-speech page (Android intents);
/// - then AZM's "Sound options", RP3's voice-guide and sound dialog.
class VoiceOptionsScreen extends ConsumerWidget {
  const VoiceOptionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppL10n.of(context);
    final surfaces = context.azmSurfaces;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context);
    final language = _languageName(l10n, locale.languageCode);
    final selection = ref.watch(voiceSelectionControllerProvider);
    final settings = ref.watch(deviceSettingsProvider);
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final engines = android ? ref.watch(_ttsEnginesProvider) : null;
    final languageTag = selection.languageTag;
    return Scaffold(
      backgroundColor: surfaces.card,
      appBar: AppBar(
        title: Text(l10n.rp5bSettingsVoice),
        backgroundColor: surfaces.card,
        shape: Border(bottom: BorderSide(color: surfaces.divider)),
      ),
      body: SafeArea(
        child: ListView(
          key: const Key('voice-options'),
          padding: const EdgeInsets.only(top: 14),
          children: <Widget>[
            _EngineChoice(
              key: const Key('voice-engine-device'),
              icon: Icons.graphic_eq,
              title: l10n.rp5bVoiceDeviceEngine,
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 54),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AzmListRow(
                    key: const Key('voice-test'),
                    icon: Icons.surround_sound_outlined,
                    title: l10n.rp5bVoiceTest,
                    onTap: () => ref
                        .read(voiceCoachProvider)
                        .speak(
                          l10n.rp5bVoiceTestLine,
                          languageTag: voiceLanguageTag(locale),
                        ),
                  ),
                  if (engines != null) ...<Widget>[
                    AzmListRow(
                      key: const Key('voice-engine'),
                      icon: Icons.navigation_outlined,
                      title: l10n.pf6VoiceEngine,
                      subtitle: _engineLabel(
                        engines.valueOrNull,
                        selection.engine,
                        l10n,
                      ),
                      onTap: () => _chooseEngine(context, ref),
                    ),
                    AzmListRow(
                      key: const Key('voice-engine-download'),
                      icon: Icons.install_mobile_outlined,
                      title: l10n.pf6VoiceEngineDownload,
                      onTap: () => _open(context, settings.findTtsEngines()),
                    ),
                  ],
                  AzmListRow(
                    key: const Key('voice-language'),
                    icon: Icons.mic_none,
                    title: l10n.rp5bVoiceLanguage,
                    subtitle: languageTag == null
                        ? l10n.rp5bVoiceLanguageValue(language)
                        : _voiceLabel(l10n, languageTag),
                    onTap: () => _chooseLanguage(context, ref),
                  ),
                  if (android) ...<Widget>[
                    AzmListRow(
                      key: const Key('voice-data'),
                      icon: Icons.download_outlined,
                      title: l10n.pf6VoiceData,
                      onTap: () => _open(
                        context,
                        settings.installTtsData(engine: selection.engine),
                      ),
                    ),
                    AzmListRow(
                      key: const Key('voice-phone-settings'),
                      icon: Icons.tune,
                      title: l10n.pf6VoicePhoneSettings,
                      onTap: () => _open(context, settings.openTtsSettings()),
                    ),
                  ],
                  AzmListRow(
                    key: const Key('voice-sound-options'),
                    icon: Icons.record_voice_over_outlined,
                    title: l10n.rp3SoundOptions,
                    onTap: () => showSoundOptionsDialog(context),
                    showDivider: false,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AzmTokens.spaceMd,
                AzmTokens.spaceMd,
                AzmTokens.spaceMd,
                AzmTokens.spaceLg,
              ),
              child: Text(
                l10n.pf6VoiceDeviceNote,
                key: const Key('voice-device-note'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: surfaces.mutedText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The phone's engines and its default one (Android), read each time
/// Voice Options opens.
typedef _Engines = ({List<TtsEngine> engines, String? defaultEngine});

final _ttsEnginesProvider = FutureProvider.autoDispose<_Engines>((ref) async {
  final settings = ref.watch(deviceSettingsProvider);
  final engines = await settings.ttsEngines();
  final defaultEngine = await settings.defaultTtsEngine();
  return (engines: engines, defaultEngine: defaultEngine);
});

String _languageName(AppL10n l10n, String languageCode) =>
    languageCode == AzmLocales.arabic.languageCode
    ? l10n.languageArabic
    : l10n.languageEnglish;

/// p127's "language - region", for a voice of the app's language.
String _voiceLabel(AppL10n l10n, String tag) {
  final parts = tag.split(RegExp('[-_]'));
  final region = parts.length > 1 ? parts.sublist(1).join('-') : tag;
  return l10n.pf6VoiceLanguageOption(_languageName(l10n, parts.first), region);
}

String _engineLabel(_Engines? engines, String? chosen, AppL10n l10n) {
  final name = chosen ?? engines?.defaultEngine;
  for (final engine in engines?.engines ?? const <TtsEngine>[]) {
    if (engine.name == name) return engine.label;
  }
  return l10n.pf6VoiceEngineDefault;
}

/// An Android intent row: a snackbar when the phone has no screen for it.
Future<void> _open(BuildContext context, Future<bool> opening) async {
  final opened = await opening;
  if (opened || !context.mounted) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(
    SnackBar(content: Text(AppL10n.of(context).pf6VoiceOpenFailed)),
  );
}

/// "Choose engine": the phone's engines as a radio list, with loading,
/// empty and error states.
Future<void> _chooseEngine(BuildContext context, WidgetRef ref) async {
  final l10n = AppL10n.of(context);
  final chosen = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      key: const Key('voice-engine-dialog'),
      title: Text(l10n.pf6VoiceEngine),
      children: <Widget>[
        Consumer(
          builder: (context, ref, _) {
            final engines = ref.watch(_ttsEnginesProvider);
            final current = ref.watch(
              voiceSelectionControllerProvider.select((s) => s.engine),
            );
            return switch (engines) {
              AsyncData(:final value) when value.engines.isEmpty =>
                _DialogMessage(
                  key: const Key('voice-engine-empty'),
                  text: l10n.pf6VoiceEnginesEmpty,
                ),
              AsyncData(:final value) => RadioGroup<String>(
                groupValue: current ?? value.defaultEngine,
                onChanged: (name) => Navigator.of(context).pop(name),
                child: Column(
                  children: <Widget>[
                    for (final engine in value.engines)
                      RadioListTile<String>(
                        key: Key('voice-engine-${engine.name}'),
                        value: engine.name,
                        title: Text(engine.label),
                      ),
                  ],
                ),
              ),
              AsyncError() => _DialogMessage(
                key: const Key('voice-engine-error'),
                text: l10n.pf6VoiceListError,
                onRetry: () => ref.invalidate(_ttsEnginesProvider),
              ),
              _ => const _DialogLoading(),
            };
          },
        ),
      ],
    ),
  );
  if (chosen == null) return;
  final selection = ref.read(voiceSelectionControllerProvider);
  if (chosen == selection.engine) return;
  await ref.read(voiceSelectionControllerProvider.notifier).setEngine(chosen);
}

/// p127 "Voice language": the engine's voices for the app's language, after
/// "as the app". AZM's lines are in the app's language, so other languages
/// are not listed (PF6-D02).
Future<void> _chooseLanguage(BuildContext context, WidgetRef ref) async {
  final l10n = AppL10n.of(context);
  final appLanguage = Localizations.localeOf(context).languageCode;
  final selection = ref.read(voiceSelectionControllerProvider);
  final settings = ref.read(deviceSettingsProvider);
  final voices = () async {
    final tags = await settings.ttsLanguages(engine: selection.engine);
    return <String>{
      for (final tag in tags)
        if (tag.split(RegExp('[-_]')).first == appLanguage) tag,
    }.toList()..sort();
  }();
  // The dialog's FutureBuilder shows a failure; this keeps it from also
  // being reported as unhandled before the dialog subscribes.
  unawaited(voices.then<void>((_) {}, onError: (Object _) {}));
  const followApp = '';
  final chosen = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      key: const Key('voice-language-dialog'),
      title: Text(l10n.rp5bVoiceLanguage),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
          child: Text(
            l10n.pf6VoiceLanguageHint,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: context.azmSurfaces.mutedText),
          ),
        ),
        FutureBuilder<List<String>>(
          future: voices,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _DialogMessage(
                key: const Key('voice-language-error'),
                text: l10n.pf6VoiceListError,
              );
            }
            final tags = snapshot.data;
            if (tags == null) return const _DialogLoading();
            final name = _languageName(l10n, appLanguage);
            return RadioGroup<String>(
              groupValue: selection.languageTag ?? followApp,
              onChanged: (tag) => Navigator.of(context).pop(tag),
              child: Column(
                children: <Widget>[
                  RadioListTile<String>(
                    key: const Key('voice-language-app'),
                    value: followApp,
                    title: Text(l10n.rp5bVoiceLanguageValue(name)),
                  ),
                  for (final tag in tags)
                    RadioListTile<String>(
                      key: Key('voice-language-$tag'),
                      value: tag,
                      title: Text(_voiceLabel(l10n, tag)),
                    ),
                  if (tags.isEmpty)
                    _DialogMessage(
                      key: const Key('voice-language-empty'),
                      text: l10n.pf6VoiceLanguagesEmpty(name),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    ),
  );
  if (chosen == null) return;
  final tag = chosen == followApp ? null : chosen;
  if (tag == selection.languageTag) return;
  await ref.read(voiceSelectionControllerProvider.notifier).setLanguage(tag);
}

class _DialogLoading extends StatelessWidget {
  const _DialogLoading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(AzmTokens.spaceLg),
    child: Center(child: CircularProgressIndicator()),
  );
}

class _DialogMessage extends StatelessWidget {
  const _DialogMessage({required this.text, this.onRetry, super.key});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(text, style: Theme.of(context).textTheme.bodyMedium),
          if (onRetry != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: onRetry,
                child: Text(AppL10n.of(context).actionRetry),
              ),
            ),
        ],
      ),
    );
  }
}

/// One p126 engine row: the grey 24 dp glyph 17 dp from the start, the
/// title (17) 17 dp after it, and the selected mark (a blue 26 dp disc with
/// a white check) 30 dp from the end. A single, selected choice.
class _EngineChoice extends StatelessWidget {
  const _EngineChoice({required this.icon, required this.title, super.key});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      selected: true,
      inMutuallyExclusiveGroup: true,
      label: title,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(17, 6, 30, 6),
          child: Row(
            children: <Widget>[
              Icon(
                icon,
                size: 24,
                color: dark ? AzmTokens.mutedOnDark : AzmTokens.rowIcon,
              ),
              const SizedBox(width: 17),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: context.azmSurfaces.accent,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check,
                  size: 18,
                  color: dark ? AzmTokens.ink : AzmTokens.surface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
