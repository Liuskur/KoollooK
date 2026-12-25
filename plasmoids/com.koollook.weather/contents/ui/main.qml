// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import "org/koollook/glass"
import org.kde.ksvg as KSvg

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    Plasmoid.icon: "weather-clouds"
    toolTipMainText: i18n("Koollook Weather")
    toolTipSubText: i18n("Weather at your chosen station")
    preferredRepresentation: fullRepresentation
    switchWidth: Kirigami.Units.gridUnit * 10
    switchHeight: Kirigami.Units.gridUnit * 8

    KoollookColors {
        id: colors
        styleMode: Plasmoid.configuration.styleMode
        appearance: Plasmoid.configuration.appearance
    }

    WeatherModel {
        id: wx
        source: Plasmoid.configuration.source && Plasmoid.configuration.source.length
            ? Plasmoid.configuration.source
            : "bbcukmet|weather|Tallinn, Estonia, EE|588409"
        latitude: Plasmoid.configuration.latitude
        longitude: Plasmoid.configuration.longitude
        temperatureUnit: Plasmoid.configuration.temperatureUnit
    }

    // WeatherModel refreshes itself on completion and whenever source /
    // coordinates / temperature unit change, so no Connections are needed
    // here (they used to double every request).
    Timer {
        interval: 15 * 60 * 1000
        running: true
        repeat: true
        onTriggered: wx.refresh()
    }

    compactRepresentation: MouseArea {
        Layout.minimumWidth: compactRow.implicitWidth
        Layout.minimumHeight: Kirigami.Units.gridUnit
        onClicked: root.expanded = !root.expanded

        RowLayout {
            id: compactRow
            anchors.fill: parent
            spacing: Kirigami.Units.smallSpacing
            WeatherIcon {
                iconName: wx.iconName
                size: Kirigami.Units.gridUnit
            }
            PlasmaComponents.Label {
                text: wx.hasData ? wx.formatTemp(wx.temperature) : "…"
                font.weight: Font.DemiBold
            }
        }
    }

    fullRepresentation: Item {
        id: weatherRoot
        Layout.preferredWidth: Kirigami.Units.gridUnit * 22
        Layout.preferredHeight: Kirigami.Units.gridUnit * 22
        Layout.minimumWidth: Kirigami.Units.gridUnit * 14
        Layout.minimumHeight: Kirigami.Units.gridUnit * 14
        clip: true

        // Wall-calendar scale: bottom half of a vertical monitor is
        // far larger than the 22-gridUnit design size; icons and text
        // scale with the widget so it fills that presence. Compact
        // panel representation is unaffected.
        // Scale by the inner box (after frame padding), not the
        // outer box: scaling by outer size pushed the last daily
        // row under the bottom edge.
        readonly property real wallScale: Math.max(1, Math.min(3,
            Math.min(Math.max(0, width - 2 * innerPad) / (Kirigami.Units.gridUnit * 22),
                     Math.max(0, height - 2 * innerPad) / (Kirigami.Units.gridUnit * 22))))
        readonly property real baseFont: Kirigami.Units.gridUnit * 0.85 * wallScale
        readonly property real smallFontPx: Kirigami.Units.gridUnit * 0.72 * wallScale

        readonly property real innerPad: {
            if (Plasmoid.configuration.hideFrame)
                return Kirigami.Units.smallSpacing
            var r = Number(Plasmoid.configuration.cornerRadius)
            if (!isFinite(r) || r < 0)
                r = 48
            return Math.max(Kirigami.Units.largeSpacing, Math.min(36, r * 0.22))
        }

        KoollookFrame {
            anchors.fill: parent
        }

        ColumnLayout {
            id: weatherBody
            anchors.fill: parent
            anchors.margins: weatherRoot.innerPad
            spacing: Kirigami.Units.smallSpacing * weatherRoot.wallScale
            clip: true

            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: Plasmoid.configuration.location || ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.weight: Font.DemiBold
                font.pixelSize: weatherRoot.baseFont * 1.25
                color: colors.foreground
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing

                WeatherIcon {
                    iconName: wx.iconName
                    size: Kirigami.Units.gridUnit * 3.5 * weatherRoot.wallScale
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    PlasmaComponents.Label {
                        text: wx.hasData ? wx.formatTemp(wx.temperature) : (wx.loading ? i18n("Loading…") : "—")
                        font.pixelSize: Kirigami.Units.gridUnit * 2.0 * weatherRoot.wallScale
                        font.weight: Font.Light
                        color: colors.foreground
                    }
                    PlasmaComponents.Label {
                        text: wx.conditionText
                        font.pixelSize: weatherRoot.baseFont
                        color: colors.foreground
                        opacity: 0.85
                    }
                    PlasmaComponents.Label {
                        visible: wx.hasData
                        text: i18n("Feels like %1", wx.formatTemp(wx.feelsLike))
                        color: colors.foreground
                        opacity: 0.7
                        font.pixelSize: weatherRoot.smallFontPx
                    }
                }

                ColumnLayout {
                    // At the minimum widget width the hero icon + wind
                    // column leave no room for this; hide rather than clip.
                    visible: wx.hasData && weatherRoot.width > Kirigami.Units.gridUnit * 17
                    spacing: 0
                    Layout.alignment: Qt.AlignVCenter
                    PlasmaComponents.Label {
                        text: i18n("Humidity %1%", Math.round(wx.humidity))
                        color: colors.foreground
                        opacity: 0.8
                        font.pixelSize: weatherRoot.smallFontPx
                    }
                    PlasmaComponents.Label {
                        text: i18n("%1 hPa", Math.round(wx.pressure))
                        color: colors.foreground
                        opacity: 0.8
                        font.pixelSize: weatherRoot.smallFontPx
                    }
                }

                Item {
                    visible: wx.hasData
                    Layout.alignment: Qt.AlignTop | Qt.AlignRight
                    readonly property string arrow: wx.windArrow()
                    implicitWidth: Math.max(windArrow.implicitWidth, windSpeedLabel.implicitWidth, Kirigami.Units.gridUnit * 1.5)
                    implicitHeight: windArrow.implicitHeight + windSpeedLabel.implicitHeight

                    KSvg.SvgItem {
                        id: windArrow
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitWidth: Kirigami.Units.gridUnit * 1.5 * weatherRoot.wallScale
                        implicitHeight: Kirigami.Units.gridUnit * 1.5 * weatherRoot.wallScale
                        imagePath: "weather/wind-arrows"
                        elementId: parent.arrow
                        visible: parent.arrow.length > 0
                    }
                    PlasmaComponents.Label {
                        id: windSpeedLabel
                        anchors.top: windArrow.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: colors.foreground
                        font.pixelSize: weatherRoot.smallFontPx
                        text: wx.windSpeed < 0.5 ? i18nc("Wind condition", "Calm") : (Math.round(wx.windSpeed) + " m/s")
                    }
                }
            }

            PlasmaComponents.Label {
                visible: wx.error.length > 0
                Layout.fillWidth: true
                text: wx.error
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: colors.foreground
            }


            ListView {
                id: hourlyView
                visible: wx.hourly.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Kirigami.Units.gridUnit * 5.2 * weatherRoot.wallScale
                Layout.minimumHeight: 0
                Layout.fillHeight: true
                orientation: ListView.Horizontal
                clip: true
                spacing: 0
                model: wx.hourly
                delegate: Item {
                    width: Math.max(Kirigami.Units.gridUnit * 2.4 * weatherRoot.wallScale,
                                    (isFinite(hourlyView.width) ? hourlyView.width : 0)
                                    / Math.max(1, hourlyView.count))
                    height: hourlyView.height
                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 2
                        PlasmaComponents.Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData ? (modelData.label || "") : ""
                        textFormat: Text.PlainText
                            font.pixelSize: weatherRoot.smallFontPx
                            color: colors.foreground
                            opacity: 0.7
                        }
                        WeatherIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            iconName: modelData ? modelData.icon : ""
                            size: Kirigami.Units.gridUnit * 1.5 * weatherRoot.wallScale
                        }
                        PlasmaComponents.Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData ? (modelData.temp || "—") : "—"
                            font.pixelSize: weatherRoot.baseFont
                            color: colors.foreground
                        }
                    }
                }
            }
            Kirigami.Separator {
                Layout.fillWidth: true
                visible: wx.daily.length > 0
                opacity: 0.3
            }

            RowLayout {
                Layout.fillWidth: true
                visible: wx.daily.length > 0
                Item { Layout.preferredWidth: Kirigami.Units.gridUnit * 2.6 * weatherRoot.wallScale }
                Repeater {
                    model: wx.slotHours
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: wx.formatHour(modelData)
                        font.pixelSize: weatherRoot.smallFontPx
                        color: colors.foreground
                        opacity: 0.45
                    }
                }
                PlasmaComponents.Label { text: "88°"; opacity: 0; font.weight: Font.DemiBold }
                PlasmaComponents.Label { text: "88°"; opacity: 0 }
            }

            Repeater {
                model: wx.daily
                delegate: ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 0
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        PlasmaComponents.Label {
                            text: modelData ? (modelData.name || "") : ""
                        textFormat: Text.PlainText
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 2.6 * weatherRoot.wallScale
                            color: colors.foreground
                            font.pixelSize: weatherRoot.baseFont
                            font.weight: Font.DemiBold
                        }
                        Repeater {
                            model: modelData ? (modelData.slots || []) : []
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.minimumHeight: 0
                                Layout.preferredHeight: Kirigami.Units.gridUnit * 1.25 * weatherRoot.wallScale
                                WeatherIcon {
                                    anchors.centerIn: parent
                                    iconName: modelData ? modelData.icon : ""
                                    // Shrink with the cell (width AND
                                    // height) so the row always fits
                                    // inside the box it is in.
                                    size: Math.max(0, Math.min(
                                        Kirigami.Units.gridUnit * 1.25 * weatherRoot.wallScale,
                                        parent.width > 0 ? parent.width
                                                         : Kirigami.Units.gridUnit * 1.25 * weatherRoot.wallScale,
                                        parent.height > 0 ? parent.height
                                                          : Kirigami.Units.gridUnit * 1.25 * weatherRoot.wallScale))
                                }
                            }
                        }
                        PlasmaComponents.Label {
                            text: modelData ? (modelData.high || "—") : "—"
                            font.pixelSize: weatherRoot.baseFont
                            color: colors.foreground
                            font.weight: Font.DemiBold
                        }
                        PlasmaComponents.Label {
                            text: modelData ? (modelData.low || "—") : "—"
                            font.pixelSize: weatherRoot.baseFont
                            color: colors.foreground
                            opacity: 0.65
                        }
                    }
                }
            }
        }
    }
}
