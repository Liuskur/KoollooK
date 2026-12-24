#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""Contract tests for the existing 5-second DJänk avatar animations.

Covers: manifest inventory/state coverage (all four named by Rait
plus idle-connecting and wink, every assistant/Booth/tools state
mapped, EN+ET labels, bounded loops), parity of the loops table
embedded in plasmoid/editor/mascot QML and the assistant helper's
Booth mapping, deploy/package asset lists naming exactly the
manifest deployFiles, splash Loader wiring, and negative cases for
the manifest validator. Binaries live in theme/mascot/avatar/ and
are not in this partial tree, so file existence is asserted via
the manifest/deploy/package lists, not the local filesystem.
Runtime playback on Plasma 6.8 is NOT covered (Queen pass).
"""
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "shared/djank-animation/avatar-animations.json"
FOUR = ("waking", "working-waiting", "making-something",
        "milestone-level-up")
ALL = FOUR + ("idle-connecting", "djank-wink")


def load_module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def manifest():
    return json.loads(MANIFEST.read_text(encoding="utf-8"))


class ManifestTest(unittest.TestCase):
    def test_inventory_exact(self):
        data = manifest()
        self.assertEqual(set(data["animations"]), set(ALL))
        for name in ALL:
            entry = data["animations"][name]
            self.assertEqual(entry["durationSec"], 5.0, name)
            self.assertEqual(entry["fps"], 24, name)
            self.assertEqual(entry["frames"], 120, name)
            for variant in ("white", "black", "transparent"):
                self.assertTrue(entry["variants"][variant], name)
                self.assertGreater(entry["sizes"][variant], 0, name)
            self.assertTrue(entry["label"]["en"], name)
            self.assertTrue(entry["label"]["et"], name)
        # Spot-check ffprobe-verified sizes (repo main 1c531b8).
        self.assertEqual(
            data["animations"]["waking"]["sizes"]["transparent"],
            351231)
        self.assertEqual(
            data["animations"]["milestone-level-up"]["sizes"]
            ["transparent"], 677179)

    def test_all_four_used_and_every_state_mapped(self):
        data = manifest()
        cli = load_module("djank_animation",
                          ROOT / "scripts/djank_animation.py")
        self.assertEqual(cli.validate_avatar_manifest(data), [])
        used = {v for group in data["states"].values()
                for v in group.values() if v}
        for name in ALL:
            self.assertIn(name, used)
        booth = data["states"]["booth"]
        self.assertEqual(booth["track-started"],
                         "milestone-level-up")
        self.assertIsNone(booth["beat"])
        self.assertIsNone(booth["error"])
        self.assertEqual(booth["recording-started"],
                         "making-something")
        self.assertEqual(booth["recording-stopped"],
                         "milestone-level-up")

    def test_validator_negative_cases(self):
        cli = load_module("djank_animation",
                          ROOT / "scripts/djank_animation.py")
        data = manifest()
        broken = json.loads(json.dumps(data))
        broken["animations"]["waking"]["durationSec"] = 4.0
        self.assertTrue(cli.validate_avatar_manifest(broken))
        broken = json.loads(json.dumps(data))
        del broken["states"]["booth"]["clipping"]
        self.assertTrue(cli.validate_avatar_manifest(broken))
        broken = json.loads(json.dumps(data))
        for group in broken["states"].values():
            for key, value in group.items():
                if value == "djank-wink":
                    group[key] = None
        errs = cli.validate_avatar_manifest(broken)
        self.assertTrue(any("djank-wink" in e for e in errs), errs)


class ParityTest(unittest.TestCase):
    def loops_in(self, path):
        text = Path(path).read_text(encoding="utf-8")
        found = dict(re.findall(
            r'"(waking|working-waiting|making-something|'
            r'milestone-level-up|idle-connecting|djank-wink)":\s*(\d)',
            text))
        return {k: int(v) for k, v in found.items()}

    def test_qml_loops_parity(self):
        want = {name: manifest()["animations"][name]["loops"]
                for name in ALL}
        for rel in (
                "plasmoids/com.koollook.djankassistant/contents/ui/"
                "main.qml",
                "shared/djank-animation/editor/qml/Main.qml",
                "shared/djank-animation/mascot/qml/Main.qml"):
            self.assertEqual(self.loops_in(ROOT / rel), want, rel)

    def test_helper_booth_mapping_parity(self):
        helper = load_module(
            "djank_assistant",
            ROOT / "shared/djank-assistant/djank-assistant.py")
        booth = manifest()["states"]["booth"]
        cases = {
            "track-started": {}, "beat": {}, "clipping": {},
            "stream-live": {}, "error": {},
            "recording": {"state": "started"},
        }
        for event, payload in cases.items():
            key = ("recording-started" if event == "recording"
                   else event)
            self.assertEqual(
                helper.booth_animation(event, payload) or None,
                booth[key], event)
        self.assertEqual(
            helper.booth_animation(
                "recording", {"state": "stopped"}),
            booth["recording-stopped"])
        self.assertEqual(set(helper.AVATAR_ANIMATIONS), set(ALL))

    def test_deploy_and_package_lists(self):
        deploy_files = manifest()["deployFiles"]
        deploy = (ROOT / "scripts/djank-animation-deploy.sh") \
            .read_text(encoding="utf-8")
        package = (ROOT / "scripts/package.sh") \
            .read_text(encoding="utf-8")
        for name in deploy_files:
            self.assertIn(name, deploy)
            self.assertIn("theme/mascot/avatar/" + name, package)
        self.assertIn("avatar animations:", deploy)
        self.assertIn("splash waking", deploy)

    def test_players_loader_isolated_and_bounded(self):
        for rel in (
                "plasmoids/com.koollook.djankassistant/contents/ui/"
                "DjankAvatarPlayer.qml",
                "shared/djank-animation/editor/qml/AvatarPlayer.qml",
                "shared/djank-animation/mascot/qml/AvatarPlayer.qml",
                "theme/look-and-feel/org.koollook.desktop/contents/"
                "splash/DjankSplashAvatar.qml",
                "theme/look-and-feel/org.koollook.light.desktop/"
                "contents/splash/DjankSplashAvatar.qml"):
            text = (ROOT / rel).read_text(encoding="utf-8")
            self.assertIn("import QtMultimedia", text, rel)
            self.assertIn("EndOfMedia", text, rel)
            self.assertIn("muted: true", text, rel)
        for rel in (
                "plasmoids/com.koollook.djankassistant/contents/ui/"
                "main.qml",
                "theme/look-and-feel/org.koollook.desktop/contents/"
                "splash/Splash.qml",
                "theme/look-and-feel/org.koollook.light.desktop/"
                "contents/splash/Splash.qml"):
            text = (ROOT / rel).read_text(encoding="utf-8")
            self.assertNotIn("import QtMultimedia", text, rel)
            self.assertIn("Loader", text, rel)

    def test_splash_waking_and_mascot_playavatar(self):
        for variant in ("org.koollook.desktop",
                        "org.koollook.light.desktop"):
            splash = (ROOT / "theme/look-and-feel" / variant
                      / "contents/splash/Splash.qml") \
                .read_text(encoding="utf-8")
            self.assertIn("images/waking-transparent.webm", splash)
        xml = (ROOT / "shared/djank-animation/mascot/"
               "org.koollook.DjankMascot.xml").read_text(
                   encoding="utf-8")
        self.assertIn('method name="PlayAvatar"', xml)
        cpp = (ROOT / "shared/djank-animation/mascot/src/main.cpp") \
            .read_text(encoding="utf-8")
        self.assertIn("void PlayAvatar", cpp)


class HelperStateTest(unittest.TestCase):
    def run_helper(self, env, *args):
        return subprocess.run(
            [sys.executable,
             str(ROOT / "shared/djank-assistant/djank-assistant.py"),
             *args], capture_output=True, text=True, env=env)

    def test_state_and_entry_animation_round_trip(self):
        with tempfile.TemporaryDirectory() as tmp:
            env = dict(os.environ, HOME=tmp,
                       XDG_STATE_HOME=str(Path(tmp) / "state"))
            r = self.run_helper(env, "state", "making-something",
                                "--ttl", "60")
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(r.stdout.strip(), "making-something")
            r = self.run_helper(
                env, "booth-event", "recording",
                "--json", '{"state": "stopped"}')
            self.assertEqual(r.returncode, 0, r.stderr)
            inbox = json.loads(
                (Path(tmp) / "state/koollook/djank-assistant"
                 / "inbox.json").read_text(encoding="utf-8"))
            self.assertEqual(inbox["state"]["animation"],
                             "making-something")
            self.assertEqual(inbox["entries"][0]["animation"],
                             "milestone-level-up")
            r = self.run_helper(env, "state", "bogus")
            self.assertEqual(r.returncode, 2)
            r = self.run_helper(env, "state", "none")
            self.assertEqual(r.stdout.strip(), "none")
            inbox = json.loads(
                (Path(tmp) / "state/koollook/djank-assistant"
                 / "inbox.json").read_text(encoding="utf-8"))
            self.assertNotIn("state", inbox)
            self.assertEqual(len(inbox["entries"]), 1)

if __name__ == "__main__":
    unittest.main()
