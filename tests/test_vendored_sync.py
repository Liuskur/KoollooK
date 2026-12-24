#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Tracked vendored copies must be byte-identical to their shared source.

scripts/sync-shared.sh runs during install/update/package and copies
shared/ files over these destinations. If a committed copy differs from
its source, syncing dirties the git tree and update.sh then refuses the
next update as 'tracked files have local changes' (Queen, 2026-12-24:
hora/muhurta koollook-time.js + web page.js stale after shared gained
SPDX headers and input hardening). Keeping copies identical makes
sync a no-op on a clean tree; this test fails in CI instead, where the
fix is simply: bash scripts/sync-shared.sh, then commit the copies.
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# (shared source, tracked vendored destination) — every tracked
# destination scripts/sync-shared.sh writes. Gitignored destinations
# (plasmoids/*/contents/ui/org/, ConfigAppearance.qml) cannot dirty
# the tree and are covered by package-content tests instead.
VENDORED = [
    ("shared/timekeeping/koollook-time.js",
     "plasmoids/com.koollook.hora/contents/ui/engine/koollook-time.js"),
    ("shared/timekeeping/koollook-time.js",
     "plasmoids/com.koollook.muhurta/contents/ui/engine/koollook-time.js"),
    ("shared/timekeeping/TimeBoard.qml",
     "plasmoids/com.koollook.hora/contents/ui/TimeBoard.qml"),
    ("shared/timekeeping/TimeBoard.qml",
     "plasmoids/com.koollook.muhurta/contents/ui/TimeBoard.qml"),
    ("shared/timekeeping/ConfigLocation.qml",
     "plasmoids/com.koollook.hora/contents/ui/config/ConfigGeneral.qml"),
    ("shared/timekeeping/ConfigLocation.qml",
     "plasmoids/com.koollook.muhurta/contents/ui/config/ConfigGeneral.qml"),
    ("shared/timekeeping/koollook.css", "web/hora/css/koollook.css"),
    ("shared/timekeeping/koollook.css", "web/muhurta/css/koollook.css"),
    ("shared/timekeeping/koollook-time.js", "web/hora/js/koollook-time.js"),
    ("shared/timekeeping/koollook-time.js", "web/muhurta/js/koollook-time.js"),
    ("shared/timekeeping/page.js", "web/hora/js/page.js"),
    ("shared/timekeeping/page.js", "web/muhurta/js/page.js"),
    ("shared/clock/CalendarPopup.qml",
     "plasmoids/com.koollook.digitalclock/contents/ui/CalendarPopup.qml"),
    ("shared/mask/MaskLabel.qml",
     "plasmoids/com.koollook.digitalclock/contents/ui/MaskLabel.qml"),
]


class VendoredSyncTest(unittest.TestCase):
    def test_tracked_vendored_copies_identical_to_shared(self):
        for src, dest in VENDORED:
            with self.subTest(dest=dest):
                self.assertTrue((ROOT / src).is_file(), f"missing {src}")
                self.assertTrue((ROOT / dest).is_file(), f"missing {dest}")
                self.assertEqual(
                    (ROOT / src).read_bytes(), (ROOT / dest).read_bytes(),
                    f"{dest} differs from {src}; run "
                    "bash scripts/sync-shared.sh and commit the copies, "
                    "otherwise install/update dirties the tree")

    def test_sync_simulation_leaves_tree_unchanged(self):
        # Simulate sync-shared's copies: writing source bytes over each
        # destination must be a no-op on the committed tree.
        for src, dest in VENDORED:
            with self.subTest(dest=dest):
                before = (ROOT / dest).read_bytes()
                after = (ROOT / src).read_bytes()  # what cp -a would write
                self.assertEqual(before, after)


if __name__ == "__main__":
    unittest.main()
