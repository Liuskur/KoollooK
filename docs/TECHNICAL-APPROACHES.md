# Technical approaches — KoollooK / Porgand widgets

Durable playbook for widget work in this repo and future Porgand
widgets. Each approach records the problem it solves, when to apply
it, the anti-pattern it avoids, and its current status here. Release
mechanics live in `docs/RELEASING.md`; this file is the reasoning
behind them, kept so the next widget starts from the lessons instead
of relearning them.

Provenance note: several approaches were adopted on 2026-12-23 after
reviewing Cir0cuit/plasma-terminal-widget, a GPL-2.0-or-later Plasma
terminal widget. Ideas and patterns only — no code or text was copied
into this MIT-licensed repo. That boundary is itself approach §8.

## 1. Updating while Plasma is running

**Problem.** Get New Widgets / Discover replace a plasmoid's files on
disk while plasmashell keeps running. The running shell caches the
package folder listing, so a widget instance created (or popup first
opened) after the update reads the new `main.qml` but cannot import
a file that did not exist in the previously installed release — it
shows an error until Plasma restarts. Users may skip releases, so
"new" means missing from any earlier release. Likewise a pre-existing
widget keeps the old config-entry list, so a newly added `cfg_*`
value can read as `undefined` in the running shell. Separately,
KPackage only replaces installed files when the new package
`Version` is strictly higher; without a bump an update can report
success while old files stay.

**Approach.**

- `main.qml` and the full representation may only import or load
  files that every earlier release of that plasmoid already had.
- Settings/config pages are exempt: each config dialog gets a fresh
  QML engine, which sees new files.
- A genuinely new file in the running widget is either inlined into
  an existing file for one release, or loaded through a `Loader`
  whose failure shows a placeholder asking for a Plasma restart.
- New config entries are read defensively as possibly undefined
  (`cfg.newThing || fallback`; explicit `=== undefined` where
  `false`/`0` are legitimate values).
- kcfg entries are never renamed, removed, or repurposed — stored
  settings are keyed by entry name. Add new, leave old readable.
- New defaults reproduce previous behaviour.
- Any shipped change, metadata included, bumps the plasmoid
  `Version`.

**Anti-pattern avoided.** "It works after a restart" shipped as the
update experience; silent no-op updates from a forgotten version
bump; settings silently reset by a renamed entry.

**Status.** Rules in `docs/RELEASING.md`; version-bump rule applied
2026-12-23 (all 9 plasmoids). Existing widgets already read several
config values defensively (e.g. weather station, STT clip phrases);
a full defensive-read audit per widget is future work. Runtime
behaviour of a store update mid-session is unverified here — the
nested-Plasma test (§3) is where it gets exercised.

## 2. Graceful degradation for optional/helper/native parts

**Problem.** A widget whose helper binary, optional module, or
native engine is missing currently tends to fail as Plasma's generic
"error loading QML file" box, or worse, silently look idle — the
user cannot tell "not installed" from "stopped", and the config
dialog may not even open.

**Approach.**

- Isolate the optional part behind a `Loader` +
  `Qt.createComponent(...)` so its load failure is data the widget
  can render, not a fatal import. Distinguish "optional part
  missing" from other load errors in the message.
- In-widget: `PlasmaExtras.PlaceholderMessage` (or
  `Kirigami.InlineMessage` where Kirigami is already imported) naming
  what is missing and the next step (install X, then reopen/restart).
- Config pages must open without the optional part and say what is
  unavailable: `Kirigami.InlineMessage` at the top of the page.
- All access to the optional part goes through one isolating file,
  so the rest of the widget never imports it directly.
- If a native/helper half ever ships separately from the QML
  package, add a version handshake: a required-version constant in
  the package, the installed half reporting its version, and
  per-feature "what waits for the update" notes keyed by version, so
  a package updated ahead of its engine degrades feature-by-feature
  with an explanation instead of breaking.
- Probe, don't infer: a helper's presence is checked explicitly
  (e.g. `test -x` in the existing poll command), never deduced from
  empty output, which also means "installed and idle".

**Anti-pattern avoided.** Error box as UX; missing-vs-stopped
ambiguity; config dialog held hostage by a missing helper;
version skew between package and engine failing silently.

**Status.** Implemented 2026-12-23 for the helper-dependent widgets:
STT tray and STT Clip probe `~/.local/bin/koollook-stt` in their
existing poll, show an InlineMessage with the install step, and
disable the actions that need the helper. Wavebar (audioviz) shows
a stale-pipeline notice when its audio pipeline produces nothing
(missing parec/python/device) instead of freezing silently. No
native half exists yet, so the version handshake is documented
design, not code. Config-page InlineMessage for STT Clip is future
work (its config page edits phrases/commands, which stay meaningful
without the helper, so it was left alone). All QML changes are
static-checked only; runtime verification pending on Queen.

## 3. Runtime and update-route testing

**Problem.** Syntax and contract tests cannot catch a widget that
fails to load in a real shell, a config dialog that throws, or an
update route that silently downgrades. The test machine (Queen)
becomes the first compiler.

**Approach.**

- Nested-Plasma load test: hidden session with private HOME/XDG,
  private D-Bus, KWin virtual backend, own plasmashell; install
  each plasmoid into the private home, add it to a desktop
  containment and open its config dialog via `evaluateScript`,
  screenshot each, and fail on QML errors/warnings in the shell log
  that reference our plasmoids. Cleanup kills only its own PIDs.
  AT-SPI reading of the widget/config text is the next step when
  screenshots stop being enough.
- Update-routes matrix, each route in a private HOME/XDG:
  fresh install, upgrade, repeat install, store-first (newer files
  on disk behind the installer's back), downgrade refusal,
  uninstall, uninstall-again. Assert installed versions and that a
  refusal changed nothing (hashes), not just exit codes.
- Container matrix (Fedora/Debian/Ubuntu/Arch, rootless podman) is
  the optional outer layer when install scripts grow distro-specific
  behaviour; not before.
- Every harness gets `--help`, `--dry-run` (plan + preflight, runs
  nothing) and a preflight that names missing tools and exits 2.

**Anti-pattern avoided.** Manual-only verification; testing the
happy install path and none of the update paths users actually hit.

**Status.** `tests/nested_plasma_load.sh` and
`tests/update_routes.sh` added 2026-12-23, syntax- and
dry-run-checked in an environment without Plasma/kpackagetool6;
runtime unverified until run on Queen. Container matrix: future
work, deliberately not built yet.

## 4. Install/update script hygiene

**Problem.** Install scripts run on user machines, often pasted from
instructions. Failure modes: running as root installs into root's
home; a missing tool fails mid-install with a trace; an older
checkout silently downgrades a store-updated widget; plasmashell
restarts (killing widget state/sessions) without being asked;
snapshot pushes strip executable bits so `./script.sh` dies with
Permission denied.

**Approach.**

- Refuse root with a clear message (widgets belong to the desktop
  user). Preflight required tools up front, naming what's missing.
- Downgrade refusal: compare repo/bundle plasmoid versions against
  installed ones before installing anything; refuse with the
  deliberate-downgrade path named. `kpackagetool6 --upgrade` never
  compares versions, so the guard is ours to write.
- Restart handling: `--restart` / `--no-restart` flags, ask on a
  terminal when neither is given, default to not restarting, and
  make the flag reach every layer that reloads the shell (an
  unconditional reload deep in the installer makes `--no-restart`
  a lie).
- Print old -> new version and the changelog entries since the old
  version, next to the restart decision.
- Invoke scripts via `bash script.sh` everywhere (exec bits do not
  survive snapshot pushes); a contract test enforces it.
- Mind umask/permissions on anything installed system-wide: files
  readable only by root are a broken install for the shell.

**Anti-pattern avoided.** Silent downgrade, root-home installs,
surprise restarts, mid-install tool failures, exec-bit roulette.

**Status.** Implemented: `scripts/check-downgrade.sh` wired into
`scripts/install.sh`, `update.sh`, and (embedded, since it ships
standalone) the release-bundle installer; refuse-root + preflight
in `update.sh`/`scripts/install.sh`; `--restart`/`--no-restart`/ask
with `KOOLLOOK_NO_RELOAD` reaching the installer's reload;
changelog slice on update; fixture tests for the guard. The
release-bundle installer also had an EXIT-trap bug making
successful installs exit 1 — fixed and covered by the bundle
simulation. Runtime on Queen unverified.

## 5. KDE Store release discipline

**Problem.** The store is a second update channel with its own
semantics: multiple files per entry can reinstall the old file while
recording the new version; entry version and file version are
separate fields; the description renders as plain text; store-first
updaters may arrive at the repo before the release is there.

**Approach.** Exactly one file per entry (replace, never add);
version set on entry and file, matching `metadata.json`; land on
`main` and tag before uploading to the store; read the entry back
via the OCS API (`api.kde-look.org/ocs/v1/content/data/<id>`)
checking version, changed date, changelog, single download; keep
each description as an in-repo source file written for plain-text
rendering (paragraph per line, no Markdown, `&&` shows escaped);
fill the entry changelog every version.

**Anti-pattern avoided.** Store serving the old file under the new
version number; mangled descriptions; update instructions pointing
at a repo that doesn't have the release yet.

**Status.** Documented in `docs/RELEASING.md` 2026-12-23. No store
entries published yet, so the OCS read-back is procedure, not yet
practised. Per-unit description source files: create with the first
store submission for each unit.

## 6. Metadata completeness and plugin IDs

**Problem.** `metadata.json` is the widget's public face in the
store, Get New Widgets, and Plasma's About UI. Missing
`BugReportUrl`/`Copyright` or a placeholder author is invisible
until a user needs it. Plugin IDs are forever: renaming one orphans
existing installs and their settings. A minimum-API claim wider
than what was tested is a promise nobody verified.

**Approach.**

- Required fields enforced by contract test: Id, Name/Description
  EN+ET, Authors naming Rait Liiv with original-author credits kept,
  Website, License, Version (x.y.z), Category, Icon, BugReportUrl,
  Copyright, `X-Plasma-API-Minimum-Version`.
- New widgets get reverse-DNS IDs under a domain we control.
  Existing `com.koollook.*` IDs are never renamed, whatever we
  think of them now.
- `X-Plasma-API-Minimum-Version` claims no wider than tested;
  `EnabledByDefault` only with a stated reason.

**Anti-pattern avoided.** Placeholder authorship, unreachable bug
reports, ID renames breaking users, untested compatibility claims.

**Status.** Implemented 2026-12-23: all 9 plasmoids gained
BugReportUrl + Copyright, Authors fixed (STT's "Koollook" ->
Rait Liiv; Tamás Máté's original-author credit kept where present),
`tests/test_metadata_contract.py` enforces the contract including
negative tests. Note: most plasmoids claim Plasma 6.0 minimum but
are developed/tested on 6.6+; narrowing the claim or testing on
6.0 is an open decision, recorded here rather than silently
changed. No `EnabledByDefault` anywhere currently.

## 7. Panel/desktop duality, sentinel defaults, provenance, disclosure

**Problem.** A desktop widget dropped into a panel, a setting that
invents a parallel default instead of inheriting the user's KDE
config, derived artwork without machine-readable provenance, and
release notes that don't say what was actually tested — each is a
small betrayal of the user's setup.

**Approach — duality checklist per widget:** formFactor-aware
`preferredRepresentation` where panel and desktop genuinely differ;
`switchWidth`/`switchHeight` so the shell knows when to collapse;
`Plasmoid.backgroundHints` matching what the widget draws;
`toolTipMainText`/`toolTipSubText`; `Plasmoid.icon`;
`Plasmoid.contextualActions` mirroring any existing menu/actions;
a compact representation that is useful, not a shrunken full one.

**Approach — sentinel defaults:** empty/unset means "inherit the
user's existing KDE/system configuration" (Plasma Style, locale
units, system location where appropriate). Invent no parallel
default. Changing an existing default follows §1: new entry or
behaviour-preserving default, never a silent change for existing
users.

**Approach — provenance:** derived components carry REUSE-style
`.license` sidecars (`SPDX-FileCopyrightText` +
`SPDX-License-Identifier`) next to the derived files, a credits
table naming upstream, licence and local modifications, and
unresolved provenance is labelled unresolved, never asserted.

**Approach — disclosure:** every release states tested-on (distro,
Plasma/Qt, Wayland/X11, scaling) and not-tried, plus AI-assistance
where it applies. Template in TESTERS.md.

**Anti-pattern avoided.** Panel-broken widgets, settings fighting
the system config, provenance by folklore, implied testing that
never happened.

**Status.** Audit 2026-12-23 (table below). Safe subset implemented:
tooltips + `Plasmoid.icon` for the seven widgets missing them,
planisphere `switchWidth/Height`. Digital Clock deliberately
untouched (stock parity; its tooltip/actions already exist).
Contextual actions exist only where actions already existed (clock
mask, STT) — no invented menus. Sentinel-default opportunities are
documented in the table, not changed: weather/planisphere location
deliberately does not read System Settings location (documented
product decision in their READMEs); temperature unit and clock
style already inherit. Provenance sidecars added for Stone-derived
styles, Willow-derived decoration SVGs, kdecoration-kde2, KWin
Aurorae QML; Willow author and wallpapers KoollooK-1..7 remain
unresolved in `theme/CREDITS.md`. Disclosure template added to
TESTERS.md.

### Audit table (2026-12-23, from main.qml/config reading; runtime unverified)

| Plasmoid | Panel/desktop | backgroundHints | Tooltip | Contextual actions | Sentinel-default opportunity | Degradation |
|---|---|---|---|---|---|---|
| audioviz | full only, no compact; switch 8x8 | NoBackground | added 2026-12-23 | none (no menu to mirror) | sourceMode mic/output — no system default to inherit | stale-pipeline notice added |
| calendar | full only, no compact; switch 12x12 | NoBackground | added | none | holiday region via KHolidays (inherits) | Plasma calendar plugins assumed; no fallback |
| digitalclock | compact + popup, stock parity | default (stock) | yes (locale date) | mask toggle | follows Plasma Style + locale (done) | stock-parity; untouched |
| hora | compact + full; switch 8x6 | NoBackground | added | none | location shared with muhurta | none needed (pure computation) |
| muhurta | compact + full; switch 8x6 | NoBackground | added | none | location shared with hora | none needed |
| planisphere | full only, no compact; switch added 14x14 | NoBackground | added | none | planet-name language inherits locale (done); location deliberate | none needed |
| stt | compact (tray) + popup; switch 8x8 | default (tray) | yes | start/stop/toggle/send/delete | helper path fixed ~/.local/bin | helper-missing notice added |
| sttclip | compact + full; switch 10x8 | NoBackground | added | none (buttons in popup) | phrases have defaults; helper path fixed | helper-missing notice added |
| weather | compact + full; switch 10x8 | NoBackground | added | none | temperature unit; station deliberate (not system location) | network failure state exists in model; unverified |

## 8. Future native-engine template (documented, not built)

**Problem.** Some future widget may need compiled code (performance,
a real terminal, audio). The QML package alone cannot install a
system-wide QML module: Get New Widgets writes only into the user's
home, off plasmashell's import path. A split package/engine design
then has two halves that update on different channels and skew.

**Approach, when that day comes.**

- Prefer a `QQuickPaintedItem` (or scene-graph item) living in
  plasmashell's own scene graph over an embedded helper window: it
  moves, clips, stacks and scales with the applet and renders at
  device pixel ratio. No helper process, no second compositor.
- Build the module with `qt_add_qml_module`; ask Qt for
  `QT_INSTALL_QML` (qmake/qtpaths) — never guess lib vs lib64 vs
  multiarch paths per distro.
- Ship a version file beside the plugin and report the version to
  QML; pair with the §2 handshake and per-feature outdated notes.
- Fix install permissions explicitly; a strict umask must not leave
  the module readable by root alone.
- Distribution: prefer a native distro package (pacman/AUR on
  CachyOS, apt/.deb on Debian; Porgand policy is no Flatpak) over
  sudo build scripts. If a build script is unavoidable, it gets
  the §4 hygiene in full.
- Licence boundary: patterns may be learned from GPL projects;
  code may not move from GPL into MIT widgets. Vendored code keeps
  its licence, marked local patches, and a modifications list.

**Anti-pattern avoided.** Helper-window widgets that fight the
shell; per-distro path guessing; silent package/engine skew;
licence contamination by copy-paste.

**Status.** Document only. No native half exists; STT's helper is a
separate accessibility-pack binary, which is why §2's probe exists.
Revisit when a widget genuinely needs compiled code.

## 9. Second-batch adoption (items 1–5, 8–10)

### 1. Effective-value config audit

Fallback chain used throughout: configured-valid → inherited/system-valid
→ safe default. Stored config is never rewritten by merely opening a
config page; a value is only written when the user picks one.

| Plasmoid / page | Finding | Action |
|---|---|---|
| audioviz ConfigGeneral | Combo/spin aliases; main.qml clamps on read (16-96 bars etc.) | Documented, no change |
| calendar ConfigGeneral | `cfg_firstDayOfWeek` aliased raw to combo; hand-edited out-of-range showed blank/wrong while main clamps 0-6 (fallback Monday) | Fixed: combo shows clamped effective value, writes only on activation |
| calendar ConfigHolidays | Region checkboxes from stored list | No inherit toggle; no change |
| digitalclock ConfigClockAppearance | Text Automatic/Manual: empty font + size 0 already mean system font/Automatic in main, placeholder shows system family — switching modes does not jump | Documented lossless, no change |
| digitalclock ConfigClockAppearance | `use24hFormat` raw combo index; invalid value blank while main treats non-0/1 as region defaults | Fixed: display effective (0/1/region) |
| digitalclock ConfigCalendar | `firstDayOfWeek + 1` unclamped (-1 = locale) | Fixed: clamped display |
| digitalclock ConfigKoollooK | Mask font empty/0 = theme; placeholder + "Automatic" + preview already show effective | Documented, no change |
| digitalclock ConfigTimeZones | "Local" vs system zone already effective-checked | No change |
| hora/muhurta/planisphere ConfigGeneral | `cfg_location/latitude/longitudeDefault` were ""/0/0 while kcfg defaults are Tallinn/59.43696/24.75353 — reset-to-defaults would jump to null island | Fixed defaults to kcfg values (shared ConfigLocation + vendored copies) |
| planisphere ConfigGeneral | Planet-name language invalid → index 0 "auto" display, stored value untouched until pick | Documented effective, no change |
| stt | No config page / no kcfg at all | Nothing to fix; see item 10 deferral |
| sttclip ConfigGeneral | Commands JSON: empty/corrupt falls back to built-in hard commands in main (never handed to daemon) | Documented, no change |
| weather ConfigGeneral | Temperature unit already clamped; location aliases had no `cfg_*Default`, so reset defaults were undefined vs kcfg Tallinn/BBC source | Fixed: defaults added matching kcfg |
| shared ConfigAppearance (7 plasmoids) | Style/appearance combos clamped; spinboxes range-bound; paste-style deserialize clamps every field | Documented, no change |

Deferred: a true font picker (vs family text field) for clock/mask —
needs Plasma/Kirigami font-dialog runtime verification on Queen;
current empty=inherit behaviour is already lossless.

### 2. Per-instance isolation + visibility-gated timers

Shared/global state audit: the only `.pragma library` is
planisphere `planetNames.js` — constant tables + pure functions, no
mutable state, safe to share across instances. `astronomy.js` is
vendored upstream (own global), read-only use. No QML singletons.
All other state is per-PlasmoidItem properties; DataSources, timers
and models are instance-owned. Known intentional cross-instance
sharing: STT/sttclip read the same clip/status files and helper —
that is the product design (one dictation clip), not a leak.
Weather engine sources are shared by Plasma's weather engine by
source id; per-instance config still selects its own source.

| Timer | Gate |
|---|---|
| audioviz paint 33ms | Was always running → now `fullRep.visible` |
| audioviz watchdog/reconnect | Kept: pipeline liveness, backoff + stop (item 4) |
| calendar debounce/initial load | One-shot, kept |
| digitalclock 250/1000ms | Kept: panel clock must tick while visible; compact is the product |
| CalendarPopup 30s | Was always → now `root.visible` (shared + vendored) |
| hora/muhurta TimeBoard 15s | Already `root.visible` |
| planisphere sky 60s | Was always → now `skyCanvas.visible` |
| stt poll 500ms / sttclip 400ms | Kept: compact icon/clip state; in-flight guard prevents shell pile-up |
| weather refresh 15min + model watchdog/fallback | Kept: compact shows temperature; one-shot guards |
| LiquidGlass 16ms | Already gated on solidMode/active/visible/size |
| ConfigAppearance status, search debounces | One-shot, kept |

`tests/nested_plasma_load.sh --two-instances <id>` adds a second
instance with different config (digitalclock mask, weather
location, calendar first day; other ids default config) for
runtime isolation checking. Script-checked only; runtime
unverified until Queen/Castle.

### 3. Shell quoting

Canonical helper `shared/shellquote.js`; main.qml files carry
identical inline copies (store-update rule: no new imports in
main/full representation). `tests/test_shell_quoting.py` asserts
byte-identity, unit-tests the function in node against a real
shell (metacharacters, quotes, newline, unicode), and statically
scans for unquoted concatenation into connectSource/exec/
connectedSources with an allowlist (weather engine sources are
ion ids, not shell; audioviz vizCmd is quoted + clamped ints).
No unquoted interpolation was found in executable commands.

### 4. Lifecycle guards

- audioviz: watchdog backoff already existed; now stops after 5
  consecutive stale cycles, shows a named failure message and a
  "Restart visualizer" action instead of respawn-looping forever.
  Any valid data resets the counter. Teardown disconnects source.
- stt: start while helper missing names the missing helper path;
  helper present but not listening within 4s shows a named error
  (whisper binary/model) instead of silent stopped. Start is
  user-triggered only — no respawn loop exists to guard.
- sttclip: send/delete while helper missing names the helper.
- Deferred teardown: poll timers stopped and in-flight reload
  source disconnected on destruction (stt/sttclip/audioviz).
- Placeholder clip text sits on theme background in stt/sttclip.
- Deferred: distinguishing signal-killed vs clean exit of the
  viz/STT processes — Plasma5Support executable DataSource exit
  signalling is not verified on target; stale/watchdog handling
  already treats both as finished. Verify on Queen before coding.

### 5. Idempotent uninstall + build recovery

`scripts/uninstall.sh`: per-user, refuses root, `--dry-run`/`--help`,
kpackagetool6 removal when listed, not-installed = exit 0, works
without a manifest (repo list or built-in list), prunes only the
empty plasmoids parent, keeps config and STT state.
Build recovery: kdecoration-kde2 in `theme/install.sh` already
configured in a fresh mktemp dir; now retries once from a clean
build dir and always removes build dirs. STT helper has no build
step (bash + install.sh copy, idempotent; commands JSON only
created when absent). No other native build scripts exist.

### 8. Static analysis + SPDX

`scripts/check-shell.sh` runs shellcheck when present, else prints
a skip message and exits 0. `tests/test_static_analysis.py`
covers the skip/run path, SPDX scope (plasmoids/**/*.qml,
scripts/*.sh, tests/*.py, shared/**; exclusions: JSON, .po,
.license-sidecar vendored files, theme assets, vendored
astronomy.js with in-file upstream MIT notice) with a negative
fixture, and uninstall dry-run/root-refusal.
SPDX audit before this batch: 8/38 plasmoid QML, 7/8 scripts/*.sh
and 5/12 shared sources lacked headers; all were unambiguous MIT
and now carry `SPDX-License-Identifier: MIT`.

### 9. Least-leak defaults + PlainText

No default was changed: every candidate was either already the
least-leak choice or a deliberate product default whose change
would alter behaviour for new installs without a leak argument
strong enough to override. Stored config is untouched either way.

| Default | Assessment |
|---|---|
| audioviz sourceMode=1 (output, not microphone) | Least-leak already |
| realtimeRefraction=false (all glass widgets) | Least-leak already |
| planisphere showSkyLabels=false, planetNameLanguage=auto | Already off / local locale only |
| hora/muhurta/planisphere/weather location=Tallinn coords | Deliberate product default; weather fetches for that place, no user location sent |
| weather provider=bbcukmet source preset | Network fetch is the widget's purpose; no account/personal data |
| calendar enabledCalendarPlugins=holidays+astronomical | Local Plasma plugins, no network identity |
| digitalclock mask off, holidayCountry=EE, wheelChangesTimezone=true | Mask off is least-surprise; wheel tz is stock parity |
| sttclip custom commands empty, hard phrases only | Least-leak already; no command runs until user adds one |
| stt (no config) | Helper only listens on explicit start/toggle |

PlainText added where user/file/process/location-derived strings
render in labels: stt clip + audio sources, sttclip clip + custom
command names, weather location/error/forecast labels, calendar
event titles + month event text, TimeBoard location, planisphere
body labels. Weather station search already had PlainText.

### 10. Focus restoration + shortcut opt-out

No plasmoid binds keyboard shortcuts (no Shortcut/Keys handlers
except search-field Up/Down navigation), so no shortcut opt-out
config was added — adding kcfg for a non-existent binding would
be dead config. Deferred until a widget actually binds keys.
Focus: stt Start/Audio-sources buttons now `Qt.NoFocus` like
Delete/Send already were, so clicking them cannot steal keyboard
focus from the dictation target. Location search (shared) and
weather station search return focus to their search field after a
mouse pick. Calendar/clock take no keyboard input.

## 10. Konsole colour schemes: anchors first, contrast as a gate

`theme/konsole/` holds `KoollookEesti.colorscheme` (dark) and
`KoollookLiwi.colorscheme` (light), named after the KDE colour
schemes they pair with. They live in their own folder, not in
`theme/color-schemes/`: that folder is the `.colors` namespace that
`scripts/check-palette.py` and the packaging loop treat as KDE
schemes, and mixing two formats with near-identical names invites
exactly the wrong file being installed to the wrong place. The
layout rule is one folder per installable kind (`sddm/`, `plymouth/`,
`color-schemes/`, now `konsole/`).

Design starts from the palette anchors, not from a terminal palette
generator. Eesti: blue-black background `#0C1017` (never pure black —
pure black kills the blue identity and makes every other colour
shout), soft white text `#E9EEF5` from `palette.json`, Estonian blue
`#0072CE` as the hue family for ANSI blue. Liwi: white field,
Livonian green `#1C6638` as structure (intense foreground, ANSI
green), purple `#5E2B97` as accent (ANSI magenta), text `#22301F`
from `palette.json`. Where an anchor cannot be a text colour at
accessible contrast — `#0072CE` on `#0C1017` is roughly 3.9:1 — the
hue is kept and the lightness moves (`#4D9DE0` normal, `#7DBFF2`
intense); the exact anchor still appears where it is not body text,
namely selection in the KDE scheme. Konsole scheme files define no
selection colours, so selection follows the profile/KDE scheme and
the two stay in sync by construction rather than by duplication.

Contrast is a mechanical gate, not an eyeball judgement, per the
deterministic-first doctrine: `tests/test_konsole_schemes.py` parses
both files, requires every section Konsole reads
(Background/Foreground × normal/faint/intense, Color0–7 ×
normal/faint/intense, General), validates each `Color=` triple, and
computes WCAG contrast of every text colour against the background.
Everything must reach AA 4.5:1 — including faint variants, which are
desaturated towards the background but never below AA, because
"dim" in a terminal still carries information (comments, inactive
panes, timestamps). Two exceptions are named in the test with their
reason: ANSI black on a dark background and ANSI white on a light
field cannot reach AA without becoming mid-grey, which would break
the meaning programs assign to black and white (black backgrounds,
white text on coloured blocks). Those two (and their faint forms)
must still clear a 2.5:1 distinguishability floor, and their intense
forms clear AA outright. On the light scheme, intense means deeper,
not brighter: emphasised text gains contrast instead of losing it.
`Opacity=1` and no wallpaper: translucency or an image behind text
makes the contrast numbers fiction, so the schemes do not offer it;
users who want blur set it in their profile, knowingly.

Packaging follows the per-unit rule: one
`koollook-konsole-<Name>-<ver>.tar.gz` per scheme (`.colorscheme`,
its `.license` sidecar and `LICENSE` at the root), covered by the
existing `koollook-*.tar.gz` glob in `SHA256SUMS` and the suite
bundle with no extra plumbing. There is no KPackage type for Konsole
schemes, so install is a plain copy to
`${XDG_DATA_HOME:-~/.local/share}/konsole/` in `scripts/install.sh`,
and the release notes must say so instead of implying Get New works.

## 11. Release templates: same questions, every unit

`docs/RELEASING.md` §Templates carries the changelog entry, README
checklist, screenshot set and store-description order. The point is
not bureaucracy; it is that the failure mode of hand-written release
text is omission, and omission is invisible to the writer. A template
turns "did we mention the restart?" into a bracket that is either
filled or consciously deleted. Three choices are worth recording:

- Changelog entries are before/after pairs from the user's seat,
  with the changed halves/units named explicitly. In a monorepo
  shipping twenty units, "fixed the clock" is ambiguous in a way
  "digitalclock + Liwi scheme" is not, and store-first updaters see
  only their unit's entry.
- Troubleshooting rows quote the exact error text. Users search the
  string they see; a paraphrase ("a permission error may occur")
  matches nothing and helps nobody. Rows are grown from real reports.
- The screenshot set is fixed (desktop, panel, edit mode, config,
  then feature shots) with a naming scheme, because comparable
  listings are how a user chooses between units, and a standard set
  makes a stale or missing shot obvious at review time. No personal
  files in frame is a privacy rule, not an aesthetic one.

## 12. Document-only approaches for terminal-adjacent widgets

Recorded here so the next terminal-like plasmoid starts from these
decisions instead of rediscovering them. None of this is built yet.

### Font discovery quality

A terminal widget's font setting is only as good as its picker.
Prefer fonts fontconfig reports as monospace (`spacing=100`) and
that actually contain the glyphs the widget renders (box drawing,
arrows, Estonian diacritics ä ö ü õ š ž). A proportional font in a
cell grid, or a mono font missing `õ`, degrades silently into
misalignment and tofu. So: enumerate via fontconfig rather than a
hardcoded list, filter to monospace, verify a probe string's
coverage before offering a family, and fall back to the system
monospace default (`QFontDatabase::systemFont(FixedFont)` in Qt
terms) rather than a named family that may not exist on the user's
distro. Store the family name only; size in points, never pixels,
so scaling changes do not strand the setting.

### Transient state is not persisted

Scroll position, selection, search text, a half-typed command, the
current working directory of a shell the widget spawned for a
one-off command: none of these belong in saved configuration.
Persisting them resurrects stale state on the next login (a search
for a string from last week, a cwd that no longer exists) and, worse,
can persist things the user never meant to keep, like a pasted
token in a command line. The rule: config holds what the user chose
in the settings dialog; everything the session accumulated dies with
the session. If a feature seems to need remembered state, it needs a
deliberate opt-in setting, default off, named for what it remembers.

### Reserved-gutter scrollbar

A scrollbar that appears on hover and overlays text shifts nothing
but hides the last columns exactly when the user reaches for it; a
scrollbar that appears and pushes text reflows the terminal grid and
can rewrap output. Reserve the gutter permanently: the text area is
always narrower by the scrollbar width, the bar fades in the gutter
when scrolling is possible, and the column count never changes
because a scrollbar showed up. The cost is a few pixels; the gain is
that `COLUMNS` is stable and nothing under the bar is ever hidden.

### Wheel-delta accumulation

High-resolution wheels and touchpads emit many small deltas; a
notched wheel emits one large delta. Treating each event as one
scroll step makes trackpads fly and notched wheels crawl, and
discarding sub-line remainders makes slow scrolling never move.
Accumulate deltas in a fractional accumulator, emit whole lines as
they accumulate, keep the remainder for the next event, and reset
the accumulator on direction change so a reversal responds
immediately instead of first paying back the old direction's debt.
In alternate-screen programs, forward the same accumulated lines as
arrow keys or mouse-wheel reports according to the program's mode,
never both.

### Child-environment hygiene

A widget that spawns a shell owns that child's environment, and the
desktop session's environment is not a terminal's. Set explicitly:
`TERM` to a value the widget truly implements (claiming
`xterm-256color` while mishandling its sequences breaks programs in
ways users blame on the programs), `COLORTERM=truecolor` only if
24-bit colour is really rendered, and `COLORFGBG` to match the
actual scheme (light vs dark) so programs that pick palettes from it
choose correctly — a dark `COLORFGBG` under the Liwi scheme gives
unreadable defaults. Remove session leftovers that mislead children
(stale `WINDOWID`, another terminal's `KONSOLE_*` variables), set
`PWD` to the intended start directory rather than inheriting
plasmashell's, and never pass through variables the widget itself
used for secrets. Login-shell fallback: if the user's shell from
`/etc/passwd` is missing or not executable, fall back to `/bin/sh`
and say so in the widget, instead of a dead pane; and decide
deliberately whether the shell is a login shell (`-l`) — login
shells reread profile files and can be slow or noisy, non-login
shells may miss the user's PATH setup. Default to the user's
configured shell as a non-login interactive shell, with a setting
for login mode, and document the difference in the README keys/
settings tables.

### Read-only log-tail preset (castle-watch / Hermes pane)

A desktop pane that only watches a log should be incapable of
typing into it. Preset for a plasma-terminal-widget-style plasmoid
(values are examples — adjust the log path to the machine):

```ini
# Example preset: watch a log, never write to it.
startupCommand=tail -n 200 -F ~/.local/state/hermes-bridge/logs/castle-watch.log
readOnly=true
showHeader=false
showScrollbar=true
scrollOnOutput=false
fontFamily=monospace
colorScheme=KoollookEesti
```

Why each value: `tail -F` (capital F) follows by name and survives
the date-rotating log being replaced, where `-f` would keep reading
the rotated-away file; `-n 200` bounds the initial dump so opening
the desktop does not replay a day of logs. `readOnly=true` means
keystrokes cannot reach the process — a stray focus plus typing must
not be able to interrupt the tail or, if the command is ever changed,
the watched service. No header: the pane is ambient, its title is
the log itself. `scrollOnOutput=false` so scrolling back to read an
error is not yanked to the bottom by the next line; new output
arriving while scrolled back is the normal case for a watch pane.
The path is a pattern to adjust per machine, not a promise about
where any given install writes its log.

## 13. Pending CI checks: qmllint and CodeQL

Two checks are wanted but not yet wired, recorded here so their
absence is a decision on file rather than an oversight. qmllint over
the plasmoids' QML would catch syntax and some type errors before a
user's Plasma does — the deterministic checker we already run is a
floor, not a ceiling — but it needs the right import paths for
Plasma/Kirigami modules or it drowns in false "module not found"
warnings, so it lands only once it can run clean. CodeQL over the
Python and shell tooling would give the scripts the same static
scrutiny the QML gets; it needs a workflow file, which the GitHub
app cannot push (no workflows permission), so it arrives via the
signed-in browser route like the existing workflow, as its own
change with its first run watched. Until both exist, the contract
tests and palette/contrast checkers are the gate, and release notes
must not claim lint or CodeQL coverage we do not have.


## 14. DJänk animation: split architecture, mirrored decisions

**Problem.** A mascot window-transition animation needs four things
no single scripted KDE mechanism provides together: transforming
the real window, drawing a sprite, enumerating outputs (free-edge
choice), and calling D-Bus. JS effects transform but cannot draw,
call D-Bus or list outputs; QML `SceneEffect` draws but takes over
the whole screen scene; KWin scripts see outputs and call D-Bus but
must not move real geometry; C++ effects do all of it but are
exact-KWin-version-locked and system-installed.

**Approach.** Split by capability, mirror the decision
deterministically: JS effect (window) + KWin script (edge/trigger)
+ layer-shell helper (mascot) + plasmoid/assistant service
(thoughts/delivery). Effect and script share a byte-identical pure
logic block (edge selection, hash probability, cooldown, timeline
phases) with parity tests, because they have no direct channel;
the output layout reaches the effect as config JSON via the
assistant service. Entrance phase doubles as sync slack. Close/
minimize are notifications, not vetoes — cap timelines, respect
reduced motion (`AnimationDurationFactor=0`) and
`skipsCloseAnimation`, grab roles with `force=false`. Notifications:
never replace or silently mirror the daemon (no public presenter
API); own service + forward to stock. Editing is tool-based
(Glaxnimate/Inkscape/Krita + own choreography editor); raw JSON/QML
is the storage, not the primary editing surface. Full design,
integration map and Queen checklist: `docs/DJANK-ANIMATION.md`.

**Anti-pattern avoided.** Fullscreen scene takeover for an everyday
transition; probability rolls that desync mascot and window;
daemon replacement breaking history/DND; hand-edited JSON as the
only way to tweak an animation.

**Status.** Implemented 2026-12-24 with unit/static/contract tests
(edge layouts, decision parity, schema negatives, deploy dry-run/
rollback fixtures, QML checker). Runtime on Plasma 6.8 unverified
pending the Queen/Castle checklist; C++ effect is documented
phase 2.
