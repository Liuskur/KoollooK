# Koollook

Plasma 6 widgets, theme, local accessibility STT, and DJänk animation (window effects + assistant). Former Celestial Sky (Glass) repository.

## Widgets

| Widget | Plugin ID | Version |
|--------|-----------|---------|
| Koollook Planisphere | `com.koollook.planisphere` | 0.7.12 |
| Koollook Calendar | `com.koollook.calendar` | 0.7.11 |
| Koollook Weather | `com.koollook.weather` | 0.7.11 |
| Koollook Muhurta | `com.koollook.muhurta` | 0.7.10 |
| Koollook Hora | `com.koollook.hora` | 0.7.10 |
| Koollook STT Clip | `com.koollook.sttclip` | 0.7.10 |
| Koollook STT | `com.koollook.stt` | 0.7.9 |
| Koollook Wavebar | `com.koollook.audioviz` | 0.7.10 |

| Digital Clock (KoollooK) | `com.koollook.digitalclock` | 1.1.28 |
| DJänk Assistant (KoollooK) | `com.koollook.djankassistant` | 0.2.0 |
`shared/glass` is QML module `org.koollook.glass`. `shared/location` is `org.koollook.location`.
`shared/appearance/ConfigAppearance.qml` is the common Appearance page.
`shared/timekeeping/koollook-time.js` is the Muhurta/Hora engine (browser + QML).

`shared/plasma` is QML module `org.koollook.plasma` (PlasmaAdapter, Plasma 6.8 interface notes). `shared/clock` + `shared/mask` are the digital clock calendar popup and KoollooK mask label.
`scripts/sync-shared.sh` vendors those files into each plasmoid so Store packages stay self-contained.

## DJänk animation

DJänk pops in from a screen edge with no neighbouring output, grabs
windows by the titlebar and drags them off on minimize/close,
delivers notifications/Booth events in a speech bubble, shares
rotating thoughts, and plays his existing 5-second avatar
animations (waking / working-waiting / making-something /
milestone-level-up / idle-connecting / wink) for greeting, busy,
progress, success, Booth and splash states. Opt-in, tool-editable (Glaxnimate/Inkscape/Krita
+ KoollooK timeline editor), one deploy script:

```bash
bash scripts/install-animation-tools.sh --core
bash scripts/djank-animation-deploy.sh edit minimize-drag
bash scripts/djank-animation-deploy.sh install --assistant
```

Full picture: `docs/DJANK-ANIMATION.md`; tool survey:
`docs/ANIMATION-TOOLS.md`. Runtime on Plasma 6.8 unverified until
the Queen/Castle checklist in that doc is run.

## Weather

**KoollooK Weather** uses the same Plasma weather *ions* as **Weather Report** (BBC, NOAA, DWD, wetter.com, Environment Canada), plus Open-Meteo. Type a town in the widget’s Weather page; results look like `Tallinn (BBC Weather)`, the first hit is selected, Apply saves it.

It does **not** read System Settings location, and it does **not** share the saved station with Weather Report — each applet has its own config. Full notes: `plasmoids/com.koollook.weather/README.md`.


## Calendar

**KoollooK Calendar** uses Plasma’s holiday and astronomical event plugins (same catalog as the Digital Clock popup). Holiday regions are KDE KHolidays. Event names sit under the day number. Full notes: `plasmoids/com.koollook.calendar/README.md`.

## Planisphere

**KoollooK Planisphere** is the local sky at the widget’s lat/lon (town search, not System Settings location). Planet **ids** stay English; **labels** follow Automatic (KDE country-at-location), Plasma language, or a chosen language. Full notes: `plasmoids/com.koollook.planisphere/README.md`.

## Digital Clock

**Digital Clock (KoollooK)** is stock-parity Plasma 6.8+ clock/calendar
plus the KoollooK mask (hide clock behind a configurable string, own
font/size, right-click toggle). Theme-susceptible, locale hover text.
Full notes: `plasmoids/com.koollook.digitalclock/README.md`.

## Docs

- `docs/TECHNICAL-APPROACHES.md` — durable widget approaches:
  update-while-running rules, graceful degradation, runtime/update
  testing, script hygiene, store discipline, metadata, panel/desktop
  duality, provenance, future native-engine template.
- `docs/RELEASING.md` — per-unit KDE Store release procedure.
- `docs/DJANK-ANIMATION.md` — DJänk window effects/assistant, KDE integration map, editing + deploy.
- `docs/ANIMATION-TOOLS.md` — animation tools survey (CachyOS/AUR) + installer tiers.
- `TESTERS.md` — tester pack and runtime load test.

## Package

```bash
bash scripts/package.sh
```
Writes `dist/`:

- KDE Store: `com.koollook.*.plasmoid`
- One tarball per piece (download only what you want):
  - `koollook-colors-0.7.6.tar.zst`
  - `koollook-icons-0.7.6.tar.zst`
  - `koollook-plasma-0.7.6.tar.zst` (Plasma style)
  - `koollook-titlebar-0.7.6.tar.zst` (KoollooK title bar)
  - `koollook-dotted-0.7.6.tar.zst` (Koollook Dotted)
  - `koollook-splash-0.7.6.tar.zst` (Plasma splash, wordmark **KoollooK**)
  - `koollook-sddm-0.7.6.tar.zst`
  - `koollook-plymouth-0.7.6.tar.zst`
  - `koollook-wallpaper-0.7.6.tar.zst` plus `koollook-wallpaper-1` … `7`
  - `koollook-accessibility-0.7.6.tar.zst`
- Full bundle: `koollook-0.7.6.tar.zst` (every piece + `install.sh`)

```bash
bash scripts/install.sh

Update an existing clone (pull + reinstall, like the clock):

```bash
bash update.sh --restart

Install/update also applies the griffin plain splash
(`theme/splash/griffin-splash-plain.webp`) as dark splash + wallpaper,
and installs SDDM + Plymouth themes system-wide via one batched
`pkexec` prompt (dismiss to skip; opt out `--no-system` /
`KOOLLOOK_SYSTEM=0`). Backups of `sddm.conf`/Plymouth config are kept
beside the originals (`*.bak-koollook-*`).
```

Excluded from install/update for now (still packaged as separate
release pieces): `com.koollook.stt`, `com.koollook.sttclip`,
`com.koollook.muhurta`, `com.koollook.hora`, `com.koollook.audioviz`
— plus the STT helper/tray steps. Opt back in with
`bash update.sh --restart --include-excluded` (or
`KOOLLOOK_INCLUDE_EXCLUDED=1`); the release-bundle installer's
`--all` excludes them too, `--include-excluded` or naming a piece
by its own flag opts it in.
# or, from a downloaded bundle / piece dir:
kpackagetool6 -t Plasma/Applet -i dist/com.koollook.planisphere-0.7.6.plasmoid
kpackagetool6 -t Plasma/Applet -i dist/com.koollook.calendar-0.7.6.plasmoid
kpackagetool6 -t Plasma/Applet -i dist/com.koollook.weather-0.7.6.plasmoid
kpackagetool6 -t Plasma/Applet -i dist/com.koollook.muhurta-0.7.6.plasmoid
kpackagetool6 -t Plasma/Applet -i dist/com.koollook.hora-0.7.6.plasmoid

kpackagetool6 -t Plasma/Applet -i dist/com.koollook.digitalclock-1.1.21.plasmoid
```

Then: Desktop → Add Widgets → search “Koollook”. Standalone sites: open `web/muhurta/index.html` or `web/hora/index.html`.

## Layout

```
theme/                         KoollooK colors, title bar, look-and-feel, KWin
accessibility/koollook-stt/    local English dictation (whisper.cpp)
shared/glass/                  org.koollook.glass
shared/location/               org.koollook.location
shared/appearance/             ConfigAppearance.qml
shared/timekeeping/            sunrise, muhurta, hora (JS + TimeBoard)

shared/plasma/                 org.koollook.plasma adapter + 6.8 notes

shared/clock/  shared/mask/    calendar popup, KoollooK mask label

tests/                         QML syntax + widget contract tests
web/muhurta/  web/hora/        standalone Koollook SPAs (open index.html)
plasmoids/com.koollook.*/      widget-specific sources
scripts/package.sh             per-piece tarballs + suite bundle
```

## Theme

```bash
bash theme/install.sh
```

Color schemes: **Koollook Dark**, **Aqua**, **Eesti**, **Liwi**. Window decorations: **Koollook** and **Koollook Dotted**. See `theme/README.md`, `TESTERS.md`, `PUBLISH.md`.
## Accessibility STT

Local English speech-to-text into a clip buffer. Tray applet **Koollook STT** start/stop; clip widget shows the buffer.
Say **delete clip** to empty the buffer. Say **send clip** to type it into the focused field.

```bash
bash accessibility/koollook-stt/install.sh
koollook-stt --toggle
```

Phone: KDE Connect Run Command (toggle/start/stop). `KOOLLOOK_STT_SOURCE=auto` uses a `kdeconnect` Pulse source when the phone is a mic.

Tray: after install, **Koollook STT** is in the system tray (Panel → System Tray Settings → Entries if hidden). Middle-click toggles listening.

- KDE Plasma 6

## License

See `LICENSE`. Default MIT. KoollooK title-bar SVGs (Willow) are GPL-3.0-only. `theme/kwin-aurorae` QML is GPL-2.0-or-later.

KoollooK (KDE widgets + theme) is one of the Porgand programs released
under MIT. Porgand as a whole is open source / source-available for
noncommercial use, with commercial use reserved exclusively to
**Nider OÜ**; individual Porgand programs state their own licence
(some, like this one, MIT). Upstream components keep their licences.

## Changelog

See `CHANGELOG.md`.
