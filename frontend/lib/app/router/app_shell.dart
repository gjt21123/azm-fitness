import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../l10n/app_localizations.dart';
import '../../core/ui/azm_bottom_nav.dart';
import 'routes.dart';
import 'save_progress_prompt.dart';

/// The signed-in shell: the four tabs of SD1-D01, drawn as the reference's
/// bottom bar (RP1-D07, adopted by RP5: d063, d067, d077).
///
/// [AzmBottomNavBar] is a `NavigationBar` under a 1 px hairline: 64 dp on
/// the card colour, a 24 dp glyph over a 13 dp label, no selection pill,
/// the selected glyph and label in the accent blue and the others in
/// `AzmTokens.navInactive`, all from the theme's `navigationBarTheme`
/// (`docs/design/UI_CONTRACT.md`, "Reference-parity tokens and
/// components"). It lays itself out in the ambient text direction, so
/// تدريبي/Train reads first in both directions. The glyphs are Material
/// icons in the reference's shapes (a stopwatch, a compass, a bar chart, a
/// person), never its image files.
///
/// DR15: Home's nested challenge list is pushed on the root navigator,
/// covering the shell while keeping Home mounted. The legacy standalone
/// programme catalog also hides the bar.
class AppShell extends StatelessWidget {
  const AppShell({required this.state, required this.child, super.key});

  final GoRouterState state;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final index = _branchIndex(state.matchedLocation);

    return Scaffold(
      // D-029: a guest's "save your progress" sheet opens over the shell.
      body: SaveProgressPromptHost(child: child),
      // Wrapped in its own boundary so a golden test that finds the bar's
      // `NavigationBar` captures only the bar (S20).
      bottomNavigationBar: state.matchedLocation == AzmRoutes.programsPath
          ? null
          : RepaintBoundary(
              child: AzmBottomNavBar(
                selectedIndex: index,
                onSelected: (selected) =>
                    context.go(AzmRoutes.shellBranches[selected]),
                items: <AzmNavItem>[
                  AzmNavItem(icon: Icons.timer, label: l10n.shellTabTrain),
                  AzmNavItem(icon: Icons.explore, label: l10n.shellTabDiscover),
                  AzmNavItem(
                    icon: Icons.bar_chart,
                    label: l10n.shellTabReports,
                  ),
                  AzmNavItem(icon: Icons.person, label: l10n.shellTabSettings),
                ],
              ),
            ),
    );
  }

  /// Falls back to the Train destination (index 0) for a location outside
  /// the four tabs, such as [AzmRoutes.programsPath] and its nested routes.
  static int _branchIndex(String location) {
    for (var index = AzmRoutes.shellBranches.length - 1; index >= 0; index--) {
      if (location.startsWith(AzmRoutes.shellBranches[index])) return index;
    }
    return 0;
  }
}
