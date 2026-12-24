#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""Generate the DJänk placeholder pose SVGs deterministically.

The artwork is an original, deliberately simple vector rabbit drawn
from primitives (ears, headphones, carrot, arm poses). It is
placeholder-derived art: good enough to build and test the animation
pipeline, and meant to be replaced or refined by hand in Inkscape
(`inkscape poses/<pose>.svg`). Every pose keeps the same named groups
(ears/head/face/headphones/body/arm-left/arm-right/carrot) so a
replacement drawing can keep the ids the tooling and editors expect.

Usage (exec bits do not survive snapshot pushes, invoke via python3):
    python3 scripts/generate-djank-poses.py [--out DIR] [--check]

--check writes nothing and exits 1 if any file on disk differs from
what this generator would produce. Stdlib only, no randomness, no
timestamps: same input, byte-identical output.
"""
import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUT = ROOT / "shared" / "djank-animation" / "poses"

POSES = ("peek", "grab", "drag", "wave", "deliver", "think",
         "idle", "sleep")

# Palette: KoollooK Eesti blue headphones, carrot orange, soft fur.
FUR = "#F7F3EA"
FUR_SHADE = "#E9DFCE"
OUTLINE = "#2B2B33"
PINK = "#F2A7BB"
CHEEK = "#F6C6CF"
BLUE = "#0072CE"
BLUE_DARK = "#005A9E"
CARROT = "#F07D1A"
CARROT_DARK = "#D96A0E"
LEAF = "#2E9E4F"
DARK = "#23232B"

# Per-pose parameters. Arm paths are thick stroked curves from the
# shoulder to the paw; paw is the (x, y) of the paw circle.
# eyes: open | happy | closed | side | up ; mouth: smile | open | small
POSE_PARAMS = {
    "peek": dict(
        head_dy=34, ear_tilt=-6, body_tilt=0, eyes="side",
        mouth="small", carrot=None,
        arm_left=("M84 196 Q64 214 58 232", (58, 234)),
        arm_right=("M172 196 Q192 214 198 232", (198, 234)),
        extra="peek-edge"),
    "grab": dict(
        head_dy=6, ear_tilt=4, body_tilt=0, eyes="up",
        mouth="open", carrot=None,
        arm_left=("M86 178 Q66 140 62 104", (62, 100)),
        arm_right=("M170 178 Q190 140 194 104", (194, 100)),
        extra="grip-lines"),
    "drag": dict(
        head_dy=10, ear_tilt=14, body_tilt=-9, eyes="up",
        mouth="open", carrot=None,
        arm_left=("M88 180 Q70 138 74 102", (74, 98)),
        arm_right=("M168 180 Q188 140 190 104", (190, 100)),
        extra="drag-lines"),
    "wave": dict(
        head_dy=0, ear_tilt=-4, body_tilt=3, eyes="happy",
        mouth="smile", carrot=(196, 196, 24),
        arm_left=("M86 182 Q66 200 60 220", (60, 222)),
        arm_right=("M170 176 Q198 150 204 112", (205, 108)),
        extra="wave-lines"),
    "deliver": dict(
        head_dy=2, ear_tilt=0, body_tilt=0, eyes="happy",
        mouth="smile", carrot=None,
        arm_left=("M88 184 Q104 202 118 206", (120, 207)),
        arm_right=("M168 184 Q152 202 138 206", (136, 207)),
        extra="envelope"),
    "think": dict(
        head_dy=4, ear_tilt=-10, body_tilt=-3, eyes="side",
        mouth="small", carrot=(62, 204, -20),
        arm_left=("M86 182 Q70 204 76 224", (77, 226)),
        arm_right=("M168 182 Q168 158 148 146", (146, 144)),
        extra="thought-bubbles"),
    "idle": dict(
        head_dy=0, ear_tilt=0, body_tilt=0, eyes="open",
        mouth="smile", carrot=(128, 208, 0),
        arm_left=("M86 182 Q100 202 114 208", (116, 209)),
        arm_right=("M170 182 Q156 202 142 208", (140, 209)),
        extra=""),
    "sleep": dict(
        head_dy=12, ear_tilt=18, body_tilt=6, eyes="closed",
        mouth="small", carrot=(196, 210, 40),
        arm_left=("M86 188 Q72 206 78 224", (79, 226)),
        arm_right=("M170 188 Q184 206 178 224", (177, 226)),
        extra="sleep-z"),
}


def _eyes(style, cy):
    """Eye shapes centred on x=104/152 at height cy."""
    if style == "closed":
        return ('<path d="M92 %d Q104 %d 116 %d" fill="none" '
                'stroke="%s" stroke-width="5" stroke-linecap="round"/>'
                '<path d="M140 %d Q152 %d 164 %d" fill="none" '
                'stroke="%s" stroke-width="5" stroke-linecap="round"/>'
                % (cy, cy + 8, cy, OUTLINE, cy, cy + 8, cy, OUTLINE))
    if style == "happy":
        return ('<path d="M92 %d Q104 %d 116 %d" fill="none" '
                'stroke="%s" stroke-width="5" stroke-linecap="round"/>'
                '<path d="M140 %d Q152 %d 164 %d" fill="none" '
                'stroke="%s" stroke-width="5" stroke-linecap="round"/>'
                % (cy + 4, cy - 8, cy + 4, OUTLINE,
                   cy + 4, cy - 8, cy + 4, OUTLINE))
    dx = {"side": 5, "up": 0}.get(style, 0)
    dy = -4 if style == "up" else 0
    return ('<circle cx="%d" cy="%d" r="7" fill="%s"/>'
            '<circle cx="%d" cy="%d" r="7" fill="%s"/>'
            '<circle cx="%d" cy="%d" r="2.4" fill="#FFFFFF"/>'
            '<circle cx="%d" cy="%d" r="2.4" fill="#FFFFFF"/>'
            % (104 + dx, cy + dy, DARK, 152 + dx, cy + dy, DARK,
               106 + dx, cy + dy - 2, 154 + dx, cy + dy - 2))


def _mouth(style, cy):
    if style == "open":
        return ('<ellipse cx="128" cy="%d" rx="9" ry="11" fill="%s"/>'
                '<ellipse cx="128" cy="%d" rx="5" ry="4" fill="%s"/>'
                % (cy, DARK, cy + 5, PINK))
    if style == "small":
        return ('<path d="M121 %d Q128 %d 135 %d" fill="none" '
                'stroke="%s" stroke-width="4" stroke-linecap="round"/>'
                % (cy, cy + 5, cy, OUTLINE))
    return ('<path d="M114 %d Q128 %d 142 %d" fill="none" '
            'stroke="%s" stroke-width="4.5" stroke-linecap="round"/>'
            % (cy - 2, cy + 10, cy - 2, OUTLINE))


def _carrot(x, y, rot):
    return (
        '<g id="carrot" inkscape:label="carrot" '
        'transform="translate(%d %d) rotate(%d)">'
        '<path d="M0 -34 Q-4 -52 -14 -60 M0 -34 Q0 -54 4 -64 '
        'M0 -34 Q6 -50 16 -56" fill="none" stroke="%s" '
        'stroke-width="6" stroke-linecap="round"/>'
        '<path d="M-15 -32 L15 -32 Q12 6 0 34 Q-12 6 -15 -32 Z" '
        'fill="%s" stroke="%s" stroke-width="4" stroke-linejoin="round"/>'
        '<path d="M-9 -14 L3 -14 M-6 2 L7 2" stroke="%s" '
        'stroke-width="4" stroke-linecap="round"/>'
        '</g>' % (x, y, rot, LEAF, CARROT, OUTLINE, CARROT_DARK))


def _extra(kind):
    if kind == "envelope":
        return ('<g id="envelope" inkscape:label="envelope">'
                '<rect x="88" y="176" width="80" height="54" rx="7" '
                'fill="#FFFFFF" stroke="%s" stroke-width="4"/>'
                '<path d="M90 182 L128 210 L166 182" fill="none" '
                'stroke="%s" stroke-width="4" stroke-linejoin="round"/>'
                '<circle cx="128" cy="206" r="7" fill="%s"/>'
                '</g>' % (OUTLINE, BLUE, CARROT))
    if kind == "thought-bubbles":
        return ('<g id="thought-bubbles" inkscape:label="thought bubbles" '
                'fill="#FFFFFF" stroke="%s" stroke-width="3.5">'
                '<circle cx="196" cy="86" r="8"/>'
                '<circle cx="214" cy="62" r="13"/>'
                '<ellipse cx="222" cy="34" rx="26" ry="18"/>'
                '</g>'
                '<path d="M212 34 Q222 22 232 34" fill="none" '
                'stroke="%s" stroke-width="4" stroke-linecap="round"/>'
                % (OUTLINE, BLUE))
    if kind == "sleep-z":
        return ('<g id="sleep-z" inkscape:label="sleep Z" '
                'font-family="sans-serif" font-weight="bold" '
                'fill="%s">'
                '<text x="186" y="78" font-size="26">Z</text>'
                '<text x="208" y="52" font-size="36">Z</text>'
                '<text x="196" y="104" font-size="18">Z</text>'
                '</g>' % BLUE_DARK)
    if kind == "wave-lines":
        return ('<g id="wave-lines" inkscape:label="wave lines" '
                'fill="none" stroke="%s" stroke-width="5" '
                'stroke-linecap="round">'
                '<path d="M222 84 Q234 104 228 128"/>'
                '<path d="M236 70 Q254 100 244 136"/>'
                '</g>' % BLUE)
    if kind == "grip-lines":
        return ('<g id="grip-lines" inkscape:label="grip lines" '
                'stroke="%s" stroke-width="5" stroke-linecap="round">'
                '<path d="M44 78 L56 92 M212 78 L200 92"/>'
                '</g>' % CARROT)
    if kind == "drag-lines":
        return ('<g id="drag-lines" inkscape:label="drag lines" '
                'stroke="%s" stroke-width="5" stroke-linecap="round">'
                '<path d="M30 150 L58 150 M24 182 L56 182 '
                'M198 150 L226 150 M200 182 L232 182"/>'
                '</g>' % BLUE)
    if kind == "peek-edge":
        return ('<g id="peek-edge" inkscape:label="peek edge">'
                '<rect x="16" y="238" width="224" height="10" rx="5" '
                'fill="%s"/></g>' % BLUE)
    return ""


def _sunglasses(cy):
    return ('<g id="sunglasses" inkscape:label="sunglasses">'
            '<path d="M66 %d L82 %d M190 %d L174 %d" stroke="%s" '
            'stroke-width="7" stroke-linecap="round"/>'
            '<rect x="80" y="%d" width="46" height="34" rx="12" '
            'fill="%s"/>'
            '<rect x="130" y="%d" width="46" height="34" rx="12" '
            'fill="%s"/>'
            '<path d="M126 %d Q128 %d 130 %d" fill="none" stroke="%s" '
            'stroke-width="7" stroke-linecap="round"/>'
            '<path d="M90 %d L106 %d M140 %d L156 %d" stroke="#FFFFFF" '
            'stroke-width="5" stroke-linecap="round" opacity="0.55"/>'
            '</g>'
            % (cy - 8, cy - 4, cy - 8, cy - 4, DARK,
               cy - 16, DARK, cy - 16, DARK,
               cy - 8, cy - 13, cy - 8, DARK,
               cy + 8, cy - 8, cy + 8, cy - 8))


def render_pose(pose, sunglasses=False):
    """Return the SVG text for one pose (deterministic)."""
    p = POSE_PARAMS[pose]
    name = pose + ("-sunglasses" if sunglasses else "")
    head_cy = 118 + p["head_dy"]
    eye_cy = head_cy - 4
    ear_top = head_cy - 104
    tilt = p["body_tilt"]
    arm_l, paw_l = p["arm_left"]
    arm_r, paw_r = p["arm_right"]
    # Shift arm geometry with the head for low poses (peek/sleep) so
    # paws stay attached to the body instead of floating.
    arm_dy = p["head_dy"] // 2
    parts = []
    parts.append('<?xml version="1.0" encoding="UTF-8"?>')
    parts.append('<!-- SPDX-License-Identifier: MIT -->')
    parts.append('<!-- Copyright (c) 2026 Rait Liiv -->')
    parts.append(
        '<!-- DJänk placeholder pose "%s": original primitive-drawn '
        'vector art generated by scripts/generate-djank-poses.py. '
        'Replace or refine in Inkscape; keep the group ids. -->' % name)
    parts.append(
        '<svg xmlns="http://www.w3.org/2000/svg" '
        'xmlns:inkscape="http://www.inkscape.org/namespaces/inkscape" '
        'viewBox="0 0 256 256" width="256" height="256" '
        'role="img" aria-label="DJänk %s">' % name)
    parts.append('<title>DJänk %s</title>' % name)
    parts.append(
        '<desc>Placeholder-derived original vector rabbit (ears, '
        'headphones, carrot where apt). Editable in Inkscape; named '
        'groups: ears, head, face, headphones, body, arm-left, '
        'arm-right, carrot%s.</desc>'
        % (", sunglasses" if sunglasses else ""))
    parts.append('<g id="djank-%s" inkscape:label="DJänk %s" '
                 'transform="rotate(%d 128 160)">' % (name, name, tilt))
    # Ears (behind head), tilted per pose.
    parts.append(
        '<g id="ears" inkscape:label="ears">'
        '<g transform="rotate(%d 96 %d)">'
        '<ellipse cx="96" cy="%d" rx="21" ry="56" fill="%s" '
        'stroke="%s" stroke-width="4.5"/>'
        '<ellipse cx="96" cy="%d" rx="10" ry="38" fill="%s"/>'
        '</g>'
        '<g transform="rotate(%d 160 %d)">'
        '<ellipse cx="160" cy="%d" rx="21" ry="56" fill="%s" '
        'stroke="%s" stroke-width="4.5"/>'
        '<ellipse cx="160" cy="%d" rx="10" ry="38" fill="%s"/>'
        '</g></g>'
        % (-8 + p["ear_tilt"], head_cy - 40, ear_top + 52, FUR,
           OUTLINE, ear_top + 56, PINK,
           8 + p["ear_tilt"], head_cy - 40, ear_top + 52, FUR,
           OUTLINE, ear_top + 56, PINK))
    # Body + feet.
    parts.append(
        '<g id="body" inkscape:label="body">'
        '<ellipse cx="128" cy="%d" rx="56" ry="46" fill="%s" '
        'stroke="%s" stroke-width="4.5"/>'
        '<ellipse cx="128" cy="%d" rx="34" ry="30" fill="#FFFFFF"/>'
        '<ellipse cx="92" cy="240" rx="22" ry="10" fill="%s" '
        'stroke="%s" stroke-width="4"/>'
        '<ellipse cx="164" cy="240" rx="22" ry="10" fill="%s" '
        'stroke="%s" stroke-width="4"/>'
        '</g>'
        % (196 + arm_dy, FUR, OUTLINE, 202 + arm_dy,
           FUR_SHADE, OUTLINE, FUR_SHADE, OUTLINE))
    # Head.
    parts.append(
        '<g id="head" inkscape:label="head">'
        '<ellipse cx="128" cy="%d" rx="64" ry="56" fill="%s" '
        'stroke="%s" stroke-width="4.5"/>'
        '<ellipse cx="84" cy="%d" rx="13" ry="8" fill="%s"/>'
        '<ellipse cx="172" cy="%d" rx="13" ry="8" fill="%s"/>'
        '</g>'
        % (head_cy, FUR, OUTLINE, head_cy + 18, CHEEK,
           head_cy + 18, CHEEK))
    # Face: eyes (hidden under sunglasses), nose, mouth, teeth.
    face = ['<g id="face" inkscape:label="face">']
    if not sunglasses:
        face.append(_eyes(p["eyes"], eye_cy))
    face.append(
        '<path d="M120 %d Q128 %d 136 %d Q128 %d 120 %d Z" fill="%s"/>'
        % (head_cy + 10, head_cy + 4, head_cy + 10, head_cy + 18,
           head_cy + 10, PINK))
    face.append(_mouth(p["mouth"], head_cy + 24))
    if p["mouth"] == "smile":
        face.append(
            '<rect x="121" y="%d" width="14" height="12" rx="3" '
            'fill="#FFFFFF" stroke="%s" stroke-width="3"/>'
            '<path d="M128 %d L128 %d" stroke="%s" stroke-width="2.5"/>'
            % (head_cy + 30, OUTLINE, head_cy + 30, head_cy + 42,
               OUTLINE))
    face.append('</g>')
    parts.append("".join(face))
    if sunglasses:
        parts.append(_sunglasses(eye_cy))
    # Headphones: band over the head, cups at the sides.
    parts.append(
        '<g id="headphones" inkscape:label="headphones">'
        '<path d="M64 %d Q128 %d 192 %d" fill="none" stroke="%s" '
        'stroke-width="13" stroke-linecap="round"/>'
        '<rect x="48" y="%d" width="30" height="48" rx="14" '
        'fill="%s" stroke="%s" stroke-width="4"/>'
        '<rect x="178" y="%d" width="30" height="48" rx="14" '
        'fill="%s" stroke="%s" stroke-width="4"/>'
        '<circle cx="63" cy="%d" r="7" fill="%s"/>'
        '<circle cx="193" cy="%d" r="7" fill="%s"/>'
        '</g>'
        % (head_cy - 6, head_cy - 84, head_cy - 6, BLUE_DARK,
           head_cy - 24, BLUE, OUTLINE,
           head_cy - 24, BLUE, OUTLINE,
           head_cy, CARROT, head_cy, CARROT))
    # Arms over the body; carrot/envelope/extras over the arms.
    parts.append(
        '<g id="arm-left" inkscape:label="arm left" '
        'transform="translate(0 %d)">'
        '<path d="%s" fill="none" stroke="%s" stroke-width="17" '
        'stroke-linecap="round"/>'
        '<path d="%s" fill="none" stroke="%s" stroke-width="10" '
        'stroke-linecap="round"/>'
        '<circle cx="%d" cy="%d" r="13" fill="%s" stroke="%s" '
        'stroke-width="4"/></g>'
        % (arm_dy, arm_l, OUTLINE, arm_l, FUR,
           paw_l[0], paw_l[1], FUR, OUTLINE))
    parts.append(
        '<g id="arm-right" inkscape:label="arm right" '
        'transform="translate(0 %d)">'
        '<path d="%s" fill="none" stroke="%s" stroke-width="17" '
        'stroke-linecap="round"/>'
        '<path d="%s" fill="none" stroke="%s" stroke-width="10" '
        'stroke-linecap="round"/>'
        '<circle cx="%d" cy="%d" r="13" fill="%s" stroke="%s" '
        'stroke-width="4"/></g>'
        % (arm_dy, arm_r, OUTLINE, arm_r, FUR,
           paw_r[0], paw_r[1], FUR, OUTLINE))
    if p["carrot"]:
        parts.append(_carrot(*p["carrot"]))
    extra = _extra(p["extra"])
    if extra:
        parts.append(extra)
    parts.append('</g>')
    parts.append('</svg>')
    return "\n".join(parts) + "\n"


def all_poses():
    """{filename: svg_text} for every pose and sunglasses variant."""
    out = {}
    for pose in POSES:
        out[pose + ".svg"] = render_pose(pose, sunglasses=False)
        out[pose + "-sunglasses.svg"] = render_pose(pose,
                                                    sunglasses=True)
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(
        description="Generate DJänk placeholder pose SVGs / "
                    "DJänki asendite SVG [Scalable Vector Graphics] "
                    "failide genereerimine")
    ap.add_argument("--out", type=Path, default=DEFAULT_OUT,
                    help="output directory (default: %(default)s)")
    ap.add_argument("--check", action="store_true",
                    help="write nothing; fail if files differ")
    args = ap.parse_args(argv)
    poses = all_poses()
    if args.check:
        bad = []
        for name, text in sorted(poses.items()):
            path = args.out / name
            if not path.exists() or \
                    path.read_text(encoding="utf-8") != text:
                bad.append(name)
        if bad:
            print("pose SVGs differ from generator: %s"
                  % ", ".join(bad), file=sys.stderr)
            return 1
        print("pose SVGs OK (%d files)" % len(poses))
        return 0
    args.out.mkdir(parents=True, exist_ok=True)
    for name, text in sorted(poses.items()):
        (args.out / name).write_text(text, encoding="utf-8")
    print("wrote %d pose SVGs to %s" % (len(poses), args.out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
