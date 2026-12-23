#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""Konsole colour-scheme format + WCAG contrast checks (stdlib only).

Validates theme/konsole/*.colorscheme: every section Konsole reads is
present, every Color= line is an R,G,B triple in range, and text
colours meet WCAG AA contrast (4.5:1) against the scheme background.

Two colours cannot meet AA by construction and are checked against a
lower "still distinguishable" floor instead: ANSI black (Color0) on a
dark background and ANSI white (Color7) on a light background. Making
either pass AA would turn it into a mid-grey and break the meaning
programs assign to black/white (e.g. black backgrounds, white text on
coloured blocks). Their intense variants must still clear AA where
the intense form is the one used for emphasised text on the opposite
kind of background; see EXCEPTIONS below.

Run as a test suite:  python3 -m unittest tests.test_konsole_schemes
Or print the contrast table:  python3 tests/test_konsole_schemes.py --report
"""
import configparser
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCHEME_DIR = ROOT / "theme" / "konsole"

AA = 4.5            # WCAG AA for normal text
DISTINGUISHABLE = 2.5  # floor for the inherent black/white exceptions

REQUIRED_SECTIONS = (
    ["Background", "BackgroundFaint", "BackgroundIntense",
     "Foreground", "ForegroundFaint", "ForegroundIntense"]
    + ["Color%d%s" % (i, suffix)
       for i in range(8) for suffix in ("", "Faint", "Intense")]
    + ["General"]
)

# (scheme file, section) pairs allowed below AA, with the reason.
# Everything not listed here must reach AA against Background.
EXCEPTIONS = {
    ("KoollookEesti.colorscheme", "Color0"):
        "ANSI black on blue-black background",
    ("KoollookEesti.colorscheme", "Color0Faint"):
        "faint ANSI black on blue-black background",
    ("KoollookLiwi.colorscheme", "Color7"):
        "ANSI white on white field",
    ("KoollookLiwi.colorscheme", "Color7Faint"):
        "faint ANSI white on white field",
}


def parse_scheme(path):
    parser = configparser.ConfigParser()
    parser.optionxform = str
    parser.read(path)
    return parser


def rgb(value):
    parts = value.split(",")
    if len(parts) != 3:
        raise ValueError("not an R,G,B triple: %r" % value)
    triple = tuple(int(p) for p in parts)
    if any(c < 0 or c > 255 for c in triple):
        raise ValueError("channel out of range: %r" % value)
    return triple


def luminance(color):
    def channel(c):
        c /= 255
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (channel(c) for c in color)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    la, lb = luminance(a), luminance(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def scheme_files():
    return sorted(SCHEME_DIR.glob("*.colorscheme"))


def contrast_rows(path):
    """(section, hex, ratio, verdict) for every text colour vs Background.

    Also covers a [Selection] section (Foreground on Background) if a
    scheme ever defines one; current schemes do not, because Konsole
    takes selection colours from the profile/KDE colour scheme.
    """
    scheme = parse_scheme(path)
    background = rgb(scheme["Background"]["Color"])
    rows = []
    text_sections = [s for s in REQUIRED_SECTIONS
                     if s.startswith(("Foreground", "Color"))]
    for section in text_sections:
        color = rgb(scheme[section]["Color"])
        ratio = contrast(color, background)
        if ratio >= AA:
            verdict = "AA"
        elif (path.name, section) in EXCEPTIONS \
                and ratio >= DISTINGUISHABLE:
            verdict = "exception: " + EXCEPTIONS[(path.name, section)]
        else:
            verdict = "FAIL"
        rows.append((section, "#%02x%02x%02x" % color, ratio, verdict))
    if scheme.has_section("Selection"):
        fg = rgb(scheme["Selection"]["Foreground"])
        bg = rgb(scheme["Selection"]["Background"])
        ratio = contrast(fg, bg)
        rows.append(("Selection", "#%02x%02x%02x on #%02x%02x%02x"
                     % (fg + bg), ratio, "AA" if ratio >= AA else "FAIL"))
    return rows


class KonsoleSchemeTest(unittest.TestCase):
    def test_schemes_exist(self):
        names = [p.name for p in scheme_files()]
        self.assertIn("KoollookEesti.colorscheme", names)
        self.assertIn("KoollookLiwi.colorscheme", names)

    def test_format(self):
        for path in scheme_files():
            with self.subTest(scheme=path.name):
                scheme = parse_scheme(path)
                for section in REQUIRED_SECTIONS:
                    self.assertTrue(scheme.has_section(section),
                                    "%s missing [%s]" % (path.name, section))
                    if section != "General":
                        rgb(scheme[section]["Color"])  # raises if malformed
                self.assertTrue(scheme["General"].get("Description"),
                                "%s missing General/Description" % path.name)
                opacity = float(scheme["General"].get("Opacity", "1"))
                self.assertTrue(0 < opacity <= 1,
                                "%s Opacity out of range" % path.name)
                # A wallpaper would fight text contrast; schemes ship none.
                self.assertNotIn("Wallpaper", scheme["General"])

    def test_contrast(self):
        for path in scheme_files():
            for section, hexs, ratio, verdict in contrast_rows(path):
                with self.subTest(scheme=path.name, section=section):
                    self.assertNotEqual(
                        verdict, "FAIL",
                        "%s %s %s contrast %.2f < %.1f"
                        % (path.name, section, hexs, ratio, AA))

    def test_license_sidecars(self):
        for path in scheme_files():
            sidecar = path.with_name(path.name + ".license")
            self.assertTrue(sidecar.exists(), "missing %s" % sidecar)
            text = sidecar.read_text()
            self.assertIn("SPDX-FileCopyrightText:", text)
            self.assertIn("SPDX-License-Identifier: MIT", text)


def report():
    for path in scheme_files():
        scheme = parse_scheme(path)
        bg = rgb(scheme["Background"]["Color"])
        print("## %s (background #%02x%02x%02x)" % ((path.name,) + bg))
        print("| Section | Colour | Contrast vs background | Verdict |")
        print("|---|---|---|---|")
        for section, hexs, ratio, verdict in contrast_rows(path):
            print("| %s | %s | %.2f:1 | %s |"
                  % (section, hexs, ratio, verdict))
        print()


if __name__ == "__main__":
    if "--report" in sys.argv:
        report()
    else:
        unittest.main()
