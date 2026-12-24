<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Rait Liiv -->

# DJänk animation assets

Tool-editable animation assets for the DJänk mascot (the DJing rabbit):
pose drawings, choreography timelines, starter Lottie files and
rotating thoughts. Everything here is a plain file you can open in a
real editor — no asset is locked inside code.

> **Honest placeholder-art note.** The pose SVGs are original,
> primitive-drawn vector art generated deterministically by
> `scripts/generate-djank-poses.py` (ears, headphones, carrot, arm
> poses). They are *placeholder-derived*: cute enough to build and
> test the pipeline, not final mascot art. Replace or refine them in
> Inkscape, keeping the file names and the named group ids
> (`ears`, `head`, `face`, `headphones`, `body`, `arm-left`,
> `arm-right`, `carrot`, plus `sunglasses` in the variants) so the
> tooling keeps working. The Lottie files are likewise starter
> approximations of the choreographies, meant to be refined in
> Glaxnimate. Nothing here is traced or copied from existing artwork.

## Layout

```
shared/djank-animation/
  README.md                  this file
  thoughts.json              rotating thoughts, EN + ET
  avatar-animations.json     5s avatar inventory + state map
                             (binaries in theme/mascot/avatar/)
  poses/
    peek.svg  grab.svg  drag.svg  wave.svg
    deliver.svg  think.svg  idle.svg  sleep.svg
    *-sunglasses.svg         sunglasses variant of every pose
  animations/
    minimize-drag.choreo.json     + minimize-drag.lottie.json
    close-drag.choreo.json        + close-drag.lottie.json
    pop-in.choreo.json            + pop-in.lottie.json
    peek.choreo.json              + peek.lottie.json
    notification-delivery.choreo.json + .lottie.json
    idle-thought.choreo.json      + idle-thought.lottie.json
  editor/                    Qt6/QML timeline editor (see below)
```

## Editing workflow

Install the tools from the normal repositories (Arch Extra package
names; no Flatpak): `glaxnimate`, `inkscape`, `krita`.

| What | Tool | How |
|---|---|---|
| Pose drawing | Inkscape (`inkscape poses/wave.svg`) | Edit the named groups; keep `viewBox="0 0 256 256"` and the group ids. Save as plain SVG. |
| Pose painting/texture pass | Krita | Export a reference PNG for tracing in Inkscape; the shipped asset stays SVG so it scales. |
| Lottie refinement | Glaxnimate (`glaxnimate animations/pop-in.lottie.json`) | Import, refine shapes/keyframes, export Lottie JSON back over the `.lottie.json` file. Keep to shape layers only (see subset rules below). |
| Choreography timing | Timeline editor (`editor/`, below) or any text editor | Scrub, move keyframes, pick pose/anchor/easing, save. Saving validates first. |
| Thoughts | Any text editor | Edit `thoughts.json`; keep EN and ET for every entry. |
| Regenerate placeholders | `python3 scripts/generate-djank-poses.py` | Deterministic; `--check` verifies files match the generator. Overwrites hand edits — only for placeholder regeneration. |

After any edit, validate (scripts are invoked via `python3`, exec
bits do not survive snapshot pushes):

```bash
python3 scripts/djank_animation.py validate
python3 scripts/djank_animation.py preview --out /tmp/djank-preview.html
python3 scripts/djank_animation.py build --out /tmp/djank-bundle
```

`validate` checks the whole tree (schema, pose SVG structure, Lottie
subset, EN/ET thought parity, completeness) and prints one
human-readable error per problem. `preview` writes one
self-contained HTML file (timeline scrub, play, inline SVG poses,
fake window and screen edge, no external references) you can open in
Brave. `build` copies poses/choreo/lottie/thoughts (+ this README)
into a bundle directory with a deterministic `manifest.json`
(sha256 + size per file, no timestamps).

Other commands:

```bash
python3 scripts/djank_animation.py list [--json]
python3 scripts/djank_animation.py sample minimize-drag --t 0.5
python3 scripts/djank_animation.py edge --json '{"screens":[{"id":"main","x":0,"y":0,"width":1920,"height":1080}],"window":{"x":400,"y":200,"width":800,"height":600},"preference":"bottom"}'
```

## Choreography format (`*.choreo.json`)

```json
{
  "id": "minimize-drag",
  "version": 1,
  "durationMs": 1800,
  "edgePreference": "bottom",
  "loop": false,
  "tracks": [
    {"target": "mascot", "keyframes": [ ... ]},
    {"target": "window", "keyframes": [ ... ]}
  ]
}
```

- `id` — lowercase slug, must match the file name.
- `version` — integer ≥ 1 (format version).
- `durationMs` — integer, 100..30000.
- `edgePreference` — `auto`, `bottom`, `right`, `left` or `top`.
  A preference, not a promise: the edge chooser (below) picks a free
  edge with no adjacent output.
- `loop` — restart from `t=0` when finished.
- `tracks` — at most one `mascot` track (required) and one `window`
  track. The window track animates the real window (or the
  notification card) so mascot and window can move together, e.g.
  minimize/close: the mascot pops from the screen edge, grabs the
  titlebar, and drags the window off the edge with it.

Keyframe:

```json
{"t": 0.45, "pose": "grab", "anchor": "window-titlebar",
 "dx": 0, "dy": -6, "scale": 1.04, "opacity": 1,
 "rotation": 0, "easing": "ease-out"}
```

- `t` — normalized time 0..1. Keyframes are strictly increasing;
  the first is `t=0`, the last `t=1`.
- `pose` — pose name (`peek`, `grab`, `drag`, `wave`, `deliver`,
  `think`, `idle`, `sleep`, each optionally `-sunglasses`) for the
  mascot track; `null` for the window track.
- `anchor` — where the sprite/window is attached (below).
- `dx`, `dy` — pixel offset from the anchor point, as authored for
  the preferred edge. The mascot sprite is centred on
  `anchor + (dx, dy)`; the window track offsets the window from its
  current geometry. If a different edge is chosen at runtime, the
  renderer rotates the offset vector (and adds the same rotation to
  `rotation`) so "off the bottom" becomes "off that edge".
- `scale` — 0.05..4, `opacity` — 0..1, `rotation` — degrees
  clockwise, −360..360.
- `easing` — `linear`, `ease-in`, `ease-out`, `ease-in-out` or
  `step`. A keyframe's easing shapes the segment *starting* at that
  keyframe (the last keyframe's easing is ignored).

Sampling between keyframes: numeric fields interpolate with the
segment easing; `pose` switches at keyframes. The anchor point
itself also tweens — `sample` returns `anchor`, `nextAnchor` and
`anchorBlend` (eased 0..1) so a renderer lerps between the two
anchor positions instead of jumping when the mascot leaps from the
screen edge to the titlebar. While the anchor stays
`window-titlebar` and the window track moves the window, the mascot
rides the titlebar — that is the grab/drag.

### Anchors

| Anchor | Meaning |
|---|---|
| `window-titlebar` | Centre of the target window's titlebar (current, animated geometry). |
| `screen-edge` | Point on the chosen free screen edge, aligned with the window/helper. |
| `window-center` | Centre of the target window. |
| `helper-corner` | The helper/mascot home corner of the screen. |
| `notification-corner` | Where notification cards appear. |
| `offscreen` | Just outside the chosen edge (fully hidden parking spot). |

### Edge selection

`djank_animation.py edge` is a pure function of
`{screens, window, preference}` (rectangles in one global
coordinate space, e.g. from KWin/Plasma screen geometry). The
window's screen is the one containing the window centre (nearest
screen centre otherwise). An edge is *adjacent* when another output
touches it with overlap — the mascot must not pop into the
neighbouring monitor. A stated preference wins when free; otherwise
the nearest free edge to the window centre wins (ties:
bottom > right > left > top); when every edge is adjacent, the
fallback is `bottom`. The reply names the edge, the screen, the
free/adjacent edges and the reason (`preference`, `nearest-free`,
`preference-blocked-nearest-free`, `fallback-bottom`).

## Lottie format (`*.lottie.json`) — Qt subset

Starter Lottie approximating each choreography (animated
position/scale/rotation/opacity, generated from the choreo file by
`choreo_to_lottie` in `scripts/djank_animation.py`), importable into
Glaxnimate for refinement. To stay playable by Qt's Lottie module,
the subset is enforced by `validate`:

- shape layers only (`ty: 4`) — no text layers, no image layers,
  no precomps, no solids/nulls;
- no `assets`, `fonts` or `chars`, no `refId` references;
- no expressions (`x` strings) anywhere;
- shape types only `gr`, `el`, `rc`, `sh`, `fl`, `st`, `tr`.

If Glaxnimate exports something outside the subset, `validate`
names the offending layer/shape instead of letting it fail silently
in Plasma.

## Thoughts (`thoughts.json`)

```json
{"version": 1,
 "thoughts": [{"id": "carrot-break", "en": "Carrot break soon?",
               "et": "Kas varsti porgandipaus?",
               "tags": ["idle", "carrot"]}]}
```

Rotating idle thoughts. Every entry needs both `en` and `et`
(validator enforces parity); ids are unique slugs; `tags` are slugs
for filtering (e.g. only `sleep` thoughts at night). Estonian
acronyms are spelled out in square brackets, e.g.
SVG [Scalable Vector Graphics].

## Timeline editor (`editor/`)

Small Qt6/QML editor for choreography files: scrub slider + play,
keyframe list, keyframe time/pose/anchor/easing pickers,
dx/dy/scale/opacity/rotation spinboxes, add/delete keyframe, live
preview (fake window, screen edge, mascot pose image), Reload, and
Save that validates with the same rules as the Python CLI (JS mirror
in `editor/qml/choreo.js`) before writing. Degrades gracefully: a
missing pose image or an invalid file shows a status message instead
of a blank window.

Build and run (Plasma 6.8 Wayland, Qt6; native packages only):

```bash
cmake -S shared/djank-animation/editor -B /tmp/djank-editor-build
cmake --build /tmp/djank-editor-build
/tmp/djank-editor-build/djank-animation-editor \
    shared/djank-animation/animations/minimize-drag.choreo.json
```

With no argument it opens `minimize-drag` from the source tree.
Optional `--poses DIR` points the preview at another pose directory.

## Licence

MIT (SPDX headers in source files). Placeholder art is original and
MIT like the rest; replacement art should keep the same licence so
the assets can ship with KoollooK.
