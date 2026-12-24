#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""DJänk mascot layer-shell helper fixtures (track I).

Static contract checks only: the authoring VM has no Qt, so nothing
here compiles or runs the C++/QML. What is pinned deterministically:
files exist, the D-Bus XML is well-formed and its Play signature
matches src/main.cpp and the KWin script's callDBus expectation,
CMake is Qt6/C++23 with optional LayerShellQt, Main.qml passes the
repo QML syntax checker, no focus-stealing APIs appear anywhere, the
systemd user unit is sane/opt-in, and the README carries the build
commands plus the verify-on-Queen list.
"""
import re
import subprocess
import sys
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MASCOT = ROOT / "shared" / "djank-animation" / "mascot"
CMAKE = MASCOT / "CMakeLists.txt"
MAIN_CPP = MASCOT / "src" / "main.cpp"
MAIN_QML = MASCOT / "qml" / "Main.qml"
DBUS_XML = MASCOT / "org.koollook.DjankMascot.xml"
DBUS_SERVICE = MASCOT / "org.koollook.DjankMascot.service"
SYSTEMD_UNIT = MASCOT / "koollook-djank-mascot.service"
README = MASCOT / "README.md"
QML_CHECKER = ROOT / "scripts" / "qml_syntax_check.py"

# The one Play signature every side must agree on: the KWin script's
# callDBus("org.koollook.DjankMascot", "/org/koollook/DjankMascot",
# "org.koollook.DjankMascot", "Play", transition, edge, grabX, grabY,
# entranceMs, grabMs, dragMs, sunglasses) expectation, the D-Bus XML,
# and the handwritten adaptor slot in main.cpp.
PLAY_ARGS = [
    ("transition", "s"),
    ("edge", "s"),
    ("grabX", "i"),
    ("grabY", "i"),
    ("entranceMs", "i"),
    ("grabMs", "i"),
    ("dragMs", "i"),
    ("sunglasses", "b"),
]
CPP_PLAY_SIGNATURE = (
    "void Play(const QString &transition, const QString &edge,\n"
    "              int grabX, int grabY, int entranceMs, int grabMs,\n"
    "              int dragMs, bool sunglasses)"
)


def read(path):
    return path.read_text(encoding="utf-8")


class TestFilesExist(unittest.TestCase):
    def test_all_deliverables_exist(self):
        for path in (CMAKE, MAIN_CPP, MAIN_QML, DBUS_XML, DBUS_SERVICE,
                     SYSTEMD_UNIT, README):
            self.assertTrue(path.is_file(), "missing %s" % path)

    def test_mit_spdx_everywhere(self):
        for path in (CMAKE, MAIN_CPP, MAIN_QML, DBUS_XML, DBUS_SERVICE,
                     SYSTEMD_UNIT, README):
            self.assertIn("SPDX-License-Identifier: MIT", read(path),
                          "no MIT SPDX in %s" % path)


class TestDbusInterface(unittest.TestCase):
    def test_xml_well_formed_and_signature(self):
        tree = ET.parse(DBUS_XML)
        interface = tree.getroot().find(
            "interface[@name='org.koollook.DjankMascot']")
        self.assertIsNotNone(interface)
        methods = {m.get("name"): m for m in interface.findall("method")}
        self.assertEqual(set(methods), {"Play", "PlayAvatar", "Ping", "Stop"})
        play_args = [(a.get("name"), a.get("type"))
                     for a in methods["Play"].findall("arg")
                     if a.get("direction") == "in"]
        self.assertEqual(play_args, PLAY_ARGS)
        ping_out = [(a.get("name"), a.get("type"))
                    for a in methods["Ping"].findall("arg")
                    if a.get("direction") == "out"]
        self.assertEqual(ping_out, [("result", "b")])
        self.assertEqual(methods["Stop"].findall("arg"), [])

    def test_signature_matches_main_cpp_and_kwin_expectation(self):
        cpp = read(MAIN_CPP)
        self.assertIn(CPP_PLAY_SIGNATURE, cpp)
        self.assertIn("bool Ping()", cpp)
        self.assertIn("void Stop()", cpp)
        # Service / object / interface names, exactly as the KWin
        # script's callDBus will spell them.
        for name in ("org.koollook.DjankMascot",
                     "/org/koollook/DjankMascot"):
            self.assertIn(name, cpp)
            self.assertIn(name, read(DBUS_XML))
        self.assertIn('Q_CLASSINFO("D-Bus Interface", '
                      '"org.koollook.DjankMascot")', cpp)
        self.assertIn("QDBusAbstractAdaptor", cpp)
        self.assertIn("ExportAdaptors", cpp)

    def test_dbus_activation_template(self):
        text = read(DBUS_SERVICE)
        self.assertIn("[D-BUS Service]", text)
        self.assertIn("Name=org.koollook.DjankMascot", text)
        self.assertIn("Exec=/usr/bin/koollook-djank-mascot", text)
        self.assertIn("SystemdService=koollook-djank-mascot.service",
                      text)


class TestCMake(unittest.TestCase):
    def test_qt6_cpp23_optional_layershell(self):
        text = read(CMAKE)
        self.assertIn("set(CMAKE_CXX_STANDARD 23)", text)
        self.assertRegex(
            text,
            r"find_package\(Qt6 REQUIRED COMPONENTS "
            r"Core Gui Qml Quick DBus\)")
        for component in ("Qt6::Core", "Qt6::Gui", "Qt6::Qml",
                          "Qt6::Quick", "Qt6::DBus"):
            self.assertIn(component, text)
        # Optional, never required: fallback build must keep working.
        self.assertIn("find_package(LayerShellQt QUIET)", text)
        self.assertNotIn("find_package(LayerShellQt REQUIRED", text)
        self.assertIn("KOOLLOOK_HAVE_LAYERSHELL", text)
        self.assertIn("qt_add_executable(koollook-djank-mascot", text)
        self.assertIn("qml/Main.qml", text)
        self.assertRegex(text, r"install\(TARGETS koollook-djank-mascot")


class TestMainCpp(unittest.TestCase):
    def test_host_shape(self):
        cpp = read(MAIN_CPP)
        self.assertIn("QGuiApplication", cpp)
        self.assertIn("QQmlApplicationEngine", cpp)
        self.assertIn("qrc:/qml/Main.qml", cpp)
        for flag in ("--pose-dir", "--size", "--test-play", "--help"):
            self.assertIn(flag, cpp)
        # Pose-dir defaults: ../poses relative + XDG data path.
        self.assertIn("../poses", cpp)
        self.assertIn("koollook/djank-animation/poses", cpp)
        # Reduced motion via the Plasma-wide factor.
        self.assertIn("AnimationDurationFactor", cpp)
        self.assertIn("kdeglobals", cpp)

    def test_layershell_isolated_and_guarded(self):
        cpp = read(MAIN_CPP)
        self.assertIn("#ifdef KOOLLOOK_HAVE_LAYERSHELL", cpp)
        # All LayerShellQt API use lives in configureLayerShell();
        # outside it (comments aside) the namespace must not appear.
        body = re.sub(r"//[^\n]*", "", cpp)
        uses = [m.start() for m in re.finditer(r"LayerShellQt::", body)]
        self.assertTrue(uses, "no LayerShellQt use at all")
        start = body.index("void configureLayerShell(QWindow *window)")
        end = body.index("\n}\n", start)
        for pos in uses:
            self.assertTrue(start < pos < end,
                            "LayerShellQt use outside "
                            "configureLayerShell() at %d" % pos)
        for api in ("Window::get", "setLayer", "LayerOverlay",
                    "setAnchors", "setExclusiveZone(-1)",
                    "setKeyboardInteractivity",
                    "KeyboardInteractivityNone"):
            self.assertIn(api, cpp)
        # Fallback warns loudly instead of degrading silently.
        self.assertIn("Wayland positioning needs layer-shell", cpp)


class TestQml(unittest.TestCase):
    def test_qml_syntax_checker_passes(self):
        result = subprocess.run(
            [sys.executable, str(QML_CHECKER), str(MAIN_QML)],
            capture_output=True, text=True)
        self.assertEqual(result.returncode, 0,
                         result.stdout + result.stderr)

    def test_scene_contract(self):
        qml = read(MAIN_QML)
        self.assertIn('color: "transparent"', qml)
        # Pose by phase, sunglasses variant suffix.
        for pose in ('"peek"', '"grab"', '"drag"'):
            self.assertIn(pose, qml)
        self.assertIn('"-sunglasses"', qml)
        self.assertIn('".svg"', qml)
        # Timeline driven by the Play properties, all four edges.
        self.assertIn("SequentialAnimation", qml)
        self.assertIn("ParallelAnimation", qml)
        for prop in ("entranceMs", "grabMs", "dragMs", "grabX",
                     "grabY", "edge", "transition", "sunglasses",
                     "speechText", "reducedMotion"):
            self.assertIn(prop, qml)
        for edge in ('"bottom"', '"left"', '"right"', '"top"'):
            self.assertIn(edge, qml)
        # Click-through: input never handled in the scene.
        self.assertRegex(qml, r"MouseArea \{\s*\n\s*anchors\.fill: "
                              r"parent\s*\n\s*enabled: false")


class TestNeverStealsFocus(unittest.TestCase):
    def test_no_focus_apis_anywhere(self):
        forbidden = (
            "requestActivate", "forceActiveFocus", "activeFocus",
            "setFocus", "KeyboardInteractivityExclusive",
            "KeyboardInteractivityOnDemand", "Keys.onPressed",
            "focus: true",
        )
        for path in (MAIN_CPP, MAIN_QML):
            # Strip // comments: prose may name the forbidden APIs
            # while explaining why they are never called.
            text = re.sub(r"//[^\n]*", "", read(path))
            for token in forbidden:
                self.assertNotIn(token, text,
                                 "%s in %s" % (token, path))
        # The positive guarantees are present instead.
        self.assertIn("WindowDoesNotAcceptFocus", read(MAIN_CPP))
        self.assertIn("WindowDoesNotAcceptFocus", read(MAIN_QML))
        self.assertIn("KeyboardInteractivityNone", read(MAIN_CPP))


class TestSystemdUnit(unittest.TestCase):
    def test_unit_sane_and_opt_in(self):
        text = read(SYSTEMD_UNIT)
        for section in ("[Unit]", "[Service]", "[Install]"):
            self.assertIn(section, text)
        self.assertIn("Type=dbus", text)
        self.assertIn("BusName=org.koollook.DjankMascot", text)
        self.assertIn("ExecStart=/usr/bin/koollook-djank-mascot", text)
        self.assertIn("WantedBy=graphical-session.target", text)
        self.assertIn("OPT-IN", text)


class TestReadme(unittest.TestCase):
    def test_build_and_verify_documented(self):
        text = read(README)
        self.assertIn(
            "cmake -B build -DCMAKE_BUILD_TYPE=Release", text)
        self.assertIn("cmake --build build", text)
        self.assertIn("pacman -Si layer-shell-qt", text)
        self.assertIn("qt6-declarative", text)
        self.assertIn("qdbus6 org.koollook.DjankMascot", text)
        self.assertIn("org.koollook.DjankMascot.Play close bottom",
                      text)
        self.assertIn("--test-play", text)
        # Sync model + fallback + unverified list are all spelled out.
        self.assertIn("entrance = slack", text)
        self.assertIn("Fallback behaviour", text)
        self.assertIn("Unverified on Queen", text)
        self.assertIn("AnimationDurationFactor", text)


if __name__ == "__main__":
    unittest.main()
