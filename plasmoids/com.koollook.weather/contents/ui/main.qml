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
            spacing: Kirigami.Units.smallSpacing
            clip: true

            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: Plasmoid.configuration.location || ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.weight: Font.DemiBold
                color: colors.foreground
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing

                WeatherIcon {
                    iconName: wx.iconName
                    size: Kirigami.Units.gridUnit * 3.5
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    PlasmaComponents.Label {
                        text: wx.hasData ? wx.formatTemp(wx.temperature) : (wx.loading ? i18n("Loading…") : "—")
                        font.pixelSize: Kirigami.Units.gridUnit * 2.0
                        font.weight: Font.Light
                        color: colors.foreground
                    }
                    PlasmaComponents.Label {
                        text: wx.conditionText
                        color: colors.foreground
                        opacity: 0.85
                    }
                    PlasmaComponents.Label {
                        visible: wx.hasData
                        text: i18n("Feels like %1", wx.formatTemp(wx.feelsLike))
                        color: colors.foreground
                        opacity: 0.7
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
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
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                    }
                    PlasmaComponents.Label {
                        text: i18n("%1 hPa", Math.round(wx.pressure))
                        color: colors.foreground
                        opacity: 0.8
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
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
                        implicitWidth: Kirigami.Units.gridUnit * 1.5
                        implicitHeight: Kirigami.Units.gridUnit * 1.5
                        imagePath: "weather/wind-arrows"
                        elementId: parent.arrow
                        visible: parent.arrow.length > 0
                    }
                    PlasmaComponents.Label {
                        id: windSpeedLabel
                        anchors.top: windArrow.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: colors.foreground
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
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
                Layout.preferredHeight: Kirigami.Units.gridUnit * 5.2
                orientation: ListView.Horizontal
                clip: true
                spacing: 0
                model: wx.hourly
                delegate: Item {
                    width: Math.max(Kirigami.Units.gridUnit * 2.4,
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
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            color: colors.foreground
                            opacity: 0.7
                        }
                        WeatherIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            iconName: modelData ? modelData.icon : ""
                            size: Kirigami.Units.gridUnit * 1.5
                        }
                        PlasmaComponents.Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData ? (modelData.temp || "—") : "—"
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
                Item { Layout.preferredWidth: Kirigami.Units.gridUnit * 2.6 }
                Repeater {
                    model: wx.slotHours
                    PlasmaComponents.Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: wx.formatHour(modelData)
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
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
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        PlasmaComponents.Label {
                            text: modelData ? (modelData.name || "") : ""
                        textFormat: Text.PlainText
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 2.6
                            color: colors.foreground
                            font.weight: Font.DemiBold
                        }
                        Repeater {
                            model: modelData ? (modelData.slots || []) : []
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: Kirigami.Units.gridUnit * 1.25
                                WeatherIcon {
                                    anchors.centerIn: parent
                                    iconName: modelData ? modelData.icon : ""
                                    // Shrink with a very narrow cell rather
                                    // than overflowing into the next slot.
                                    size: Math.min(Kirigami.Units.gridUnit * 1.25,
                                                   parent.width > 0 ? parent.width
                                                                    : Kirigami.Units.gridUnit * 1.25)
                                }
                            }
                        }
                        PlasmaComponents.Label {
                            text: modelData ? (modelData.high || "—") : "—"
                            color: colors.foreground
                            font.weight: Font.DemiBold
                        }
                        PlasmaComponents.Label {
                            text: modelData ? (modelData.low || "—") : "—"
                            color: colors.foreground
                            opacity: 0.65
                        }
                    }
                }
            }
        }
    }
}
