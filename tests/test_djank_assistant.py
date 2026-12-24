#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""Contract tests for the DJänk assistant plasmoid + Booth protocol.

Covers: metadata contract, kcfg <-> config page agreement (entries
never renamed, defaults match, notification delivery opt-in off),
i18n strings having Estonian .po entries, thoughts EN/ET parity
between contents/thoughts.json and the embedded QML fallback,
protocol XML well-formedness, the helper CLI against a temp
HOME/XDG_STATE_HOME (inbox add/list/dismiss, Booth events, DND
suppression, atomic writes, concurrent writers), and a grep proving
no focus-stealing APIs in the QML.

Runtime behaviour in a real plasmashell is NOT covered here; that is
the Queen pass, and the plasmoid README says so.
"""
import ast
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLASMOID = ROOT / "plasmoids" / "com.koollook.djankassistant"
SHARED = ROOT / "shared" / "djank-assistant"
HELPER = SHARED / "djank-assistant.py"
MAIN_QML = PLASMOID / "contents" / "ui" / "main.qml"
CONFIG_QML = (PLASMOID / "contents" / "ui" / "config"
              / "ConfigGeneral.qml")
PO = (PLASMOID / "contents" / "locale" / "et" / "LC_MESSAGES"
      / "plasma_applet_com.koollook.djankassistant.po")
BOOTH_TYPES = ("track-started", "beat", "clipping", "recording",
               "stream-live", "error")


def load_module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def kcfg_entries():
    """{name: (type, default-string)} from contents/config/main.xml."""
    tree = ET.parse(PLASMOID / "contents" / "config" / "main.xml")
    ns = {"k": "http://www.kde.org/standards/kcfg/1.0"}
    entries = {}
    for entry in tree.getroot().iter(
            "{http://www.kde.org/standards/kcfg/1.0}entry"):
        default = entry.find("k:default", ns)
        entries[entry.get("name")] = (
            entry.get("type"),
            "" if default is None or default.text is None
            else default.text.strip())
    return entries


def qml_files():
    return sorted(PLASMOID.rglob("*.qml"))


def i18n_strings():
    strings = set()
    pattern = re.compile(r'i18n\(\s*"((?:[^"\\]|\\.)*)"')
    for path in qml_files():
        for match in pattern.finditer(path.read_text(encoding="utf-8")):
            strings.add(ast.literal_eval('"' + match.group(1) + '"'))
    return strings


class MetadataTest(unittest.TestCase):
    def test_metadata_contract_and_identity(self):
        contract = load_module(
            "test_metadata_contract",
            ROOT / "tests" / "test_metadata_contract.py")
        data = json.loads(
            (PLASMOID / "metadata.json").read_text(encoding="utf-8"))
        self.assertEqual(
            contract.validate_metadata(data, PLASMOID.name), [])
        self.assertEqual(data["KPackageStructure"], "Plasma/Applet")
        self.assertEqual(data["X-Plasma-API-Minimum-Version"], "6.0")
        plugin = data["KPlugin"]
        self.assertEqual(plugin["Id"], "com.koollook.djankassistant")
        self.assertEqual(plugin["Version"], "0.2.0")
        self.assertEqual(plugin["License"], "MIT")
        self.assertTrue(plugin["Name[et]"].strip())
        self.assertTrue(plugin["Description[et]"].strip())
        self.assertIn("Rait Liiv",
                      [a["Name"] for a in plugin["Authors"]])

    def test_package_layout_complete(self):
        for rel in (
                "metadata.json", "README.md",
                "contents/config/main.xml", "contents/config/config.qml",
                "contents/ui/main.qml", "contents/ui/DjankBubble.qml",
                "contents/ui/config/ConfigGeneral.qml",
                "contents/images/djank-idle.svg",
                "contents/images/djank-deliver.svg",
                "contents/ui/DjankAvatarPlayer.qml",
                "contents/thoughts.json"):
            self.assertTrue((PLASMOID / rel).is_file(), rel)
        self.assertTrue(PO.is_file())
        readme = (PLASMOID / "README.md").read_text(encoding="utf-8")
        self.assertIn("Unverified on Queen", readme)
        self.assertIn("opt-in", readme.lower())
        main = MAIN_QML.read_text(encoding="utf-8")
        self.assertIn("djank-idle.svg", main)
        self.assertIn("djank-deliver.svg", main)
        for svg in ("djank-idle.svg", "djank-deliver.svg"):
            ET.parse(PLASMOID / "contents" / "images" / svg)


class KcfgConfigTest(unittest.TestCase):
    EXPECTED = {
        "enabled", "showThoughts", "thoughtIntervalMin", "sunglasses",
        "reducedMotion", "notificationDelivery", "boothEvents",
        "corner", "snoozeMinutes", "helperPath",
        "avatarAnimations", "avatarPath",
    }

    def test_kcfg_entries_and_opt_in_defaults(self):
        entries = kcfg_entries()
        self.assertEqual(set(entries), self.EXPECTED)
        # Notification delivery is opt-in: OFF by default.
        self.assertEqual(entries["notificationDelivery"],
                         ("Bool", "false"))
        self.assertEqual(entries["boothEvents"], ("Bool", "true"))
        self.assertEqual(entries["corner"][1], "bottom-right")

    def test_config_page_cfg_usage_matches_kcfg(self):
        entries = kcfg_entries()
        config = CONFIG_QML.read_text(encoding="utf-8")
        used = {name for name in re.findall(
            r"property \w+ cfg_(\w+):", config)
            if not name.endswith("Default")}
        used |= set(re.findall(r"property alias cfg_(\w+):", config))
        defaults = set(re.findall(r"property \w+ cfg_(\w+)Default:",
                                  config))
        self.assertEqual(used, set(entries))
        self.assertEqual(defaults, set(entries))

    def test_config_defaults_match_kcfg(self):
        entries = kcfg_entries()
        config = CONFIG_QML.read_text(encoding="utf-8")
        found = dict(re.findall(
            r"property (?:bool|int|string) cfg_(\w+)Default: (.+)",
            config))
        for name, (kind, default) in entries.items():
            raw = found[name].strip()
            if kind == "Bool":
                self.assertEqual(raw, default, name)
            elif kind == "Int":
                self.assertEqual(int(raw), int(default), name)
            else:
                self.assertEqual(ast.literal_eval(raw), default, name)

    def test_main_qml_reads_every_entry_defensively(self):
        main = MAIN_QML.read_text(encoding="utf-8")
        for name in kcfg_entries():
            self.assertIn('"%s"' % name, main, name)
        # Undefined-tolerant reads with behaviour-preserving fallbacks.
        self.assertIn("=== undefined", main)
        self.assertIn('cfgBool("notificationDelivery", false)', main)
        self.assertIn('cfgBool("boothEvents", true)', main)
        # Reduced motion + system animation duration factor.
        self.assertIn("Kirigami.Units.longDuration", main)
        self.assertIn("cfgReducedMotion", main)


class I18nThoughtsTest(unittest.TestCase):
    def test_every_i18n_string_has_estonian_po_entry(self):
        translations = load_module(
            "build_translations",
            ROOT / "scripts" / "build-translations.py")
        entries = translations.parse_po(str(PO))
        strings = i18n_strings()
        self.assertGreaterEqual(len(strings), 30)
        missing = sorted(s for s in strings if not entries.get(s))
        self.assertEqual(missing, [])
        # No stale entries either: the .po is exactly our strings.
        extra = sorted(s for s in entries if s and s not in strings)
        self.assertEqual(extra, [])

    def test_thoughts_parity_json_and_embedded(self):
        data = json.loads(
            (PLASMOID / "contents" / "thoughts.json")
            .read_text(encoding="utf-8"))
        thoughts = data["thoughts"]
        self.assertGreaterEqual(len(thoughts), 12)
        ids = [t["id"] for t in thoughts]
        self.assertEqual(len(ids), len(set(ids)), "duplicate thought ids")
        main = MAIN_QML.read_text(encoding="utf-8")
        for thought in thoughts:
            self.assertTrue(thought["en"].strip(), thought["id"])
            self.assertTrue(thought["et"].strip(), thought["id"])
            # Embedded fallback carries the same id and both texts.
            self.assertIn(thought["id"], main)
            self.assertIn(thought["en"], main)
            self.assertIn(thought["et"], main)
        embedded_ids = set(re.findall(r'"id": "(djank-thought-\d+)"',
                                      main))
        self.assertEqual(embedded_ids, set(ids))


class ProtocolTest(unittest.TestCase):
    def test_interface_xml_well_formed_and_complete(self):
        root = ET.parse(
            SHARED / "org.koollook.DjankAssistant.xml").getroot()
        interface = root.find("interface")
        self.assertEqual(interface.get("name"),
                         "org.koollook.DjankAssistant")
        methods = {m.get("name"): m for m in interface.findall("method")}
        self.assertEqual(
            set(methods),
            {"Notify", "BoothEvent", "Thought", "Dismiss", "Ping",
             "SetOutputLayout", "State"})
        notify_args = [(a.get("name"), a.get("type"), a.get("direction"))
                       for a in methods["Notify"].findall("arg")]
        self.assertEqual(notify_args, [
            ("title", "s", "in"), ("body", "s", "in"),
            ("app", "s", "in"), ("urgency", "s", "in"),
            ("actionUrl", "s", "in"), ("id", "s", "out")])
        booth_args = [(a.get("name"), a.get("type"), a.get("direction"))
                      for a in methods["BoothEvent"].findall("arg")]
        self.assertEqual(booth_args, [
            ("type", "s", "in"), ("json", "s", "in"),
            ("id", "s", "out")])
        signals = {s.get("name") for s in interface.findall("signal")}
        self.assertEqual(signals, {"Delivered"})

    def test_helper_interface_matches_and_templates_opt_in(self):
        helper = HELPER.read_text(encoding="utf-8")
        for name in ("Notify", "BoothEvent", "Thought", "Dismiss",
                     "Ping", "SetOutputLayout", "State", "Delivered"):
            self.assertIn(name, helper)
        for event_type in BOOTH_TYPES:
            self.assertIn(event_type, helper)
        dbus_service = (SHARED / "org.koollook.DjankAssistant.service") \
            .read_text(encoding="utf-8")
        self.assertIn("Name=org.koollook.DjankAssistant", dbus_service)
        # Never claim the freedesktop notifications name.
        self.assertNotIn("Name=org.freedesktop.Notifications",
                         dbus_service)
        for template in ("djank-assistant.service",
                         "djank-assistant-autostart.desktop"):
            text = (SHARED / template).read_text(encoding="utf-8")
            self.assertIn("opt-in", text.lower(), template)
            self.assertIn("djank-assistant", text, template)
        protocol = (SHARED / "PROTOCOL.md").read_text(encoding="utf-8")
        for event_type in BOOTH_TYPES:
            self.assertIn(event_type, protocol)
        for needle in ("Versioning", "org.freedesktop.Notifications",
                       "gdbus", "qdbus6", "never steal focus",
                       "suppressed-dnd"):
            self.assertIn(needle, protocol)

    def test_no_focus_steal_apis_in_qml(self):
        forbidden = ("forceActiveFocus", "requestActivate",
                     "focus: true", "Shortcut", "Keys.on",
                     "root.expanded = true", "expanded: true")
        for path in qml_files():
            text = path.read_text(encoding="utf-8")
            for needle in forbidden:
                self.assertNotIn(needle, text,
                                 "%s in %s" % (needle, path))
            self.assertIn("SPDX-License-Identifier: MIT",
                          text[:600], path)
        main = MAIN_QML.read_text(encoding="utf-8")
        self.assertIn("focusPolicy: Qt.NoFocus", main)
        self.assertIn("Text.PlainText", main)
        # Executable-command sinks take a prebuilt, quoted command.
        for line in main.splitlines():
            if "connectSource(" in line:
                self.assertNotIn("+", line, line)
        self.assertIn("function quoteArg", main)


class HelperCliTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        home = Path(self.tmp.name)
        self.env = dict(os.environ)
        self.env.update({
            "HOME": str(home),
            "XDG_STATE_HOME": str(home / "state"),
            "XDG_DATA_HOME": str(home / "data"),
        })
        self.env.pop("DJANK_ASSISTANT_DND", None)
        self.env.pop("DJANK_THOUGHTS", None)
        self.inbox = (home / "state" / "koollook" / "djank-assistant"
                      / "inbox.json")

    def run_helper(self, *argv):
        return subprocess.run(
            [sys.executable, str(HELPER)] + list(argv),
            capture_output=True, text=True, env=self.env, timeout=30)

    def list_entries(self):
        out = self.run_helper("list", "--json")
        self.assertEqual(out.returncode, 0, out.stderr)
        return json.loads(out.stdout)

    def test_notify_list_dismiss_round_trip(self):
        out = self.run_helper(
            "notify", "--title", "Build finished", "--body", "clean",
            "--app", "Castle", "--urgency", "normal",
            "--action-url", "https://example.invalid/1")
        self.assertEqual(out.returncode, 0, out.stderr)
        entry_id = out.stdout.strip()
        self.assertTrue(entry_id)
        entries = self.list_entries()
        self.assertEqual(len(entries), 1)
        entry = entries[0]
        for field in ("id", "title", "body", "app", "urgency",
                      "actionUrl", "created"):
            self.assertIn(field, entry)
        self.assertEqual(entry["id"], entry_id)
        self.assertEqual(entry["kind"], "notification")
        # Atomic write: valid versioned JSON, no temp leftovers.
        stored = json.loads(self.inbox.read_text(encoding="utf-8"))
        self.assertEqual(stored["version"], 1)
        leftovers = [p.name for p in self.inbox.parent.iterdir()
                     if p.name.endswith(".tmp")]
        self.assertEqual(leftovers, [])
        out = self.run_helper("dismiss", entry_id)
        self.assertEqual(out.stdout.strip(), "dismissed")
        self.assertEqual(self.list_entries(), [])
        out = self.run_helper("dismiss", entry_id)
        self.assertEqual(out.stdout.strip(), "not-found")

    def test_booth_events_and_transient_beat(self):
        out = self.run_helper(
            "booth-event", "track-started",
            "--json", '{"title": "Porgand", "artist": "DJänk",'
                      ' "bpm": 128}')
        self.assertEqual(out.returncode, 0, out.stderr)
        out = self.run_helper("booth-event", "beat",
                              "--json", '{"bpm": 128, "beat": 1}')
        self.assertEqual(out.stdout.strip(), "transient")
        out = self.run_helper("booth-event", "clipping",
                              "--json", '{"peakDb": 1.5}')
        self.assertEqual(out.returncode, 0, out.stderr)
        entries = self.list_entries()
        self.assertEqual([e["eventType"] for e in entries],
                         ["track-started", "clipping"])
        self.assertTrue(all(e["kind"] == "booth" for e in entries))
        self.assertIn("Porgand", entries[0]["title"])
        self.assertEqual(entries[0]["payload"]["bpm"], 128)
        # Validation failures are usage errors, not tracebacks.
        self.assertEqual(
            self.run_helper("booth-event", "bogus").returncode, 2)
        self.assertEqual(
            self.run_helper("booth-event", "error",
                            "--json", "not json").returncode, 2)
        self.assertEqual(
            self.run_helper("booth-event", "error",
                            "--json", "[1, 2]").returncode, 2)

    def test_dnd_suppresses_except_critical(self):
        out = self.run_helper("dnd", "on")
        self.assertEqual(out.stdout.strip(), "on")
        out = self.run_helper("notify", "--title", "Quiet please")
        self.assertEqual(out.stdout.strip(), "suppressed-dnd")
        self.assertEqual(self.list_entries(), [])
        out = self.run_helper(
            "booth-event", "error",
            "--json", '{"message": "audio device gone"}')
        self.assertNotEqual(out.stdout.strip(), "suppressed-dnd")
        entries = self.list_entries()
        self.assertEqual(len(entries), 1)
        self.assertEqual(entries[0]["urgency"], "critical")
        out = self.run_helper("dnd", "off")
        self.assertEqual(out.stdout.strip(), "off")
        # Per-call --dnd flag suppresses without the flag file.
        out = self.run_helper("notify", "--title", "Held", "--dnd")
        self.assertEqual(out.stdout.strip(), "suppressed-dnd")
        self.assertEqual(len(self.list_entries()), 1)

    def test_thought_and_dismiss_all(self):
        out = self.run_helper("thought", "--lang", "et")
        self.assertEqual(out.returncode, 0, out.stderr)
        bundled = json.loads(
            (PLASMOID / "contents" / "thoughts.json")
            .read_text(encoding="utf-8"))["thoughts"]
        self.assertIn(out.stdout.strip(),
                      [t["et"] for t in bundled])
        self.run_helper("notify", "--title", "One")
        self.run_helper("notify", "--title", "Two")
        out = self.run_helper("dismiss", "--all")
        self.assertEqual(out.stdout.strip(), "dismissed")
        self.assertEqual(self.list_entries(), [])

    def test_concurrent_writers_lose_nothing(self):
        procs = [
            subprocess.Popen(
                [sys.executable, str(HELPER), "notify",
                 "--title", "Concurrent %d" % i],
                stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                text=True, env=self.env)
            for i in range(8)]
        for proc in procs:
            _out, err = proc.communicate(timeout=30)
            self.assertEqual(proc.returncode, 0, err)
        titles = sorted(e["title"] for e in self.list_entries())
        self.assertEqual(
            titles, ["Concurrent %d" % i for i in range(8)])


if __name__ == "__main__":
    unittest.main(verbosity=2)
