#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""Deploy-script fixtures: scripts/djank-animation-deploy.sh against a
minimal fixture repo (effect/helper/plasmoid/shared/assistant + stub
animation CLI) in a temp HOME/XDG. Nothing touches the real repo tree
or the real home; the script is always invoked via bash (snapshot
pushes strip exec bits).

The VM running these tests may be root, so fixtures set
KOOLLOOK_DJANK_ALLOW_ROOT=1 (the script's test-only override, with
HOME/XDG redirected into the temp dir); a separate test asserts root
is refused without it when uid is actually 0.
"""
import json
import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEPLOY = ROOT / "scripts" / "djank-animation-deploy.sh"
EFFECT = "koollook_djank"
HELPER = "koollook_djank_helper"
PLASMOID = "com.koollook.djankassistant"

STUB_CLI = '''#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Stub djank_animation.py: validate / build --out / preview --out / list."""
import os
import sys
from pathlib import Path

log = os.environ.get("DJANK_STUB_LOG")
if log:
    with open(log, "a", encoding="utf-8") as fh:
        fh.write(" ".join(sys.argv[1:]) + "\\n")
cmd = sys.argv[1] if len(sys.argv) > 1 else ""
args = sys.argv[2:]
if cmd == "validate":
    print("stub validate ok")
elif cmd == "build":
    out = Path(args[args.index("--out") + 1])
    # Mirror the real CLI: refuse a non-empty out dir without --force.
    if out.exists() and any(out.iterdir()) and "--force" not in args:
        print("error: output directory %s is not empty "
              "(use --force to replace it)" % out, file=sys.stderr)
        sys.exit(1)
    if "--force" in args and out.exists():
        import shutil
        shutil.rmtree(out)
    out.mkdir(parents=True, exist_ok=True)
    (out / "bundle.json").write_text('{"stub": true}\\n', encoding="utf-8")
    print("stub build ->", out)
elif cmd == "preview":
    out = Path(args[args.index("--out") + 1])
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("<html>stub preview</html>\\n", encoding="utf-8")
    print("stub preview ->", out)
elif cmd == "list":
    print("wave")
else:
    print("stub: unknown command", cmd, file=sys.stderr)
    sys.exit(2)
'''


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")
    return path


def write_metadata(pkg_dir, pid, version):
    write(pkg_dir / "metadata.json", json.dumps({
        "KPackageStructure": "KWin/Effect",
        "KPlugin": {"Id": pid, "Name": pid, "Version": version,
                    "License": "MIT"},
    }, indent=2) + "\n")


def make_fixture_repo(repo, version="1.0.0"):
    write_metadata(repo / "kwin/effects" / EFFECT, EFFECT, version)
    write(repo / "kwin/effects" / EFFECT / "contents/code/main.qml",
          "// effect v1\n")
    write_metadata(repo / "kwin/scripts" / HELPER, HELPER, version)
    write(repo / "kwin/scripts" / HELPER / "contents/code/main.js",
          "// helper\n")
    write_metadata(repo / "plasmoids" / PLASMOID, PLASMOID, version)
    write(repo / "plasmoids" / PLASMOID / "contents/ui/main.qml",
          "// plasmoid\n")
    bundle = repo / "shared/djank-animation"
    write(bundle / "poses/peek.svg", "<svg>peek</svg>\n")
    write(bundle / "poses/wave.svg", "<svg>wave</svg>\n")
    write(bundle / "animations/wave.lottie.json", '{"v": "5"}\n')
    write(bundle / "animations/wave.json", '{"name": "wave"}\n')
    write(bundle / "editor/CMakeLists.txt", "# fixture editor\n")
    write(bundle / "thoughts.json", '{"thoughts": ["repo default"]}\n')
    assistant = repo / "shared/djank-assistant"
    write(assistant / "djank-assistant.py", "# assistant\n")
    write(assistant / "org.koollook.DjankAssistant.service",
          "[D-BUS Service]\nName=org.koollook.DjankAssistant\n")
    write(assistant / "org.koollook.DjankAssistant.xml", "<node/>\n")
    write(assistant / "koollook-djank-assistant.service",
          "[Unit]\nDescription=DJank assistant\n")
    write(assistant / "koollook-djank-assistant.desktop",
          "[Desktop Entry]\nType=Application\nName=DJank Assistant\n")
    write(assistant / "PROTOCOL.md", "# protocol\n")
    for name in ("waking", "working-waiting", "making-something",
                 "milestone-level-up", "idle-connecting",
                 "djank-wink"):
        write(repo / "theme/mascot/avatar"
              / (name + "-transparent.webm"), "webm-" + name + "\n")
    write(repo / "theme/mascot/avatar/djank-transparent.png",
          "png-still\n")
    write(repo / "scripts/djank_animation.py", STUB_CLI)
    return repo


class DeployFixture(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        tmp = Path(self._tmp.name)
        self.repo = make_fixture_repo(tmp / "repo")
        self.home = tmp / "home"
        self.data = tmp / "data"
        self.config = tmp / "config"
        self.state = tmp / "state"
        self.stub_log = tmp / "stub.log"
        self.fake_bin = tmp / "fake-bin"
        self.fake_bin.mkdir(parents=True)
        self.env = dict(
            os.environ,
            HOME=str(self.home),
            XDG_DATA_HOME=str(self.data),
            XDG_CONFIG_HOME=str(self.config),
            XDG_STATE_HOME=str(self.state),
            KOOLLOOK_DJANK_ROOT=str(self.repo),
            KOOLLOOK_DJANK_NO_CONFIG="1",
            KOOLLOOK_DJANK_NO_DBUS="1",
            KOOLLOOK_DJANK_ALLOW_ROOT="1",
            DJANK_STUB_LOG=str(self.stub_log),
        )
        # Installed targets, mirroring the script's XDG layout.
        self.dst_effect = self.data / "kwin/effects" / EFFECT
        self.dst_helper = self.data / "kwin/scripts" / HELPER
        self.dst_plasmoid = self.data / "plasma/plasmoids" / PLASMOID
        self.dst_bundle = self.data / "koollook/djank-animation"
        self.dst_thoughts = self.config / "koollook/djank-thoughts.json"
        self.backup_root = self.state / "koollook/djank-animation-backup"

    def run_deploy(self, *args, env=None):
        return subprocess.run(
            ["bash", str(DEPLOY), *args],
            capture_output=True, text=True,
            env=env if env is not None else self.env)

    def assert_ok(self, result):
        self.assertEqual(result.returncode, 0,
                         result.stdout + result.stderr)
        return result

    def fake_tool(self, name, log_name):
        """A PATH tool that records its argv, one line per call."""
        log = Path(self._tmp.name) / log_name
        script = write(self.fake_bin / name,
                       "#!/bin/sh\n"
                       f'printf "%s\\n" "$*" >> "{log}"\n')
        script.chmod(0o755)
        return log

    def env_with_fake_bin(self, **overrides):
        env = dict(self.env, PATH=f"{self.fake_bin}:{os.environ['PATH']}")
        env.update(overrides)
        return env

    def backups(self):
        if not self.backup_root.is_dir():
            return []
        return sorted(p for p in self.backup_root.iterdir() if p.is_dir())


class StaticContractTest(unittest.TestCase):
    def test_bash_syntax_and_spdx(self):
        r = subprocess.run(["bash", "-n", str(DEPLOY)],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        text = DEPLOY.read_text(encoding="utf-8")
        self.assertIn("# SPDX-License-Identifier: MIT", text)
        self.assertIn("set -euo pipefail", text)

    def test_no_direct_sh_invocation(self):
        # Snapshot pushes strip exec bits: any .sh the script runs must
        # go through bash. Flag command-position .sh paths not preceded
        # by bash, and ./script.sh forms anywhere.
        text = DEPLOY.read_text(encoding="utf-8")
        bad = []
        for lineno, line in enumerate(text.splitlines(), 1):
            stripped = line.strip()
            if stripped.startswith("#"):
                continue
            if re.search(r"(?<![\w/.-])\./[\w./-]*\.sh\b", line):
                bad.append((lineno, line))
            elif re.match(r'^"?\$?\{?[A-Za-z_][\w}]*"?/[\w./-]*\.sh\b',
                          stripped):
                bad.append((lineno, line))
        self.assertEqual(bad, [])
        # Negative fixture: the scanner must catch a direct invocation.
        self.assertTrue(re.search(r"(?<![\w/.-])\./[\w./-]*\.sh\b",
                                  "./scripts/install.sh"))
        self.assertTrue(re.match(
            r'^"?\$?\{?[A-Za-z_][\w}]*"?/[\w./-]*\.sh\b',
            '"$ROOT/scripts/install.sh"'))

    def test_help_lists_subcommands(self):
        r = subprocess.run(["bash", str(DEPLOY), "help"],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)
        for cmd in ("build", "preview", "edit", "watch", "install",
                    "uninstall", "rollback", "status"):
            self.assertIn(cmd, r.stdout)


class InstallTest(DeployFixture):
    def test_dry_run_writes_nothing_and_prints_plan(self):
        r = self.assert_ok(self.run_deploy(
            "install", "--dry-run", "--assistant"))
        for target in (self.dst_effect, self.dst_helper, self.dst_plasmoid,
                       self.dst_bundle, self.dst_thoughts,
                       self.data / "dbus-1/services"
                       / "org.koollook.DjankAssistant.service",
                       self.config / "systemd/user"
                       / "koollook-djank-assistant.service",
                       self.config / "autostart"
                       / "koollook-djank-assistant.desktop"):
            self.assertIn(str(target), r.stdout)
        self.assertIn("koollook_djankEnabled", r.stdout)
        self.assertIn("dry-run: nothing was written", r.stdout)
        for root in (self.data, self.config, self.state, self.home):
            self.assertFalse(root.exists() and any(root.rglob("*")),
                             f"dry-run wrote under {root}")
        self.assertFalse(self.stub_log.exists(),
                         "dry-run must not run the animation CLI")

    def test_install_lands_in_xdg_spots_with_backup(self):
        r = self.assert_ok(self.run_deploy("install", "--assistant"))
        self.assertTrue((self.dst_effect / "metadata.json").is_file())
        self.assertTrue(
            (self.dst_effect / "contents/code/main.qml").is_file())
        self.assertTrue((self.dst_helper / "metadata.json").is_file())
        self.assertTrue((self.dst_plasmoid / "metadata.json").is_file())
        self.assertTrue((self.dst_bundle / "poses/peek.svg").is_file())
        self.assertTrue(
            (self.dst_bundle / "animations/wave.lottie.json").is_file())
        # Built bundle output rides along; editor build tree does not.
        self.assertTrue((self.dst_bundle / "build/bundle.json").is_file())
        self.assertFalse((self.dst_bundle / "editor/build").exists())
        self.assertTrue((self.data / "koollook/djank-assistant"
                         / "djank-assistant.py").is_file())
        self.assertTrue((self.data / "dbus-1/services"
                         / "org.koollook.DjankAssistant.service").is_file())
        self.assertTrue((self.config / "systemd/user"
                         / "koollook-djank-assistant.service").is_file())
        self.assertTrue((self.config / "autostart"
                         / "koollook-djank-assistant.desktop").is_file())
        self.assertEqual(
            json.loads(self.dst_thoughts.read_text(encoding="utf-8")),
            {"thoughts": ["repo default"]})
        backups = self.backups()
        self.assertEqual(len(backups), 1, r.stdout)
        manifest = (backups[0] / "manifest.txt").read_text(encoding="utf-8")
        self.assertIn(str(self.dst_effect), manifest)
        self.assertIn("absent", manifest)  # first install: nothing there
        self.assertTrue((backups[0] / "kwinrc-keys.txt").is_file())
        stub_calls = self.stub_log.read_text(encoding="utf-8")
        self.assertIn("validate", stub_calls)
        self.assertIn("build --out", stub_calls)

    def test_assistant_alt_source_filenames(self):
        # Assistant track's shorter source names install to the fixed
        # target names.
        assistant = self.repo / "shared/djank-assistant"
        (assistant / "koollook-djank-assistant.service").rename(
            assistant / "djank-assistant.service")
        (assistant / "koollook-djank-assistant.desktop").rename(
            assistant / "djank-assistant-autostart.desktop")
        self.assert_ok(self.run_deploy("install", "--assistant"))
        self.assertTrue((self.config / "systemd/user"
                         / "koollook-djank-assistant.service").is_file())
        self.assertTrue((self.config / "autostart"
                         / "koollook-djank-assistant.desktop").is_file())

    def test_reinstall_never_overwrites_user_thoughts(self):
        self.assert_ok(self.run_deploy("install"))
        write(self.dst_thoughts, '{"thoughts": ["mine"]}\n')
        r = self.assert_ok(self.run_deploy("install"))
        self.assertIn("never overwritten", r.stdout)
        self.assertEqual(self.dst_thoughts.read_text(encoding="utf-8"),
                         '{"thoughts": ["mine"]}\n')
        self.assertEqual(len(self.backups()), 2)

    def test_uninstall_keeps_thoughts_and_backup(self):
        self.assert_ok(self.run_deploy("install", "--assistant"))
        r = self.assert_ok(self.run_deploy("uninstall", "--dry-run"))
        self.assertIn("dry-run: nothing was written", r.stdout)
        self.assertTrue(self.dst_effect.is_dir())
        self.assert_ok(self.run_deploy("uninstall"))
        for gone in (self.dst_effect, self.dst_helper, self.dst_plasmoid,
                     self.dst_bundle,
                     self.data / "koollook/djank-assistant",
                     self.data / "dbus-1/services"
                     / "org.koollook.DjankAssistant.service",
                     self.config / "systemd/user"
                     / "koollook-djank-assistant.service",
                     self.config / "autostart"
                     / "koollook-djank-assistant.desktop"):
            self.assertFalse(gone.exists(), gone)
        self.assertTrue(self.dst_thoughts.is_file())
        self.assertEqual(len(self.backups()), 1)
        # Uninstall again: clean no-op, not an error.
        self.assert_ok(self.run_deploy("uninstall"))

    def test_rollback_restores_previous_install(self):
        self.assert_ok(self.run_deploy("install"))
        main_qml = self.dst_effect / "contents/code/main.qml"
        self.assertEqual(main_qml.read_text(encoding="utf-8"), "// effect v1\n")
        # Repo moves on; second install backs up v1, installs v2.
        write(self.repo / "kwin/effects" / EFFECT / "contents/code/main.qml",
              "// effect v2\n")
        self.assert_ok(self.run_deploy("install"))
        self.assertEqual(main_qml.read_text(encoding="utf-8"), "// effect v2\n")
        self.assert_ok(self.run_deploy("rollback"))
        self.assertEqual(main_qml.read_text(encoding="utf-8"), "// effect v1\n")
        self.assertTrue((self.dst_plasmoid / "metadata.json").is_file())

    def test_avatar_and_splash_install_status_rollback(self):
        splash = (self.data / "plasma/look-and-feel"
                  / "org.koollook.desktop/contents/splash")
        (splash / "images").mkdir(parents=True)
        write(splash / "Splash.qml", "// splash\n")
        r = self.assert_ok(self.run_deploy(
            "install", "--dry-run", "--assistant"))
        self.assertIn("avatar animations", r.stdout)
        self.assertIn("splash waking", r.stdout)
        self.assertFalse((self.dst_bundle / "avatar").exists())
        self.assert_ok(self.run_deploy("install", "--assistant"))
        avatar = self.dst_bundle / "avatar"
        for name in ("waking", "working-waiting",
                     "making-something", "milestone-level-up",
                     "idle-connecting", "djank-wink"):
            self.assertTrue(
                (avatar / (name + "-transparent.webm")).is_file(),
                name)
        self.assertTrue((avatar / "djank-transparent.png").is_file())
        self.assertTrue(
            (splash / "images/waking-transparent.webm").is_file())
        r = self.assert_ok(self.run_deploy("status"))
        self.assertIn("avatar animations: 7/7", r.stdout)
        self.assertIn("splash waking: present", r.stdout)
        self.assert_ok(self.run_deploy("rollback"))
        self.assertFalse(avatar.exists())
        self.assertFalse(
            (splash / "images/waking-transparent.webm").exists())
        self.assertTrue((splash / "Splash.qml").is_file())

    def test_rollback_without_backup_refuses(self):
        r = self.run_deploy("rollback")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("no backup", r.stderr)

    def test_downgrade_refused_then_force(self):
        self.assert_ok(self.run_deploy("install"))
        write_metadata(self.dst_plasmoid, PLASMOID, "9.9.9")
        before = (self.dst_effect / "contents/code/main.qml").read_bytes()
        r = self.run_deploy("install")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("Refusing to downgrade", r.stderr)
        self.assertIn(PLASMOID, r.stderr)
        self.assertIn("--force", r.stderr)
        # Refusal changed nothing.
        meta = json.loads((self.dst_plasmoid / "metadata.json")
                          .read_text(encoding="utf-8"))
        self.assertEqual(meta["KPlugin"]["Version"], "9.9.9")
        self.assertEqual(
            (self.dst_effect / "contents/code/main.qml").read_bytes(), before)
        self.assert_ok(self.run_deploy("install", "--force"))
        meta = json.loads((self.dst_plasmoid / "metadata.json")
                          .read_text(encoding="utf-8"))
        self.assertEqual(meta["KPlugin"]["Version"], "1.0.0")

    def test_config_writes_via_kwriteconfig_and_qdbus(self):
        kw_log = self.fake_tool("kwriteconfig6", "kwrite.log")
        qd_log = self.fake_tool("qdbus6", "qdbus.log")
        env = self.env_with_fake_bin()
        del env["KOOLLOOK_DJANK_NO_CONFIG"]
        del env["KOOLLOOK_DJANK_NO_DBUS"]
        self.assert_ok(self.run_deploy("install", env=env))
        kw = kw_log.read_text(encoding="utf-8")
        self.assertIn("--file kwinrc --group Plugins "
                      "--key koollook_djankEnabled true", kw)
        self.assertIn("--group Effect-koollook_djank "
                      f"--key BundlePath {self.dst_bundle}", kw)
        self.assertIn("org.kde.KWin /KWin reconfigure",
                      qd_log.read_text(encoding="utf-8"))
        # --no-enable touches no config at all.
        kw_log.write_text("", encoding="utf-8")
        self.assert_ok(self.run_deploy("install", "--no-enable", env=env))
        self.assertEqual(kw_log.read_text(encoding="utf-8"), "")
        # Uninstall disables.
        self.assert_ok(self.run_deploy("uninstall", env=env))
        self.assertIn("--key koollook_djankEnabled false",
                      kw_log.read_text(encoding="utf-8"))

    def test_status_reports_installed_and_absent(self):
        r = self.assert_ok(self.run_deploy("status"))
        self.assertIn("effect: not installed", r.stdout)
        self.assert_ok(self.run_deploy("install"))
        r = self.assert_ok(self.run_deploy("status"))
        self.assertIn("effect: installed", r.stdout)
        self.assertIn("version 1.0.0", r.stdout)
        self.assertIn("latest backup:", r.stdout)
        self.assertNotIn("<none>", r.stdout)

    @unittest.skipUnless(os.geteuid() == 0, "root refusal needs uid 0")
    def test_root_refused_without_test_override(self):
        env = dict(self.env)
        del env["KOOLLOOK_DJANK_ALLOW_ROOT"]
        r = self.run_deploy("install", env=env)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("without sudo", r.stderr)
        self.assertFalse(self.dst_effect.exists())


class DevLoopTest(DeployFixture):
    def test_build_and_preview(self):
        self.assert_ok(self.run_deploy("build"))
        bundle = self.repo / "shared/djank-animation/build/bundle.json"
        self.assertTrue(bundle.is_file())
        self.assert_ok(self.run_deploy("preview", "wave"))
        preview = (self.repo
                   / "shared/djank-animation/build/preview-wave.html")
        self.assertTrue(preview.is_file())
        calls = self.stub_log.read_text(encoding="utf-8")
        self.assertIn("validate", calls)
        self.assertIn("preview --out", calls)

    def test_rebuild_and_redeploy_replace_generated_build_dir(self):
        # Queen regression: second install died on "output directory
        # shared/djank-animation/build is not empty". The default
        # build dir is generated output: build/install/watch replace
        # it without --force.
        self.assert_ok(self.run_deploy("build"))
        self.assert_ok(self.run_deploy("build"))
        self.assert_ok(self.run_deploy("install", "--assistant"))
        self.assert_ok(self.run_deploy("install", "--assistant"))
        self.assert_ok(self.run_deploy("watch", "--once"))
        self.assert_ok(self.run_deploy("watch", "--once"))
        calls = self.stub_log.read_text(encoding="utf-8")
        self.assertIn("--force", calls)

    def test_custom_build_out_needs_force(self):
        out = Path(self._tmp.name) / "custom-out"
        out.mkdir(parents=True)
        (out / "keep.txt").write_text("mine\n", encoding="utf-8")
        r = self.run_deploy("build", "--out", str(out))
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("not empty", r.stderr)
        self.assertTrue((out / "keep.txt").is_file())
        self.assert_ok(self.run_deploy(
            "build", "--out", str(out), "--force"))
        self.assertFalse((out / "keep.txt").exists())
        self.assertTrue((out / "bundle.json").is_file())

    def test_edit_glaxnimate_records_lottie_path(self):
        log = self.fake_tool("glaxnimate", "glaxnimate.log")
        self.assert_ok(self.run_deploy(
            "edit", "wave", "--tool", "glaxnimate",
            env=self.env_with_fake_bin()))
        recorded = log.read_text(encoding="utf-8").strip()
        self.assertTrue(
            recorded.endswith("shared/djank-animation/animations/"
                              "wave.lottie.json"), recorded)

    def test_edit_inkscape_peek_fallback(self):
        log = self.fake_tool("inkscape", "inkscape.log")
        r = self.assert_ok(self.run_deploy(
            "edit", "nosuchpose", "--tool", "inkscape",
            env=self.env_with_fake_bin()))
        self.assertIn("peek.svg", r.stdout)
        recorded = log.read_text(encoding="utf-8").strip()
        self.assertTrue(recorded.endswith("poses/peek.svg"), recorded)
        # Named pose that exists opens itself, no fallback.
        self.assert_ok(self.run_deploy(
            "edit", "wave", "--tool", "inkscape",
            env=self.env_with_fake_bin()))
        lines = log.read_text(encoding="utf-8").strip().splitlines()
        self.assertTrue(lines[-1].endswith("poses/wave.svg"), lines)

    def test_edit_missing_tool_hint_and_nonzero(self):
        # Minimal PATH farm: every tool the script needs except the
        # editors, so "missing" is deterministic on any machine.
        farm = Path(self._tmp.name) / "farm-bin"
        farm.mkdir()
        for tool in ("bash", "id", "dirname", "date", "mkdir", "cp", "rm",
                     "cat", "python3", "find", "sleep", "head"):
            src = shutil.which(tool)
            self.assertIsNotNone(src, tool)
            (farm / tool).symlink_to(src)
        env = dict(self.env, PATH=str(farm))
        r = self.run_deploy("edit", "wave", "--tool", "glaxnimate", env=env)
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("glaxnimate not found", r.stderr)
        self.assertIn(
            "sudo pacman -S glaxnimate inkscape krita "
            "qt6-declarative cmake", r.stderr)

    def test_watch_once_rebuilds_without_installing(self):
        self.assert_ok(self.run_deploy("watch", "--once"))
        calls = self.stub_log.read_text(encoding="utf-8")
        self.assertIn("validate", calls)
        self.assertIn("build --out", calls)
        self.assertIn("preview --out", calls)
        self.assertTrue((self.repo / "shared/djank-animation/build"
                         / "preview.html").is_file())
        self.assertFalse(self.dst_effect.exists())

    def test_watch_once_deploy_installs(self):
        self.assert_ok(self.run_deploy("watch", "--once", "--deploy"))
        self.assertTrue((self.dst_effect / "metadata.json").is_file())
        self.assertTrue((self.dst_bundle / "build/bundle.json").is_file())

    def test_watch_rejects_bad_interval(self):
        r = self.run_deploy("watch", "--interval", "soon")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("--interval", r.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
