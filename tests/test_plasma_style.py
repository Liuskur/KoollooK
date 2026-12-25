#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""KoollooK Plasma Style: palette consistency, variants, contrast."""
import json
import re
import subprocess
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent


class PlasmaStyleTest(unittest.TestCase):
    def test_palette_checker_clean(self):
        out = subprocess.run(
            [sys.executable, str(HERE / "scripts/check-palette.py"),
             str(HERE)], capture_output=True, text=True)
        self.assertEqual(out.returncode, 0, out.stdout + out.stderr)

    def test_style_variants_official_shape(self):
        for name in ("Koollook", "KoollookEesti", "KoollookLiwi"):
            base = HERE / "theme/plasma/desktoptheme" / name
            meta = json.loads((base / "metadata.json").read_text())
            self.assertEqual(meta["KPackageStructure"], "Plasma/Theme")
            self.assertEqual(meta["KPlugin"]["Id"], name)
            self.assertTrue((base / "plasmarc").exists())

    def test_palette_tokens_cover_variants(self):
        palette = json.loads(
            (HERE / "shared/appearance/palette.json").read_text())
        for name in ("Koollook", "KoollookLight",
                     "KoollookEesti", "KoollookLiwi"):
            self.assertIn(name, palette["variants"])
            self.assertTrue(palette["variants"][name]["accent"])

    def test_builtin_accent_is_griffin_teal(self):
        palette = json.loads(
            (HERE / "shared/appearance/palette.json").read_text())
        self.assertEqual(palette["griffinTeal"], "#00d3b8")
        dark = palette["variants"]["Koollook"]
        self.assertEqual(dark["accent"], "#00d3b8")
        # Dark selection gold/dark-teal/elephant-inactive (Rait);
        # hover/accent stays griffin-teal, light selection teal.
        self.assertEqual(palette["selectionBackground"], "#e8be74")
        self.assertEqual(palette["selectionText"], "#154640")
        self.assertEqual(palette["selectionInactiveText"], "#e7bf7e")
        self.assertEqual(palette["inactiveText"], "#808590")
        self.assertEqual(dark["selectionBackground"], "#e8be74")
        self.assertEqual(dark["selectionForeground"], "#154640")
        self.assertEqual(dark["selectionInactiveForeground"], "#e7bf7e")
        # Elephant yellow = dark-theme white substitute: foreground
        # text, symbolic icons, trash. Teal = selection/hover only.
        self.assertEqual(palette["elephantYellow"], "#e7bf7e")
        self.assertEqual(palette["tooltipYellow"], "#cfa14e")
        for token in ("complementaryForeground", "wmActiveForeground",
                      "tooltipForeground"):
            self.assertEqual(dark[token], "#e7bf7e", token)
        self.assertEqual(palette["windowText"], "#fffad4")
        self.assertEqual(palette["windowBackground"], "#1d1d27")
        self.assertEqual(palette["buttonBackground"], "#16162e")
        self.assertEqual(dark["windowBackground"], "#1d1d27")
        self.assertEqual(dark["buttonBackground"], "#16162e")
        self.assertEqual(palette["buttonText"], "#fcfcbe")
        self.assertEqual(palette["tooltipText"], "#e7bf7e")
        self.assertEqual(palette["tooltipBackground"], "#353945")
        self.assertEqual(dark["tooltipBackground"], "#353945")
        self.assertEqual(palette["viewText"], "#efebe3")
        self.assertEqual(dark["windowForeground"], "#fffad4")
        self.assertEqual(dark["buttonForeground"], "#fcfcbe")
        self.assertEqual(dark["viewForeground"], "#efebe3")
        self.assertEqual(
            palette["variants"]["KoollookLight"]
            ["complementaryForeground"], "#e7bf7e")
        self.assertEqual(
            palette["variants"]["KoollookLight"]
            ["selectionBackground"], "#00d3b8")
        scheme = (HERE / "theme/color-schemes/Koollook.colors").read_text()
        self.assertIn("ForegroundNormal=231,191,126", scheme)  # elephant/tooltip
        self.assertIn("ForegroundNormal=255,250,212", scheme)  # window text
        self.assertIn("ForegroundNormal=252,252,190", scheme)  # button text
        self.assertIn("ForegroundNormal=239,235,227", scheme)  # view text
        self.assertIn("BackgroundNormal=29,29,39", scheme)  # window bg
        self.assertIn("BackgroundNormal=22,22,46", scheme)  # button bg
        self.assertIn("BackgroundNormal=232,190,116", scheme)  # selection bg
        self.assertIn("ForegroundNormal=21,70,64", scheme)  # selection text
        self.assertIn("ForegroundInactive=231,191,126", scheme)  # sel. inactive
        self.assertEqual(scheme.count("ForegroundInactive=128,133,144"), 7)
        self.assertIn("DecorationHover=0,211,184", scheme)
        defaults = (HERE / "theme/look-and-feel/org.koollook.desktop"
                    "/contents/defaults").read_text()
        self.assertIn("AccentColor=0,211,184", defaults)
        installer = (HERE / "theme/install.sh").read_text()
        self.assertIn('AccentColor "0,211,184"', installer)
        self.assertIn("griffin-teal accent #00d3b8", installer)
        self.assertNotIn("elephant-bone accent", installer)


class UpdateScriptTest(unittest.TestCase):
    def test_update_contract(self):
        s = (HERE / "update.sh").read_text()
        for needle in ("git diff --quiet",
                       'git pull --ff-only origin "$BRANCH"',
                       "git branch --show-current", "BRANCH=main",
                       "bash scripts/install.sh", "--restart",
                       "git@github.com:Liuskur/KoollooK.git"):
            self.assertIn(needle, s)
        # Plain pull follows branch upstream (Queen: origin2); forbid it
        # in every shell script, updates pull from origin explicitly.
        for script in HERE.rglob("*.sh"):
            for line in script.read_text(errors="ignore").splitlines():
                if re.match(r"\s*git pull\b", line):
                    self.assertIn("git pull --ff-only origin", line,
                                  f"{script}: {line}")


if __name__ == "__main__":
    unittest.main(verbosity=2)
