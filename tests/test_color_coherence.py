# SPDX-License-Identifier: MIT
"""Color coherence (Rait, 2026-12-24): one role system all widgets.

Elephant yellow #e7bf7e = dark-theme white substitute (foreground
text, symbolic icons, titles). Griffin-teal #00d3b8 = hover / accent
only (light selection too); dark selection gold #e8be74 with
dark-teal text #154640, elephant inactive text. Tooltip text = darker yellow #cfa14e.

Allowlist (justified): light-mode solid/glass backgrounds in
KoollookColors (white is the light surface, not a foreground),
semantic category/astronomy/weather/action colors, artwork.
"""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent

FORBIDDEN = [
    (re.compile(r'"#f4f1e8"', re.I), "off-white foreground, use elephant #e7bf7e"),
    (re.compile(r'Qt\.rgba\(\s*1\s*,\s*1\s*,\s*1\s*,'), "white rgba, use elephant/teal rgba"),
    (re.compile(r'"white"'), "named white foreground, use elephant #e7bf7e"),
]

# (file suffix, line substring) pairs where white is a light surface.
ALLOWLIST = [
    ("shared/glass/KoollookColors.qml", "solidBackground"),
    ("shared/glass/KoollookColors.qml", "isLight) return"),
]


def qml_files():
    for base in ("plasmoids", "shared/glass", "shared/timekeeping"):
        yield from sorted((ROOT / base).rglob("*.qml"))


class ColorCoherenceTest(unittest.TestCase):
    def test_no_white_foreground(self):
        bad = []
        for path in qml_files():
            rel = str(path.relative_to(ROOT))
            if "/org/koollook/" in rel:  # vendored copies, synced from shared
                continue
            for n, line in enumerate(path.read_text().splitlines(), 1):
                if "#ffffff" in line.lower() and not any(
                        rel.endswith(f) and s in line for f, s in ALLOWLIST):
                    bad.append(f"{rel}:{n}: white #ffffff: {line.strip()}")
                for rx, why in FORBIDDEN:
                    if rx.search(line):
                        bad.append(f"{rel}:{n}: {why}: {line.strip()}")
        self.assertEqual([], bad)

    def test_role_tokens(self):
        colors = (ROOT / "shared/glass/KoollookColors.qml").read_text()
        self.assertIn('griffinTeal: "#00d3b8"', colors)
        self.assertIn('elephantYellow: koollookGold', colors)
        self.assertIn('koollookGold: "#e7bf7e"', colors)
        self.assertIn('tooltipYellow: "#cfa14e"', colors)
        self.assertIn('selectionColor: isLight ? griffinTeal : "#e8be74"', colors)
        self.assertIn('selectionTextColor: isLight ? "#081b19" : "#154640"', colors)
        self.assertIn("selectionInactiveTextColor: elephantYellow", colors)
        self.assertIn("hoverColor: Qt.rgba(griffinTeal", colors)
        self.assertIn("cardBackground:", colors)
        self.assertIn("elephantYellow", colors.split("cardBackground:")[1].splitlines()[0])

    def test_timeboard_foreground_elephant(self):
        for rel in ("shared/timekeeping/TimeBoard.qml",
                    "plasmoids/com.koollook.hora/contents/ui/TimeBoard.qml",
                    "plasmoids/com.koollook.muhurta/contents/ui/TimeBoard.qml"):
            self.assertIn('foreground: "#e7bf7e"', (ROOT / rel).read_text(), rel)


if __name__ == "__main__":
    unittest.main()
