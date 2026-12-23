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
  context-menu submenus. Use flat actions labelled with exact text.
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
