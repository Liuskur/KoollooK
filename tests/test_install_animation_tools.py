#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""Animation-tools installer fixtures.

scripts/install-animation-tools.sh + shared/animation-tools/tools.json
against stub pacman/sudo/paru/yay on PATH in a temp HOME/XDG. Nothing
touches the real package database or home; the script is always
invoked via bash (snapshot pushes strip exec bits).

The VM running these tests may be root, so fixtures set
KOOLLOOK_ANIMATION_ALLOW_ROOT=1 (the script's test-only override);
a separate test asserts root is refused without it when uid is 0.
"""
import json
import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "install-animation-tools.sh"
MANIFEST = ROOT / "shared" / "animation-tools" / "tools.json"
DOCS = ROOT / "docs" / "ANIMATION-TOOLS.md"

CORE = [
    "glaxnimate", "inkscape", "krita", "qt6-lottie", "qt6-declarative",
    "ffmpeg", "librsvg", "potrace", "gifski", "libwebp", "imagemagick",
    "qt6-multimedia", "qt6-multimedia-ffmpeg",
]
AUR_PACKAGES = ["tahoma2d", "pixelorama-bin", "thorvg", "gdx-texture-packer-gui",
                "obs-pipewire-audio-capture", "rlottie", "libresprite-git",
                "apngasm", "python-glaxnimate"]
AVOID = {"aseprite", "texturepacker", "natron", "mypaint"}
VALID_GROUPS = {"core", "vector", "raster", "3d", "video", "runtime", "helpers", "all"}

# Stub commands record every invocation to $STUB_RECORD, answer
# `pacman -Q <pkg>` from $STUB_INSTALLED (one package per line), and
# fail any install whose arguments contain $STUB_FAIL_PKG.
STUB_PACMAN = """#!/usr/bin/env bash
echo "pacman $*" >> "$STUB_RECORD"
if [ "${1:-}" = "-Q" ]; then
    if [ -f "$STUB_INSTALLED" ] && grep -qx "$2" "$STUB_INSTALLED"; then
        echo "$2 1.0-1"
        exit 0
    fi
    exit 1
fi
if [ -n "${STUB_FAIL_PKG:-}" ]; then
    for a in "$@"; do [ "$a" = "$STUB_FAIL_PKG" ] && exit 1; done
fi
exit 0
"""

STUB_SUDO = """#!/usr/bin/env bash
echo "sudo $*" >> "$STUB_RECORD"
exec "$@"
"""

STUB_HELPER = """#!/usr/bin/env bash
echo "$(basename "$0") $*" >> "$STUB_RECORD"
if [ -n "${STUB_FAIL_PKG:-}" ]; then
    for a in "$@"; do [ "$a" = "$STUB_FAIL_PKG" ] && exit 1; done
fi
exit 0
"""


def load_manifest():
    return json.loads(MANIFEST.read_text(encoding="utf-8"))


class Fixture:
    """Temp HOME/XDG + stub bin dir; run the installer against it."""

    def __init__(self, test, helpers=("paru",), installed=(), fail_pkg=""):
        self.tmp = tempfile.TemporaryDirectory()
        test.addCleanup(self.tmp.cleanup)
        base = Path(self.tmp.name)
        self.home = base / "home"
        self.state = base / "state"
        self.bindir = base / "bin"
        for d in (self.home, self.state, self.bindir):
            d.mkdir(parents=True)
        self.record = base / "record.log"
        self.installed_file = base / "installed.txt"
        self.installed_file.write_text("".join(p + "\n" for p in installed))
        self.fail_pkg = fail_pkg
        self._stub("pacman", STUB_PACMAN)
        self._stub("sudo", STUB_SUDO)
        for helper in helpers:
            self._stub(helper, STUB_HELPER)
        self.base = base

    def _stub(self, name, body):
        path = self.bindir / name
        path.write_text(body)
        path.chmod(0o755)

    def env(self, extra=None):
        env = {
            "PATH": f"{self.bindir}:/usr/bin:/bin",
            "HOME": str(self.home),
            "XDG_STATE_HOME": str(self.state),
            "STUB_RECORD": str(self.record),
            "STUB_INSTALLED": str(self.installed_file),
            "STUB_FAIL_PKG": self.fail_pkg,
            "KOOLLOOK_ANIMATION_ALLOW_ROOT": "1",
        }
        if extra:
            env.update(extra)
        return env

    def run(self, *args, stdin="", extra_env=None):
        return subprocess.run(
            ["bash", str(SCRIPT), *args],
            input=stdin, capture_output=True, text=True,
            env=self.env(extra_env), timeout=60,
        )

    def recorded(self):
        return self.record.read_text() if self.record.exists() else ""

    def install_lines(self):
        return [ln for ln in self.recorded().splitlines() if " -S " in f" {ln} "]

    @property
    def log_path(self):
        return self.state / "koollook" / "install-animation-tools.log"


class ManifestContractTest(unittest.TestCase):
    def test_bash_syntax(self):
        result = subprocess.run(["bash", "-n", str(SCRIPT)],
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_manifest_schema_verified_only(self):
        data = load_manifest()
        self.assertEqual(data.get("spdx"), "MIT")
        tools = data["tools"]
        self.assertTrue(tools)
        seen = set()
        for entry in tools:
            self.assertEqual(
                set(entry),
                {"tool", "package", "origin", "groups", "purpose", "licence", "verified"},
                entry,
            )
            self.assertIs(entry["verified"], True, entry)
            self.assertIn(entry["origin"], ("repo", "aur"), entry)
            self.assertTrue(entry["groups"], entry)
            self.assertLessEqual(set(entry["groups"]), VALID_GROUPS, entry)
            self.assertIn("all", entry["groups"], entry)
            self.assertRegex(entry["package"], r"^[a-z0-9@._+-]+$")
            self.assertTrue(entry["tool"] and entry["purpose"] and entry["licence"])
            self.assertNotIn(entry["package"], seen)
            seen.add(entry["package"])
        # Avoid-verdict tools are excluded from install lists entirely.
        self.assertTrue(AVOID.isdisjoint(seen), AVOID & seen)

    def test_core_tier_and_aur_group_placement(self):
        tools = load_manifest()["tools"]
        core = [t["package"] for t in tools if "core" in t["groups"]]
        self.assertEqual(core, CORE)
        by_package = {t["package"]: t for t in tools}
        # AUR tools sit in their best-fit groups; source order is repo
        # preferred most, AUR when AUR-only or clearly better/newer, so
        # these optional-verdict AUR tools are not in core.
        self.assertEqual(by_package["thorvg"]["origin"], "aur")
        self.assertIn("runtime", by_package["thorvg"]["groups"])
        self.assertEqual(by_package["pixelorama-bin"]["origin"], "aur")
        self.assertIn("raster", by_package["pixelorama-bin"]["groups"])
        aur = [t["package"] for t in tools if t["origin"] == "aur"]
        self.assertEqual(aur, AUR_PACKAGES)

    def test_no_flatpak_anywhere_in_installer(self):
        needle = "flat" + "pak"
        for path in (SCRIPT, MANIFEST):
            self.assertNotIn(needle, path.read_text(encoding="utf-8").lower(), path)

    def test_every_package_documented_and_core_recommended(self):
        # Only the survey part of the docs counts, not the installer
        # section appended after it (that would be circular).
        docs = DOCS.read_text(encoding="utf-8").split("## Installing the tools")[0]
        for entry in load_manifest()["tools"]:
            self.assertIn(f"`{entry['package']}`", docs, entry["package"])
        recommended = set()
        for line in docs.splitlines():
            if "Recommended" in line:
                recommended.update(re.findall(r"`([a-z0-9@._+-]+)`", line))
        self.assertLessEqual(set(CORE), recommended,
                             set(CORE) - recommended)


class InstallerBehaviourTest(unittest.TestCase):
    def test_list_table(self):
        fx = Fixture(self)
        result = fx.run("--list")
        self.assertEqual(result.returncode, 0, result.stderr)
        for token in ("TOOL", "PACKAGE", "ORIGIN", "GROUPS", "PURPOSE",
                      "glaxnimate", "thorvg", "aur", "pixelorama-bin"):
            self.assertIn(token, result.stdout)
        self.assertEqual(fx.install_lines(), [])

    def test_dry_run_core_exact_command_no_aur_no_changes(self):
        fx = Fixture(self)
        result = fx.run("--dry-run", "--core")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("sudo pacman -S --needed " + " ".join(CORE), result.stdout)
        for pkg in AUR_PACKAGES:
            self.assertNotIn(pkg, result.stdout)
        self.assertNotIn("paru", result.stdout)
        self.assertEqual(fx.install_lines(), [])
        self.assertFalse(fx.log_path.exists(), "dry-run must not write a log")

    def test_dry_run_default_is_core(self):
        fx = Fixture(self)
        result = fx.run("--dry-run")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("sudo pacman -S --needed " + " ".join(CORE), result.stdout)

    def test_group_video_selection(self):
        fx = Fixture(self)
        result = fx.run("--dry-run", "--group", "video")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("sudo pacman -S --needed ffmpeg gifski kdenlive obs-studio",
                      result.stdout)
        self.assertNotIn("krita", result.stdout)

    def test_check_installed_and_missing(self):
        fx = Fixture(self, installed=["krita", "ffmpeg"])
        result = fx.run("--check", "--core")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertRegex(result.stdout, r"installed\s+krita\s+1\.0-1")
        self.assertRegex(result.stdout, r"missing\s+glaxnimate")
        self.assertIn("11 missing", result.stdout)

    def test_check_all_installed_exit_zero(self):
        fx = Fixture(self, installed=CORE)
        result = fx.run("--check", "--core")
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("0 missing", result.stdout)

    def test_install_yes_core_records_command_and_log(self):
        fx = Fixture(self)
        result = fx.run("--core", "--yes")
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("sudo pacman -S --needed " + " ".join(CORE), fx.recorded())
        self.assertTrue(fx.log_path.exists())
        log = fx.log_path.read_text()
        self.assertIn("selection=core", log)
        self.assertIn("failed=", log)

    def test_install_skips_already_installed(self):
        fx = Fixture(self, installed=CORE)
        result = fx.run("--core", "--yes")
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("Nothing to do", result.stdout)
        self.assertEqual(fx.install_lines(), [])

    def test_aur_group_uses_paru_not_sudo_repo_first(self):
        fx = Fixture(self)
        result = fx.run("--group", "runtime", "--yes")
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        lines = fx.install_lines()
        self.assertTrue(any(ln.startswith("paru -S --needed thorvg") for ln in lines), lines)
        self.assertNotIn("sudo paru", fx.recorded())
        repo_at = next(i for i, ln in enumerate(lines) if ln.startswith("sudo pacman"))
        aur_at = next(i for i, ln in enumerate(lines) if ln.startswith("paru "))
        self.assertLess(repo_at, aur_at, "repo batch installs before AUR batch")

    def test_yay_detected_when_no_paru(self):
        fx = Fixture(self, helpers=("yay",))
        result = fx.run("--group", "runtime", "--yes",
                        extra_env={"KOOLLOOK_AUR_HELPER": ""})
        # PATH may still offer a real paru on a CachyOS machine; only
        # assert the yay path when detection actually picked yay.
        if "yay -S --needed thorvg" not in fx.recorded():
            self.assertIn("paru -S --needed thorvg", fx.recorded())
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

    def test_aur_package_may_be_core(self):
        # AUR-only best fit in core installs through the helper, same
        # as any core package (fixture manifest, verified shape).
        fx = Fixture(self)
        manifest = fx.base / "tools.json"
        manifest.write_text(json.dumps({"spdx": "MIT", "tools": [
            {"tool": "Repo Tool", "package": "krita", "origin": "repo",
             "groups": ["core", "all"], "purpose": "x", "licence": "MIT",
             "verified": True},
            {"tool": "AUR Tool", "package": "thorvg", "origin": "aur",
             "groups": ["core", "runtime", "all"], "purpose": "x",
             "licence": "MIT", "verified": True},
        ]}))
        result = fx.run("--core", "--yes",
                        extra_env={"KOOLLOOK_TOOLS_MANIFEST": str(manifest)})
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)
        self.assertIn("sudo pacman -S --needed krita", fx.recorded())
        self.assertIn("paru -S --needed thorvg", fx.recorded())

    def test_missing_aur_helper_message_repo_still_installs(self):
        fx = Fixture(self, helpers=())
        result = fx.run("--group", "runtime", "--yes",
                        extra_env={"KOOLLOOK_AUR_HELPER": "none"})
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("No AUR helper found", result.stdout)
        self.assertIn("paru", result.stdout)
        self.assertIn("does not bootstrap", result.stdout)
        self.assertIn("failed: thorvg", result.stdout)
        self.assertTrue(any(ln.startswith("sudo pacman") for ln in fx.install_lines()),
                        fx.recorded())

    def test_one_package_failure_reported_exit_nonzero(self):
        fx = Fixture(self, fail_pkg="potrace")
        result = fx.run("--core", "--yes")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("Failed: potrace", result.stdout)
        self.assertIn("failed: potrace", result.stdout)
        # Batch was retried individually; the rest still installed.
        self.assertIn("sudo pacman -S --needed krita", fx.recorded())
        self.assertIn("sudo pacman -S --needed potrace", fx.recorded())

    def test_declined_prompt_installs_nothing(self):
        fx = Fixture(self)
        result = fx.run("--core", stdin="n\n")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("Aborted", result.stdout)
        self.assertEqual(fx.install_lines(), [])

    def test_log_override(self):
        fx = Fixture(self)
        custom = fx.base / "custom.log"
        result = fx.run("--core", "--yes", "--log", str(custom))
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertTrue(custom.exists())
        self.assertFalse(fx.log_path.exists())

    def test_help_and_unknown_group(self):
        fx = Fixture(self)
        result = fx.run("--help")
        self.assertEqual(result.returncode, 0)
        for token in ("--list", "--check", "--dry-run", "--core", "--all",
                      "--group", "runtime", "paru"):
            self.assertIn(token, result.stdout)
        result = fx.run("--group", "bogus")
        self.assertEqual(result.returncode, 2)
        self.assertIn("unknown group", result.stderr)

    def test_root_refused_without_test_override(self):
        if os.getuid() != 0:
            self.skipTest("not running as root")
        fx = Fixture(self)
        result = fx.run("--core", "--yes",
                        extra_env={"KOOLLOOK_ANIMATION_ALLOW_ROOT": "0"})
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("refusing to run as root", result.stderr)
        self.assertEqual(fx.install_lines(), [])


if __name__ == "__main__":
    unittest.main()
