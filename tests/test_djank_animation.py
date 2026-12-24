#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""DJänk animation assets: choreography schema (+ negatives), edge
selection on multi-monitor layouts, sampling/easing, Qt Lottie
subset (+ negative), thoughts EN/ET parity, bundle manifest hashes,
self-contained preview, editor files + JS mirror, pose SVGs."""
import copy
import hashlib
import importlib.util
import json
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
ASSETS = HERE / "shared" / "djank-animation"
sys.path.insert(0, str(HERE / "scripts"))
import djank_animation as da  # noqa: E402
import qml_syntax_check as qml_checker  # noqa: E402

_spec = importlib.util.spec_from_file_location(
    "generate_djank_poses",
    HERE / "scripts" / "generate-djank-poses.py")
poses_gen = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(poses_gen)


def load_choreo(anim):
    return json.loads((ASSETS / "animations"
                       / (anim + ".choreo.json"))
                      .read_text(encoding="utf-8"))


class ChoreoSchemaTest(unittest.TestCase):
    def test_all_shipped_assets_validate(self):
        self.assertEqual(da.validate_tree(ASSETS), [])

    def test_all_animations_present_with_mascot_track(self):
        for anim in da.ANIMATIONS:
            data = load_choreo(anim)
            self.assertEqual(data["id"], anim)
            targets = [t["target"] for t in data["tracks"]]
            self.assertIn("mascot", targets)

    def test_minimize_and_close_grab_then_drag_off_edge(self):
        for anim, axis in (("minimize-drag", "dy"),
                           ("close-drag", "dx")):
            data = load_choreo(anim)
            tracks = {t["target"]: t["keyframes"]
                      for t in data["tracks"]}
            poses = [kf["pose"] for kf in tracks["mascot"]]
            # pops in, grabs the titlebar, then drags
            self.assertEqual(poses[0], "peek")
            self.assertIn("grab", poses)
            self.assertEqual(poses[-1], "drag")
            self.assertLess(poses.index("grab"),
                            poses.index("drag"))
            grab = tracks["mascot"][poses.index("grab")]
            self.assertEqual(grab["anchor"], "window-titlebar")
            # mascot rides the titlebar while the window leaves
            self.assertEqual(tracks["mascot"][-1]["anchor"],
                             "window-titlebar")
            window = tracks["window"]
            self.assertGreater(abs(window[-1][axis]), 800)
            self.assertEqual(window[-1]["opacity"], 0)
            self.assertEqual(window[0][axis], 0)

    def test_negative_cases(self):
        base = load_choreo("pop-in")
        cases = {}

        bad = copy.deepcopy(base)
        bad["tracks"][0]["keyframes"][1]["pose"] = "moonwalk"
        cases["unknown pose"] = bad

        bad = copy.deepcopy(base)
        bad["tracks"][0]["keyframes"][1]["anchor"] = "ceiling"
        cases["unknown anchor"] = bad

        bad = copy.deepcopy(base)
        bad["tracks"][0]["keyframes"][1]["easing"] = "boing"
        cases["unknown easing"] = bad

        bad = copy.deepcopy(base)
        bad["tracks"][0]["keyframes"][1]["t"] = 1.5
        cases["t out of range"] = bad

        bad = copy.deepcopy(base)
        kfs = bad["tracks"][0]["keyframes"]
        kfs[1]["t"], kfs[2]["t"] = kfs[2]["t"], kfs[1]["t"]
        cases["unsorted keyframes"] = bad

        bad = copy.deepcopy(base)
        bad["tracks"][0]["keyframes"][0]["t"] = 0.1
        cases["first t not 0"] = bad

        bad = copy.deepcopy(base)
        bad["tracks"][0]["keyframes"][-1]["opacity"] = 2
        cases["opacity out of range"] = bad

        bad = copy.deepcopy(base)
        bad["duratonMs"] = bad.pop("durationMs")  # typo key
        cases["typo key"] = bad

        bad = copy.deepcopy(base)
        bad["edgePreference"] = "diagonal"
        cases["bad edge preference"] = bad

        bad = copy.deepcopy(base)
        bad["tracks"] = [{"target": "window",
                          "keyframes": base["tracks"][0]["keyframes"]}]
        cases["no mascot track"] = bad

        bad = load_choreo("minimize-drag")
        bad["tracks"][1]["keyframes"][0]["pose"] = "idle"
        cases["window pose not null"] = bad

        for name, data in cases.items():
            with self.subTest(case=name):
                self.assertTrue(da.validate_choreo(data),
                                "expected errors for " + name)


class SamplingTest(unittest.TestCase):
    def test_easing_curves(self):
        self.assertEqual(da.easing_value("linear", 0.3), 0.3)
        self.assertAlmostEqual(da.easing_value("ease-in", 0.5), 0.25)
        self.assertAlmostEqual(da.easing_value("ease-out", 0.5), 0.75)
        self.assertAlmostEqual(
            da.easing_value("ease-in-out", 0.5), 0.5)
        self.assertEqual(da.easing_value("step", 0.99), 0.0)
        self.assertEqual(da.easing_value("step", 1.0), 1.0)

    def test_interpolation_and_discrete_pose(self):
        data = load_choreo("minimize-drag")
        start = da.sample_choreo(data, 0)
        self.assertEqual(start["tracks"]["mascot"]["pose"], "peek")
        self.assertEqual(start["tracks"]["mascot"]["opacity"], 0)
        mid = da.sample_choreo(data, 0.5)
        mascot = mid["tracks"]["mascot"]
        self.assertEqual(mascot["pose"], "grab")
        self.assertEqual(mascot["anchor"], "window-titlebar")
        self.assertGreater(mascot["scale"], 1.0)
        self.assertLess(mascot["scale"], 1.04)
        end = da.sample_choreo(data, 1)
        self.assertEqual(end["tracks"]["window"]["opacity"], 0)
        self.assertEqual(end["elapsedMs"], data["durationMs"])

    def test_anchor_blend_between_keyframes(self):
        data = load_choreo("minimize-drag")
        # 0.15 (screen-edge) -> 0.35 (window-titlebar) segment
        s = da.sample_choreo(data, 0.25)["tracks"]["mascot"]
        self.assertEqual(s["anchor"], "screen-edge")
        self.assertEqual(s["nextAnchor"], "window-titlebar")
        self.assertGreater(s["anchorBlend"], 0)
        self.assertLess(s["anchorBlend"], 1)

    def test_sample_rejects_bad_t(self):
        with self.assertRaises(ValueError):
            da.sample_choreo(load_choreo("peek"), 1.2)


class EdgeSelectionTest(unittest.TestCase):
    SCREENS = [
        {"id": "main", "x": 0, "y": 0, "width": 1920, "height": 1080},
        {"id": "right", "x": 1920, "y": 0, "width": 1920,
         "height": 1080},
    ]
    WINDOW = {"x": 400, "y": 200, "width": 800, "height": 600}

    def test_adjacent_edge_excluded(self):
        out = da.choose_edge({"screens": self.SCREENS,
                              "window": self.WINDOW,
                              "preference": "right"})
        self.assertEqual(out["screen"], "main")
        self.assertIn("right", out["adjacentEdges"])
        self.assertNotIn("right", out["freeEdges"])
        self.assertNotEqual(out["edge"], "right")
        self.assertEqual(out["reason"],
                         "preference-blocked-nearest-free")

    def test_preference_wins_when_free(self):
        out = da.choose_edge({"screens": self.SCREENS,
                              "window": self.WINDOW,
                              "preference": "bottom"})
        self.assertEqual(out["edge"], "bottom")
        self.assertEqual(out["reason"], "preference")

    def test_auto_picks_nearest_free(self):
        # Window centre near the top of a single screen.
        out = da.choose_edge({
            "screens": [self.SCREENS[0]],
            "window": {"x": 800, "y": 0, "width": 400, "height": 200},
            "preference": "auto"})
        self.assertEqual(out["edge"], "top")
        self.assertEqual(out["reason"], "nearest-free")

    def test_window_on_second_screen(self):
        out = da.choose_edge({
            "screens": self.SCREENS,
            "window": {"x": 2400, "y": 200, "width": 800,
                       "height": 600},
            "preference": "left"})
        self.assertEqual(out["screen"], "right")
        self.assertIn("left", out["adjacentEdges"])
        self.assertNotEqual(out["edge"], "left")

    def test_all_adjacent_falls_back_to_bottom(self):
        screens = [
            {"x": 0, "y": 0, "width": 100, "height": 100},
            {"x": 100, "y": 0, "width": 100, "height": 100},
            {"x": -100, "y": 0, "width": 100, "height": 100},
            {"x": 0, "y": 100, "width": 100, "height": 100},
            {"x": 0, "y": -100, "width": 100, "height": 100},
        ]
        out = da.choose_edge({
            "screens": screens,
            "window": {"x": 10, "y": 10, "width": 50, "height": 50},
            "preference": "auto"})
        self.assertEqual(out["freeEdges"], [])
        self.assertEqual(out["edge"], "bottom")
        self.assertEqual(out["reason"], "fallback-bottom")

    def test_stacked_monitors_bottom_adjacent(self):
        screens = [
            {"id": "top", "x": 0, "y": 0, "width": 1920,
             "height": 1080},
            {"id": "below", "x": 0, "y": 1080, "width": 1920,
             "height": 1080},
        ]
        out = da.choose_edge({"screens": screens,
                              "window": self.WINDOW,
                              "preference": "bottom"})
        self.assertIn("bottom", out["adjacentEdges"])
        self.assertNotEqual(out["edge"], "bottom")

    def test_invalid_request_rejected(self):
        with self.assertRaises(ValueError):
            da.choose_edge({"screens": [], "window": self.WINDOW})
        with self.assertRaises(ValueError):
            da.choose_edge({"screens": self.SCREENS,
                            "window": self.WINDOW,
                            "preference": "diagonal"})


class LottieTest(unittest.TestCase):
    def test_starter_lottie_valid_and_shape_only(self):
        for anim in da.ANIMATIONS:
            data = json.loads((ASSETS / "animations"
                               / (anim + ".lottie.json"))
                              .read_text(encoding="utf-8"))
            self.assertEqual(da.validate_lottie(data, anim), [])
            self.assertTrue(all(layer["ty"] == 4
                                for layer in data["layers"]))
            self.assertEqual(data["assets"], [])
            # starter matches a fresh generation from the choreo
            fresh = da.choreo_to_lottie(load_choreo(anim))
            self.assertEqual(data, fresh, anim)

    def test_text_layer_rejected(self):
        data = da.choreo_to_lottie(load_choreo("pop-in"))
        data["layers"].append({"ty": 5, "nm": "caption",
                               "t": {"d": {"k": []}}})
        errs = da.validate_lottie(data)
        self.assertTrue(any("text" in e for e in errs), errs)

    def test_image_and_expression_rejected(self):
        data = da.choreo_to_lottie(load_choreo("pop-in"))
        bad = copy.deepcopy(data)
        bad["assets"] = [{"id": "img", "p": "x.png"}]
        self.assertTrue(da.validate_lottie(bad))
        bad = copy.deepcopy(data)
        bad["layers"][0]["ks"]["p"]["x"] = "time * 10"
        errs = da.validate_lottie(bad)
        self.assertTrue(any("expression" in e for e in errs), errs)


class ThoughtsTest(unittest.TestCase):
    def test_en_et_parity_and_count(self):
        data = json.loads((ASSETS / "thoughts.json")
                          .read_text(encoding="utf-8"))
        self.assertEqual(da.validate_thoughts(data), [])
        self.assertGreaterEqual(len(data["thoughts"]), 12)
        for thought in data["thoughts"]:
            self.assertTrue(thought["en"].strip())
            self.assertTrue(thought["et"].strip())
            self.assertNotEqual(thought["en"], thought["et"])

    def test_missing_et_rejected(self):
        data = json.loads((ASSETS / "thoughts.json")
                          .read_text(encoding="utf-8"))
        data["thoughts"][0]["et"] = ""
        self.assertTrue(da.validate_thoughts(data))


class BundlePreviewTest(unittest.TestCase):
    def test_bundle_manifest_hashes(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = Path(tmp) / "bundle"
            manifest = da.build_bundle(ASSETS, out)
            on_disk = json.loads((out / "manifest.json")
                                 .read_text(encoding="utf-8"))
            self.assertEqual(manifest, on_disk)
            paths = {e["path"] for e in manifest["files"]}
            for pose in da.POSE_NAMES:
                self.assertIn("poses/%s.svg" % pose, paths)
            for anim in da.ANIMATIONS:
                self.assertIn("animations/%s.choreo.json" % anim,
                              paths)
                self.assertIn("animations/%s.lottie.json" % anim,
                              paths)
            self.assertIn("thoughts.json", paths)
            for entry in manifest["files"]:
                data = (out / entry["path"]).read_bytes()
                self.assertEqual(
                    hashlib.sha256(data).hexdigest(),
                    entry["sha256"], entry["path"])
                self.assertEqual(len(data), entry["size"])
            # deterministic: rebuilding gives the same manifest
            out2 = Path(tmp) / "bundle2"
            self.assertEqual(da.build_bundle(ASSETS, out2), manifest)
            # refuses to clobber without force
            with self.assertRaises(ValueError):
                da.build_bundle(ASSETS, out)

    def test_preview_self_contained(self):
        page = da.render_preview(ASSETS)
        for anim in da.ANIMATIONS:
            self.assertIn(anim, page)
        for pose in da.POSE_NAMES:
            self.assertIn('id="pose-%s"' % pose, page)
        self.assertIn('id="scrub"', page)
        self.assertIn('id="window"', page)
        self.assertIn('id="edge"', page)
        # no external references of any kind
        self.assertNotIn("http://", page)
        self.assertNotIn("https://", page)
        self.assertNotIn("src=", page.replace('id="scrub"', ""))
        self.assertIsNone(re.search(r"<link|<img|url\(", page))


class PoseSvgTest(unittest.TestCase):
    def test_poses_well_formed_with_named_groups(self):
        for pose in da.POSE_NAMES:
            text = (ASSETS / "poses" / (pose + ".svg")) \
                .read_text(encoding="utf-8")
            root = ET.fromstring(text)  # well-formed XML
            self.assertEqual(root.get("viewBox"), "0 0 256 256")
            ids = {el.get("id") for el in root.iter()
                   if el.get("id")}
            for needed in ("ears", "head", "face", "headphones",
                           "body", "arm-left", "arm-right"):
                self.assertIn(needed, ids, pose)
            self.assertEqual(
                da.validate_pose_svg(text, pose + ".svg"), [])

    def test_sunglasses_variant_differs(self):
        for pose in da.POSES:
            plain = (ASSETS / "poses" / (pose + ".svg")) \
                .read_text(encoding="utf-8")
            shades = (ASSETS / "poses"
                      / (pose + "-sunglasses.svg")) \
                .read_text(encoding="utf-8")
            self.assertNotEqual(plain, shades, pose)
            self.assertIn('id="sunglasses"', shades)
            self.assertNotIn('id="sunglasses"', plain)

    def test_generator_deterministic_and_matches_disk(self):
        generated = poses_gen.all_poses()
        self.assertEqual(generated, poses_gen.all_poses())
        self.assertEqual(len(generated), 16)
        for name, text in generated.items():
            self.assertEqual(
                (ASSETS / "poses" / name).read_text(
                    encoding="utf-8"), text, name)


class EditorTest(unittest.TestCase):
    EDITOR = ASSETS / "editor"

    def test_editor_files_exist(self):
        for rel in ("CMakeLists.txt", "src/main.cpp",
                    "qml/Main.qml", "qml/choreo.js"):
            self.assertTrue((self.EDITOR / rel).exists(), rel)
        cmake = (self.EDITOR / "CMakeLists.txt") \
            .read_text(encoding="utf-8")
        self.assertIn("Qt6", cmake)
        self.assertIn("Quick", cmake)
        self.assertIn("CMAKE_CXX_STANDARD 23", cmake)
        cpp = (self.EDITOR / "src/main.cpp") \
            .read_text(encoding="utf-8")
        for marker in ("class FileIO", "readFile", "writeFile",
                       "initialFile", "posesDir"):
            self.assertIn(marker, cpp)

    def test_editor_qml_passes_repo_checker(self):
        main_qml = self.EDITOR / "qml" / "Main.qml"
        self.assertEqual(
            qml_checker.check(main_qml.read_text(encoding="utf-8"),
                              str(main_qml)), [])
        text = main_qml.read_text(encoding="utf-8")
        for marker in ("Slider", "ListView", "ComboBox", "SpinBox",
                       "Image", "validateChoreo", "writeFile",
                       "Reload", "Save"):
            self.assertIn(marker, text)

    def test_choreo_js_logic_markers(self):
        js = (self.EDITOR / "qml" / "choreo.js") \
            .read_text(encoding="utf-8")
        for marker in ("function validateChoreo",
                       "function sampleChoreo",
                       "function sampleTrack",
                       "function chooseEdge",
                       "function easingValue",
                       "function anchorPoint",
                       "function addKeyframe",
                       "function removeKeyframe"):
            self.assertIn(marker, js)

    def test_choreo_js_mirror_matches_python(self):
        node = shutil.which("node")
        if node is None:
            self.skipTest("node not available")
        script = """
const fs = require("fs");
let src = fs.readFileSync(process.argv[1], "utf8")
    .replace(".pragma library", "");
eval(src);
const choreo = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
const bad = JSON.parse(JSON.stringify(choreo));
bad.tracks[0].keyframes[1].pose = "moonwalk";
console.log(JSON.stringify({
    valid: validateChoreo(choreo),
    invalid: validateChoreo(bad).length > 0,
    sample: sampleChoreo(choreo, 0.5).tracks.mascot,
    edge: chooseEdge({screens: [
        {id: "a", x: 0, y: 0, width: 1920, height: 1080},
        {id: "b", x: 1920, y: 0, width: 1920, height: 1080}],
        window: {x: 400, y: 200, width: 800, height: 600},
        preference: "right"})
}));
"""
        out = subprocess.run(
            [node, "-e", script,
             str(self.EDITOR / "qml" / "choreo.js"),
             str(ASSETS / "animations"
                 / "minimize-drag.choreo.json")],
            capture_output=True, text=True)
        self.assertEqual(out.returncode, 0, out.stderr)
        got = json.loads(out.stdout)
        self.assertEqual(got["valid"], [])
        self.assertTrue(got["invalid"])
        py_sample = da.sample_choreo(load_choreo("minimize-drag"),
                                     0.5)["tracks"]["mascot"]
        for field in ("pose", "anchor", "nextAnchor"):
            self.assertEqual(got["sample"][field], py_sample[field])
        for field in ("dx", "dy", "scale", "opacity", "rotation",
                      "anchorBlend"):
            self.assertAlmostEqual(got["sample"][field],
                                   py_sample[field], places=5)
        py_edge = da.choose_edge({
            "screens": [
                {"id": "a", "x": 0, "y": 0, "width": 1920,
                 "height": 1080},
                {"id": "b", "x": 1920, "y": 0, "width": 1920,
                 "height": 1080}],
            "window": {"x": 400, "y": 200, "width": 800,
                       "height": 600},
            "preference": "right"})
        self.assertEqual(got["edge"]["edge"], py_edge["edge"])
        self.assertEqual(got["edge"]["reason"], py_edge["reason"])


class CliTest(unittest.TestCase):
    def run_cli(self, *argv):
        return subprocess.run(
            [sys.executable,
             str(HERE / "scripts" / "djank_animation.py"), *argv],
            capture_output=True, text=True)

    def test_validate_list_sample_edge(self):
        out = self.run_cli("validate")
        self.assertEqual(out.returncode, 0, out.stderr)
        out = self.run_cli("list", "--json")
        self.assertEqual(out.returncode, 0, out.stderr)
        info = json.loads(out.stdout)
        self.assertEqual(len(info["animations"]), 6)
        self.assertEqual(len(info["poses"]), 16)
        out = self.run_cli("sample", "close-drag", "--t", "1")
        self.assertEqual(out.returncode, 0, out.stderr)
        sample = json.loads(out.stdout)
        self.assertEqual(sample["tracks"]["window"]["opacity"], 0)
        out = self.run_cli(
            "edge", "--json",
            json.dumps({"screens": [{"x": 0, "y": 0, "width": 1920,
                                     "height": 1080}],
                        "window": {"x": 400, "y": 200, "width": 800,
                                   "height": 600},
                        "preference": "bottom"}))
        self.assertEqual(out.returncode, 0, out.stderr)
        self.assertEqual(json.loads(out.stdout)["edge"], "bottom")

    def test_validate_negative_file_exit_1(self):
        with tempfile.TemporaryDirectory() as tmp:
            bad = Path(tmp) / "pop-in.choreo.json"
            data = load_choreo("pop-in")
            data["tracks"][0]["keyframes"][0]["pose"] = "nope"
            bad.write_text(json.dumps(data), encoding="utf-8")
            out = self.run_cli("validate", str(bad))
            self.assertEqual(out.returncode, 1)
            self.assertIn("pose", out.stderr)

    def test_build_and_preview_cli(self):
        with tempfile.TemporaryDirectory() as tmp:
            out = self.run_cli("build", "--out",
                               str(Path(tmp) / "bundle"))
            self.assertEqual(out.returncode, 0, out.stderr)
            self.assertTrue((Path(tmp) / "bundle"
                             / "manifest.json").exists())
            out = self.run_cli("preview", "--out",
                               str(Path(tmp) / "preview.html"))
            self.assertEqual(out.returncode, 0, out.stderr)
            page = (Path(tmp) / "preview.html") \
                .read_text(encoding="utf-8")
            self.assertIn("minimize-drag", page)
            self.assertNotIn("https://", page)

    def test_pose_generator_check_cli(self):
        out = subprocess.run(
            [sys.executable,
             str(HERE / "scripts" / "generate-djank-poses.py"),
             "--check"],
            capture_output=True, text=True)
        self.assertEqual(out.returncode, 0, out.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
