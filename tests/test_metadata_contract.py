#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""Metadata contract for every KoollooK plasmoid.

Each plasmoids/<id>/metadata.json must carry the fields the KDE Store,
Get New Widgets and Plasma's own About/config UI rely on -- including
BugReportUrl and Copyright, which are easy to forget and invisible
until a user needs them. Authors must name Rait Liiv; original authors
of derived widgets stay credited alongside.
"""
import copy
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
KNOWN_IDS = {
    "com.koollook.audioviz", "com.koollook.calendar",
    "com.koollook.digitalclock", "com.koollook.hora",
    "com.koollook.muhurta", "com.koollook.planisphere",
    "com.koollook.stt", "com.koollook.sttclip", "com.koollook.weather",
    "com.koollook.djankassistant",
}
REQUIRED_FIELDS = (
    "Id", "Name", "Name[et]", "Description", "Description[et]",
    "Version", "License", "Category", "Icon", "Website",
    "BugReportUrl", "Copyright",
)
VERSION_RE = re.compile(r"^\d+\.\d+\.\d+$")


def validate_metadata(data, dirname):
    """Return a list of contract violations for one parsed metadata.json.

    Pure function over the parsed dict, so negative tests need no files.
    """
    errors = []
    if data.get("KPackageStructure") != "Plasma/Applet":
        errors.append("KPackageStructure must be Plasma/Applet")
    if not str(data.get("X-Plasma-API-Minimum-Version", "")).strip():
        errors.append("missing X-Plasma-API-Minimum-Version")

    k = data.get("KPlugin")
    if not isinstance(k, dict):
        return errors + ["missing KPlugin object"]

    for field in REQUIRED_FIELDS:
        if not str(k.get(field, "")).strip():
            errors.append("missing or empty KPlugin.%s" % field)

    if k.get("Id") != dirname:
        errors.append("KPlugin.Id %r does not match directory %r"
                      % (k.get("Id"), dirname))
    if not VERSION_RE.match(str(k.get("Version", ""))):
        errors.append("KPlugin.Version %r is not x.y.z" % k.get("Version"))

    authors = k.get("Authors")
    if not isinstance(authors, list) or not authors:
        errors.append("KPlugin.Authors must be a non-empty list")
    else:
        names = [a.get("Name", "") for a in authors if isinstance(a, dict)]
        if "Rait Liiv" not in names:
            errors.append("KPlugin.Authors must name Rait Liiv (got %r)"
                          % (names,))
        if any(not str(n).strip() for n in names):
            errors.append("every author needs a Name")
    return errors


def valid_fixture():
    return {
        "KPackageStructure": "Plasma/Applet",
        "KPlugin": {
            "Authors": [{"Name": "Rait Liiv", "Email": ""}],
            "BugReportUrl": "https://github.com/Liuskur/KoollooK/issues",
            "Category": "Utilities",
            "Copyright": "© 2026 Rait Liiv",
            "Description": "Example widget.",
            "Description[et]": "Näidisvidin.",
            "Icon": "utilities-terminal",
            "Id": "com.koollook.example",
            "License": "MIT",
            "Name": "Example",
            "Name[et]": "Näidis",
            "Version": "1.2.3",
            "Website": "https://github.com/Liuskur/KoollooK",
        },
        "X-Plasma-API-Minimum-Version": "6.0",
    }


class MetadataContractTest(unittest.TestCase):
    def test_all_plasmoids_satisfy_contract(self):
        metas = sorted(ROOT.glob("plasmoids/*/metadata.json"))
        found = {m.parent.name for m in metas}
        self.assertTrue(KNOWN_IDS <= found,
                        "missing plasmoids: %s" % (KNOWN_IDS - found))
        for meta in metas:
            data = json.loads(meta.read_text(encoding="utf-8"))
            errors = validate_metadata(data, meta.parent.name)
            self.assertEqual(errors, [], "%s: %s" % (meta, errors))

    def test_valid_fixture_passes(self):
        self.assertEqual(
            validate_metadata(valid_fixture(), "com.koollook.example"), [])

    def test_missing_bug_report_url_fails(self):
        data = copy.deepcopy(valid_fixture())
        del data["KPlugin"]["BugReportUrl"]
        errors = validate_metadata(data, "com.koollook.example")
        self.assertTrue(any("BugReportUrl" in e for e in errors), errors)

    def test_missing_copyright_fails(self):
        data = copy.deepcopy(valid_fixture())
        data["KPlugin"]["Copyright"] = "  "
        errors = validate_metadata(data, "com.koollook.example")
        self.assertTrue(any("Copyright" in e for e in errors), errors)

    def test_author_without_rait_liiv_fails(self):
        data = copy.deepcopy(valid_fixture())
        data["KPlugin"]["Authors"] = [{"Name": "Koollook", "Email": ""}]
        errors = validate_metadata(data, "com.koollook.example")
        self.assertTrue(any("Rait Liiv" in e for e in errors), errors)

    def test_bad_version_and_id_mismatch_fail(self):
        data = copy.deepcopy(valid_fixture())
        data["KPlugin"]["Version"] = "1.2"
        errors = validate_metadata(data, "com.koollook.other")
        self.assertTrue(any("x.y.z" in e for e in errors), errors)
        self.assertTrue(any("does not match" in e for e in errors), errors)

    def test_missing_estonian_name_fails(self):
        data = copy.deepcopy(valid_fixture())
        del data["KPlugin"]["Name[et]"]
        errors = validate_metadata(data, "com.koollook.example")
        self.assertTrue(any("Name[et]" in e for e in errors), errors)


if __name__ == "__main__":
    unittest.main(verbosity=2)
