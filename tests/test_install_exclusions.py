# SPDX-License-Identifier: MIT
"""Contract: stt/sttclip/muhurta/hora/audioviz excluded from
install/update by default, opt-in via --include-excluded /
KOOLLOOK_INCLUDE_EXCLUDED=1. Packaging stays unchanged."""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
EXCLUDED = [
    "com.koollook.stt",
    "com.koollook.sttclip",
    "com.koollook.muhurta",
    "com.koollook.hora",
    "com.koollook.audioviz",
]


def read(rel):
    return (ROOT / rel).read_text(encoding="utf-8")


class InstallExclusions(unittest.TestCase):
    def test_install_sh_excludes_by_default(self):
        s = read("scripts/install.sh")
        for plugin in EXCLUDED:
            self.assertIn(plugin, s)
        self.assertIn("--include-excluded", s)
        self.assertIn("KOOLLOOK_INCLUDE_EXCLUDED", s)
        self.assertIn("Skipping excluded plasmoids", s)
        self.assertIn("skipped (excluded)", s)
        # dist loop filters before kpackagetool6
        loop = s[s.index('for f in "$ROOT/dist"'):]
        self.assertLess(loop.index("is_excluded"), loop.index("kpackagetool6"))

    def test_stt_helper_and_tray_gated(self):
        s = read("scripts/install.sh")
        helper = s.index("accessibility/koollook-stt/install.sh")
        gate = s.rindex('if [ "$INCLUDE_EXCLUDED" = 1 ]', 0, helper)
        self.assertLess(gate, helper)
        self.assertIn('plugin = "com.koollook.stt"', s[helper:])

    def test_update_sh_passes_opt_in(self):
        s = read("update.sh")
        self.assertIn("--include-excluded", s)
        self.assertIn("KOOLLOOK_INCLUDE_EXCLUDED=1", s)

    def test_downgrade_guard_ignores_excluded(self):
        s = read("scripts/check-downgrade.sh")
        for plugin in EXCLUDED:
            self.assertIn(plugin, s)
        self.assertIn("KOOLLOOK_INCLUDE_EXCLUDED", s)

    def test_release_installer_all_excludes(self):
        s = read("scripts/install-release.sh")
        self.assertIn("--include-excluded", s)
        self.assertIn("Skipping excluded plasmoids", s)
        # --all must not itself switch the excluded pieces on
        all_block = re.search(r"--all\)(.*?);;", s, re.S).group(1)
        for flag in ("WANT_STTCLIP=1", "WANT_STTTRAY=1", "WANT_WAVEBAR=1",
                     "WANT_MUHURTA=1", "WANT_HORA=1", "WANT_STT=1"):
            self.assertNotIn(flag, all_block)
        # explicit per-piece flags still opt in
        for flag in ("--sttclip)", "--stt-tray)", "--wavebar)",
                     "--muhurta)", "--hora)", "--stt)"):
            self.assertIn(flag, s)

    def test_packaging_unchanged(self):
        s = read("scripts/package.sh")
        self.assertIn("package_one com.koollook.stt", s)
        self.assertIn("package_one com.koollook.sttclip", s)


if __name__ == "__main__":
    unittest.main()
