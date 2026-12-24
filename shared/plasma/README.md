# shared/plasma — PlasmaAdapter (org.koollook.plasma)

Thin adapter over the Plasma/Qt platform interfaces KoollooK widgets
touch. Widgets call plain functions; when Plasma changes an interface,
fix it here only and every widget keeps working. Vendored into each
receiving plasmoid at `contents/ui/org/koollook/plasma/` by
`scripts/sync-shared.sh` (gitignored there; edit here).

## Plasma 6.8 interface notes (verified on Queen, Plasma 6.8.4)

- Stock applets are **compiled** (`.so` plugins, zstd-compressed Qt
  resources); there is no QML package for the digital clock on disk.
  `org.kde.plasma.private.digitalclock` exports only C++ helpers
  (`ClipboardMenu`, `TimeZoneModel`, …) — **no** `DigitalClock` or
  `CalendarView` QML types. Do not wrap private modules; implement
  own components against public interfaces.
- `PlasmaCore.Action` has **no** `children`/default property: no
  submenus in `Plasmoid.contextualActions`. For grouped items use an
  own themed `QQC2.Menu` (nested `QQC2.Menu` = submenu) opened from
  the compact representation right-click, keeping Hide/Configure in
  it; keep key toggles as contextual actions too for shell-menu
  reachability. Stock clock submenu is private `ClipboardMenu` —
  do not depend on it in official plugins.
- Panel context-menu entries in an own menu: bind to the
  containment's internal actions — `Plasmoid.containment
  .internalAction("add widgets")` (Add or Manage Widgets) and
  `.internalAction("configure")` (PanelView relabels it Show/Hide
  Panel Configuration). Bind text/icon/enabled/visible to the
  QAction for shell wording, locale and locked state, trigger it
  on activation, separate from widget items with a menu separator,
  refresh the action lookup when the menu opens. Intercepting
  right-click for an own QQC2.Menu otherwise loses these shell
  items (Queen-verified need, 2026-12-24).
- With `import QtQuick.Controls as QQC2`, attached objects must be
  qualified: `QQC2.ToolTip.text`, never bare `ToolTip.text`.
- Hover text follows locale: `Intl.DateTimeFormat(Qt.locale().name)`
  (KDE regional formats), zone-aware; panel 12/24h overrides do not
  leak into tooltips.
- Theme-susceptible always: colors/fonts from `Kirigami.Theme` and
  themed controls only, nothing hardcoded (enforced by tests).
- Official-plugin shape: `KPackageStructure: Plasma/Applet`,
  `metadata.json` with `X-Plasma-API-Minimum-Version: 6.8`,
  translations in `contents/locale/<lang>/LC_MESSAGES/
  plasma_applet_<id>.po`, strings via `i18n()`.

## Updating for a new Plasma

1. Check the notes above against the new release (private-module
   exports, Action API, attached objects, compiled vs QML applets).
2. Adjust `PlasmaAdapter.qml` / this file; widget code stays.
3. Run `python3 -m unittest discover -s tests` and
   `python3 scripts/qml_syntax_check.py $(find plasmoids shared -name '*.qml')`.
4. Runtime-verify on a real Plasma session before release.


## Plasma style following

- Panel/compact surfaces: `org.kde.plasma.components` (PlasmaComponents3)
  controls, `Kirigami.Theme.colorSet: Kirigami.Theme.Complementary`,
  `inherit: false`; no explicit text color (inherit panel theme).
- Automatic text: theme font family, `fontSizeMode: Text.Fit` scaling
  to panel height like stock clock; manual config font/size fixed.
- Popup: `org.kde.plasma.extras` Representation wrapper; popup controls
  PlasmaComponents3, colors Kirigami.Theme View set.
- Context menu: PlasmaExtras.Menu (native QMenu, taskmanager/kicker
  pattern), visualParent = compact item, placement from
  Plasmoid.location, openRelative(). QQC2.Menu on Plasma 6.8.4
  (Queen) showed only the first submenu entry and anchored over
  the panel — do not use it for plasmoid context menus. Panel
  entries via containment.internalAction("add widgets"/"configure"),
  always visible with i18n fallback labels. Applet's own config
  dialog: Plasmoid.internalAction("configure").trigger() — Plasma 5
  plasmoid.action("configure") is gone in Plasma 6 and fails
  silently (Queen-verified 2026-12-24).
- Config pages: QQC2/Kirigami (application/System Settings style is
  correct there, stock config pages do the same).

Import it by relative path from the receiving plasmoid's
`contents/ui/main.qml`: `import "org/koollook/plasma"`. A bare
`import org.koollook.plasma` fails on Plasma 6.8 because
`contents/ui` is not on the QML import path (Queen-verified
2026-12-24); the qmldir module name alone does not register it.
