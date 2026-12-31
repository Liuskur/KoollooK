# Changelog — Koollook Widgets

## Unreleased

- Planisphere dev tools README quick start (2026-12-31, Rait): prominent reproduce-the-lanes-picture section with exact Queen/CachyOS fish commands (pull, lanes --uranus-max-alt 50 --out qt39.png, xdg-open; sudo pacman -S python-pyside6 if PySide6 missing) plus full-look variant command

- Planisphere dev tools in repo (2026-12-31, Rait): tools/planisphere-dev/planisphere_dev.py -- look-generating render harness in real Qt QML Canvas (PySide6 offscreen), one command for full sky look (lane tiers, Moon phase/darkness/tilt, Sun glow, logarithmic horizon fade, rise/set endpoints), moon-grid, clip-bug before/after, lanes, and node profile modes; geometry extracted at runtime from main.qml marker blocks so tool and widget stay in sync; README with examples. This is the harness class that found the 0.7.35 clip-quadrant pie wedge (never carry a Canvas clip across transforms; reproduce visual bugs in the real renderer)

- Planisphere 0.7.39 (2026-12-31, Rait): per-body default track-height tweaks baked into base lane heights, config track height stays 100% for all bodies (King twiddled values: Mercury 90%, Venus 95%, Jupiter 90%, Saturn 95%, Neptune 105% of their 0.7.38 tier heights; Sun/Moon/Uranus/Mars unchanged) — default lane peak heights as fractions of tier 1 (twice Uranus' astronomical lane height, capped 0.95R): Uranus 1.00, Neptune 0.945, Jupiter 0.90, Saturn 0.855, Mars 0.81, Venus 0.7695, Mercury 0.729; Sun=Moon highest 90-degree lane. User track height % scales the new base. Qt Canvas render-verified lane peak heights in px

- Planisphere 0.7.38 (2026-12-31, Rait): absolute track-height tiers, correcting 0.7.37 per-body factors (King: picture showed wrong heights for Saturn/Neptune) — default lane peak heights are now absolute: Sun=Moon highest 90-degree lane (h=R); Uranus=Jupiter at twice Uranus' astronomical lane height 2R(1-cos maxAltUranus), capped 0.95R below Sun/Moon; Saturn=Neptune at exactly 0.90x that tier; Mercury=Venus=Mars at 0.81x. Config track height stays 100% for all bodies and scales the tier height; pathAlt derived via acos(1-h/R) so angular span/pacing and below-horizon endpoints follow. Qt Canvas render-verified tier peak heights in px

- Planisphere 0.7.37 (2026-12-31, Rait): default track-height hierarchy baked into base lane heights, config track height stays 100% for ALL bodies (King correction) — Uranus base lane height x2.0 vs its old base, Saturn shares x2.0, Neptune/Jupiter x1.8 (10% lower), Mercury/Venus/Mars x1.62 (10% lower again), Sun x1 on the 90-degree outer arc and Moon default track height same as Sun (highest): Moon base lane becomes 90 degrees like Sun instead of the old midpoint (90+maxPlanetAlt)/2. User track height % (default 100, range 10-200) scales from the new base (combined factor = base factor x pct/100, lane clamped at 90 degrees), so existing stored 100s are the new defaults automatically and customised percentages scale the new base; no migration. Qt Canvas render-verified with new defaults (Moon/Sun outer lane, hierarchy visible)

- Planisphere 0.7.36 (2026-12-31, Rait): Moon lit part brighter (second disc draw, 'lighter' at 0.55, polygon-masked, before the shadow overlay — shadow unchanged, dark side stays dark, fully dark at darkness 100, earthshine faint at 62); track start/end sunk below the horizon so at the rise/set instant the body's top edge is at the horizon (centre hy+sz, drawn disc half-box incl. size zoom) and the disc emerges/sinks through the horizon gradient instead of popping in centre-on-horizon — endpoint angles asin(cos(pathAlt)-sz/R) / pi-asin(...), peak and azimuth pacing unchanged, angular span widened, lane arcs drawn between the extended endpoints, drawing gate is frac in [0,1] (nothing before rise/after set), separation clamp allows centre-below-horizon endpoints; horizon fade logarithmic instead of linear (erase alpha ln(1+9t)/ln(10), 17 sampled stops, endpoints exact 0 at scrubber top / 1 at tabloids top, fast dissolve then faint about-to-rise tail). Real Qt Canvas render-verified (PySide6 offscreen)

- Planisphere 0.7.35 (2026-12-30, Rait): Moon pie wedge root cause finally found with real Qt Canvas rendering (PySide6 offscreen harness replicating the exact paint sequence) — NOT the gradient, NOT the arc disc mask (0.7.34 polygon mask changed nothing on Queen, as King reported). The outer sky clip rect(0,0,W,tabTop) is reinterpreted by Qt Canvas in the current user space: after the Moon paint translate(ox,oy)+rotate(tilt), the clip became the quadrant x>0,y>0 around the Moon centre, masking the smooth shadow gradient to a straight-edged pie sector (axis-aligned quadrant without rotation; negative-origin rect proof renders smooth). Fix: sky clip rect removed entirely; bodies paint unclipped, horizon fade through the scrubber strip unchanged, and everything at/below the tabloids top edge is erased with destination-out after the body loop. Qt-render-verified smooth crest at darkness 0/62/100, phases 45/90/261/280/315, with red overlay + horizon fade in sequence. Shadow geometry/darkness/tilt unchanged

- Planisphere 0.7.34 (2026-12-30, Rait): Moon pie wedge at darkness 100% fixed — root cause was not the gradient geometry (render harness: 0.7.33 alpha profile at phase 280/100% is a smooth ramp 0.05/0.15/0.29/0.46/0.62/0.78/0.90/0.98/1.00 across the disc) but the rotated full-circle arc clip masking the shadow to the disc, which on Queen degenerated to a quarter-disc sector: straight radii 90 deg apart aligned with the bright-limb tilt, apex at disc centre, gradient visible inside the sector (sector-clip simulation reproduces King's screenshot shape exactly; 0.7.33 install verified on Queen, not stale). Disc mask is now a 72-gon polygon and the gradient fills a rect inside it — no arc path in the Moon shadow paint, so no sector can form at any darkness 0-100%; red horizon overlay mask hardened the same way. Shadow geometry/darkness mapping unchanged (deep dark side still reaches alpha 1.0 at 100%, crest band 0.55 disc radii at every darkness)

- Planisphere 0.7.33 (2026-12-30, Rait): Moon shadow overlay decisively bigger + broad gradient — King on 0.7.32: "No its still the pie" (full-dark plateau + narrow 0.095-radii gradient cliff, no visible change at tonight's near-quarter phase). Shadow radius 1.3 -> 1.8 disc radii, gradient plateau shortened 0.88 -> 0.50 shadow radii then smoothstep to 100% transparent at the edge, so the crest band (alpha 0.9 -> 0.1) widens 0.095 -> 0.55 disc radii (5.8x): a broad soft shadow ramping across most of the disc, no plateau edge visible. Offset recalibrated to -cos(phase)+1.35 radii (half-alpha contour at 0.75 shadow radii exactly on the true terminator midpoint, through disc centre at quarter; 0 at new with alpha-weighted dark 0.998/no bright ring, 0.64 crescent, 1.35 quarter, 2.06 gibbous, 2.35 full with alpha ramp near full unchanged). Render harness tonight phase 264 tilt -24 before/after + alpha profile (0.00/0.46/1.00 at u -0.1/+0.1/+0.2 before, 0.18/0.49/0.66 after); alpha-weighted dark crescent 0.84/true 0.85, quarter 0.43/0.50, gibbous 0.09/0.15. Moon darkness intensity (default 62), waxing/waning, bright-limb tilt, earthshine, red horizon overlay unchanged

- Planisphere 0.7.32 (2026-12-30, Rait): Moon shadow overlay a bit bigger to counter the crest trade-off — shadow circle radius 1.0 -> 1.3 disc radii (chosen by render harness over 1.1/1.2/1.45), offset recalibrated to -cos(phase)+1.222 radii with a smoothstep near-new blend to 0 at new moon (0 at new, 0.52 at crescent, 1.22 at quarter with the half-alpha contour through the disc centre, 1.93 at gibbous, 2.22 at full, alpha ramp near full unchanged), gradient stops unchanged in shadow radii (plateau to 0.88, smoothstep to 100% transparent at the edge; crest band 0.073 -> 0.095 disc radii). Render-measured vs 0.7.31: crest curvature deviation RMS crescent 0.070 -> 0.011 radii, quarter 0.175 -> 0.169; bright limb ring at new gone (alpha-weighted dark 0.884 -> 1.000, dark limb alpha 0 -> full); alpha-weighted dark crescent 0.85/true 0.85, quarter 0.41/0.50, gibbous 0.07/0.15. Moon darkness intensity, waxing/waning, bright-limb tilt, earthshine, red horizon overlay unchanged

- Planisphere 0.7.31 (2026-12-30, Rait): Moon crest via offset-shadow technique (King's design) replacing layered terminator passes — dark overlay is a circle the same size as the Moon disc, centre offset toward the dark side by max(0, -cos(phase)+0.86) radii (0 at new, 0.86 at quarter, 1.57 at gibbous, 1.86 at full with max alpha ramped 0.62->0 as illuminated 0.90->0.995), masked to the disc by the clip, radial gradient full dark to 0.88 shadow radii then smoothstep to 100% transparent at the shadow edge, so the crest is always a smooth gradient arc. Half-alpha contour 0.08 radii dark-ward of the true terminator midpoint; alpha-weighted dark area measured crescent 0.84/true 0.85, quarter 0.43/0.50, gibbous 0.09/0.15. Darkness intensity configurable (moonDarknessPct, default 62 = current look, 0 = no overlay, 100 = fully dark centre, edge still transparent; EN+ET). Waxing/waning, bright-limb tilt, earthshine, red horizon overlay unchanged

- Planisphere 0.7.30 (2026-12-30, Rait): Moon crest wedge fixed — terminator feather rebuilt: 24 layered passes across a 34%-of-radius band centred on the true terminator (was 14% expanding only into the lit side with a back-loaded alpha ramp, 0.62 -> 0.34 within 0.05 radii, so near quarter phase the near-straight terminator rotated diagonal by the bright-limb tilt read as a razor "pie piece" wedge). Cumulative darkness is now a smoothstep: full 0.62 deep in the dark side, half at the terminator, ~0 at the lit edge; perceived terminator position, phase geometry/area, tilt, earthshine unchanged

- Planisphere 0.7.29 (2026-12-30, Rait): Moon terminator feathered — dark phase overlay drawn in 14 layered passes shifting the terminator ellipse into the lit side, darkness ramping 0 at the band's lit edge to full rgba(8,10,18,0.62) deep in the dark side across 14% of disc radius (min 2.5 px); replaces shadowBlur inside the disc clip, which left the interior terminator razor sharp ("pie piece cut off"). Waxing/waning, bright-limb tilt, red horizon overlay unchanged

- Planisphere 0.7.28 (2026-12-30, Rait): configurable refresh timer (refreshIntervalSec, default 60 = minute-aligned full-minute positions as before; below 60 smooth sub-minute updates at actual time incl. seconds, above 60 aligned to interval boundaries, reschedules live); per-body size zoom for all 9 bodies (sizePct<Body>, default 100%, 10-300%, on top of planetScale/bodyScale, disc cap 0.6R->0.9R so 300% shows at wall size, Sun zoom feeds arc fit partially, Sun 300% cap-limited); per-body arc track height (trackHeightPct<Body>, default 100%, 10-200%, peak height R(1-cos pathAlt) scaled and pathAlt' derived back so angular span/pacing across the track changes accordingly, Sun clamps at 90 deg). Config page grouped per body (size + track height) + refresh spinbox, EN+ET; defaults reproduce 0.7.27 exactly

- Planisphere 0.7.27 (2026-12-30, Rait): horizon gradient re-geometry — bodies fully drawn down to the scrubber top edge (0% erase), fading through the scrubber strip to 100% transparent at the tabloids top edge; canvas clip extended to tabloids, visible scrubber draws over the semitransparent tail by design. Sun gradient thinner/smaller (glow radius 2.4->1.65*sz, alphas 0.50/0.26/0.10 -> 0.42/0.18/0.06, yellow wash zero at 1.25*sz, red overlay zero at 1.0*sz). Moon crest: continuous phase — full-moon disc base with translucent dark overlay (rgba(8,10,18,0.62), earthshine faintly visible) on the non-illuminated part, terminator half-ellipse from true MoonPhase, bright-limb tilt from Sun position angle (clamped +-80 deg), replacing the 8 phase PNGs (only Moon4 loaded)

- Packaging fix (2026-12-30, Rait): build-translations.py processes only the explicit PLASMOID_IDS repo/package set (mirrors package.sh package_one list, contract-tested equal) instead of globbing plasmoids/com.koollook.* — a leftover com.koollook.djankassistant directory (removed 2026-12-27, untracked files surviving git pull) had no .po, failed translations and silently aborted package.sh before dist/ rebuilt, so Queen kept installing stale 0.7.23 ("changes not applying"). Stray dirs now warn loudly and are ignored; a listed plasmoid missing its .po still fails, and package.sh now says packaging aborted / dist stale on translation failure

- Planisphere 0.7.26 (2026-12-30, Rait): time scrubber transparency setting (Configure -> Planisphere, 0% current look, 100% completely hidden incl. hover label; visual only — hover/wheel/click-reset and horizon geometry unchanged). Scrubber has no background rectangle and does not clip the sky (canvas clip at scrubBar.y does); hiding it also removes track/handle overlap of a sinking disc's faded tail. ET string included

- Planisphere 0.7.25 (2026-12-30, Rait): Sun peak yellow wash + rise/set red overlay are radial gradients fading inward-to-outward instead of flat fills inside a hard 0.98*sz clip — the half-opaque sharp-edged ring around the disc (PNG fills ~0.71 of half-box) is gone, wash merges into the outer glow as one falloff, hues/centre alphas unchanged. Horizon fade strengthened for wall size: band clamp(R*0.16, 18, 110) px, 85% erased at the horizon line (was 44px cap / 55%)

- Planisphere 0.7.24 (2026-12-29, Rait): arc traversal paced by normalised azimuth instead of time fraction — endpoints exact (0 at rise, 1 at set), lanes/two-layer Sun-Moon dominance/separation untouched, markers crawl at the edges and hurry over the top; time fraction kept for Sun/Moon horizon overlays, fallback to it on polar/missing rise-set. Horizon is now a gradient fade band (bodies dissolve into the horizon instead of a flat razor cut; horizon line/ticks redrawn crisp, labels/clock/tabloids unaffected). Sun gets a soft radial-gradient glow behind the disc (PNG is disc-only, no baked halo; brighter toward zenith, redder/dimmer at horizon, alpha to zero, no sharp edge). Contract tests for azimuth endpoints/wrap/fallback/pacing + gradient presence

- DJänk animation work removed (2026-12-27, Rait); to be reworked later. Mascot art in theme/mascot stays

- KoollooK dark backgrounds (2026-12-25, Rait): window background #1d1d27, button background #16162e — already the scheme values, now pinned as palette tokens windowBackground/buttonBackground + widget KoollookColors windowBackground/buttonBackground, checker + contract tests

- KoollooK dark selection colors (2026-12-25, Rait): selection background #e8be74 gold, selection text #154640 dark teal (contrast 6.08), selection inactive text elephant yellow #e7bf7e, other inactive text #808590; tooltip background #353945 / text elephant confirmed; hover/accent stays griffin-teal, light selection unchanged; palette tokens selectionBackground/selectionText/selectionInactiveText, widget KoollookColors selectionColor/selectionTextColor/selectionInactiveTextColor, checker + contract tests

- KoollooK dark colors (2026-12-25, Rait): window text #fffad4, button text #fcfcbe, view text #efebe3, tooltip text elephant yellow #e7bf7e (tooltip background unchanged, contrast 6.67); palette tokens windowText/buttonText/viewText/tooltipText, checker + contract tests

- Planisphere 0.7.23 (2026-12-25, Rait): revert 0.7.22 Saturn fine/high-contrast stripes — looked worse and crashed/hung the planisphere on Queen; Saturn rendering restored exactly to 0.7.21

- Planisphere 0.7.22 (2026-12-25, Rait): Saturn disc stripes finer + higher contrast like Jupiter (72 fine bands, alternating belt/zone contrast push, 110 thin dark/light latitude stripe lines, stronger streaks/chevrons/grain; disc only — darker Hubble-style rings unchanged). Moon/Neptune untouched. Simulation-rendered large/widget/small, iterated, visually verified before push

- Planisphere 0.7.21 (2026-12-25, Rait): Saturn redrawn after ESA/Hubble heic2312a reference look (procedural only, image not embedded) — pale-gold disc, red/orange/yellow northern bands, near-white equator, pale blue-grey south, faint ring spokes both sides, shallower ring rotation, smaller disc-to-ring ratio, softer fully-lit limb and ring shadow; rings darker grey-tan than the reference's bright white. Moon/Neptune untouched. Simulation-rendered large/widget/small, iterated, visually verified before push

- Planisphere 0.7.20 (2026-12-25, Rait): Saturn closer to photoreal planet artwork — 36 soft-blended spherical latitude bands (sin-latitude foreshortening, wavy multi-harmonic edges), fine latitude-following turbulent streaks + chevron wisps + photographic grain, oval storms with swirl rims, north polar hexagon hint, thin curved ring shadow, stronger terminator/atmosphere rim; rings 56 textured bands from a C/B/Cassini/A/Encke brightness profile with along-ring shading. Moon/Neptune untouched. Simulation-rendered large/widget/small, iterated 3 rounds, visually verified before push

- Planisphere 0.7.19 (2026-12-25, Rait): Saturn procedural redrawn at artwork detail to sit with the other planet PNGs — 20 wavy latitudinal bands, deterministic turbulent streaks, oval storms, ring shadow on disc, limb darkening/terminator with upper-left highlight, crisp rim, 17 shaded ring bands (C/B/A rings, Cassini division, Encke gap), circular undistorted disc, tilt-variant ring openness; Neptune rod removed — soft wavy bands only (no straight streak) and the true-position leader/dot geometry helper no longer drawn (looked like a rod attached to nudged bodies); separation stays invisible. Simulation-rendered and visually verified large/small before push

- Planisphere 0.7.18 (2026-12-25, Rait): moon no longer translucent during rise/set — full opacity always, fade removed entirely; dynamic red overlay horizon window narrowed (ends faster on moonrise, starts later on moonset); Saturn exchanged for a better one — skewed PNG variants (disc squashed into an ellipse, black spot artifact) no longer painted, clean procedural circular disc + parametric ring ellipses by tilt variant, undistorted, no transparent hole

- Planisphere 0.7.17 (2026-12-25, Rait): moon dark tint root-caused — phase map swapped new/full (Moon0 dark new-moon artwork drawn at full moon; pixel-checked Moon0 mean RGB ~22 vs Moon4 full ~123), map fixed [0,3,2,1,4,7,6,5]; black overlay layer removed from dynamic red rise/set effect, red/orange kept exactly and applied to Moon too; moonrise/moonset gradually translucent (smoothstep alpha ramp by arc frac, full opacity well up), no black tint

- Planisphere 0.7.16 (2026-12-25, Rait): moon tint removed — earthshine lift, elephant rim, and horizon tint gone, moon image rendered as-is

- Planisphere 0.7.15 / Weather 0.7.12 / Calendar 0.7.12 (2026-12-25, Rait): Moon never fully black (earthshine lift + elephant rim), Saturn transparent disc hole filled with cream disc base, Neptune bright streak artifact replaced by clean procedural disc; one Celestial bodies track transparency setting (Taevakehade jälje läbipaistvus, default 87%, legacy per-body keys migrated/synced) instead of three; planet names/size labels renamed Celestial bodies (Taevakehad); canvas fill function + config removed entirely; celestial positions/clock computed arithmetically for the full current minute, timer aligned to minute boundary; glass/plasma Appearance settings always visible (no style-based hiding) in planisphere/weather/calendar; Weather wallScale now scales by inner box after frame padding and daily/hourly rows shrink to fit (no content under bottom edge)

- Planisphere 0.7.14: horizon line below the arc (plus end/zenith ticks) follows Sun track transparency instead of fixed alpha — 100% hides it, default 87% look unchanged
- Planisphere 0.7.13: track transparency actually reaches 100% invisible — outer sky arc (Sun lane) follows Sun transparency instead of fixed 0.20 alpha, lanes skip stroking at alpha 0, repaint on alpha binding change (not only kcfg signals, cached-schema safe), config spinboxes bound to cfg values. Alpha: 100%→0, 0%→1, default 87%→0.13

- Planisphere 0.7.12 (2026-12-25, Rait): planet/Sun/Moon track line transparency % configurable separately (0 opaque … 100 invisible, default 87 = previous 0.13 alpha), EN+ET config spinboxes, additive kcfg keys, bodies/labels unaffected

- Color coherence all widgets (2026-12-24, Rait): one role system everywhere — elephant yellow #e7bf7e dark-theme white substitute (foreground/icons/titles), griffin-teal #00d3b8 selection/hover/accent only, tooltip darker yellow #cfa14e. TimeBoard (Hora/Muhurta) off-white foreground -> elephant; Planisphere scrubber/labels/tabloid white -> elephant with teal hover handle; shared KoollookColors griffinTeal/tooltipYellow/selection/hover tokens, card tint elephant; LiquidGlass default tint elephant. Calendar/Weather/Planisphere 0.7.11, Wavebar/Hora/Muhurta/STT Clip 0.7.10; STT/Digital Clock already theme/elephant-coherent, unchanged. Contract test tests/test_color_coherence.py (allowlist: light-mode solid/glass backgrounds, semantic category/astronomy/weather/action colors, artwork)

- Calendar/Weather/Planisphere 0.7.10 (2026-12-24, Rait): white text -> elephant yellow #e7bf7e (shared KoollookColors dark/glass foreground, solid foreground, button/countdown glyphs, calendar EventCard default; selection/hover stays griffin-teal); Weather full representation wall-scales icons+text with widget size (vertical-monitor bottom half, compact panel unchanged); Planisphere clock elephant yellow + Show clock config toggle EN+ET (showClock, default on), sky labels elephant

- Digital Clock 1.1.28: clock text defaults elephant yellow #e7bf7e (dark-theme white substitute, not teal), configurable clock/mask colors (mask follows clock unless own color set, empty = theme foreground) and configurable gradient overlay (toggle off by default, griffin-teal color/angle/opacity) on KoollooK config page, EN+ET, additive kcfg keys, contract tests

- Color roles corrected (2026-12-24, Rait): elephant yellow #e7bf7e is the dark-theme white substitute (foreground text incl. config titles, symbolic icons, trash, WM title, complementary/panel foreground in dark + light); griffin-teal #00d3b8 selection/hover/accent only (light selection now teal too); tooltip text darker yellow #cfa14e (`tooltipYellow` token); palette checker + contract tests assert symbolic/foreground=elephant, selection=teal, tooltip=darker yellow

- KoollooK Dotted is the default window decoration (2026-12-24, Rait): installer, release installer, kwinrc preset and both look-and-feel defaults now select Aurorae `__aurorae__svg__KoollookDotted`; main Koollook decoration remains available

- KDE 2 decoration install reverted to quiet best-effort (2026-12-24, Rait): retry/failure reporting from the second review batch removed; build only attempted when ECM + KDecoration3 cmake configs are installed, otherwise one clean skip line. Dotted main decoration + Aurorae pkexec unchanged

- Built-in accent is griffin-teal (2026-12-24, Rait): dark KoollooK accent #e7bf7e elephant-bone -> #00d3b8 griffin-teal everywhere it is the built-in accent — palette.json (`griffinTeal` token, dark accent/selection/complementary/WM-active, light complementary foreground), Koollook/KoollookLight color schemes, dark look-and-feel defaults, installer-applied AccentColor; light keeps dark-teal #00a0a8 accent for contrast on light surfaces; palette contrast checker + contract tests

- Digital Clock 1.1.27: Configure... opens config page again — Plasma 6 route Plasmoid.internalAction("configure") (applet's own action, distinct from containment panel-configuration action); Plasma 5 plasmoid.action("configure") silently did nothing on Queen. Calendar popup configure header icon fixed same way (plasmoid.internalAction via context property), contract tests

- Digital Clock 1.1.26: context menu rebuilt on PlasmaExtras.Menu (native QMenu) — QQC2.Menu on Queen 6.8.4 showed only Copy submenu, swallowing Hide/Configure/separator/panel entries and anchoring over panel; now Copy submenu, Hide checkable, Configure, separator, Add or Manage Widgets, Show Panel Configuration all shown (panel entries always visible with EN/ET fallback, one-time console diagnostics), placement follows panel edge via openRelative, contract tests

- Dotted stipple on main window decoration (2026-12-24, Rait): Aurorae engine dottedBar now matches Koollook as well as KoollookDotted, main decoration.svg adopts dotted variant colors; Aurorae engine QML installed system-wide via same batched pkexec install-system.sh as SDDM/Plymouth (backups *.bak-koollook, --no-system opts out, no raw sudo/KOOLLOOK_SYSTEM_AURORAE note removed); decoration release packages ship engine QML; contract tests

- System install initramfs fix (2026-12-24, Queen): scripts/install-system.sh detects initramfs tool properly (dracut when present/configured or mkinitcpio has no presets, mkinitcpio only with /etc/mkinitcpio.d presets, else update-initramfs; CachyOS dracut/Limine), Plymouth theme install no longer dies on `mkinitcpio -P` "No presets found"; rebuild unavailable/failed = partial success exit 3 with manual rebuild commands, installer distinguishes partial vs pkexec dismissed (126) vs hard failure; contract tests incl. tool-detection simulation

- Griffin plain splash + system install (2026-12-24, Rait): dark splash uses theme/splash/griffin-splash-plain.webp where splash is used, not as wallpaper (single source; installer copies into installed look-and-feel, packaging injects into look-and-feel unit; applied wallpaper stays GriffinNight); SDDM + Plymouth install system-wide from theme/install.sh via one batched pkexec prompt with notice, graceful skip on dismiss, --no-system/KOOLLOOK_SYSTEM=0 opt-out, sddm.conf/Plymouth backups, idempotent scripts/install-system.sh; contract tests

- Digital Clock 1.1.25: context menu keeps panel entries like stock clock — separator, then Add or Manage Widgets and Show Panel Configuration bound to containment internal actions ("add widgets" / "configure", shell wording/locale/locked state), EN+ET fallback strings, contract tests

- Install/update excludes stt, sttclip, muhurta, hora, audioviz by default (2026-12-24, Rait): scripts/install.sh skips the five plasmoids and the STT helper/tray steps, update.sh and the release-bundle `--all` likewise, downgrade guard ignores them; opt in with `--include-excluded` or `KOOLLOOK_INCLUDE_EXCLUDED=1`. Packaging/release pieces unchanged

- Digital Clock 1.1.24: fix `module "org.koollook.plasma" is not installed` on Queen Plasma 6.8.4 — vendored PlasmaAdapter now imported by relative path `import "org/koollook/plasma"` (contents/ui is not on the QML import path; same pattern as glass/location widgets), contract test for vendored module packaging

- Second review batch (2026-12-23, patterns only, no GPL code): effective-value config audit; per-instance isolation + visibility-gated timers; shell quoting hardening (tests/test_shell_quoting.py); lifecycle guards (helper-missing notices name the missing helper, watchdog backoff caps, deferred teardown); idempotent uninstall + build recovery; static analysis (scripts/check-shell.sh, tests/test_static_analysis.py) + SPDX headers on scripts; least-leak defaults + PlainText rendering; focus restoration + shortcut opt-out; Konsole Eesti/Liwi colour schemes (theme/konsole, contrast-gated, tests/test_konsole_schemes.py) wired into install/package; release templates in docs/RELEASING.md; graceful degradation and tooltips/icons completed; nested-Plasma load test gains --two-instances; docs/TECHNICAL-APPROACHES.md extended (§9-13). Touched plasmoids 0.7.9, Digital Clock 1.1.23. Runtime verification pending on Queen

- Adopt all seven review bulletpoints (2026-12-23, patterns only, no GPL code): docs/TECHNICAL-APPROACHES.md playbook (update-while-running, graceful degradation, runtime/update testing, script hygiene, store discipline, metadata/IDs, panel-desktop duality + sentinel defaults + provenance + disclosure, future native-engine template) with per-plasmoid audit table, linked from README + RELEASING; STT/STT Clip probe the koollook-stt helper and show a helper-missing notice instead of looking idle, Wavebar shows a stale-pipeline notice; tooltips + Plasmoid.icon for the seven widgets missing them, planisphere switch size; REUSE .license sidecars for Stone/Willow/kdecoration-kde2/KWin-Aurorae derived files (unresolved provenance stays labelled); tests/update_routes.sh (install/upgrade/repeat/store-first/downgrade-refusal/uninstall in private HOME); update.sh/install.sh refuse root, preflight tools, --restart/--no-restart/ask with reload gating; tested-on disclosure template in TESTERS.md. Touched plasmoids 0.7.8 (Digital Clock untouched). QML/script runtime verification pending on Queen

- Release/update hardening (2026-12-23), patterns adopted from reviewing Cir0cuit/plasma-terminal-widget (ideas only, no code): docs/RELEASING.md gains store-update-while-Plasma-runs rules (no new-file imports from main.qml, defensive cfg_* reads, kcfg entries never renamed/removed, version bump for any shipped change), KDE Store entry discipline (one file per entry, version on entry + file, main+tag before store, OCS API read-back, in-repo plain-text store descriptions) and tested-on disclosure; all 9 plasmoids gain BugReportUrl + Copyright metadata, Authors name Rait Liiv with original-author credits kept, patch versions bumped (0.7.7, Digital Clock 1.1.22), enforced by tests/test_metadata_contract.py; installers refuse downgrading a newer installed plasmoid (scripts/check-downgrade.sh, wired into scripts/install.sh, update.sh and the release-bundle installer; tests/test_downgrade_guard.py); update.sh prints CHANGELOG entries newer than the previously checked-out version; tests/nested_plasma_load.sh loads every plasmoid in a hidden nested Plasma session and fails on KoollooK QML errors (runtime verification pending on Queen)

- CI packaging fix: scripts invoke each other via bash (snapshot pushes strip exec bits; ./scripts/package.sh failed Permission denied in Actions), workflow runs tests + palette checker before packaging via bash

- KoollooK Plasma Style as one design system: Eesti/Liwi style variants (FallbackTheme asset inheritance, pinned matching colors), palette tokens single-source (shared/appearance/palette.json) + scripts/check-palette.py consistency/contrast checker, install/package include variants
- All-in-one easy update: root update.sh (dirty refusal, git pull --ff-only, old -> new version, reinstall, --restart)

- Digital Clock 1.1.21: follows Plasma style (PlasmaComponents3 labels/buttons/tabs, Complementary panel color set, automatic font scales to panel, PlasmaExtras.Representation popup, themed context menu palette/background)
- Digital Clock 1.1.20: Copy to Clipboard grouped into submenu (own QQC2 context menu; PlasmaCore.Action has no children on 6.8, private ClipboardMenu not used)

- **Digital Clock (KoollooK)** (`com.koollook.digitalclock` 1.1.19) moved in from standalone koollook-digital-clock-mask: stock-parity Plasma 6.8+ clock/calendar, KoollooK mask with own font/size, locale hover text, theme-susceptible
- `shared/plasma` PlasmaAdapter (org.koollook.plasma) isolates Plasma/Qt interfaces with 6.8 notes; `shared/clock` + `shared/mask` librarised components
- QML syntax checker (`scripts/qml_syntax_check.py`) + `tests/` contract tests, run in CI before packaging

## 0.7.6

- Weather: station picker matches Plasma Weather Report (search by town, all providers, auto-select)
- Weather: choosing a station enables Apply and saves provider/source
- Weather: KoollooK vs Plasma Weather Report documented (`plasmoids/com.koollook.weather/README.md`)
- Calendar: event names sit under the day number in a small font (no overlap)
- Calendar and Planisphere docs (Plasma holidays / location / planet-name language)
- Planisphere: planet name language (Automatic from KDE country-at-location, Plasma language, or a chosen language)
- Calendar: month grid load fix (do not override ToolButton.y)




## 0.7.5

- **Koollook Muhurta** and **Koollook Hora** widgets with shared sunrise-based timekeeping
- Standalone browser pages in `web/muhurta/` and `web/hora/`
- Dotted title bar dot color tuned for the KoollooK light palette

## 0.7.4

- Suite **0.7.4**
- **Koollook Light** color scheme + global theme `org.koollook.light` (one Plasma style; Dark remains default)
- Aqua: Rachel Alucard / observer (cream, crimson, gold, gothic burgundy)
- Eesti: white body, classy gray text, xenon-blue stripes, black wheels/chrome

## 0.7.3

- Suite **0.7.3**
- **Koollook Light** color scheme + global theme (one Plasma style; Dark remains default)
- Koollook Dotted follows system WM colors; dots = Common Colors Tooltip Background
- Aqua: Rachel Alucard / observer (cream, crimson, gold, gothic burgundy)
- Eesti: white body, classy gray text, xenon-blue stripes, black wheels/chrome
- Liwi: white buttons; white symbolic griffin
- Light griffin + wallpaper `Koollook-Light`
- Plasma style **Koollook** (Stone layout)
- LICENSE recast: MIT default; Willow title-bar GPL-3.0-only; Aurorae QML GPL-2.0-or-later; Plasma style LGPL-2.1-or-later

## 0.7.2

- Suite **0.7.2**

## 0.7.1

- Suite **0.7.1**: per-piece tarballs + bundle; title-bar pack renamed `koollook-titlebar`
- User-facing Aurorae wording is KoollooK / title bar (KWin Aurorae engine kept)
- Plasma splash wordmark **KoollooK**
## 0.7.0

- Unified version **0.7.0** across widgets, theme, decorations, wallpapers, look-and-feel, SDDM
- First numbered Koollook suite release (replaces mixed 1.x / 2.x / 2.8.0 labels)
- Release assets: one tarball per piece, plus suite bundle `koollook-0.7.0.tar.zst`
- Plasma splash wordmark: **KoollooK**
- User-facing “Aurorae” renamed to KoollooK / title bar; KWin Aurorae engine paths and IDs unchanged
## 2.8.0

- **Koollook Muhurta** (`com.koollook.muhurta`): Vedic 30 named muhūrtas from local sunrise
- **Koollook Hora** (`com.koollook.hora`): planetary hours, 12 day + 12 night, Chaldean order
- Shared engine `shared/timekeeping/koollook-time.js` drives both Plasma widgets and standalone sites `web/muhurta/`, `web/hora/`

## 2.7.0

- Sky widget renamed **Koollook Planisphere** (`com.koollook.planisphere`)
## 2.6.0

- System tray applet `com.koollook.stt`: start/stop listening, send/delete clip, audio sources

## 2.3.0

- Shared `KoollookFrame`: Glass, Solid, Clear (see-through), Plasma, Chameleon, Inverse, Koollook
- Invisible frame option; Inverse uses opposite of desktop background for text/icons
- KDE 2 window decoration ported to Plasma 6 KDecoration3
- Packs: `koollook-theme`, `koollook-widgets`, `koollook-accessibility`
- Renamed `MacOSColors` → `KoollookColors`

## 2.2.0

- STT clip widget `com.koollook.sttclip`: live local transcription buffer
- Spoken **delete clip** clears the buffer; **send clip** types/copies it
- Release archive: all plasmoids + theme + STT (`./scripts/package.sh`)

## 2.0.0

- Monorepo: Celestial Sky, Calendar, and Weather in one repo
- Shared QML modules `org.koollook.glass` and `org.koollook.location`
- Calendar is original MIT code using Plasma `MonthView` (Digital Clock popup)
- Weather is original MIT code, Weather Report layout, Open-Meteo
- Removed GPL macOS-widget sources
- Rebrand to Koollook; plugin IDs `com.koollook.*`
- Theme: Koollook color scheme, title bar, look-and-feel, KWin effects (from RiderLook)
- Accessibility STT via ResoNider whisper.cpp; KDE Connect runcommand + Pulse source hook
## Celestial Sky 1.4.0

- Appearance settings match Calendar/Weather (Copy/Paste style, glass/solid, tint %, blur, refraction…)
- Sky tab: Weather-style location search + lat/lon; planet size
- LiquidGlass wired to the same configuration keys as the other widgets

## 1.3.9
- Time scrubber: hover + wheel/touchpad scroll only (no drag)
- Click scrubber to reset to present; default mouse cursor on hover

## 1.3.8
- All bodies hide during their night cycle
- Tabloids always visible; night shows last set (blue) then next rise (orange)
- Equal tabloid gaps (ideal 5px, shrink evenly); left/right margins; no right overflow

## 1.3.7
- Planets hide at night like Sun/Moon
- Tabloids always shown with day/night time order

## 1.3.6
- Sun/Moon fully leave the sky at night (no stuck-at-set)

## 1.3.5
- Sun colour grade: red/dark at rise & set, bright yellow at zenith

## 1.3.4
- Sun peak height: top edge touches widget top border at noon
- Zenith brightness boost

## 1.3.3
- Fixed Jupiter half-disk clipping; new sun without white halo
- Draw large→small

## 1.3.2
- Moon −30% size; sun max arc / moon mid / planets lower
- Scrubber: block press-and-hold edit mode

## 1.3.1
- Time scrubber drives clock, positions, tabloid times
- Block desktop drag outside edit mode

## 1.3.0
- Glass time scrubber ±72 h
- 3D body icons; planet sizes

## 1.2.x
- Continuous glass under tabloids; arc fill; tabloid 50% tint
