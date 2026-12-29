# SPDX-License-Identifier: MIT
"""Wall widgets: elephant foreground, weather wall scale, planisphere clock."""
import json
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
        self.assertIn("new Date(root.currentMinuteMs())", m)

    def test_planisphere_body_artifacts(self):
        m = read("plasmoids/com.koollook.planisphere/contents/ui/main.qml")
        # Moon rendered as the image is: no earthshine lift, rim, or tint.
        self.assertNotIn("Earthshine", m)
        self.assertNotIn("rgba(38,42,52,0.9)", m)
        self.assertNotIn("Soft horizon tint for Moon", m)
        # Phase map: 0=new (Moon0 dark), 180=full (Moon4 bright);
        # new/full must not be swapped again.
        self.assertIn("var phaseMap = [0, 3, 2, 1, 4, 7, 6, 5]", m)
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
        self.assertIn("var moonDisplayAlt = (sunDisplayAlt + maxPlanetAlt) * 0.5", m)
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
        # Horizon fade band erases canvas only, horizon redrawn crisp,
        # labels drawn after the fade so they are never erased.
        self.assertIn('ctx.globalCompositeOperation = "destination-out"', m)
        self.assertIn("var horizonFade = ctx.createLinearGradient(0, hy - fadeH, 0, hy + fadeH * 0.35)", m)
        self.assertIn('horizonFade.addColorStop(1, "rgba(0,0,0,1)")', m)
        self.assertIn("drawHorizon(true)", m)
        self.assertLess(m.index('"destination-out"'),
                        m.index("// Name labels on top"))
        # Sun glow: radial gradient behind disc, alpha to zero.
        self.assertIn("var glow = ctx.createRadialGradient(", m)
        self.assertIn('glow.addColorStop(1, "rgba(" + glowRed', m)
        self.assertIn('",0)")', m)
        self.assertIn("var glowR = sz2 * 2.4", m)
        # Horizon fade strong at wall size: R-scaled band, 85% at hy.
        self.assertIn("var fadeH = Math.max(18, Math.min(110, R * 0.16))", m)
        self.assertIn('horizonFade.addColorStop(0.74, "rgba(0,0,0,0.85)")', m)
        # Sun overlays are radial gradients, no hard 0.98 clip ring:
        # only the Moon red overlay may still clip at 0.98*sz.
        self.assertEqual(m.count("ctx.arc(ox2, oy2, sz2 * 0.98"), 1)
        self.assertIn("var washGrad = ctx.createRadialGradient(", m)
        self.assertIn('washGrad.addColorStop(1, "rgba(255,230,120,0)")', m)
        self.assertIn("var redGrad = ctx.createRadialGradient(", m)
        self.assertIn('redGrad.addColorStop(1, "rgba(220,45,5,0)")', m)
        self.assertNotIn('ctx.fillStyle = "rgba(255,230,120,1)"', m)
        # Version bumped with the change.
        meta = read("plasmoids/com.koollook.planisphere/metadata.json")
        self.assertIn('"Version": "0.7.26"', meta)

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


if __name__ == "__main__":
    unittest.main()
