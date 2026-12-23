# KoollooK theme — credits and provenance

KoollooK is Porgand's native theme suite (also installable standalone).
The griffin is Porgand's default icon, analogous to CachyOS's C;
canonical sources are the 512x512 PNGs in `icons/Koollook/src/`
(no true vector master, no 512px installed size yet).
KoollooK is the brand; component ids keep the `Koollook` spelling for
stability. Components derived from other work are rebranded KoollooK
with the original creators credited below. Where provenance is not
evidenced in this repository, it is flagged as **to confirm** rather
than asserted.

| Component | Origin | Original creator | License | KoollooK modifications |
|---|---|---|---|---|
| Color schemes (`color-schemes/`) | Original palettes (Dark, Light, Aqua, Eesti, Liwi) | Tamás Máté (Koollook) | MIT | — |
| Plasma style (`plasma/desktoptheme/Koollook`) | Derived from the Stone Plasma style | Dharam Dhurandhar | LGPL-2.1-or-later | Rebrand, KoollooK colors/icons, Plasma 6 upkeep |
| Icons (`icons/Koollook`) | Griffin brand icons, self-made by the KoollooK author, based on the Livonian Order (Livonian branch of the Teutonic Knights) griffin symbol | Tamás Máté (Koollook) | MIT | Sizes, symbolic variants, launcher icon |
| Wallpapers `Koollook`, `Koollook-Light` | Griffin artwork, self-made, based on the Livonian Order griffin symbol | Tamás Máté (Koollook) | MIT | Dark/light fields, sizes |
| Wallpapers `Koollook-GriffinNight/Sky/Storm/City`, splash art (`splash/`, dark look-and-feel) | Griffin artwork by Rait Liiv (Livonian Order griffin), blended with the Porgand DJ rabbit mascot | Rait Liiv (Porgand) | MIT | Wallpaper/splash packaging |
| Wallpapers `Koollook-1` … `-7` | **Origin not evidenced in repo — provenance to confirm** (no EXIF/credit metadata in files) | To confirm | MIT (claimed, unconfirmed) | Packaging, sizes |
| Global themes + splash (`look-and-feel/`) | Original | Tamás Máté (Koollook) | MIT | — |
| Window decoration `Koollook` (Aurorae) | Based on Willow Dark Alt Shader; **original author not evidenced in repo — to confirm** | To confirm | GPL-3.0-only | Rebrand, dotted stipple, colors |
| Window decoration `KoollookDotted` (Aurorae) | KDE 2-style dotted bar; button SVGs shared with the Willow-derived set above | To confirm (buttons) | GPL-3.0-only | Dotted decoration.svg, stipple |
| Window decoration `org.koollook.dotted` (QML) | KDE 2-style dotted bar; button SVGs shared with the Willow-derived set | To confirm (buttons); QML by KoollooK | GPL-3.0-only | QML decoration, accent-sensitive dots |
| Window decoration `kdecoration-kde2` (C++) | Port of kdecoration2-kde2 to KDecoration3 / Plasma 6 | Christoph Feck | BSD-2-Clause | Plasma 6 port, accent-sensitive stipple |
| Aurorae engine snippets (`kwin-aurorae/`) | KWin Aurorae engine QML | Martin Gräßlin and KDE contributors | GPL-2.0-or-later | Dotted stipple rendering, caption color |
| SDDM theme (`sddm/Koollook`) | Original (griffin artwork: see icons) | Tamás Máté (Koollook) | MIT | — |
| Plymouth theme (`plymouth/koollook`) | Original (griffin artwork: see icons) | Tamás Máté (Koollook) | MIT | — |

Runtime dependencies (not bundled): Breeze widget style and icon
theme (`Inherits=breeze,hicolor`), freedesktop sound theme,
breeze_cursors. These remain under their own licenses (mostly
LGPL/GPL/CC-BY-SA; see KDE).

License texts: see the repository `LICENSE` file, which is included
in every theme tarball. GPL/LGPL full texts are linked there.

Machine-readable provenance: derived components above carry
REUSE-style `.license` sidecars next to the derived files
(`SPDX-FileCopyrightText` + `SPDX-License-Identifier`) — the
Stone-derived Plasma styles, the Willow-derived decoration SVGs
(both Aurorae variants and the QML dotted decoration), the
kdecoration-kde2 port, and the KWin Aurorae engine QML. Unresolved
items stay unresolved in the sidecars too: the Willow original
author and wallpapers `Koollook-1` … `-7` are **to confirm**, not
asserted. Approach and rules: `docs/TECHNICAL-APPROACHES.md` §7.
