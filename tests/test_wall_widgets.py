# SPDX-License-Identifier: MIT
"""Wall widgets: elephant foreground, weather wall scale, planisphere clock."""
import json
import math
import pathlib
import shutil
import subprocess
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent


def read(p):
    return (ROOT / p).read_text(encoding="utf-8")


class WallWidgetsTest(unittest.TestCase):
    def test_elephant_foreground_not_white(self):
        colors = read("shared/glass/KoollookColors.qml")
        self.assertIn("elephantYellow: koollookGold", colors)
        self.assertIn('koollookGold: "#e7bf7e"', colors)
        # Light-mode glass tint/solid background may be white (surface,
        # allowlisted); the foreground role must be elephant.
        fg = colors[colors.index("readonly property color foreground:"):]
        fg = fg[:fg.index("readonly property color todayAccent")]
        self.assertIn("elephantYellow", fg)
        self.assertNotIn("#ffffff", fg)
        card = read("plasmoids/com.koollook.calendar/contents/ui/EventCard.qml")
        self.assertNotIn("#ffffff", card)
        self.assertIn("#e7bf7e", card)

    def test_weather_wall_scale(self):
        w = read("plasmoids/com.koollook.weather/contents/ui/main.qml")
        self.assertIn("wallScale", w)
        self.assertIn("weatherRoot.wallScale", w)
        self.assertIn("innerPad", w)
        self.assertNotIn("Kirigami.Theme.smallFont.pointSize", w)

    def test_planisphere_clock_elephant_toggle(self):
        m = read("plasmoids/com.koollook.planisphere/contents/ui/main.qml")
        self.assertIn('color: "#ebe7bf7e"', m)
        self.assertIn("Plasmoid.configuration.showClock", m)
        self.assertIn('name="showClock"', read(
            "plasmoids/com.koollook.planisphere/contents/config/main.xml"))
        cfg = read("plasmoids/com.koollook.planisphere/contents/ui/config/ConfigGeneral.qml")
        self.assertIn('i18n("Show clock")', cfg)
        po = read("plasmoids/com.koollook.planisphere/contents/locale/et/"
                  "LC_MESSAGES/plasma_applet_com.koollook.planisphere.po")
        self.assertIn('msgid "Show clock"\nmsgstr "Näita kella"', po)

    def test_planisphere_track_transparency(self):
        # One celestial track transparency setting (not per-body).
        m = read("plasmoids/com.koollook.planisphere/contents/ui/main.qml")
        self.assertIn("Plasmoid.configuration.celestialTrackTransparencyPct", m)
        self.assertIn('name="celestialTrackTransparencyPct"', read(
            "plasmoids/com.koollook.planisphere/contents/config/main.xml"))
        # Legacy per-body keys remain only for migration.
        self.assertIn("planetTrackTransparencyPct", m)
        self.assertIn("root.trackAlpha(o.name)", m)
        self.assertNotIn("rgba(200,215,235,0.13)", m)
        cfg = read("plasmoids/com.koollook.planisphere/contents/ui/config/ConfigGeneral.qml")
        self.assertIn('i18n("Celestial bodies track transparency (%):")', cfg)
        self.assertNotIn("Planet track transparency", cfg)
        self.assertNotIn("Sun track transparency", cfg)
        self.assertNotIn("Moon track transparency", cfg)
        self.assertIn('i18n("Celestial bodies names:")', cfg)
        self.assertIn('i18n("Celestial bodies size (×10):")', cfg)
        po = read("plasmoids/com.koollook.planisphere/contents/locale/et/"
                  "LC_MESSAGES/plasma_applet_com.koollook.planisphere.po")
        self.assertIn("Taevakehade jälje läbipaistvus", po)
        self.assertIn("Taevakehade nimed", po)
        self.assertIn("Taevakehade suurus", po)

    def test_planisphere_track_transparency_alpha_endpoints(self):
        # Deterministic alpha mapping: 100% transparent -> 0,
        # 0% -> 1, default 87% -> 0.13.
        def alpha(pct):
            return 1 - max(0, min(100, pct)) / 100
        self.assertEqual(alpha(100), 0)
        self.assertEqual(alpha(0), 1)
        self.assertAlmostEqual(alpha(87), 0.13)
        m = read("plasmoids/com.koollook.planisphere/contents/ui/main.qml")
        self.assertIn("function trackAlphaFor(transparencyPct)", m)
        self.assertIn("return 1 - _clampConfig(transparencyPct, 0, 100, 87) / 100", m)
        self.assertIn("if (laneAlpha > 0.001)", m)
        self.assertIn("var outerArcAlpha = Math.min(1, 0.20 * root.celestialTrackAlpha / 0.13)", m)
        self.assertIn("if (outerArcAlpha > 0.001)", m)
        self.assertIn("var horizonAlpha = Math.min(1, 0.30 * root.celestialTrackAlpha / 0.13)", m)
        self.assertIn("if (horizonAlpha > 0.001)", m)
        self.assertNotIn('"rgba(255,255,255,0.30)"', m)
        self.assertIn("onCelestialTrackAlphaChanged: skyPaintTick++", m)
        cfg = read("plasmoids/com.koollook.planisphere/contents/ui/config/ConfigGeneral.qml")
        self.assertIn("value: root.cfg_celestialTrackTransparencyPct", cfg)

    def test_planisphere_no_canvas_fill_minute_state(self):
        m = read("plasmoids/com.koollook.planisphere/contents/ui/main.qml")
        self.assertNotIn("bgOpacity", m)
        cfg = read("plasmoids/com.koollook.planisphere/contents/ui/config/ConfigGeneral.qml")
        self.assertNotIn("bgOpacity", cfg)
        self.assertNotIn("Canvas fill", cfg)
        self.assertNotIn('name="bgOpacity"', read(
            "plasmoids/com.koollook.planisphere/contents/config/main.xml"))
        # Full-minute arithmetic state + minute-aligned timer.
        self.assertIn("Math.floor(t / 60000) * 60000", m)
        self.assertIn("60000 - (Date.now() % 60000)", m)
        self.assertIn("new Date(root.currentSkyMs())", m)
        self.assertIn("return currentMinuteMs()", m)

    def test_planisphere_body_artifacts(self):
        m = read("plasmoids/com.koollook.planisphere/contents/ui/main.qml")
        # Moon rendered as the image is: no earthshine lift, rim, or tint.
        self.assertNotIn("Earthshine", m)
        self.assertNotIn("rgba(38,42,52,0.9)", m)
        self.assertNotIn("Soft horizon tint for Moon", m)
        # Continuous phase overlay on full disc (0.7.27): no
        # 8-image phase map, new/full cannot be swapped.
        self.assertNotIn("phaseMap", m)
        self.assertIn("function moonPhaseGeom(phaseDeg)", m)
        # No black overlay layer; dynamic red kept exactly.
        self.assertNotIn("rgba(40,8,0,", m)
        self.assertIn('"rgba(220,45,5," + (low * 0.55)', m)
        self.assertIn('"rgba(220,45,5," + (moonLow * 0.55)', m)
        # Moon full opacity always: no rise/set translucency at all.
        self.assertNotIn("moonAlpha", m)
        self.assertIn("paintBody(1)", m)
        # Red horizon window narrow: ends fast on rise, starts
        # late on set (elev factor 4, arc-edge factor 10).
        self.assertIn("Math.max(1 - mElev * 4, mEdgeDay * 0.85)", m)
        self.assertIn("var mEdgeDay = Math.max(0, 1 - mEdge * 10)", m)
        # Saturn exchanged: skewed PNG variants (disc squashed to
        # ellipse + black spot) not painted; clean procedural
        # circular disc + parametric ring ellipses instead.
        self.assertIn('o2.name === "Saturn"', m)
        # Photoreal procedural Saturn: soft-blended spherical
        # latitude bands, fine grain, curved ring shadow, limb,
        # 56 textured ring bands with Cassini/Encke profile.
        self.assertIn("var palStops = [", m)
        self.assertIn("var nBands = 36", m)
        self.assertIn("function ringProfile(f)", m)
        self.assertIn("Photographic grain", m)
        self.assertIn("Curved ring shadow across the disc", m)
        self.assertIn("Limb darkening", m)
        self.assertIn("function satRing(front)", m)
        # heic2312a reference look, procedural only; darker rings.
        self.assertIn("heic2312a", m)
        self.assertIn("Ring spokes (heic2312a)", m)
        self.assertIn("mixc([104, 94, 78], [194, 184, 162], bright)", m)
        self.assertIn("var satRot = -0.14", m)
        # Saturn-local radius must not clobber the sky radius R.
        self.assertIn("var satR = satDiscR", m)
        self.assertIn('o2.name !== "Saturn"', m)
        self.assertNotIn("satRy", m)
        # Neptune streak artifact: procedural disc, PNG not painted.
        self.assertIn('o2.name === "Neptune"', m)
        self.assertIn("nepGrad", m)
        # No rod/streak on Neptune: soft wavy bands only, and
        # no true-position leader/dot geometry helper drawn.
        self.assertIn("var nepBands = [", m)
        self.assertNotIn("fillRect(-nepR, -nepR * 0.42", m)
        self.assertNotIn("True-position dot + leader", m)
        self.assertNotIn("ld.tx", m)

    def test_planisphere_azimuth_pacing(self):
        m = read("plasmoids/com.koollook.planisphere/contents/ui/main.qml")
        # Render position azimuth-paced; time frac kept for overlays.
        self.assertIn("renderFrac: renderFrac", m)
        self.assertIn("isFinite(o.renderFrac) ? o.renderFrac : o.frac", m)
        self.assertIn("azimuthFrac(hor ? hor.azimuth : NaN", m)
        # Lanes / two-layer dominance untouched.
        self.assertIn("var sunDisplayAlt = 90", m)
        self.assertIn("var moonDisplayAlt = sunDisplayAlt", m)  # 0.7.37: Moon on Sun lane
        node = shutil.which("node")
        if node is None:
            self.skipTest("node not available")
        fn = m[m.index("// [azimuth-frac-begin]"):m.index("// [azimuth-frac-end]")]
        cases = [
            # [azNow, azRise, azSet, fallback]
            [140, 140, 220, 0.3],    # rise endpoint exact
            [220, 140, 220, 0.3],    # set endpoint exact
            [180, 140, 220, 0.3],    # transit centre
            [350, 350, 80, 0.3],     # wrap rise endpoint
            [80, 350, 80, 0.3],      # wrap set endpoint
            [20, 350, 80, 0.3],      # wrap mid: 30/90
            [180, 140, 145, 0.3],    # implausible span -> fallback
            [float("nan"), 140, 220, 0.3],  # invalid -> fallback
            [152, 140, 220, 0.25],   # quarter-time, slow edge
            [208, 140, 220, 0.75],   # three-quarter-time, slow edge
        ]
        script = fn + "\nconsole.log(JSON.stringify(%s.map(function(c){" \
            " return azimuthFrac(c[0], c[1], c[2], c[3]) })))" % json.dumps(cases)
        out = subprocess.run([node, "-e", script], capture_output=True,
                             text=True, timeout=30)
        self.assertEqual(out.returncode, 0, out.stderr)
        got = json.loads(out.stdout)
        self.assertEqual(got[0], 0)
        self.assertEqual(got[1], 1)
        self.assertAlmostEqual(got[2], 0.5)
        self.assertEqual(got[3], 0)
        self.assertEqual(got[4], 1)
        self.assertAlmostEqual(got[5], 1 / 3)
        self.assertAlmostEqual(got[6], 0.3)
        self.assertAlmostEqual(got[7], 0.3)
        # Slow edges / fast top: azimuth fraction lags time fraction
        # in the first quarter and leads it in the last quarter.
        self.assertLess(got[8], 0.25)
        self.assertGreater(got[9], 0.75)

    def test_planisphere_horizon_gradient_and_sun_glow(self):
        m = read("plasmoids/com.koollook.planisphere/contents/ui/main.qml")
        # Horizon fade geometry (King): fully drawn to scrubber top
        # (stripTop, 0% erase), 100% transparent at tabloids top
        # (tabTop); canvas clip extended to tabTop; labels after.
        self.assertIn('ctx.globalCompositeOperation = "destination-out"', m)
        self.assertIn("var tabTop = infoPanel.y", m)
        # 0.7.35: NO sky clip rect -- Qt Canvas reinterprets it in
        # translated body frames as an x>0,y>0 quadrant (Moon pie
        # sector). Erase below tabTop with destination-out instead.
        self.assertNotIn("ctx.rect(0, 0, W, tabTop)", m)
        self.assertIn("ctx.fillRect(0, tabTop, W, H - tabTop)", m)
        self.assertIn("var horizonFade = ctx.createLinearGradient(0, stripTop, 0, tabTop)", m)
        # 0.7.36 logarithmic fade: 17 sampled stops of
        # horizonFadeAlpha (k=9), endpoints exact.
        self.assertIn("for (var hf = 0; hf <= 16; hf++)", m)
        self.assertIn("root.horizonFadeAlpha(ht)", m)
        self.assertIn("ctx.fillRect(0, stripTop, W, tabTop - stripTop)", m)
        self.assertNotIn("fadeH", m)
        self.assertIn("drawHorizon(true)", m)
        self.assertLess(m.index('"destination-out"'),
                        m.index("// Name labels on top"))
        # Sun glow thinner/smaller: radius 1.65*sz, reduced alphas.
        self.assertIn("var glow = ctx.createRadialGradient(", m)
        self.assertIn("var glowR = sz2 * 1.65", m)
        self.assertIn("(0.42 * glowStrength)", m)
        self.assertIn("(0.18 * glowStrength)", m)
        self.assertIn("(0.06 * glowStrength)", m)
        self.assertNotIn("sz2 * 2.4", m)
        # Sun overlays radial gradients, no hard 0.98 clip ring;
        # Moon red overlay mask is a polygon at 0.98*sz (0.7.34
        # sector-clip hardening), no full-circle arc clip.
        self.assertEqual(m.count("ctx.arc(ox2, oy2, sz2 * 0.98"), 0)
        self.assertIn("Math.cos(ra) * sz2 * 0.98", m)
        self.assertIn("var washR = sz2 * 1.25", m)
        self.assertIn("var redR = sz2 * 1.0", m)
        self.assertIn("var washGrad = ctx.createRadialGradient(", m)
        self.assertIn('washGrad.addColorStop(1, "rgba(255,230,120,0)")', m)
        self.assertIn("var redGrad = ctx.createRadialGradient(", m)
        self.assertIn('redGrad.addColorStop(1, "rgba(220,45,5,0)")', m)
        self.assertNotIn('ctx.fillStyle = "rgba(255,230,120,1)"', m)
        meta = read("plasmoids/com.koollook.planisphere/metadata.json")
        self.assertIn('"Version": "0.7.39"', meta)

    def test_planisphere_moon_phase_overlay(self):
        m = read("plasmoids/com.koollook.planisphere/contents/ui/main.qml")
        # Full disc base + continuous dark overlay, no phase PNG set.
        self.assertIn('image: "Moon4.png"', m)
        self.assertNotIn("phaseMap", m)
        self.assertNotIn('"Moon0.png"', m)
        self.assertIn('"Moon4.png", "Mercury.png"', m)
        self.assertIn("moonPhase: moonPhase", m)
        self.assertIn("Astronomy.MoonPhase(date)", m)
        # Offset-shadow crest (King's technique): dark circle
        # 1.8x the disc radius (0.7.33, decisively bigger;
        # 1.3x/plateau-0.88 still read as "the pie" on Queen)
        # offset
        # toward the dark side, radial gradient to
        # 100% transparent at its edge, masked by the disc clip.
        # No layered terminator passes, no shadowBlur.
        self.assertIn("function moonShadowGeom(phaseDeg, darknessPct)", m)
        self.assertIn("root.moonShadowGeom(o2.moonPhase,", m)
        self.assertIn("root.moonDarknessPct)", m)
        self.assertNotIn("moonFeatherPasses", m)
        self.assertIn("ctx.createRadialGradient(", m)
        self.assertIn("shadow.addColorStop(mg.stops[ms].at,", m)
        self.assertIn("var shadowR = moonR * mg.shadowRadius", m)
        self.assertNotIn("ctx.arc(shadowCx, 0, shadowR,", m)
        self.assertNotIn("ctx.arc(0, 0, moonR, 0, Math.PI * 2)", m)
        # Polygon disc mask + rect gradient fill: no arc path in
        # the Moon shadow paint, so the rotated full-circle arc
        # clip cannot degenerate to a quarter-disc pie sector
        # (Queen 0.7.33, darkness 100%).
        self.assertIn("for (var mp = 0; mp <= 72; mp++)", m)
        self.assertIn("ctx.fillRect(-moonR, -moonR,", m)
        self.assertNotIn("ctx.shadowBlur", m)
        self.assertNotIn("ctx.shadowColor", m)
        self.assertIn("var moonR = sz2 * 0.97", m)
        # Geometry executed in node: new/quarters/full/wrap.
        node = shutil.which("node")
        if node is None:
            self.skipTest("node not available")
        fn = m[m.index("// [moon-phase-begin]"):m.index("// [moon-phase-end]")]
        script = fn + ("\nconsole.log(JSON.stringify([0,45,90,135,180,225,270,315,360,-90]"
                       ".map(moonPhaseGeom)))")
        out = subprocess.run([node, "-e", script], capture_output=True,
                             text=True, timeout=30)
        self.assertEqual(out.returncode, 0, out.stderr)
        got = json.loads(out.stdout)
        # phase, illuminated, waxing, darkSign, terminatorX
        exp = [
            (0, 0.0, True, -1, 1.0),      # new: fully dark
            (45, 0.1464, True, -1, 0.7071),   # waxing crescent
            (90, 0.5, True, -1, 0.0),     # first quarter, dark left
            (135, 0.8536, True, -1, -0.7071),  # waxing gibbous
            (180, 1.0, False, 1, 1.0),    # full: no overlay drawn
            (225, 0.8536, False, 1, 0.7071),   # waning gibbous
            (270, 0.5, False, 1, 0.0),    # last quarter, dark right
            (315, 0.1464, False, 1, -0.7071),  # waning crescent
            (0, 0.0, True, -1, 1.0),      # 360 wraps to new
            (270, 0.5, False, 1, 0.0),    # -90 wraps to last quarter
        ]
        for g, e in zip(got, exp):
            self.assertAlmostEqual(g["phase"], e[0])
            self.assertAlmostEqual(g["illuminated"], e[1], places=3)
            self.assertEqual(g["waxing"], e[2])
            self.assertEqual(g["darkSign"], e[3])
            self.assertAlmostEqual(g["terminatorX"], e[4], places=3)
        # Shadow geometry executed in node: offset sign flips
        # waxing/waning, 0 at new, equal at quarters, monotonic
        # through waxing, max alpha 0.62 except ramped out near
        # full, gradient stops plateau then smoothstep to 0.
        script = fn + ("\nconsole.log(JSON.stringify("
                       "[0,45,90,135,165,180,225,270,315]"
                       ".map(function (p) {"
                       " return moonShadowGeom(p, 62); })))")
        out = subprocess.run([node, "-e", script], capture_output=True,
                             text=True, timeout=30)
        self.assertEqual(out.returncode, 0, out.stderr)
        sh = json.loads(out.stdout)
        # offset, shadowX sign, maxAlpha
        exp_sh = [
            (0.0, 0.0, 0.62),        # new: concentric, full dark
            (0.6429, -1, 0.62),      # waxing crescent, dark left
            (1.35, -1, 0.62),       # first quarter
            (2.0571, -1, 0.62),      # waxing gibbous
            (2.3159, -1, 0.079),     # near full: alpha ramped out
            (2.35, 1, 0.0),         # full: no darkening
            (2.0571, 1, 0.62),       # waning gibbous, dark right
            (1.35, 1, 0.62),        # last quarter = first quarter
            (0.6429, 1, 0.62),       # waning crescent
        ]
        for g, e in zip(sh, exp_sh):
            self.assertAlmostEqual(g["offset"], e[0], places=3)
            if e[1] == 0:
                self.assertAlmostEqual(g["shadowX"], 0.0, places=6)
            else:
                self.assertEqual(1 if g["shadowX"] > 0 else -1, e[1])
                self.assertAlmostEqual(abs(g["shadowX"]), e[0],
                                       places=3)
            self.assertAlmostEqual(g["maxAlpha"], e[2], places=3)
        wax_offsets = [g["offset"] for g in sh[:6]]
        self.assertEqual(wax_offsets, sorted(wax_offsets))
        stops = sh[2]["stops"]
        self.assertEqual([q["at"] for q in stops],
                         [0, 0.5, 0.625, 0.75, 0.875, 1])
        self.assertEqual([q["alpha"] for q in stops],
                         [1, 1, 0.84375, 0.5, 0.15625, 0])
        # Shadow radius 1.8 disc radii (0.7.33); half-alpha
        # contour (0.75 shadow radii = 1.35 disc radii from
        # the shadow centre) sits exactly on the true
        # terminator midpoint at crescent/quarter/gibbous --
        # through the disc centre at quarter.
        for g in sh:
            self.assertAlmostEqual(g["shadowRadius"], 1.8)
        # Crest band (alpha 0.9 -> 0.1, smoothstep t
        # 0.804 -> 0.196) must be broad: >= 0.3 disc radii
        # and >= 2.5x the 0.7.32 cliff (0.095 radii), so no
        # plateau edge reads as a pie cut.
        band = sh[2]["shadowRadius"] * (1 - stops[1]["at"]) * 0.608
        self.assertGreaterEqual(band, 0.3)
        self.assertGreaterEqual(band, 2.5 * 0.095)
        # At darkness 100 the same broad band must hold (stops
        # are fractions of maxAlpha, so band width is darkness-
        # independent) and deep dark side reaches alpha 1.0:
        # smooth crest, no plateau cliff/sector at 100%.
        script = fn + ("\nconsole.log(JSON.stringify("
                       "[0,62,100].map(function (d) {"
                       " var g = moonShadowGeom(280, d);"
                       " return [g.maxAlpha, g.shadowRadius,"
                       " g.stops[1].at]; })))")
        out = subprocess.run([node, "-e", script], capture_output=True,
                             text=True, timeout=30)
        self.assertEqual(out.returncode, 0, out.stderr)
        for row, exp_alpha in zip(json.loads(out.stdout),
                                  [0.0, 0.62, 1.0]):
            self.assertAlmostEqual(row[0], exp_alpha, places=3)
            self.assertGreaterEqual(
                row[1] * (1 - row[2]) * 0.608, 0.3)
        for g in (sh[1], sh[2], sh[3], sh[6], sh[7], sh[8]):
            half_u = g["offset"] - 0.75 * g["shadowRadius"]
            true_u = g["darkSign"] * g["terminatorX"]
            self.assertAlmostEqual(half_u, true_u, places=3)

        # Moon darkness intensity: kcfg default 62, config
        # spinbox 0..100 EN+ET, defensive clamp in main.qml,
        # gradient centre alpha = pct/100 executed in node.
        kcfg = read("plasmoids/com.koollook.planisphere/contents/config/main.xml")
        self.assertIn('<entry name="moonDarknessPct" type="Int">\n'
                      '            <default>62</default>', kcfg)
        self.assertIn("Plasmoid.configuration.moonDarknessPct, 0, 100, 62", m)
        cfg = read("plasmoids/com.koollook.planisphere/contents/ui/config/ConfigGeneral.qml")
        self.assertIn("property int cfg_moonDarknessPct: 62", cfg)
        self.assertIn('i18n("Moon darkness intensity (%):")', cfg)
        self.assertIn("value: root.cfg_moonDarknessPct", cfg)
        po = read("plasmoids/com.koollook.planisphere/contents/locale/et/"
                  "LC_MESSAGES/plasma_applet_com.koollook.planisphere.po")
        self.assertIn('msgid "Moon darkness intensity (%):"\n'
                      'msgstr "Kuu tumeduse tugevus (%):"', po)
        script = fn + ("\nconsole.log(JSON.stringify([0,62,100,150,-5,NaN]"
                       ".map(function (d) {"
                       " return moonShadowGeom(90, d).maxAlpha; })))")
        out = subprocess.run([node, "-e", script], capture_output=True,
                             text=True, timeout=30)
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertEqual(json.loads(out.stdout),
                         [0, 0.62, 1, 1, 0, 0.62])

    def test_planisphere_endpoints_logfade_moon_bright(self):
        m = read("plasmoids/com.koollook.planisphere/contents/ui/main.qml")
        # Moon lit part brighter: lighter second draw at 0.55,
        # polygon-masked, before the shadow overlay.
        self.assertIn('ctx.globalCompositeOperation = "lighter"', m)
        self.assertIn("ctx.globalAlpha = 0.55", m)
        self.assertLess(m.index("ctx.globalAlpha = 0.55"),
                        m.index("shadow.addColorStop(mg.stops"))
        # Endpoints sunk: lane arc between extended endpoints,
        # gate is frac in [0,1], centre may reach hy+sz.
        self.assertIn("root.trackEndpointAngles(pathAlt, sz, R)", m)
        self.assertIn("ctx.arc(cx, acy, R, -ends.rise, -ends.set, false)", m)
        self.assertIn("if (oy > hy + sz) oy = hy + sz", m)
        self.assertNotIn("if (!o.aboveHorizon", m)
        node = shutil.which("node")
        if node is None:
            self.skipTest("node not available")
        fn = m[m.index("// [track-endpoints-begin]"):
               m.index("// [track-endpoints-end]")]
        script = fn + ("\nconsole.log(JSON.stringify({"
                       "ends: [[90,0,300],[90,55,300],[35,55,300],"
                       "[10,20,300],[35,270,300],[35,55,48]]"
                       ".map(function(c){return trackEndpointAngles(c[0],c[1],c[2])}),"
                       "fade: [0,0.25,0.5,0.75,1].map(horizonFadeAlpha)}))")
        out = subprocess.run([node, "-e", script], capture_output=True,
                             text=True, timeout=30)
        self.assertEqual(out.returncode, 0, out.stderr)
        got = json.loads(out.stdout)
        import math
        cases = [(90,0,300),(90,55,300),(35,55,300),(10,20,300),
                 (35,270,300),(35,55,48)]
        for g,(alt,sz,R) in zip(got["ends"], cases):
            acy = R*math.cos(math.radians(alt))  # hy=0
            oy_rise = acy - R*math.sin(g["rise"])
            oy_set = acy - R*math.sin(g["set"])
            # top edge at horizon: centre oy == sz (hy=0)
            self.assertAlmostEqual(oy_rise, sz, places=6)
            self.assertAlmostEqual(oy_set, sz, places=6)
            self.assertGreaterEqual(g["delta"], 0)
            if sz == 0:
                self.assertAlmostEqual(g["delta"], 0, places=9)
        # peak unchanged: midpoint angle pi/2
        for g in got["ends"]:
            self.assertAlmostEqual((g["rise"]+g["set"])/2,
                                   math.pi/2, places=9)
        fade = got["fade"]
        self.assertEqual(fade[0], 0)
        self.assertAlmostEqual(fade[1], math.log(3.25)/math.log(10), places=9)
        self.assertAlmostEqual(fade[2], math.log(5.5)/math.log(10), places=9)
        self.assertAlmostEqual(fade[3], math.log(7.75)/math.log(10), places=9)
        self.assertEqual(fade[4], 1)
        # monotonic + concave (log): increments shrink
        inc = [fade[i+1]-fade[i] for i in range(4)]
        self.assertTrue(all(x > 0 for x in inc))
        self.assertEqual(inc, sorted(inc, reverse=True))
        # above linear in the middle (fast dissolve, faint tail)
        self.assertGreater(fade[2], 0.5)


    def test_planisphere_scrubber_transparency(self):
        m = read("plasmoids/com.koollook.planisphere/contents/ui/main.qml")
        kcfg = read("plasmoids/com.koollook.planisphere/contents/config/main.xml")
        self.assertIn('name="scrubberTransparencyPct"', kcfg)
        self.assertIn("Plasmoid.configuration.scrubberTransparencyPct", m)
        # Alpha mapping executed, not just asserted as text:
        # 0% -> 1 (current look), 100% -> 0 (completely hidden),
        # out-of-range/NaN clamped to the 0% default.
        body = m[m.index("// [scrubber-alpha-begin]"):
                 m.index("// [scrubber-alpha-end]")]
        node = shutil.which("node")
        if node:
            js = ("function _clampConfig(v,lo,hi,fb){var n=Number(v);"
                  "return isFinite(n)?Math.max(lo,Math.min(hi,n)):fb;}"
                  + body.replace("// [scrubber-alpha-begin]", "")
                  + "console.log([0,50,100,150,-5,NaN]"
                    ".map(scrubberAlphaFor).join(','));")
            out = subprocess.run([node, "-e", js], capture_output=True,
                                 text=True, timeout=30)
            self.assertEqual(out.returncode, 0, out.stderr)
            self.assertEqual(out.stdout.strip(), "1,0.5,0,0,1,1")
        # Every scrubber visual scales by scrubberAlpha and hides
        # outright at 100%; interaction handlers are untouched.
        self.assertGreaterEqual(m.count("root.scrubberAlpha"), 8)
        self.assertGreaterEqual(m.count("visible: root.scrubberAlpha > 0"), 3)
        self.assertIn("visible: root.scrubberAlpha > 0 && scrubBar.hovered", m)
        self.assertIn("onWheel: function(wheel)", m)
        self.assertIn("WheelHandler {", m)
        # Geometry unchanged: same height/anchors, horizon from
        # scrubBar.y exactly as before (no jump when toggling).
        self.assertIn("anchors.bottom: infoPanel.top", m)
        self.assertIn("height: 28", m)
        self.assertIn("var stripTop = scrubBar.y", m)
        self.assertIn("var hy = stripTop - arcBottomMargin", m)
        cfg = read("plasmoids/com.koollook.planisphere/contents/ui/config/ConfigGeneral.qml")
        self.assertIn("property int cfg_scrubberTransparencyPct: 0", cfg)
        self.assertIn('i18n("Time scrubber transparency (%):")', cfg)
        self.assertIn("value: root.cfg_scrubberTransparencyPct", cfg)
        po = read("plasmoids/com.koollook.planisphere/contents/locale/et/"
                  "LC_MESSAGES/plasma_applet_com.koollook.planisphere.po")
        self.assertIn('msgid "Time scrubber transparency (%):"\n'
                      'msgstr "Aja kerimisriba läbipaistvus (%):"', po)


    def test_planisphere_refresh_size_track_height(self):
        m = read("plasmoids/com.koollook.planisphere/contents/ui/main.qml")
        kcfg = read("plasmoids/com.koollook.planisphere/contents/config/main.xml")
        cfg = read("plasmoids/com.koollook.planisphere/contents/ui/config/ConfigGeneral.qml")
        po = read("plasmoids/com.koollook.planisphere/contents/locale/et/"
                  "LC_MESSAGES/plasma_applet_com.koollook.planisphere.po")
        bodies = ["Sun", "Moon", "Mercury", "Venus", "Mars",
                  "Jupiter", "Saturn", "Uranus", "Neptune"]
        # kcfg track-height defaults: 100 for ALL bodies (King
        # correction); 0.7.38 tiers are absolute lane heights.
        self.assertIn('<entry name="refreshIntervalSec" type="Int">', kcfg)
        for b in bodies:
            self.assertIn('name="sizePct%s"' % b, kcfg)
            self.assertIn('name="trackHeightPct%s"' % b, kcfg)
            self.assertIn("Plasmoid.configuration.sizePct%s" % b, m)
            self.assertIn("Plasmoid.configuration.trackHeightPct%s" % b, m)
            self.assertIn("property int cfg_sizePct%s: 100" % b, cfg)
            self.assertIn("property int cfg_trackHeightPct%s: 100" % b, cfg)
            self.assertIn("property int cfg_trackHeightPct%sDefault: 100" % b, cfg)
            self.assertIn('<entry name="trackHeightPct%s" type="Int">'
                          '<default>100</default></entry>' % b, kcfg)
        self.assertIn("property int cfg_refreshIntervalSec: 60", cfg)
        self.assertIn('i18n("Refresh interval (s):")', cfg)
        self.assertIn('i18n("Size (%):")', cfg)
        self.assertIn('i18n("Track height (%):")', cfg)
        self.assertIn("to: 300", cfg)
        self.assertIn("to: 200", cfg)
        self.assertIn("to: 3600", cfg)
        for et in ["Värskenduse intervall (s):", "Suurus (%):",
                   "Jälje kõrgus (%):", "Päike", "Merkuur", "Neptuun"]:
            self.assertIn(et, po)
        # Refresh: >=60 minute/interval aligned, <60 smooth.
        self.assertIn("function currentSkyMs()", m)
        self.assertIn("function msToNextRefresh()", m)
        self.assertIn("interval: root.msToNextRefresh()", m)
        self.assertIn("onRefreshIntervalSecChanged", m)
        # Size zoom applied in paint, cap raised so 300% shows.
        self.assertIn("* root.sizePctFor(o.name) / 100", m)
        self.assertIn("Math.max(12, R * 0.9)", m)
        # Track height applied before lane geometry/pacing angles.
        self.assertIn("var pathAlt = root.trackPathAltTier(o.name,", m)
        node = shutil.which("node")
        if node is None:
            self.skipTest("node not available")
        fn = m[m.index("// [track-height-begin]"):
               m.index("// [track-height-end]")]
        cases = [[30, 100], [30, 50], [30, 200], [90, 200],
                 [90, 50], [10, 10], [45, float("nan")]]
        script = fn + "\nconsole.log(JSON.stringify(%s.map(function(c){" \
            " return trackPathAlt(c[0], c[1]) })))" % json.dumps(cases)
        out = subprocess.run([node, "-e", script], capture_output=True,
                             text=True, timeout=30)
        self.assertEqual(out.returncode, 0, out.stderr)
        got = json.loads(out.stdout)
        def peak(alt):  # lane peak height in units of R
            return 1 - math.cos(math.radians(alt))
        self.assertAlmostEqual(got[0], 30)          # 100% identity
        self.assertAlmostEqual(peak(got[1]), peak(30) / 2)   # halves height
        self.assertAlmostEqual(peak(got[2]), peak(30) * 2)   # doubles
        self.assertAlmostEqual(got[3], 90)          # Sun clamps at 90
        self.assertAlmostEqual(peak(got[4]), 0.5)   # Sun 50% -> half height
        self.assertLess(got[5], 10)                 # 10% lowers lane
        self.assertAlmostEqual(got[6], 45)          # NaN pct -> 100%
        # Pacing span: rise/set angles pi/2 -+ pathAlt' widen with pct.
        self.assertLess(got[1], got[0])
        self.assertGreater(got[2], got[0])
        # Moon base lane = Sun 90: scaling from 90 (100% -> 90,
        # 50% -> half peak height, 200% clamps 90).
        self.assertIn("var moonDisplayAlt = sunDisplayAlt", m)
        # Absolute tiers + tweaks (0.7.38/0.7.39, King): config
        # 100% for all; tier1 = 2*(1-cos maxAltUranus) capped
        # 0.95; fractions Uranus 1.00, Neptune 0.945, Jupiter
        # 0.90, Saturn 0.855, Mars 0.81, Venus 0.7695, Mercury
        # 0.729; Sun=Moon h=R. Ratios exact at any altitude.
        self.assertNotIn("baseTrackHeightFactor", m)
        self.assertNotIn("trackHeightDefaultsV2", m)
        self.assertNotIn("trackHeightDefaultsV2", kcfg)
        script = fn + ("\nconsole.log(JSON.stringify(["
                        "%s.map(function(b){ return tierHeightFrac(b, 50) }),"
                        "%s.map(function(b){ return tierHeightFrac(b, 80) }),"
                        "trackPathAltTier(\"Saturn\", 50, 100),"
                        "trackPathAltTier(\"Saturn\", 50, 50),"
                        "trackPathAltTier(\"Moon\", 50, 100),"
                        "trackPathAltTier(\"Uranus\", 50, 200)]))"
                        % (json.dumps(bodies), json.dumps(bodies)))
        out = subprocess.run([node, "-e", script], capture_output=True,
                             text=True, timeout=30)
        self.assertEqual(out.returncode, 0, out.stderr)
        tier = json.loads(out.stdout)
        t1 = 2 * (1 - math.cos(math.radians(50)))
        expect = [1.0, 1.0, 0.729 * t1, 0.7695 * t1, 0.81 * t1,
                  0.90 * t1, 0.855 * t1, t1, 0.945 * t1]
        for got_v, exp_v in zip(tier[0], expect):
            self.assertAlmostEqual(got_v, exp_v, places=12)
        # Cap: Uranus maxAlt 80 -> tier1 capped 0.95 below Sun.
        self.assertAlmostEqual(tier[1][7], 0.95)
        self.assertAlmostEqual(tier[1][6], 0.855 * 0.95)
        self.assertAlmostEqual(peak(tier[2]), 0.855 * t1)
        self.assertAlmostEqual(peak(tier[3]), 0.4275 * t1)  # user 50%
        self.assertAlmostEqual(tier[4], 90)               # Moon=Sun
        self.assertAlmostEqual(tier[5], 90)               # user clamp

    def test_glass_settings_always_visible(self):
        a = read("shared/appearance/ConfigAppearance.qml")
        self.assertNotIn("visible: !root.cfg_hideFrame", a)
        self.assertNotIn("visible: root.cfg_styleMode ===", a)

    def test_weather_inner_box_fits(self):
        w = read("plasmoids/com.koollook.weather/contents/ui/main.qml")
        self.assertIn("width - 2 * innerPad", w)
        self.assertIn("height - 2 * innerPad", w)
        self.assertIn("Layout.minimumHeight: 0", w)
        self.assertIn("parent.height > 0 ? parent.height", w)


    def test_planisphere_dev_tools_in_repo(self):
        tool = ROOT / "tools/planisphere-dev/planisphere_dev.py"
        readme = ROOT / "tools/planisphere-dev/README.md"
        self.assertTrue(tool.exists(), "look-generating dev tool missing")
        self.assertTrue(readme.exists(), "dev tools README missing")
        src = tool.read_text(encoding="utf-8")
        for mode in ("look", "moon-grid", "clip-bug", "lanes", "profile"):
            self.assertIn(f'("{mode}"', src)
            self.assertIn(mode, readme.read_text(encoding="utf-8"))
        # Geometry extracted from widget markers, not copied constants.
        for marker in ("track-height", "track-endpoints", "moon-phase"):
            self.assertIn(marker, src)

if __name__ == "__main__":
    unittest.main()
