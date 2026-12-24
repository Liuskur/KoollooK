#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Release-package contracts: every installable unit has store-ready
metadata EN+ET and a separate package in scripts/package.sh."""
import importlib.util
import json
import re
import tempfile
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

    def test_plasmoid_et_po_headers_complete(self):
        # msgfmt warns (Queen install 2026-12-24) on any missing
        # header field; every et .po carries the full set, with
        # Project-Id-Version matching metadata.
        required = {
            "PO-Revision-Date": None,
            "Last-Translator": "Rait Liiv",
            "Language-Team": "Estonian",
            "Language": "et",
            "MIME-Version": "1.0",
            "Content-Type": "text/plain; charset=UTF-8",
            "Content-Transfer-Encoding": "8bit",
            "Plural-Forms": "nplurals=2; plural=(n != 1);",
        }
        for meta in ROOT.glob("plasmoids/*/metadata.json"):
            k = json.loads(meta.read_text())["KPlugin"]
            po = (meta.parent / "contents/locale/et/LC_MESSAGES" /
                  ("plasma_applet_%s.po" % k["Id"]))
            head = po.read_text().split("\n\n", 1)[0]
            fields = dict(re.findall(r'"([^:"]+): ([^\\]*)\\n"', head))
            self.assertEqual(fields.get("Project-Id-Version"),
                             "%s %s" % (k["Id"], k["Version"]), po)
            for name, value in required.items():
                self.assertTrue(fields.get(name), "%s missing %s" % (po, name))
                if value is not None:
                    self.assertEqual(fields[name], value, po)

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

    def test_translation_build_never_mutates_tracked_po(self):
        # Queen 2026-12-24: install refreshed Project-Id-Version in the
        # tracked .po (clock 1.1.23 -> 1.1.24), dirtying the tree and
        # blocking the next update.sh. Default/check builds must be
        # read-only w.r.t. .po; only --maintainer writes headers back.
        spec = importlib.util.spec_from_file_location(
            "build_translations", ROOT / "scripts/build-translations.py")
        bt = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(bt)
        pid = "com.koollook.digitalclock"
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            base = root / "plasmoids" / pid
            (base / "contents/ui").mkdir(parents=True)
            (base / "contents/ui/main.qml").write_text(
                'import QtQuick\nItem { property string t: i18n("Hello") }\n')
            (base / "metadata.json").write_text(json.dumps(
                {"KPlugin": {"Id": pid, "Version": "9.9.9"}}))
            po = (base / "contents/locale/et/LC_MESSAGES" /
                  ("plasma_applet_%s.po" % pid))
            po.parent.mkdir(parents=True)
            original = (
                'msgid ""\nmsgstr ""\n'
                '"Project-Id-Version: %s 1.0.0\\n"\n'
                '"Language: et\\n"\n\n'
                'msgid "Hello"\nmsgstr "Tere"\n' % pid)
            po.write_text(original)
            bt.ROOT = str(root)
            self.assertEqual(bt.main([]), 0)
            self.assertEqual(po.read_text(), original)
            mo = po.with_suffix(".mo")
            self.assertTrue(mo.exists())
            header = bt.read_mo(str(mo))[""]
            self.assertIn("Project-Id-Version: %s 9.9.9" % pid, header)
            self.assertEqual(bt.main(["--check"]), 0)
            self.assertEqual(po.read_text(), original)
            self.assertEqual(bt.main(["--maintainer"]), 0)
            self.assertIn("Project-Id-Version: %s 9.9.9" % pid,
                          po.read_text())


if __name__ == "__main__":
    unittest.main()
