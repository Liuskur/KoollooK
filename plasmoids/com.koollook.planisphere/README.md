# KoollooK Planisphere

Plasma 6 applet (`com.koollook.planisphere`). The sky hemisphere at the observer location: rise/set arcs, body cards, ±72 h scrubber.

## Location

Latitude and longitude are this applet’s own config (not System Settings location, not Weather Report, not KoollooK Weather). Search a town on the **Planisphere** page. Geocoding is Open-Meteo; the query language follows **Plasma’s UI language** (Regional Settings).

Astronomy uses those coordinates only. Changing Weather’s station does not move the sky.

## Celestial bodies names

Internal body ids stay English (`Sun`, `Moon`, `Mercury`, …) so the astronomy engine is untouched.

Displayed names:

1. **Automatic (default)** — country at the observer lat/lon via KDE `KCountry.fromLocation` (KI18n locale data, same geographic country table Plasma uses). That country’s usual language is used when we have names for it. If the country is unknown (ocean, pole, disputed border), **Plasma language**.
2. **Plasma language** — `Qt.locale()` from System Settings → Regional Settings → Language. Independent of the map location.
3. A specific language from the combo (Estonian, English, Finnish, …).

Configure: **Planisphere → Celestial bodies names**. Changing the language only relabels the cards; rise/set times are not recomputed.

## What it does not share

| | Planisphere | Weather / Clock |
|--|-------------|-----------------|
| Place | Own lat/lon | Weather station / Clock timezone |
| Names | Own language setting | Plasma i18n catalogs |

## Configure

Right-click → **Configure KoollooK Planisphere…**

- **Planisphere:** location search, celestial body name language, celestial bodies size, time scrubber transparency, celestial bodies track transparency, refresh interval, per-body size and track height.

Time scrubber transparency 0% is the current look; 100% hides the scrubber completely (track, handle and hover label). Hiding is visual only — hover, mouse wheel and click-to-reset over the scrubber strip keep working, and the horizon/layout do not move.
- **Appearance:** shared KoollooK glass.

## Arc traversal, horizon, Sun glow

Lane geometry is a deliberate two-layer design: outer Sun/Moon
dominant, inner planets second-ranked; lane heights are not true
altitudes. Position along a lane is paced by normalised azimuth,
`(azimuth now - azimuth at rise) / (azimuth at set - azimuth at
rise)` unwrapped across 0/360, so endpoints are exact and markers
crawl near rise/set and hurry over the top. Invalid or polar
geometry falls back to the time fraction (also kept for the
Sun/Moon horizon overlays).

Track endpoints sink below the horizon: at the rise/set
instant the body's top edge is at the horizon (centre one
disc radius below it), so the disc emerges from and sinks
into the horizon gradient instead of popping in
centre-on-horizon; nothing draws before rise or after set.
Bodies are fully drawn down to the scrubber top edge, then
fade through the scrubber strip to 100% transparent at the
tabloids top edge with a logarithmic transition
(ln(1+9t)/ln(10): fast dissolve, then a faint tail); the
visible scrubber draws over the semitransparent tail. The
horizon line and ticks stay crisp.
The Sun disc (PNG, no baked halo) sits in a soft, thin
radial-gradient glow (radius 1.65x disc half-box), brighter
toward zenith and redder/dimmer at the horizon; its yellow
peak wash and red rise/set overlay are radial gradients too,
strongest at the centre and fading to zero outward — no hard
ring around the disc.

The Moon is the full-moon disc (lit part brightened with a
second 'lighter' draw at 0.55 under the shadow) with a
continuous phase overlay:
a dark shadow circle 1.8x the disc radius, its centre
offset toward the dark side (waxing lit right / waning lit
left, bright-limb tilt applied) and masked to the disc, filled
with a radial gradient that is full dark at its centre
(alpha configurable, Moon darkness intensity, default 62% so
earthshine remains faintly visible; 0% disables the overlay,
100% is a fully dark centre) out to only 0.50 of the shadow
radius and then fades smoothstep to 100% transparent at the
shadow edge — a broad soft crest (alpha 0.9 to 0.1 across
0.55 disc radii), not a full-dark plateau with a narrow
gradient cliff. The offset grows with phase (0 at new moon,
1.35 disc radii at quarter so the half-darkness contour
passes through the disc centre, 2.35 at full with the darkness ramped
out near full), so the crest is always a smooth gradient arc
tracking the true phase instead of 8 fixed phase images or a
sharp pie-piece terminator cut. The disc mask is a polygon,
not a full-circle arc clip: the rotated arc clip degenerated
to a quarter-disc sector on Queen (straight radii, pie wedge
at darkness 100%), so the shadow paint uses no arc path.

## Refresh, per-body size and track height

Refresh interval (default 60 s): at 60 s and above, updates are
aligned to interval boundaries and positions are computed for
the full current minute; below 60 s the sky recomputes at that
cadence at the actual current time (seconds included), so motion
is smooth. The scrubber offset applies either way.

Each celestial body has a size zoom (100% = current size,
10-300%, on top of the global celestial bodies size) and an arc
track height (100% = default lane for all bodies, 10-200%).
The default lanes are absolute height tiers baked into main.qml
(0.7.38, per-body tweaks 0.7.39): Sun and Moon share the highest
90-degree outer lane. Planet lane peak heights are fractions of
tier 1 — twice Uranus' astronomical lane height, capped at
0.95R below Sun/Moon: Uranus 100%, Neptune 94.5%, Jupiter 90%,
Saturn 85.5%, Mars 81%, Venus 76.95%, Mercury 72.9% (King's
twiddled defaults: Mercury 90%, Venus 95%, Jupiter 90%, Saturn
95%, Neptune 105% of their 0.7.38 tier heights). The config
track height % scales the default height, so 100% in config is
the default for every body.
Track height scales the lane peak height `R(1-cos pathAlt)`; the
derived `pathAlt'` also changes the angular span, so traversal
pacing across the track changes with it. Lanes clamp at the
90-degree outer arc; Sun size 300% is cap-limited so the disc
cannot swallow the sky.
