"""Contract: griffin plain splash + pkexec SDDM/Plymouth system install."""
import os
import pathlib
import re
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent


def read(rel):
    return (ROOT / rel).read_text()


class TestGriffinPlainSplash(unittest.TestCase):
    def test_splash_qml_uses_plain(self):
        qml = read("theme/look-and-feel/org.koollook.desktop/"
                   "contents/splash/Splash.qml")
        self.assertIn('source: "images/griffin-splash-plain.webp"', qml)
        self.assertIn("theme/splash/griffin-splash-plain.webp", qml)

    def test_installer_copies_plain_to_splash_only_wallpaper_griffinnight(self):
        sh = read("theme/install.sh")
        self.assertIn("theme/splash/griffin-splash-plain.webp", sh)
        self.assertIn("contents/splash/images/griffin-splash-plain.webp", sh)
        self.assertIn('WP="$HOME_SHARE/wallpapers/Koollook-GriffinNight/'
                      'contents/images/2560x1440.webp"', sh)
        self.assertNotIn("wallpapers/koollook-griffin-splash-plain", sh)

    def test_package_injects_plain_into_look_and_feel(self):
        sh = read("scripts/package.sh")
        self.assertIn("griffin-splash-plain.webp", sh)
        self.assertIn("org.koollook.desktop", sh)


class TestSystemInstall(unittest.TestCase):
    def test_single_batched_pkexec_with_notice_and_optout(self):
        sh = read("theme/install.sh")
        self.assertEqual(sh.count("pkexec bash"), 1)
        self.assertIn("scripts/install-system.sh", sh)
        self.assertIn("--no-system", sh)
        self.assertIn("KOOLLOOK_SYSTEM", sh)
        # Notice before prompt; dismiss skips gracefully (no set -e death).
        self.assertLess(sh.index("one admin prompt"), sh.index("pkexec bash"))
        self.assertIn("System pieces skipped", sh)
        self.assertNotIn("sudo cp -a theme/sddm", sh)

    def test_install_sh_passes_no_system(self):
        sh = read("scripts/install.sh")
        self.assertIn("--no-system", sh)
        self.assertIn("THEME_ARGS", sh)

    def test_system_script_root_backups_idempotent(self):
        sh = read("scripts/install-system.sh")
        self.assertIn('id -u', sh)
        self.assertIn("bak-koollook-", sh)
        self.assertIn("/etc/sddm.conf", sh)
        self.assertIn("Current=Koollook", sh)
        self.assertIn("/usr/share/sddm/themes/Koollook", sh)
        self.assertIn("plymouth-set-default-theme koollook", sh)
        self.assertIn("mkinitcpio -P", sh)
        self.assertNotRegex(sh, r"(?m)^\s*sudo\s")


class TestInitramfsDetection(unittest.TestCase):
    """Queen/CachyOS: mkinitcpio binary, no presets, dracut system."""

    def tool_for(self, tools, dracut_conf=False, presets=False):
        sh = read("scripts/install-system.sh")
        start = sh.index('DRACUT_CONF=')
        end = sh.index('if command -v plymouth-set-default-theme')
        snippet = sh[start:end] + "\ninitramfs_tool\n"
        with tempfile.TemporaryDirectory() as td:
            td = pathlib.Path(td)
            bindir = td / "bin"; bindir.mkdir()
            for tool in tools:
                stub = bindir / tool
                stub.write_text("#!/bin/sh\nexit 0\n")
                stub.chmod(0o755)
            conf_d = td / "dracut.conf.d"; conf_d.mkdir()
            if dracut_conf:
                (conf_d / "koollook.conf").write_text("# test\n")
            preset_d = td / "mkinitcpio.d"; preset_d.mkdir()
            if presets:
                (preset_d / "linux.preset").write_text("# test\n")
            env = dict(os.environ)
            env.update({
                "PATH": str(bindir),
                "KOOLLOOK_DRACUT_CONF": str(td / "dracut.conf"),
                "KOOLLOOK_DRACUT_CONF_DIR": str(conf_d),
                "KOOLLOOK_MKINITCPIO_PRESET_DIR": str(preset_d),
            })
            out = subprocess.run(["/bin/bash", "-c", snippet],
                                 capture_output=True, text=True, env=env)
            self.assertEqual(out.returncode, 0, out.stderr)
            return out.stdout.strip()

    def test_queen_dracut_configured_mkinitcpio_no_presets(self):
        self.assertEqual(
            self.tool_for(["dracut", "mkinitcpio"], dracut_conf=True),
            "dracut")

    def test_dracut_present_mkinitcpio_no_presets_unconfigured(self):
        self.assertEqual(self.tool_for(["dracut", "mkinitcpio"]), "dracut")

    def test_mkinitcpio_with_presets_no_dracut_config(self):
        self.assertEqual(
            self.tool_for(["dracut", "mkinitcpio"], presets=True),
            "mkinitcpio")

    def test_mkinitcpio_no_presets_falls_to_update_initramfs(self):
        self.assertEqual(
            self.tool_for(["mkinitcpio", "update-initramfs"]),
            "update-initramfs")

    def test_no_tool_is_none(self):
        self.assertEqual(self.tool_for(["mkinitcpio"]), "none")

    def test_partial_exit_and_manual_rebuild_warning(self):
        sh = read("scripts/install-system.sh")
        self.assertIn("exit 3", sh)
        self.assertIn("partially installed", sh)
        self.assertIn("rebuild manually", sh)
        self.assertIn("dracut --regenerate-all --force", sh)
        self.assertIn("if ! rebuild_initramfs; then", sh)

    def test_caller_distinguishes_partial_dismissed_failed(self):
        sh = read("theme/install.sh")
        self.assertIn("report_system_result", sh)
        self.assertIn("System pieces partially installed", sh)
        self.assertIn("126)", sh)
        self.assertIn("admin prompt dismissed", sh)
        self.assertNotIn("pkexec dismissed/failed", sh)


class TestDottedMainDecoration(unittest.TestCase):
    def test_engine_dotted_bar_main_and_dotted(self):
        qml = read("theme/kwin-aurorae/aurorae.qml")
        self.assertIn("(Koollook|KoollookDotted)", qml)
        self.assertNotIn('indexOf("KoollookDotted")', qml)

    def test_main_decoration_svg_matches_dotted(self):
        self.assertEqual(
            read("theme/window-decoration/Koollook/decoration.svg"),
            read("theme/window-decoration/KoollookDotted/decoration.svg"))

    def test_aurorae_engine_via_pkexec_system_script(self):
        sh = read("scripts/install-system.sh")
        self.assertIn("/usr/share/kwin/aurorae", sh)
        self.assertIn("theme/kwin-aurorae/$f", sh)
        self.assertIn(".bak-koollook", sh)
        t = read("theme/install.sh")
        self.assertNotIn("KOOLLOOK_SYSTEM_AURORAE", t)
        self.assertNotIn("sudo", t)
        self.assertEqual(t.count("pkexec bash"), 1)
        self.assertIn("Aurorae engine", t)
        self.assertIn("--no-system", t)

    def test_package_ships_engine_in_decoration_units(self):
        sh = read("scripts/package.sh")
        self.assertIn('"$base" == "Koollook"', sh)
        self.assertIn("theme/kwin-aurorae/", sh)
        self.assertIn("kwin-aurorae", sh)


if __name__ == "__main__":
    unittest.main()
