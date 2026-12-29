#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""CI packaging must not depend on executable bits: snapshot pushes
strip them, so scripts invoke each other via bash explicitly."""
import importlib.util
import io
import os
import re
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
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


def load_build_translations():
    spec = importlib.util.spec_from_file_location(
        "build_translations", HERE / "scripts/build-translations.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class PlasmoidSetTest(unittest.TestCase):
    """build-translations must process only the repo/package plasmoid
    set. A leftover directory from a removed plasmoid (djankassistant,
    removed 2026-12-27) surviving git pull on Queen has no .po; when
    plasmoid_ids() globbed plasmoids/com.koollook.* it failed the
    script and silently aborted package.sh before dist/ rebuilt."""

    def test_ids_match_package_sh(self):
        mod = load_build_translations()
        package = (HERE / "scripts/package.sh").read_text()
        packaged = re.findall(r"^package_one (com\.koollook\.[\w]+)$",
                              package, re.M)
        self.assertEqual(list(mod.PLASMOID_IDS), packaged)
        self.assertEqual(mod.plasmoid_ids(), packaged)

    def _fixture_root(self, mod, missing_po_for=None):
        tmp = tempfile.mkdtemp()
        for pid in mod.PLASMOID_IDS:
            d = Path(tmp, "plasmoids", pid, "contents", "locale", "et",
                     "LC_MESSAGES")
            d.mkdir(parents=True)
            if pid != missing_po_for:
                (d / ("plasma_applet_%s.po" % pid)).write_text(
                    'msgid ""\nmsgstr ""\n"Language: et\\n"\n')
        # Stray leftover: removed plasmoid, no .po, even a metadata.json
        stray = Path(tmp, "plasmoids", "com.koollook.djankassistant")
        stray.mkdir(parents=True)
        (stray / "metadata.json").write_text("{}")
        return tmp

    def test_stray_leftover_dir_does_not_abort(self):
        mod = load_build_translations()
        mod.ROOT = self._fixture_root(mod)
        err = io.StringIO()
        with redirect_stdout(io.StringIO()), redirect_stderr(err):
            self.assertEqual(mod.main([]), 0)
        self.assertIn("com.koollook.djankassistant", err.getvalue())

    def test_listed_plasmoid_missing_po_still_fails(self):
        mod = load_build_translations()
        mod.ROOT = self._fixture_root(
            mod, missing_po_for="com.koollook.planisphere")
        with redirect_stdout(io.StringIO()), \
                redirect_stderr(io.StringIO()):
            self.assertEqual(mod.main([]), 1)


if __name__ == "__main__":
    unittest.main(verbosity=2)
