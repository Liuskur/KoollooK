// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import "../org/koollook/location"
import "../planetNames.js" as PlanetNames

Item {
    id: root
    implicitWidth: Kirigami.Units.gridUnit * 28
    implicitHeight: Kirigami.Units.gridUnit * 24

    property string title
    property string cfg_location: ""
    property string cfg_locationDefault: "Tallinn"
    property double cfg_latitude: 0
    property double cfg_latitudeDefault: 59.43696
    property double cfg_longitude: 0
    property double cfg_longitudeDefault: 24.75353
    property double cfg_planetScale: 1.8
    property double cfg_planetScaleDefault: 1.8
    property string cfg_planetNameLanguage: "auto"
    property string cfg_planetNameLanguageDefault: "auto"
    property bool cfg_showSkyLabels: false
    property bool cfg_showSkyLabelsDefault: false
    property bool cfg_showClock: true
    property bool cfg_showClockDefault: true
    property int cfg_celestialTrackTransparencyPct: 87
    property int cfg_celestialTrackTransparencyPctDefault: 87
    // Legacy per-body keys (pre-0.7.15): kept in sync with the single
    // celestial value so migration/fallback stays consistent.
    property int cfg_planetTrackTransparencyPct: 87
    property int cfg_planetTrackTransparencyPctDefault: 87
    property int cfg_sunTrackTransparencyPct: 87
    property int cfg_sunTrackTransparencyPctDefault: 87
    property int cfg_moonTrackTransparencyPct: 87
    property int cfg_moonTrackTransparencyPctDefault: 87
    property int cfg_scrubberTransparencyPct: 0
    property int cfg_scrubberTransparencyPctDefault: 0
    property int cfg_refreshIntervalSec: 60
    property int cfg_refreshIntervalSecDefault: 60
    property int cfg_moonDarknessPct: 62
    property int cfg_moonDarknessPctDefault: 62
    property int cfg_sizePctSun: 100
    property int cfg_sizePctSunDefault: 100
    property int cfg_trackHeightPctSun: 100
    property int cfg_trackHeightPctSunDefault: 100
    property int cfg_sizePctMoon: 100
    property int cfg_sizePctMoonDefault: 100
    property int cfg_trackHeightPctMoon: 100
    property int cfg_trackHeightPctMoonDefault: 100
    property int cfg_sizePctMercury: 100
    property int cfg_sizePctMercuryDefault: 100
    property int cfg_trackHeightPctMercury: 100
    property int cfg_trackHeightPctMercuryDefault: 100
    property int cfg_sizePctVenus: 100
    property int cfg_sizePctVenusDefault: 100
    property int cfg_trackHeightPctVenus: 100
    property int cfg_trackHeightPctVenusDefault: 100
    property int cfg_sizePctMars: 100
    property int cfg_sizePctMarsDefault: 100
    property int cfg_trackHeightPctMars: 100
    property int cfg_trackHeightPctMarsDefault: 100
    property int cfg_sizePctJupiter: 100
    property int cfg_sizePctJupiterDefault: 100
    property int cfg_trackHeightPctJupiter: 100
    property int cfg_trackHeightPctJupiterDefault: 100
    property int cfg_sizePctSaturn: 100
    property int cfg_sizePctSaturnDefault: 100
    property int cfg_trackHeightPctSaturn: 100
    property int cfg_trackHeightPctSaturnDefault: 100
    property int cfg_sizePctUranus: 100
    property int cfg_sizePctUranusDefault: 100
    property int cfg_trackHeightPctUranus: 100
    property int cfg_trackHeightPctUranusDefault: 100
    property int cfg_sizePctNeptune: 100
    property int cfg_sizePctNeptuneDefault: 100
    property int cfg_trackHeightPctNeptune: 100
    property int cfg_trackHeightPctNeptuneDefault: 100
    property var cfg_styleMode
    property var cfg_styleModeDefault
    property var cfg_appearance
    property var cfg_appearanceDefault
    property var cfg_cornerRadius
    property var cfg_cornerRadiusDefault
    property var cfg_roundnessX10
    property var cfg_roundnessX10Default
    property var cfg_refractThickness
    property var cfg_refractThicknessDefault
    property var cfg_refractIORx100
    property var cfg_refractIORx100Default
    property var cfg_refractScale
    property var cfg_refractScaleDefault
    property var cfg_tintAlphaPct
    property var cfg_tintAlphaPctDefault
    property var cfg_chromaStrengthPct
    property var cfg_chromaStrengthPctDefault
    property var cfg_specStrengthPct
    property var cfg_specStrengthPctDefault
    property var cfg_blurRadiusPx
    property var cfg_blurRadiusPxDefault
    property var cfg_realtimeRefraction
    property var cfg_realtimeRefractionDefault
    property var cfg_hideFrame
    property var cfg_hideFrameDefault
    property bool _ready: false

    readonly property var langLabels: {
        var out = []
        var ids = PlanetNames.LANG_IDS
        var i, id, loc, label
        for (i = 0; i < ids.length; i++) {
            id = ids[i]
            if (id === "auto")
                label = i18n("Automatic (location, else Plasma language)")
            else if (id === "system")
                label = i18n("Plasma language")
            else {
                loc = Qt.locale(id)
                label = loc.nativeLanguageName && loc.nativeLanguageName.length ? loc.nativeLanguageName : id
            }
            out.push(label)
        }
        return out
    }

    readonly property var bodyRows: [
        { name: "Sun", label: i18n("Sun") },
        { name: "Moon", label: i18n("Moon") },
        { name: "Mercury", label: i18n("Mercury") },
        { name: "Venus", label: i18n("Venus") },
        { name: "Mars", label: i18n("Mars") },
        { name: "Jupiter", label: i18n("Jupiter") },
        { name: "Saturn", label: i18n("Saturn") },
        { name: "Uranus", label: i18n("Uranus") },
        { name: "Neptune", label: i18n("Neptune") }
    ]

    QQC2.ScrollView {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        contentHeight: column.implicitHeight + (Kirigami.Units.largeSpacing * 2) * 2

    ColumnLayout {
        id: column
        x: Kirigami.Units.largeSpacing * 2
        y: Kirigami.Units.largeSpacing * 2
        width: scroll.availableWidth - (Kirigami.Units.largeSpacing * 2) * 2
        spacing: Kirigami.Units.largeSpacing

        LocationSearch {
            id: loc
            Layout.fillWidth: true
            locationName: root.cfg_location
            latitude: root.cfg_latitude
            longitude: root.cfg_longitude
            onLocationNameChanged: if (root._ready) root.cfg_location = locationName
            onLatitudeChanged: if (root._ready) root.cfg_latitude = latitude
            onLongitudeChanged: if (root._ready) root.cfg_longitude = longitude
        }

        Kirigami.Separator { Layout.fillWidth: true }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            ComboBox {
                id: langCombo
                Kirigami.FormData.label: i18n("Celestial bodies names:")
                model: root.langLabels
                currentIndex: Math.max(0, PlanetNames.LANG_IDS.indexOf(root.cfg_planetNameLanguage))
                onActivated: function (idx) {
                    root.cfg_planetNameLanguage = PlanetNames.LANG_IDS[idx]
                }
            }

            SpinBox {
                id: planetScaleSpin
                Kirigami.FormData.label: i18n("Celestial bodies size (×10):")
                from: 5
                to: 30
                stepSize: 1
                onValueChanged: {
                    if (root._ready)
                        root.cfg_planetScale = value / 10.0
                }
            }

            CheckBox {
                id: skyLabelsCheck
                Kirigami.FormData.label: i18n("Sky labels:")
                text: i18n("Show celestial body name labels in the sky")
                checked: root.cfg_showSkyLabels
                onToggled: root.cfg_showSkyLabels = checked
            }

            CheckBox {
                id: clockCheck
                Kirigami.FormData.label: i18n("Clock:")
                text: i18n("Show clock")
                checked: root.cfg_showClock
                onToggled: root.cfg_showClock = checked
            }

            SpinBox {
                id: scrubberTransparencySpin
                Kirigami.FormData.label: i18n("Time scrubber transparency (%):")
                from: 0
                to: 100
                stepSize: 1
                value: root.cfg_scrubberTransparencyPct
                onValueChanged: {
                    if (root._ready)
                        root.cfg_scrubberTransparencyPct = value
                }
            }

            SpinBox {
                id: refreshIntervalSpin
                Kirigami.FormData.label: i18n("Refresh interval (s):")
                from: 1
                to: 3600
                stepSize: 1
                value: root.cfg_refreshIntervalSec
                onValueChanged: {
                    if (root._ready)
                        root.cfg_refreshIntervalSec = value
                }
            }

            SpinBox {
                id: moonDarknessSpin
                Kirigami.FormData.label: i18n("Moon darkness intensity (%):")
                from: 0
                to: 100
                stepSize: 1
                value: root.cfg_moonDarknessPct
                onValueChanged: {
                    if (root._ready)
                        root.cfg_moonDarknessPct = value
                }
            }

            SpinBox {
                id: celestialTrackSpin
                Kirigami.FormData.label: i18n("Celestial bodies track transparency (%):")
                from: 0
                to: 100
                stepSize: 1
                value: root.cfg_celestialTrackTransparencyPct
                onValueChanged: {
                    if (root._ready) {
                        root.cfg_celestialTrackTransparencyPct = value
                        root.cfg_planetTrackTransparencyPct = value
                        root.cfg_sunTrackTransparencyPct = value
                        root.cfg_moonTrackTransparencyPct = value
                    }
                }
            }
        }

        Kirigami.Separator { Layout.fillWidth: true }

        Label {
            Layout.fillWidth: true
            font.bold: true
            text: i18n("Celestial bodies:")
        }

        Repeater {
            model: root.bodyRows
            delegate: RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Label {
                    text: modelData.label
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 6
                }
                Label { text: i18n("Size (%):") }
                SpinBox {
                    from: 10
                    to: 300
                    stepSize: 5
                    value: root["cfg_sizePct" + modelData.name]
                    onValueChanged: {
                        if (root._ready)
                            root["cfg_sizePct" + modelData.name] = value
                    }
                }
                Label { text: i18n("Track height (%):") }
                SpinBox {
                    from: 10
                    to: 200
                    stepSize: 5
                    value: root["cfg_trackHeightPct" + modelData.name]
                    onValueChanged: {
                        if (root._ready)
                            root["cfg_trackHeightPct" + modelData.name] = value
                    }
                }
            }
        }

        Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.7
            text: i18n("Automatic celestial body names use the country at this location (KDE locale data). Plasma language follows Regional Settings. Search sets latitude and longitude. Glass settings are on the Appearance tab.")
        }
    }
    }

    Component.onCompleted: {
        planetScaleSpin.value = Math.round(cfg_planetScale * 10)
        // Migrate a non-default legacy per-body value into the single
        // celestial setting the first time this page opens.
        if (cfg_celestialTrackTransparencyPct === 87
                && cfg_planetTrackTransparencyPct !== 87)
            cfg_celestialTrackTransparencyPct = cfg_planetTrackTransparencyPct
        _ready = true
    }
}
