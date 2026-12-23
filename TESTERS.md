# Koollook tester pack (GitHub Releases)

Plasma 6. Installs into **this user’s** `~/.local` (no root). You choose what to install.

## From a GitHub Release

Download either:

- `koollook-0.7.6.tar.zst` — everything + chooser `install.sh`
- only the pieces you want (`com.koollook.*.plasmoid`, `koollook-colors-*.tar.zst`, `koollook-splash-*.tar.zst`, wallpapers, …)

```bash
tar -I zstd -xf koollook-0.7.6.tar.zst
cd koollook-0.7.6
chmod +x install.sh
./install.sh                 # asks yes/no per piece
# or:
./install.sh --planisphere --weather
./install.sh --theme --dotted
./install.sh --splash        # Plasma splash, wordmark KoollooK
./install.sh --all           # files only; does not restyle your session
./install.sh --all --apply   # also switch colors/icons/Koollook title bar
```

`--apply` is optional. **Koollook Dotted** is a separate title bar (`--dotted`).
Wallpapers 1–7 are large; skip them unless you want those images.

Restart Plasma if the UI does not update:

```bash
kquitapp6 plasmashell; kstart plasmashell
```

Then: Add Widgets → Koollook. Window Decorations → **Koollook** or **Koollook Dotted**.

## Runtime load test (nested Plasma, does not touch your desktop)

From a KoollooK clone on a Plasma 6 machine:

```bash
bash tests/nested_plasma_load.sh --dry-run   # plan + tool preflight, runs nothing
bash tests/nested_plasma_load.sh             # all 9 plasmoids
bash tests/nested_plasma_load.sh --only com.koollook.digitalclock
```

Expected: one `ADDED com.koollook.<name>` line per widget, then
`PASS: 9 widget(s) loaded in nested Plasma, no KoollooK QML errors`.
The session is private (own home, D-Bus and KWin virtual display);
your real desktop and settings are untouched. On failure it prints
the output directory with `plasmashell.log`, per-widget evaluate logs
and screenshots — paste the FAIL lines plus the matching log excerpt
into the bug report. Missing tools are listed by the preflight
(exit 2, nothing run).

## Tested-on disclosure (fill per release)

Honest state beats implied coverage. Every release note / store text
carries this block, filled with what was actually run:

```
Tested on: <distro + Plasma/Qt versions, Wayland/X11, scaling,
  which widgets, install/update route used>
Not tried: <e.g. X11, fractional scaling, multi-monitor, panel use
  of desktop widgets, store update while Plasma runs>
Built with: AI coding agent implementation under human direction
  and review (DJänk + Rait Liiv), where that applies.
```

Current honest state (2026-12-23): widgets developed and used on
CachyOS / KDE Plasma 6.8 (Queen, ThinkPad W530) and Castle;
Estonian translations complete; nested-Plasma load test and
update-routes test exist but their first runtime run is pending.
Not tried: X11, fractional scaling, multi-monitor panel layouts,
KDE Store update while Plasma runs, Plasma 6.0–6.5 (metadata
minimum claims 6.0 for most widgets — see
docs/TECHNICAL-APPROACHES.md §6).
