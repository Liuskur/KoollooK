// SPDX-License-Identifier: MIT
import QtQuick
import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18n("Appearance")
        icon: "preferences-desktop-theme"
        source: "config/ConfigAppearance.qml"
    }
    ConfigCategory {
        name: i18n("Visualizer")
        icon: "audio-input-microphone"
        source: "config/ConfigGeneral.qml"
    }
}
