// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: root
    implicitWidth: Kirigami.Units.gridUnit * 28
    implicitHeight: Kirigami.Units.gridUnit * 24

    // Effective value: main.qml clamps hand-edited config to 0..6
    // (fallback Monday); show that, not the raw stored value. The
    // stored value is only rewritten when the user picks a day.
    property int cfg_firstDayOfWeek: 1
    property int cfg_firstDayOfWeekDefault: 1
    property alias cfg_showWeekNumbers: weekNumbers.checked
    property var cfg_enabledCalendarPlugins
    property int cfg_eventLookaheadDays: 14
    property int cfg_eventLookaheadDaysDefault: 14
    property bool _ready: false

    QQC2.ScrollView {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth

        Kirigami.FormLayout {
            width: scroll.availableWidth

    ComboBox {
        id: firstDayCombo
        currentIndex: Math.max(0, Math.min(count - 1, root.cfg_firstDayOfWeek))
        onActivated: function (idx) { root.cfg_firstDayOfWeek = idx }
        Kirigami.FormData.label: i18n("First day of week:")
        model: [
            i18n("Sunday"),
            i18n("Monday"),
            i18n("Tuesday"),
            i18n("Wednesday"),
            i18n("Thursday"),
            i18n("Friday"),
            i18n("Saturday")
        ]
    }
    CheckBox {
        id: weekNumbers
        Kirigami.FormData.label: i18n("Week numbers:")
        text: i18n("Show")
    }

    ComboBox {
        id: lookaheadCombo
        Kirigami.FormData.label: i18n("Upcoming events:")
        model: [i18n("Next 7 days"), i18n("Next 14 days"), i18n("Next 30 days"), i18n("Next 60 days")]
        property var days: [7, 14, 30, 60]
        Component.onCompleted: {
            var i
            currentIndex = 1
            for (i = 0; i < days.length; i++) {
                if (days[i] === root.cfg_eventLookaheadDays)
                    currentIndex = i
            }
        }
        onActivated: function (idx) { root.cfg_eventLookaheadDays = days[idx] }
    }

    CheckBox {
        id: holidays
        Kirigami.FormData.label: i18n("Holidays:")
        text: i18n("Show regional holidays")
        checked: (cfg_enabledCalendarPlugins || []).indexOf("holidaysevents") !== -1
        onToggled: root._syncPlugins()
    }

    CheckBox {
        id: astronomical
        Kirigami.FormData.label: i18n("Sky events:")
        text: i18n("Show astronomical events")
        checked: (cfg_enabledCalendarPlugins || []).indexOf("astronomicalevents") !== -1
        onToggled: root._syncPlugins()
    }
        }
    }

    function _syncPlugins() {
        var list = []
        if (holidays.checked)
            list.push("holidaysevents")
        if (astronomical.checked)
            list.push("astronomicalevents")
        cfg_enabledCalendarPlugins = list
    }
}
