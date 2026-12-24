<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Rait Liiv -->

# DJänk Helper (`koollook_djank_helper`) — companion KWin script

Phase-1 split design. This KWin script is the **trigger half**: it sees
`workspace.screens` (the JS effect cannot enumerate outputs), computes the
free screen edge segment-aware (a smaller neighbour beside a larger output
leaves part of the edge free), mirrors the effect's cooldown/probability
decision with identical pure functions, publishes the output layout to the
assistant, and triggers the layer-shell mascot helper over D-Bus. The
window transform itself is done by the `koollook_djank` effect
(`../../effects/koollook_djank/`); the sprite is drawn by the helper
daemon (separate track). Enable all three or none.

This script never moves real windows (writing `frameGeometry` would be a
real move: app relayout, tiling breakage, Wayland configure storms) and
never draws.

## D-Bus contracts (fixed)

- Layout channel — on start and on `workspace.screensChanged`:
  `org.koollook.DjankAssistant` at `/org/koollook/DjankAssistant`,
  method `org.koollook.DjankAssistant.SetOutputLayout(layoutJson)` where
  `layoutJson` is a JSON array of `{name, x, y, width, height}`. The
  assistant writes it to `[Effect-koollook_djank] OutputLayoutJson` and
  calls `reconfigureEffect`, because scripts cannot write arbitrary
  config. The effect then computes the same free edge from that layout.
- Mascot trigger — on each agreed transition:
  `org.koollook.DjankMascot` at `/org/koollook/DjankMascot`, method
  `org.koollook.DjankMascot.Play(transition, edge, grabX, grabY,
  entranceMs, grabMs, dragMs, sunglasses)` with `transition` in
  {minimize, close, open, restore, preview}, `edge` in
  {bottom, left, right, top}, grab point in global (virtual-screen)
  coordinates (titlebar centre: `frameGeometry.x + width/2`,
  `y + decorationHeight/2`, decoration ≈ 28 px when unknown), durations
  already speed-scaled, `sunglasses` a bool. Fire-and-forget; the
  entrance phase is the sync slack for helper start latency.

Before triggering, the script checks `workspace.isEffectActive("koollook_djank")`
(guarded) so the mascot does not drag a window that is not animating.
Shortcuts (unbound by default, assign in System Settings → Shortcuts):
"KoollooK DJänk Preview" plays the mascot on the active window
(helper-only — a script cannot poke the effect into animating a window
that is not transitioning), "KoollooK DJänk Panic Disable" toggles
triggers off/on for the session (scripts cannot write config, so this is
not persistent; disable the script for a permanent off).

## Install

User install directory: `~/.local/share/kwin/scripts/koollook_djank_helper/`
(system: `/usr/share/kwin/scripts/`).

```sh
kpackagetool6 --type KWin/Script --install kwin/scripts/koollook_djank_helper
# update an existing install:
kpackagetool6 --type KWin/Script --upgrade kwin/scripts/koollook_djank_helper
kwriteconfig6 --file kwinrc --group Plugins --key koollook_djank_helperEnabled true
kwriteconfig6 --file kwinrc --group Plugins --key koollook_djankEnabled true
qdbus6 org.kde.KWin /KWin reconfigure
```

`qdbus6` may be named `qdbus-qt6` on some installs — check on Queen.
Ships `EnabledByDefault: false`. Settings live in `~/.config/kwinrc`
group `[Script-koollook_djank_helper]` **[verify group name on Queen]**;
the effect reads `[Effect-koollook_djank]`, so KoollooK settings must
write both groups with the same values or the mirrored decisions diverge.
The configure button in System Settings → KWin Scripts comes from
`X-KDE-ConfigModule` + `contents/ui/config.ui` (Qt Widgets form,
`kcfg_<Entry>` widgets bound to `contents/config/main.xml`; no
`config.qml` path for the generic scripted KCM). The scripts list may not
reload live after install — reopen Settings after `reconfigure`.

Config entries are the frozen shared schema (see the effect README):
per-transition toggles (`EnableOpen` default false), `EdgePreference`
(default `bottom,left,right,top`), `SpeedFactor`, `Sunglasses`,
`CooldownMs` (4000), `Probability` (1.0), `ReducedMotion`, `RequireMascot`,
`MascotSizePx`, `EntranceMs`/`GrabMs`/`DragMs` (350/120/550), plus
internal `TimelineJson`/`OutputLayoutJson`/`HelperAlive`.

## Coexistence with stock effects

The effect grabs transitions with `force=false`; if stock
`squash`/`magiclamp` (minimize) or `glide`/`fade`/`scale`/`fallapart`
(open/close) grabbed first, the window follows the stock animation while
this script may already have triggered the mascot. For the intended
experience disable the stock effects when enabling DJänk (with the user's
consent; restore previous values on disable):

```sh
for e in squash magiclamp glide fade scale fallapart; do
    kwriteconfig6 --file kwinrc --group Plugins --key ${e}Enabled false
done
qdbus6 org.kde.KWin /KWin reconfigure
```

## Hard limits (by design, phase 1)

- **No sprite and no window transform from a script.** Drawing belongs to
  the layer-shell helper; transforming the real window belongs to the
  effect. This script only observes and triggers.
- **Close/minimize are notifications, not vetoes.** The `closed` signal
  fires when the window is already going away (geometry snapshot is kept
  from `frameGeometryChanged` for exactly this); nothing here can delay
  the app or pop DJänk in before the click.
- **Mirrored decision, residual desync.** Effect and script run identical
  pure functions (hash-based probability, never a random roll; same
  cooldown state machine; same segment-aware edge choice) because there
  is no direct channel between them. Desync remains possible when the
  effect loses the grab to a stock effect, or when signal timing skew
  crosses the 1 s probability hash bucket — probability defaults to 1.0
  in phase 1 for this reason. Config divergence between the two groups
  would also desync them; settings tooling must write both.
- **Reduced motion:** script context has no `animationTimeFactor`
  **[uncertain]**, so `ReducedMotion=always` is enforced here, while
  `follow-system` is enforced by the effect and by the helper reading
  `kdeglobals`.
- **QML declarative effect (`SceneEffect`) rejected** for the window
  half: full-screen scene takeover per transition. **C++ effect is
  phase 2:** single frame clock, but exact-KWin-version-locked plugin
  IID, system-wide install, no KDE Store click-install. See the effect
  README for the full reasoning.

## Queen spike checklist (Plasma 6.8.4, before trusting any of this)

From the research notes (`koollook-djank-animation-research/kwin.md` §7):

1. Stock `squash`/`fade`/`scale` metadata + `main.js` under
   `/usr/share/kwin/effects/`: `X-KDE-ConfigModule` spelling
   (`kcm_kwin4_genericscripted` vs `kwin/effects/configs/...` —
   `grep -r ConfigModule /usr/share/kwin/effects/*/metadata.json` and the
   same under `/usr/share/kwin/scripts/`), FPx2 encoding, grab usage.
2. Interactive console (`plasma-interactiveconsole --kwin`): `JSON`/`Date`
   availability in script context, `workspace.isEffectActive` behaviour,
   `registerShortcut` with an empty (unbound) sequence.
3. Signal ordering/skew: script `closed`/`minimizedChanged` vs effect
   `windowClosed`/`minimizedChanged` timestamps; is `frameGeometry` still
   readable in `closed`, or is the snapshot load-bearing?
4. `screensChanged` fires on output hotplug/rearrange and the layout JSON
   round-trips through the assistant into `[Effect-koollook_djank]`.
5. Helper latency: D-Bus `Play` → layer-shell surface first frame.
6. `qdbus6` vs `qdbus-qt6`; script config group name
   `[Script-koollook_djank_helper]`; configure button writes it.
7. `AnimationDurationFactor=0`: effect skips, helper skips, mascot does
   not play alone.

## Files

- `metadata.json` — KPackage metadata (`KWin/Script`, javascript API).
  `X-KDE-ConfigModule` spelling is **uncertain** (see checklist item 1).
- `contents/code/main.js` — pure decision/geometry functions (identical
  copy in the effect; parity-tested) + script wiring. Loadable under node
  for tests via the `module.exports` guard.
- `contents/config/main.xml` — KConfigXT schema (identical in both
  packages). Labels carry EN + `xml:lang="et"`.
- `contents/ui/config.ui` — generic KCM form, EN labels; Estonian config
  strings come from the translation catalog (metadata `Name[et]` /
  `Description[et]` are embedded, `config.ui` strings are not).

License: MIT, © 2026 Rait Liiv.
