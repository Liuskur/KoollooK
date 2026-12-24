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
