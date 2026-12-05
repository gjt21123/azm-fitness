# AZM design tokens v2

Source: the owner's identity board (`azm_flutter_project_v1/assets/reference/azm_identity_board.png`, untracked in the main checkout, 1536×1024) for colours and type families, under **D-031** (owner, 2026-10-17). Ported by DS1 on 2026-10-18. Spacing, radii, elevation and component geometry stay from v1: Figma file `W4q6KvsLzbZAJ0B3j0Jaik`, boards `4:2` (Foundations) and `6:2` (Components), frozen by SD1 on 2026-09-06.

> **Superseded for the visual design (D-043, D-048).** D-043 (owner, 2026-10-23) made the design reference the visual source, and D-048 (2026-10-23) moved the target to its 1.8.0 Premium build. The colours, type scale and component geometry the app draws are in `docs/design/UI_CONTRACT.md` "Reference-parity tokens and components" (RP1, moved to the 1.8.0 samples by RP1b). This file documents DS1's D-031 identity set, which stays in the code as the alternate palette (`AzmPaletteId.ds1`); its contrast table below is still checked by `frontend/test/app/theme/azm_contrast_test.dart`.

Status: colours, type families and the type scale are **v2 (D-031)**. Spacing, radii and component geometry are **v1, from Figma**. Line heights are set by DS1 in the theme. Elevation, motion and iconography are **unresolved**.

Every value below says where it comes from. "Board" means the identity board. "From Figma node X" means a v1 value read through the MCP from that node. "Derived (D-031)" means DS1 computed the value from a board colour to meet a contrast minimum, and the contrast table below proves it. "Unresolved" means no source defines it yet.

الفرق عن v1: v1 كانت أسود/أحمر من لوحات Figma. v2 تنقل هوية المالك الجديدة (كحلي، برتقالي ترابي، كريمي، Tajawal + Inter) إلى الرموز، مع برتقالي أعمق للنصوص والأزرار لأن برتقالي اللوحة لا يحقق التباين المطلوب. أسماء الرموز في الكود لم تتغير، فتنتقل كل الشاشات إلى الهوية دون تعديلها.

## Colors

### Identity board swatches

The board's "لوحة الألوان" panel shows five swatches, each with a printed hex. DS1 sampled each painted swatch (mean of the swatch interior) to check the label.

| Board swatch | Printed | Painted (sampled) | Token | Decision |
|---|---|---|---|---|
| كحلي داكن | `#123B44` | `#0E2F35` | `azm.ink` = `#0F3138` | **D-031:** the printed label disagrees with the painted swatch by 4/12/15 in R/G/B. The other four swatches drift by 2–6. The splash (`#0E2D32`), the player and every dark mock-up are painted at the same value, and the export README names `#0F3138`. The painted colour wins, so navy is `#0F3138`. The printed `#123B44` becomes the raised step `azm.inkElevated`. |
| برتقالي ترابي | `#D8764D` | `#D27855` | `azm.brandOrange` | Graphics only (see "Orange"). |
| بيج دافئ | `#F4F0E8` | `#F2EEE6` | `azm.surface` | Light background, text on navy. |
| رمادي غامق | `#24282A` | `#252B2C` | `azm.charcoal` | Body text on light. |
| رمادي فاتح | `#E5E1DA` | `#DFDAD1` | `azm.border`, `azm.track` | Borders, dividers, light progress track. |

### Tokens

The Flutter names are unchanged from v1 (`frontend/lib/app/theme/azm_tokens.dart`), so `ink` now means navy and `surface` means cream.

| Token | Hex | Source | Use |
|---|---|---|---|
| `azm.ink` | `#0F3138` | Board navy, painted value (D-031) | Navy surfaces: player, Home monogram, programme hero, launch. Dark-mode background. Headings on light. |
| `azm.inkElevated` | `#123B44` | Board navy, printed label (D-031); audit §3.5 dark ladder | Dark-mode cards, player media well, raised navy |
| `azm.inkControl` | `#1A4852` | Audit 2026-10-16 §3.5 dark ladder (D-031) | Secondary controls, tracks and borders on navy |
| `azm.surface` | `#F4F0E8` | Board cream | Light background, text on navy, filled-button label |
| `azm.card` | `#FFFFFF` | Board mock-ups (white cards on cream); v1 `Surface/Card` | Cards, rows, search field, bottom navigation on light |
| `azm.surfaceVariant` | `#F4F0E8` | Board tiles (D-031) | Selected option fill, icon tiles, thumbnails, skeleton. Must stay at least as light as cream, so `muted` text on it keeps 4.5:1. |
| `azm.charcoal` | `#24282A` | Board charcoal | Body text on light (`onSurface`) |
| `azm.muted` | `#6B6B6B` | v1, from Figma node `4:28`; also the prototype export | Secondary copy on light |
| `azm.mutedOnDark` | `#B8B8B2` | v1, from Figma node `9:16` | Secondary copy on navy, inactive glyph in dark |
| `azm.border` | `#E5E1DA` | Board light grey | Card and row borders, dividers on light |
| `azm.track` | `#E5E1DA` | Board light grey | Progress track on light |
| `azm.action` | `#AA522E` | Derived from the board orange (D-031) | Primary-button fill (both modes); orange text and glyphs on **light** surfaces |
| `azm.brandOrange` | `#D8764D` | Board orange | **Graphics only**: rings, progress fills and marks on navy. Never text, never behind a label, never a graphic on cream. |
| `azm.actionOnDark` | `#F0A07A` | Derived from the board orange (D-031) | Orange text and glyphs on **navy**; dark-mode `primary` |
| `azm.danger` | `#C62828` | Derived (D-031); replaces v1 `#EF4444` (Figma `4:22`, 3.31:1 on cream) | Destructive actions, error text and icons on light |
| `azm.dangerOnDark` | `#F28B82` | Derived (D-031); replaces v1 `#F24752` (3.82:1 on navy) | Error text and icons on navy |
| `azm.dangerTint` | `#FFEDF0` | v1, from Figma node `18:48` | Icon tile behind a destructive row |
| `azm.disabled` | `#C2C2C2` | v1, **unresolved** (no disabled state drawn) | Disabled fill |

v1 tokens with no v2 use: `azm.tag #F3F3F0`, `azm.borderOption #DEE3ED`. They were never in Flutter. The v1 blue-grey drift (`#EDF0F5`, `#3D475C` and others) is retired with v1.

### Orange

The board orange `#D8764D` is the identity's signature, but it fails WCAG AA as text or under a label: white on it is 3.17:1, and it measures 2.79:1 on cream (audit 2026-10-16 §3.3). It is therefore split into three tokens:

- `azm.brandOrange` `#D8764D`: graphics on navy only (4.36:1 on `azm.ink`, above the 3:1 non-text minimum).
- `azm.action` `#AA522E`: the button fill and orange text on light. The audit suggested `#B85A33`, which passes for white (4.62:1) but not for cream (4.06:1 either way round), and both the cream page and the cream button label need it. `#AA522E` keeps the board hue and gives 4.67:1 with cream and 5.31:1 with white. On navy it measures about 2.5:1, so it is never text there.
- `azm.actionOnDark` `#F0A07A`: orange text and glyphs on navy (6.60:1 on `azm.ink`, 4.79:1 on `azm.inkControl`).

Errors were drawn in the red v1 `action`. Now that the action is orange, errors use `azm.danger`/`azm.dangerOnDark` again.

### Dark mode

D-031: dark mode is navy, not black. The ladder is `azm.ink` (background) → `azm.inkElevated` (cards) → `azm.inkControl` (controls, borders, tracks). Text is `azm.surface`, secondary text `azm.mutedOnDark`, the accent `azm.actionOnDark`. The workout player keeps its full-bleed dark treatment in both modes; it is now navy. In `AzmSurfaces` (`azm_surfaces.dart`) the theme-aware roles resolve per brightness. `accent` is the deep orange on light and the light orange on navy.

### Usage rules

- Orange is an action and state colour, not a long-text colour (v0 rule kept).
- Error and success never rely on colour alone: an icon and text go with them (v0 rule kept).
- Text on `azm.action` is `azm.surface` (cream).
- `azm.action` as text or a glyph belongs on light surfaces only. On navy, use `azm.actionOnDark`. In theme-aware code, use `AzmSurfaces.accent`.
- `azm.brandOrange` is never text and never a graphic on cream.

### Contrast pairs (tested)

`frontend/test/app/theme/azm_contrast_test.dart` parses this table. It fails if a pair is below its minimum, if a printed ratio differs from the computed WCAG 2.x ratio by more than 0.01, or if a token name is unknown. The minimum is 4.5 for text and 3 for large text and graphics (WCAG 1.4.3 / 1.4.11). Add a row before using a new pair.

| Text or graphic | Background | Min | Ratio | Use |
|---|---|---:|---:|---|
| `azm.charcoal` | `azm.surface` | 4.5 | 13.09 | body text on the cream background |
| `azm.charcoal` | `azm.card` | 4.5 | 14.87 | body text on a white card |
| `azm.ink` | `azm.surface` | 4.5 | 12.18 | navy headings and labels on cream |
| `azm.ink` | `azm.card` | 4.5 | 13.85 | navy headings and labels on a white card |
| `azm.ink` | `azm.surfaceVariant` | 4.5 | 12.18 | selected chip/option label on its fill |
| `azm.muted` | `azm.surface` | 4.5 | 4.69 | secondary copy on cream |
| `azm.muted` | `azm.card` | 4.5 | 5.33 | secondary copy on a white card |
| `azm.muted` | `azm.surfaceVariant` | 4.5 | 4.69 | secondary copy on an icon tile or selected option |
| `azm.action` | `azm.surface` | 4.5 | 4.67 | orange text and glyphs on cream |
| `azm.action` | `azm.card` | 4.5 | 5.31 | orange text and glyphs on a white card |
| `azm.surface` | `azm.action` | 4.5 | 4.67 | cream button label on the deep-orange fill |
| `azm.card` | `azm.action` | 4.5 | 5.31 | white label on the deep-orange fill |
| `azm.danger` | `azm.surface` | 4.5 | 4.95 | error text and icons on cream |
| `azm.danger` | `azm.card` | 4.5 | 5.62 | error text and icons on a white card |
| `azm.danger` | `azm.dangerTint` | 4.5 | 4.99 | destructive glyph on its tile |
| `azm.card` | `azm.danger` | 4.5 | 5.62 | white label on a destructive fill (`onError`) |
| `azm.surface` | `azm.ink` | 4.5 | 12.18 | cream text on navy (player, launch, dark mode) |
| `azm.surface` | `azm.inkElevated` | 4.5 | 10.65 | cream text on a raised navy card |
| `azm.surface` | `azm.inkControl` | 4.5 | 8.83 | cream label on a navy control |
| `azm.mutedOnDark` | `azm.ink` | 4.5 | 6.95 | secondary copy on navy |
| `azm.mutedOnDark` | `azm.inkElevated` | 4.5 | 6.07 | secondary copy on a raised navy card |
| `azm.mutedOnDark` | `azm.inkControl` | 4.5 | 5.04 | secondary copy on a navy control |
| `azm.actionOnDark` | `azm.ink` | 4.5 | 6.60 | orange text and glyphs on navy (3-2-1 digit, launch title) |
| `azm.actionOnDark` | `azm.inkElevated` | 4.5 | 5.77 | orange text on a raised navy card (dark-mode accent) |
| `azm.actionOnDark` | `azm.inkControl` | 4.5 | 4.79 | orange label on a navy control ("end workout") |
| `azm.ink` | `azm.actionOnDark` | 4.5 | 6.60 | navy label on a light-orange fill (dark `onPrimary`) |
| `azm.dangerOnDark` | `azm.ink` | 4.5 | 5.80 | error text and icons on navy |
| `azm.dangerOnDark` | `azm.inkElevated` | 4.5 | 5.07 | error text on a raised navy card |
| `azm.ink` | `azm.dangerOnDark` | 4.5 | 5.80 | navy label on the dark error fill (dark `onError`) |
| `azm.brandOrange` | `azm.ink` | 3.0 | 4.36 | graphic only: paused ring, launch spinner on navy |
| `azm.brandOrange` | `azm.inkElevated` | 3.0 | 3.82 | graphic only: ring edge on a raised navy well |
| `azm.brandOrange` | `azm.inkControl` | 3.0 | 3.16 | graphic only: player progress fill on its navy track |
| `azm.action` | `azm.track` | 3.0 | 4.07 | graphic only: progress fill on the light track |

Pairs that fail and are therefore forbidden: `azm.brandOrange` on `azm.surface` (2.79), white or cream on `azm.brandOrange` (3.17/2.79), `azm.action` on any navy (about 2.5), `azm.muted` on `azm.track`/`azm.border` (4.09), and `azm.muted` on any navy.

## Typography

| Role | Family | Weights bundled | Source |
|---|---|---|---|
| Arabic UI, all roles | Tajawal | Light 300, Regular 400, Medium 500, Bold 700 (600 maps to Bold: Tajawal has no SemiBold) | Board "الخطوط": "Tajawal — للنصوص العربية", 300/400/600/700. D-031. Replaces v1 Cairo. |
| English UI, all roles | Inter | Variable (declared 400/600/700) | Board "Inter — للنصوص الإنجليزية", 400/500/600/700. Bundled since SD2. |
| Figures: timers, counters, stats (`display*`) | Inter, tabular figures | as above | D-031: Tajawal has no `tnum` feature, so a running timer in Tajawal changes width every second (audit §3.2). Inter in both scripts. |

- Files: `frontend/assets/fonts/Tajawal-{Light,Regular,Medium,Bold}.ttf` (Google Fonts repository `ofl/tajawal`, version 1.700, © Boutros International) with `Tajawal-OFL.txt`; `Inter-Variable.ttf` with `Inter-OFL.txt`. Cairo is removed. Runtime download (`google_fonts`) stays forbidden, so the prototype's `GoogleFonts.tajawalTextTheme` is not ported.
- The **primary** family follows the active locale: `AzmTheme.light()`/`dark()` build the Arabic theme, and `AzmScriptTheme` (installed as `MaterialApp.builder`) applies the family of the locale `MaterialApp` resolved. The Arabic theme has **no `fontFamilyFallback`**. v1 named Inter first and drew Arabic through a Cairo fallback, so Arabic took Inter's line metrics. The English theme lists Tajawal as a glyph fallback only for the few Arabic words an English screen shows (the «العربية» endonym).

### Scale (in `ThemeData.textTheme`)

D-031 collapses v1's fourteen sizes (10–64) into eight steps. Arabic secondary text never goes below 13, because the hamza in «مبتدئ» disappeared at 10–11 (audit §3.2, DEF-16). The `AzmTokens.textSize*` names stay because `azm_theme.dart` builds the roles from them. Since DS2, screens use the roles (`Theme.of(context).textTheme.*`), never a `TextStyle(fontSize: …)`; `frontend/test/core/ui/azm_components_test.dart` fails if one appears in `core/ui/` or a feature's `presentation/`.

| Step | Theme roles | Weight | Line height | `AzmTokens` names |
|---:|---|---|---:|---|
| 64 | `displayLarge` (Inter, tabular) | 700 | 1.1 | `textSizeDisplay` |
| 28 | `displayMedium` (Inter, tabular), `headlineLarge`, `headlineMedium` | 700 | 1.3 | `textSizeH1` (was 30), `textSizeH2` |
| 24 | `displaySmall` (Inter, tabular), `headlineSmall` | 700 | 1.3 | `textSizeH3` |
| 20 | `titleLarge` (app-bar title) | 700 | 1.35 | `textSizeH4` |
| 18 | `titleMedium` | 600 | 1.4 | `textSizeOption` |
| 16 | `titleSmall` (600), `bodyLarge` (400) | 600/400 | 1.4/1.5 | `textSizeBody`, `textSizeButton` (was 17), `textSizeRowTitle` (was 15) |
| 14 | `bodyMedium` (400, the default text), `labelLarge` (700, buttons) | 400/700 | 1.45/1.4 | `textSizeLabel` |
| 13 | `bodySmall` (400), `labelMedium` (600), `labelSmall` (500) | 400–600 | 1.45/1.4 | `textSizeCaption`, `textSizeNavLabel` (was 12), `textSizeTag` (was 11), `textSizeHelper` (was 10) |

- Letter spacing is 0 for every role (Arabic must not be tracked).
- Arabic body text at 200 % scaling must not break primary actions (v0 rule kept).
- `frontend/test/app/theme/azm_typography_test.dart` checks that every role is one of the eight steps, that Arabic roles are Tajawal with no fallback, that figures are Inter with tabular digits, and that the builder swaps the family with the locale.

#### Choosing a role (DS2)

The size picks the step; within a step, the weight picks the role nearest to it (a tie goes to the heavier role). A screen overrides the weight only when the nearest role is two or more steps away (a 400 label at 18) or when the weight is a state signal (a selected option is 700, an unselected one 500). Colour is the only other override: muted, accent, error, or a fixed navy-surface colour. A role carries `onSurface`, so a label inside a widget that colours its own text (a Material 3 chip) takes `role.withoutColor` (`core/ui/azm_text.dart`).

| Was | Role |
|---|---|
| `textSizeDisplay` (Inter, tabular) | `displayLarge` |
| `textSizeH1` / `textSizeH2` bold | `headlineLarge` / `headlineMedium` |
| `textSizeH3` bold | `headlineSmall` |
| `textSizeH4` bold | `titleLarge` |
| `textSizeOption` | `titleMedium` |
| `textSizeBody`, `textSizeButton`, `textSizeRowTitle`, 600–700 | `titleSmall` |
| `textSizeLabel` 400; `textSizeHelper + 1` | `bodyMedium` |
| `textSizeLabel` 600–700; `textSizeHelper + 2` | `labelLarge` |
| `textSizeCaption`/`Tag` 400 | `bodySmall` |
| `textSizeCaption`/`Tag` 600–700 | `labelMedium` |

The roles also fix the line height; before DS2 a hand-sized style inherited `bodyMedium`'s 1.45. Headings therefore sit a little tighter (1.3–1.4) and the player's figures at 1.1. `textSizeHelper + 2` (15 after D-031, v1's 12) was off the scale and became 14 like the other facts lines. The Home monogram's literal 30 became `headlineLarge` (28). The player's 3-2-1 digit keeps its computed size as a `copyWith` on `displayLarge`.

## Spacing

| Token | px | Source |
|---|---:|---|
| `space.1` | 4 | from Figma node `4:35` |
| `space.2` | 8 | `4:38` |
| `space.3` | 12 | `4:41` |
| `space.4` | 16 | `4:44` |
| `space.6` | 24 | `4:47` |
| `space.8` | 32 | `4:50` |
| `space.12` | 48 | `4:53` |
| `space.16` | 64 | `4:56` |

Layout values read from screens (all inside the scale except where noted):

| Use | Value | Source |
|---|---|---|
| Screen horizontal padding | 20 | `18:2`, `16:2`, `9:14`, `14:23` |
| Screen horizontal padding, onboarding | 24 | `7:16` |
| Screen top/bottom padding | 18/22 | `18:2`, `16:2`; onboarding 32/28 (`7:16`); player 28/24 (`9:14`) |
| Vertical gap between blocks | 18 | `18:2`, `16:2`; onboarding 24 (`7:16`) |
| Card padding | 16 | `18:6`, `14:59`; 18 (`16:9`), 20 (`6:21`) |
| Row padding | 12–14 | `16:36`, `18:19` |
| Gap between list rows | 10 | `18:18`, `16:35` |
| Chip gap | 12 | `6:11` |
| Button padding | 28×16 (component `6:6`), 24×16 (screen `7:28`) | |
| Content width | 350 (390 − 2×20) or 342 (390 − 2×24) | every mobile frame |

18, 20 and 22 are outside the 4-based scale; treat them as **from Figma but off-scale**, and let the polish session map them to 16/24 only with the designer's agreement.

## Radii

| Token | px | Source | Use |
|---|---:|---|---|
| `radius.pill` | 999 | `6:12` chips, `6:28` progress bar, `16:10` pill | chips, pills, progress bars |
| `radius.control` | 14 | `18:20` icon tile, `16:14` CTA, `94:2` shortcut | icon tiles, small CTAs |
| `radius.card.inner` | 16 | `6:25` card CTA, `9:23` player controls, `16:19` area icon | controls inside cards |
| `radius.button` | 18 | `6:6`, `6:8`, `7:28`, `14:35` | buttons, option cards (`7:21`), search field (`16:6`), list cards (`16:36`) |
| `radius.row` | 17 | `18:19` | setting rows (treat as 18) |
| `radius.card` | 22 | `18:6` account card, `65:71` workout row, `44:15` inset nav | cards and rows |
| `radius.card.large` | 24 | `6:21` workout card, `6:31` bottom nav, `65:16` weekly goal, `16:9` featured, `4:59` | hero cards, bottom navigation |
| `radius.media` | 28 | `9:18` player media well | media wells |
| `radius.screen` | 32 | `18:2`, `16:2`, `14:23` frame corners | device frame only, not a UI token |
| `radius.track` | 5 | `65:19` (10 px track) | thin progress track |
| `radius.tag` | 11 | `65:76` (22 px tag) | small tag pill |

v0 workout-card radius 30 and metric-card radius 18 came from the brand board; the app values are now 24 and 22 from the screens. Monogram tile 28 stays a brand cue.

## Elevation

- No node in the file carries a drop shadow, blur or layer effect; every card is flat with a 1 px `#DCE3E8`/`#DEE3ED` border on light (`65:16`, `7:21`) and no border on dark (`9:18`). **From Figma: flat.** Shadow values for pressed or floating states are **unresolved**.
- Selected option state: 2 px `azm.action` border and `azm.surfaceVariant` fill (`7:23`).
- Pause ring: 8 px `azm.action` border on a 180 px circle (`14:31`).

## Components

The geometry below is v1 (Figma). Its colour names are v1 Figma variables and read through D-031 as follows: `Brand/Accent` is `azm.action` (`azm.actionOnDark` for text on navy, `azm.brandOrange` for rings and fills on navy), `Brand/Primary` is `azm.ink` (navy), `Text/Inverse` is `azm.surface` (cream), and `Surface/Card` is `azm.card`. The v1 blue-greys mentioned below are retired. Cairo in these specs is Tajawal.

### Button/Primary (`6:6`)

- Fill `Brand/Accent`, label Cairo Bold 17 `Text/Inverse`, radius 18, padding 28×16, height 56–58 when full width (`7:28`, `14:35`), minimum touch target 44 (component description; Flutter keeps 48).
- Full-width variant spans the content width (342/350).

### Button/Secondary (`6:8`)

- Fill `Surface/Card`, label Cairo Bold 17 `Brand/Accent`, radius 18, same padding; on dark the fill is `azm.inkControl` with a white label (`9:23`) or `#131F32` (`14:38`, unresolved blue-grey).
- Text-only tertiary variant appears on screens as a red 13–15 px label (`18:17`, `65:37`); see the contrast note.

### Chip (`6:12`, `6:14`, `6:16`, `6:18`)

- Pill radius 999, padding 16×10, label 14.
- Selected: `Brand/Accent` fill, Cairo Bold `Text/Inverse` (`6:12`).
- Unselected: `#EDF0F5` fill and `#3D475C` label on the board (blue-grey, unresolved); screens use `azm.surfaceVariant` with `azm.ink` text (`65:63`). Flutter uses the screen values.
- Component descriptions list difficulty, equipment, duration and no-jump chips; the app has difficulty, muscle and equipment chips (duration and no-jump have no data).

### Option card (onboarding, `7:21`/`7:23`)

- Width 342, height 72, radius 18, padding 20×18, label Cairo 18.
- Unselected: `Surface/Card` fill, 1 px `#DEE3ED` border, Regular weight.
- Selected: `azm.surfaceVariant` fill, 2 px `Brand/Accent` border, Bold weight.
- Two-line variant with a 24 px title and helper (`80:28`).

### Card/Workout (`6:21`)

- Fill `Brand/Primary`, radius 24, padding 20, vertical gap 14, width 420 on the board and 350 on screens (`16:9`).
- Label Cairo Bold 13 `Brand/Accent`; title Cairo Bold 28 `Text/Inverse` (24 on screens `16:12`); meta Cairo Regular 15 `#B8C2D1` (unresolved blue-grey; screens use `azm.mutedOnDark` 12–13).
- CTA: `Brand/Accent` fill, radius 16, padding 24×14, label Cairo Bold 16 (`6:25`); on screens 150×42 radius 14 label 14 (`16:14`).

### Workout row (`65:71`, `16:36`)

- Fill `Surface/Card`, 1 px `azm.border`, radius 22 (`65:71`) or 18 (`16:36`), height 84–92, padding 12–14.
- Leading 56–72 px thumbnail with radius 16 in `azm.surfaceVariant`; title Cairo SemiBold 18 (or Bold 16); meta Cairo Regular 13 `azm.muted`; optional tag pill 22 px high `azm.tag`, Cairo SemiBold 11.
- The only exported screen asset is the workout-row icon `65:72` (SVG, 56×56).

### Setting row (`18:19`)

- Fill `Surface/Card`, radius 17, height 76, padding 14; 44 px icon tile radius 14 `azm.surfaceVariant` with a `Brand/Accent` glyph; title Cairo Bold 15, helper Cairo Regular 10 `azm.muted`; trailing chevron `azm.muted` 20; a 52×30 toggle with a 24 px knob (`18:92`).

### Progress/Bar (`6:28`)

- Height 14, radius 999, track `#E0E5F0` (blue-grey, unresolved), fill `Brand/Accent`.
- Screens use 10 px (`65:19`) and 12 px (`14:62`) with track `azm.track #E5E5E2`. Flutter uses 10 px inside cards and 14 px standalone, track `azm.track`.

### Weekly goal card (`65:16`)

- `Surface/Card`, 1 px `azm.border`, radius 24, padding 16–18; title Cairo Bold 20, counter `3 / 4` Cairo Bold 20 `Brand/Accent`; 10 px progress; seven 36 px day circles radius 18 (`azm.ink` fill with white 13 px label when done, `azm.surface` fill with `azm.muted` label otherwise); helper 13 `azm.muted`.

### Navigation/Bottom (`6:31`)

- Four destinations in this order in RTL: تدريبي، اكتشف، تقارير، الإعدادات (component description; screen `65:177` and `44:15` agree).
- `Surface/Card` fill, radius 24, height 82, padding 24 horizontal, 14 top, 18 bottom; each item a 16 px glyph over a 12 px Cairo label with 4 px gap.
- Active: `Brand/Accent` glyph and Bold label; inactive: `#8C94A3` on the board (unresolved), `azm.muted` label with `azm.mutedOnDark` glyph on screens (`44:17`).
- Screen variants: full-width 72 px (`65:177`) and inset 350×72 radius 22 (`44:15`). Flutter uses the full-width variant inside the safe area.
- The glyphs are placeholder characters (●, ◇, ▥, ○); real icons are **unresolved** and must be exported from Figma or chosen from Material with the designer.

### Player controls (`9:22`, `14:37`)

- Dark background `azm.ink`; media well 350×360 radius 28 `azm.inkElevated`.
- Control buttons: radius 16, padding 16×12, label Cairo Bold 14; primary `Brand/Accent`, secondary `azm.inkControl`.
- Header: step counter `2 / 11` Cairo Bold 14 `azm.mutedOnDark` and phase label in `Brand/Accent`.
- Rest actions (`9:37`): two 54 px buttons, radius 16.

### State screen (`20:2` family)

- 128 px icon tile, title Cairo Bold 24, body 13–16 `azm.muted`, two stacked full-width buttons (primary then secondary), close glyph top corner.

### Shared components in Flutter (DS2)

`frontend/lib/core/ui/` holds the components that features repeat. Each one reads the theme roles and `AzmSurfaces`, so it follows the brightness and the script. Each interactive one is at least 48 dp and carries semantics. `azm_components_test.dart` checks text contrast, tap targets and labels in light and dark, Arabic and English.

| Component | File | Replaces | Semantics |
|---|---|---|---|
| `AzmPrimaryButton`, `AzmSecondaryButton` | `azm_buttons.dart` | `_PrimaryButton` (programs, 56 px via `azmProminentButtonHeight`), the state view's stacked buttons | the Material button's own; `minHeight` is a floor, so 200 % text grows the button |
| `AzmCard` | `azm_card.dart` | thirteen `Container`s with the card/cardBorder decoration (Home, Progress, Programs, Account, workout preview) | one container node |
| `AzmListRow` | `azm_list_row.dart` | `SettingsRow` (Settings hub, About, Privacy) | a button when it opens something |
| `AzmPill` (`muted`, `cream`) | `azm_pill.dart` | `ProgramTag`, the preview's `_HeroPill` | one container node |
| `AzmStatTile` | `azm_stat_tile.dart` | Progress `_StatTile`, summary `_SummaryStatTile` (identical) | figure and label merged |
| `showAzmBottomSheet`, `AzmBottomSheetScaffold` | `azm_bottom_sheet.dart` | the Settings legal sheet and the player's instructions sheet | title is a header |

Tappable cards that navigate (Home programme cards, the exercise and programme catalog cards, the schedule days) keep their own `Material` + `InkWell`: their radii differ (15–26) and moving them would redesign them. The nav bar and the timer ring are not components yet; the nav bar lives in `app/router/`, outside DS2's paths, and the ring belongs to the DS3 player.

## Motion

- From Figma: nothing. Prototype links exist on page `2:13` but carry no duration or easing. **Unresolved.**
- v0 direction kept: short and functional (countdown, work/rest transition, completion), Reduce Motion respected, no decorative motion during a workout.

## Iconography

- **Unresolved.** Every icon in the frames is a typed glyph in Cairo or Inter (⌕, ◷, ◉, ←, ‹, ×, ⋮, ✓, !). No icon set or exported icon assets exist apart from `65:72`. The polish session uses Material icons with the designer's sign-off and never redraws the logo.

## Mapping to the Flutter theme

`frontend/lib/app/theme/azm_tokens.dart` (S05) carries ink, surface, action, border, muted, disabled, three radii, five spacing steps and a 48 px tap target. The polish session should: rename nothing, add `card`, `danger`, `mutedOnDark`, `surfaceVariant`, `track`, `inkElevated`, `inkControl` and `dangerTint`; replace `border` with `#DCE3E8`; add spacing 12, 48 and 64; add radii 14, 16, 18, 22, 24 and the pill; bundle Cairo and Inter; add the type scale above. It must not add a value that has no node or `unresolved` marker here.

**Done by SD2 (2026-09-07):** every field above is added to `azm_tokens.dart` with its node cited in the source comment (nothing renamed); `border` now reads `#DCE3E8`; Cairo and Inter are bundled as OFL variable fonts under `frontend/assets/fonts/` (`Cairo-Variable.ttf`, `Inter-Variable.ttf`, one weight axis each, referenced three times in `pubspec.yaml` at 400/600/700 per Flutter's variable-font convention) with their licences committed alongside. The type-scale sizes are **not** pushed into the shared `ThemeData.textTheme`: an early attempt to do so measurably pushed interactive controls in the still-unrestyled S13/S15 workout player off a fixed test viewport, because `ThemeData` is process-wide and SD2 does not own that screen. The sizes are cited as `AzmTokens.textSize*` constants and applied only inline, by the screens SD2 restyles (launch, the shared state view); SD3 can fold them into `ThemeData` once it re-measures every remaining consumer. `FilledButton` (Button/Primary, `6:6`) is the one exception applied through the shared theme, since it is a pure component with no per-screen ownership and its existing colours already matched the spec, only its radius changed (12 → `radiusButton` 18).

**Done by SD3 (2026-09-07):** Home (TRN-01), the program catalog/detail/schedule (TRN-03/TRN-04), the exercise catalog (DSC-01/02/03/05) and the workout preview (WKO-01/02) apply the existing `AzmTokens.textSize*`/radii/colour fields inline, the same "cite, don't push into `ThemeData`" rule SD2 set — SD3 did **not** re-measure the still-unrestyled workout player/summary (out of scope this session, see the SD3 handoff) or fold the scale into the shared theme; that stays open for whichever session restyles the player next. No field was added, renamed or given a new source citation: `azm_tokens.dart` and `azm_theme.dart` are unchanged by SD3 (both frozen for this session by SD2a's "must not touch" list). The exercise-detail screen (WKO-05) was left at its S05/S10 Material-theme sizes rather than the explicit scale: an attempt to size its title and four section headers from `AzmTokens.textSize*` added enough height that `exercise_screens_test.dart`'s "detail is localized RTL…" test's final scrolled-to assertion started intermittently failing (the widget it re-checks fell outside the test `ListView`'s render cache once the list was a little longer).

**Closed by SD3b (2026-09-07):** the WKO-05 gap above is not a design trade-off, only a test-authoring one — a `ListView`/`Sliver` only keeps elements "onstage" (findable by `find.text`/`tester.element`) near the current scroll position, so any assertion that scrolls forward and then re-locates an earlier widget needs to scroll back to it first. The title and every section header (`catalogInstructions`, `catalogCoachingCues`, `catalogMuscles`, `catalogEquipment`, `catalogAlternatives`) now cite `AzmTokens.textSizeH2`/`textSizeH4` like every other SD3 screen; the test's final assertion scrolls back to the title (`scrollTo(tester, find.text(name), listKey: 'exercise-detail')`) before re-checking it instead of assuming it is still cached. The same "onstage" constraint, once understood, is what SD3b's own player/summary tests needed `scrollUntilVisible` for (see the SD3b handoff) — not a coincidence, the workout player restyle hit the identical Flutter testing gotcha at a larger scale.

**Done by DS1 (2026-10-18, D-031):** `azm_tokens.dart` carries the v2 values above under the v1 names (no screen reads a renamed field) plus five new fields: `brandOrange`, `actionOnDark`, `charcoal`, `dangerOnDark` and `arabicFamily` (Cairo's `arabicDisplayFamily` is removed). `azm_theme.dart` builds the navy dark mode and moves the eight-step scale into `ThemeData.textTheme`, with Tajawal as the primary family of the Arabic theme and no fallback. `AzmScriptTheme`, installed as `MaterialApp.builder` in `app.dart`, applies the family of the resolved locale. `AzmSurfaces` gains `accent`. The Tajawal files and licence are bundled and Cairo is removed. Feature code changed only where a fixed colour or family broke under the new values: the navy launch screen and the player (orange text on navy → `actionOnDark`, rings and progress on navy → `brandOrange`, timer and stepper digits → Inter), the shell's selected nav glyph (→ `AzmSurfaces.accent`), and the Home monogram (a fixed Inter has no Arabic glyph). **Dark-mode accent (DS1, at the coordinator's review):** the 28 theme-aware call sites that drew `AzmTokens.action` as text, a glyph, a selection border or a progress fill now draw `AzmSurfaces.accent`; on navy that is `actionOnDark`, 4.79:1 or better. Twelve lines now draw `colorScheme.error` (`danger`/`dangerOnDark`): the ten error and block icons and error texts that also used `action`, plus two that were pinned to the light-only `danger`, the state view's danger tone and the "abandoned" history label (4.80:1 on v1's dark card, 2.15:1 after D-031's red, 5.07:1 now). Light mode renders identically. Four `action` fills that carry a cream label stay `action`, because a light-orange fill would fail behind cream: the selected catalog chip, the account avatar, the progress calendar's today cell and the completion badge. `azm_contrast_test.dart` asserts the accent and error roles on every surface in both brightnesses. **Left for DS2:** moving every per-screen `TextStyle(fontSize: AzmTokens.textSize*)` onto theme roles (about 114 sites); see `docs/handoffs/DS1-identity-tokens.md`.

**Done by DS2 (2026-10-18):** all 114 per-screen `TextStyle(fontSize: …)` sites in the feature screens now use the theme roles (see "Choosing a role"), and the repeated patterns are the `core/ui/` components above. The golden harness loads every font in the test bundle's `FontManifest.json`, `MaterialIcons` included, so goldens draw real icons instead of tofu boxes. No token value changed.
