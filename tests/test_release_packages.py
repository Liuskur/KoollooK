#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Release-package contracts: every installable unit has store-ready
metadata EN+ET and a separate package in scripts/package.sh."""
import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
UNITS = (sorted(ROOT.glob("plasmoids/*/metadata.json")) +
         sorted(ROOT.glob("theme/plasma/desktoptheme/*/metadata.json")) +
         sorted(ROOT.glob("theme/look-and-feel/*/metadata.json")) +
         [ROOT / "theme/window-decoration/Koollook/metadata.json",
          ROOT / "theme/window-decoration/KoollookDotted/metadata.json"])


class ReleasePackagesTest(unittest.TestCase):
    def test_metadata_store_ready_en_et(self):
        self.assertGreaterEqual(len(UNITS), 16)
        for path in UNITS:
            d = json.loads(path.read_text())
            k = d.get("KPlugin", {})
            for field in ("Id", "Name", "Name[et]", "Description",
                          "Description[et]", "Version", "License",
                          "Website", "Category"):
                self.assertTrue(k.get(field), "%s missing %s" % (path, field))
            self.assertTrue(k.get("Authors"), path)

    def test_plasmoid_et_po_complete(self):
        for meta in ROOT.glob("plasmoids/*/metadata.json"):
            pid = json.loads(meta.read_text())["KPlugin"]["Id"]
            po = (meta.parent / "contents/locale/et/LC_MESSAGES" /
                  ("plasma_applet_%s.po" % pid))
            self.assertTrue(po.exists(), po)
            self.assertNotIn('msgstr ""\n\n', po.read_text())

    def test_package_sh_separate_units_no_suite_default(self):
        s = (ROOT / "scripts/package.sh").read_text()
        for slug in ("koollook-plasma-style", "koollook-plasma-style-eesti",
                     "koollook-plasma-style-liwi", "koollook-look-and-feel",
                     "koollook-window-decoration", "koollook-icons",
                     "koollook-color-", "koollook-wallpaper-",
                     "koollook-djank-effect", "koollook-djank-animation",
                     "com.koollook.djankassistant"):
            self.assertIn(slug, s)
        self.assertIn('KOOLLOOK_SUITE:-0', s)
        self.assertIn("SHA256SUMS", s)


if __name__ == "__main__":
    unittest.main()
