# koollook-djank-mascot — DJänk mascot layer-shell helper

<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Rait Liiv -->

Phase-1 mascot half of the DJänk window-drag animation (research:
`kwin.md` §6.1, `plasma-helper.md` §5 in
`koollook-djank-animation-research/`). A small pre-running Qt6/QML
daemon draws DJänk on a `wlr-layer-shell` overlay surface (via
LayerShellQt, the same mechanism Plasma panels/OSD use) while the
companion KWin script + JS effect animate the real window. This app
only draws the mascot; it never moves windows, never steals focus
(keyboard interactivity none), and is click-through (empty Wayland
input region).

Wayland / KDE Plasma 6.8 target. MIT licensed.

## Build

Dependencies (CachyOS/Arch):

```sh
sudo pacman -S --needed cmake qt6-base qt6-declarative qt6-svg qt6-multimedia qt6-multimedia-ffmpeg layer-shell-qt
```

- `qt6-declarative` provides QtQml/QtQuick; `qt6-base` provides
  Core/Gui/DBus.
- `qt6-svg` is a runtime need: the poses are SVGs and QML `Image`
  renders them through Qt's SVG image plugin.
- **Verify the layer-shell package name before installing:**
  `pacman -Si layer-shell-qt` (expected: KDE's LayerShellQt,
  `libLayerShellQtInterface` + the `layer-shell` Qt Wayland shell
  integration). If the name differs on the target, fix it here and in
  the deploy script — the CMake package it provides is `LayerShellQt`.

Build:

```sh
cmake -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build
```

LayerShellQt is optional at build time
(`find_package(LayerShellQt QUIET)`): when found, CMake defines
`KOOLLOOK_HAVE_LAYERSHELL` and links it; when not found, the app still
builds as the fallback window described below and CMake prints a
warning. Watch the configure output to know which one you got.

Install (packaging; user-local deploys are owned by the deploy script
elsewhere, which also rewrites the `Exec=`/`ExecStart=` paths in the
service templates for `~/.local/bin`):

```sh
cmake --install build --prefix /usr   # or a staging prefix
```

Install rules: binary to `bin/`, `org.koollook.DjankMascot.xml` to
`share/dbus-1/interfaces/`, the D-Bus activation template to
`share/dbus-1/services/`, the systemd user unit template to
`lib/systemd/user/`, this README to `share/doc/koollook-djank-mascot/`.
Nothing is auto-enabled: the systemd unit is opt-in
(`systemctl --user enable --now koollook-djank-mascot.service`), and
D-Bus activation only starts the helper when something actually calls
`org.koollook.DjankMascot`.

## Run / smoke test (Queen)

```sh
./build/koollook-djank-mascot --test-play --pose-dir ../poses
```

`--test-play` plays once (bottom edge, grab point at screen centre,
450/250/600 ms) and exits. `--pose-dir DIR` points at the pose SVGs
(`peek.svg`, `grab.svg`, `drag.svg`, plus `-sunglasses` variants);
without it the app looks in `../poses` next to the executable, then
`../share/koollook/djank-animation/poses`, then XDG data
`koollook/djank-animation/poses`
(`~/.local/share/koollook/djank-animation/poses`).
`--size PX` sets the mascot size in logical pixels (default 192).
`--help` prints usage.

Normal daemon mode is just running it with no arguments (via the
systemd user unit or D-Bus activation). A second instance exits
instead of fighting the first for the D-Bus name.

## D-Bus interface

- Service: `org.koollook.DjankMascot`
- Object: `/org/koollook/DjankMascot`
- Interface: `org.koollook.DjankMascot` (see
  `org.koollook.DjankMascot.xml`)

```
Play(transition, edge, grabX, grabY, entranceMs, grabMs, dragMs, sunglasses)
Ping() -> bool
Stop()
```

- `transition`: `close` / `minimize` (drag out) or `open` / `restore`
  (drag in, same timeline reversed).
- `edge`: `bottom` / `left` / `right` / `top` — a screen edge with no
  adjacent output, computed by the KWin script. Side/top edges rotate
  the sprite.
- `grabX`/`grabY`: titlebar grab point in output-local logical
  pixels. If the point instead lies inside an output in global
  coordinates, that output is picked and the point converted — the
  phase-1 multi-monitor story, since the signature carries no output
  name.
- Durations are phase lengths in ms (see sync model below).
- `sunglasses`: use the `*-sunglasses.svg` pose variants.

Example with `qdbus6` (verify the binary name on the target —
`qdbus6` vs `qdbus-qt6`):

```sh
qdbus6 org.koollook.DjankMascot /org/koollook/DjankMascot \
    org.koollook.DjankMascot.Play close bottom 960 200 450 250 600 false
qdbus6 org.koollook.DjankMascot /org/koollook/DjankMascot \
    org.koollook.DjankMascot.Ping
qdbus6 org.koollook.DjankMascot /org/koollook/DjankMascot \
    org.koollook.DjankMascot.Stop
```

The KWin script calls the same `Play` via `callDBus` with exactly
this argument order and types (`s s i i i i i b`).

## Sync model: entrance = slack

There is no shared clock between KWin's effect and this helper, and
none is needed: both sides run the same deterministic phase durations
from their own trigger event, and the **window does not move until
the grab phase**. The mascot entrance phase (`entranceMs`) is
therefore synchronisation slack — D-Bus delivery plus layer-surface
configure latency hide inside it, and by the time DJänk's paws reach
the titlebar, mascot and window start the drag together. Keep the
entrance snappy (a few hundred ms) but not zero: it is also the UX
cost of the window sitting still after a close/minimize click.
Residual skew after the slack is the helper's start-latency variance;
measure it on Queen (target: under one frame).

Timeline in `qml/Main.qml` (`SequentialAnimation`): peek pose enters
from the edge to the grab point → grab pose, pause + squash → drag
pose off the same edge → hide. Open/restore reverse it. The QML also
has an optional `speechText` property (speech bubble above the
mascot, empty = hidden) so notification delivery can reuse this scene
later; it is deliberately not part of the phase-1 `Play` signature.

## Reduced motion

`kdeglobals [KDE] AnimationDurationFactor == 0` (Plasma's "Instant"
animation speed) is read fresh on every `Play`; when set, all phase
durations collapse to 0 and the squash is disabled — DJänk does not
animate against the user's reduced-motion setting. The effect/script
side must reach the same decision so the window does not drag alone.

## Fallback behaviour (no LayerShellQt)

If LayerShellQt is missing at build time, the app builds and runs as
a plain frameless, transparent, always-on-top, focus-refusing window
sized to the output, and prints a runtime warning on every `Play`:
**Wayland positioning needs layer-shell** — a plain toplevel cannot
be anchored or positioned by the client, so the compositor decides
where the surface lands and the mascot may appear offset from the
grab point. Everything else (D-Bus, timeline, poses, reduced motion)
works identically. This fallback exists so the app always builds; it
is not the shipping shape on Plasma.

Other degradations: missing pose directory → warning + invisible
mascot, timeline still runs and finishes; a QML failure to report
completion → a C++ safety timer hides the surface after
entrance+grab+drag+1 s; `Stop()` aborts and hides immediately.

## Unverified on Queen (verify before trusting)

Nothing here has compiled or run on Queen/Castle yet — the authoring
VM has no Qt. Conservative Qt APIs only, and all LayerShellQt use is
isolated in one function (`configureLayerShell` in `src/main.cpp`)
so API corrections are one-place fixes. Verify, in order:

1. Build at all: `cmake -B build -DCMAKE_BUILD_TYPE=Release &&
   cmake --build build` with the deps above; confirm CMake reports
   LayerShellQt found (not the fallback warning).
2. Package name: `pacman -Si layer-shell-qt`; CMake package/target
   names (`LayerShellQt`, `LayerShellQt::Interface`) via
   `pacman -Ql layer-shell-qt | grep -E 'cmake|include'`.
3. LayerShellQt API names vs `/usr/include/LayerShellQt/window.h`:
   `Window::get`, `setLayer(LayerOverlay)`, `setAnchors(AnchorTop |
   AnchorBottom | AnchorLeft | AnchorRight)`, `setExclusiveZone(-1)`,
   `setKeyboardInteractivity(KeyboardInteractivityNone)`.
4. Anchoring all four edges stretches the surface over the whole
   output (QML coordinates = output-local pixels), above panels, and
   the transparent surface does not dim/blur anything.
5. Click-through: clicks pass through everywhere, including over the
   mascot sprite (the host sets a 1×1 off-surface input mask on
   Wayland — confirm QtWayland treats it as an empty input region,
   and that painting is not clipped).
6. Focus: keyboard focus never moves during `--test-play` or a
   D-Bus `Play` while typing in another window.
7. `--test-play --pose-dir ../poses` shows peek → grab → drag from
   the bottom edge and exits; SVG poses render (qt6-svg plugin).
8. `qdbus6` binary name and the `Play`/`Ping`/`Stop` examples above
   against a running daemon; D-Bus activation from the `.service`
   template; systemd user unit (`Type=dbus`) starts and owns the
   name.
9. Multi-output: grab point on a non-primary output picks that
   output; edge choice from the KWin script matches where DJänk
   actually appears. Fullscreen apps: overlay behaviour is as
   intended (DJänk above panels; decide whether above fullscreen is
   wanted or must be gated).
10. Reduced motion: set Animation speed to Instant, `Play` collapses
    to no visible animation; restore and it animates again without
    restarting the daemon.
11. Sync: entrance slack hides D-Bus/configure latency; mascot grab
    and window drag start together (measure skew on Queen).

## Files

- `CMakeLists.txt` — Qt6 Core/Gui/Qml/Quick/DBus, C++23, optional
  LayerShellQt, install rules.
- `src/main.cpp` — `QGuiApplication`, QML engine loading
  `qrc:/qml/Main.qml`, handwritten `QDBusAbstractAdaptor`, argument
  parsing, pose-dir resolution, reduced-motion read, layer-shell
  configuration (isolated, `#ifdef KOOLLOOK_HAVE_LAYERSHELL`).
- `qml/Main.qml` — transparent overlay scene, pose-by-phase image,
  edge handling, timeline, optional speech bubble.
- `org.koollook.DjankMascot.xml` — D-Bus interface definition.
- `org.koollook.DjankMascot.service` — D-Bus activation template.
- `koollook-djank-mascot.service` — systemd user unit template
  (opt-in; enabled by the deploy script / user, never automatically).


`PlayAvatar(animation)` (additive D-Bus method) plays one existing
5-second avatar animation (waking / working-waiting /
making-something / milestone-level-up / idle-connecting /
djank-wink) as a bounded corner cameo from the bundle `avatar/`
dir beside `poses/`; reduced motion or a missing asset/codec shows
nothing. Example:

```sh
qdbus6 org.koollook.DjankMascot /org/koollook/DjankMascot org.koollook.DjankMascot.PlayAvatar milestone-level-up
```
