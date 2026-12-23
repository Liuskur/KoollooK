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
