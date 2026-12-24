#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""Contract + unit tests for the DJänk KWin effect and companion script.

Layout under test (phase-1 split: JS effect transforms the window,
companion script computes the free edge and triggers the mascot helper):

    kwin/effects/koollook_djank/{metadata.json,README.md,
        contents/code/main.js,contents/config/main.xml,contents/ui/config.ui}
    kwin/scripts/koollook_djank_helper/{same shape}

The pure decision/geometry functions are duplicated verbatim in both
main.js files (separate KWin JS contexts, mirrored computation); node
tests run the same fixtures against both copies and assert parity.
Node tests skip cleanly when node is unavailable.
"""
import json
import re
import shutil
import subprocess
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EFFECT_DIR = ROOT / "kwin" / "effects" / "koollook_djank"
SCRIPT_DIR = ROOT / "kwin" / "scripts" / "koollook_djank_helper"
PACKAGES = {
    EFFECT_DIR: ("KWin/Effect", "koollook_djank"),
    SCRIPT_DIR: ("KWin/Script", "koollook_djank_helper"),
}
PACKAGE_FILES = (
    "metadata.json",
    "README.md",
    "contents/code/main.js",
    "contents/config/main.xml",
    "contents/ui/config.ui",
)

# Frozen config contract: entry name -> (type, default). Never rename.
EXPECTED_ENTRIES = {
    "EnableMinimize": ("Bool", "true"),
    "EnableClose": ("Bool", "true"),
    "EnableOpen": ("Bool", "false"),  # open is riskiest: opt-in
    "EnableRestore": ("Bool", "true"),
    "EdgePreference": ("String", "bottom,left,right,top"),
    "SpeedFactor": ("Double", "1.0"),
    "Sunglasses": ("Bool", "true"),
    "CooldownMs": ("Int", "4000"),
    "Probability": ("Double", "1.0"),
    "ReducedMotion": ("String", "follow-system"),
    "RequireMascot": ("Bool", "false"),
    "MascotSizePx": ("Int", "160"),
    "EntranceMs": ("Int", "350"),
    "GrabMs": ("Int", "120"),
    "DragMs": ("Int", "550"),
    "TimelineJson": ("String", ""),
    "OutputLayoutJson": ("String", ""),
    "HelperAlive": ("Bool", "false"),
}
INTERNAL_ENTRIES = {"TimelineJson", "OutputLayoutJson", "HelperAlive"}
KCFG_NS = "{http://www.kde.org/standards/kcfg/1.0}"


def read(package_dir, rel):
    return (package_dir / rel).read_text(encoding="utf-8")


def main_xml_entries(package_dir):
    root = ET.fromstring(read(package_dir, "contents/config/main.xml"))
    entries = {}
    for entry in root.iter(KCFG_NS + "entry"):
        default = entry.find(KCFG_NS + "default")
        entries[entry.get("name")] = (
            entry.get("type"),
            (default.text or "") if default is not None else None,
        )
    return entries


def config_ui_kcfg_names(package_dir):
    root = ET.fromstring(read(package_dir, "contents/ui/config.ui"))
    return {
        widget.get("name")[len("kcfg_"):]
        for widget in root.iter("widget")
        if (widget.get("name") or "").startswith("kcfg_")
    }


def js_defaults_keys(source):
    match = re.search(r"var DJANK_DEFAULTS = \{(.*?)\n\};", source, re.S)
    assert match, "DJANK_DEFAULTS block not found"
    return set(re.findall(r"^\s{4}(\w+):", match.group(1), re.M))


def pure_block(source):
    start = source.index("var DJANK_EDGES")
    end = source.index("// KWin wiring")
    return source[start:end]


class TestPackageLayout(unittest.TestCase):
    def test_files_exist(self):
        for package_dir in PACKAGES:
            for rel in PACKAGE_FILES:
                self.assertTrue((package_dir / rel).is_file(),
                                f"missing {package_dir.name}/{rel}")

    def test_spdx_headers(self):
        for package_dir in PACKAGES:
            for rel in PACKAGE_FILES:
                if rel == "metadata.json":
                    continue  # JSON has no comments; License field covers it
                self.assertIn("SPDX-License-Identifier: MIT",
                              read(package_dir, rel),
                              f"{package_dir.name}/{rel} lacks SPDX header")


class TestMetadataContract(unittest.TestCase):
    def test_metadata(self):
        for package_dir, (structure, plugin_id) in PACKAGES.items():
            with self.subTest(package=plugin_id):
                data = json.loads(read(package_dir, "metadata.json"))
                self.assertEqual(data.get("KPackageStructure"), structure)
                self.assertEqual(data.get("X-Plasma-API"), "javascript")
                self.assertEqual(data.get("X-Plasma-MainScript"), "code/main.js")
                # Spelling flagged uncertain in README; pinned here so a
                # Queen-verified correction is a deliberate change.
                self.assertEqual(data.get("X-KDE-ConfigModule"),
                                 "kcm_kwin4_genericscripted")
                kplugin = data.get("KPlugin") or {}
                self.assertEqual(kplugin.get("Id"), plugin_id)
                self.assertEqual(kplugin.get("Id"), package_dir.name)
                for field in ("Name", "Name[et]", "Description",
                              "Description[et]", "Category", "Website",
                              "BugReportUrl", "Copyright"):
                    self.assertTrue(str(kplugin.get(field, "")).strip(),
                                    f"KPlugin.{field} missing/empty")
                self.assertNotEqual(kplugin["Name"], kplugin["Name[et]"])
                self.assertNotEqual(kplugin["Description"],
                                    kplugin["Description[et]"])
                self.assertEqual(kplugin.get("Version"), "0.1.0")
                self.assertEqual(kplugin.get("License"), "MIT")
                self.assertIs(kplugin.get("EnabledByDefault"), False)
                authors = kplugin.get("Authors") or []
                self.assertIn("Rait Liiv", [a.get("Name") for a in authors])


class TestConfigContract(unittest.TestCase):
    def test_main_xml_entries(self):
        for package_dir in PACKAGES:
            with self.subTest(package=package_dir.name):
                self.assertEqual(main_xml_entries(package_dir),
                                 EXPECTED_ENTRIES)

    def test_schema_identical_in_both_packages(self):
        self.assertEqual(read(EFFECT_DIR, "contents/config/main.xml"),
                         read(SCRIPT_DIR, "contents/config/main.xml"))

    def test_config_ui_widgets_match_user_facing_entries(self):
        expected = set(EXPECTED_ENTRIES) - INTERNAL_ENTRIES
        for package_dir in PACKAGES:
            with self.subTest(package=package_dir.name):
                names = config_ui_kcfg_names(package_dir)
                self.assertTrue(names <= set(EXPECTED_ENTRIES),
                                f"kcfg_ names outside schema: {names}")
                self.assertEqual(names, expected)

    def test_js_readconfig_keys_subset_of_schema(self):
        for package_dir in PACKAGES:
            with self.subTest(package=package_dir.name):
                source = read(package_dir, "contents/code/main.js")
                # Config is read by iterating DJANK_DEFAULTS keys, plus any
                # literal readConfig("Key", ...) call sites.
                keys = js_defaults_keys(source)
                keys |= set(re.findall(r'readConfig\(\s*"(\w+)"', source))
                self.assertTrue(keys <= set(EXPECTED_ENTRIES),
                                f"JS config keys outside schema: {keys}")
                self.assertEqual(js_defaults_keys(source),
                                 set(EXPECTED_ENTRIES))


class TestStaticGuards(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.effect_js = read(EFFECT_DIR, "contents/code/main.js")
        cls.script_js = read(SCRIPT_DIR, "contents/code/main.js")

    def test_no_random_decision(self):
        for source in (self.effect_js, self.script_js):
            self.assertNotIn("Math.random", source)

    def test_effect_has_no_dbus(self):
        # No D-Bus in the scripted-effect context at all.
        self.assertNotIn("callDBus", self.effect_js)

    def test_script_dbus_contract(self):
        for needle in (
            'callDBus("org.koollook.DjankAssistant", '
            '"/org/koollook/DjankAssistant"',
            '"org.koollook.DjankAssistant", "SetOutputLayout"',
            'callDBus("org.koollook.DjankMascot", '
            '"/org/koollook/DjankMascot"',
            '"org.koollook.DjankMascot", "Play"',
            'workspace.isEffectActive("koollook_djank")',
            "registerShortcut",
            "screensChanged",
        ):
            self.assertIn(needle, self.script_js)

    def test_grab_never_forced(self):
        self.assertRegex(self.effect_js, r"effect\.grab\(w, role, false\)")
        self.assertNotRegex(self.effect_js, r"\.grab\([^)]*,\s*true\)")

    def test_context_guards_and_node_export(self):
        self.assertIn('typeof effects !== "undefined"', self.effect_js)
        self.assertIn('typeof workspace !== "undefined"', self.script_js)
        for source in (self.effect_js, self.script_js):
            self.assertIn('typeof module !== "undefined" && module.exports',
                          source)

    def test_pure_block_identical(self):
        self.assertEqual(pure_block(self.effect_js),
                         pure_block(self.script_js))

    def test_effect_wiring_surface(self):
        for needle in ("windowAdded", "windowClosed", "windowMinimized",
                       "windowUnminimized", "minimizedChanged",
                       "stackingOrder", "animationEnded",
                       "effects.animationTimeFactor",
                       "WindowMinimizedGrabRole", "WindowClosedGrabRole",
                       "WindowAddedGrabRole", "WindowUnminimizedGrabRole",
                       "Effect.Translation", "Effect.Opacity",
                       "skipsCloseAnimation"):
            self.assertIn(needle, self.effect_js)


NODE_HARNESS = r"""
"use strict";
const effect = require(process.argv[2]);
const script = require(process.argv[3]);

function battery(m) {
    const single = [{x:0,y:0,width:1920,height:1080}];
    const win = {x:100,y:100,width:800,height:600};
    const dual = [single[0], {x:1920,y:0,width:1920,height:1080}];
    // Right neighbour covers only the lower half of the shared edge.
    const partial = [single[0], {x:1920,y:540,width:1920,height:540}];
    const surrounded = [
        {x:1000,y:1000,width:1000,height:1000},
        {x:0,y:1000,width:1000,height:1000},
        {x:2000,y:1000,width:1000,height:1000},
        {x:1000,y:0,width:1000,height:1000},
        {x:1000,y:2000,width:1000,height:1000}
    ];
    const centreWin = {x:1200,y:1200,width:600,height:600};
    let hashHits = 0;
    for (let i = 0; i < 200; i++) {
        if (m.hashDecision("app|title " + i, "close", 1700000000, 0.5)) hashHits++;
    }
    return {
        edgeSingle: m.chooseFreeEdge(single, win, "bottom,left,right,top"),
        edgeRightAdjacent: m.chooseFreeEdge(dual, win, "right,bottom,left,top"),
        edgeSegmentFree: m.chooseFreeEdge(
            partial, {x:100,y:100,width:800,height:300}, "right,bottom"),
        edgeSegmentBlocked: m.chooseFreeEdge(
            partial, {x:100,y:600,width:800,height:300}, "right,bottom"),
        edgeAllAdjacentFallback: m.chooseFreeEdge(
            surrounded, centreWin, "left,right,top,bottom"),
        edgePreferenceOrder: m.chooseFreeEdge(single, win, "top,left"),
        edgeNoScreens: m.chooseFreeEdge([], win, "left,top"),
        edgeWindowOnSecond: m.chooseFreeEdge(
            dual, {x:2100,y:100,width:800,height:600}, "left,right,bottom"),
        prefParse: m.parseEdgePreference(" left,,bogus,left,TOP "),
        prefEmpty: m.parseEdgePreference(""),
        prefBogus: m.parseEdgePreference("bogus"),
        exitBottom: m.exitVector("bottom", win, single[0]),
        exitLeft: m.exitVector("left", win, single[0]),
        exitRight: m.exitVector("right", win, single[0]),
        exitTop: m.exitVector("top", win, single[0]),
        exitOffsetScreen: m.exitVector(
            "right", {x:2100,y:100,width:800,height:600}, dual[1]),
        hashDeterministic: [
            m.hashDecision("a|b|1,2,3,4", "close", 42, 0.5),
            m.hashDecision("a|b|1,2,3,4", "close", 42, 0.5)],
        hashAlways: m.hashDecision("x", "close", 1, 1.0),
        hashNever: m.hashDecision("x", "close", 1, 0.0),
        hashClamped: m.hashDecision("x", "close", 1, 7),
        hashHits: hashHits,
        cooldownFresh: m.cooldownDecision({lastRunMs: null}, 1000, 4000),
        cooldownBlocked: m.cooldownDecision({lastRunMs: 1000}, 2000, 4000),
        cooldownExpired: m.cooldownDecision({lastRunMs: 1000}, 5000, 4000),
        cooldownZero: m.cooldownDecision({lastRunMs: 1000}, 1001, 0),
        cooldownSkew: m.cooldownDecision({lastRunMs: 1000}, 500, 4000),
        timelineDefault: m.timelinePhases({}, "minimize"),
        timelineSpeed2: m.timelinePhases({SpeedFactor: 2}, "close"),
        timelineJson: m.timelinePhases(
            {TimelineJson: JSON.stringify(
                [{name: "drag", durationMs: 1000, easing: "OutBounce"}])},
            "restore"),
        timelineMalformed: m.timelinePhases({TimelineJson: "{nope"}, "open"),
        easingValid: m.easingName("OutCubic", "Linear"),
        easingBogus: m.easingName("Wobbly", "InQuad"),
        easingAllBogus: m.easingName("Wobbly", "AlsoWobbly"),
        enabledDefaults: ["minimize", "close", "open", "restore"].map(
            (t) => m.transitionEnabled({}, t)),
        reducedFollowZero: m.reducedMotionBlocks(
            {ReducedMotion: "follow-system"}, 0),
        reducedFollowNormal: m.reducedMotionBlocks(
            {ReducedMotion: "follow-system"}, 1),
        reducedAlways: m.reducedMotionBlocks({ReducedMotion: "always"}, 1),
        reducedNever: m.reducedMotionBlocks({ReducedMotion: "never"}, 0),
        grab: m.grabPoint(win, 28),
        grabUnknownDecoration: m.grabPoint(win, undefined),
        key: m.windowKey("org.kde.konsole", "Shell", win),
        layout: m.parseLayoutJson(
            '[{"name":"DP-1","x":0,"y":0,"width":1920,"height":1080}]'),
        layoutMalformed: m.parseLayoutJson("[{"),
        layoutEmpty: m.parseLayoutJson(""),
        normalized: m.normalizeConfig(
            {EnableOpen: "yes", Probability: 3, EdgePreference: "top,bogus",
             ReducedMotion: "bogus", CooldownMs: "2500"})
    };
}

const fromEffect = battery(effect);
const fromScript = battery(script);
console.log(JSON.stringify({
    effect: fromEffect,
    parity: JSON.stringify(fromEffect) === JSON.stringify(fromScript)
}));
"""


@unittest.skipUnless(shutil.which("node"), "node not available")
class TestPureLogicNode(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.node = shutil.which("node")
        for package_dir in PACKAGES:
            result = subprocess.run(
                [cls.node, "--check",
                 str(package_dir / "contents/code/main.js")],
                capture_output=True, text=True)
            assert result.returncode == 0, result.stderr
        with tempfile.TemporaryDirectory() as tmp:
            harness = Path(tmp) / "harness.js"
            harness.write_text(NODE_HARNESS, encoding="utf-8")
            result = subprocess.run(
                [cls.node, str(harness),
                 str(EFFECT_DIR / "contents/code/main.js"),
                 str(SCRIPT_DIR / "contents/code/main.js")],
                capture_output=True, text=True)
        assert result.returncode == 0, result.stderr
        payload = json.loads(result.stdout)
        cls.r = payload["effect"]
        cls.parity = payload["parity"]

    def test_fpx2_encoding_and_maximize_guard(self):
        # Queen 2026-12-24: [x, y] arrays are not FPx2; KWin reads
        # value1/value2. Maximize must never be blocked by transform.
        self.assertIn("value1: value[0]", self.effect_js)
        self.assertIn("value2: value[1]", self.effect_js)
        self.assertIn("djankEffectResetWindow", self.effect_js)
        self.assertIn("geometryChanged", self.effect_js)
        self.assertIn("ungrabbed", self.effect_js)

    def test_effect_script_parity(self):
        self.assertTrue(self.parity)

    def test_edge_selection(self):
        r = self.r
        self.assertEqual(r["edgeSingle"], "bottom")
        self.assertEqual(r["edgeRightAdjacent"], "bottom")  # right blocked
        self.assertEqual(r["edgeSegmentFree"], "right")     # partial neighbour
        self.assertEqual(r["edgeSegmentBlocked"], "bottom")
        self.assertEqual(r["edgeAllAdjacentFallback"], "left")  # first pref
        self.assertEqual(r["edgePreferenceOrder"], "top")
        self.assertEqual(r["edgeNoScreens"], "left")
        self.assertEqual(r["edgeWindowOnSecond"], "right")  # left blocked

    def test_edge_preference_parsing(self):
        self.assertEqual(self.r["prefParse"], ["left", "top"])
        self.assertEqual(self.r["prefEmpty"],
                         ["bottom", "left", "right", "top"])
        self.assertEqual(self.r["prefBogus"],
                         ["bottom", "left", "right", "top"])

    def test_exit_vector(self):
        r = self.r
        self.assertEqual(r["exitBottom"], {"x": 0, "y": 988})
        self.assertEqual(r["exitLeft"], {"x": -908, "y": 0})
        self.assertEqual(r["exitRight"], {"x": 1828, "y": 0})
        self.assertEqual(r["exitTop"], {"x": 0, "y": -708})
        self.assertEqual(r["exitOffsetScreen"], {"x": 1748, "y": 0})

    def test_hash_decision(self):
        r = self.r
        self.assertEqual(r["hashDeterministic"][0], r["hashDeterministic"][1])
        self.assertTrue(r["hashAlways"])
        self.assertFalse(r["hashNever"])
        self.assertTrue(r["hashClamped"])
        # p=0.5 over 200 keys: loosely uniform, deterministic fixture.
        self.assertTrue(60 <= r["hashHits"] <= 140, r["hashHits"])

    def test_cooldown(self):
        r = self.r
        self.assertTrue(r["cooldownFresh"]["allowed"])
        self.assertFalse(r["cooldownBlocked"]["allowed"])
        self.assertEqual(r["cooldownBlocked"]["remainingMs"], 3000)
        self.assertTrue(r["cooldownExpired"]["allowed"])
        self.assertTrue(r["cooldownZero"]["allowed"])
        self.assertFalse(r["cooldownSkew"]["allowed"])

    def test_timeline_phases(self):
        phases = self.r["timelineDefault"]
        self.assertEqual([p["name"] for p in phases],
                         ["entrance", "grab", "drag"])
        self.assertEqual([p["durationMs"] for p in phases], [350, 120, 550])
        self.assertEqual([p["delayMs"] for p in phases], [0, 350, 470])
        self.assertEqual(sum(p["durationMs"] for p in phases), 1020)
        speed2 = self.r["timelineSpeed2"]
        self.assertEqual([p["durationMs"] for p in speed2], [175, 60, 275])
        self.assertEqual([p["delayMs"] for p in speed2], [0, 175, 235])
        drag = self.r["timelineJson"][2]
        self.assertEqual((drag["durationMs"], drag["easing"]),
                         (1000, "OutBounce"))
        self.assertEqual(
            [p["durationMs"] for p in self.r["timelineMalformed"]],
            [350, 120, 550])

    def test_easing_validation(self):
        self.assertEqual(self.r["easingValid"], "OutCubic")
        self.assertEqual(self.r["easingBogus"], "InQuad")
        self.assertEqual(self.r["easingAllBogus"], "InOutCubic")

    def test_decision_helpers(self):
        r = self.r
        self.assertEqual(r["enabledDefaults"], [True, True, False, True])
        self.assertTrue(r["reducedFollowZero"])
        self.assertFalse(r["reducedFollowNormal"])
        self.assertTrue(r["reducedAlways"])
        self.assertFalse(r["reducedNever"])
        self.assertEqual(r["grab"], {"x": 500, "y": 114})
        self.assertEqual(r["grabUnknownDecoration"], {"x": 500, "y": 114})
        self.assertEqual(r["key"], "org.kde.konsole|Shell|100,100,800,600")

    def test_layout_and_normalize(self):
        r = self.r
        self.assertEqual(r["layout"], [{"x": 0, "y": 0, "width": 1920,
                                         "height": 1080, "name": "DP-1"}])
        self.assertEqual(r["layoutMalformed"], [])
        self.assertEqual(r["layoutEmpty"], [])
        normalized = r["normalized"]
        self.assertTrue(normalized["EnableOpen"])
        self.assertEqual(normalized["Probability"], 1)
        self.assertEqual(normalized["EdgePreference"], "top")
        self.assertEqual(normalized["ReducedMotion"], "follow-system")
        self.assertEqual(normalized["CooldownMs"], 2500)


if __name__ == "__main__":
    unittest.main()
