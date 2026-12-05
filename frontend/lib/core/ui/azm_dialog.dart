import 'package:flutter/material.dart';

import '../../app/theme/azm_tokens.dart';
import 'azm_buttons.dart';

/// Opens an [AzmDialog] over the theme's 60 % scrim.
Future<T?> showAzmDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) => showDialog<T>(
  context: context,
  barrierDismissible: barrierDismissible,
  builder: builder,
);

/// The reference's choice dialog (d094 "voice pack required"): a white
/// card 25 dp from the screen edges, radius 19, a centred bold title (21),
/// centred body (`bodyLarge`), then a full-width gradient pill and, under
/// it, an outlined pill, 13 dp apart, both 55 dp.
///
/// The title is a semantics header and the dialog a scoped route, as
/// Material's own dialogs are.
class AzmDialog extends StatelessWidget {
  const AzmDialog({
    required this.title,
    super.key,
    this.message,
    this.primaryLabel,
    this.onPrimary,
    this.primaryIcon,
    this.secondaryLabel,
    this.onSecondary,
    this.primaryKey,
    this.secondaryKey,
    this.content,
  });

  final String title;
  final String? message;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final IconData? primaryIcon;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  /// Keys of the two pills, for tests (RP3: `dialog-confirm`).
  final Key? primaryKey;
  final Key? secondaryKey;

  /// Extra content under the body, such as a field (RP3's weight entry).
  final Widget? content;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(
        horizontal: 25,
        vertical: AzmTokens.spaceLg,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 32, 18, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: text.titleLarge?.copyWith(
                  fontSize: AzmTokens.textSizeDialogTitle,
                ),
              ),
            ),
            if (message != null) ...<Widget>[
              const SizedBox(height: AzmTokens.spaceMd),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: text.bodyLarge,
              ),
            ],
            if (content != null) ...<Widget>[
              const SizedBox(height: AzmTokens.spaceMd),
              content!,
            ],
            if (primaryLabel != null) ...<Widget>[
              const SizedBox(height: AzmTokens.spaceLg),
              AzmPrimaryButton(
                key: primaryKey,
                label: primaryLabel!,
                icon: primaryIcon,
                onPressed: onPrimary,
              ),
            ],
            if (secondaryLabel != null) ...<Widget>[
              const SizedBox(height: 13),
              AzmSecondaryButton(
                key: secondaryKey,
                label: secondaryLabel!,
                onPressed: onSecondary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
