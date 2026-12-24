"""Contract: griffin plain splash + pkexec SDDM/Plymouth system install."""
import pathlib
import re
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


if __name__ == "__main__":
    unittest.main()
