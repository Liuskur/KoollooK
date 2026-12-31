// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import "astronomy.js" as Astronomy
import "planetNames.js" as PlanetNames
import "org/koollook/glass"
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.i18n.localeData
PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    Plasmoid.icon: "weather-clear-night"
    toolTipMainText: i18n("Koollook Planisphere")
    toolTipSubText: i18n("Local sky at your location")
    preferredRepresentation: fullRepresentation
    switchWidth: Kirigami.Units.gridUnit * 14
    switchHeight: Kirigami.Units.gridUnit * 14

    // Appearance palette — same KoollookColors axes as calendar / weather
    KoollookColors {
        id: colors
        styleMode: Plasmoid.configuration.styleMode
        appearance: Plasmoid.configuration.appearance
    }
    // ── Location / sky (same lat/lon keys as Weather widget) ──────────
    // Config is user-editable: clamp on read (ranges match the config
    // page: planetScale 0.5…3.0) and fall back to the
    // defaults for NaN, so no NaN can reach the astronomy or the canvas.
    function _clampConfig(value, lo, hi, fallback) {
        var n = Number(value)
        return isFinite(n) ? Math.max(lo, Math.min(hi, n)) : fallback
    }
    readonly property real userLat: _clampConfig(Plasmoid.configuration.latitude, -90, 90, 59.43696)
    readonly property real userLon: _clampConfig(Plasmoid.configuration.longitude, -180, 180, 24.75353)
    readonly property real planetScale: _clampConfig(Plasmoid.configuration.planetScale, 0.5, 3.0, 1.8)
    readonly property bool showSkyLabels: Plasmoid.configuration.showSkyLabels === true
    // Celestial bodies track transparency % (0 opaque … 100
    // invisible), one setting for every track line; default 87 =
    // the previous fixed 0.13 alpha. Bodies/labels unaffected.
    // Migration: the pre-0.7.15 per-body keys stay in the schema;
    // until the single key is written (config page syncs all of
    // them), a non-default old planet value is honoured.
    function trackAlphaFor(transparencyPct) {
        // 100% transparent -> alpha 0 (invisible), 0% -> alpha 1,
        // default 87% -> alpha 0.13.
        return 1 - _clampConfig(transparencyPct, 0, 100, 87) / 100
    }
    readonly property real trackTransparencyPct: {
        var single = Number(Plasmoid.configuration.celestialTrackTransparencyPct)
        if (isFinite(single) && single !== 87)
            return _clampConfig(single, 0, 100, 87)
        var legacy = Number(Plasmoid.configuration.planetTrackTransparencyPct)
        return _clampConfig(isFinite(legacy) ? legacy : single, 0, 100, 87)
    }
    readonly property real celestialTrackAlpha: trackAlphaFor(trackTransparencyPct)
    // Time scrubber transparency % (0 = current look, 100 =
    // completely hidden). Visual only: geometry, horizon position
    // and hover/wheel/click interaction are unchanged at any value,
    // so a hidden scrubber still scrubs over its strip.
    // [scrubber-alpha-begin]
    function scrubberAlphaFor(transparencyPct) {
        return 1 - _clampConfig(transparencyPct, 0, 100, 0) / 100
    }
    // [scrubber-alpha-end]
    readonly property real scrubberTransparencyPct:
        _clampConfig(Plasmoid.configuration.scrubberTransparencyPct, 0, 100, 0)
    readonly property real scrubberAlpha: scrubberAlphaFor(scrubberTransparencyPct)
    // Refresh interval (s): default 60 = minute-aligned updates,
    // positions for the full current minute. Below 60 the sky is
    // recomputed at that cadence at the actual current time
    // (seconds included, smooth motion); above 60 updates stay
    // aligned to interval boundaries. Scrubber offset applies
    // either way; the clock follows the same instant.
    readonly property int refreshIntervalSec:
        Math.round(_clampConfig(Plasmoid.configuration.refreshIntervalSec, 1, 3600, 60))
    // Moon darkness intensity %: offset-shadow gradient centre
    // alpha. Default 62 = earthshine-visible look; 0 = no dark
    // overlay, 100 = fully dark centre (edge stays transparent).
    readonly property real moonDarknessPct:
        _clampConfig(Plasmoid.configuration.moonDarknessPct, 0, 100, 62)
    // Per-body size zoom % (100 = current size, 10..300) and arc
    // track height % (100 = default lane for ALL bodies,
    // 10..200). Explicit configuration reads so bindings track
    // every key; missing keys fall back to 100. The lane
    // tiers/tweaks live in the base lane heights below, not in these
    // defaults (King: config shows 100% for all bodies).
    readonly property var bodySizePct: ({
        "Sun": _clampConfig(Plasmoid.configuration.sizePctSun, 10, 300, 100),
        "Moon": _clampConfig(Plasmoid.configuration.sizePctMoon, 10, 300, 100),
        "Mercury": _clampConfig(Plasmoid.configuration.sizePctMercury, 10, 300, 100),
        "Venus": _clampConfig(Plasmoid.configuration.sizePctVenus, 10, 300, 100),
        "Mars": _clampConfig(Plasmoid.configuration.sizePctMars, 10, 300, 100),
        "Jupiter": _clampConfig(Plasmoid.configuration.sizePctJupiter, 10, 300, 100),
        "Saturn": _clampConfig(Plasmoid.configuration.sizePctSaturn, 10, 300, 100),
        "Uranus": _clampConfig(Plasmoid.configuration.sizePctUranus, 10, 300, 100),
        "Neptune": _clampConfig(Plasmoid.configuration.sizePctNeptune, 10, 300, 100)
    })
    readonly property var bodyTrackHeightPct: ({
        "Sun": _clampConfig(Plasmoid.configuration.trackHeightPctSun, 10, 200, 100),
        "Moon": _clampConfig(Plasmoid.configuration.trackHeightPctMoon, 10, 200, 100),
        "Mercury": _clampConfig(Plasmoid.configuration.trackHeightPctMercury, 10, 200, 100),
        "Venus": _clampConfig(Plasmoid.configuration.trackHeightPctVenus, 10, 200, 100),
        "Mars": _clampConfig(Plasmoid.configuration.trackHeightPctMars, 10, 200, 100),
        "Jupiter": _clampConfig(Plasmoid.configuration.trackHeightPctJupiter, 10, 200, 100),
        "Saturn": _clampConfig(Plasmoid.configuration.trackHeightPctSaturn, 10, 200, 100),
        "Uranus": _clampConfig(Plasmoid.configuration.trackHeightPctUranus, 10, 200, 100),
        "Neptune": _clampConfig(Plasmoid.configuration.trackHeightPctNeptune, 10, 200, 100)
    })
    function sizePctFor(name) {
        var v = bodySizePct[name]
        return isFinite(v) ? v : 100
    }
    function trackHeightPctFor(name) {
        var v = bodyTrackHeightPct[name]
        return isFinite(v) ? v : 100
    }
    // Track height scaling: lane peak height h = R(1-cos pathAlt)
    // scales by pct/100, pathAlt' derived back from the scaled
    // height. The angular span (rise/set angles pi/2 -+ pathAlt')
    // changes with it, so traversal pacing across the track is
    // influenced accordingly; azimuth renderFrac is unchanged.
    // [track-height-begin]
    // Absolute lane-height tiers (0.7.38, King correction) with
    // per-body default tweaks (0.7.39, King twiddled values):
    // config stays 100% for all bodies; default lane PEAK
    // HEIGHTS are absolute, anchored on tier 1
    // h = 2 * R(1-cos(maxAltUranus)) (Uranus doubled vs its
    // astronomical base), capped at 0.95R so planets stay
    // below Sun/Moon (90-degree lane, h = R). Fractions of
    // tier 1: Uranus 1.00, Neptune 0.90*1.05=0.945,
    // Jupiter 0.90, Saturn 0.90*0.95=0.855, Mars 0.81,
    // Venus 0.81*0.95=0.7695, Mercury 0.81*0.90=0.729.
    // Heights here are fractions of R; pathAlt is derived back
    // via acos(1-h/R), so angular span/pacing follow.
    function tierHeightFrac(name, uranusMaxAlt) {
        if (name === "Sun" || name === "Moon")
            return 1.0
        var uAlt = isFinite(uranusMaxAlt)
            ? Math.max(5, Math.min(90, uranusMaxAlt)) : 50
        var tier1 = Math.min(0.95,
            2 * (1 - Math.cos(uAlt * Math.PI / 180)))
        switch (name) {
        case "Uranus": return tier1
        case "Neptune": return 0.945 * tier1
        case "Jupiter": return 0.90 * tier1
        case "Saturn": return 0.855 * tier1
        case "Mars": return 0.81 * tier1
        case "Venus": return 0.7695 * tier1
        case "Mercury": return 0.729 * tier1
        default: return tier1
        }
    }
    function trackPathAltTier(name, uranusMaxAlt, pct) {
        var p = isFinite(pct) ? Math.max(10, Math.min(200, pct)) : 100
        var h = tierHeightFrac(name, uranusMaxAlt) * p / 100
        var alt = Math.acos(Math.max(-1, Math.min(1, 1 - h)))
            * 180 / Math.PI
        return Math.max(1, Math.min(90, alt))
    }
    function trackPathAltScaled(baseAlt, factor) {
        var base = isFinite(baseAlt) ? Math.max(1, Math.min(90, baseAlt)) : 10
        var f = isFinite(factor) ? Math.max(0.1, Math.min(4, factor)) : 1
        var cosScaled = 1 - (1 - Math.cos(base * Math.PI / 180)) * f
        var alt = Math.acos(Math.max(-1, Math.min(1, cosScaled))) * 180 / Math.PI
        return Math.max(1, Math.min(90, alt))
    }
    function trackPathAlt(baseAlt, pct) {
        var p = isFinite(pct) ? Math.max(10, Math.min(200, pct)) : 100
        return trackPathAltScaled(baseAlt, p / 100)
    }
    // [track-height-end]
    // Track endpoints below the horizon (0.7.36, King): at the
    // rise/set instant the body's TOP edge is at the horizon,
    // centre at hy + sz, so the disc emerges from / sinks into
    // the horizon gradient instead of popping in centre-on-
    // horizon. Lane circle centre (cx, acy=hy+R cos pathAlt),
    // radius R, body angle theta: oy = acy - R sin(theta).
    // oy = hy + sz  =>  sin(theta) = cos(pathAlt) - sz/R.
    // Rise theta = pi - asin(...), set theta = asin(...);
    // sz=0 gives the old pi/2 -+ pathAlt exactly, peak
    // (theta=pi/2, renderFrac 0.5) unchanged, angular span
    // widened by 2*delta. sz is the drawn disc half-box
    // (size zoom included, capped 0.9R by caller), so huge
    // zooms sink proportionally deeper; asin argument clamped.
    // [track-endpoints-begin]
    function trackEndpointAngles(pathAlt, sz, R) {
        var alt = isFinite(pathAlt) ? Math.max(1, Math.min(90, pathAlt)) : 10
        var altRad = alt * Math.PI / 180
        var s = isFinite(sz) && sz > 0 ? sz : 0
        var r = isFinite(R) && R > 0 ? R : 1
        var arg = Math.max(-1, Math.min(1, Math.cos(altRad) - s / r))
        var set = Math.asin(arg)
        var rise = Math.PI - set
        return { rise: rise, set: set,
                 delta: rise - (Math.PI / 2 + altRad) }
    }
    // Logarithmic horizon fade (0.7.36, King): erase alpha
    // 0 at scrubber top -> 1 at tabloids top, concave log
    // curve ln(1+k t)/ln(1+k), k=9: alpha(0.25)=0.51,
    // alpha(0.5)=0.74, alpha(0.75)=0.89 -- a body sinking
    // into the strip dissolves fast at first, then lingers
    // as a faint tail (about-to-rise ghost), instead of the
    // old linear ramp. Endpoints exact, monotonic.
    function horizonFadeAlpha(t) {
        var x = isFinite(t) ? Math.max(0, Math.min(1, t)) : 0
        return Math.log(1 + 9 * x) / Math.log(10)
    }
    // [track-endpoints-end]
    onBodySizePctChanged: skyPaintTick++
    onBodyTrackHeightPctChanged: skyPaintTick++
    onRefreshIntervalSecChanged: refreshSky()
    // Repaint on the alpha binding itself, not only on kcfg change
    // signals: a widget updated while plasmashell runs may not have
    // the new key's signal in its cached schema, but the binding
    // still updates when configuration is written.
    onCelestialTrackAlphaChanged: skyPaintTick++
    function trackAlpha(name) {
        return celestialTrackAlpha
    }

    // ── Arc traversal pacing: normalised azimuth ─────────────────────
    // Position along a body's lane is paced by azimuth, not by time:
    // fAz = (azimuth now - azimuth at rise) / (azimuth at set -
    // azimuth at rise), unwrapped across 0/360. Endpoints are exact
    // (0 at rise, 1 at set) and the lane geometry is untouched — the
    // two-layer design stands (outer Sun/Moon dominant, inner
    // planets). Azimuth swings slowest near rise/set and fastest
    // around transit, so markers crawl at the edges and hurry over
    // the top, as in the real sky. Any invalid/implausible input
    // (polar day/night, missing rise/set) falls back to the time
    // fraction, which is also kept for the Sun/Moon horizon overlays.
    // [azimuth-frac-begin]
    function azimuthFrac(azNow, azRise, azSet, fallback) {
        var fb = isFinite(fallback) ? Math.max(0, Math.min(1, fallback)) : 0.5
        if (!isFinite(azNow) || !isFinite(azRise) || !isFinite(azSet))
            return fb
        function unwrap(delta) {
            var d = delta % 360
            return d < 0 ? d + 360 : d
        }
        var span = unwrap(azSet - azRise)
        // A rise->set azimuth travel outside 10..350 degrees is not
        // a normal diurnal arc (polar/circumpolar geometry).
        if (!(span >= 10 && span <= 350))
            return fb
        var f = unwrap(azNow - azRise) / span
        return Math.max(0, Math.min(1, f))
    }
    // [azimuth-frac-end]

    // ── Moon phase geometry ──────────────────────────────────────────
    // Continuous phase from Astronomy.MoonPhase (0=new, 90=first
    // quarter, 180=full, 270=last quarter). The full-moon disc is
    // always the base image; a translucent dark overlay covers the
    // non-illuminated part (moonShadowGeom below). Waxing (phase<180): lit right, dark
    // left; waning: lit left, dark right (northern hemisphere,
    // facing south as on the arc). terminatorX is the signed
    // x of the terminator ellipse midpoint in disc radii: the
    // ellipse bulges into the lit side for crescents and into
    // the dark side for gibbous phases.
    // [moon-phase-begin]
    function moonPhaseGeom(phaseDeg) {
        var p = isFinite(phaseDeg) ? ((phaseDeg % 360) + 360) % 360 : 180
        var rad = p * Math.PI / 180
        var waxing = p < 180
        return {
            phase: p,
            illuminated: (1 - Math.cos(rad)) / 2,
            waxing: waxing,
            darkSign: waxing ? -1 : 1,
            terminatorX: (waxing ? Math.cos(rad) : -Math.cos(rad))
        }
    }
    // Offset-shadow crest (King's technique, 0.7.31; shadow
    // enlarged 0.7.32, decisively bigger + broad gradient
    // 0.7.33 after King still saw "the pie" on Queen): the
    // dark overlay is a circle 1.8x the Moon disc radius,
    // its centre offset toward the dark side, masked to the
    // disc by the paint clip, and filled with a radial
    // gradient that is full dark (alpha =
    // moonDarknessPct/100, default 0.62, earthshine visible)
    // only out to 0.50 of its radius, then smoothsteps to
    // 100% transparent at its edge. The 0.7.32 geometry
    // (1.3x, plateau to 0.88) left a full-dark plateau with
    // a narrow 0.095-disc-radii gradient cliff -- perceived
    // as a pie piece cut off, no visible change on Queen.
    // Now the crest transition band (alpha 0.9 -> 0.1) is
    // 0.55 disc radii wide, 5.8x broader: a soft shadow
    // ramping across most of the disc, no plateau edge on
    // the disc at quarter-ish phases. Render-measured
    // (moon33 harness, tonight phase 264 tilt -24 alpha
    // profile: 0.00/0.46/1.00 at u -0.1/+0.1/+0.2 before,
    // 0.18/0.49/0.66 after). The half-alpha contour sits
    // at 0.75 shadow radii = 1.35 disc radii from the shadow
    // centre; offset = -cos(phase) + 1.35 puts that contour
    // exactly on the true terminator midpoint (through the
    // disc centre at quarter), with a smoothstep blend over
    // -cos(phase) in [-1, -0.8] pulling the offset to 0 at
    // new moon so the shadow is concentric there (alpha-
    // weighted dark 0.998, no bright limb ring).
    // Alpha-weighted dark area measured: crescent 0.84/true
    // 0.85, quarter 0.43/0.50, gibbous 0.09/0.15. Full moon:
    // offset 2.35 radii and max alpha ramped to 0 as
    // illuminated goes 0.90 -> 0.995, so no dark spot
    // lingers at the limb near full. Waxing dark left,
    // waning dark right, in the bright-limb-tilt frame.
    function moonShadowGeom(phaseDeg, darknessPct) {
        var g = moonPhaseGeom(phaseDeg)
        var rad = g.phase * Math.PI / 180
        var tau = -Math.cos(rad)
        var blend = Math.max(0, Math.min(1, (tau + 1) / 0.2))
        var offset = Math.max(0, tau + 1.35)
            * blend * blend * (3 - 2 * blend)
        var scale = Math.max(0, Math.min(1,
            (0.995 - g.illuminated) / 0.095))
        var darkness = isFinite(darknessPct)
            ? Math.max(0, Math.min(100, darknessPct)) : 62
        return {
            phase: g.phase,
            illuminated: g.illuminated,
            waxing: g.waxing,
            darkSign: g.darkSign,
            terminatorX: g.terminatorX,
            // Signed shadow-centre x in disc radii.
            shadowX: g.darkSign * offset,
            offset: offset,
            // Shadow radius in disc radii (0.7.33:
            // decisively bigger, was 1.3 in 0.7.32).
            shadowRadius: 1.8,
            maxAlpha: darkness / 100 * scale,
            // Radial gradient stops (position in shadow radii,
            // alpha as fraction of maxAlpha): plateau, then
            // smoothstep 1 -> 0 across 0.50..1.0 (broad
            // soft crest, no plateau cliff).
            stops: [
                { at: 0,     alpha: 1 },
                { at: 0.5,   alpha: 1 },
                { at: 0.625, alpha: 0.84375 },
                { at: 0.75,  alpha: 0.5 },
                { at: 0.875, alpha: 0.15625 },
                { at: 1,     alpha: 0 }
            ]
        }
    }
    // [moon-phase-end]

    // Full-minute state: positions/clock are computed arithmetically
    // for the current whole minute (seconds truncated), refreshed
    // by a timer aligned to the next minute boundary.
    function currentMinuteMs() {
        var t = Date.now() + root.timeOffsetHours * 3600000
        return Math.floor(t / 60000) * 60000
    }
    function msToNextMinute() {
        return 60000 - (Date.now() % 60000) + 50
    }
    // Instant the sky is computed for: full current minute at
    // refresh >= 60 s (0.7.27 behaviour), actual current time
    // (seconds included) below that for smooth motion.
    function currentSkyMs() {
        if (refreshIntervalSec >= 60)
            return currentMinuteMs()
        return Date.now() + root.timeOffsetHours * 3600000
    }
    function msToNextRefresh() {
        var sec = refreshIntervalSec
        if (sec < 60)
            return sec * 1000
        var period = sec * 1000
        return period - (Date.now() % period) + 50
    }

    readonly property string planetNameLang: {
        var mode = String(Plasmoid.configuration.planetNameLanguage || "auto")
        if (mode === "system")
            return PlanetNames.systemLanguage()
        if (mode !== "auto" && mode.length)
            return mode
        var a2 = ""
        try {
            var c = Country.fromLocation(userLat, userLon)
            if (c && c.isValid)
                a2 = c.alpha2
        } catch (e) {
        }
        var fromLoc = PlanetNames.languageFromCountry(a2)
        if (fromLoc && PlanetNames.hasLanguage(fromLoc))
            return fromLoc
        return PlanetNames.systemLanguage()
    }

    function bodyLabel(englishName) {
        return PlanetNames.displayName(englishName, planetNameLang)
    }

    Connections {
        target: Plasmoid.configuration
        function onLatitudeChanged() { root.refreshSky() }
        function onLongitudeChanged() { root.refreshSky() }
        function onPlanetScaleChanged() { root.refreshSky() }
        function onShowSkyLabelsChanged() { root.skyPaintTick++ }
        function onCelestialTrackTransparencyPctChanged() { root.skyPaintTick++ }
    }

    property var iconConfig: ({
        "Sun":     { mode: "image", image: "Sun.png",     size: 30 },
        // Moon ~30% smaller than prior (was 18)
        // Full-moon disc is the base; phase is a continuous dark
        // overlay on the non-illuminated part (moonPhaseGeom).
        "Moon":    { mode: "image", image: "Moon4.png", size: 13 },
        "Mercury": { mode: "image", image: "Mercury.png", size: 7 },
        "Venus":   { mode: "image", image: "Venus.png",   size: 8 },
        "Mars":    { mode: "image", image: "Mars.png",    size: 8 },
        "Jupiter": { mode: "image", size: 11,
                     images: ["Jupiter0.png","Jupiter1.png","Jupiter2.png",
                              "Jupiter3.png","Jupiter4.png"] },
        "Saturn":  { mode: "image", size: 12,
                     images: ["Saturn0.png","Saturn1.png","Saturn2.png",
                              "Saturn3.png","Saturn4.png"] },
        "Uranus":  { mode: "image", image: "Uranus.png",  size: 7 },
        "Neptune": { mode: "image", image: "Neptune.png", size: 7 }
    })

    function iconUrl(name) {
        return Qt.resolvedUrl("icons/" + name)
    }

    property var objects: []
    // Hours from present; driven by glass time scrubber (−72…+72, 1 h steps)
    property int timeOffsetHours: 0
    // Shared by every rise/set tabloid (each card has its own fill area)
    property real tabloidTintAlpha: 0.5
    property color tabloidTint: "#000000"

    function recomputeObjects() {
        try {
            var out = computeObjects()
            objects = Array.isArray(out) ? out : []
        } catch (e) {
            console.log("computeObjects failed:", e)
            objects = []
        }
    }

    function refreshSky() {
        recomputeObjects()
        // full repaints via Connections (skyCanvas lives inside fullRepresentation)
        skyPaintTick++
    }

    // Bumped whenever sky must redraw (scrub / timer / config)
    property int skyPaintTick: 0

    function setTimeOffsetHours(h) {
        var n = Number(h)
        var v = isFinite(n) ? Math.round(n) : 0
        if (v < -72) v = -72
        if (v > 72) v = 72
        if (timeOffsetHours !== v)
            timeOffsetHours = v
        recomputeObjects()
        skyPaintTick++
    }

    function snapTimeToPresent() {
        setTimeOffsetHours(0)
    }

    onTimeOffsetHoursChanged: skyPaintTick++

    // ── Sky layout: display-only overlap avoidance ────────────────────
    // Astronomy positions (tx, ty) are never changed. Markers are nudged
    // (ox, oy) by a deterministic relaxation until their discs keep a
    // minimum separation, with heavier bodies (Sun > Moon > giants >
    // small planets) moving least; the Sun does not move at all. Nudges
    // are capped and kept inside the sky, and paint() marks the true
    // position; no leader/dot is drawn for moved bodies.
    // [sky-layout-begin]
    function _skyEffRadius(name, sz) {
        // The PNG glyphs do not fill their square box (alpha bbox):
        // Moon ≈97% of the half-box, Saturn's rings ≈95% wide, Jupiter
        // ≈79%, Sun and the small planets ≈71%. Separating by the
        // effective radius avoids pushing bodies further than needed.
        var f = 0.71
        if (name === "Moon") f = 0.97
        else if (name === "Saturn") f = 0.95
        else if (name === "Jupiter") f = 0.79
        return Math.max(2, sz * f)
    }

    function _skyMass(name) {
        if (name === "Sun") return 0        // anchored
        if (name === "Moon") return 4
        if (name === "Jupiter" || name === "Saturn") return 2
        if (name === "Venus" || name === "Mars") return 1.5
        return 1
    }

    function layoutSkyBodies(items, W, hy, R) {
        var maxDisp = Math.max(36, R * 0.45)
        var xLo = 10
        var xHi = Math.max(xLo, W - 10)

        function clampItem(it) {
            var yLo = Math.max(8, Math.min(it.sz + 2, 26))
            // Endpoint bodies sit centre-below-horizon
            // (top edge at hy, 0.7.36): never clamp them up.
            var yHi = Math.max(yLo, hy - 6, it.ty)
            it.ox = Math.max(xLo, Math.min(xHi, it.ox))
            it.oy = Math.max(yLo, Math.min(yHi, it.oy))
            var cap = it.mass === 0 ? 0 : maxDisp
            var dx = it.ox - it.tx
            var dy = it.oy - it.ty
            var d = Math.sqrt(dx * dx + dy * dy)
            if (d > cap && d > 0) {
                it.ox = it.tx + dx / d * cap
                it.oy = it.ty + dy / d * cap
            }
        }

        var i, j, it
        for (i = 0; i < items.length; i++) {
            it = items[i]
            it.ox = it.tx
            it.oy = it.ty
            clampItem(it)
        }

        for (var iter = 0; iter < 80; iter++) {
            var moved = false
            for (i = 0; i < items.length; i++) {
                for (j = i + 1; j < items.length; j++) {
                    var a = items[i]
                    var b = items[j]
                    var want = Math.max(18, a.effR + b.effR + 3)
                    var dx = b.ox - a.ox
                    var dy = b.oy - a.oy
                    var dist = Math.sqrt(dx * dx + dy * dy)
                    if (dist >= want)
                        continue
                    var ux, uy
                    if (dist < 0.01) {
                        // Coincident: separate along a deterministic
                        // direction (golden angle) so frames don't jitter.
                        var ang = (i * 7 + j * 13 + 1) * 2.399963
                        ux = Math.cos(ang)
                        uy = Math.sin(ang) * 0.6
                        var ul = Math.sqrt(ux * ux + uy * uy)
                        ux /= ul
                        uy /= ul
                        dist = 0
                    } else {
                        ux = dx / dist
                        uy = dy / dist
                    }
                    var wa = a.mass === 0 ? 0 : 1 / a.mass
                    var wb = b.mass === 0 ? 0 : 1 / b.mass
                    if (wa + wb === 0)
                        continue
                    var push = (want - dist) * 0.85
                    a.ox -= ux * push * wa / (wa + wb)
                    a.oy -= uy * push * wa / (wa + wb)
                    b.ox += ux * push * wb / (wa + wb)
                    b.oy += uy * push * wb / (wa + wb)
                    clampItem(a)
                    clampItem(b)
                    if (want - dist > 0.05)
                        moved = true
                }
            }
            if (!moved)
                break
        }
        return items
    }

    // Pick a label box beside each (already nudged) marker: the first
    // candidate direction with the least overlap against other labels,
    // marker discs, the sky bounds and any avoid-boxes (the clock).
    function placeSkyLabels(items, W, hy, fontPx, measure, avoid) {
        var placed = []
        var i, k
        if (avoid) {
            for (i = 0; i < avoid.length; i++)
                placed.push(avoid[i])
        }
        for (i = 0; i < items.length; i++) {
            var it = items[i]
            it.showLabel = false
            if (!it.label || !it.label.length)
                continue
            var w = Math.ceil(measure(it.label)) + 8
            var h = fontPx + 5
            var gap = it.effR + 4
            var cand = [
                [0, -(gap + h / 2)], [0, gap + h / 2],
                [gap + w / 2, 0], [-(gap + w / 2), 0],
                [gap * 0.72 + w / 2, -(gap * 0.72 + h / 2)],
                [-(gap * 0.72 + w / 2), -(gap * 0.72 + h / 2)],
                [gap * 0.72 + w / 2, gap * 0.72 + h / 2],
                [-(gap * 0.72 + w / 2), gap * 0.72 + h / 2]
            ]
            var best = null
            var bestScore = Infinity
            for (k = 0; k < cand.length; k++) {
                var bx = it.ox + cand[k][0] - w / 2
                var by = it.oy + cand[k][1] - h / 2
                var score = k * 0.1
                if (bx < 2) score += (2 - bx) * 10
                if (bx + w > W - 2) score += (bx + w - (W - 2)) * 10
                if (by < 2) score += (2 - by) * 10
                if (by + h > hy + 10) score += (by + h - (hy + 10)) * 10
                var q
                for (q = 0; q < placed.length; q++) {
                    var p = placed[q]
                    var oxv = Math.min(bx + w, p.x + p.w) - Math.max(bx, p.x)
                    var oyv = Math.min(by + h, p.y + p.h) - Math.max(by, p.y)
                    if (oxv > 0 && oyv > 0)
                        score += oxv * oyv * 3
                }
                for (q = 0; q < items.length; q++) {
                    var m = items[q]
                    var nx = Math.max(bx, Math.min(bx + w, m.ox))
                    var ny = Math.max(by, Math.min(by + h, m.oy))
                    var dd = Math.sqrt((m.ox - nx) * (m.ox - nx)
                                       + (m.oy - ny) * (m.oy - ny))
                    if (dd < m.effR)
                        score += (m.effR - dd) * 20
                }
                if (score < bestScore) {
                    bestScore = score
                    best = { x: bx, y: by }
                }
            }
            it.labelX = Math.max(2, Math.min(Math.max(2, W - 2 - w), best.x))
            it.labelY = Math.max(2, best.y)
            it.labelW = w
            it.labelH = h
            it.showLabel = true
            placed.push({ x: it.labelX, y: it.labelY, w: w, h: h })
        }
        return items
    }
    // [sky-layout-end]

    fullRepresentation: Item {
        id: full
        Layout.preferredWidth: 500
        Layout.preferredHeight: 340
        Layout.minimumWidth: 280
        Layout.minimumHeight: 220

        // Desktop edit mode (widget rearrange). Outside it, block empty-area drags
        // from moving the applet so the time scrubber stays usable.
        readonly property bool desktopEditMode: {
            try {
                return !!(Plasmoid.containment && Plasmoid.containment.corona
                          && Plasmoid.containment.corona.editMode)
            } catch (e) { return false }
        }

        KoollookFrame {
            id: glass
            anchors.fill: parent
        }

        // Cancel parent applet edit/drag if containment opened handles after a hold.
        function cancelAppletEdit() {
            try {
                var p = full.parent
                var guard = 0
                while (p && guard++ < 12) {
                    if (typeof p.cancelEdit === "function")
                        p.cancelEdit()
                    if (p.editMode === true)
                        p.editMode = false
                    p = p.parent
                }
                if (Plasmoid.containment && Plasmoid.containment.corona
                        && Plasmoid.containment.corona.editMode)
                    Plasmoid.containment.corona.editMode = false
            } catch (e) { /* ignore */ }
        }

        // Absorb presses on empty glass so desktop press-and-hold can't enter
        // applet edit mode (outside corona edit mode). Scrubber sits above this.
        MouseArea {
            anchors.fill: parent
            z: 1
            enabled: !full.desktopEditMode
            preventStealing: true
            hoverEnabled: false
            propagateComposedEvents: false
            onPressed: function(mouse) { mouse.accepted = true }
            onPressAndHold: function(mouse) { mouse.accepted = true }
            onReleased: function(mouse) {
                mouse.accepted = true
                full.cancelAppletEdit()
            }
            onCanceled: full.cancelAppletEdit()
        }

        // Clip content to rounded frame (no layer cache — Canvas must repaint live)
        Item {
            id: content
            anchors.fill: parent
            anchors.margins: 2
            clip: true
            z: 2

            // Full-area canvas: clear pixels so LiquidGlass shows through
            // (including under/around rise-set tabloids — no bottom band).
            Canvas {
                id: skyCanvas
                anchors.fill: parent
                z: 0
                // Ensure paint sees latest offset even if objects ref is stale
                property int tick: root.skyPaintTick
                property int hours: root.timeOffsetHours

                onWidthChanged:  requestPaint()
                onHeightChanged: requestPaint()
                onImageLoaded:   requestPaint()
                onTickChanged:   requestPaint()
                onHoursChanged:  requestPaint()

                Component.onCompleted: {
                    root.recomputeObjects()
                    loadAllImages(skyCanvas)
                    requestPaint()
                }

                Timer {
                    id: minuteTimer
                    interval: root.msToNextRefresh()
                    running: skyCanvas.visible
                    repeat: false
                    onTriggered: {
                        root.refreshSky()
                        interval = root.msToNextRefresh()
                        restart()
                    }
                }

                Connections {
                    target: root
                    function onObjectsChanged() { skyCanvas.requestPaint() }
                    function onSkyPaintTickChanged() { skyCanvas.requestPaint() }
                    function onTimeOffsetHoursChanged() { skyCanvas.requestPaint() }
                    function onRefreshIntervalSecChanged() {
                        minuteTimer.interval = root.msToNextRefresh()
                        minuteTimer.restart()
                    }
                }

                onPaint: {
                    var ctx = getContext("2d")
                    var W = width
                    var H = height
                    ctx.clearRect(0, 0, W, H)

                    if (!isFinite(W) || !isFinite(H) || W < 40 || H < 40) return

                    // Horizon sits just above the time scrubber / tabloid strip
                    var stripTop = scrubBar.y
                    if (!(stripTop > 0 && stripTop < H))
                        stripTop = infoPanel.y
                    if (!(stripTop > 0 && stripTop < H))
                        stripTop = H - infoPanel.height - 30
                    if (!(stripTop > 40))
                        return
                    // Tabloids top edge: horizon fade reaches 100%
                    // transparency exactly here. Fall back to the
                    // scrubber top (no fade zone) if invalid.
                    var tabTop = infoPanel.y
                    if (!(tabTop > stripTop && tabTop < H))
                        tabTop = stripTop

                    var cx = W / 2
                    // Horizon above scrubber/tabloids; peak sized so Sun top edge meets canvas top
                    var arcBottomMargin = 14
                    var hy = stripTop - arcBottomMargin
                    var sidePad = 28
                    // Iterate once so sun radius fits: peak center y = sunSz ⇒ top edge @ y=0
                    var bodyScale = 1
                    var sunSz = 30
                    var R = 48
                    for (var fit = 0; fit < 3; fit++) {
                        R = Math.min(cx - sidePad, Math.max(48, hy - sunSz))
                        R = Math.max(48, R)
                        bodyScale = R / 130
                        // Sun size zoom feeds the fit (partially:
                        // full 300% would shrink the whole arc by
                        // ~27%; 0.75 factor keeps peak clipping
                        // negligible while the arc stays large).
                        var sunZoom = root.sizePctFor("Sun") / 100
                        sunSz = 30 * bodyScale * (1 + Math.max(0, sunZoom - 1) * 0.75)
                    }
                    // Outer arc peaks at y = hy - R; sun (90°) center sits there → top at ~0
                    var sunPeakY = hy - R

                    ctx.save()
                    // NO sky clip rect here (0.7.35): Qt Canvas
                    // reinterprets an existing clip path in the
                    // current user space, so after a body paint
                    // does translate(ox, oy) the rect(0,0,W,tabTop)
                    // clip became the quadrant x>0,y>0 around the
                    // body centre -- the Moon shadow gradient was
                    // masked to a straight-edged pie sector (King,
                    // darkness 100%, 0.7.33/0.7.34 on Queen; real
                    // Qt render reproduced, negative-origin rect
                    // proof). Bodies paint fully down to the
                    // scrubber top (stripTop), fade through the
                    // scrubber strip, and everything at/below
                    // tabTop is erased with destination-out after
                    // the body loop instead. The scrubber (z 10)
                    // draws over the semitransparent tail by design.

                    // Horizon line + end/zenith ticks frame the Sun arc,
                    // so they follow celestial track transparency like the
                    // outer arc (fixed alphas at the 87% default, 0 at
                    // 100%): fixed alpha here left the horizontal line
                    // below the arc visible even at 100% transparency.
                    var horizonAlpha = Math.min(1, 0.30 * root.celestialTrackAlpha / 0.13)
                    var horizonTickAlpha = Math.min(1, 0.25 * root.celestialTrackAlpha / 0.13)
                    var zenithTickAlpha = Math.min(1, 0.22 * root.celestialTrackAlpha / 0.13)
                    function drawHorizon(redraw) {
                        if (horizonAlpha > 0.001) {
                            // Horizon line (above tabloid strip by arcBottomMargin)
                            ctx.beginPath()
                            ctx.moveTo(cx - R - 8, hy)
                            ctx.lineTo(cx + R + 8, hy)
                            ctx.strokeStyle = "rgba(255,255,255," + horizonAlpha + ")"
                            ctx.lineWidth = 1.5
                            ctx.stroke()
                        }
                        if (horizonTickAlpha > 0.001) {
                            ctx.beginPath()
                            ctx.moveTo(cx - R, hy - 7)
                            ctx.lineTo(cx - R, hy + 7)
                            ctx.strokeStyle = "rgba(255,255,255," + horizonTickAlpha + ")"
                            ctx.lineWidth = 1.5
                            ctx.stroke()
                            ctx.beginPath()
                            ctx.moveTo(cx + R, hy - 7)
                            ctx.lineTo(cx + R, hy + 7)
                            ctx.strokeStyle = "rgba(255,255,255," + horizonTickAlpha + ")"
                            ctx.lineWidth = 1.5
                            ctx.stroke()
                        }
                        if (!redraw && zenithTickAlpha > 0.001) {
                            // Zenith tick at outer-arc peak (sun center at noon)
                            ctx.beginPath()
                            ctx.moveTo(cx, sunPeakY - 6)
                            ctx.lineTo(cx, sunPeakY + 6)
                            ctx.strokeStyle = "rgba(255,255,255," + zenithTickAlpha + ")"
                            ctx.lineWidth = 1
                            ctx.stroke()
                        }
                    }
                    drawHorizon()

                    // Outer sky arc — bottom on horizon; peak under widget
                    // top for sun disk. This arc IS the Sun lane, so it
                    // follows celestial track transparency (0.20 at the 87%
                    // default, 0 at 100%): a fixed alpha here left a
                    // visible Sun line even at 100% transparency.
                    var outerArcAlpha = Math.min(1, 0.20 * root.celestialTrackAlpha / 0.13)
                    if (outerArcAlpha > 0.001) {
                        // Endpoints sunk like the Sun track
                        // (0.7.36): top edge at horizon.
                        var sunDiscSz = Math.min(30 * root.planetScale
                            * bodyScale * root.sizePctFor("Sun") / 100,
                            Math.max(12, R * 0.9))
                        var sunEnds = root.trackEndpointAngles(90, sunDiscSz, R)
                        ctx.beginPath()
                        ctx.arc(cx, hy, R, -sunEnds.rise, -sunEnds.set, false)
                        ctx.strokeStyle = "rgba(255,255,255," + outerArcAlpha + ")"
                        ctx.lineWidth = 1.5
                        ctx.stroke()
                    }

                    // Arc lanes (0.7.38 tiers, 0.7.39 tweaks,
                    // King): Sun and Moon share the highest
                    // 90-degree outer lane; planet lanes are
                    // absolute heights anchored on Uranus
                    // doubled (fractions of tier 1: Uranus
                    // 1.00, Neptune 0.945, Jupiter 0.90,
                    // Saturn 0.855, Mars 0.81, Venus 0.7695,
                    // Mercury 0.729), scaled by the user's
                    // track height % (default 100).
                    var bodies = Array.isArray(root.objects) ? root.objects.slice() : []
                    var sunDisplayAlt = 90
                    var moonDisplayAlt = sunDisplayAlt
                    // Tier anchor: Uranus current transit maxAlt.
                    var uranusMaxAlt = 50
                    for (var ui = 0; ui < bodies.length; ui++) {
                        if (bodies[ui] && bodies[ui].name === "Uranus"
                                && isFinite(bodies[ui].maxAlt))
                            uranusMaxAlt = bodies[ui].maxAlt
                    }

                    // Precompute screen positions, then draw large bodies first so
                    // smaller ones (e.g. Jupiter next to Moon/Sun) are not clipped under them.
                    var drawn = []
                    for (var i = 0; i < bodies.length; i++) {
                        var o = bodies[i]
                        if (!o || typeof o !== "object" || typeof o.name !== "string")
                            continue
                        // Absolute tier height x user track
                        // height % (100 = default tier lane):
                        // scales lane peak height and angular
                        // span (pacing follows), clamped at 90.
                        var pathAlt = root.trackPathAltTier(o.name,
                            uranusMaxAlt,
                            root.trackHeightPctFor(o.name))
                        var altRad = pathAlt * Math.PI / 180
                        var acy = hy + R * Math.cos(altRad)
                        // Drawn disc half-box first: track
                        // endpoints sink by sz (0.7.36).
                        var sz = o.size * bodyScale
                            * root.sizePctFor(o.name) / 100
                        if (!isFinite(sz) || sz <= 0)
                            continue
                        // planetScale + per-body zoom honoured, but a
                        // disc may not swallow the whole sky: cap
                        // 0.9R (was 0.6R) so 300% zoom is actually
                        // visible at wall size; Sun 300% is cap-
                        // limited by design.
                        sz = Math.min(sz, Math.max(12, R * 0.9))
                        // Endpoints: top edge at horizon at
                        // rise/set (centre hy+sz), lane drawn
                        // between the same extended endpoints
                        // into the horizon gradient zone. Canvas
                        // arc angle = -theta (oy=acy-R sin theta).
                        var ends = root.trackEndpointAngles(pathAlt, sz, R)
                        var laneAlpha = root.trackAlpha(o.name)
                        if (laneAlpha > 0.001) {
                            ctx.beginPath()
                            ctx.arc(cx, acy, R, -ends.rise, -ends.set, false)
                            ctx.strokeStyle = "rgba(200,215,235," + laneAlpha + ")"
                            ctx.lineWidth = 1
                            ctx.stroke()
                        }

                        // Night cycle: body fully off the sky (no horizon stick / ghost dots).
                        // frac in [0,1] is the gate (not altitude):
                        // at the rise/set instant altitude is ~0
                        // and the top edge peeks at the horizon;
                        // before rise / after set frac is outside
                        // [0,1] and nothing draws. A NaN frac must
                        // not slip through into NaN coordinates.
                        if (!isFinite(o.frac) || o.frac < 0 || o.frac > 1)
                            continue

                        var riseAngle  = ends.rise
                        var setAngle   = ends.set
                        // Azimuth-paced traversal (endpoints exact);
                        // o.frac stays the time fraction for the
                        // Sun/Moon horizon overlays.
                        var renderFrac = Math.max(0, Math.min(1,
                            isFinite(o.renderFrac) ? o.renderFrac : o.frac))
                        var angle = riseAngle + (setAngle - riseAngle) * renderFrac
                        var ox = cx + R * Math.cos(angle)
                        var oy = acy - R * Math.sin(angle)
                        if (!isFinite(ox) || !isFinite(oy))
                            continue
                        // Lateral pad only; Sun may sit with top edge on canvas top (y≈0)
                        var edgePad = Math.min(sz + 2, W / 2)
                        if (ox < edgePad) ox = edgePad
                        if (ox > W - edgePad) ox = W - edgePad
                        if (o.name !== "Sun") {
                            var topPad = Math.min(sz + 2, Math.max(8, hy * 0.5))
                            if (oy < topPad) oy = topPad
                        } else {
                            // Keep exact peak geometry: center at sunPeakY when high
                            if (oy < sunSz) oy = sunSz
                        }
                        // Centre may sink to hy+sz at the
                        // endpoints (top edge at horizon).
                        if (oy > hy + sz) oy = hy + sz
                        drawn.push({
                            o: o, tx: ox, ty: oy, ox: ox, oy: oy, sz: sz,
                            effR: root._skyEffRadius(o.name, sz),
                            mass: root._skyMass(o.name),
                            label: (root.showSkyLabels && o.name !== "Sun") ? root.bodyLabel(o.name) : "",
                            above: true, pathAlt: pathAlt
                        })
                    }

                    // Display-only separation: true positions (tx, ty)
                    // stay put; markers/labels move around them.
                    root.layoutSkyBodies(drawn, W, hy, R)
                    var labelFont = Math.max(10, Math.min(12, Math.round(R * 0.085)))
                    ctx.font = "600 " + labelFont + "px sans-serif"
                    root.placeSkyLabels(drawn, W, hy, labelFont,
                        function(t) { return ctx.measureText(t).width },
                        W > 300 ? [{ x: W - 116, y: 6, w: 110, h: 42 }] : [])

                    // No true-position leader/dot: the geometry
                    // helper looked like a rod attached to nudged
                    // bodies (Neptune). Separation stays invisible.

                    drawn.sort(function(a, b) { return b.sz - a.sz })

                    for (var k = 0; k < drawn.length; k++) {
                        var d = drawn[k]
                        var o2 = d.o
                        var ox2 = d.ox
                        var oy2 = d.oy
                        var sz2 = d.sz

                        var imgName = ""
                        if (o2.images && o2.images.length > 0) {
                            var imgIdx = isFinite(o2.imageIndex)
                                ? Math.max(0, Math.min(o2.images.length - 1,
                                                       Math.round(o2.imageIndex)))
                                : 0
                            imgName = o2.images[imgIdx] || ""
                        } else if (typeof o2.image === "string") {
                            imgName = o2.image
                        }
                        if (o2.mode === "image" && imgName.length) {
                            var src = iconUrl(imgName)
                            // Draw full PNG with its own alpha — no circular clip
                            function paintBody(alpha) {
                                ctx.save()
                                if (alpha < 1)
                                    ctx.globalAlpha = alpha
                                if (o2.imageFlip) {
                                    ctx.translate(ox2, oy2)
                                    ctx.scale(-1, 1)
                                    ctx.drawImage(src, -sz2, -sz2, sz2 * 2, sz2 * 2)
                                } else {
                                    ctx.drawImage(src, ox2 - sz2, oy2 - sz2, sz2 * 2, sz2 * 2)
                                }
                                ctx.restore()
                            }
                            // Moon: full opacity always, also during
                            // rise/set (no translucency). Red overlay
                            // only in a narrow horizon window: ends
                            // fast on rise, starts late on set.
                            var moonLow = 0
                            var sunElev = 0
                            var sunLow = 0
                            if (o2.name === "Sun") {
                                sunElev = Math.max(0, Math.min(1, (hy - oy2) / Math.max(1, R)))
                                var sDayF = Math.max(0, Math.min(1, o2.frac))
                                var sEdgeDay = Math.max(0, 1 - Math.min(sDayF, 1 - sDayF) * 4)
                                sunLow = Math.max(0, Math.min(1,
                                    Math.max(1 - sunElev * 1.35, sEdgeDay * 0.85)))
                                // Soft radial glow behind the disc: the
                                // PNG is disc-only (soft limb, no baked
                                // halo), so the halo is this gradient —
                                // multi-stop, alpha to zero, no sharp
                                // circular edge. Brighter/warmer toward
                                // zenith, redder/dimmer at the horizon.
                                var glowR = sz2 * 1.65
                                var glowStrength = 0.45 + 0.55 * sunElev
                                var glowRed = 255
                                var glowGreen = Math.round(214 - 104 * sunLow)
                                var glowBlue = Math.round(110 - 70 * sunLow)
                                var glow = ctx.createRadialGradient(
                                    ox2, oy2, sz2 * 0.35, ox2, oy2, glowR)
                                glow.addColorStop(0, "rgba(" + glowRed + "," + glowGreen + "," + glowBlue + "," + (0.42 * glowStrength) + ")")
                                glow.addColorStop(0.35, "rgba(" + glowRed + "," + glowGreen + "," + glowBlue + "," + (0.18 * glowStrength) + ")")
                                glow.addColorStop(0.65, "rgba(" + glowRed + "," + glowGreen + "," + glowBlue + "," + (0.06 * glowStrength) + ")")
                                glow.addColorStop(1, "rgba(" + glowRed + "," + glowGreen + "," + glowBlue + ",0)")
                                ctx.save()
                                ctx.globalCompositeOperation = "lighter"
                                ctx.beginPath()
                                ctx.arc(ox2, oy2, glowR, 0, Math.PI * 2)
                                ctx.fillStyle = glow
                                ctx.fill()
                                ctx.restore()
                            }
                            if (o2.name === "Moon") {
                                var mDayF = Math.max(0, Math.min(1, o2.frac))
                                var mEdge = Math.min(mDayF, 1 - mDayF)
                                var mElev = Math.max(0, Math.min(1, (hy - oy2) / Math.max(1, R)))
                                var mEdgeDay = Math.max(0, 1 - mEdge * 10)
                                moonLow = Math.max(0, Math.min(1,
                                    Math.max(1 - mElev * 4, mEdgeDay * 0.85)))
                            }
                            if (o2.name === "Saturn") {
                                // Saturn PNG variants are skewed (disc squashed
                                // to an ellipse + black spot artifact), so Saturn
                                // is drawn procedurally after the ESA/Hubble
                                // heic2312a reference look (procedural only,
                                // image not embedded): pale-gold disc, red/
                                // orange/yellow northern bands, near-white
                                // equator, pale blue-grey south, faint ring
                                // spokes, rings darker grey-tan than the
                                // reference's bright white. Circular
                                // undistorted disc; ring openness follows
                                // the tilt variant. PNG not painted.
                                var satTilt = [0.42, 0.34, 0.26, 0.18, 0.10][Math.max(0, Math.min(4, Math.round(o2.imageIndex || 0)))]
                                var satDiscR = sz2 * 0.44
                                var satRingRx = sz2 * 0.98
                                var satRingRy = satRingRx * satTilt
                                var satRot = -0.14
                                // Deterministic speckle source: same texture every repaint.
                                var seed = 987654321
                                function rnd() {
                                    seed = (seed * 1103515245 + 12345) % 2147483648
                                    return seed / 2147483648
                                }
                                function mixc(a, b, t) {
                                    return [Math.round(a[0] + (b[0] - a[0]) * t),
                                            Math.round(a[1] + (b[1] - a[1]) * t),
                                            Math.round(a[2] + (b[2] - a[2]) * t)]
                                }
                                function rgba(c, a) {
                                    return "rgba(" + c[0] + "," + c[1] + "," + c[2] + "," + a + ")"
                                }
                                // Ring brightness profile across C/B/Cassini/A/Encke.
                                function ringProfile(f) {
                                    if (f < 0.63) return 0.30 + (f - 0.56) / 0.07 * 0.28
                                    if (f < 0.80) return 0.72 + Math.sin((f - 0.63) / 0.17 * Math.PI) * 0.28
                                    if (f < 0.845) return 0.16
                                    if (f < 0.935) return 0.62 + Math.sin((f - 0.845) / 0.09 * Math.PI) * 0.16
                                    if (f < 0.952) return 0.22
                                    return 0.58 - (f - 0.952) / 0.048 * 0.30
                                }
                                function ringBand(front, frac) {
                                    var brx = satRingRx * frac
                                    var bry = satRingRy * frac
                                    var bright = ringProfile(frac)
                                    var base = mixc([104, 94, 78], [194, 184, 162], bright)
                                    ctx.save()
                                    ctx.translate(ox2, oy2)
                                    ctx.rotate(satRot)
                                    // Along-ring shading + fine radial texture jitter.
                                    var g = ctx.createLinearGradient(-brx, 0, brx, 0)
                                    for (var gi = 0; gi <= 16; gi++) {
                                        var gt = gi / 16
                                        var shade = 0.52 + 0.48 * Math.sin(gt * Math.PI * 0.92 + 0.25)
                                        var jit = 0.90 + 0.10 * Math.sin(frac * 913 + gi * 37.7)
                                        g.addColorStop(gt, rgba(base, Math.min(0.92, bright * shade * jit * 0.82 + 0.05)))
                                    }
                                    ctx.beginPath()
                                    for (var si = 0; si <= 72; si++) {
                                        var ang = (front ? 0 : Math.PI) + si / 72 * Math.PI
                                        var px = Math.cos(ang) * brx
                                        var py = Math.sin(ang) * bry
                                        if (si === 0) ctx.moveTo(px, py)
                                        else ctx.lineTo(px, py)
                                    }
                                    ctx.strokeStyle = g
                                    ctx.lineWidth = Math.max(0.45, sz2 * 0.0082)
                                    ctx.stroke()
                                    ctx.restore()
                                }
                                function satRing(front) {
                                    for (var bi = 0; bi < 56; bi++)
                                        ringBand(front, 0.562 + bi / 55 * 0.434)
                                    // Ring spokes (heic2312a): faint grey
                                    // smudges midway out on both sides.
                                    ctx.save()
                                    ctx.translate(ox2, oy2)
                                    ctx.rotate(satRot)
                                    ctx.scale(1, Math.max(0.06, satTilt))
                                    var spokeA = front ? [0.35, 2.75] : [3.45, 5.95]
                                    for (var spi = 0; spi < spokeA.length; spi++) {
                                        for (var spj = 0; spj < 7; spj++) {
                                            var sang = spokeA[spi] + (spj - 3) * 0.045
                                            var sr0 = satRingRx * 0.66
                                            var sr1 = satRingRx * (0.80 + 0.02 * Math.sin(spj * 2.3))
                                            ctx.beginPath()
                                            ctx.moveTo(Math.cos(sang) * sr0, Math.sin(sang) * sr0)
                                            ctx.lineTo(Math.cos(sang + 0.03) * sr1,
                                                       Math.sin(sang + 0.03) * sr1)
                                            ctx.strokeStyle = "rgba(88,84,78,"
                                                + (0.10 - Math.abs(spj - 3) * 0.018) + ")"
                                            ctx.lineWidth = Math.max(0.6, sz2 * 0.012)
                                            ctx.stroke()
                                        }
                                    }
                                    ctx.restore()
                                }
                                satRing(false)
                                // Disc
                                ctx.save()
                                ctx.beginPath()
                                ctx.arc(ox2, oy2, satDiscR, 0, Math.PI * 2)
                                ctx.clip()
                                ctx.translate(ox2, oy2)
                                ctx.rotate(satRot)
                                var satR = satDiscR
                                // Base sphere tone under the bands.
                                var baseGrad = ctx.createRadialGradient(
                                    -satR * 0.42, -satR * 0.46, satR * 0.12,
                                    satR * 0.10, satR * 0.14, satR * 1.30)
                                baseGrad.addColorStop(0, "#f7ecd2")
                                baseGrad.addColorStop(0.55, "#e8d3a4")
                                baseGrad.addColorStop(1, "#b49a6e")
                                ctx.fillStyle = baseGrad
                                ctx.fillRect(-satR, -satR, satR * 2, satR * 2)
                                // Latitude palette, north pole to south pole.
                                var palStops = [
                                    [-1.00, [138, 132, 116]], [-0.86, [164, 140, 108]],
                                    [-0.72, [196, 146, 96]], [-0.58, [216, 164, 104]],
                                    [-0.46, [202, 148, 92]], [-0.34, [232, 192, 128]],
                                    [-0.22, [240, 214, 160]], [-0.10, [250, 240, 214]],
                                    [0.02, [252, 246, 226]], [0.12, [244, 230, 192]],
                                    [0.24, [228, 202, 152]], [0.36, [206, 180, 138]],
                                    [0.50, [188, 176, 148]], [0.64, [178, 168, 144]],
                                    [0.78, [162, 156, 138]], [0.90, [134, 136, 126]],
                                    [1.01, [118, 120, 110]]
                                ]
                                function palAt(t) {
                                    for (var pi = 1; pi < palStops.length; pi++) {
                                        if (t <= palStops[pi][0]) {
                                            var p0 = palStops[pi - 1], p1 = palStops[pi]
                                            return mixc(p0[1], p1[1],
                                                        (t - p0[0]) / Math.max(0.001, p1[0] - p0[0]))
                                        }
                                    }
                                    return palStops[palStops.length - 1][1]
                                }
                                // 36 soft-blended bands, spherical foreshortening:
                                // band centre y = sin(latitude), edges wavy.
                                var nBands = 36
                                for (var li = 0; li < nBands; li++) {
                                    var lat0 = -Math.PI / 2 + li / nBands * Math.PI
                                    var lat1 = -Math.PI / 2 + (li + 1) / nBands * Math.PI
                                    var y0 = Math.sin(lat0) * satR
                                    var y1 = Math.sin(lat1) * satR
                                    var ym = (y0 + y1) / 2
                                    var cTop = palAt(y0 / satR)
                                    var cMid = palAt(ym / satR)
                                    var cBot = palAt(y1 / satR)
                                    var phase = li * 2.39
                                    var amp = satR * 0.010 * Math.cos((lat0 + lat1) / 2)
                                    var bg = ctx.createLinearGradient(0, y0 - amp * 2, 0, y1 + amp * 2)
                                    bg.addColorStop(0, rgba(cTop, 0.92))
                                    bg.addColorStop(0.5, rgba(cMid, 0.96))
                                    bg.addColorStop(1, rgba(cBot, 0.92))
                                    ctx.beginPath()
                                    for (var xi = 0; xi <= 48; xi++) {
                                        var x = -satR + xi / 48 * satR * 2
                                        var y = y0 + Math.sin(x / satR * 2.7 + phase) * amp
                                                  + Math.sin(x / satR * 6.9 + phase * 2.1) * amp * 0.55
                                                  + Math.sin(x / satR * 15.3 + phase * 4.7) * amp * 0.25
                                        if (xi === 0) ctx.moveTo(x, y)
                                        else ctx.lineTo(x, y)
                                    }
                                    ctx.lineTo(satR, y1 + amp * 3)
                                    ctx.lineTo(-satR, y1 + amp * 3)
                                    ctx.closePath()
                                    ctx.fillStyle = bg
                                    ctx.fill()
                                }
                                // Fine turbulent streaks following latitude,
                                // fading toward the limb like the artwork.
                                var nStreak = sz2 > 90 ? 420 : 220
                                for (var ti = 0; ti < nStreak; ti++) {
                                    var ty = (rnd() * 2 - 1) * satR * 0.97
                                    var chord = Math.sqrt(Math.max(0, satR * satR - ty * ty))
                                    var tx = (rnd() * 2 - 1) * chord * 0.97
                                    var limbFade = 1 - (tx * tx) / Math.max(1, chord * chord)
                                    var tw = satR * (0.02 + rnd() * rnd() * 0.20) * (0.35 + chord / satR)
                                    var th = Math.max(0.4, satR * (0.004 + rnd() * 0.014))
                                    var light = rnd() > 0.44
                                    ctx.save(); ctx.translate(tx, ty); ctx.scale(1, th / tw)
                                    ctx.beginPath(); ctx.arc(0, 0, tw, 0, Math.PI * 2)
                                    ctx.fillStyle = light
                                        ? "rgba(255,248,226," + (0.018 + rnd() * 0.050) * limbFade + ")"
                                        : "rgba(116,88,48," + (0.018 + rnd() * 0.050) * limbFade + ")"
                                    ctx.fill(); ctx.restore()
                                }
                                // Chevron wisps at belt boundaries.
                                for (var wi = 0; wi < 90; wi++) {
                                    var wy = (rnd() * 2 - 1) * satR * 0.88
                                    var wchord = Math.sqrt(Math.max(0, satR * satR - wy * wy))
                                    var wx = (rnd() * 2 - 1) * wchord * 0.9
                                    var wl = satR * (0.05 + rnd() * 0.12)
                                    ctx.beginPath()
                                    ctx.moveTo(wx - wl, wy + wl * 0.10)
                                    ctx.quadraticCurveTo(wx, wy - wl * 0.16, wx + wl, wy + wl * 0.06)
                                    ctx.strokeStyle = "rgba(255,246,220," + (0.05 + rnd() * 0.09) + ")"
                                    ctx.lineWidth = Math.max(0.4, satR * 0.008)
                                    ctx.stroke()
                                }
                                // Oval storms with swirl rims.
                                var ovals = [[-0.40, -0.34, 0.115], [0.28, 0.20, 0.09],
                                             [0.54, -0.56, 0.07], [-0.18, 0.46, 0.06]]
                                for (var oi = 0; oi < ovals.length; oi++) {
                                    ctx.save()
                                    ctx.translate(ovals[oi][0] * satR, ovals[oi][1] * satR)
                                    ctx.scale(1, 0.36)
                                    var orad = ovals[oi][2] * satR
                                    var og = ctx.createRadialGradient(0, 0, orad * 0.1, 0, 0, orad)
                                    og.addColorStop(0, "rgba(255,250,234,0.42)")
                                    og.addColorStop(0.65, "rgba(250,238,206,0.22)")
                                    og.addColorStop(1, "rgba(250,238,206,0)")
                                    ctx.beginPath(); ctx.arc(0, 0, orad, 0, Math.PI * 2)
                                    ctx.fillStyle = og; ctx.fill()
                                    ctx.beginPath(); ctx.arc(0, 0, orad * 0.72, 0.3, Math.PI * 1.55)
                                    ctx.strokeStyle = "rgba(140,110,64,0.20)"
                                    ctx.lineWidth = Math.max(0.4, satR * 0.010)
                                    ctx.stroke()
                                    ctx.restore()
                                }
                                // North polar hexagon hint.
                                ctx.save()
                                ctx.translate(0, -satR * 0.80)
                                ctx.scale(1, 0.30)
                                ctx.beginPath()
                                for (var hi = 0; hi <= 6; hi++) {
                                    var hang = hi / 6 * Math.PI * 2 + 0.26
                                    var hx = Math.cos(hang) * satR * 0.30
                                    var hy2 = Math.sin(hang) * satR * 0.30
                                    if (hi === 0) ctx.moveTo(hx, hy2)
                                    else ctx.lineTo(hx, hy2)
                                }
                                ctx.strokeStyle = "rgba(96,84,58,0.05)"
                                ctx.lineWidth = Math.max(0.5, satR * 0.016)
                                ctx.stroke()
                                ctx.restore()
                                // Curved ring shadow across the disc.
                                ctx.beginPath()
                                for (var ci = 0; ci <= 48; ci++) {
                                    var cx = -satR + ci / 48 * satR * 2
                                    var cy = satR * 0.055
                                             - Math.cos(cx / satR * Math.PI / 2) * satRingRy * 0.28
                                    if (ci === 0) ctx.moveTo(cx, cy)
                                    else ctx.lineTo(cx, cy)
                                }
                                for (var cj = 48; cj >= 0; cj--) {
                                    var cx2 = -satR + cj / 48 * satR * 2
                                    var cy2 = satR * 0.105
                                              - Math.cos(cx2 / satR * Math.PI / 2) * satRingRy * 0.28
                                    ctx.lineTo(cx2, cy2)
                                }
                                ctx.closePath()
                                var shadow = ctx.createLinearGradient(0, -satR * 0.05, 0, satR * 0.32)
                                shadow.addColorStop(0, "rgba(44,32,16,0.09)")
                                shadow.addColorStop(0.55, "rgba(44,32,16,0.06)")
                                shadow.addColorStop(1, "rgba(44,32,16,0)")
                                ctx.fillStyle = shadow
                                ctx.fill()
                                // Photographic grain.
                                var nGrain = sz2 > 90 ? 450 : 220
                                for (var gri = 0; gri < nGrain; gri++) {
                                    var gy = (rnd() * 2 - 1) * satR
                                    var gchord = Math.sqrt(Math.max(0, satR * satR - gy * gy))
                                    var gx = (rnd() * 2 - 1) * gchord
                                    ctx.fillStyle = rnd() > 0.5
                                        ? "rgba(255,250,235," + (0.03 + rnd() * 0.05) + ")"
                                        : "rgba(70,52,28," + (0.03 + rnd() * 0.05) + ")"
                                    var gs = Math.max(0.5, satR * 0.006 * (0.5 + rnd()))
                                    ctx.fillRect(gx, gy, gs, gs)
                                }
                                ctx.restore()
                                // Limb darkening + terminator, highlight upper-left like the
                                // other planet artwork.
                                ctx.save()
                                ctx.beginPath()
                                ctx.arc(ox2, oy2, satDiscR, 0, Math.PI * 2)
                                ctx.clip()
                                var limb = ctx.createRadialGradient(
                                    ox2 - satDiscR * 0.44, oy2 - satDiscR * 0.48, satDiscR * 0.10,
                                    ox2 + satDiscR * 0.16, oy2 + satDiscR * 0.20, satDiscR * 1.30)
                                limb.addColorStop(0, "rgba(255,253,242,0.24)")
                                limb.addColorStop(0.34, "rgba(255,253,242,0.02)")
                                limb.addColorStop(0.66, "rgba(58,42,20,0.10)")
                                limb.addColorStop(0.88, "rgba(40,28,14,0.24)")
                                limb.addColorStop(1, "rgba(22,15,7,0.46)")
                                ctx.fillStyle = limb
                                ctx.fillRect(ox2 - satDiscR, oy2 - satDiscR, satDiscR * 2, satDiscR * 2)
                                var term = ctx.createLinearGradient(
                                    ox2 - satDiscR * 0.7, oy2 - satDiscR * 0.7,
                                    ox2 + satDiscR, oy2 + satDiscR)
                                term.addColorStop(0, "rgba(255,252,240,0.10)")
                                term.addColorStop(0.55, "rgba(0,0,0,0)")
                                term.addColorStop(1, "rgba(18,12,6,0.20)")
                                ctx.fillStyle = term
                                ctx.fillRect(ox2 - satDiscR, oy2 - satDiscR, satDiscR * 2, satDiscR * 2)
                                ctx.restore()
                                // Atmosphere rim: soft glow + bright upper-left arc.
                                ctx.beginPath()
                                ctx.arc(ox2, oy2, satDiscR + Math.max(0.5, sz2 * 0.008), 0, Math.PI * 2)
                                ctx.strokeStyle = "rgba(240,222,178,0.16)"
                                ctx.lineWidth = Math.max(1, sz2 * 0.022)
                                ctx.stroke()
                                ctx.beginPath()
                                ctx.arc(ox2, oy2, satDiscR - Math.max(0.4, sz2 * 0.006),
                                        Math.PI * 0.72, Math.PI * 1.62)
                                ctx.strokeStyle = "rgba(255,248,226,0.38)"
                                ctx.lineWidth = Math.max(0.6, sz2 * 0.010)
                                ctx.stroke()
                                satRing(true)
                            }
                            if (o2.name === "Neptune") {
                                // Neptune.png carries a bright diagonal rod/
                                // streak artifact: clean procedural disc with
                                // soft wavy bands only, no straight streak.
                                var nepR = sz2 * 0.703
                                ctx.save()
                                ctx.beginPath()
                                ctx.arc(ox2, oy2, nepR, 0, Math.PI * 2)
                                ctx.clip()
                                var nepGrad = ctx.createRadialGradient(
                                    ox2 - nepR * 0.45, oy2 - nepR * 0.5, nepR * 0.1,
                                    ox2, oy2, nepR * 1.25)
                                nepGrad.addColorStop(0, "#6db3e8")
                                nepGrad.addColorStop(0.45, "#2e7cc4")
                                nepGrad.addColorStop(1, "#123a63")
                                ctx.fillStyle = nepGrad
                                ctx.fillRect(ox2 - nepR, oy2 - nepR, nepR * 2, nepR * 2)
                                ctx.translate(ox2, oy2)
                                ctx.rotate(-0.12)
                                // Soft wavy bands only: no straight-edged streak/rod across
                                // the disc (the PNG artifact this replaces was a bright
                                // diagonal rod).
                                var nepBands = [
                                    [-0.46, 0.20, "255,255,255", 0.07],
                                    [-0.10, 0.24, "8,32,64", 0.14],
                                    [0.24, 0.18, "160,210,255", 0.06],
                                    [0.52, 0.16, "255,255,255", 0.05]
                                ]
                                for (var nbi = 0; nbi < nepBands.length; nbi++) {
                                    var nb = nepBands[nbi]
                                    var ny = nb[0] * nepR
                                    var nh = nb[1] * nepR
                                    var ngrad = ctx.createLinearGradient(0, ny - nh, 0, ny + nh)
                                    ngrad.addColorStop(0, "rgba(" + nb[2] + ",0)")
                                    ngrad.addColorStop(0.5, "rgba(" + nb[2] + "," + nb[3] + ")")
                                    ngrad.addColorStop(1, "rgba(" + nb[2] + ",0)")
                                    ctx.beginPath()
                                    for (var nxi = 0; nxi <= 32; nxi++) {
                                        var nx = -nepR + nxi / 32 * nepR * 2
                                        var nyy = ny - nh + Math.sin(nx / nepR * 2.6 + nbi * 1.9) * nepR * 0.03
                                        if (nxi === 0) ctx.moveTo(nx, nyy)
                                        else ctx.lineTo(nx, nyy)
                                    }
                                    for (var nxj = 32; nxj >= 0; nxj--) {
                                        var nx2 = -nepR + nxj / 32 * nepR * 2
                                        var ny2 = ny + nh + Math.sin(nx2 / nepR * 2.6 + nbi * 1.9) * nepR * 0.03
                                        ctx.lineTo(nx2, ny2)
                                    }
                                    ctx.closePath()
                                    ctx.fillStyle = ngrad
                                    ctx.fill()
                                }
                                ctx.restore()
                            } else if (o2.name !== "Saturn") {
                                // Saturn drawn procedurally above; every
                                // other body full opacity, Moon included.
                                paintBody(1)
                            }
                            // Moon phase: offset-shadow crest
                            // (King's technique). Dark overlay is
                            // a circle 1.8x the disc radius,
                            // centre offset toward the dark side,
                            // radial-gradient dark -> 100%
                            // transparent at its edge, masked to
                            // the disc by the clip (0.97*sz, the
                            // PNG limb) so the part of the shadow
                            // off the Moon is invisible and no
                            // ring spills outside. Rotated by the
                            // bright-limb tilt; earthshine stays
                            // faintly visible at the default 62%.
                            // Mask is a 72-gon polygon (0.7.34);
                            // the actual pie-sector cause was the
                            // outer sky clip rect being
                            // reinterpreted in this translated
                            // frame as the x>0,y>0 quadrant --
                            // removed in 0.7.35, see sky paint
                            // top. Gradient alpha is 0 beyond the
                            // shadow edge, so rect corners paint
                            // nothing.
                            if (o2.name === "Moon" && isFinite(o2.moonPhase)) {
                                var mg = root.moonShadowGeom(o2.moonPhase,
                                        root.moonDarknessPct)
                                // Lit part brighter (0.7.36, King:
                                // shadow good, visible part too
                                // dim): second disc draw with
                                // 'lighter' at 0.55, polygon-masked
                                // to the disc, BEFORE the shadow
                                // overlay so the dark side stays
                                // dark (fully dark at darkness
                                // 100, earthshine faint at 62).
                                {
                                    var moonR0 = sz2 * 0.97
                                    ctx.save()
                                    ctx.translate(ox2, oy2)
                                    ctx.beginPath()
                                    for (var bp = 0; bp <= 72; bp++) {
                                        var ba = bp / 72 * Math.PI * 2
                                        var bx = Math.cos(ba) * moonR0
                                        var by = Math.sin(ba) * moonR0
                                        if (bp === 0) ctx.moveTo(bx, by)
                                        else ctx.lineTo(bx, by)
                                    }
                                    ctx.closePath()
                                    ctx.clip()
                                    ctx.globalCompositeOperation = "lighter"
                                    ctx.globalAlpha = 0.55
                                    ctx.drawImage(src, -sz2, -sz2,
                                                  sz2 * 2, sz2 * 2)
                                    ctx.restore()
                                }
                                if (mg.maxAlpha > 0.005) {
                                    var moonR = sz2 * 0.97
                                    ctx.save()
                                    ctx.translate(ox2, oy2)
                                    if (isFinite(o2.moonTilt))
                                        ctx.rotate(o2.moonTilt * Math.PI / 180)
                                    ctx.beginPath()
                                    for (var mp = 0; mp <= 72; mp++) {
                                        var ma = mp / 72 * Math.PI * 2
                                        var mx = Math.cos(ma) * moonR
                                        var my = Math.sin(ma) * moonR
                                        if (mp === 0) ctx.moveTo(mx, my)
                                        else ctx.lineTo(mx, my)
                                    }
                                    ctx.closePath()
                                    ctx.clip()
                                    var shadowCx = mg.shadowX * moonR
                                    var shadowR = moonR * mg.shadowRadius
                                    var shadow = ctx.createRadialGradient(
                                        shadowCx, 0, 0,
                                        shadowCx, 0, shadowR)
                                    for (var ms = 0; ms < mg.stops.length; ms++)
                                        shadow.addColorStop(mg.stops[ms].at,
                                            "rgba(8,10,18,"
                                            + (mg.maxAlpha * mg.stops[ms].alpha)
                                            + ")")
                                    ctx.fillStyle = shadow
                                    ctx.fillRect(-moonR, -moonR,
                                                 moonR * 2, moonR * 2)
                                    ctx.restore()
                                }
                            }
                            // Moon: dynamic red overlay near rise/set
                            // (kept, same reds as Sun) — black overlay
                            // layer removed entirely.
                            if (o2.name === "Moon" && moonLow > 0.04) {
                                ctx.save()
                                // Polygon mask, same sector-clip
                                // hardening as the shadow crest.
                                ctx.beginPath()
                                for (var rp = 0; rp <= 72; rp++) {
                                    var ra = rp / 72 * Math.PI * 2
                                    var rx = ox2 + Math.cos(ra) * sz2 * 0.98
                                    var ry = oy2 + Math.sin(ra) * sz2 * 0.98
                                    if (rp === 0) ctx.moveTo(rx, ry)
                                    else ctx.lineTo(rx, ry)
                                }
                                ctx.closePath()
                                ctx.clip()
                                ctx.globalCompositeOperation = "source-atop"
                                ctx.fillStyle = "rgba(220,45,5," + (moonLow * 0.55) + ")"
                                ctx.fillRect(ox2 - sz2, oy2 - sz2, sz2 * 2, sz2 * 2)
                                ctx.fillStyle = "rgba(255,100,20," + (moonLow * 0.22) + ")"
                                ctx.fillRect(ox2 - sz2, oy2 - sz2, sz2 * 2, sz2 * 2)
                                ctx.restore()
                            }

                            // Sun: red/dark at rise & set ↔ bright/yellow at zenith.
                            // No hard circular clip: the PNG disc fills
                            // only ~0.71 of the half-box, so the old
                            // clip at 0.98*sz + flat wash painted a
                            // half-opaque ring with a sharp edge
                            // around the disc. Both overlays are now
                            // radial gradients, strongest inward and
                            // fading to zero outward into the glow.
                            if (o2.name === "Sun") {
                                var elev = sunElev
                                var low = sunLow

                                if (low > 0.04) {
                                    // Deep red/orange near horizon, same
                                    // hues/centre alphas as before.
                                    // source-atop tints only existing
                                    // pixels (disc + glow); the gradient
                                    // alpha fades the tint out by
                                    // 1.0*sz so no ring edge remains.
                                    var redR = sz2 * 1.0
                                    var redGrad = ctx.createRadialGradient(
                                        ox2, oy2, 0, ox2, oy2, redR)
                                    redGrad.addColorStop(0, "rgba(220,45,5," + (low * 0.55) + ")")
                                    redGrad.addColorStop(0.62, "rgba(220,45,5," + (low * 0.34) + ")")
                                    redGrad.addColorStop(1, "rgba(220,45,5,0)")
                                    var orangeGrad = ctx.createRadialGradient(
                                        ox2, oy2, 0, ox2, oy2, redR)
                                    orangeGrad.addColorStop(0, "rgba(255,100,20," + (low * 0.22) + ")")
                                    orangeGrad.addColorStop(0.62, "rgba(255,100,20," + (low * 0.14) + ")")
                                    orangeGrad.addColorStop(1, "rgba(255,100,20,0)")
                                    ctx.save()
                                    ctx.globalCompositeOperation = "source-atop"
                                    ctx.beginPath()
                                    ctx.arc(ox2, oy2, redR, 0, Math.PI * 2)
                                    ctx.fillStyle = redGrad
                                    ctx.fill()
                                    ctx.beginPath()
                                    ctx.arc(ox2, oy2, redR, 0, Math.PI * 2)
                                    ctx.fillStyle = orangeGrad
                                    ctx.fill()
                                    ctx.restore()
                                }

                                if (elev > 0.35 && low < 0.5) {
                                    // Yellow-bright lift toward zenith
                                    var boost = ((elev - 0.35) / 0.65) * (1 - low)
                                    ctx.save()
                                    ctx.globalCompositeOperation = "lighter"
                                    ctx.globalAlpha = 0.12 + 0.38 * boost
                                    ctx.drawImage(src, ox2 - sz2, oy2 - sz2, sz2 * 2, sz2 * 2)
                                    // Warm yellow wash at peak as a
                                    // radial gradient: centre alpha as
                                    // before, fading to zero at 1.25*sz
                                    // where it merges into the outer
                                    // glow (1.65*sz) as one falloff.
                                    var washA = 0.08 + 0.18 * boost
                                    var washR = sz2 * 1.25
                                    var washGrad = ctx.createRadialGradient(
                                        ox2, oy2, 0, ox2, oy2, washR)
                                    washGrad.addColorStop(0, "rgba(255,230,120," + washA + ")")
                                    washGrad.addColorStop(0.45, "rgba(255,230,120," + (washA * 0.55) + ")")
                                    washGrad.addColorStop(1, "rgba(255,230,120,0)")
                                    ctx.globalAlpha = 1
                                    ctx.beginPath()
                                    ctx.arc(ox2, oy2, washR, 0, Math.PI * 2)
                                    ctx.fillStyle = washGrad
                                    ctx.fill()
                                    ctx.restore()
                                }
                            }

                        } else {
                            var g2 = ctx.createRadialGradient(ox2, oy2, 0, ox2, oy2, sz2 * 3.5)
                            g2.addColorStop(0, o2.halo || "rgba(255,255,255,0.15)")
                            g2.addColorStop(1, "rgba(0,0,0,0)")
                            ctx.beginPath()
                            ctx.arc(ox2, oy2, sz2 * 3.5, 0, Math.PI * 2)
                            ctx.fillStyle = g2
                            ctx.fill()
                            ctx.beginPath()
                            ctx.arc(ox2, oy2, sz2, 0, Math.PI * 2)
                            ctx.fillStyle = o2.color
                            ctx.fill()
                        }
                    }

                    // Horizon gradient (King's geometry): bodies
                    // are fully drawn from the widget top down to
                    // the scrubber top edge (stripTop, 0% erase),
                    // then fade through the scrubber strip to
                    // 100% transparent at the tabloids top edge
                    // (tabTop). The visible scrubber (z 10) draws
                    // over the semitransparent tail by design.
                    // destination-out erases only canvas pixels;
                    // horizon line/ticks (above stripTop) are
                    // redrawn crisp, labels after the fade.
                    if (tabTop > stripTop) {
                        // Logarithmic transition (0.7.36):
                        // 17 sampled stops of horizonFadeAlpha
                        // (k=9), endpoints exact 0 and 1.
                        var horizonFade = ctx.createLinearGradient(0, stripTop, 0, tabTop)
                        for (var hf = 0; hf <= 16; hf++) {
                            var ht = hf / 16
                            horizonFade.addColorStop(ht,
                                "rgba(0,0,0," + root.horizonFadeAlpha(ht) + ")")
                        }
                        ctx.save()
                        ctx.globalCompositeOperation = "destination-out"
                        ctx.fillStyle = horizonFade
                        ctx.fillRect(0, stripTop, W, tabTop - stripTop)
                        ctx.restore()
                    }
                    // Erase everything at/below the tabloids top
                    // edge (replaces the old sky clip rect, see
                    // above): destination-out only touches canvas
                    // pixels, glass/tabloids behind/above unaffected.
                    if (tabTop < H) {
                        ctx.save()
                        ctx.globalCompositeOperation = "destination-out"
                        ctx.fillStyle = "rgba(0,0,0,1)"
                        ctx.fillRect(0, tabTop, W, H - tabTop)
                        ctx.restore()
                    }
                    drawHorizon(true)

                    // Name labels on top of the discs, on a faint pill so
                    // they stay readable over glass and bright bodies.
                    ctx.font = "600 " + labelFont + "px sans-serif"
                    ctx.textAlign = "center"
                    ctx.textBaseline = "middle"
                    for (var ki = 0; ki < drawn.length; ki++) {
                        var kd = drawn[ki]
                        if (!kd.showLabel)
                            continue
                        ctx.beginPath()
                        if (typeof ctx.roundRect === "function")
                            ctx.roundRect(kd.labelX, kd.labelY, kd.labelW, kd.labelH, kd.labelH / 2)
                        else
                            ctx.rect(kd.labelX, kd.labelY, kd.labelW, kd.labelH)
                        ctx.fillStyle = "rgba(10,14,24,0.38)"
                        ctx.fill()
                        ctx.fillStyle = "rgba(231,191,126,0.94)"
                        ctx.fillText(kd.label, kd.labelX + kd.labelW / 2,
                                     kd.labelY + kd.labelH / 2 + 0.5)
                    }

                    ctx.restore()
                    // No below-horizon fill — glass continues uninterrupted into tabloid strip
                }
            }

            // Live clock (Text, not Canvas) so it always tracks scrub offset
            Text {
                id: skyClock
                z: 5
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: 16
                anchors.rightMargin: 16
                visible: Plasmoid.configuration.showClock !== false
                color: "#ebe7bf7e"
                font.pixelSize: Math.max(22, Math.round(Math.min(parent.width, parent.height) * 0.07))
                font.weight: Font.DemiBold
                text: {
                    var _ = root.skyPaintTick  // rebind on every scrub tick
                    var d = new Date(root.currentSkyMs())
                    var hh = d.getHours()
                    var mm = d.getMinutes()
                    return (hh < 10 ? "0" : "") + hh + ":" + (mm < 10 ? "0" : "") + mm
                }
            }

            // Glass time scrubber: −72 h … +72 h, 1 h steps
            // Hover + mouse wheel / touchpad scroll only (no click-drag).
            // Center = present; auto-snaps after 60 s idle.
            // No background rectangle: this Item does not clip the
            // sky. Canvas clip ends at the tabloids top edge;
            // bodies fade through this strip (0% erase at its top,
            // 100% at tabloids) and the track/handle visuals
            // (z 10) draw over the semitransparent tail by design,
            // unless hidden by the transparency setting.
            Item {
                id: scrubBar
                z: 10
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: infoPanel.top
                anchors.leftMargin: 28
                anchors.rightMargin: 28
                anchors.bottomMargin: 2
                height: 28

                property bool hovered: scrubHover.containsMouse
                property int hours: root.timeOffsetHours

                function applyHours(h) {
                    var n = Number(h)
                    var v = isFinite(n) ? Math.round(n) : 0
                    if (v < -72) v = -72
                    if (v > 72) v = 72
                    root.setTimeOffsetHours(v)
                    skyCanvas.requestPaint()
                    if (v === 0)
                        snapBackTimer.stop()
                    else
                        snapBackTimer.restart()
                }

                function nudgeHours(delta) {
                    applyHours(root.timeOffsetHours + delta)
                }

                // Soft glass track
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 3
                    radius: 1.5
                    visible: root.scrubberAlpha > 0
                    color: Qt.rgba(0.906, 0.749, 0.494, (scrubBar.hovered ? 0.22 : 0.10) * root.scrubberAlpha) // elephant
                    border.color: Qt.rgba(0.906, 0.749, 0.494, (scrubBar.hovered ? 0.18 : 0.06) * root.scrubberAlpha)
                    border.width: 1
                }

                // Center tick (present)
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1
                    height: 8
                    visible: root.scrubberAlpha > 0
                    color: Qt.rgba(0.906, 0.749, 0.494, 0.20 * root.scrubberAlpha)
                }

                // Handle (position only — not draggable)
                Rectangle {
                    id: scrubHandle
                    width: 12
                    height: 12
                    radius: 6
                    anchors.verticalCenter: parent.verticalCenter
                    x: {
                        var t = Math.max(0, Math.min(1, (scrubBar.hours + 72) / 144))
                        return t * Math.max(0, scrubBar.width - width)
                    }
                    visible: root.scrubberAlpha > 0
                    color: scrubBar.hovered ? Qt.rgba(0, 0.827, 0.722, 0.45 * root.scrubberAlpha) : Qt.rgba(0.906, 0.749, 0.494, 0.28 * root.scrubberAlpha) // hover teal
                    border.color: Qt.rgba(0.906, 0.749, 0.494, 0.35 * root.scrubberAlpha)
                    border.width: 1
                    opacity: (scrubBar.hovered ? 0.95 : 0.55) * root.scrubberAlpha
                }

                // Hover + wheel; click resets to present (0). No custom cursor.
                MouseArea {
                    id: scrubHover
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    preventStealing: true
                    propagateComposedEvents: false
                    cursorShape: Qt.ArrowCursor
                    pressAndHoldInterval: 1000000
                    onPressed: function(mouse) { mouse.accepted = true }
                    onReleased: function(mouse) { mouse.accepted = true }
                    onPressAndHold: function(mouse) {
                        mouse.accepted = true
                        full.cancelAppletEdit()
                    }
                    onClicked: function(mouse) {
                        // Single click → now (same as idle snap, immediate)
                        scrubBar.applyHours(0)
                        mouse.accepted = true
                    }
                    onDoubleClicked: function(mouse) { mouse.accepted = true }
                    onWheel: function(wheel) {
                        // Fallback path (some stacks deliver wheel to MouseArea)
                        var dy = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y
                               : (wheel.pixelDelta.y !== 0 ? wheel.pixelDelta.y : 0)
                        if (dy === 0) {
                            wheel.accepted = false
                            return
                        }
                        if (!isFinite(dy)) {
                            wheel.accepted = false
                            return
                        }
                        // Scroll up / finger up → later time (+h); down → earlier (−h)
                        var steps = dy > 0 ? 1 : -1
                        if (Math.abs(dy) >= 120)
                            steps = Math.round(dy / 120)
                        if (steps === 0)
                            steps = dy > 0 ? 1 : -1
                        steps = Math.max(-24, Math.min(24, steps))
                        scrubBar.nudgeHours(steps)
                        wheel.accepted = true
                    }
                }

                // Preferred: WheelHandler (mouse wheel + touchpad scroll while hovered)
                WheelHandler {
                    id: scrubWheel
                    // active only when pointer is over the bar
                    enabled: scrubBar.hovered
                    acceptedDevices: PointerDevice.Mouse
                                     | PointerDevice.TouchPad
                    orientation: Qt.Vertical
                    property real _accum: 0
                    onWheel: function(event) {
                        // angleDelta: 120 per notch; pixelDelta: touchpad pixels
                        var dy = event.angleDelta.y
                        if (dy === 0)
                            dy = event.pixelDelta.y
                        if (!isFinite(dy) || dy === 0)
                            return
                        if (!isFinite(scrubWheel._accum))
                            scrubWheel._accum = 0
                        // Accumulate fractional touchpad motion into 1 h
                        // steps, then apply them in ONE recompute — a fast
                        // flick used to trigger an astronomy recompute
                        // (and repaint) per hour stepped.
                        scrubWheel._accum += dy
                        var stepUnit = event.pixelDelta.y !== 0 ? 40 : 120
                        var steps = scrubWheel._accum >= 0
                            ? Math.floor(scrubWheel._accum / stepUnit)
                            : Math.ceil(scrubWheel._accum / stepUnit)
                        if (steps !== 0) {
                            scrubWheel._accum -= steps * stepUnit
                            scrubBar.nudgeHours(Math.max(-144, Math.min(144, steps)))
                        }
                        event.accepted = true
                    }
                }

                // Offset label while hovering with non-zero offset
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.top
                    anchors.bottomMargin: 1
                    visible: root.scrubberAlpha > 0 && scrubBar.hovered && scrubBar.hours !== 0
                    text: (scrubBar.hours > 0 ? "+" : "") + scrubBar.hours + " h"
                    color: Qt.rgba(0.906, 0.749, 0.494, 0.55 * root.scrubberAlpha)
                    font.pixelSize: 10
                    font.bold: true
                }

                Timer {
                    id: snapBackTimer
                    interval: 60000
                    repeat: false
                    onTriggered: {
                        root.snapTimeToPresent()
                        skyCanvas.requestPaint()
                    }
                }
            }

            // Rise/set info strip (~2× card + type size)
            Item {
                id: infoPanel
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 104
                anchors.bottomMargin: 10
                z: 1

                onYChanged: skyCanvas.requestPaint()
                onHeightChanged: skyCanvas.requestPaint()

                // Always show all body tabloids (day and night); times reorder by cycle
                property var skyObjects: root.objects
                // Layout: equal gaps, equal side margins, never overflow
                // right edge. Cards shrink to fit; the gap keeps a sane
                // minimum instead of collapsing to 0 (cards touching)
                // while cards stay at their ideal width.
                readonly property int tabloidMinSide: 16
                readonly property int tabloidIdealGap: 5
                readonly property int tabloidIdealCardW: 112
                readonly property int tabloidCount: skyObjects ? skyObjects.length : 0

                readonly property int tabloidGap: {
                    var n = tabloidCount
                    var W = width
                    if (n <= 1 || !isFinite(W) || W <= 0)
                        return 0
                    var maxInner = Math.max(0, W - 2 * tabloidMinSide)
                    var need = n * tabloidIdealCardW + (n - 1) * tabloidIdealGap
                    if (need <= maxInner)
                        return tabloidIdealGap
                    return W < 360 ? 3 : 4
                }

                readonly property int tabloidCardW: {
                    var n = tabloidCount
                    var W = width
                    if (n <= 0 || !isFinite(W) || W <= 0)
                        return tabloidIdealCardW
                    var maxInner = Math.max(0, W - 2 * tabloidMinSide)
                    if (n === 1)
                        return Math.max(20, Math.min(tabloidIdealCardW, maxInner))
                    var cardW = Math.floor((maxInner - (n - 1) * tabloidGap) / n)
                    return Math.max(20, Math.min(tabloidIdealCardW, cardW))
                }

                readonly property int tabloidRowW: {
                    var n = tabloidCount
                    if (n <= 0)
                        return 0
                    return n * tabloidCardW + Math.max(0, n - 1) * tabloidGap
                }

                // Clip so nothing paints past the glass edge
                clip: true

                Row {
                    id: tabloidRow
                    anchors.verticalCenter: parent.verticalCenter
                    // Equal left/right remainder (always ≥ tabloidMinSide when fit math holds)
                    x: Math.max(0, Math.floor((infoPanel.width - infoPanel.tabloidRowW) / 2))
                    spacing: infoPanel.tabloidGap
                    width: infoPanel.tabloidRowW
                    height: 92

                    Repeater {
                        model: infoPanel.skyObjects

                        delegate: Item {
                            width: infoPanel.tabloidCardW
                            height: 92
                            // Day: rise (orange) then set (blue)
                            // Night: last set (blue) then next rise (orange)
                            readonly property var body: modelData ? modelData : ({})
                            readonly property bool night: body.aboveHorizon === false
                            readonly property var topTime: night ? body.setTime : body.riseTime
                            readonly property var botTime: night ? body.riseTime : body.setTime
                            readonly property color topColor: night ? "#7ec8ff" : "#ffc864"
                            readonly property color botColor: night ? "#ffc864" : "#7ec8ff"

                            Rectangle {
                                anchors.fill: parent
                                radius: Math.min(14, width * 0.12)
                                color: Qt.rgba(root.tabloidTint.r, root.tabloidTint.g,
                                               root.tabloidTint.b, root.tabloidTintAlpha)
                                border.color: night ? "#44a0ff88" : "#55e7bf7e"
                                border.width: 1
                            }

                            Column {
                                anchors.centerIn: parent
                                spacing: infoPanel.tabloidCardW < 36 ? 2 : 4
                                width: Math.max(0, parent.width - 8)

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: root.bodyLabel(body.name || "")
                                    textFormat: Text.PlainText
                                    color: night ? "#cfe7bf7e" : "#f2e7bf7e"
                                    font.pixelSize: Math.max(10, Math.min(15, infoPanel.tabloidCardW * 0.26))
                                    font.bold: true
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: topTime ? formatTime(topTime) : "--:--"
                                    color: topColor
                                    font.pixelSize: Math.max(9, Math.min(13, infoPanel.tabloidCardW * 0.24))
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: botTime ? formatTime(botTime) : "--:--"
                                    color: botColor
                                    font.pixelSize: Math.max(9, Math.min(13, infoPanel.tabloidCardW * 0.24))
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Astronomy ─────────────────────────────────────────────────────

    function computeObjects() {
        var date = new Date(root.currentSkyMs())
        if (isNaN(date.getTime()))
            date = new Date()
        var observer
        try {
            observer = new Astronomy.Observer(userLat, userLon, 0)
        } catch (e) {
            console.log("Astronomy not available:", e)
            return []
        }

        // SearchRiseSet/SearchHourAngle may return null (polar day/night,
        // body never rises) or an invalid date; normalise both to null.
        function validTime(t) {
            return (t && t.date && isFinite(t.date.getTime())) ? t : null
        }

        var bodyNames = ["Sun","Moon","Mercury","Venus","Mars","Jupiter","Saturn","Uranus","Neptune"]
        var result = []

        for (var i = 0; i < bodyNames.length; i++) {
            var name = bodyNames[i]
            // One body failing (missing from the library, polar geometry,
            // …) must not blank the whole sky.
            try {
                var body = Astronomy.Body ? Astronomy.Body[name] : undefined
                if (body === undefined || body === null)
                    continue
                var cfg  = iconConfig[name] || { mode: "color", color: "#e7bf7e", halo: "#33e7bf7e", size: 7 }

                var eq  = Astronomy.Equator(body, date, observer, true, true)
                if (!eq || !isFinite(eq.ra) || !isFinite(eq.dec))
                    continue
                var hor = Astronomy.Horizon(date, observer, eq.ra, eq.dec, "normal")
                var alt = hor ? hor.altitude : NaN
                if (!isFinite(alt))
                    continue
                var aboveHorizon = alt >= 0

                // Times for tabloids + arc frac:
                // Day:  riseTime = last rise, setTime = next set
                // Night: riseTime = next rise, setTime = last set  (UI swaps order + colors)
                var rise = null
                var set  = null
                var frac = 0

                if (aboveHorizon) {
                    rise = validTime(Astronomy.SearchRiseSet(body, observer, +1, date, -1))
                    set  = validTime(Astronomy.SearchRiseSet(body, observer, -1, date, +1))
                    if (rise && set) {
                        var span = set.date.getTime() - rise.date.getTime()
                        frac = span > 0
                            ? (date.getTime() - rise.date.getTime()) / span
                            : 0.5
                    } else {
                        frac = 0.5
                    }
                } else {
                    var lastSet  = validTime(Astronomy.SearchRiseSet(body, observer, -1, date, -1))
                    var nextRise = validTime(Astronomy.SearchRiseSet(body, observer, +1, date, +1))
                    set  = lastSet
                    rise = nextRise
                    // Frac outside [0,1] so paint skips the body (true night)
                    if (lastSet) {
                        var prevRise = validTime(Astronomy.SearchRiseSet(body, observer, +1, lastSet.date, -1))
                        if (prevRise) {
                            var daySpan = lastSet.date.getTime() - prevRise.date.getTime()
                            frac = daySpan > 0
                                ? (date.getTime() - prevRise.date.getTime()) / daySpan
                                : 1.5
                        } else {
                            frac = 1.5
                        }
                    } else if (nextRise) {
                        frac = -0.5
                    } else {
                        frac = 1.5
                    }
                }
                if (!isFinite(frac))
                    frac = aboveHorizon ? 0.5 : 1.5
                frac = Math.max(-1, Math.min(2, frac))

                // Render position paced by normalised azimuth
                // (endpoints exact); frac above stays the time
                // fraction for overlays/tabloids. Fallback inside
                // azimuthFrac covers polar/missing rise-set.
                var renderFrac = Math.max(0, Math.min(1, frac))
                if (aboveHorizon && rise && set) {
                    function azimuthAt(when) {
                        var e = Astronomy.Equator(body, when, observer, true, true)
                        if (!e || !isFinite(e.ra) || !isFinite(e.dec))
                            return NaN
                        var h = Astronomy.Horizon(when, observer, e.ra, e.dec, "normal")
                        return h ? h.azimuth : NaN
                    }
                    renderFrac = azimuthFrac(hor ? hor.azimuth : NaN,
                                             azimuthAt(rise.date),
                                             azimuthAt(set.date),
                                             renderFrac)
                }

                var transit = Astronomy.SearchHourAngle(body, observer, 0, date, +1)
                var maxAlt  = (transit && transit.hor && isFinite(transit.hor.altitude))
                    ? transit.hor.altitude : Math.max(alt, 10)
                maxAlt = Math.max(5, Math.min(90, maxAlt))

                var moonPhase = NaN
                var moonTilt = 0
                if (name === "Moon") {
                    // MoonPhase: 0=new, 180=full. Continuous dark
                    // overlay on the full disc (moonPhaseGeom in
                    // paint), replacing the 8 phase PNGs.
                    moonPhase = Astronomy.MoonPhase(date)
                    // Bright-limb tilt: position angle of the Sun
                    // as seen from the Moon (east from north),
                    // mapped to screen rotation of the overlay
                    // (facing south: east is left). Clamped so a
                    // near-zenith swing cannot flip the crest.
                    try {
                        var sunEq = Astronomy.Equator(Astronomy.Body.Sun,
                                                      date, observer, true, true)
                        if (sunEq && isFinite(sunEq.ra) && isFinite(sunEq.dec)
                                && isFinite(moonPhase)) {
                            var dRa = (sunEq.ra - eq.ra) * 15 * Math.PI / 180
                            var decS = sunEq.dec * Math.PI / 180
                            var decM = eq.dec * Math.PI / 180
                            var chi = Math.atan2(
                                Math.cos(decS) * Math.sin(dRa),
                                Math.sin(decS) * Math.cos(decM)
                                    - Math.cos(decS) * Math.sin(decM) * Math.cos(dRa))
                            var litAngle = Math.atan2(-Math.cos(chi), -Math.sin(chi))
                            var localLit = (moonPhase % 360 + 360) % 360 < 180 ? 0 : Math.PI
                            var tilt = (litAngle - localLit) * 180 / Math.PI
                            tilt = ((tilt + 540) % 360) - 180
                            moonTilt = Math.max(-80, Math.min(80, tilt))
                        }
                    } catch (e) { moonTilt = 0 }
                }

                var saturnImageIndex = 4
                var saturnFlip = false
                if (name === "Saturn") {
                    var illum = Astronomy.Illumination(body, date)
                    var tilt = (illum && isFinite(illum.ring_tilt)) ? illum.ring_tilt : 0
                    saturnFlip = tilt > 0
                    saturnImageIndex = 4 - Math.min(4, Math.floor(Math.abs(tilt) / 6))
                }

                var jupiterImageIndex = 0
                var jupiterFlip = false
                if (name === "Jupiter") {
                    var periodMs = 9.925 * 3600000
                    var epochOffset = 9.5
                    var epoch = new Date("2000-01-01T12:00:00Z").getTime() + epochOffset * 3600000
                    var elapsed = date.getTime() - epoch
                    var cml = ((-(elapsed % periodMs) / periodMs * 360) + 360) % 360
                    if (isFinite(cml)) {
                        var grsDist = Math.min(cml, 360 - cml)
                        var pos = grsDist / 180
                        if (pos < 0.5) {
                            var spotPos = pos * 2
                            var step = Math.floor(spotPos * 4)
                            jupiterImageIndex = Math.max(0, Math.min(4, 4 - step))
                            jupiterFlip = cml > 180
                        }
                    }
                }

                var cfgSize = isFinite(cfg.size) && cfg.size > 0 ? cfg.size : 7
                result.push({
                    name: name,
                    maxAlt: maxAlt,
                    aboveHorizon: aboveHorizon,
                    riseTime: rise ? rise.date : null,
                    setTime:  set  ? set.date  : null,
                    frac: frac,
                    renderFrac: renderFrac,
                    mode: cfg.mode,
                    size: Math.max(1, cfgSize * root.planetScale),
                    color: cfg.color  || "#e7bf7e",
                    halo:  cfg.halo   || "#33e7bf7e",
                    image: cfg.image  || (cfg.images ? cfg.images[0] : ""),
                    images: cfg.images || null,
                    moonPhase: moonPhase,
                    moonTilt: moonTilt,
                    imageIndex: name === "Saturn"  ? saturnImageIndex
                              : name === "Jupiter" ? jupiterImageIndex
                              : 0,
                    imageFlip: name === "Jupiter" ? jupiterFlip
                             : name === "Saturn"  ? saturnFlip
                             : false
                })
            } catch (e) {
                console.log("computeObjects: skipping", name, e)
            }
        }
        return result
    }

    function formatTime(d) {
        if (!d || !isFinite(d.getTime()))
            return "--:--"
        var local = new Date(d.getTime())
        var hh = local.getHours()
        var mm = local.getMinutes()
        return (hh < 10 ? "0" : "") + hh + ":" + (mm < 10 ? "0" : "") + mm
    }

    function loadAllImages(canvas) {
        if (!canvas) return
        var allImages = [
            "Sun.png", "Moon4.png", "Mercury.png", "Venus.png",
            "Mars.png", "Uranus.png", "Neptune.png"
        ]
        var multi  = ["Jupiter", "Saturn"]
        var counts = { Jupiter: 5, Saturn: 5 }
        for (var m = 0; m < multi.length; m++) {
            var nm = multi[m]
            for (var k = 0; k < counts[nm]; k++)
                allImages.push(nm + k + ".png")
        }
        for (var n = 0; n < allImages.length; n++) {
            try {
                canvas.loadImage(iconUrl(allImages[n]))
            } catch (e) {
                // Canvas already gone / image missing: paint falls back
                // to the colour dot for bodies without a loaded image.
            }
        }
    }
}
