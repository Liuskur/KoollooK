# Releasing KoollooK units (KDE Store)

Reasoning and durable approaches behind these rules:
`docs/TECHNICAL-APPROACHES.md`.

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
      BugReportUrl, Copyright, `X-Plasma-API-Minimum-Version` for
      plasmoids (enforced by `tests/test_metadata_contract.py`)
- [ ] Screenshots (no personal files), changelog entry, support link
      to GitHub issues
- [ ] License split visible: widgets MIT, Plasma style
      LGPL-2.1-or-later (Stone-derived), title-bar SVGs GPL-3.0
- [ ] Look-and-feel declares its pieces; pieces also install alone
- [ ] Updates: KDE Store version bump per unit; `bash update.sh`
      remains the git/suite update path. Checksums in SHA256SUMS;
      store downloads are not signed by us — publish sums with release.

## Updating while Plasma is running

Get New Widgets / Discover replace a plasmoid's files on disk while
plasmashell keeps running. The running shell does not see the new
package the way a fresh start does:

- Plasma caches the package folder listing. A widget instance created
  (or a popup first opened) after the update reads the new `main.qml`,
  but an import of a file that did not exist in the previously
  installed release fails until Plasma restarts — the widget shows an
  error instead of loading. Users may also skip releases, so "new"
  means missing from any earlier release, not just the last one.
- A widget that already existed keeps the old list of config entries
  until restart, so a newly added `cfg_*` value can read as
  `undefined` in the running shell.

Rules that follow, for every plasmoid:

- `main.qml` and the full representation may only import or load
  files that every earlier release of that plasmoid already had.
  Settings/config pages are exempt: each config dialog gets a fresh
  QML engine, which sees the new files.
- If a release genuinely needs a new file in the running widget,
  either inline that code into an existing file for one release, or
  load it through a `Loader` whose failure shows a placeholder asking
  the user to restart Plasma — never Plasma's generic error box.
- Read new config entries defensively, as possibly undefined
  (e.g. `Plasmoid.configuration.newThing || defaultValue`; mind
  legitimate `false`/`0`, where an explicit `=== undefined` check is
  the honest form).
- Never rename, remove, or change the meaning of a kcfg entry:
  stored user settings are keyed by entry name. Add a new entry and
  leave the old one readable.
- Every new entry's default reproduces the previous behaviour, so an
  update changes nothing until the user touches the setting.
- Any change to a shipped plasmoid — metadata included — bumps its
  `Version`. KPackage only replaces installed files when the new
  `Version` is strictly higher; without a bump an update can report
  success while the old files stay.

The installers guard the mirror-image case: `scripts/install.sh`,
`update.sh` and the release-bundle installer refuse to put an older
plasmoid over a newer installed one (`scripts/check-downgrade.sh`),
because `kpackagetool6 --upgrade` itself never compares versions.

## KDE Store entry discipline

- Exactly one downloadable file per store entry. With two files, an
  update can install the older file again while recording the new
  version. Replace the file; never add a second one.
- Set the version in both places: on the store entry and on the file
  itself, matching `Version` in the package's `metadata.json`.
- Order matters: land the release on `main` and tag it before
  uploading to the store, so anyone the store sends to the repo
  (update instructions, issue link) finds that version already there.
- After saving, read the entry back through the OCS API
  (`https://api.kde-look.org/ocs/v1/content/data/<entry-id>`) and
  check the version, the changed date, the changelog text, and that
  exactly one download is listed at the new version.
- Keep each entry's description as a source file in this repo, next
  to the unit it describes, and paste from there. The store renders
  descriptions as plain text: line breaks are preserved, Markdown is
  not rendered, and `&&` in a command shows up escaped — write one
  paragraph per line and split commands accordingly.
- Fill the entry's changelog for every version; for store-first
  updaters it is the only change list they see before restarting
  Plasma.

## Tested-on disclosure

Every release states, in its notes and store text, what it was
actually run on (distro, Plasma/Qt versions, Wayland/X11, scaling)
and what was not tried. A minimum-version claim in metadata is not a
tested-on claim; do not let the two blur.

Runtime load test before a release, on a Plasma 6 machine:

```bash
bash tests/nested_plasma_load.sh            # all 9 plasmoids
bash tests/nested_plasma_load.sh --only com.koollook.digitalclock
bash tests/nested_plasma_load.sh --dry-run  # plan + preflight only
```

It runs a hidden nested Plasma session (private home/D-Bus, KWin
virtual backend), installs each plasmoid there, adds it to a desktop,
opens its config dialog, and fails on QML errors/warnings naming a
`com.koollook` plasmoid. Screenshots and logs land in the printed
output directory. See TESTERS.md.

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
