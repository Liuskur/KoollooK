#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""DJänk animation assets: validate, build, preview, sample, edge, list.

Deterministic, stdlib only. Assets live in shared/djank-animation/
(poses/*.svg, animations/*.choreo.json + *.lottie.json, thoughts.json);
see shared/djank-animation/README.md for the format spec and the
Glaxnimate / Inkscape / timeline-editor workflow.

Usage (exec bits do not survive snapshot pushes, invoke via python3):
    python3 scripts/djank_animation.py validate [PATH ...]
    python3 scripts/djank_animation.py build --out DIR [--force]
    python3 scripts/djank_animation.py preview --out FILE.html
    python3 scripts/djank_animation.py sample ID_OR_PATH --t 0.5
    python3 scripts/djank_animation.py edge [--json JSON | FILE]
    python3 scripts/djank_animation.py list [--json]

Exit codes: 0 ok, 1 validation/selection failure, 2 usage/IO error.
"""
import argparse
import hashlib
import html
import json
import math
import shutil
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_ASSETS = ROOT / "shared" / "djank-animation"

POSES = ("peek", "grab", "drag", "wave", "deliver", "think",
         "idle", "sleep")
POSE_NAMES = POSES + tuple(p + "-sunglasses" for p in POSES)
ANIMATIONS = ("minimize-drag", "close-drag", "pop-in", "peek",
              "notification-delivery", "idle-thought")
ANCHORS = ("window-titlebar", "screen-edge", "window-center",
           "helper-corner", "notification-corner", "offscreen")
EASINGS = ("linear", "ease-in", "ease-out", "ease-in-out", "step")
EDGES = ("bottom", "right", "left", "top")  # fallback preference order
EDGE_PREFERENCES = ("auto",) + EDGES
TARGETS = ("mascot", "window")

CHOREO_KEYS = {"id", "version", "durationMs", "edgePreference",
               "loop", "tracks"}
TRACK_KEYS = {"target", "keyframes"}
KEYFRAME_KEYS = {"t", "pose", "anchor", "dx", "dy", "scale",
                 "opacity", "rotation", "easing"}
NUMERIC_RANGES = {"dx": (-4000, 4000), "dy": (-4000, 4000),
                  "scale": (0.05, 4.0), "opacity": (0.0, 1.0),
                  "rotation": (-360, 360)}


def _is_number(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) \
        and math.isfinite(v)


def _is_slug(v):
    return isinstance(v, str) and bool(v) and all(
        c.islower() or c.isdigit() or c == "-" for c in v) \
        and not v.startswith("-") and not v.endswith("-")


# ---------------------------------------------------------------------
# Choreography validation / sampling
# ---------------------------------------------------------------------

def validate_choreo(data, where="choreo"):
    """Return a list of human-readable errors ([] means valid)."""
    errs = []
    if not isinstance(data, dict):
        return ["%s: top level must be a JSON object" % where]
    for key in sorted(set(data) - CHOREO_KEYS):
        errs.append("%s: unknown key %r (typo? allowed: %s)"
                    % (where, key, ", ".join(sorted(CHOREO_KEYS))))
    for key in sorted(CHOREO_KEYS - set(data)):
        errs.append("%s: missing required key %r" % (where, key))
    if "id" in data and not _is_slug(data["id"]):
        errs.append("%s: id %r must be a lowercase slug"
                    % (where, data["id"]))
    if "version" in data and not (isinstance(data["version"], int)
                                  and not isinstance(data["version"],
                                                     bool)
                                  and data["version"] >= 1):
        errs.append("%s: version must be an integer >= 1" % where)
    if "durationMs" in data and not (
            isinstance(data["durationMs"], int)
            and not isinstance(data["durationMs"], bool)
            and 100 <= data["durationMs"] <= 30000):
        errs.append("%s: durationMs must be an integer in 100..30000"
                    % where)
    if "edgePreference" in data and \
            data["edgePreference"] not in EDGE_PREFERENCES:
        errs.append("%s: edgePreference %r not in %s"
                    % (where, data["edgePreference"],
                       "/".join(EDGE_PREFERENCES)))
    if "loop" in data and not isinstance(data["loop"], bool):
        errs.append("%s: loop must be true or false" % where)
    tracks = data.get("tracks")
    if not isinstance(tracks, list) or not tracks:
        errs.append("%s: tracks must be a non-empty list" % where)
        return errs
    seen_targets = set()
    for ti, track in enumerate(tracks):
        tw = "%s tracks[%d]" % (where, ti)
        if not isinstance(track, dict):
            errs.append("%s: must be an object" % tw)
            continue
        for key in sorted(set(track) - TRACK_KEYS):
            errs.append("%s: unknown key %r" % (tw, key))
        target = track.get("target")
        if target not in TARGETS:
            errs.append("%s: target %r not in %s"
                        % (tw, target, "/".join(TARGETS)))
            continue
        if target in seen_targets:
            errs.append("%s: duplicate track for target %r"
                        % (tw, target))
        seen_targets.add(target)
        kfs = track.get("keyframes")
        if not isinstance(kfs, list) or len(kfs) < 2:
            errs.append("%s: keyframes must be a list of >= 2" % tw)
            continue
        prev_t = None
        for ki, kf in enumerate(kfs):
            kw = "%s keyframes[%d]" % (tw, ki)
            if not isinstance(kf, dict):
                errs.append("%s: must be an object" % kw)
                continue
            for key in sorted(set(kf) - KEYFRAME_KEYS):
                errs.append("%s: unknown key %r (allowed: %s)"
                            % (kw, key,
                               ", ".join(sorted(KEYFRAME_KEYS))))
            for key in sorted(KEYFRAME_KEYS - set(kf)):
                errs.append("%s: missing required key %r" % (kw, key))
            t = kf.get("t")
            if not _is_number(t) or not 0.0 <= t <= 1.0:
                errs.append("%s: t must be a number in 0..1" % kw)
            else:
                if prev_t is not None and t <= prev_t:
                    errs.append(
                        "%s: t %s must be strictly greater than the "
                        "previous keyframe t %s (sort keyframes, no "
                        "duplicates)" % (kw, t, prev_t))
                prev_t = t
            pose = kf.get("pose")
            if target == "mascot" and pose not in POSE_NAMES:
                errs.append("%s: mascot pose %r not in %s"
                            % (kw, pose, "/".join(POSE_NAMES)))
            if target == "window" and pose is not None:
                errs.append("%s: window pose must be null, got %r"
                            % (kw, pose))
            if kf.get("anchor") not in ANCHORS:
                errs.append("%s: anchor %r not in %s"
                            % (kw, kf.get("anchor"),
                               "/".join(ANCHORS)))
            if kf.get("easing") not in EASINGS:
                errs.append("%s: easing %r not in %s"
                            % (kw, kf.get("easing"),
                               "/".join(EASINGS)))
            for field, (lo, hi) in NUMERIC_RANGES.items():
                v = kf.get(field)
                if field in kf and (not _is_number(v)
                                    or not lo <= v <= hi):
                    errs.append("%s: %s must be a number in %s..%s, "
                                "got %r" % (kw, field, lo, hi, v))
        ts = [kf.get("t") for kf in kfs if isinstance(kf, dict)]
        if ts and _is_number(ts[0]) and ts[0] != 0:
            errs.append("%s: first keyframe t must be 0, got %s"
                        % (tw, ts[0]))
        if ts and _is_number(ts[-1]) and ts[-1] != 1:
            errs.append("%s: last keyframe t must be 1, got %s"
                        % (tw, ts[-1]))
    if "mascot" not in seen_targets:
        errs.append("%s: a mascot track is required" % where)
    return errs


def easing_value(name, u):
    """Eased progress for segment-local u in 0..1."""
    u = min(1.0, max(0.0, u))
    if name == "ease-in":
        return u * u
    if name == "ease-out":
        return 1.0 - (1.0 - u) * (1.0 - u)
    if name == "ease-in-out":
        return u * u * (3.0 - 2.0 * u)
    if name == "step":
        return 1.0 if u >= 1.0 else 0.0
    return u  # linear


def sample_track(keyframes, t):
    """Interpolated transform of one track at normalized time t.

    Numeric fields interpolate with the starting keyframe's easing;
    pose/anchor are discrete from the starting keyframe, and
    anchor/nextAnchor/anchorBlend let a renderer tween the anchor
    point itself between keyframes instead of jumping.
    """
    t = min(1.0, max(0.0, float(t)))
    if t >= keyframes[-1]["t"]:
        kf = keyframes[-1]
        return {"pose": kf["pose"], "anchor": kf["anchor"],
                "nextAnchor": kf["anchor"], "anchorBlend": 0.0,
                "dx": kf["dx"], "dy": kf["dy"], "scale": kf["scale"],
                "opacity": kf["opacity"], "rotation": kf["rotation"]}
    for a, b in zip(keyframes, keyframes[1:]):
        if a["t"] <= t < b["t"]:
            u = (t - a["t"]) / (b["t"] - a["t"])
            e = easing_value(a["easing"], u)
            out = {"pose": a["pose"], "anchor": a["anchor"],
                   "nextAnchor": b["anchor"],
                   "anchorBlend": round(e, 6)}
            for field in ("dx", "dy", "scale", "opacity", "rotation"):
                out[field] = round(a[field] + (b[field] - a[field]) * e,
                                   6)
            return out
    raise ValueError("t %r outside keyframes" % (t,))  # unreachable


def sample_choreo(data, t):
    """Sampled transforms for every track at normalized time t."""
    errs = validate_choreo(data)
    if errs:
        raise ValueError("; ".join(errs))
    if not _is_number(t) or not 0.0 <= t <= 1.0:
        raise ValueError("t must be a number in 0..1, got %r" % (t,))
    return {
        "id": data["id"],
        "t": t,
        "durationMs": data["durationMs"],
        "elapsedMs": round(data["durationMs"] * t, 3),
        "loop": data["loop"],
        "edgePreference": data["edgePreference"],
        "tracks": {track["target"]: sample_track(track["keyframes"], t)
                   for track in data["tracks"]},
    }


# ---------------------------------------------------------------------
# Thoughts validation
# ---------------------------------------------------------------------

def validate_thoughts(data, where="thoughts"):
    errs = []
    if not isinstance(data, dict) or \
            not isinstance(data.get("thoughts"), list):
        return ["%s: must be an object with a 'thoughts' list" % where]
    if data.get("version") != 1:
        errs.append("%s: version must be 1" % where)
    seen = set()
    for i, th in enumerate(data["thoughts"]):
        tw = "%s thoughts[%d]" % (where, i)
        if not isinstance(th, dict):
            errs.append("%s: must be an object" % tw)
            continue
        for key in sorted(set(th) - {"id", "en", "et", "tags"}):
            errs.append("%s: unknown key %r" % (tw, key))
        if not _is_slug(th.get("id")):
            errs.append("%s: id %r must be a lowercase slug"
                        % (tw, th.get("id")))
        elif th["id"] in seen:
            errs.append("%s: duplicate id %r" % (tw, th["id"]))
        else:
            seen.add(th["id"])
        for lang in ("en", "et"):
            if not isinstance(th.get(lang), str) or \
                    not th[lang].strip():
                errs.append("%s: %s must be a non-empty string "
                            "(EN/ET parity)" % (tw, lang))
        tags = th.get("tags")
        if not isinstance(tags, list) or \
                not all(_is_slug(x) for x in tags):
            errs.append("%s: tags must be a list of slugs" % tw)
    if not data["thoughts"]:
        errs.append("%s: thoughts list must not be empty" % where)
    return errs


# ---------------------------------------------------------------------
# Lottie (Qt Lottie subset) validation + generation from choreography
# ---------------------------------------------------------------------

LOTTIE_SHAPE_TYPES = {"gr", "el", "rc", "sh", "fl", "st", "tr"}


def _lottie_walk(node, where, errs):
    if isinstance(node, dict):
        if isinstance(node.get("x"), str):
            errs.append("%s: expressions ('x') are outside the Qt "
                        "Lottie subset" % where)
        for key, value in node.items():
            _lottie_walk(value, "%s.%s" % (where, key), errs)
    elif isinstance(node, list):
        for i, value in enumerate(node):
            _lottie_walk(value, "%s[%d]" % (where, i), errs)


def validate_lottie(data, where="lottie"):
    """Qt Lottie subset: shape layers only, no text/images/
    expressions/precomps. Returns error list ([] means valid)."""
    errs = []
    if not isinstance(data, dict):
        return ["%s: top level must be a JSON object" % where]
    for key in ("v", "fr", "ip", "op", "w", "h", "layers"):
        if key not in data:
            errs.append("%s: missing required key %r" % (where, key))
    if data.get("assets"):
        errs.append("%s: assets (images/precomps) are outside the "
                    "Qt Lottie subset" % where)
    if "fonts" in data or "chars" in data:
        errs.append("%s: fonts/chars (text) are outside the Qt "
                    "Lottie subset" % where)
    for key in ("fr", "w", "h"):
        if key in data and not (_is_number(data[key])
                                and data[key] > 0):
            errs.append("%s: %s must be a positive number"
                        % (where, key))
    if _is_number(data.get("ip")) and _is_number(data.get("op")) \
            and not data["op"] > data["ip"]:
        errs.append("%s: op must be greater than ip" % where)
    layers = data.get("layers")
    if not isinstance(layers, list) or not layers:
        errs.append("%s: layers must be a non-empty list" % where)
        return errs
    for li, layer in enumerate(layers):
        lw = "%s layers[%d]" % (where, li)
        if not isinstance(layer, dict):
            errs.append("%s: must be an object" % lw)
            continue
        ty = layer.get("ty")
        if ty != 4:
            kind = {0: "precomp", 1: "solid", 2: "image",
                    3: "null", 5: "text"}.get(ty, "unknown")
            errs.append("%s: layer ty %r (%s) rejected; only shape "
                        "layers (ty 4) are in the Qt Lottie subset"
                        % (lw, ty, kind))
            continue
        if "t" in layer:
            errs.append("%s: text document 't' rejected (Qt Lottie "
                        "subset)" % lw)
        if "refId" in layer:
            errs.append("%s: refId (image/precomp reference) "
                        "rejected (Qt Lottie subset)" % lw)
        ks = layer.get("ks")
        if not isinstance(ks, dict):
            errs.append("%s: ks transform object required" % lw)
        else:
            for prop in ("o", "r", "p", "a", "s"):
                if prop not in ks:
                    errs.append("%s: ks.%s required" % (lw, prop))
        shapes = layer.get("shapes")
        if not isinstance(shapes, list) or not shapes:
            errs.append("%s: shapes must be a non-empty list" % lw)
        else:
            stack = list(shapes)
            while stack:
                shape = stack.pop()
                if not isinstance(shape, dict):
                    errs.append("%s: shape must be an object" % lw)
                    continue
                if shape.get("ty") not in LOTTIE_SHAPE_TYPES:
                    errs.append(
                        "%s: shape ty %r outside the Qt Lottie "
                        "subset %s" % (lw, shape.get("ty"),
                                       "/".join(sorted(
                                           LOTTIE_SHAPE_TYPES))))
                if isinstance(shape.get("it"), list):
                    stack.extend(shape["it"])
    _lottie_walk(data, where, errs)
    return errs


# Anchor points on the 256x256 Lottie canvas (approximation of the
# choreography anchors; the choreo file stays the source of truth).
LOTTIE_ANCHORS = {
    "window-titlebar": (128, 56),
    "screen-edge": (128, 224),
    "window-center": (128, 128),
    "helper-corner": (192, 192),
    "notification-corner": (196, 56),
    "offscreen": (128, 300),
}
LOTTIE_FPS = 30


def _animated(keyframes, frames, pick):
    """Lottie animated property from choreo keyframes via pick(kf)."""
    out = []
    for i, kf in enumerate(keyframes):
        entry = {"t": round(kf["t"] * frames, 3),
                 "s": pick(kf),
                 "i": {"x": [0.42], "y": [1]},
                 "o": {"x": [0.58], "y": [0]}}
        if i + 1 < len(keyframes):
            entry["e"] = pick(keyframes[i + 1])
        out.append(entry)
    return {"a": 1, "k": out}


def _shape_group(name, items):
    return {"ty": "gr", "nm": name, "np": len(items), "cix": 2,
            "bm": 0, "ix": 1, "mn": "ADBE Vector Group", "hd": False,
            "it": items + [{
                "ty": "tr",
                "p": {"a": 0, "k": [0, 0]},
                "a": {"a": 0, "k": [0, 0]},
                "s": {"a": 0, "k": [100, 100]},
                "r": {"a": 0, "k": 0},
                "o": {"a": 0, "k": 100},
                "sk": {"a": 0, "k": 0},
                "sa": {"a": 0, "k": 0},
                "nm": "Transform"}]}


def _fill(rgb):
    return {"ty": "fl", "c": {"a": 0, "k": rgb + [1]},
            "o": {"a": 0, "k": 100}, "r": 1, "bm": 0,
            "nm": "Fill", "mn": "ADBE Vector Graphic - Fill",
            "hd": False}


def _ellipse(name, size, pos, rgb):
    return _shape_group(name, [
        {"ty": "el", "p": {"a": 0, "k": pos},
         "s": {"a": 0, "k": size}, "nm": name,
         "mn": "ADBE Vector Shape - Ellipse", "hd": False},
        _fill(rgb)])


def _rect(name, size, pos, radius, rgb):
    return _shape_group(name, [
        {"ty": "rc", "d": 1, "s": {"a": 0, "k": size},
         "p": {"a": 0, "k": pos}, "r": {"a": 0, "k": radius},
         "nm": name, "mn": "ADBE Vector Shape - Rect", "hd": False},
        _fill(rgb)])


def choreo_to_lottie(data):
    """Starter Lottie approximating a choreography.

    Shape layers only (Qt Lottie subset, Glaxnimate-importable):
    a window rectangle (when the choreo has a window track) and a
    simple mascot (ears/head/headphone cups/carrot) whose position,
    scale, rotation and opacity follow the mascot track. Offsets are
    scaled 0.35 onto the 256px canvas. Refine by hand in Glaxnimate;
    keep to shape layers so Qt can play it.
    """
    errs = validate_choreo(data)
    if errs:
        raise ValueError("; ".join(errs))
    frames = max(2, round(data["durationMs"] / 1000.0 * LOTTIE_FPS))
    layers = []
    # Window first so it renders under the mascot (Lottie: first
    # layer is on top, so append mascot first, window second).
    tracks = {t["target"]: t["keyframes"] for t in data["tracks"]}

    def layer(name, keyframes, shapes, ind):
        def pos(kf):
            ax, ay = LOTTIE_ANCHORS[kf["anchor"]]
            return [round(ax + kf["dx"] * 0.35, 3),
                    round(ay + kf["dy"] * 0.35, 3), 0]
        return {
            "ddd": 0, "ind": ind, "ty": 4, "nm": name, "sr": 1,
            "ks": {
                "o": _animated(keyframes, frames,
                               lambda kf: [round(kf["opacity"] * 100,
                                                 3)]),
                "r": _animated(keyframes, frames,
                               lambda kf: [kf["rotation"]]),
                "p": _animated(keyframes, frames, pos),
                "a": {"a": 0, "k": [0, 0, 0]},
                "s": _animated(keyframes, frames,
                               lambda kf: [round(kf["scale"] * 100, 3),
                                           round(kf["scale"] * 100, 3),
                                           100]),
            },
            "ao": 0, "shapes": shapes,
            "ip": 0, "op": frames, "st": 0, "bm": 0,
        }

    fur = [0.97, 0.95, 0.92]
    pink = [0.95, 0.65, 0.73]
    blue = [0.0, 0.45, 0.81]
    carrot = [0.94, 0.49, 0.10]
    mascot_shapes = [
        _ellipse("ear-left", [26, 72], [-24, -62], fur),
        _ellipse("ear-right", [26, 72], [24, -62], fur),
        _ellipse("ear-inner-left", [12, 46], [-24, -60], pink),
        _ellipse("ear-inner-right", [12, 46], [24, -60], pink),
        _ellipse("body", [84, 70], [0, 44], fur),
        _ellipse("head", [96, 84], [0, 0], fur),
        _ellipse("headphone-left", [24, 38], [-50, 0], blue),
        _ellipse("headphone-right", [24, 38], [50, 0], blue),
        _ellipse("eye-left", [10, 10], [-18, -4], [0.14, 0.14, 0.17]),
        _ellipse("eye-right", [10, 10], [18, -4], [0.14, 0.14, 0.17]),
        _ellipse("carrot", [20, 44], [30, 52], carrot),
    ]
    layers.append(layer("djank-mascot", tracks["mascot"],
                        mascot_shapes, 1))
    if "window" in tracks:
        window_shapes = [
            _rect("window-body", [150, 104], [0, 0], 8,
                  [0.16, 0.19, 0.25]),
            _rect("window-titlebar", [150, 22], [0, -41], 8, blue),
        ]
        layers.append(layer("window", tracks["window"],
                            window_shapes, 2))
    return {
        "v": "5.7.4", "fr": LOTTIE_FPS, "ip": 0, "op": frames,
        "w": 256, "h": 256,
        "nm": "djank-" + data["id"],
        "ddd": 0, "assets": [], "layers": layers,
    }


# ---------------------------------------------------------------------
# Edge selection (pure function; multi-monitor aware)
# ---------------------------------------------------------------------

def _validate_rect(rect, where):
    errs = []
    if not isinstance(rect, dict):
        return ["%s: must be an object with x/y/width/height" % where]
    for field in ("x", "y", "width", "height"):
        if not _is_number(rect.get(field)):
            errs.append("%s: %s must be a number" % (where, field))
    if _is_number(rect.get("width")) and rect["width"] <= 0:
        errs.append("%s: width must be > 0" % where)
    if _is_number(rect.get("height")) and rect["height"] <= 0:
        errs.append("%s: height must be > 0" % where)
    return errs


def _overlap(a0, a1, b0, b1):
    return min(a1, b1) - max(a0, b0)


def adjacent_edges(screen, screens, tol=2):
    """Edges of `screen` that touch another output (no free edge
    there: the mascot would pop into the neighbouring monitor)."""
    sx, sy = screen["x"], screen["y"]
    sw, sh = screen["width"], screen["height"]
    adj = set()
    for other in screens:
        if other is screen:
            continue
        ox, oy = other["x"], other["y"]
        ow, oh = other["width"], other["height"]
        v_overlap = _overlap(sy, sy + sh, oy, oy + oh) > tol
        h_overlap = _overlap(sx, sx + sw, ox, ox + ow) > tol
        if v_overlap and abs((sx + sw) - ox) <= tol:
            adj.add("right")
        if v_overlap and abs((ox + ow) - sx) <= tol:
            adj.add("left")
        if h_overlap and abs((sy + sh) - oy) <= tol:
            adj.add("bottom")
        if h_overlap and abs((oy + oh) - sy) <= tol:
            adj.add("top")
    return adj


def choose_edge(request):
    """Pick a free screen edge for the mascot.

    request: {"screens": [{id?,x,y,width,height}, ...],
              "window": {x,y,width,height},
              "preference": "auto"|"bottom"|"right"|"left"|"top"}

    The window's screen is the one containing the window centre
    (nearest screen centre when none contains it). A stated
    preference wins when that edge has no adjacent output; otherwise
    the nearest free edge to the window centre wins (ties broken
    bottom > right > left > top). When every edge has an adjacent
    output, fall back to bottom. Pure and deterministic.
    """
    if not isinstance(request, dict):
        raise ValueError("edge request must be a JSON object")
    screens = request.get("screens")
    window = request.get("window")
    preference = request.get("preference", "auto")
    errs = []
    if not isinstance(screens, list) or not screens:
        errs.append("screens must be a non-empty list")
        screens = []
    for i, screen in enumerate(screens):
        errs += _validate_rect(screen, "screens[%d]" % i)
    errs += _validate_rect(window, "window")
    if preference not in EDGE_PREFERENCES:
        errs.append("preference %r not in %s"
                    % (preference, "/".join(EDGE_PREFERENCES)))
    if errs:
        raise ValueError("; ".join(errs))
    cx = window["x"] + window["width"] / 2.0
    cy = window["y"] + window["height"] / 2.0
    screen = None
    for cand in screens:
        if cand["x"] <= cx < cand["x"] + cand["width"] and \
                cand["y"] <= cy < cand["y"] + cand["height"]:
            screen = cand
            break
    if screen is None:
        screen = min(
            screens,
            key=lambda s: ((s["x"] + s["width"] / 2.0 - cx) ** 2
                           + (s["y"] + s["height"] / 2.0 - cy) ** 2))
    adj = adjacent_edges(screen, screens)
    free = [e for e in EDGES if e not in adj]
    result = {
        "screen": screen.get("id", screens.index(screen)),
        "freeEdges": free,
        "adjacentEdges": [e for e in EDGES if e in adj],
        "preference": preference,
    }
    if preference != "auto" and preference in free:
        result.update(edge=preference, reason="preference")
        return result
    if not free:
        result.update(edge="bottom", reason="fallback-bottom")
        return result
    dist = {
        "bottom": (screen["y"] + screen["height"]) - cy,
        "top": cy - screen["y"],
        "left": cx - screen["x"],
        "right": (screen["x"] + screen["width"]) - cx,
    }
    edge = min(free, key=lambda e: (dist[e], EDGES.index(e)))
    reason = "nearest-free" if preference == "auto" \
        else "preference-blocked-nearest-free"
    result.update(edge=edge, reason=reason)
    return result


# ---------------------------------------------------------------------
# Asset loading / validation of a tree
# ---------------------------------------------------------------------

def load_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def validate_pose_svg(text, where):
    errs = []
    try:
        root_el = ET.fromstring(text)
    except ET.ParseError as exc:
        return ["%s: not well-formed XML: %s" % (where, exc)]
    if not root_el.tag.endswith("svg"):
        errs.append("%s: root element must be <svg>" % where)
    if root_el.get("viewBox") != "0 0 256 256":
        errs.append("%s: viewBox must be '0 0 256 256', got %r"
                    % (where, root_el.get("viewBox")))
    ids = {el.get("id") for el in root_el.iter() if el.get("id")}
    for needed in ("ears", "head", "face", "headphones", "body",
                   "arm-left", "arm-right"):
        if needed not in ids:
            errs.append("%s: missing named group id %r (Inkscape "
                        "editing contract)" % (where, needed))
    if where.endswith("-sunglasses.svg") and "sunglasses" not in ids:
        errs.append("%s: sunglasses variant needs id 'sunglasses'"
                    % where)
    return errs


AVATAR_ANIMATIONS = (
    "waking", "working-waiting", "making-something",
    "milestone-level-up", "idle-connecting", "djank-wink",
)
AVATAR_REQUIRED_STATES = {
    "assistant": ("greeting", "busy", "connecting", "making",
                  "success", "thought", "idle", "snoozed",
                  "disabled", "error"),
    "booth": ("session-start", "track-started", "beat", "clipping",
              "recording-started", "recording-stopped",
              "stream-live", "error", "idle"),
    "tools": ("editor-start", "editor-preview",
              "editor-save-success", "editor-validation-error",
              "deploy-progress", "deploy-success",
              "install-progress", "install-success",
              "waiting-for-confirmation", "splash"),
}


def validate_avatar_manifest(data, where="avatar-animations.json"):
    """Existing 5-second avatar animations: inventory + state map.
    Every animation must be used by at least one state, every
    required state mapped to an animation or null (still), EN+ET
    labels present, deploy files are the transparent variants."""
    errs = []
    if not isinstance(data, dict):
        return ["%s: top level must be an object" % where]
    anims = data.get("animations")
    if not isinstance(anims, dict):
        return ["%s: animations must be an object" % where]
    for name in AVATAR_ANIMATIONS:
        entry = anims.get(name)
        if not isinstance(entry, dict):
            errs.append("%s: missing animation %r" % (where, name))
            continue
        if entry.get("durationSec") != 5.0:
            errs.append("%s: %s durationSec must be 5.0, got %r"
                        % (where, name, entry.get("durationSec")))
        variants = entry.get("variants") or {}
        for variant in ("white", "black", "transparent"):
            if not variants.get(variant):
                errs.append("%s: %s missing %s variant"
                            % (where, name, variant))
        label = entry.get("label") or {}
        for lang in ("en", "et"):
            if not label.get(lang):
                errs.append("%s: %s missing label[%s]"
                            % (where, name, lang))
        loops = entry.get("loops")
        if not isinstance(loops, int) or not 1 <= loops <= 3:
            errs.append("%s: %s loops must be 1..3, got %r"
                        % (where, name, loops))
    states = data.get("states") or {}
    used = set()
    for group, required in AVATAR_REQUIRED_STATES.items():
        mapping = states.get(group)
        if not isinstance(mapping, dict):
            errs.append("%s: states.%s must be an object"
                        % (where, group))
            continue
        for state in required:
            if state not in mapping:
                errs.append("%s: states.%s missing %r"
                            % (where, group, state))
            elif mapping[state] is not None:
                if mapping[state] not in AVATAR_ANIMATIONS:
                    errs.append(
                        "%s: states.%s.%s -> unknown animation %r"
                        % (where, group, state, mapping[state]))
                else:
                    used.add(mapping[state])
    for name in AVATAR_ANIMATIONS:
        if name not in used:
            errs.append("%s: animation %r is not used by any state"
                        % (where, name))
    deploy = data.get("deployFiles") or []
    for name in AVATAR_ANIMATIONS:
        want = (anims.get(name) or {}).get("variants", {}) \
            .get("transparent")
        if want and want not in deploy:
            errs.append("%s: deployFiles missing %r" % (where, want))
    return errs


def validate_path(path):
    """Validate one asset file by name; returns error list."""
    path = Path(path)
    name = path.name
    try:
        if name.endswith(".choreo.json"):
            data = load_json(path)
            errs = validate_choreo(data, str(path))
            expected = name[:-len(".choreo.json")]
            if isinstance(data, dict) and data.get("id") != expected:
                errs.append("%s: id %r must match the file name %r"
                            % (path, data.get("id"), expected))
            return errs
        if name.endswith(".lottie.json"):
            return validate_lottie(load_json(path), str(path))
        if name == "thoughts.json":
            return validate_thoughts(load_json(path), str(path))
        if name == "avatar-animations.json":
            return validate_avatar_manifest(
                load_json(path), str(path))
        if name.endswith(".svg"):
            return validate_pose_svg(
                path.read_text(encoding="utf-8"), str(path))
    except (OSError, ValueError) as exc:
        return ["%s: %s" % (path, exc)]
    return ["%s: unknown asset type (expected *.choreo.json, "
            "*.lottie.json, thoughts.json or poses/*.svg)" % path]


def asset_files(assets):
    """All asset files under the asset root, sorted, relative."""
    assets = Path(assets)
    files = []
    for sub, pattern in (("poses", "*.svg"),
                         ("animations", "*.choreo.json"),
                         ("animations", "*.lottie.json")):
        files += sorted((assets / sub).glob(pattern))
    if (assets / "thoughts.json").exists():
        files.append(assets / "thoughts.json")
    if (assets / "avatar-animations.json").exists():
        files.append(assets / "avatar-animations.json")
    return files


def validate_tree(assets):
    """Validate the whole asset tree incl. completeness; errors []."""
    assets = Path(assets)
    errs = []
    for pose in POSE_NAMES:
        if not (assets / "poses" / (pose + ".svg")).exists():
            errs.append("missing pose poses/%s.svg" % pose)
    for anim in ANIMATIONS:
        for suffix in (".choreo.json", ".lottie.json"):
            if not (assets / "animations" / (anim + suffix)).exists():
                errs.append("missing animations/%s%s" % (anim, suffix))
    if not (assets / "thoughts.json").exists():
        errs.append("missing thoughts.json")
    if not (assets / "avatar-animations.json").exists():
        errs.append("missing avatar-animations.json")
    for path in asset_files(assets):
        errs += validate_path(path)
    return errs



# ---------------------------------------------------------------------
# Bundle build
# ---------------------------------------------------------------------

def build_bundle(assets, out, force=False):
    """Copy poses/choreo/lottie/thoughts (+README) into `out` with a
    deterministic manifest.json (sha256 + size per file, no
    timestamps). Validates first; refuses to clobber a non-empty
    directory without force. Returns the manifest dict."""
    assets, out = Path(assets), Path(out)
    errs = validate_tree(assets)
    if errs:
        raise ValueError("asset validation failed:\n"
                         + "\n".join(errs))
    if out.resolve() == assets.resolve() or \
            str(out.resolve()) in ("/", str(Path.home())):
        raise ValueError("refusing to build into %s" % out)
    if out.exists() and any(out.iterdir()):
        if not force:
            raise ValueError(
                "output directory %s is not empty (use --force to "
                "replace it)" % out)
        shutil.rmtree(out)
    out.mkdir(parents=True, exist_ok=True)
    copied = []
    sources = asset_files(assets)
    readme = assets / "README.md"
    if readme.exists():
        sources.append(readme)
    for src in sources:
        rel = src.relative_to(assets)
        dst = out / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        data = src.read_bytes()
        dst.write_bytes(data)
        copied.append({
            "path": rel.as_posix(),
            "sha256": hashlib.sha256(data).hexdigest(),
            "size": len(data),
        })
    copied.sort(key=lambda e: e["path"])
    manifest = {
        "format": "djank-animation-bundle",
        "version": 1,
        "poses": list(POSE_NAMES),
        "animations": list(ANIMATIONS),
        "avatarAnimations": list(AVATAR_ANIMATIONS),
        "files": copied,
    }
    (out / "manifest.json").write_text(
        json.dumps(manifest, indent=2, sort_keys=True) + "\n",
        encoding="utf-8")
    return manifest


# ---------------------------------------------------------------------
# Self-contained HTML preview
# ---------------------------------------------------------------------

def _inline_svg(svg_text):
    """Strip XML declaration/comments/xmlns so the pose can be inlined
    in HTML with no external references at all."""
    lines = []
    for line in svg_text.splitlines():
        stripped = line.strip()
        if stripped.startswith("<?xml") or \
                stripped.startswith("<!--"):
            continue
        line = line.replace(
            ' xmlns="http://www.w3.org/2000/svg"', "")
        line = line.replace(
            ' xmlns:inkscape='
            '"http://www.inkscape.org/namespaces/inkscape"', "")
        line = line.replace(" inkscape:label=", " data-label=")
        lines.append(line)
    return "\n".join(lines)


def render_preview(assets):
    """One self-contained HTML file: animation picker, timeline
    scrub + play, inline SVG poses, fake window and screen edge,
    rotating thought. No external references."""
    assets = Path(assets)
    errs = validate_tree(assets)
    if errs:
        raise ValueError("asset validation failed:\n"
                         + "\n".join(errs))
    choreos = {anim: load_json(assets / "animations"
                               / (anim + ".choreo.json"))
               for anim in ANIMATIONS}
    thoughts = load_json(assets / "thoughts.json")["thoughts"]
    poses_html = []
    for pose in POSE_NAMES:
        svg = _inline_svg((assets / "poses" / (pose + ".svg"))
                          .read_text(encoding="utf-8"))
        poses_html.append(
            '<div class="pose" id="pose-%s" hidden>%s</div>'
            % (pose, svg))
    # JSON inside <script>: escape "</" so data cannot break out.
    choreo_json = json.dumps(choreos, sort_keys=True) \
        .replace("</", "<\\/")
    thoughts_json = json.dumps(thoughts, sort_keys=True) \
        .replace("</", "<\\/")
    options = "\n".join(
        '<option value="%s">%s</option>' % (a, a) for a in ANIMATIONS)
    return """<!DOCTYPE html>
<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Rait Liiv -->
<html lang="en">
<head>
<meta charset="utf-8">
<title>DJänk animation preview / eelvaade</title>
<style>
body { font-family: sans-serif; margin: 1em; background: #10141c;
       color: #e9eef5; }
#stage { position: relative; width: 720px; height: 450px;
         background: #1b2740; border: 2px solid #0072ce;
         overflow: hidden; }
#edge { position: absolute; left: 0; right: 0; bottom: 0;
        height: 14px; background: #0072ce; }
#window { position: absolute; width: 300px; height: 190px;
          background: #2a3448; border: 2px solid #8fb8dd;
          border-radius: 8px; }
#titlebar { height: 30px; background: #0072ce; color: #fff;
            padding: 4px 8px; box-sizing: border-box; }
#mascot { position: absolute; width: 150px; height: 150px;
          margin: -75px 0 0 -75px; }
#mascot .pose svg { width: 150px; height: 150px; }
#thought { position: absolute; right: 12px; top: 10px;
           background: #fff; color: #222; border-radius: 12px;
           padding: 6px 10px; max-width: 240px; }
.controls { margin: 0.6em 0; display: flex; gap: 0.6em;
            align-items: center; flex-wrap: wrap; }
input[type=range] { flex: 1; min-width: 240px; }
</style>
</head>
<body>
<h1>DJänk animation preview / eelvaade</h1>
<p>Placeholder poses; scrub the timeline or press play.
   Asendid on kohatäited; libista ajatelge või vajuta esita.</p>
<div class="controls">
<label>Animation / Animatsioon
<select id="anim">
__OPTIONS__
</select></label>
<button id="play" type="button">Play / Esita</button>
<input id="scrub" type="range" min="0" max="1000" value="0"
       aria-label="Timeline / Ajatelg">
<span id="clock">0 ms</span>
<label><input id="sunglasses" type="checkbox">
Sunglasses / Päikeseprillid</label>
</div>
<div id="stage">
<div id="window"><div id="titlebar">Fake window / Näidisaken</div>
</div>
<div id="mascot">__POSES__</div>
<div id="thought"></div>
<div id="edge" title="screen edge / ekraani serv"></div>
</div>
<p id="status"></p>
<script>
"use strict";
var CHOREOS = __CHOREO_JSON__;
var THOUGHTS = __THOUGHTS_JSON__;
var ANCHORS = {
  "window-titlebar": [360, 105], "screen-edge": [360, 436],
  "window-center": [360, 225], "helper-corner": [620, 360],
  "notification-corner": [620, 70], "offscreen": [360, 540]
};
function easing(name, u) {
  if (name === "ease-in") { return u * u; }
  if (name === "ease-out") { return 1 - (1 - u) * (1 - u); }
  if (name === "ease-in-out") { return u * u * (3 - 2 * u); }
  if (name === "step") { return u >= 1 ? 1 : 0; }
  return u;
}
function sampleTrack(kfs, t) {
  var last = kfs[kfs.length - 1];
  if (t >= last.t) {
    return {pose: last.pose, anchor: last.anchor,
            nextAnchor: last.anchor, blend: 0, dx: last.dx,
            dy: last.dy, scale: last.scale, opacity: last.opacity,
            rotation: last.rotation};
  }
  for (var i = 0; i + 1 < kfs.length; i++) {
    var a = kfs[i], b = kfs[i + 1];
    if (a.t <= t && t < b.t) {
      var e = easing(a.easing, (t - a.t) / (b.t - a.t));
      function mix(f) { return a[f] + (b[f] - a[f]) * e; }
      return {pose: a.pose, anchor: a.anchor, nextAnchor: b.anchor,
              blend: e, dx: mix("dx"), dy: mix("dy"),
              scale: mix("scale"), opacity: mix("opacity"),
              rotation: mix("rotation")};
    }
  }
  return null;
}
function anchorXY(s) {
  var a = ANCHORS[s.anchor], b = ANCHORS[s.nextAnchor];
  return [a[0] + (b[0] - a[0]) * s.blend + s.dx * 0.35,
          a[1] + (b[1] - a[1]) * s.blend + s.dy * 0.35];
}
var animEl = document.getElementById("anim");
var scrubEl = document.getElementById("scrub");
var playing = false, startStamp = 0, startT = 0, thoughtIx = 0;
function render() {
  var choreo = CHOREOS[animEl.value];
  var t = scrubEl.value / 1000;
  var tracks = {};
  choreo.tracks.forEach(function (tr) {
    tracks[tr.target] = sampleTrack(tr.keyframes, t);
  });
  var m = tracks.mascot;
  var pose = m.pose + (document.getElementById("sunglasses").checked
                       && m.pose.indexOf("sunglasses") < 0
                       ? "-sunglasses" : "");
  document.querySelectorAll(".pose").forEach(function (el) {
    el.hidden = el.id !== "pose-" + pose;
  });
  var xy = anchorXY(m), mascot = document.getElementById("mascot");
  mascot.style.left = xy[0] + "px";
  mascot.style.top = xy[1] + "px";
  mascot.style.opacity = m.opacity;
  mascot.style.transform = "rotate(" + m.rotation + "deg) scale("
    + m.scale + ")";
  var win = document.getElementById("window");
  if (tracks.window) {
    var w = tracks.window, wxy = anchorXY(w);
    win.style.left = (wxy[0] - 150) + "px";
    win.style.top = (wxy[1] - 95) + "px";
    win.style.opacity = w.opacity;
    win.style.transform = "rotate(" + w.rotation + "deg) scale("
      + w.scale + ")";
  } else {
    win.style.left = "210px"; win.style.top = "110px";
    win.style.opacity = 1; win.style.transform = "none";
  }
  document.getElementById("clock").textContent =
    Math.round(choreo.durationMs * t) + " / " + choreo.durationMs
    + " ms";
  document.getElementById("status").textContent =
    choreo.id + " pose=" + pose + " anchor=" + m.anchor
    + " edge=" + choreo.edgePreference
    + (choreo.loop ? " loop" : "");
  var th = THOUGHTS[thoughtIx % THOUGHTS.length];
  document.getElementById("thought").textContent =
    th.en + " / " + th.et;
}
function tick(stamp) {
  if (!playing) { return; }
  var choreo = CHOREOS[animEl.value];
  var t = startT + (stamp - startStamp) / choreo.durationMs;
  if (t >= 1) {
    if (choreo.loop) { t = t % 1; startStamp = stamp; startT = t; }
    else { t = 1; playing = false;
           document.getElementById("play").textContent =
             "Play / Esita"; }
  }
  scrubEl.value = Math.round(t * 1000);
  render();
  if (playing) { requestAnimationFrame(tick); }
}
document.getElementById("play").addEventListener("click", function () {
  playing = !playing;
  this.textContent = playing ? "Pause / Paus" : "Play / Esita";
  if (playing) {
    if (scrubEl.value >= 1000) { scrubEl.value = 0; }
    startT = scrubEl.value / 1000;
    startStamp = performance.now();
    thoughtIx += 1;
    requestAnimationFrame(tick);
  }
});
animEl.addEventListener("change", render);
scrubEl.addEventListener("input", render);
document.getElementById("sunglasses")
  .addEventListener("change", render);
render();
</script>
</body>
</html>
""".replace("__OPTIONS__", options) \
        .replace("__POSES__", "\n".join(poses_html)) \
        .replace("__CHOREO_JSON__", choreo_json) \
        .replace("__THOUGHTS_JSON__", thoughts_json)


# ---------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------

def _resolve_choreo(assets, id_or_path):
    path = Path(id_or_path)
    if path.exists():
        return load_json(path)
    candidate = Path(assets) / "animations" / (id_or_path
                                               + ".choreo.json")
    if candidate.exists():
        return load_json(candidate)
    raise ValueError("no choreography %r (path or one of: %s)"
                     % (id_or_path, ", ".join(ANIMATIONS)))


def main(argv=None):
    ap = argparse.ArgumentParser(
        description="DJänk animation assets: validate/build/"
                    "preview/sample/edge/list "
                    "(animatsiooni tööriistad)")
    ap.add_argument("--root", type=Path, default=DEFAULT_ASSETS,
                    help="asset root (default: %(default)s)")
    sub = ap.add_subparsers(dest="command", required=True)

    p = sub.add_parser("validate", help="validate assets "
                       "(kontrolli)")
    p.add_argument("paths", nargs="*", type=Path,
                   help="files to validate; default: whole tree")

    p = sub.add_parser("build", help="build bundle + manifest "
                       "(ehita pakett)")
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--force", action="store_true")

    p = sub.add_parser("preview", help="self-contained HTML "
                       "preview (eelvaade)")
    p.add_argument("--out", type=Path, required=True)

    p = sub.add_parser("sample", help="sampled transforms at t "
                       "(näidis teisendused)")
    p.add_argument("animation", help="animation id or choreo path")
    p.add_argument("--t", type=float, required=True)

    p = sub.add_parser("edge", help="choose a free screen edge "
                       "(vali vaba ekraani serv)")
    p.add_argument("file", nargs="?", type=Path,
                   help="request JSON file; default: stdin")
    p.add_argument("--json", dest="json_text",
                   help="request as a JSON string")

    p = sub.add_parser("list", help="list poses/animations/thoughts "
                       "(loetle)")
    p.add_argument("--json", action="store_true")

    args = ap.parse_args(argv)
    try:
        if args.command == "validate":
            if args.paths:
                errs = []
                for path in args.paths:
                    if path.is_dir():
                        errs += validate_tree(path)
                    else:
                        errs += validate_path(path)
                count = len(args.paths)
            else:
                errs = validate_tree(args.root)
                count = len(asset_files(args.root))
            if errs:
                for err in errs:
                    print(err, file=sys.stderr)
                print("%d validation error(s)" % len(errs),
                      file=sys.stderr)
                return 1
            print("DJänk animation assets OK (%d file(s))" % count)
            return 0
        if args.command == "build":
            manifest = build_bundle(args.root, args.out,
                                    force=args.force)
            print("bundle written to %s (%d files + manifest.json)"
                  % (args.out, len(manifest["files"])))
            return 0
        if args.command == "preview":
            args.out.parent.mkdir(parents=True, exist_ok=True)
            args.out.write_text(render_preview(args.root),
                                encoding="utf-8")
            print("preview written to %s" % args.out)
            return 0
        if args.command == "sample":
            data = _resolve_choreo(args.root, args.animation)
            print(json.dumps(sample_choreo(data, args.t),
                             indent=2, sort_keys=True))
            return 0
        if args.command == "edge":
            if args.json_text:
                request = json.loads(args.json_text)
            elif args.file:
                request = load_json(args.file)
            else:
                request = json.loads(sys.stdin.read())
            print(json.dumps(choose_edge(request), indent=2,
                             sort_keys=True))
            return 0
        if args.command == "list":
            thoughts = load_json(args.root / "thoughts.json")
            info = {
                "poses": list(POSE_NAMES),
                "animations": [
                    {"id": anim,
                     "durationMs": load_json(
                         args.root / "animations"
                         / (anim + ".choreo.json"))["durationMs"]}
                    for anim in ANIMATIONS],
                "thoughts": [t["id"] for t in thoughts["thoughts"]],
                "anchors": list(ANCHORS),
                "easings": list(EASINGS),
            }
            if args.json:
                print(json.dumps(info, indent=2, sort_keys=True))
            else:
                print("poses: " + ", ".join(info["poses"]))
                for anim in info["animations"]:
                    print("animation: %s (%d ms)"
                          % (anim["id"], anim["durationMs"]))
                print("thoughts: " + ", ".join(info["thoughts"]))
                print("anchors: " + ", ".join(info["anchors"]))
                print("easings: " + ", ".join(info["easings"]))
            return 0
    except (OSError, ValueError) as exc:
        print("error: %s" % exc, file=sys.stderr)
        return 1 if args.command in ("validate", "edge", "sample") \
            else 2
    return 2


if __name__ == "__main__":
    sys.exit(main())
