# KoollooK theme pack

KoollooK is **Porgand's native theme suite** (Porgand = Estonian
citizen workstation overlay for KDE Plasma 6 / CachyOS). The theme
also installs standalone, without the KoollooK widgets. Brand name is
**KoollooK**; component ids keep the `Koollook` spelling for stability.

The **griffin is Porgand's default icon**, analogous to CachyOS's C:
it is the application-launcher icon (`start-here-kde`), the brand icon
set, and the splash/SDDM/Plymouth mark. Canonical griffin sources are
the 512×512 PNGs in `icons/Koollook/src/` (`griffin-regular`,
`-teal`, `-white`, `-char`, `-light`); installed sizes are
16–256 px plus scalable (embedded PNG — there is no true vector
master yet, and no 512 px installed size). Provenance: see
[CREDITS.md](CREDITS.md).

| Piece | Id | Origin |
|-------|-----|--------|
| Color schemes | `Koollook` (Dark), `KoollookLight`, `KoollookAqua`, `KoollookEesti`, `KoollookLiwi` | Original palettes |
| Plasma style | `Koollook`, `KoollookEesti`, `KoollookLiwi` | Derived from Stone (Dharam Dhurandhar), LGPL-2.1-or-later; Eesti/Liwi variants inherit Koollook assets via FallbackTheme and pin matching colors |
| Icons | `Koollook` | Griffin brand icons, inherits Breeze |
| Global themes | `org.koollook.desktop` (dark), `org.koollook.light.desktop` | Original, MIT |
| Window decoration | `Koollook` (Aurorae) | Based on Willow Dark Alt Shader, GPL-3.0-only |
| Window decoration | `KoollookDotted` (Aurorae) | KDE 2-style dotted bar, GPL-3.0-only |
| Window decoration | `org.koollook.dotted` (QML) | KDE 2-style dotted bar, GPL-3.0-only |
| Window decoration | `org.koollook.kde2` (C++) | Port of Christoph Feck's kdecoration2-kde2, BSD-2-Clause |
| Wallpapers | `Koollook`, `Koollook-Light`, `Koollook-1` … `-7` | Griffin / series, see CREDITS |
| SDDM / Plymouth | `Koollook` / `koollook` | Original, MIT; manual system install |

Full attribution and license notes: [CREDITS.md](CREDITS.md) and the
repository `LICENSE` (included in every tarball).

## Accent

Color roles: **elephant yellow #e7bf7e** is the dark-theme white
substitute — foreground text (config page titles included), symbolic
icons and trash use it (`elephantYellow` in
`shared/appearance/palette.json`). **Griffin-teal #00d3b8** is the
built-in accent for hover only (hover tint, `griffinTeal`; light
selection too); it is not a foreground/icon color. Dark selection
background is **#e8be74** gold, selection text **#154640** dark
teal, selection inactive text elephant yellow, other inactive
text **#808590**. Dark window background is **#1d1d27**, dark button
background **#16162e**. Dark window text is **#fffad4**, dark button text **#fcfcbe**, dark view text **#efebe3**, dark tooltip text elephant yellow. Tooltip text (light) is a
darker yellow, **#cfa14e** (`tooltipYellow`). Light keeps a dark-teal
accent (#00a0a8) for contrast on light surfaces; its dark complementary
(panel) foreground is elephant yellow too. The dotted titlebar's 3-dot
line follows the title text color.

## Install (standalone)

```bash
bash theme/install.sh            # user-local install + apply dark theme
KOOLLOOK_APPLY=0 bash theme/install.sh   # files only, apply nothing
```

Or download `koollook-theme-<version>.tar.zst`, extract, and run
`bash koollook-theme/theme/install.sh`.

Notes:

- Dotted stipple is on the main `Koollook` decoration as well as
  `KoollookDotted`; both need the KoollooK Aurorae engine QML
  installed system-wide (affects all Aurorae themes). The installer
  does it in the same batched pkexec prompt as SDDM/Plymouth
  (`--no-system` opts out; originals backed up as `*.bak-koollook`).
  The QML dotted decoration (`org.koollook.dotted`) needs no system change.
- SDDM and Plymouth are system pieces, not installed user-locally;
  `install.sh` prints the exact manual commands.
- Dependencies (not bundled): Breeze widget style + icon theme,
  breeze_cursors, freedesktop sounds.
- `APPLY_LAYOUT=1` additionally applies the global-theme layout
  (panels/desktop) via lookandfeeltool.

Plasma Style, color scheme and window decoration are one design
system: palette tokens live in `shared/appearance/palette.json`,
`scripts/check-palette.py` enforces scheme/style/look-and-feel/
decoration consistency and WCAG AA contrast. Select style in
System Settings → Colors & Themes → Plasma Style (`Koollook`
follows the active color scheme; `KoollookEesti`/`KoollookLiwi`
pin their matching scheme), decoration in Window Decorations
(`KoollookDotted`, Aurorae — the default decoration applied by
the installer and both look-and-feel packages).

Schemes: **Koollook Dark** / **Koollook Light** (gold/teal pair),
**Aqua** (cream, crimson, gold), **Eesti** (dark; Estonian blue-black-white
tricolor — blue-black depths, white text, Estonian blue accent),
**Liwi** (light; Livonian green-white-purple tricolor — soft green-white
fields, deep green header, purple accent). Apply in System Settings →
Colors. Pair Eesti with accent `#0072CE`, Liwi with accent `#5E2B97`.
