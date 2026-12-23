# KoollooK Digital Clock (`com.koollook.digitalclock`)

Stock-parity KDE Plasma 6.8+ digital clock plus the unique KoollooK
mask: hide the clock behind a configurable string (default 🥕),
toggle from the right-click menu ("Hide Clock (KoollooK Mask)"),
edit text and its own font family/size in **Configure → KoollooK**.
Empty string leaves the clock area blank.

Parity with the built-in clock: Days/Months/Years popup with Today
navigation, pin/configure header, Copy to Clipboard formats,
Appearance / Calendar / Time Zones configure pages, Estonian
holidays and moon phase, selected time zones with scroll switching,
locale-following hover text. Theme-susceptible like the built-in:
all colors/fonts from the Plasma/Kirigami theme.

Moved here 2026-12-23 from the standalone
`JuurPorgand/koollook-digital-clock-mask` repo (v1.1.21, working on
Queen Plasma 6.8.4); that repo is superseded. The legacy
patch-overlay mode stayed there — Plasma 6.8 ships the stock clock
compiled, so the clean own plasmoid is the only supported path.
Clock version stays 1.1.21 (its own scheme) until the KoollooK
suite version catches up; suite `VERSION` is unchanged.

## Install / update

```bash
git clone git@github.com:Liuskur/KoollooK.git
cd KoollooK
./scripts/install.sh   # packages + installs all KoollooK widgets
```

Or clock only, from a clone: `./scripts/package.sh` then
`kpackagetool6 -t Plasma/Applet -u dist/com.koollook.digitalclock-1.1.21.plasmoid`.
Update = `git pull` + reinstall; settings survive. Then
right-click panel → Add Widgets → **Digital Clock (KoollooK)** and
remove the stock clock.

## Layout / extendibility

- `contents/ui/main.qml` — widget logic, no platform `Intl` calls.
- `shared/plasma/PlasmaAdapter.qml` — all Plasma/Qt interface
  touchpoints (see its README for Plasma 6.8 notes); vendored to
  `contents/ui/org/koollook/plasma/` by `scripts/sync-shared.sh`.
- `shared/clock/CalendarPopup.qml`, `shared/mask/MaskLabel.qml` —
  reusable components, vendored into `contents/ui/` by sync-shared.
  Edit the shared copies, never the vendored ones.
- Known limits: copy formats are flat right-click actions (no
  submenu API on Plasma 6.8); alternate-calendar setting is stored
  but not rendered yet.

License: MIT, copyright Rait Liiv (see `/LICENSE`).
