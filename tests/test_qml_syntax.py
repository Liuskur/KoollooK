#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""Every shipped QML file must pass the syntax checker; the checker
must catch the errors that broke widgets on Queen (Plasma 6.8)."""
import shutil
import subprocess
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(HERE / "scripts"))
import qml_syntax_check as checker  # noqa: E402


class QmlSyntaxTest(unittest.TestCase):
    def test_all_shipped_qml_clean(self):
        files = [f for base in ("plasmoids", "shared")
                 for f in sorted((HERE / base).rglob("*.qml"))
                 if "/contents/ui/org/" not in str(f)]
        self.assertGreaterEqual(len(files), 8)
        for f in files:
            self.assertEqual(checker.check(f.read_text(encoding="utf-8"),
                                           str(f)), [], f)

    def test_missing_list_comma_caught(self):
        bad = "Item { children: [ Action {} Action {} ] }"
        self.assertTrue(any("missing comma" in e
                            for e in checker.check(bad)))

    def test_bare_tooltip_caught(self):
        bad = ("import QtQuick.Controls as QQC2\n"
               "Item { ToolTip.text: \"x\" }")
        self.assertTrue(any("ToolTip" in e for e in checker.check(bad)))

    def test_unbalanced_and_duplicate_caught(self):
        self.assertTrue(checker.check("Item { width: 1 "))
        self.assertTrue(checker.check("Item { width: 1 width: 2 }"))

    def test_qmllint_when_available(self):
        qmllint = shutil.which("qmllint6") or shutil.which("qmllint") or \
            next((p for p in ("/usr/lib/qt6/bin/qmllint",
                              "/usr/lib64/qt6/bin/qmllint")
                  if Path(p).exists()), None)
        if qmllint is None:
            self.skipTest("qmllint not available")
        for f in sorted((HERE / "shared").rglob("*.qml")):
            out = subprocess.run([qmllint, "--bare", str(f)],
                                 capture_output=True, text=True)
            self.assertNotIn("Expected token", out.stdout + out.stderr, f)


if __name__ == "__main__":
    unittest.main(verbosity=2)


class FalsePositiveRegressionTest(unittest.TestCase):
    """CI run #73: regex literals and ternary colons are not errors."""

    def test_regex_literals_clean(self):
        for snippet in (
            'Item { property string u: s.replace(/^file:\\/\\//, "") }',
            """Item { property string u: String(t).replace(/'/g, "'\\\\''") }""",
            'Item { property bool b: /a[b/]c/.test(x) }',
            'Item { width: a / b / c }',  # division still division
        ):
            self.assertEqual(checker.check(snippet), [], snippet)

    def test_ternary_colons_not_duplicate_property(self):
        snippet = ('Item { property bool isLight: useSystem ? !systemIsDark'
                   ' : (_a === 1) property bool e: o !== null ? !o : isLight }')
        self.assertEqual(checker.check(snippet), [])
