#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""Downgrade guard fixtures: scripts/check-downgrade.sh must refuse to
install over a strictly newer installed plasmoid and proceed otherwise.

Runs the real script via bash (snapshot pushes strip exec bits) against
authored metadata fixtures in a temporary XDG_DATA_HOME.
"""
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GUARD = ROOT / "scripts" / "check-downgrade.sh"
PID = "com.koollook.weather"


def write_metadata(path, version):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps({
        "KPackageStructure": "Plasma/Applet",
        "KPlugin": {"Id": PID, "Version": version},
    }), encoding="utf-8")


class DowngradeGuardTest(unittest.TestCase):
    def run_guard(self, repo_version, installed_version):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            repo_meta = tmp / "repo" / PID / "metadata.json"
            write_metadata(repo_meta, repo_version)
            if installed_version is not None:
                write_metadata(
                    tmp / "data/plasma/plasmoids" / PID / "metadata.json",
                    installed_version)
            env = dict(os.environ, XDG_DATA_HOME=str(tmp / "data"),
                       HOME=str(tmp))
            return subprocess.run(
                ["bash", str(GUARD), str(repo_meta)],
                capture_output=True, text=True, env=env)

    def test_newer_installed_refuses(self):
        r = self.run_guard("0.7.7", "0.7.8")
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn(PID, r.stderr)
        self.assertIn("0.7.8", r.stderr)
        self.assertIn("0.7.7", r.stderr)
        self.assertIn("kpackagetool6", r.stderr)

    def test_equal_installed_proceeds(self):
        r = self.run_guard("0.7.7", "0.7.7")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_older_installed_proceeds(self):
        r = self.run_guard("0.7.7", "0.7.6")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_absent_installed_proceeds(self):
        r = self.run_guard("0.7.7", None)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_xy_equals_xyz(self):
        # 0.7 installed is not newer than repo 0.7.0, and vice versa.
        self.assertEqual(self.run_guard("0.7.0", "0.7").returncode, 0)
        self.assertEqual(self.run_guard("0.7", "0.7.0").returncode, 0)

    def test_xy_newer_refuses(self):
        r = self.run_guard("0.7.9", "0.8")
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)

    def test_major_newer_refuses(self):
        r = self.run_guard("0.9.9", "1.0.0")
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
