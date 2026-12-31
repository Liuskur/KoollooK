#!/usr/bin/env python3
"""Planisphere look-generating dev tool (King, 2026-12-31).

One command generates Planisphere look renders in a REAL Qt QML
Canvas (PySide6, offscreen) -- the same renderer Plasma uses.
This is the tool that found the 0.7.35 pie-wedge root cause:
Qt Canvas reinterprets an existing clip path in the current
user space, so a sky clip rect carried across translate/rotate
became a quadrant around the Moon centre. Simulations (PIL,
math) cannot reproduce that class of bug; this harness can.

Geometry stays in sync with the widget: pure functions are
extracted at runtime from the repo's main.qml marker blocks
([track-height], [track-endpoints], [moon-phase],
[azimuth-frac], [scrubber-alpha]) and injected into the
harness QML / node. If a marker disappears, the tool fails
loudly instead of rendering stale geometry.

Modes:
  look       full sky widget look: lane tiers, bodies, Moon
             phase/darkness/tilt, Sun glow, horizon line,
             logarithmic horizon fade, rise/set endpoints
  moon-grid  Moon phase x darkness render grid
  clip-bug   before/after reproduction of the clip-quadrant
             pie wedge (--sky-clip in look mode does the same)
  lanes      lane tier arcs + peak-height table render
  profile    numeric profiles via node (no Qt needed):
             Moon shadow alpha, horizon fade, lane tiers,
             endpoint angles

Examples:
  python3 planisphere_dev.py look --out look.png
  python3 planisphere_dev.py look --phase 280 --darkness 100 --tilt -24 --out moon100.png
  python3 planisphere_dev.py look --sky-clip --out pie-bug.png
  python3 planisphere_dev.py moon-grid --out grid.png
  python3 planisphere_dev.py clip-bug --out before-after.png
  python3 planisphere_dev.py lanes --uranus-max-alt 50 --out lanes.png
  python3 planisphere_dev.py profile --phase 280 --darkness 100

Requires PySide6 for render modes (pip install PySide6);
profile mode needs node. QT_QPA_PLATFORM=offscreen is set
automatically for headless runs.
"""
import argparse
import json
import os
import pathlib
import subprocess
import sys
import tempfile

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")

TOOL_DIR = pathlib.Path(__file__).resolve().parent
REPO = TOOL_DIR.parents[1]
MAIN_QML = REPO / "plasmoids/com.koollook.planisphere/contents/ui/main.qml"
MOON_PNG = REPO / "plasmoids/com.koollook.planisphere/contents/ui/icons/Moon4.png"
MARKERS = ["track-height", "track-endpoints", "moon-phase",
           "azimuth-frac", "scrubber-alpha"]

# name, default frac along track, colour, disc half-box px
BODIES = [
    ("Sun", 0.30, "#f5d76e", 34), ("Moon", 0.68, "#d8d8dc", 44),
    ("Mercury", 0.45, "#b8a89a", 12), ("Venus", 0.55, "#e8d8a8", 16),
    ("Mars", 0.38, "#d08060", 15), ("Jupiter", 0.60, "#d8b890", 26),
    ("Saturn", 0.48, "#e0d0a0", 22), ("Uranus", 0.42, "#a8d8d8", 18),
    ("Neptune", 0.72, "#88a8e0", 17),
]


def extract_fns():
    text = MAIN_QML.read_text()
    out = []
    for name in MARKERS:
        begin, end = f"// [{name}-begin]", f"// [{name}-end]"
        if begin not in text or end not in text:
            raise SystemExit(f"marker {name} missing in {MAIN_QML} "
                             "-- tool and widget are out of sync")
        out.append(text[text.index(begin):text.index(end)])
    return "\n".join(out)


MOON_PAINT_JS = r"""
function paintMoon(ctx, cx, cy, sz, phase, darkness, tilt, bright) {
  var moonR = sz * 0.97
  ctx.drawImage(MOON_URL, cx - sz, cy - sz, sz * 2, sz * 2)
  if (bright) {
    ctx.save(); ctx.translate(cx, cy); ctx.beginPath()
    for (var bp = 0; bp <= 72; bp++) {
      var ba = bp / 72 * Math.PI * 2
      var bx = Math.cos(ba) * moonR, by = Math.sin(ba) * moonR
      if (bp === 0) ctx.moveTo(bx, by); else ctx.lineTo(bx, by)
    }
    ctx.closePath(); ctx.clip()
    ctx.globalCompositeOperation = "lighter"; ctx.globalAlpha = 0.55
    ctx.drawImage(MOON_URL, -sz, -sz, sz * 2, sz * 2); ctx.restore()
  }
  var mg = moonShadowGeom(phase, darkness)
  if (mg.maxAlpha > 0.005) {
    ctx.save(); ctx.translate(cx, cy); ctx.rotate(tilt * Math.PI / 180)
    ctx.beginPath()
    for (var mp = 0; mp <= 72; mp++) {
      var ma = mp / 72 * Math.PI * 2
      var mx = Math.cos(ma) * moonR, my = Math.sin(ma) * moonR
      if (mp === 0) ctx.moveTo(mx, my); else ctx.lineTo(mx, my)
    }
    ctx.closePath(); ctx.clip()
    var scx = mg.shadowX * moonR, sr = moonR * mg.shadowRadius
    var g = ctx.createRadialGradient(scx, 0, 0, scx, 0, sr)
    for (var ms = 0; ms < mg.stops.length; ms++)
      g.addColorStop(mg.stops[ms].at,
        "rgba(8,10,18," + (mg.maxAlpha * mg.stops[ms].alpha) + ")")
    ctx.fillStyle = g; ctx.fillRect(-moonR, -moonR, moonR * 2, moonR * 2)
    ctx.restore()
  }
}
"""


def run_qml(qml, width, height, out):
    try:
        from PySide6.QtCore import Q_ARG, QMetaObject, QTimer, QUrl
        from PySide6.QtGui import QGuiApplication
        from PySide6.QtQuick import QQuickView
    except ImportError:
        raise SystemExit("PySide6 required for render modes: "
                         "pip install PySide6")
    app = QGuiApplication([])
    view = QQuickView()
    view.engine().quit.connect(app.quit)
    view.setResizeMode(QQuickView.SizeRootObjectToView)
    with tempfile.NamedTemporaryFile("w", suffix=".qml",
                                     delete=False) as tmp:
        tmp.write(qml)
        tmp_path = tmp.name
    view.setSource(QUrl("file://" + tmp_path))
    view.resize(width, height)
    view.show()
    obj = view.rootObject()
    if obj is None:
        raise SystemExit(f"QML failed to load: {view.errors()}")
    out_abs = str(pathlib.Path(out).resolve())
    QTimer.singleShot(900, lambda: QMetaObject.invokeMethod(
        obj, "grab", Q_ARG("QVariant", out_abs)))
    QTimer.singleShot(8000, app.quit)
    app.exec()
    if not pathlib.Path(out_abs).exists():
        raise SystemExit(f"render did not produce {out_abs}")
    print(f"wrote {out_abs}")


def qml_shell(width, height, paint_js, extra_fns=""):
    return f"""
import QtQuick
Item {{ width: {width}; height: {height}
  function grab(path) {{ cv.grabToImage(function(r) {{
    r.saveToFile(path); console.log("saved", path); Qt.quit() }}) }}
  {extract_fns()}
  {extra_fns}
  Rectangle {{ anchors.fill: parent; color: "#05070c" }}
  Canvas {{ id: cv; anchors.fill: parent
    Component.onCompleted: loadImage(MOON_URL)
    onImageLoaded: requestPaint()
    onPaint: {{
      var ctx = getContext("2d")
      ctx.fillStyle = "#05070c"; ctx.fillRect(0, 0, width, height)
      {paint_js}
    }} }}
}}
""".replace("MOON_URL", json.dumps(MOON_PNG.as_uri()))


def mode_look(args):
    bodies = [[n, f, c, s] for n, f, c, s in BODIES]
    paint = f"""
      var cx = 700, hy = 560, R = 470, stripTop = hy + 14, tabTop = hy + 80
      var uranusMaxAlt = {args.uranus_max_alt}
      {"ctx.beginPath(); ctx.rect(0, 0, width, tabTop); ctx.clip();"
       if args.sky_clip else "// no sky clip (0.7.35 lesson)"}
      ctx.strokeStyle = "rgba(255,255,255,0.55)"; ctx.beginPath()
      ctx.moveTo(40, hy); ctx.lineTo(width - 40, hy); ctx.stroke()
      var bodies = {json.dumps(bodies)}
      for (var i = 0; i < bodies.length; i++) {{
        var b = bodies[i]
        var pathAlt = trackPathAltTier(b[0], uranusMaxAlt, 100)
        var acy = hy + R * Math.cos(pathAlt * Math.PI / 180)
        var ends = trackEndpointAngles(pathAlt, b[3], R)
        ctx.strokeStyle = "rgba(200,215,235,0.30)"; ctx.lineWidth = 1
        ctx.beginPath(); ctx.arc(cx, acy, R, -ends.rise, -ends.set, false)
        ctx.stroke()
        var ang = ends.rise + (ends.set - ends.rise) * b[1]
        var ox = cx + R * Math.cos(ang), oy = acy - R * Math.sin(ang)
        if (b[0] === "Moon") {{
          paintMoon(ctx, ox, oy, b[3], {args.phase}, {args.darkness},
                    {args.tilt}, true)
        }} else if (b[0] === "Sun") {{
          var glow = ctx.createRadialGradient(ox, oy, 0, ox, oy, b[3] * 1.65)
          glow.addColorStop(0, "rgba(255,220,120,0.42)")
          glow.addColorStop(0.55, "rgba(255,190,80,0.18)")
          glow.addColorStop(0.8, "rgba(255,160,60,0.06)")
          glow.addColorStop(1, "rgba(255,160,60,0)")
          ctx.save(); ctx.globalCompositeOperation = "lighter"
          ctx.fillStyle = glow
          ctx.fillRect(ox - b[3] * 2, oy - b[3] * 2, b[3] * 4, b[3] * 4)
          ctx.restore()
          ctx.fillStyle = b[2]; ctx.beginPath()
          ctx.arc(ox, oy, b[3] * 0.71, 0, Math.PI * 2); ctx.fill()
        }} else {{
          ctx.fillStyle = b[2]; ctx.beginPath()
          ctx.arc(ox, oy, b[3], 0, Math.PI * 2); ctx.fill()
        }}
        ctx.fillStyle = "#fff"; ctx.font = "600 15px sans-serif"
        ctx.fillText(b[0], ox - b[3], oy - b[3] - 8)
        console.log(b[0], "pathAlt", pathAlt.toFixed(1),
                    "peakPx", (R * tierHeightFrac(b[0], uranusMaxAlt)).toFixed(1))
      }}
      // logarithmic horizon fade: scrubber top -> tabloids top
      var fade = ctx.createLinearGradient(0, stripTop, 0, tabTop)
      for (var hf = 0; hf <= 16; hf++) {{
        var ht = hf / 16
        fade.addColorStop(ht, "rgba(0,0,0," + horizonFadeAlpha(ht) + ")")
      }}
      ctx.save(); ctx.globalCompositeOperation = "destination-out"
      ctx.fillStyle = fade; ctx.fillRect(0, stripTop, width, tabTop - stripTop)
      ctx.fillStyle = "rgba(0,0,0,1)"
      ctx.fillRect(0, tabTop, width, height - tabTop); ctx.restore()
      ctx.strokeStyle = "rgba(255,255,255,0.35)"; ctx.beginPath()
      ctx.moveTo(40, stripTop); ctx.lineTo(width - 40, stripTop)
      ctx.moveTo(40, tabTop); ctx.lineTo(width - 40, tabTop); ctx.stroke()
      ctx.save(); ctx.globalCompositeOperation = "destination-over"
      ctx.fillStyle = "#05070c"; ctx.fillRect(0, 0, width, height)
      ctx.restore()
      ctx.fillStyle = "#9fb4cc"; ctx.font = "13px sans-serif"
      ctx.fillText("horizon", 44, hy - 6)
      ctx.fillText("scrubber top (fade 0%)", 44, stripTop + 16)
      ctx.fillText("tabloids top (fade 100%)", 44, tabTop + 16)
    """
    run_qml(qml_shell(1400, 700, paint, MOON_PAINT_JS),
            1400, 700, args.out)


def mode_moon_grid(args):
    phases = [0, 45, 90, 135, 180, 225, 261, 280, 315]
    darknesses = [0, 62, 100]
    paint = f"""
      var phases = {json.dumps(phases)}
      var darknesses = {json.dumps(darknesses)}
      for (var r = 0; r < darknesses.length; r++)
        for (var c = 0; c < phases.length; c++) {{
          var cx = 90 + c * 150, cy = 100 + r * 180
          paintMoon(ctx, cx, cy, 62, phases[c], darknesses[r],
                    {args.tilt}, true)
          ctx.fillStyle = "#fff"; ctx.font = "13px sans-serif"
          ctx.fillText(phases[c] + "deg / " + darknesses[r] + "%",
                       cx - 42, cy + 86)
        }}
    """
    run_qml(qml_shell(1420, 580, paint, MOON_PAINT_JS),
            1420, 580, args.out)


def mode_clip_bug(args):
    paint = f"""
      ctx.fillStyle = "#fff"; ctx.font = "600 17px sans-serif"
      ctx.fillText("WITH sky clip rect (pie wedge bug)", 60, 40)
      ctx.fillText("WITHOUT sky clip (0.7.35 fix)", 520, 40)
      ctx.save()
      ctx.beginPath(); ctx.rect(0, 0, 460, 460); ctx.clip()
      paintMoon(ctx, 230, 250, 150, {args.phase}, {args.darkness},
                {args.tilt}, true)
      ctx.restore()
      paintMoon(ctx, 690, 250, 150, {args.phase}, {args.darkness},
                {args.tilt}, true)
    """
    run_qml(qml_shell(920, 480, paint, MOON_PAINT_JS),
            920, 480, args.out)


def mode_lanes(args):
    bodies = [[n, f, c, s] for n, f, c, s in BODIES]
    paint = f"""
      var cx = 600, hy = 540, R = 470, uranusMaxAlt = {args.uranus_max_alt}
      ctx.strokeStyle = "rgba(255,255,255,0.55)"; ctx.beginPath()
      ctx.moveTo(40, hy); ctx.lineTo(1160, hy); ctx.stroke()
      var bodies = {json.dumps(bodies)}
      for (var i = 0; i < bodies.length; i++) {{
        var b = bodies[i]
        var pathAlt = trackPathAltTier(b[0], uranusMaxAlt, 100)
        var acy = hy + R * Math.cos(pathAlt * Math.PI / 180)
        var ends = trackEndpointAngles(pathAlt, b[3], R)
        ctx.strokeStyle = "rgba(200,215,235,0.35)"; ctx.lineWidth = 1
        ctx.beginPath(); ctx.arc(cx, acy, R, -ends.rise, -ends.set, false)
        ctx.stroke()
        var ang = ends.rise + (ends.set - ends.rise) * b[1]
        var ox = cx + R * Math.cos(ang), oy = acy - R * Math.sin(ang)
        ctx.fillStyle = b[2]; ctx.beginPath()
        ctx.arc(ox, oy, b[3], 0, Math.PI * 2); ctx.fill()
        ctx.fillStyle = "#fff"; ctx.font = "600 15px sans-serif"
        ctx.fillText(b[0] + " " +
          Math.round(R * tierHeightFrac(b[0], uranusMaxAlt)) + "px",
          ox - b[3], oy - b[3] - 6)
        console.log(b[0], "pathAlt", pathAlt.toFixed(1),
          "peakPx", (R * tierHeightFrac(b[0], uranusMaxAlt)).toFixed(1))
      }}
    """
    run_qml(qml_shell(1200, 640, paint), 1200, 640, args.out)


def mode_profile(args):
    js = extract_fns() + f"""
var mg = moonShadowGeom({args.phase}, {args.darkness})
console.log("Moon phase", mg.phase, "illuminated",
            mg.illuminated.toFixed(3), "shadowX", mg.shadowX.toFixed(3),
            "shadowRadius", mg.shadowRadius, "maxAlpha",
            mg.maxAlpha.toFixed(3))
function stopAlpha(at) {{
  var s = mg.stops
  for (var i = 1; i < s.length; i++)
    if (at <= s[i].at) {{
      var t = (at - s[i-1].at) / (s[i].at - s[i-1].at)
      return s[i-1].alpha + t * (s[i].alpha - s[i-1].alpha)
    }}
  return 0
}}
var prof = []
for (var u = -1; u <= 1.001; u += 0.1) {{
  var d = Math.abs(u - mg.shadowX) / mg.shadowRadius
  prof.push(u.toFixed(1) + ":" + (mg.maxAlpha * stopAlpha(d)).toFixed(2))
}}
console.log("alpha profile u=-1..1 (disc radii, tilt frame):",
            prof.join(" "))
console.log("horizon fade t=0,.25,.5,.75,1:",
  [0, .25, .5, .75, 1].map(function(t) {{
    return horizonFadeAlpha(t).toFixed(3) }}).join(" "))
var R = 470, uAlt = {args.uranus_max_alt}
var bodyNames = {json.dumps([n for n, _, _, _ in BODIES])}
bodyNames.forEach(function(name) {{
  var pa = trackPathAltTier(name, uAlt, 100)
  var ends = trackEndpointAngles(pa, 30, R)
  console.log(name, "peakPx", (R * tierHeightFrac(name, uAlt)).toFixed(1),
              "pathAlt", pa.toFixed(1),
              "endpointDeltaDeg", (ends.delta * 180 / Math.PI).toFixed(2))
}})
"""
    with tempfile.NamedTemporaryFile("w", suffix=".js",
                                     delete=False) as tmp:
        tmp.write(js)
        tmp_path = tmp.name
    result = subprocess.run(["node", tmp_path],
                            capture_output=True, text=True)
    sys.stdout.write(result.stdout)
    sys.stderr.write(result.stderr)
    if result.returncode != 0:
        raise SystemExit("node profile failed (node required)")


def main():
    parser = argparse.ArgumentParser(
        description="Planisphere look-generating dev tool")
    sub = parser.add_subparsers(dest="mode", required=True)
    for name, fn in [("look", mode_look), ("moon-grid", mode_moon_grid),
                     ("clip-bug", mode_clip_bug), ("lanes", mode_lanes),
                     ("profile", mode_profile)]:
        p = sub.add_parser(name)
        p.add_argument("--phase", type=float, default=280)
        p.add_argument("--darkness", type=float, default=100)
        p.add_argument("--tilt", type=float, default=-24)
        p.add_argument("--uranus-max-alt", type=float, default=50)
        p.add_argument("--out", default=f"planisphere-{name}.png")
        if name == "look":
            p.add_argument("--sky-clip", action="store_true",
                           help="reproduce the 0.7.35 clip-quadrant pie bug")
        p.set_defaults(fn=fn)
    args = parser.parse_args()
    args.fn(args)


if __name__ == "__main__":
    main()
