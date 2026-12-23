# Releasing KoollooK units (KDE Store)

Every installable unit ships as its own release package from
`bash scripts/package.sh` into `dist/`, with `SHA256SUMS`.
Suite bundle only with `KOOLLOOK_SUITE=1` (CI artifact is per-unit
packages, no byte triplication).

| Unit | KPackage / store category | Package |
|---|---|---|
| 9 plasmoids `com.koollook.*` | Plasma/Applet, widget category per metadata | `<id>-<version>.plasmoid` |
| Plasma styles KoollooK/Eesti/Liwi | Plasma/Theme, Plasma Themes | `koollook-plasma-style[-eesti\|-liwi]-<ver>.tar.gz` |
| Look-and-feel KoollooK / Light | Plasma/LookAndFeel, Global Themes (Plasma 6) | `koollook-look-and-feel[-light]-<ver>.tar.gz` |
| Window decorations KoollooK / Dotted | Aurorae, Window Decorations | `koollook-window-decoration[-dotted]-<ver>.tar.gz` |
| 5 color schemes | Color Schemes | `koollook-color-<Name>-<ver>.tar.gz` (`.colors` at root) |
| Icon theme | Icon Themes | `koollook-icons-<ver>.tar.gz` |
| Each wallpaper | Wallpapers | `koollook-wallpaper-<Name>-<ver>.tar.gz` |
| SDDM / Plymouth / accessibility STT | manual install (not Get New) | `koollook-{sddm,plymouth,accessibility}-<ver>.tar.zst` |

Package shape: tar.gz root is the unit folder itself
(`<Unit>/metadata.json`), self-contained (vendored `shared/` code
included in plasmoids), LICENSE inside. Install test:
`kpackagetool6 -t Plasma/Applet -i dist/com.koollook.digitalclock-*.plasmoid`,
likewise `Plasma/Theme`, `Plasma/LookAndFeel`; decorations/colors/icons
via System Settings → Colors & Themes → Get New.

## Translations

English source strings, Estonian complete: plasmoid `i18n()` strings in
`contents/locale/et/LC_MESSAGES/plasma_applet_<id>.po` (compiled to
`.mo` by `scripts/build-translations.py` during packaging, check with
`--check`), metadata `Name[et]`/`Description[et]` on every unit.
Contract tests enforce both.

## Store listing checklist (per unit)

- [ ] metadata: Id, Name/Description EN+ET, Authors (Rait Liiv +
      original credits), Website, License, Version, Category, Icon,
      `X-Plasma-API-Minimum-Version` for plasmoids
- [ ] Screenshots (no personal files), changelog entry, support link
      to GitHub issues
- [ ] License split visible: widgets MIT, Plasma style
      LGPL-2.1-or-later (Stone-derived), title-bar SVGs GPL-3.0
- [ ] Look-and-feel declares its pieces; pieces also install alone
- [ ] Updates: KDE Store version bump per unit; `bash update.sh`
      remains the git/suite update path. Checksums in SHA256SUMS;
      store downloads are not signed by us — publish sums with release.

## Repo strategy: monorepo now, split by maturity later

Recommendation: **keep one monorepo for now, one KDE Store listing per
unit.** KDE Store (store.kde.org / OpenDesktop) listings are
per-product regardless of repo layout; nothing in KDE policy requires
repo-per-unit for store distribution. invent.kde.org projects are
per-product too, but that matters if/when a unit is proposed for KDE
itself (then it moves into KDE infrastructure, translations via KDE
i18n, KDE review/CI — a graduation, not a starting point).

Monorepo wins while units share design system: single-source palette,
`shared/` libraries vendored into plasmoids, one CI, one version train,
atomic cross-unit changes (style + clock + decoration). Splitting now
would multiply CI/release/translation plumbing ×20 and make shared
code a versioned dependency problem before any unit has independent
users or cadence.

Split a unit into its own repo when it earns it: independent release
cadence, external contributors, KDE invent proposal, or store listing
needing its own issue tracker. Migration path: `git subtree split`
preserving history, shared code becomes pinned vendored copy or
submodule, monorepo keeps metapackage/suite + design tokens.
Candidates first: digital clock (own version already), STT
(accessibility, helper binary), planisphere.
