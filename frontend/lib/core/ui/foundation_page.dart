import 'package:flutter/material.dart';

import '../../app/l10n/app_localizations.dart';
import '../../app/theme/azm_tokens.dart';

/// The placeholder body every S05 route renders.
///
/// It is deliberately plain: S05 owns the shell (router, state, theme, RTL and
/// localization), and each later session replaces one of these bodies with the
/// real screen and its loading/empty/error/success states.
class FoundationPage extends StatelessWidget {
  const FoundationPage({
    required this.title,
    required this.routePath,
    super.key,
    this.actions,
    this.child,
  });

  final String title;
  final String routePath;
  final List<Widget>? actions;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AzmTokens.spaceLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.foundationPlaceholder,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: AzmTokens.spaceSm),
              Text(
                l10n.foundationRoute(routePath),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AzmTokens.muted,
                ),
              ),
              if (child != null) ...<Widget>[
                const SizedBox(height: AzmTokens.spaceLg),
                child!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
