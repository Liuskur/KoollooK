# KoollooK / Porgand icon plan

Decision (2026-12-17): create our own icons and symbolic icons, based on
the ones currently selected in the theme. The griffin artwork is
self-made, based on the Livonian Order (Livonian branch of the Teutonic
Knights) griffin symbol; the griffin is Porgand's default icon.

## Current state

- `icons/Koollook` ships only brand icons: `apps/` + `places/`
  (griffin / start-here variants, 16–256px + scalable), `Inherits=breeze,hicolor`.
- Everything else the desktop shows comes from Breeze via inheritance.
  "Currently selected" = the Breeze icons Porgand/KoollooK defaults
  actually surface (panel, Dolphin, System Settings, Discover, tray,
  file types in the default profile).

## Plan

1. **Inventory**: list icon names actually used by the default
   Porgand/KoollooK profile (look-and-feel layout, plasmoids, default
   apps, mimetypes, places, actions, status/tray, symbolic variants).
   That list, in priority order, is the redraw queue — not all of Breeze.
2. **Style**: KoollooK geometry and palette — elephant-bone gold
   (#e7bf7e), teal, charcoal; griffin-derived shapes where natural
   (wing/ear curves), flat with subtle depth matching the glass theme.
   Redrawn from scratch as our own artwork, using the selected Breeze
   icons only as the functional/semantic reference (what each icon must
   communicate), not traced copies.
3. **Symbolic set**: monochrome `*-symbolic` variants following
   ColorScheme (currentColor classes), legible at 16px, for panel/tray/
   headerbars. Accent-sensitive where KDE supports it.
4. **Masters & pipeline**: SVG masters in `icons/Koollook/src/`
   (griffin vector master first — currently only 512px PNGs), scripted
   export to 16/22/24/32/48/64/128/256 + scalable, `index.theme`
   directories extended per context (actions, mimetypes, status, devices
   as they land). Build script: extend `build-icons.sh`.
5. **QA**: 16px legibility check, dark/light/accent variants, missing-icon
   audit against the inventory, `gtk-update-icon-cache`/KDE cache refresh
   in install.
6. **License**: own artwork under MIT (consistent with KoollooK);
   Breeze remains the inherited fallback and is credited in CREDITS.md.

## Order of work

1. Griffin vector master + start-here family
2. Places (folders, home, trash, network) — most visible in Dolphin
3. Core apps in the default profile (files, browser, terminal, settings,
   discover/package installer, music, engineering tools)
4. Mimetypes for common Estonian-citizen documents (PDF, office, eID
   containers .asice/.bdoc/.sce, archives, images, audio)
5. Actions + status/symbolic tray set
6. Devices and the long tail, by inventory frequency
