// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// Stock Time Zones page parity: system zone, selected list,
// add/remove, scroll-to-switch.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: root
    implicitWidth: Kirigami.Units.gridUnit * 30
    implicitHeight: Kirigami.Units.gridUnit * 28
    property var cfg_selectedTimeZones
    property string cfg_lastSelectedTimezone
    property alias cfg_wheelChangesTimezone: wheelCheck.checked
    property var cfg_selectedTimeZonesDefault: ["Local"]
    property string cfg_lastSelectedTimezoneDefault: "Local"
    property bool cfg_wheelChangesTimezoneDefault: true

    function systemZone() {
        try {
            var z = Intl.DateTimeFormat().resolvedOptions().timeZone
            if (z) return z
        } catch (e) {}
        return "Local"
    }
    function zones() {
        return cfg_selectedTimeZones && cfg_selectedTimeZones.length
            ? cfg_selectedTimeZones : ["Local"]
    }
    function addZone(z) {
        z = z.trim()
        if (z === "") return
        var list = zones().slice()
        if (list.indexOf(z) < 0) list.push(z)
        cfg_selectedTimeZones = list
    }
    function removeZone(z) {
        var list = zones().filter(function(x) { return x !== z })
        if (list.length === 0) list = ["Local"]
        cfg_selectedTimeZones = list
        if (cfg_lastSelectedTimezone === z)
            cfg_lastSelectedTimezone = list[0]
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        anchors.topMargin: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            QQC2.Label {
                Layout.fillWidth: true
                font.bold: true
                text: i18n("Systemwide Time Zone")
            }
            QQC2.Button {
                text: i18n("Add Time Zone...")
                icon.name: "list-add"
                onClicked: addDialog.open()
            }
        }
        QQC2.RadioButton {
            text: root.systemZone()
            checked: root.cfg_lastSelectedTimezone === "Local"
                || root.cfg_lastSelectedTimezone === root.systemZone()
            onClicked: root.cfg_lastSelectedTimezone = "Local"
        }
        Kirigami.Separator { Layout.fillWidth: true }
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            visible: root.zones().length <= 1
            text: i18n("Add more time zones to display all of them in the applet's pop-up, or use one of them for the clock itself")
        }
        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: root.zones()
            delegate: RowLayout {
                width: ListView.view.width
                QQC2.RadioButton {
                    Layout.fillWidth: true
                    text: modelData === "Local"
                        ? i18n("Local (%1)", root.systemZone())
                        : modelData
                    checked: root.cfg_lastSelectedTimezone === modelData
                    onClicked: root.cfg_lastSelectedTimezone = modelData
                }
                QQC2.ToolButton {
                    icon.name: "list-remove"
                    enabled: modelData !== "Local"
                    onClicked: root.removeZone(modelData)
                }
            }
        }
        QQC2.CheckBox {
            id: wheelCheck
            text: i18n("Switch displayed time zone by scrolling over clock applet")
        }
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            opacity: 0.7
            text: i18n("Tip: Add your home time zone to this list to see the time there even when you're traveling. It will not be shown twice while at home. Using this feature does not change the systemwide time zone.")
        }
    }

    QQC2.Dialog {
        id: addDialog
        title: i18n("Add Time Zone")
        modal: true
        anchors.centerIn: parent
        standardButtons: QQC2.Dialog.Ok | QQC2.Dialog.Cancel
        onAccepted: root.addZone(zoneField.text !== ""
                                 ? zoneField.text : zoneCombo.currentText)
        ColumnLayout {
            QQC2.ComboBox {
                id: zoneCombo
                Layout.fillWidth: true
                model: ["Europe/Tallinn", "Europe/Helsinki", "Europe/Riga",
                    "Europe/Vilnius", "Europe/Stockholm", "Europe/Berlin",
                    "Europe/London", "Europe/Paris", "Europe/Kyiv",
                    "Europe/Moscow", "UTC", "America/New_York",
                    "America/Chicago", "America/Denver",
                    "America/Los_Angeles", "Asia/Tokyo", "Asia/Shanghai",
                    "Australia/Sydney"]
            }
            QQC2.TextField {
                id: zoneField
                Layout.fillWidth: true
                placeholderText: i18n("Or type an IANA name, e.g. Europe/Tallinn")
            }
        }
    }
}
