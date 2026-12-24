# DJänk animation tools

Tools and helper tools for producing DJänk animation on CachyOS +
KDE Plasma 6 (Wayland), fitting the KoollooK stack: C++23/Clang/
Qt6/Kirigami where compiled, QML/JS where KDE's official plugin
shape is scripted, **no Flatpak**, native packages / AUR / pinned
source, MIT where adoption is the value. Companion:
`docs/DJANK-ANIMATION.md` (integration points, deploy, editing
workflow) and `shared/djank-animation/README.md` (formats).

Checked 2026-12-24 via Arch/AUR package pages (links per row).
**VERIFIED** = exact package name seen on an Arch Extra or AUR
page/search listing. **Unverified** = no exact Arch/AUR page found
in this pass; do not put that name in install docs until checked
on the machine (`pacman -Si <name>` / AUR search). CachyOS
rebuilds/mirrors Arch Extra (e.g. `kdenlive` and `gimp` seen in
`cachyos-extra-v3`, Krita in CachyOS repos), so an Arch Extra name
is expected installable on CachyOS under the same name, but only
those spot-checks are CachyOS-verified individually. AUR names
work on CachyOS the same as Arch. Versions drift; names and
licences are the durable part.

Source order (Rait, 2026-12-24): a **pacman repo package is
preferred most** — when an equivalent tool exists in the
CachyOS/Arch repos, pick the repo version. **AUR [Arch User
Repository] is very much accepted** and is opted for when a tool
is AUR-only or clearly better/newer there, including in the core
tier when it is the best fit. Review a PKGBUILD before building
it, as with any AUR package; beyond that, origin is not a ranking
criterion — maintenance and fit are. No Flatpak, ever.

## Editing is tool-based (primary path)

Rait edits DJänk animation in a tool, not by hand-editing raw
JSON/QML. Three layers, three tools:

| Layer | Primary tool | Install (CachyOS) | Editable source in repo |
|---|---|---|---|
| Mascot poses / parts | Inkscape (vector), Krita (painted/frame-by-frame) | `sudo pacman -S inkscape krita` | `shared/djank-animation/poses/*.svg` |
| Mascot loop animation | **Glaxnimate** (KDE/Qt, Lottie-first) | `sudo pacman -S glaxnimate` | `shared/djank-animation/animations/*.lottie.json` (import in Glaxnimate, save/export Lottie JSON back over the file; keep exports inside the Qt Lottie subset below) |
| Window choreography (mascot + window + screen edge) | KoollooK timeline editor (Qt6/QML, this repo) — no existing tool models a KWin window/edge | built by the deploy script; needs `qt6-declarative` + CMake + a C++ compiler: `sudo pacman -S qt6-declarative cmake` | `shared/djank-animation/animations/*.choreo.json` |

Open-edit-export-deploy, first animation:

```bash
sudo pacman -S glaxnimate inkscape krita qt6-lottie
cd ~/Devel/projects/KoollooK
bash scripts/djank-animation-deploy.sh edit minimize-drag        # choreography editor
bash scripts/djank-animation-deploy.sh edit minimize-drag --tool glaxnimate
bash scripts/djank-animation-deploy.sh edit peek --tool inkscape
bash scripts/djank-animation-deploy.sh watch                     # rebuild+preview on save
bash scripts/djank-animation-deploy.sh install                   # validate, pack, deploy, enable
```

Glaxnimate's native project format is `.rawr`; the repo keeps the
exported **Lottie JSON** as the shared source because Qt Lottie,
the builder validator and the preview all consume it directly,
and Glaxnimate imports it back for the next edit round. If a
loop outgrows Lottie round-tripping, keep the `.rawr` next to it
in `animations/` and treat the Lottie JSON as its export — the
builder only reads the JSON. Complex rigs: Blender Grease Pencil
(`sudo pacman -S blender`), baked or simplified back into the
layers above.

Verdicts: **Recommended** = in the pipeline. **Optional** = useful side tool.
**Avoid** = do not build the pipeline on it (proprietary editor lock-in,
dead, Flatpak/web-only, wrong job).

## 1. Authoring — vector, raster, frame-by-frame

| Tool | Package (verified?) | Licence | Wayland/KDE fit | Role | Verdict |
|---|---|---|---|---|---|
| Krita | `krita` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/krita/> | GPL3 (Arch page) | Excellent: KDE/Qt native | Raster painting, frame-by-frame animation, storyboards, mascot key poses; `.kra` editable source | **Recommended** — primary drawing/frame-by-frame |
| Inkscape | `inkscape` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/inkscape/> | GPL/LGPL (Arch page; binaries GPL-3.0-or-later) | Good: GTK, native Wayland | Vector authoring, clean SVG parts (ears, headphones, carrot, decks) for rigging/Lottie; CLI export | **Recommended** — primary vector source |
| Blender + Grease Pencil | `blender` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/blender/> | GPL-2.0-or-later etc. (mixed, Arch page); artwork is yours <https://www.blender.org/about/license/> | Good: native Wayland support upstream | Grease Pencil 2D, cut-out rigging with bones/constraints, compositing, video render; `.blend` source | **Recommended** — rigging/animation powerhouse, heavier UI |
| Synfig Studio | `synfigstudio` (+ `synfig` core) Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/synfigstudio/> | GPL-2.0-or-later | OK: GTK | Vector tweening, bones, cut-out; `.sif` source | Optional — capable but UI/export path weaker than Glaxnimate/Blender for Lottie/QML |
| OpenToonz | `opentoonz` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/opentoonz/> | BSD-3-Clause | OK: Qt | Studio frame-by-frame + cut-out, effects; Ghibli heritage | Optional — strong for hand-drawn shorts, overkill/complex for mascot loops |
| Tahoma2D | `tahoma2d` AUR VERIFIED <https://aur.archlinux.org/packages/tahoma2d> | BSD-3-Clause | OK: Qt (OpenToonz fork) | 2D + stop-motion | Optional — only if stop-motion wanted; AUR build cost |
| Pencil2D | `pencil2d` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/pencil2d/> | GPL-2.0-only | Good: Qt, light | Simple hand-drawn frame-by-frame, onion skin | Optional — quick sketches/animatics; Krita covers this better |
| Glaxnimate | `glaxnimate` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/glaxnimate/> | GPL-3.0-or-later | Excellent: KDE/Qt (KDE Invent upstream) | Vector keyframe animation aimed at Lottie/TGS + animated SVG; `.rawr` source | **Recommended** — main Lottie authoring tool |
| Friction | **No AUR package found** (`friction`/`-bin`/`-git`/`-graphics` checked 2026-12-24) <https://lists.archlinux.org/archives/list/aur-requests@lists.archlinux.org/thread/QGSTRHOZUGRBQBXIXIFVQXBO2QV4JMBD/?noscript>; upstream GPL-3.0, Qt/Skia, Wayland support <https://www.linuxlinks.com/friction-motion-graphics-software-vector-raster-animations/> | GPL-3.0 | Good: Qt, X11+Wayland | Motion graphics (enve fork), vector+raster keyframes, animated SVG/video export | Optional/promising After-Effects-like, but no verified install name — do not put in install docs until packaged or pinned from source; not Lottie-first |
| Natron | `natron` AUR VERIFIED (metapackage, last updated 2024-06-01) <https://aur.archlinux.org/packages/natron> | GPL | OK: Qt, dated | Node compositing/VFX, OpenFX | Avoid for mascot pipeline — compositing, not character animation; stale AUR |
| Kdenlive | `kdenlive` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/kdenlive/> (also CachyOS-verified, see header) | GPL-2.0-or-later | Excellent: KDE/Qt | Video edit, titles, Glaxnimate integration via MLT | **Recommended** for promo/Booth videos, not mascot runtime |
| GIMP | `gimp` CachyOS-verified (`cachyos-extra-v3`) <https://www.fosslinux.com/163265/must-have-foss-apps-for-everyday-use.htm>; Arch Extra name same, page not opened this pass | GPL-3.0-or-later (upstream) | Good: GTK3 Wayland | Raster cleanup, sprite touch-up | Optional — Krita preferred; keep for batch/plugin niches |
| MyPaint | `mypaint` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/mypaint/> | GPL-2.0-or-later | OK: GTK | Light painting, brush dynamics | Avoid — no animation; Krita superset |
| Darktable | not checked (out of scope by request) | GPL-3.0 | — | Photo RAW | Avoid — wrong job |
| Aseprite | `aseprite` AUR VERIFIED <https://aur.archlinux.org/packages/?K=pixel&SeB=k> | LicenseRef-Aseprite-EULA (source-available, not FOSS) | OK | Pixel-art sprite animation | Avoid as pipeline base — EULA/redistribution limits; pixel style ≠ DJänk vector mascot |
| LibreSprite | `libresprite-git` AUR VERIFIED <https://aur.archlinux.org/packages/libresprite-git> (only verified variant); GPL-2.0-only fork of last GPL Aseprite | GPL-2.0 (+MIT/BSD parts) | OK | Pixel sprite animation | Optional, pixel niche only |
| Pixelorama | `pixelorama-bin`, `pixelorama-git` AUR VERIFIED <https://aur.archlinux.org/packages/?K=pixel&SeB=k> | MIT (upstream, Godot-made) | Good | Free 2D sprite editor | Optional — same pixel niche, FOSS-cleaner than Aseprite |
| Wick Editor | No Arch/AUR package verified; web/Flathub/AppImage only in sources <https://startupstash.com/tools/wick-editor/> | GPL-3.0 | Browser | Flash-style timeline | Avoid — Flatpak/web-only path, discontinued upstream |
| TupiTube | No Arch/AUR package verified; last stable 2020 <https://en.wikipedia.org/wiki/TupiTube> | GPL-2.0-or-later | Qt, dated | Beginner 2D animation, Papagayo import | Avoid — stale, no verified package |
| Cavalry | No Linux version (macOS/Windows, proprietary, Canva account) <https://www.wares.gg/apps/cavalry> | Proprietary | None | Procedural motion design, Lottie export | Avoid — no Linux, proprietary |

## 2. Rigging / bone 2D (Spine/DragonBones alternatives)

| Tool | Package | Licence | Fit | Role | Verdict |
|---|---|---|---|---|---|
| Spine | No Arch/AUR verified; commercial editor, Linux build exists, runtime use requires editor licence <https://www.softwr.com/software/spine-2d-animation> | Proprietary (paid tiers) | OpenGL app | Industry skeletal editor + runtimes | Avoid — paid, runtime licence strings, not MIT-adoptable |
| DragonBones | No Arch/AUR verified; editor dormant/abandoned, Win/Mac <https://egmatic.com/blog/10-best-sprite-animation-software-tools-2026> | Runtime MIT; editor free/dormant | Poor | Skeletal editor + runtime | Avoid — dead editor = uneditable future |
| Spriter | No current AUR verified (2014 request only <https://bbs.archlinux.org/viewtopic.php?pid=1507683>); commercial, largely dead | Proprietary | Poor | Skeletal sprite animation, SCML | Avoid |
| Godot Skeleton2D/Bone2D | `godot` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/godot/> | MIT | Good: native Wayland | Cut-out rig prototyping, state machines, export frames/atlas; also Pixelorama's engine | Optional/**Recommended as rig sandbox** — MIT, but do not ship Godot runtime inside Plasma/KWin; export assets out |
| Blender armature + Grease Pencil / cut-out planes | `blender` (above) | GPL | Good | Full bones/IK/constraints, mesh deform, NLA state clips | **Recommended** for complex rigs (DJ scratching, ear flop physics-ish) |
| Synfig bones | `synfigstudio` (above) | GPL-2.0-or-later | OK | Vector bones/tween | Optional |
| Glaxnimate transforms/parenting | `glaxnimate` (above) | GPL-3.0-or-later | Excellent | Layer parenting, keyframed transforms → Lottie | **Recommended** for the loops that ship as Lottie (no true IK/mesh — design around it: segmented parts, squash/stretch) |
| Qt Quick/QML rig (own code) | `qt6-declarative` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/qt6-declarative/> | LGPL-3.0/GPL-3.0 (Qt) | Native | Hand-built part hierarchy (SVG/PNG parts), states, springs, audio-reactive bindings | **Recommended** — the Clippy-helper/Booth runtime rig; fully editable, no format lock-in |

## 3. Runtime formats — Lottie, Rive, shaders, KWin

| Tool | Package | Licence | Fit | Role | Verdict |
|---|---|---|---|---|---|
| Qt Lottie (`Qt.labs.lottieqt`, `LottieAnimation`, `lottietoqml`, VectorImage) | `qt6-lottie` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/qt6-lottie/> | GPL-3.0-only/LGPL-3.0-only/Qt commercial (Arch page); Qt docs: commercial or GPLv3 <https://doc.qt.io/qt-6.10/qtlottieanimation-index.html> | Native Qt Quick | QML Lottie playback; `lottietoqml` converts to hardware-accelerated QML at build time; VectorImage loads Lottie directly | **Recommended with limits** — shape layers only, no expressions, no text/images assets, frame-mode timeline, trusted input only (Qt docs). Design Glaxnimate exports inside that subset and test each file. Prefer build-time `lottietoqml` conversion where possible |
| rlottie | `rlottie` AUR VERIFIED <https://aur.archlinux.org/packages/rlottie> (0.2-5) | `custom` (AUR licence field) | C++ lib, renderer-agnostic | Fast Lottie rasteriser (Telegram heritage) | Optional fallback renderer — CPU raster + own QML item to write; ThorVG/Qt Lottie preferred |
| ThorVG | `thorvg`, `thorvg-git` AUR VERIFIED in AUR search listing <https://aur.archlinux.org/packages/?K=vector&SeB=k> | MIT | C++ lib, GPU/CPU | SVG+Lottie vector engine, expressions support | Optional/**Recommended fallback** — MIT and actively developed; AUR votes 0, so pin/vendor source rather than depend on AUR |
| Skottie (Skia) | No Arch/AUR package verified | BSD-3-Clause | C++ lib, heavy | Lottie in Skia/CanvasKit | Avoid — dragging Skia in for a mascot is disproportionate |
| dotLottie (`.lottie`) | No Arch/AUR package verified; MIT players, ZIP container bundling animations/assets/state machines <https://inspireca.design/blog/lottie-vs-rive-which-animation-tool-is-better> | MIT (players) | Web/native players, no Qt player verified | Distribution container | Optional for web/homepage only; plain Lottie JSON for Qt/KWin (Qt Lottie does not read dotLottie — unverified, assume no) |
| Bodymovin | After Effects plugin, no Linux/Arch path | MIT-ish exporter, AE proprietary | None | AE → Lottie JSON origin of the format <https://uithings.com/lottie-animations> | Avoid — no After Effects on this stack; Glaxnimate is the exporter |
| Rive runtime | No Arch/AUR package verified; C++ runtime MIT, loads `.riv`, state machines <https://rive.app/docs/runtimes/cpp/overview> | Runtime MIT; **editor proprietary/subscription, free exports carry splash** | C++17, Vulkan/OpenGL renderer to integrate | Interactive state-machine animation | Avoid as authoring base — editable source lives in a proprietary (web) editor; breaks editable-first/FOSS rule despite MIT runtime. Revisit only if Rait accepts that trade |
| Qt Rive / QML Rive | No official Qt module found — **unverified/none** | — | — | — | Avoid — would be a custom QQuickItem over rive-runtime |
| KWin QML effects (`SceneEffect`, `org.kde.kwin`) | `kwin` (Plasma, already installed; LGPL-2.0-or-later per Arch packaging) + `kpackagetool6 --type KWin/Effect` <https://blog.vladzahorodnii.com/2024/03/> | LGPL-2.0-or-later (KWin) | Native Plasma 6 Wayland | Declarative window effects in QML, package = `metadata.json` + `contents/ui/main.qml` | **Recommended** — official path for DJänk window effects; QML effect can host sprite/Lottie-converted QML |
| KWin JS effects/scripts | same `kwin`; `KWin/Script`, `KWin/Effect` javascript/declarativescript <http://develop-kde-org.melissaautumn.com/docs/plasma/kwin/> | LGPL | Native | Window-event reactions, shortcuts, shader animations (`Effect.Shader`, `animationProgress` uniform) | **Recommended** for triggers; QML effects for visuals |
| GLSL shaders (KWin shader effects, Qt `ShaderEffect`) | via `kwin` / `qt6-declarative` (above) | Own code MIT | Native GPU | Wobble, glow, carrot-sparkle, beat pulse on windows/mascot | **Recommended** — small, editable, no assets; keep uniforms driven by state/audio level |
| Qt Multimedia (`QtMultimedia`, `MediaPlayer`/`VideoOutput`) | `qt6-multimedia` + `qt6-multimedia-ffmpeg` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/qt6-multimedia/> <https://archlinux.org/packages/extra/x86_64/qt6-multimedia-ffmpeg/> | GPL-3.0-only/LGPL-3.0-only | Native Qt Quick | Bounded playback of the existing 5-second avatar animations (transparent VP9 `.webm` in plasmoid/mascot/editor/splash, white/black MP4 on fixed backgrounds) | **Recommended** — Loader-isolated in QML so a missing module/codec degrades to the still pose; alpha depends on the FFmpeg backend (verify on Queen) |
| PipeWire audio-reactive | `pipewire`, `libpipewire`, `pipewire-audio` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/pipewire/> <https://archlinux.org/packages/extra/x86_64/libpipewire/> | MIT/LGPL-2.1-or-later | Native | Capture monitor stream in Booth/helper C++, FFT/level → QML properties (bounce, ear perk, VU ears) | **Recommended** — do FFT in own C++ (deterministic, testable); reference: `cava` (MIT, repo package preferred over AUR `cava-git`) for algorithm ideas, not as a dependency |

## 4. Export, atlas, tracing, lip-sync, capture

| Tool | Package | Licence | Role | Verdict |
|---|---|---|---|---|
| FFmpeg | `ffmpeg` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/ffmpeg/> | GPL-3.0-only (Arch build) | Frames→WebM/MP4/GIF/APNG/WebP, audio mux, loudness | **Recommended** — deterministic export backbone |
| ImageMagick | `imagemagick` Arch packaging VERIFIED (PKGBUILD, licence `ImageMagick`) <https://gitlab.archlinux.org/archlinux/packaging/packages/imagemagick/-/blob/52a2028d3ccbbf4d82e8e35aed42bdf5920e08b5/PKGBUILD> | ImageMagick licence (permissive) | Atlas montage, trim, resize, format conversion in scripts | **Recommended** for scripted asset prep; prefer FFmpeg/libpng paths where exactness matters |
| OBS Studio | `obs-studio` Arch packaging VERIFIED (PKGBUILD, GPL-2.0-only, depends `libpipewire`) <https://gitlab.archlinux.org/archlinux/packaging/packages/obs-studio/-/blob/main/PKGBUILD> | GPL-2.0-only | Record Booth/KWin demos, PipeWire screen capture on Wayland | **Recommended** for demos/promo; plugins: only native/AUR-verified ones, none verified this pass — treat OBS plugins as unverified until checked |
| potrace | `potrace` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/potrace/> | GPL-2.0-or-later | Bitmap→SVG tracing (also inside Inkscape/Glaxnimate) | **Recommended** — clean up scanned/hand-drawn DJänk into vectors |
| autotrace | AUR `autotrace-git`/`autotrace-bin` referenced <https://lists.archlinux.org/archives/list/aur-requests@lists.archlinux.org/thread/UUGLNU7XTXSNMECRSNULK2SLVMRTIPKK/?sort=date>, exact current name **unverified** | GPL-2.0-or-later (upstream) | Colour bitmap tracing | Optional — potrace+Inkscape usually enough |
| librsvg (`rsvg-convert`) | `librsvg` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/librsvg/> | LGPL-2.1-or-later | SVG→PNG at exact sizes in build scripts | **Recommended**; Inkscape CLI as the heavier, more faithful alternative for complex SVG |
| Inkscape CLI | `inkscape` (above) | GPL/LGPL | Batch SVG export, actions | **Recommended** alongside librsvg |
| TexturePacker | `texturepacker` AUR VERIFIED in search listing <https://aur.archlinux.org/packages/?K=spritesheet&SeB=k> | Proprietary | Sprite atlas packing | Avoid — proprietary; own packer script is trivial for mascot frames |
| gdx-texture-packer-gui (libGDX) | `gdx-texture-packer-gui`, `-git` AUR VERIFIED <https://aur.archlinux.org/packages/gdx-texture-packer-gui> | Apache-2.0 | Atlas packing GUI/CLI | Optional — stale (2023); prefer deterministic own script + ImageMagick, atlas JSON in repo |
| Free Texture Packer | No Arch/AUR package verified | MIT (upstream, web/Electron) | Atlas packing | Avoid/unverified — web/Electron, not needed |
| gifski | `gifski` Arch Extra VERIFIED <https://archlinux.org/packages/extra/x86_64/gifski/> | AGPL-3.0-or-later | High-quality GIF from frames | **Recommended** for GIF exports (tool use only; AGPL does not infect output) |
| APNG (`apngasm`) | `apngasm` AUR VERIFIED <https://aur.archlinux.org/packages/apngasm> (plain source sane; orphan `-bin` avoid) | LGPL | APNG assembly | Optional — FFmpeg can emit APNG |
| WebP (`libwebp`, `img2webp`/`cwebp`) | `libwebp` Arch Extra VERIFIED via package search <https://archlinux.org/packages/?name=libwebp> | BSD-3-Clause + patent grant | Animated WebP export | **Recommended** for web/homepage loops; Qt/KDE support good |
| Papagayo / Papagayo-NG | No Arch/AUR package verified; unmaintained since ~2017 per secondary source | GPL (upstream) | Phoneme lip-sync timing | Avoid — use Rhubarb or hand-key mouth shapes |
| Rhubarb Lip Sync | No Arch/AUR package verified; MIT, CLI TSV/XML/JSON mouth cues, OpenToonz/Spine integrations <https://github.com/despossivel/rhubarb-lip-sync> | MIT | Automatic mouth-shape track from voice WAV | Optional/**Recommended if DJänk speaks** — pin upstream binary/source with hash; Estonian phonemes: use phonetic recogniser + manual fix, test first |

## Recommended DJänk pipeline

Editable-first, every shipped artefact regenerable from repo sources by script:

1. **Draw parts** — Inkscape SVG part library (body, ears, headphones, arms,
   carrot, decks; named layers/ids, one file per pose family) + Krita `.kra`
   for painted/frame-by-frame specials (scratch smears, blink, laugh).
   Trace scans with potrace/Inkscape trace. Sources in git; SVG is the master.
2. **Animate loops** — Glaxnimate (`.rawr` in git) importing the SVG parts →
   export **Lottie JSON restricted to the Qt Lottie subset** (shape layers,
   no expressions/text/images). Complex rigs (IK arms on decks) prototyped in
   Blender Grease Pencil/cut-out, then either baked to frames or simplified
   into Glaxnimate/QML part animation. Godot only as a rig sandbox if needed.
3. **Runtime — helper & Booth (Qt6/Kirigami C++/QML)** — primary: own QML part
   rig (SVG parts via VectorImage/`rsvg-convert` PNGs at build time) with
   states (idle, bounce, scratch, notify, sleep), springs and PipeWire-driven
   audio level/FFT from Booth's C++ — this is the only path that is fully
   interactive, audio-reactive and editable. Lottie loops play via
   `qt6-lottie` `LottieAnimation`, or better converted at build time with
   `lottietoqml`/`qt_target_qml_from_lottie` for GPU rendering.
4. **Runtime — KWin effects** — QML `SceneEffect` package
   (`kpackagetool6 --type KWin/Effect`) reusing the same part/Lottie-converted
   QML at small size + GLSL shader effects for window wobble/glow; JS KWin
   script only for window-event triggers/shortcuts. No compiled KWin plugin
   (ABI churn), no Godot/Rive runtime in the compositor.
5. **Export/distribution artefacts (scripted, deterministic)** — FFmpeg +
   gifski + libwebp for GIF/APNG/WebP/WebM previews and homepage; Kdenlive for
   edited promo video; OBS (PipeWire capture) for live demos. Sprite atlas, if
   a surface needs one, packed by an own script (ImageMagick montage + JSON
   manifest in repo), not TexturePacker.
6. **Speech (later)** — Rhubarb mouth-cue JSON (pinned, hashed) driving mouth
   part swaps in the QML rig; hand-fix Estonian timing.

Why: every master format (SVG, `.kra`, `.rawr`, `.blend`, QML, GLSL, JSON) is
open and re-editable on CachyOS from Arch Extra packages; no Flatpak, no
proprietary editor, no runtime licence; MIT adoption is clean for own code
(Qt/KWin/Glaxnimate are GPL/LGPL tools — output artwork/code stays Rait's;
Qt Lottie module itself is GPLv3/commercial, so keep it dynamically linked as
a system package and note the licence in the app docs).

### Fallback

If Qt Lottie subset limits bite (export looks wrong in `LottieAnimation`):
first `lottietoqml` build-time conversion; if still wrong, render that loop
with **ThorVG** (MIT, AUR `thorvg` verified but 0 votes — vendor/pin source
in-repo) behind a small `QQuickItem`, keeping Glaxnimate/Lottie JSON as the
editable master. If Glaxnimate itself stalls: Blender Grease Pencil →
frame sequence → FFmpeg/atlas/QML `AnimatedImage`/sprite, SVG parts unchanged.
Never fallback to Rive/Spine/DragonBones editors — they trade the editable
master for a proprietary/dead one.

### Unverified — check on Castle before documenting installs

Friction packaging (no AUR package found), `autotrace-git` details,
Papagayo/Rhubarb/TupiTube/Wick packages (not in AUR),
dotLottie-in-Qt-Lottie support, and each Glaxnimate→Qt-Lottie export's visual
fidelity (per-file test, not assumed).


## AUR mining (2026-12-24, actively surveyed)

AUR was mined by search term (animation/vector/sprite/pixel/
lottie/tween/storyboard/lip sync/rigging) and by candidate name.
Best additions, all in the installer manifest:

| Package | Origin | Role | Verdict |
|---|---|---|---|
| `obs-pipewire-audio-capture` <https://aur.archlinux.org/packages/obs-pipewire-audio-capture> | AUR | PipeWire audio sources in OBS | **Recommended** for Booth/demo capture — AUR-only best fit, plain variant sane over `-bin`/`-git` |
| `gpu-screen-recorder` <https://archlinux.org/packages/extra/x86_64/gpu-screen-recorder/> | repo | Low-overhead screen recording | **Recommended** for demos (repo; AUR GTK/Qt frontends optional) |
| `python-glaxnimate` | AUR | Scripted Lottie generation | Optional, helpers |
| `rlottie`, `libresprite-git`, `apngasm` | AUR | See tables above | Optional fallbacks/niches |
| `cava` | repo | Audio-reactive reference | Optional (repo preferred over `cava-git`) |

Repo-preferred `-git` variants exist for glaxnimate/inkscape/
krita/blender/kdenlive/opentoonz/pencil2d — the repo builds win
unless a needed fix is only in git. Not found in AUR (checked):
Friction, Rhubarb, Papagayo, TupiTube, Wick, DragonBones,
Spriter, free-texture-packer, Cacani/RoughAnimator/FlipaClip/
Storyboarder/Moho/Rive/Spine editors. `davinci-resolve` is in AUR
and popular but proprietary — optional only on explicit say-so,
never pipeline base. Capture stack (peek, kooha, flameshot, satty,
grim/slurp, xdg-desktop-portal-kde, wf-recorder) is repo — good.

## Installing the tools

`scripts/install-animation-tools.sh` installs the surveyed tools on
CachyOS from the single-source manifest
`shared/animation-tools/tools.json` (verified package names only,
from the tables above; avoid-verdict tools — aseprite,
texturepacker, natron, mypaint — are not in the manifest at all).
Native packages only. Source order: a pacman repo package is
preferred most; AUR is very much accepted and is opted for when a
tool is AUR-only or clearly better/newer there, including in the
core tier when it is the best fit. Install order follows that: the
repo batch goes through `sudo pacman -S --needed …` first, then the
AUR batch through a detected helper (`paru`, then `yay` — detected,
never assumed, never bootstrapped by the script). AUR packages build
from PKGBUILDs; review them when the helper shows them, as with any
AUR install. Run the script as your normal user, never as root: it
uses sudo internally for repo packages and the helper as you.
Already-installed packages are skipped (`pacman -Q`); if a batch
fails it is retried package by package so the summary names exactly
what failed, with a nonzero exit code. Install runs log to
`~/.local/state/koollook/install-animation-tools.log`
(`$XDG_STATE_HOME` honoured, `--log FILE` overrides; `--dry-run`
writes no log).

On Queen or Castle, from the repo checkout:

```bash
cd ~/Devel/projects/KoollooK
bash scripts/install-animation-tools.sh --list     # tool/package/origin/groups/purpose
bash scripts/install-animation-tools.sh --check    # installed/missing, everything (exit 1 if any missing)
bash scripts/install-animation-tools.sh --dry-run  # exact core commands, changes nothing
bash scripts/install-animation-tools.sh --dry-run --all
bash scripts/install-animation-tools.sh --core     # install the core tier (default)
bash scripts/install-animation-tools.sh --all      # core + every optional verified tool
bash scripts/install-animation-tools.sh --group video   # one group; repeatable
```

`--yes` skips the script's confirmation prompt; pacman/the helper
still show their own prompt and totals. `--check`, `--list` and
`--dry-run` accept the same `--core` / `--all` / `--group NAME`
selection (`--list`/`--check` default to everything, install and
`--dry-run` default to core).

Tiers and groups (package names; origin in `--list`):

| Selection | Packages |
|---|---|
| `--core` (default) | glaxnimate, inkscape, krita, qt6-lottie, qt6-declarative, qt6-multimedia, qt6-multimedia-ffmpeg, ffmpeg, librsvg, potrace, gifski, libwebp, imagemagick — the DJänk pipeline set |
| `--all` | core plus blender, synfigstudio, opentoonz, pencil2d, kdenlive, godot, pipewire, libpipewire, obs-studio, gimp, tahoma2d, pixelorama-bin, thorvg, gdx-texture-packer-gui |
| `--group vector` | glaxnimate, inkscape, librsvg, potrace, synfigstudio |
| `--group raster` | krita, imagemagick, opentoonz, pencil2d, gimp, tahoma2d, pixelorama-bin |
| `--group 3d` | blender, godot |
| `--group video` | ffmpeg, gifski, kdenlive, obs-studio |
| `--group runtime` | qt6-lottie, qt6-declarative, qt6-multimedia, qt6-multimedia-ffmpeg, godot, pipewire, libpipewire, thorvg |
| `--group helpers` | ffmpeg, librsvg, potrace, gifski, libwebp, imagemagick, gdx-texture-packer-gui |

Disk size: Blender, Krita and Kdenlive are large installs; the core
tier is comparatively modest. No sizes are quoted here because they
drift with versions and what is already installed — check the
download/install totals in the pacman (or helper) prompt before
confirming, and use `--dry-run` plus `--check` first on a tight
disk.

Uninstall: get the exact names from
`bash scripts/install-animation-tools.sh --list`, then remove with
pacman (AUR-installed packages are registered in the pacman
database too), reviewing the removal list before confirming:

```bash
sudo pacman -Rs <names>
```
