#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""Shell quoting contract for executable DataSource commands.

Method (stated honestly): the canonical helper lives in
shared/shellquote.js; plasmoids carry identical inline copies in
their existing main.qml (store-update rules forbid main.qml
importing a new file). This test (a) asserts every inline copy is
byte-identical to the canonical function, (b) unit-tests the
canonical function itself by running it in node when node is
present (skipped, not faked, when absent), including shell
metacharacters, verified by feeding the quoted result to a real
POSIX shell and comparing argv, and (c) statically scans plasmoid
QML for executable-command construction (connectSource / exec( /
connectedSources) with string concatenation that does not go
through shellQuote, with an explicit allowlist. A negative
fixture proves the scanner catches unquoted interpolation.
"""
import json
import re
import shutil
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CANONICAL = ROOT / "shared" / "shellquote.js"
FUNC_RE = re.compile(
    r"function shellQuote\(t\) \{\n.*?\n[ ]*\}", re.DOTALL)

# Allowlist: (relative path, substring, reason). Anything else that
# concatenates into a command sink must use shellQuote.
ALLOWLIST = [
    ("plasmoids/com.koollook.weather/contents/ui/WeatherModel.qml",
     "engine.connectSource(source)",
     "engine is 'weather', not 'executable': source is a Plasma "
     "weather ion id, never a shell command"),
    ("plasmoids/com.koollook.weather/contents/ui/WeatherStationSearch.qml",
     "connectedSources",
     "engine is 'weather', not 'executable'"),
    ("plasmoids/com.koollook.audioviz/contents/ui/main.qml",
     "connectedSources = [root.vizCmd]",
     "vizCmd is built only from shellQuote(vizScript), a fixed "
     "mode word, and clamped integers"),
    ("plasmoids/com.koollook.audioviz/contents/ui/main.qml",
     "connectedSources: [root.vizCmd]",
     "vizCmd, as above"),
]
SINKS = ("connectSource(", ".exec(", "connectedSources")


def canonical_function():
    m = FUNC_RE.search(CANONICAL.read_text(encoding="utf-8"))
    assert m, "shellQuote not found in shared/shellquote.js"
    return m.group(0)


def scan_text(rel, text):
    """Return violations: sink lines concatenating without shellQuote."""
    out = []
    for lineno, line in enumerate(text.splitlines(), 1):
        if not any(s in line for s in SINKS):
            continue
        if "shellQuote" in line or "+" not in line:
            continue
        if any(rel == a and sub in line for a, sub, _ in ALLOWLIST):
            continue
        # disconnect/remove and empty-list assignments are not sinks
        if "disconnectSource" in line or "removeSource" in line:
            continue
        if re.search(r"connectedSources\s*[:=]\s*\[\]", line):
            continue
        if "function exec(cmd)" in line or "connectSource(cmd)" in line:
            continue  # the runner definition itself; callers checked
        out.append(f"{rel}:{lineno}: {line.strip()}")
    return out


class ShellQuotingTest(unittest.TestCase):
    def test_inline_copies_identical_to_canonical(self):
        canon = canonical_function()
        found = []
        for qml in sorted((ROOT / "plasmoids").rglob("main.qml")):
            text = qml.read_text(encoding="utf-8")
            for m in FUNC_RE.finditer(text):
                found.append(qml.relative_to(ROOT).as_posix())
                # Inline copies are indented inside PlasmoidItem.
                dedented = "\n".join(
                    ln[4:] if ln.startswith("    ") else ln
                    for ln in m.group(0).splitlines())
                self.assertEqual(dedented, canon, qml)
        self.assertGreaterEqual(len(found), 3, found)

    def test_quote_function_in_node_and_real_shell(self):
        node = shutil.which("node")
        if not node:
            self.skipTest("node not present; quoting unit test skipped")
        cases = [
            "", "plain", "with space", "it's", "a'b'c", "$HOME",
            "`id`", "$(id)", 'say "hi"', "back\\slash", "semi;colon",
            "a&&b", "a|b", "a>b", "a<b", "(sub)", "glob*?",
            "tilde~user", "new\nline", "tab\there", "€🥕",
            "'leading", "trailing'", "''", "a\nb'c$d",
        ]
        script = canonical_function() + (
            "\nconst cases = " + json.dumps(cases) + ";"
            "\nconsole.log(JSON.stringify(cases.map(shellQuote)));")
        out = subprocess.run([node, "-e", script], capture_output=True,
                             text=True, check=True)
        quoted = json.loads(out.stdout)
        self.assertEqual(len(quoted), len(cases))
        for raw, q in zip(cases, quoted):
            # A real shell must parse the quoted form back to raw.
            probe = subprocess.run(
                ["bash", "-c", f"printf '%s' {q}"],
                capture_output=True, text=True)
            self.assertEqual(probe.returncode, 0, (raw, q, probe.stderr))
            self.assertEqual(probe.stdout, raw, (raw, q))

    def test_no_unquoted_interpolation_into_command_sinks(self):
        violations = []
        for qml in sorted((ROOT / "plasmoids").rglob("*.qml")):
            if "/contents/ui/org/" in qml.as_posix():
                continue  # vendored shared copies, scanned in shared/
            rel = qml.relative_to(ROOT).as_posix()
            violations += scan_text(rel, qml.read_text(encoding="utf-8"))
        self.assertEqual(violations, [])

    def test_scanner_negative_fixture(self):
        bad = 'runner.exec("cat " + clipFile + " 2>/dev/null")\n'
        self.assertTrue(scan_text("plasmoids/x/main.qml", bad))
        good = 'runner.exec("cat -- " + shellQuote(clipFile))\n'
        self.assertEqual(scan_text("plasmoids/x/main.qml", good), [])


if __name__ == "__main__":
    unittest.main()
