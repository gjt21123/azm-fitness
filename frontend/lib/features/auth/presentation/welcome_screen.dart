import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/app_localizations.dart';
import '../../../app/router/routes.dart';
import '../../../app/state/app_providers.dart';
import '../../../app/theme/azm_surfaces.dart';
import '../../../app/theme/azm_tokens.dart';
import '../../../core/errors/azm_error.dart';
import '../../../core/errors/failure_messages.dart';
import '../../../core/models/legal_document.dart';
import '../../../core/ui/azm_buttons.dart';
import '../../catalog/application/exercise_catalog_controller.dart'
    show activeContentLocaleProvider;
import '../../onboarding/domain/legal_document_copy.dart';
import '../../onboarding/presentation/onboarding_widgets.dart';
import '../application/session_controller.dart';
import '../domain/auth_failure.dart';
import '../domain/auth_failure_messages.dart';

/// The four consents, in the order the screen shows them (ADR-0008 §5 step 2).
const List<LegalDocumentKind> welcomeConsentKinds = <LegalDocumentKind>[
  LegalDocumentKind.ageEligibility,
  LegalDocumentKind.healthNotice,
  LegalDocumentKind.terms,
  LegalDocumentKind.privacy,
];

/// "Before you start" (D-029, ADR-0008 §5): the first screen of a new install.
///
/// Language is chosen here and stays on the device. The four consents are
/// **four separate controls**, none pre-ticked, until the external legal review
/// answers whether one combined control is valid. Only after all four are
/// given does "Start" call `signInAnonymously()` and record them; offline, the
/// screen stays and records nothing. A returning user goes to sign-in instead.
///
/// No reference frame exists for this screen. DR10 (D-060 Q9) draws it in
/// the onboarding stepper's style (d002–d013): a white page, the header row,
/// the centred headline and subtitle, the consents as rounded option cards
/// and the 60 dp gradient pill at the bottom. Every consent text is the
/// versioned document's own copy, unchanged.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final Set<LegalDocumentKind> _given = <LegalDocumentKind>{};
  bool _submitting = false;
  Object? _error;

  bool get _allGiven => _given.length == welcomeConsentKinds.length;

  void _toggle(LegalDocumentKind kind) {
    setState(() {
      if (!_given.remove(kind)) _given.add(kind);
      _error = null;
    });
  }

  Future<void> _start() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await ref
          .read(sessionControllerProvider.notifier)
          .startAsGuest(
            locale: ref.read(activeContentLocaleProvider),
            consentedKinds: Set<LegalDocumentKind>.of(_given),
          );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final locale = ref.watch(activeContentLocaleProvider);
    final text = Theme.of(context).textTheme;
    final surfaces = context.azmSurfaces;

    return Scaffold(
      backgroundColor: surfaces.card,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            _WelcomeHeader(
              title: l10n.welcomeTitle,
              languageLabel: l10n.onboardingLocaleLabel,
              languages: <String>[l10n.languageArabic, l10n.languageEnglish],
              selectedIndex: locale == AzmLocales.arabic.languageCode ? 0 : 1,
              onLanguage: _submitting
                  ? null
                  : (index) => ref
                        .read(localeControllerProvider.notifier)
                        .select(
                          index == 0 ? AzmLocales.arabic : AzmLocales.english,
                        ),
            ),
            Expanded(
              child: SingleChildScrollView(
                key: const Key('welcome'),
                padding: const EdgeInsets.only(
                  top: 17,
                  bottom: AzmTokens.spaceLg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 21),
                      child: Semantics(
                        header: true,
                        child: Text(
                          l10n.welcomeHeadline,
                          textAlign: TextAlign.center,
                          style: text.headlineLarge,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(37, 4, 37, 0),
                      child: Text(
                        l10n.welcomeIntro,
                        textAlign: TextAlign.center,
                        style: text.bodyLarge,
                      ),
                    ),
                    const SizedBox(height: 32),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Semantics(
                            header: true,
                            child: Text(
                              l10n.welcomeConsentsTitle,
                              style: text.titleMedium,
                            ),
                          ),
                          const SizedBox(height: AzmTokens.spaceSmMd),
                          for (final kind in welcomeConsentKinds)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: AzmTokens.spaceSmMd,
                              ),
                              child: WelcomeConsentCard(
                                key: Key('welcome-consent-${kind.name}'),
                                copy: LegalDocumentCopy.of(kind, locale),
                                given: _given.contains(kind),
                                onChanged: _submitting
                                    ? null
                                    : () => _toggle(kind),
                              ),
                            ),
                          const SizedBox(height: AzmTokens.spaceXs),
                          // ADR-0008 §3/§5: the guest's retention is a
                          // privacy disclosure, so it stays on the screen
                          // (D-060 Q4), not behind an info button.
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Icon(
                                Icons.info_outline,
                                size: 20,
                                color: surfaces.mutedText,
                              ),
                              const SizedBox(width: AzmTokens.spaceSm),
                              Expanded(
                                child: Text(
                                  l10n.welcomeGuestNote,
                                  style: text.bodySmall?.copyWith(
                                    color: surfaces.mutedText,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(27, 8, 27, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  if (_error != null) _ErrorBanner(error: _error!),
                  AzmPrimaryButton(
                    key: const Key('welcome-start'),
                    label: _error == null
                        ? l10n.welcomeStart
                        : l10n.actionRetry,
                    minHeight: azmProminentButtonHeight,
                    onPressed: _submitting || !_allGiven ? null : _start,
                  ),
                  if (_submitting)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Semantics(
                        label: l10n.stateLoading,
                        child: const LinearProgressIndicator(),
                      ),
                    )
                  else if (!_allGiven)
                    Padding(
                      padding: const EdgeInsets.only(top: AzmTokens.spaceXs),
                      child: Text(
                        l10n.welcomeStartHint,
                        textAlign: TextAlign.center,
                        style: text.bodySmall?.copyWith(
                          color: surfaces.mutedText,
                        ),
                      ),
                    ),
                  const SizedBox(height: AzmTokens.spaceXs),
                  Center(
                    child: TextButton(
                      key: const Key('welcome-have-account'),
                      onPressed: _submitting
                          ? null
                          : () => context.go(AzmRoutes.authPath),
                      style: TextButton.styleFrom(
                        foregroundColor: surfaces.mutedText,
                        textStyle: text.bodyLarge?.copyWith(
                          decoration: TextDecoration.underline,
                        ),
                      ),
                      child: Text(l10n.welcomeHaveAccount),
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

/// The stepper's header row (d002–d013) for the first screen: the screen's
/// name where the stepper has its back arrow, and the language switch, in
/// the stepper's unit-switch style, where it has "Skip". The language is a
/// device setting (ADR-0008 §5), announced with its label.
class _WelcomeHeader extends StatelessWidget {
  const _WelcomeHeader({
    required this.title,
    required this.languageLabel,
    required this.languages,
    required this.selectedIndex,
    required this.onLanguage,
  });

  final String title;
  final String languageLabel;
  final List<String> languages;
  final int selectedIndex;

  /// Null while the guest is being created.
  final ValueChanged<int>? onLanguage;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AzmTokens.minTapTarget),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 21, end: 12),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.bodyLarge
                    ?.copyWith(color: surfaces.mutedText),
              ),
            ),
            Semantics(
              key: const Key('welcome-language'),
              container: true,
              label: languageLabel,
              child: IgnorePointer(
                ignoring: onLanguage == null,
                child: OnboardingUnitToggle(
                  labels: languages,
                  selectedIndex: selectedIndex,
                  onSelected: (index) => onLanguage?.call(index),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One consent as a stepper option card (D-060 Q9): white, a 1 dp outline,
/// radius 12, a round check at the start; given, an accent outline on the
/// accent tint. The title and summary are the versioned document's own
/// copy ([LegalDocumentCopy], D-041), unchanged. Each consent stays its own
/// control, none pre-ticked (ADR-0008 §5).
class WelcomeConsentCard extends StatelessWidget {
  const WelcomeConsentCard({
    required this.copy,
    required this.given,
    required this.onChanged,
    super.key,
  });

  final LegalDocumentCopy copy;
  final bool given;

  /// Null disables the card.
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final surfaces = context.azmSurfaces;
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final edge = given
        ? surfaces.accent
        : (dark ? surfaces.cardBorder : AzmTokens.outline);
    // ListTile paints its shape with `Ink` on the nearest Material; its
    // own Material keeps that inside the scroll view's clip.
    return Material(
      type: MaterialType.transparency,
      child: CheckboxListTile(
        value: given,
        onChanged: onChanged == null ? null : (_) => onChanged!(),
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: const EdgeInsetsDirectional.only(start: 8, end: 16),
        visualDensity: VisualDensity.standard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AzmTokens.radiusCard),
          side: BorderSide(color: edge, width: given ? 1.5 : 1),
        ),
        tileColor: surfaces.card,
        selectedTileColor: Color.alphaBlend(
          surfaces.accent.withValues(alpha: 0.06),
          surfaces.card,
        ),
        selected: given,
        checkboxShape: const CircleBorder(),
        activeColor: surfaces.accent,
        side: BorderSide(color: surfaces.mutedText, width: 1.5),
        title: Text(
          copy.title,
          style: text.titleMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        subtitle: Text(
          copy.summary,
          style: text.bodyMedium?.copyWith(color: surfaces.mutedText),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final error = this.error;
    final offline =
        (error is AuthFailure && error.reason == AuthFailureReason.network) ||
        (error is AzmFailure && error.kind == AzmErrorKind.network);
    final message = switch (error) {
      AuthFailure() when offline => l10n.welcomeOfflineMessage,
      AzmFailure() when offline => l10n.welcomeOfflineMessage,
      AuthFailure() => error.localizedMessage(l10n),
      AzmFailure() => error.localizedMessage(l10n),
      _ => l10n.error_kind_unknown,
    };
    return Padding(
      key: const Key('welcome-error'),
      padding: const EdgeInsets.only(bottom: AzmTokens.spaceMd),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            offline ? Icons.cloud_off_outlined : Icons.error_outline,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(width: AzmTokens.spaceSm),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}
