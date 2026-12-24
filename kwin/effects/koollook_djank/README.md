<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Rait Liiv -->

# DJänk Window Drag (`koollook_djank`) — KWin scripted effect

Phase-1 split design. This JS scripted effect is the **window half**: on
minimize/close it holds the window still for the entrance + grab phases
while DJänk pops in from a free screen edge, then drags the window off that
edge (`Translation` to the exit vector, `Opacity` fading over the last
part); on restore/open it holds the window at the exit offset and drags it
back in. The mascot sprite is drawn by a separate layer-shell helper
daemon, triggered by the companion KWin script `koollook_djank_helper`
(`../../scripts/koollook_djank_helper/`), which also computes the free edge
and mirrors this effect's cooldown/probability decision. Neither half does
the whole job alone; enable both (plus the helper) or neither.

## Install

User install directory: `~/.local/share/kwin/effects/koollook_djank/`
(system: `/usr/share/kwin/effects/`).

```sh
kpackagetool6 --type KWin/Effect --install kwin/effects/koollook_djank
# update an existing install:
kpackagetool6 --type KWin/Effect --upgrade kwin/effects/koollook_djank
```

Then enable it (ships `EnabledByDefault: false` — an always-on
close/minimize animation is opt-in) and apply without restarting KWin:

```sh
kwriteconfig6 --file kwinrc --group Plugins --key koollook_djankEnabled true
kwriteconfig6 --file kwinrc --group Plugins --key koollook_djank_helperEnabled true
qdbus6 org.kde.KWin /KWin reconfigure
```

`qdbus6` may be named `qdbus-qt6` on some installs — check on Queen.
Settings live in `~/.config/kwinrc` group `[Effect-koollook_djank]`
(the helper script reads its own group, so KoollooK settings must write
both). After editing settings by hand, make the running effect re-read
them with `qdbus6 org.kde.KWin /Effects org.kde.kwin.Effects.reconfigureEffect koollook_djank`
or a full `reconfigure`. The configure button in System Settings →
Desktop Effects comes from `X-KDE-ConfigModule` + `contents/ui/config.ui`
(Qt Widgets form, `kcfg_<Entry>` widgets bound to `contents/config/main.xml`;
there is no `config.qml` path for the generic scripted KCM). The effects
list may not refresh live after `kpackagetool6` install — reopen Settings.

Config entries (frozen contract, never rename): `EnableMinimize`,
`EnableClose`, `EnableOpen` (default **false** — open is the riskiest
transition), `EnableRestore`, `EdgePreference` (default
`bottom,left,right,top`), `SpeedFactor`, `Sunglasses`, `CooldownMs`
(default 4000), `Probability` (default 1.0), `ReducedMotion`
(`follow-system`/`always`/`never`), `RequireMascot`, `MascotSizePx`,
`EntranceMs`/`GrabMs`/`DragMs` (350/120/550). Internal channels written by
the mascot assistant, not user settings: `TimelineJson` (per-phase
duration/easing overrides), `OutputLayoutJson` (output layout JSON — the
effect cannot enumerate outputs itself, so the helper writes the layout
the companion script saw in `workspace.screens` into this group),
`HelperAlive` (with `RequireMascot`, the effect skips when the helper is
dead instead of dragging a window with no mascot).

## Coexistence with stock effects

DJänk spans the minimize family (stock `squash`, `magiclamp`) and the
open/close family (stock `glide`, `fade`, `scale`, `fallapart`). This
effect grabs each transition with `force=false`: first grabber wins and
DJänk politely stands down if a stock effect grabbed first — which also
means the mascot may play without the window moving if the script's
mirrored decision ran but the grab was lost. For the intended experience,
disable the stock effects when enabling DJänk (with the user's consent;
restore previous values on disable):

```sh
for e in squash magiclamp glide fade scale fallapart; do
    kwriteconfig6 --file kwinrc --group Plugins --key ${e}Enabled false
done
qdbus6 org.kde.KWin /KWin reconfigure
```

## Hard limits (by design, phase 1)

- **No sprite in a JS effect.** The only custom-rendering hook is a
  fragment shader over the window's own texture; it cannot draw an
  independent mascot above the titlebar. Hence the helper daemon.
- **Close/minimize are notifications, not vetoes.** `windowClosed` fires
  when the window is already being removed; the animation plays over the
  compositor's frozen snapshot. There is no API to delay or ask the app,
  and DJänk cannot pop in *before* the click — the window sitting still
  for the entrance phase after clicking close is the core UX cost, which
  is why entrance is snappy and cooldown/probability exist.
- **No D-Bus, file I/O, timers, or output list in the effect.** Decision
  and edge choice are mirrored deterministically in effect + script
  (hash-based probability, never a random roll; segment-aware free-edge
  computation from the same layout). Residual desync risks: grab lost to a
  stock effect, and signal timing skew across the 1 s probability hash
  bucket — probability therefore defaults to 1.0 in phase 1.
- **QML declarative effect (`SceneEffect`) rejected:** per-screen
  full-screen delegates take over the whole scene when visible
  (Overview-style), so panels/other windows/input would have to be
  recreated in QML for every minimize/close. It is the right tool for a
  future "DJänk overview", not for everyday transitions.
- **C++ effect is phase 2:** one `OffscreenEffect` owning decision, window
  transform and sprite painting in a single frame clock — but the plugin
  IID embeds the exact KWin version (a 6.8.2 build will not load on
  6.8.3), it installs system-wide, and it can never be a KDE Store
  click-install. Phase 1 is KDE-Store-shaped instead.
- Reduced motion: `effects.animationTimeFactor === 0` (global Animation
  speed = instant) skips the whole sequence under
  `ReducedMotion=follow-system`.

## Queen spike checklist (Plasma 6.8.4, before trusting any of this)

From the research notes (`koollook-djank-animation-research/kwin.md` §7):

1. `ls /usr/share/kwin/effects/` and read stock `squash`, `fade`, `scale`
   `metadata.json` + `contents/code/main.js`: confirm the
   `X-KDE-ConfigModule` spelling (`kcm_kwin4_genericscripted` vs
   `kwin/effects/configs/kcm_kwin4_genericscripted` —
   `grep -r ConfigModule /usr/share/kwin/effects/*/metadata.json`),
   the FPx2 `from`/`to` encoding (`[x, y]` assumed here vs
   `{value1, value2}`), anchor metadata, grab usage, exclusive groups.
2. Interactive console (`plasma-interactiveconsole --kwin`): `QEasingCurve`
   member names, `JSON`/`Date` availability in effect vs script contexts,
   `EffectWindow.internalId` existence, `effects.screens` existence.
3. Signal ordering/skew: timestamp script (`closed`, `minimizedChanged`)
   vs effect (`windowClosed`, `minimizedChanged`) for
   close/minimize/restore/open; `windowAdded` geometry finality and
   one-frame flash with the immediate `set` Translation on open.
4. Clip semantics: Translation on multi-output, maximized, tiled and
   panel-adjacent windows — does the dragged window paint over the panel
   or the neighbouring output? (No `Clip` animation is set yet.)
5. Helper latency: D-Bus `Play` → layer-shell surface first frame,
   per-output pre-created vs on-demand.
6. `qdbus6` vs `qdbus-qt6` binary name; `qtpaths6 --plugin-dir` and
   `pacman -Ql kwin | grep -E 'effects/(plugins|configs)'` (phase 2).
7. `AnimationDurationFactor=0` behaviour of `animationTime()` (returns 0?)
   and stock effects under it.
8. This package specifically: configure button appears and writes
   `[Effect-koollook_djank]`; `config.ui` combo box round-trips
   `ReducedMotion` values; `animationEnded` ids match `animate()` return
   values so `set()` offsets are cancelled on open/restore; script group
   name is `[Script-koollook_djank_helper]`.

## Files

- `metadata.json` — KPackage metadata (`KWin/Effect`, javascript API).
  `X-KDE-ConfigModule` spelling is **uncertain** (see checklist item 1).
- `contents/code/main.js` — pure decision/geometry functions (identical
  copy in the companion script; parity-tested) + effect wiring. Loadable
  under node for tests via the `module.exports` guard.
- `contents/config/main.xml` — KConfigXT schema (identical in both
  packages). Labels carry EN + `xml:lang="et"`.
- `contents/ui/config.ui` — generic KCM form, EN labels; Estonian config
  strings come from the translation catalog (metadata `Name[et]` /
  `Description[et]` are embedded, `config.ui` strings are not).

License: MIT, © 2026 Rait Liiv.
