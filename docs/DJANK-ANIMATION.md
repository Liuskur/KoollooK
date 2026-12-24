# DJänk animation — window effects, assistant, editing, deploy

DJänk (the DJing rabbit mascot) as a KDE citizen: he pops in from a
screen edge with no neighbouring output, grabs a window by its
titlebar and drags it away on minimize/close (and back on restore),
delivers notifications and Booth events in a speech bubble, and
shares rotating thoughts like a certain paperclip. Everything is
opt-in, editable in tools, and deployable with one script.

Companions: `docs/ANIMATION-TOOLS.md` (tool survey + installer),
`shared/djank-animation/README.md` (formats),
`shared/djank-assistant/PROTOCOL.md` (Booth/notification protocol),
`docs/TECHNICAL-APPROACHES.md` (widget playbook these follow).

Status: implemented and unit/static-tested in this repo; **runtime
on real Plasma 6.8 (Queen/Castle) is unverified** until Rait runs
the checklist at the end. Pose art is placeholder-derived vector
(original primitive rabbit, sunglasses + plain variants), meant to
be redrawn/replaced in Inkscape/Krita/Glaxnimate — see
`theme/mascot/README.md` for the mascot rules (sunglasses canonical,
carrot always, vector master required before official use).

## Architecture (phase 1, split on purpose)

No single scripted KDE mechanism does the whole animation. Verified
against Plasma 6.8-era KWin API/docs (sources at the end):

| Piece | Where | Job |
|---|---|---|
| JS scripted effect `koollook_djank` | `kwin/effects/koollook_djank/` → `~/.local/share/kwin/effects/` | Transforms the real window (`Translation`/`Opacity`, phased entrance→grab→drag). Cannot draw a sprite, cannot call D-Bus, cannot enumerate outputs. |
| Companion KWin script `koollook_djank_helper` | `kwin/scripts/koollook_djank_helper/` → `~/.local/share/kwin/scripts/` | Sees `workspace.screens`, computes the free edge (segment-aware: an edge partly covered by a smaller neighbouring output is partly free), mirrors the cooldown/probability decision, triggers the mascot via `callDBus`, publishes the output layout to the assistant. Never moves real window geometry. |
| Mascot helper `koollook-djank-mascot` | `shared/djank-animation/mascot/` (C++23/Qt6/QML + LayerShellQt) | Draws DJänk on a click-through, focus-refusing layer-shell surface; D-Bus `org.koollook.DjankMascot` `Play(transition, edge, grabX, grabY, entranceMs, grabMs, dragMs, sunglasses)`. Pre-running (systemd user unit, opt-in) so entrance phase is sync slack. |
| Assistant plasmoid `com.koollook.djankassistant` | `plasmoids/com.koollook.djankassistant/` → `~/.local/share/plasma/plasmoids/` | Speech bubble, rotating EN+ET thoughts, opt-in notification/Booth delivery display, config. Never steals focus, never auto-expands. |
| Assistant helper | `shared/djank-assistant/djank-assistant.py` | Own D-Bus service `org.koollook.DjankAssistant` (Booth calls it), atomic inbox file the plasmoid polls, optional forwarding to the real `org.freedesktop.Notifications`, and the layout mirror into `kwinrc [Effect-koollook_djank] OutputLayoutJson` so effect and script compute the same edge. |
| Assets + editor | `shared/djank-animation/` | Editable poses (SVG), choreographies (`.choreo.json`), Glaxnimate/Lottie starters (`.lottie.json`), thoughts, Qt6/QML timeline editor, builder/validator/preview CLI. |

Why not the alternatives:

- **QML `SceneEffect`** can draw sprite + window thumbnail, but
  `visible=true` is a fullscreen scene takeover (real windows,
  panels and stacking unpainted) — rejected for everyday
  transitions. Right tool for a future "DJänk overview".
- **C++ KWin effect** does everything in one frame clock, but the
  plugin IID embeds the exact KWin version (a 6.8.2 build will not
  load on 6.8.3) and it installs system-wide — phase 2 as a
  Castle/CachyOS package with a rebuild-on-upgrade story, never a
  KDE Store click-install. Skeleton notes in the effect README.
- **Replacing/mirroring the notification daemon**: no public
  presenter/subscriber API exists on Plasma; replacing
  `org.freedesktop.Notifications` breaks history/DND/settings, and
  mirroring via D-Bus `BecomeMonitor` reads every app's
  notification text (privacy, fragile, read-only connection).
  DJänk therefore only presents what cooperating apps send him
  (Booth, opted-in callers) and forwards real notifications to the
  stock daemon so history/grouping/DND stay stock. Mirroring, if
  ever wanted, is a separate default-off consent with plain wording.

Hard limits, honestly:

- Close/minimize are **notifications, not vetoes**: the app is
  already closing/minimized; the effect animates a frozen snapshot
  and cannot delay the real close beyond the animation. DJänk
  cannot pop in *before* the click — entrance is "window waits,
  mascot arrives, then drag", so entrance stays snappy and
  cooldown/probability exist. Close timeline is capped in config.
- Effect↔script have no direct channel: layout and decision are
  mirrored deterministically (same pure edge/hash/cooldown logic in
  both, byte-identical pure block, parity-tested). Probability
  defaults to 1.0 until signal-ordering is spike-tested on Queen.
- Reduced motion: `kdeglobals [KDE] AnimationDurationFactor=0`
  (surfaced as `effects.animationTimeFactor`) or own config ⇒ no
  mascot sequence, stock behaviour. DND is respected, never
  second-guessed; thoughts are never sent as notifications.

## Editing (tool-based, primary path)

```bash
sudo pacman -S glaxnimate inkscape krita qt6-lottie   # or the installer below
bash scripts/install-animation-tools.sh --check       # what is installed/missing
bash scripts/install-animation-tools.sh --core        # recommended pipeline
bash scripts/djank-animation-deploy.sh edit minimize-drag            # choreography editor
bash scripts/djank-animation-deploy.sh edit minimize-drag --tool glaxnimate
bash scripts/djank-animation-deploy.sh edit peek --tool inkscape
bash scripts/djank-animation-deploy.sh watch          # validate+build+preview on save
bash scripts/djank-animation-deploy.sh preview        # self-contained HTML preview
```

Layers: poses/parts in **Inkscape** (SVG) / **Krita** (painted),
mascot loops in **Glaxnimate** (Lottie JSON in repo, Qt-Lottie
subset: shape layers only, no expressions/text/images), window
choreography (mascot + window + screen edge — no existing tool
models that) in the **KoollooK timeline editor** (scrub, drag
keyframe times, pose/anchor/edge/easing pickers, live preview,
validate-then-save). Starter projects ship for minimize-drag,
close-drag, pop-in, peek, notification-delivery and idle-thought
in both `.choreo.json` and `.lottie.json`, plus 16 pose SVGs
(8 poses × sunglasses/plain). Full survey, tiers and source order
(pacman repo preferred most; AUR very much accepted when AUR-only
or clearly better/newer; no Flatpak) in `docs/ANIMATION-TOOLS.md`.

## Deploy

```bash
bash scripts/djank-animation-deploy.sh install --dry-run   # plan, writes nothing
bash scripts/djank-animation-deploy.sh install --assistant # files + enable effect/helper
systemctl --user enable --now koollook-djank-mascot.service  # opt-in mascot surface
bash scripts/djank-animation-deploy.sh status
bash scripts/djank-animation-deploy.sh rollback            # restore pre-install backup
bash scripts/djank-animation-deploy.sh uninstall           # disable + remove, keep thoughts/backups
```

Redeploying is idempotent: `shared/djank-animation/build/` is
generated output and every `build`/`install`/`watch` cycle replaces
it automatically (no `--force` needed); only a custom
`build --out DIR` refuses a non-empty directory unless `--force` is
given.

Install targets (user XDG only, refuse-root, downgrade guard,
backup+manifest before replacing anything): effect →
`~/.local/share/kwin/effects/koollook_djank`, script →
`~/.local/share/kwin/scripts/koollook_djank_helper`, plasmoid →
`~/.local/share/plasma/plasmoids/com.koollook.djankassistant`,
bundle → `~/.local/share/koollook/djank-animation`, editable
thoughts → `~/.config/koollook/djank-thoughts.json` (created once,
never overwritten), assistant/mascot D-Bus + systemd templates
(opt-in). Enabling writes `kwinrc [Plugins]
koollook_djankEnabled/koollook_djank_helperEnabled=true` and asks
KWin to reconfigure (`qdbus6 org.kde.KWin /KWin reconfigure`).
Stock minimize/open-close effects (squash/magiclamp/glide/fade/
scale/fallapart) should be disabled while DJänk is on — grab roles
(`force=false`, polite) arbitrate, but double animation is possible
otherwise; guidance in the effect README. The suite installer
(`scripts/install.sh` / `update.sh`) packages the units but never
enables DJänk; enabling is always the explicit deploy step above.

Config: System Settings → Desktop Effects → DJänk Window Drag →
Configure (`config.ui` + `contents/config/main.xml`; scripted
effects have no `config.qml` path in Plasma 6) for per-transition
toggles, edge preference, speed, sunglasses, cooldown/probability,
reduced motion; plasmoid Configure for thoughts/delivery/DND
behaviour. kcfg entries are never renamed after release.

## KDE integration map (where things plug in)

User dir = `~/.local/share/…` (config `~/.config/…`), system =
`/usr/share/…`. Menu labels are Plasma 6.x-typical; confirm on
6.8.4 (checklist below). Compiled plugins and pre-login surfaces
are package/root territory — never promise a user-dir install.

| Resource | User dir | Loaded / selected in |
|---|---|---|
| Plasmoid | `plasma/plasmoids/<id>/` | Widget explorer (Add Widgets), Get New Widgets, `kpackagetool6 -t Plasma/Applet` |
| KWin effect (scripted) | `kwin/effects/<id>/` | System Settings → Desktop Effects; `kpackagetool6 --type KWin/Effect`; enable `kwinrc [Plugins] <id>Enabled`, settings `[Effect-<id>]` |
| KWin script | `kwin/scripts/<id>/` | System Settings → Window Management → KWin Scripts; `--type=KWin/Script` |
| Window rules | `~/.config/kwinrulesrc` | System Settings → Window Rules. Match/force only — cannot trigger animations. 6.8 changed the file format; never hand-generate it from an installer. |
| Global shortcuts | `~/.config/kglobalshortcutsrc` (KGlobalAccel) | System Settings → Shortcuts. Register via `registerShortcut`/plasmoid activation; don't hand-edit while KWin runs. |
| Look-and-feel / splash | `plasma/look-and-feel/<id>/` (`contents/splash/Splash.qml`) | Colors & Themes → Global Theme / Splash Screen |
| Plasma style | `plasma/desktoptheme/<name>/` | Colors & Themes → Plasma Style |
| Color scheme | `color-schemes/<Name>.colors` | Colors & Themes → Colors |
| Window decoration (Aurorae) | `aurorae/themes/<name>/` | Colors & Themes → Window Decorations |
| Icons / cursors | `icons/<theme>/` (+ `cursors/`, animated = multi-frame Xcursor via `xcursorgen`) | Colors & Themes → Icons / Cursors. No animated-icon-theme format exists; animation lives in the consumer (plasmoid QML). |
| Wallpaper plugin (animated) | `plasma/wallpapers/<id>/` | Configure Desktop → wallpaper type; `kpackagetool6 --type Plasma/Wallpaper` |
| KRunner runner | D-Bus: `krunner/dbusplugins/*.desktop`; C++: system plugin dir only | System Settings → Search → Plasma Search. D-Bus runner is the cheap "ask DJänk" route (phase 2). |
| KCM (Settings module) | compiled plugin, system only | System Settings category from KCM metadata. Not v1: plasmoid config + editor first. |
| D-Bus activation | `dbus-1/services/<name>.service` | Bus activates on first call. User file outranks system — powerful, use only for own names. |
| systemd user service | `~/.config/systemd/user/<unit>.service` | `systemctl --user enable/start`; no Settings page |
| Autostart | `~/.config/autostart/<app>.desktop` | System Settings → Autostart |
| SDDM theme | system `/usr/share/sddm/themes/<name>/` only | System Settings → Login Screen (SDDM); QML greeter |
| Plymouth | system `/usr/share/plymouth/themes/` only | Boot Splash KCM / `plymouth-set-default-theme`; initramfs rebuild required |
| Konsole scheme | `konsole/<Name>.colorscheme` | Konsole → Configure Konsole → Profiles → Appearance |
| Sound theme | `sounds/<theme>/` | Notifications/sound settings |
| KNotification events | `knotifications6/<app>.notifyrc` | System Settings → Notifications → per-app Configure |

Residual spots for the same timeline format (documented, cheap
wins first): splash `Splash.qml` DJänk cameo next to the griffin,
animated wallpaper plugin (idle/bounce loop), cursor theme with
DJänk paw/carrot frames, SDDM/Plymouth cameo (root install, manual
commands only), KRunner D-Bus "ask DJänk" runner, Konsole profile
with DJänk thought-of-the-day. None block v1; each reuses
`shared/djank-animation` poses/choreographies.


## Existing 5-second avatar animations (wired in, 2026-12-24)

Inventory verified with ffprobe against repo main `1c531b8`
(local originals byte-size-identical to the GitHub listing).
Binaries live **only** in `theme/mascot/avatar/`; deploy copies
the transparent variants + still to
`~/.local/share/koollook/djank-animation/avatar/`, packaging adds
them to the djank-animation tarball, and no plasmoid duplicates
them. Manifest (single source, validated by
`scripts/djank_animation.py validate`):
`shared/djank-animation/avatar-animations.json`.

| Animation | Duration | Size | Variants (bytes) | Loops |
|---|---|---|---|---|
| `waking` | 5.000 s, 480×480, 24 fps, 120 frames | white MP4 354782 / black 365990 / transparent WebM 351231 | 1 |
| `working-waiting` | 5.000 s, 480×480, 24 fps | 353670 / 342645 / 281470 | 2 |
| `making-something` | 5.000 s, 480×480, 24 fps | 477206 / 467847 / 451700 | 2 |
| `milestone-level-up` | 5.000 s, 480×480, 24 fps | 765587 / 720018 / 677179 | 1 |
| `idle-connecting` | 5.000 s, 480×480, 24 fps | 346539 / 349069 / 281244 | 1 |
| `djank-wink` | 5.000 s, 720×720, 24 fps (GIF 480×480 12 fps) | MP4 2326835 / 495311 / WebM 468739; GIF 2731567 / 2576743 / 2813390 | 1 |
| still `djank` | — | WebP 771712 (white same), black 148730, transparent PNG 1081579 | — |

All six are 5-second animations (Rait said four; `idle-connecting`
and the wink are also exactly 5.000 s, so all are wired). Playback
rules everywhere: transparent WebM (VP9 alpha) on overlays/panel,
white/black MP4 only on fixed backgrounds, QtMultimedia
`MediaPlayer`/`VideoOutput` behind a QML `Loader` (missing
module/codec/file ⇒ still pose, never a broken widget),
visibility-gated, bounded loops then still, reduced motion /
snooze / config-off ⇒ still, no focus steal, muted. Runtime needs
`qt6-multimedia` + `qt6-multimedia-ffmpeg` (core tier).

State → animation (EN / ET labels in the manifest):

| Surface / state | Animation |
|---|---|
| Assistant login greeting, first summon | `waking` |
| Assistant busy/thinking, unread notification waiting | `working-waiting` |
| Assistant connecting (delivery on, nothing waiting) | `idle-connecting` (entry/state driven) |
| Assistant making (progress state) | `making-something` |
| Assistant success, dismiss-all celebration | `milestone-level-up` |
| Assistant new thought | `djank-wink` |
| Assistant idle / snoozed / disabled / error | still pose |
| Booth session start (`state waking`) | `waking` |
| Booth `track-started` | `milestone-level-up` |
| Booth `beat` | still (bob only; a video per beat would thrash) |
| Booth `clipping` | `working-waiting` |
| Booth `recording` started / stopped | `making-something` / `milestone-level-up` |
| Booth `stream-live` | `idle-connecting` |
| Booth `error`, Booth idle | still pose + badge |
| Editor load / preview play / save success / validation error | `waking` / `making-something` / `milestone-level-up` / `working-waiting` |
| Deploy + tools install: waiting for confirmation | `working-waiting` |
| Deploy + tools install: progress / success | `making-something` / `milestone-level-up` |
| Splash (both look-and-feel variants) | `waking` cameo, bottom-right |
| Mascot helper `PlayAvatar(name)` D-Bus | any of the six, corner cameo |

Mechanics: helper entries carry `animation`; transient progress
uses `djank-assistant state <animation> --ttl N` (inbox `state`,
expiry-checked, no badge/history, only sent when the assistant is
already installed — opt-in respected; `KOOLLOOK_DJANK_NO_STATE=1`
disables). Splash limit, honestly: the splash package cannot
reference `theme/mascot/avatar/` and binaries cannot be duplicated
into it, so `Splash.qml` Loaders `images/waking-transparent.webm`
and deploy copies that one file into each *installed*
look-and-feel splash; absent file/module or a splash shorter than
5 s degrades to the still griffin/DJ art. STT plasmoid was not
wired (separate package, no clean asset path); its processing
state can send `djank-assistant state working-waiting` later.

## Booth

Booth (separate repo, not modified here) consumes
`org.koollook.DjankAssistant` per `shared/djank-assistant/PROTOCOL.md`:
`BoothEvent(type, json)` for track-started/beat/clipping/recording/
stream-live/error, `Notify(...)` for delivery, `Ping()` for
capability/version. If DJänk is absent, Booth falls back to its own
KNotification — designed in from day one. Audio-reactive mascot
(PipeWire level/FFT in Booth/helper C++ → QML properties) is the
natural next step; see the tools doc.

## Queen/Castle verification checklist (batched, one paste)

```bash
ls /usr/share/kwin/effects/
grep -r ConfigModule /usr/share/kwin/effects/*/metadata.json
sed -n '1,80p' /usr/share/kwin/effects/squash/contents/code/main.js
which qdbus6 qdbus-qt6 kpackagetool6 kwriteconfig6
pacman -Si layer-shell-qt qt6-lottie glaxnimate | grep -E '^(Name|Version|Repository)'
bash scripts/install-animation-tools.sh --check
bash scripts/djank-animation-deploy.sh install --dry-run
bash scripts/djank-animation-deploy.sh install --assistant
systemctl --user enable --now koollook-djank-mascot.service
qdbus6 org.koollook.DjankMascot /org/koollook/DjankMascot org.koollook.DjankMascot.Ping
```

Then look at: maximize/unmaximize a normal window (must always
maximize instantly, DJänk transform never blocks/offsets it),
minimize/close a normal window (DJänk from a free
edge, grab, drag off together; multi-monitor: edge with a neighbour
must not be chosen), restore, cooldown, reduced-motion
(AnimationDurationFactor=0 ⇒ stock), plasmoid bubble/thoughts,
`djank-assistant.py notify --title Test` delivery, editor
open-edit-save-deploy round trip, Glaxnimate opening a
`.lottie.json` starter. FPx2 encoding is {value1,value2} (array [x,y] was Queen
2026-12-24 minimize bug, fixed); minimize/restore use
effect-context windowMinimized/windowUnminimized. Report anything
that differs — ConfigModule spelling, LayerShellQt enum names and
signal ordering remain known-uncertain, each isolated to one place.

## Sources

KWin scripting API (6.0 reference, 6.x-stable):
<https://develop.kde.org/docs/plasma/kwin/api/> · Declarative
effects in Plasma 6: <https://blog.vladzahorodnii.com/2024/03/> ·
KWin scripting tutorial/packaging:
<https://develop.kde.org/docs/plasma/kwin/> · Qt Lottie limits:
<https://doc.qt.io/qt-6.10/qtlottieanimation-index.html> ·
freedesktop Notifications spec, D-Bus monitoring, XDG basedir/
autostart specs (freedesktop.org). Package names verified against
Arch/AUR pages — per-row links in `docs/ANIMATION-TOOLS.md`.
