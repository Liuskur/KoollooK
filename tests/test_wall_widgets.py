# SPDX-License-Identifier: MIT
"""Wall widgets: elephant foreground, weather wall scale, planisphere clock."""
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent


def read(p):
    return (ROOT / p).read_text(encoding="utf-8")


class WallWidgetsTest(unittest.TestCase):
    def test_elephant_foreground_not_white(self):
        colors = read("shared/glass/KoollookColors.qml")
        self.assertIn("elephantYellow: koollookGold", colors)
        self.assertIn('koollookGold: "#e7bf7e"', colors)
        self.assertNotIn('return "#ffffff"', colors)
        card = read("plasmoids/com.koollook.calendar/contents/ui/EventCard.qml")
        self.assertNotIn("#ffffff", card)
        self.assertIn("#e7bf7e", card)

    def test_weather_wall_scale(self):
        w = read("plasmoids/com.koollook.weather/contents/ui/main.qml")
        self.assertIn("wallScale", w)
        self.assertIn("weatherRoot.wallScale", w)
        self.assertNotIn("Kirigami.Theme.smallFont.pointSize", w)

    def test_planisphere_clock_elephant_toggle(self):
        m = read("plasmoids/com.koollook.planisphere/contents/ui/main.qml")
        self.assertIn('color: "#ebe7bf7e"', m)
        self.assertIn("Plasmoid.configuration.showClock", m)
        self.assertIn('name="showClock"', read(
            "plasmoids/com.koollook.planisphere/contents/config/main.xml"))
        cfg = read("plasmoids/com.koollook.planisphere/contents/ui/config/ConfigGeneral.qml")
        self.assertIn('i18n("Show clock")', cfg)
        po = read("plasmoids/com.koollook.planisphere/contents/locale/et/"
                  "LC_MESSAGES/plasma_applet_com.koollook.planisphere.po")
        self.assertIn('msgid "Show clock"\nmsgstr "Näita kella"', po)

    def test_planisphere_track_transparency(self):
        m = read("plasmoids/com.koollook.planisphere/contents/ui/main.qml")
        for key in ("planetTrackTransparencyPct", "sunTrackTransparencyPct",
                    "moonTrackTransparencyPct"):
            self.assertIn("Plasmoid.configuration." + key, m)
            self.assertIn('name="%s"' % key, read(
                "plasmoids/com.koollook.planisphere/contents/config/main.xml"))
        self.assertIn("root.trackAlpha(o.name)", m)
        self.assertNotIn("rgba(200,215,235,0.13)", m)
        cfg = read("plasmoids/com.koollook.planisphere/contents/ui/config/ConfigGeneral.qml")
        for label in ("Planet track transparency (%):",
                      "Sun track transparency (%):",
                      "Moon track transparency (%):"):
            self.assertIn('i18n("%s")' % label, cfg)
        po = read("plasmoids/com.koollook.planisphere/contents/locale/et/"
                  "LC_MESSAGES/plasma_applet_com.koollook.planisphere.po")
        self.assertIn("Planeetide rajajoone läbipaistvus", po)
        self.assertIn("Päikese rajajoone läbipaistvus", po)
        self.assertIn("Kuu rajajoone läbipaistvus", po)


if __name__ == "__main__":
    unittest.main()
