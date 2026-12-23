// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ".."

Item {
    id: root
    implicitWidth: Kirigami.Units.gridUnit * 28
    implicitHeight: Kirigami.Units.gridUnit * 28

    property string title
    property alias cfg_source: loc.source
    property alias cfg_location: loc.locationName
    property alias cfg_provider: loc.provider
    property alias cfg_placeInfo: loc.placeInfo
    property alias cfg_latitude: loc.latitude
    property alias cfg_longitude: loc.longitude
    property string cfg_sourceDefault: "bbcukmet|weather|Tallinn, Estonia, EE|588409"
    property string cfg_locationDefault: "Tallinn, Estonia, EE"
    property string cfg_providerDefault: "bbcukmet"
    property string cfg_placeInfoDefault: "Tallinn, Estonia, EE|588409"
    property double cfg_latitudeDefault: 59.43696
    property double cfg_longitudeDefault: 24.75353
    property int cfg_temperatureUnit: 0
    property int cfg_temperatureUnitDefault: 0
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
        WeatherStationSearch {
            id: loc
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 20
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true
            ComboBox {
                id: unitCombo
                Kirigami.FormData.label: i18n("Temperature:")
                model: [i18n("Celsius"), i18n("Fahrenheit")]
                currentIndex: Math.max(0, Math.min(count - 1, root.cfg_temperatureUnit))
                onActivated: function (idx) { root.cfg_temperatureUnit = idx }
            }
        }
    }
    }
}
