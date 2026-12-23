#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""CI packaging must not depend on executable bits: snapshot pushes
strip them, so scripts invoke each other via bash explicitly."""
import re
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent


class CiPackagingTest(unittest.TestCase):
    def test_no_direct_script_invocation(self):
        offenders = []
        for f in list((HERE / "scripts").glob("*.sh")) + [HERE / "update.sh"]:
            if not f.exists():
                continue
            for i, line in enumerate(f.read_text().splitlines(), 1):
                if re.match(r'\s*"?\$ROOT/[^"]*\.sh"?\s*$', line) or \
                        re.match(r'\s*\./[\w./-]+\.sh\b', line):
                    offenders.append("%s:%d: %s" % (f.name, i, line.strip()))
        self.assertEqual(offenders, [])

    def test_package_chain_uses_bash(self):
        package = (HERE / "scripts/package.sh").read_text()
        self.assertIn('bash "$ROOT/scripts/sync-shared.sh"', package)
        install = (HERE / "scripts/install.sh").read_text()
        for target in ("scripts/package.sh", "theme/install.sh",
                       "accessibility/koollook-stt/install.sh"):
            self.assertIn('bash "$ROOT/%s"' % target, install)


if __name__ == "__main__":
    unittest.main(verbosity=2)
