// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// Stock Calendar page parity incl. Available Add-Ons.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: root
    implicitWidth: Kirigami.Units.gridUnit * 30
    implicitHeight: Kirigami.Units.gridUnit * 28
    property alias cfg_showWeekNumbers: showWeekNumbers.checked
    property int cfg_firstDayOfWeek
    property alias cfg_alternateCalendar: alternate.checked
    property alias cfg_astronomicalEvents: astronomical.checked
    property alias cfg_holidaysEvents: holidays.checked
    property alias cfg_holidayCountry: holidayCountry.text
    property var cfg_enabledCalendarPlugins
    property bool cfg_showWeekNumbersDefault: false
    property int cfg_firstDayOfWeekDefault: -1
    property bool cfg_alternateCalendarDefault: false
    property bool cfg_astronomicalEventsDefault: false
    property bool cfg_holidaysEventsDefault: false
    property string cfg_holidayCountryDefault: "EE"
    property var cfg_enabledCalendarPluginsDefault: []

    function syncPlugins() {
        var list = []
        if (alternate.checked) list.push("alternatecalendar")
        if (astronomical.checked) list.push("astronomicalevents")
        if (holidays.checked) list.push("holidaysevents")
        cfg_enabledCalendarPlugins = list
    }

    QQC2.ScrollView {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        topPadding: Kirigami.Units.largeSpacing
        Kirigami.FormLayout {
            width: scroll.availableWidth
            QQC2.CheckBox {
                id: showWeekNumbers
                Kirigami.FormData.label:
                    i18n("General:")
                text: i18n("Show week numbers")
            }
            QQC2.ComboBox {
                id: firstDayCombo
                Kirigami.FormData.label:
                    i18n("First day of week:")
                model: [
                    i18n("Use region defaults"),
                    i18n("Sunday"),
                    i18n("Monday"),
                    i18n("Tuesday"),
                    i18n("Wednesday"),
                    i18n("Thursday"),
                    i18n("Friday"),
                    i18n("Saturday")
                ]
                currentIndex: Math.max(0, Math.min(count - 1,
                    root.cfg_firstDayOfWeek + 1))
                onActivated: root.cfg_firstDayOfWeek = currentIndex - 1
            }
            Kirigami.Separator {
                Layout.fillWidth: true
                Kirigami.FormData.isSection: true
                Kirigami.FormData.label:
                    i18n("Available Add-Ons")
            }
            QQC2.CheckBox {
                id: alternate
                text: i18n("Alternate Calendar")
                onToggled: root.syncPlugins()
            }
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                opacity: 0.7
                text: i18n("Show dates in an alternate calendar system, such as Chinese Lunar or Islamic. Not available in this build; the setting is stored.")
            }
            QQC2.CheckBox {
                id: astronomical
                text: i18n("Astronomical Events")
                onToggled: root.syncPlugins()
            }
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                opacity: 0.7
                text: i18n("Show lunar phases, solstices, and equinoxes")
            }
            QQC2.CheckBox {
                id: holidays
                text: i18n("Holidays")
                onToggled: root.syncPlugins()
            }
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                opacity: 0.7
                text: i18n("Show public holidays in various countries or states. Estonian (EE) holidays are built in.")
            }
            QQC2.TextField {
                id: holidayCountry
                visible: holidays.checked
                Kirigami.FormData.label:
                    i18n("Holiday country:")
                placeholderText: "EE"
            }
        }
    }
}
