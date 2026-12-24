#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""Digital Clock integration contracts: layout, adapter boundary,
mask, theme-only colors, i18n domain, config keys."""
import json
import re
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
CLOCK = HERE / "plasmoids/com.koollook.digitalclock"
MAIN = (CLOCK / "contents/ui/main.qml").read_text(encoding="utf-8")


class DigitalClockTest(unittest.TestCase):
    def test_metadata_official_plugin(self):
        meta = json.loads((CLOCK / "metadata.json").read_text())
        self.assertEqual(meta["KPackageStructure"], "Plasma/Applet")
        self.assertEqual(meta["KPlugin"]["Id"], "com.koollook.digitalclock")
        self.assertEqual(meta["KPlugin"]["License"], "MIT")
        self.assertEqual(meta["KPlugin"]["Authors"][0]["Name"], "Rait Liiv")
        self.assertEqual(meta["X-Plasma-API-Minimum-Version"], "6.8")

    def test_adapter_boundary(self):
        # Platform Intl/locale touchpoints only in shared/plasma.
        self.assertNotIn("Intl.", MAIN)
        self.assertIn('import "org/koollook/plasma"', MAIN)
        # Bare module import fails: contents/ui is not on the QML
        # import path (Queen Plasma 6.8.4, 2026-12-24). Relative
        # directory import is the pattern glass/location widgets use.
        self.assertNotIn("\nimport org.koollook.plasma", MAIN)
        self.assertIn("PlasmaAdapter { id: plasma }", MAIN)
        adapter = (HERE / "shared/plasma/PlasmaAdapter.qml").read_text()
        self.assertIn("Intl.DateTimeFormat(Qt.locale().name", adapter)
        self.assertIn('dateStyle: "full"', adapter)
        self.assertTrue((HERE / "shared/plasma/qmldir").exists())

    def test_mask_and_locale_hover(self):
        self.assertIn("koollookMaskEnabled", MAIN)
        self.assertIn("MaskLabel {", MAIN)
        self.assertIn("plasma.localeTimeText(now, effectiveZone()", MAIN)
        mask = (HERE / "shared/mask/MaskLabel.qml").read_text()
        vendored = (CLOCK / "contents/ui/MaskLabel.qml").read_text()
        self.assertEqual(mask, vendored)

    def test_vendored_calendar_matches_shared(self):
        shared = (HERE / "shared/clock/CalendarPopup.qml").read_text()
        vendored = (CLOCK / "contents/ui/CalendarPopup.qml").read_text()
        self.assertEqual(shared, vendored)

    def test_theme_only_colors(self):
        for base in (CLOCK, HERE / "shared/clock", HERE / "shared/mask",
                     HERE / "shared/plasma"):
            for f in base.rglob("*.qml"):
                text = f.read_text(encoding="utf-8")
                self.assertIsNone(re.search(r'color:\s*"#', text), f)
                self.assertIsNone(re.search(r'color:\s*"(red|blue|green|'
                                            r'black|white|gray|grey)"',
                                            text), f)

    def test_i18n_domain_convention(self):
        for f in CLOCK.rglob("*.qml"):
            self.assertNotIn("i18nd(", f.read_text(encoding="utf-8"), f)
        po = CLOCK / ("contents/locale/et/LC_MESSAGES/"
                      "plasma_applet_com.koollook.digitalclock.po")
        self.assertTrue(po.exists())
        self.assertIn("Peida kell", po.read_text(encoding="utf-8"))

    def test_config_keys_and_pages(self):
        xml = (CLOCK / "contents/config/main.xml").read_text()
        keys = set(re.findall(r'<entry name="(\w+)"', xml))
        for key in ("koollookMaskEnabled", "koollookMaskText",
                    "koollookMaskFontFamily", "koollookMaskFontSize",
                    "showSecondsMode", "selectedTimeZones"):
            self.assertIn(key, keys)
        config = (CLOCK / "contents/config/config.qml").read_text()
        for page in ("ConfigClockAppearance", "ConfigCalendar",
                     "ConfigTimeZones", "ConfigKoollooK"):
            self.assertIn(page, config)
            self.assertTrue(
                (CLOCK / "contents/ui/config" / (page + ".qml")).exists())
        # cfg_ handshake keys exist in main.xml
        for f in (CLOCK / "contents/ui/config").glob("*.qml"):
            for key in re.findall(r"cfg_(\w+?)(?:Default)?\b",
                                  f.read_text(encoding="utf-8")):
                if key.endswith("Default"):
                    continue
                self.assertIn(key, keys, "%s: %s" % (f, key))


    def test_vendored_module_packaged(self):
        # sync-shared vendors adapter+qmldir into the plasmoid and
        # package.sh zips contents/ recursively, so the relative
        # import resolves inside the installed .plasmoid.
        sync = (HERE / "scripts/sync-shared.sh").read_text()
        self.assertIn("org/koollook/plasma", sync)
        self.assertIn("shared/plasma/PlasmaAdapter.qml", sync)
        self.assertIn("shared/plasma/qmldir", sync)
        qmldir = (HERE / "shared/plasma/qmldir").read_text()
        self.assertIn("module org.koollook.plasma", qmldir)
        self.assertIn("PlasmaAdapter 1.0 PlasmaAdapter.qml", qmldir)
        package = (HERE / "scripts/package.sh").read_text()
        self.assertIn("zip_add \"$out\" metadata.json contents LICENSE", package)
        self.assertIn("package_one com.koollook.digitalclock", package)

    def test_copy_submenu_grouped(self):
        # Grouped submenu via PlasmaExtras.Menu (native QMenu);
        # QQC2.Menu on Queen 6.8.4 showed only the Copy entry and
        # anchored over the panel. Not private ClipboardMenu.
        self.assertIn('text: i18n("Copy to Clipboard")', MAIN)
        self.assertGreaterEqual(MAIN.count("PlasmaExtras.Menu {"), 2)
        self.assertNotIn("QQC2.Menu", MAIN)
        self.assertNotIn("QQC2.MenuItem", MAIN)
        self.assertIn("Qt.LeftButton | Qt.RightButton", MAIN)
        self.assertIn("contextMenu.openRelative()", MAIN)
        self.assertIn("visualParent: compact", MAIN)
        for placement in ("RightPosedTopAlignedPopup",
                          "BottomPosedLeftAlignedPopup",
                          "LeftPosedTopAlignedPopup",
                          "TopPosedLeftAlignedPopup"):
            self.assertIn(placement, MAIN)
        # All entries present in order, separators between groups.
        order = ['i18n("Copy to Clipboard")',
                 'i18n("Hide Clock (KoollooK Mask)")',
                 'i18n("Configure...")',
                 'i18n("Add or Manage Widgets',
                 'i18n("Show Panel Configuration")']
        idx = [MAIN.index(x) for x in order]
        self.assertEqual(idx, sorted(idx))
        self.assertGreaterEqual(
            MAIN.count("PlasmaExtras.MenuItem { separator: true }"), 3)
        self.assertIn("Plasmoid.contextualActions: [maskAction]", MAIN)
        self.assertNotIn("Copy to Clipboard: %1", MAIN)
        self.assertNotIn("private.digitalclock", MAIN)
        self.assertNotIn("ClipboardMenu", MAIN.replace(
            "private\n    // ClipboardMenu", ""))
        for fmt in ('"yyyy-MM-dd"', '"yyyy-MM-dd HH:mm"',
                    'i18n("Other Calendars")',
                    'i18n("Hide Clock (KoollooK Mask)")',
                    'i18n("Configure...")'):
            self.assertIn(fmt, MAIN)
        meta = json.loads((CLOCK / "metadata.json").read_text())
        self.assertEqual(meta["KPlugin"]["Version"], "1.1.27")

    def test_panel_context_menu_entries(self):
        # Panel entries kept like stock clock, separated from our
        # items, bound to containment internal actions (shell
        # wording/locale/locked state), no private APIs.
        self.assertIn('containment.internalAction("add widgets")', MAIN)
        self.assertIn('containment.internalAction("configure")', MAIN)
        self.assertIn("root.refreshPanelActions()", MAIN)
        self.assertIn('i18n("Add or Manage Widgets\u2026")', MAIN)
        self.assertIn('i18n("Show Panel Configuration")', MAIN)
        self.assertIn("root.triggerPanelAction(", MAIN)
        self.assertIn("action.trigger()", MAIN)
        # Never silently hidden: no visible binding on panel items.
        self.assertNotIn("addWidgetsAction.visible\n", MAIN.replace(
            "addWidgetsAction.visible :", ""))
        self.assertNotIn("visible: !!root.addWidgetsAction", MAIN)
        self.assertNotIn("visible: !!root.panelConfigAction", MAIN)
        self.assertIn("panelDiagLogged", MAIN)
        # Applet configure: Plasma 6 internalAction, not Plasma 5
        # plasmoid.action (silently dead on Queen 1.1.26).
        self.assertIn('Plasmoid.internalAction("configure")', MAIN)
        self.assertIn("root.openConfigure()", MAIN)
        self.assertNotIn('plasmoid.action("configure")', MAIN)
        # Separator + panel items come after Configure (our menu).
        self.assertLess(MAIN.index('i18n("Configure...")'),
                        MAIN.index('i18n("Add or Manage Widgets'))
        self.assertLess(MAIN.index('i18n("Add or Manage Widgets'),
                        MAIN.index('i18n("Show Panel Configuration")'))
        po = (CLOCK / "contents/locale/et/LC_MESSAGES/"
              "plasma_applet_com.koollook.digitalclock.po").read_text(
                  encoding="utf-8")
        self.assertIn("Lisa v\u00f5i halda vidinaid", po)
        self.assertIn("paneeli seadistust", po)


if __name__ == "__main__":
    unittest.main(verbosity=2)


class PlasmaStyleTest(unittest.TestCase):
    def test_follows_plasma_style(self):
        self.assertIn("org.kde.plasma.components as PlasmaComponents3", MAIN)
        self.assertIn("PlasmaComponents3.Label", MAIN)
        self.assertIn("Kirigami.Theme.Complementary", MAIN)
        self.assertIn("fontSizeMode:", MAIN)
        self.assertIn("Text.Fit", MAIN)
        self.assertIn("PlasmaExtras.Representation", MAIN)
        self.assertIn("palette.window: Kirigami.Theme.backgroundColor", MAIN)
        popup = (CLOCK / "contents/ui/CalendarPopup.qml").read_text()
        self.assertIn("PlasmaComponents3.TabBar", popup)
        self.assertNotIn("QQC2.Label", popup)
        mask = (CLOCK / "contents/ui/MaskLabel.qml").read_text()
        self.assertIn("PlasmaComponents3.Label", mask)


class ClockColorGradientTest(unittest.TestCase):
    def test_elephant_default_configurable_gradient(self):
        kcfg = (CLOCK / "contents/config/main.xml").read_text()
        self.assertIn('name="clockTextColor"', kcfg)
        self.assertIn("<default>#e7bf7e</default>", kcfg)
        self.assertIn('name="koollookMaskColor"', kcfg)
        self.assertIn('name="gradientEnabled"', kcfg)
        self.assertIn('name="gradientColor"', kcfg)
        self.assertIn("<default>#00d3b8</default>", kcfg)
        self.assertIn("root.clockColor", MAIN)
        self.assertIn("gradientEnabled", MAIN)
        self.assertIn("maskColor: root.maskColor", MAIN)
        cfg = (CLOCK / "contents/ui/config/ConfigKoollooK.qml").read_text()
        for key in ("cfg_clockTextColor", "cfg_koollookMaskColor",
                    "cfg_gradientEnabled", "cfg_gradientColor",
                    "cfg_gradientAngle", "cfg_gradientOpacity"):
            self.assertIn(key, cfg)
            self.assertIn(key + "Default", cfg)
        mask = (CLOCK / "contents/ui/MaskLabel.qml").read_text()
        self.assertIn("maskColor", mask)
