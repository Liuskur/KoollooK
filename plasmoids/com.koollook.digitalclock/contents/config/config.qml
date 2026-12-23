// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
import QtQuick
import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18n("Appearance")
        icon: "preferences-desktop-theme"
        source: "config/ConfigClockAppearance.qml"
    }
    ConfigCategory {
        name: i18n("Calendar")
        icon: "view-calendar"
        source: "config/ConfigCalendar.qml"
    }
    ConfigCategory {
        name: i18n("Time Zones")
        icon: "clock"
        source: "config/ConfigTimeZones.qml"
    }
    ConfigCategory {
        name: i18n("KoollooK")
        icon: "view-hidden"
        source: "config/ConfigKoollooK.qml"
    }
}
