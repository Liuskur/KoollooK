// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// Stock-parity calendar popup: Days/Months/Years tabs, Today nav,
// pin + configure header icons, locale weekday names, theme today
// highlight, week numbers, EE holidays, moon phase, selected time
// zones. All colors from Kirigami.Theme (theme-susceptible).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: root
    property var clock: null
    implicitWidth: Kirigami.Units.gridUnit * 24
    implicitHeight: Kirigami.Units.gridUnit * 24
    Layout.minimumWidth: implicitWidth
    Layout.minimumHeight: implicitHeight

    property date today: new Date()
    property int shownMonth: today.getMonth()
    property int shownYear: today.getFullYear()
    property date selected: today
    property int tab: 0 // 0 days 1 months 2 years
    readonly property int firstDay: plasmoid.configuration.firstDayOfWeek >= 0
        ? plasmoid.configuration.firstDayOfWeek
        : Qt.locale().firstDayOfWeek

    Timer {
        interval: 30000; running: root.visible; repeat: true
        onTriggered: root.today = new Date()
    }
    function goToday() {
        today = new Date(); selected = today
        shownMonth = today.getMonth(); shownYear = today.getFullYear()
        tab = 0
    }
    function shift(delta) {
        if (tab === 0) {
            var d = new Date(shownYear, shownMonth + delta, 1)
            shownYear = d.getFullYear(); shownMonth = d.getMonth()
        } else if (tab === 1) shownYear += delta
        else shownYear += delta * 12
    }
    function isoWeek(date) {
        var d = new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()))
        var day = d.getUTCDay() || 7
        d.setUTCDate(d.getUTCDate() + 4 - day)
        var start = new Date(Date.UTC(d.getUTCFullYear(), 0, 1))
        return Math.ceil((((d - start) / 86400000) + 1) / 7)
    }
    function easter(year) { // Gregorian computus
        var a = year % 19, b = Math.floor(year / 100), c = year % 100
        var d = Math.floor(b / 4), e = b % 4, f = Math.floor((b + 8) / 25)
        var g = Math.floor((b - f + 1) / 3)
        var h = (19 * a + b - d - g + 15) % 30
        var i = Math.floor(c / 4), k = c % 4
        var l = (32 + 2 * e + 2 * i - h - k) % 7
        var m = Math.floor((a + 11 * h + 22 * l) / 451)
        var month = Math.floor((h + l - 7 * m + 114) / 31)
        var day = ((h + l - 7 * m + 114) % 31) + 1
        return new Date(year, month - 1, day)
    }
    function holidayName(date) {
        if (!plasmoid.configuration.holidaysEvents) return ""
        if (plasmoid.configuration.holidayCountry !== "EE") return ""
        var md = (date.getMonth() + 1) * 100 + date.getDate()
        var fixed = {101: "Uusaasta", 224: "Eesti Vabariigi aastapäev",
            501: "Kevadpüha", 623: "Võidupüha", 624: "Jaanipäev",
            820: "Taasiseseisvumispäev", 1224: "Jõululaupäev",
            1225: "Esimene jõulupüha", 1226: "Teine jõulupüha"}
        if (fixed[md]) return fixed[md]
        var e = easter(date.getFullYear())
        var diff = Math.round((new Date(date.getFullYear(), date.getMonth(),
            date.getDate()) - e) / 86400000)
        if (diff === -2) return "Suur reede"
        if (diff === 0) return "Ülestõusmispühade 1. püha"
        if (diff === 49) return "Nelipühade 1. püha"
        return ""
    }
    function moonPhase(date) {
        var synodic = 29.53058867
        var known = Date.UTC(2000, 0, 6, 18, 14) / 86400000
        var age = ((date.getTime() / 86400000 - known) % synodic + synodic) % synodic
        var names = ["🌑", "🌒", "🌓", "🌔", "🌕", "🌖", "🌗", "🌘"]
        return names[Math.floor(age / synodic * 8 + 0.5) % 8]
    }
    function cellDate(index) {
        var first = new Date(shownYear, shownMonth, 1)
        var offset = (first.getDay() - firstDay + 7) % 7
        return new Date(shownYear, shownMonth, 1 - offset + index)
    }
    function sameDay(a, b) {
        return a.getDate() === b.getDate() && a.getMonth() === b.getMonth()
            && a.getFullYear() === b.getFullYear()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            Layout.fillWidth: true
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                font.bold: true
                color: Kirigami.Theme.textColor
                text: Qt.formatDate(new Date(root.shownYear, root.shownMonth, 1),
                                    root.tab === 0 ? "MMMM" : "MMMM yyyy")
            }
            PlasmaComponents3.ToolButton {
                icon.name: "configure"
                QQC2.ToolTip.text: i18n("Configure")
                QQC2.ToolTip.visible: hovered
                onClicked: {
                    try { plasmoid.internalAction("configure").trigger() } catch (e) {}
                }
            }
            PlasmaComponents3.ToolButton {
                icon.name: plasmoid.configuration.pinPopup
                    ? "window-pin" : "window-unpin"
                checkable: true
                checked: plasmoid.configuration.pinPopup
                QQC2.ToolTip.text: i18n("Keep Open")
                QQC2.ToolTip.visible: hovered
                onToggled: {
                    plasmoid.configuration.pinPopup = checked
                    try { plasmoid.hideOnWindowDeactivate = !checked } catch (e) {}
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            PlasmaComponents3.TabBar {
                id: tabs
                Layout.fillWidth: true
                currentIndex: root.tab
                onCurrentIndexChanged: root.tab = currentIndex
                PlasmaComponents3.TabButton {
                    text: i18n("Days") }
                PlasmaComponents3.TabButton {
                    text: i18n("Months") }
                PlasmaComponents3.TabButton {
                    text: i18n("Years") }
            }
            PlasmaComponents3.ToolButton {
                icon.name: "go-previous"
                onClicked: root.shift(-1)
            }
            PlasmaComponents3.ToolButton {
                text: i18n("Today")
                onClicked: root.goToday()
            }
            PlasmaComponents3.ToolButton {
                icon.name: "go-next"
                onClicked: root.shift(1)
            }
        }

        // Days
        GridLayout {
            visible: root.tab === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: plasmoid.configuration.showWeekNumbers ? 8 : 7
            columnSpacing: 0
            rowSpacing: 0
            PlasmaComponents3.Label { visible: plasmoid.configuration.showWeekNumbers; text: "" }
            Repeater {
                model: 7
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    opacity: 0.7
                    color: Kirigami.Theme.textColor
                    text: Qt.locale().dayName((root.firstDay + index) % 7,
                                              Locale.ShortFormat)
                }
            }
            Repeater {
                model: 42
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 0
                    readonly property date cell: root.cellDate(index)
                    PlasmaComponents3.Label {
                        visible: plasmoid.configuration.showWeekNumbers
                            && index % 7 === 0
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 1.5
                        horizontalAlignment: Text.AlignHCenter
                        opacity: 0.6
                        color: Kirigami.Theme.textColor
                        text: root.isoWeek(parent.cell)
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Kirigami.Units.smallSpacing
                        color: root.sameDay(parent.cell, root.today)
                            ? Kirigami.Theme.highlightColor
                            : root.sameDay(parent.cell, root.selected)
                              ? Kirigami.Theme.alternateBackgroundColor
                              : "transparent"
                        border.width: root.sameDay(parent.cell, root.selected)
                            && !root.sameDay(parent.cell, root.today) ? 1 : 0
                        border.color: Kirigami.Theme.highlightColor
                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: 0
                            PlasmaComponents3.Label {
                                Layout.alignment: Qt.AlignHCenter
                                text: parent.parent.parent.cell.getDate()
                                opacity: parent.parent.parent.cell.getMonth()
                                    === root.shownMonth ? 1 : 0.35
                                font.bold: root.sameDay(
                                    parent.parent.parent.cell, root.today)
                                color: root.sameDay(parent.parent.parent.cell,
                                                    root.today)
                                    ? Kirigami.Theme.highlightedTextColor
                                    : Kirigami.Theme.textColor
                            }
                            PlasmaComponents3.Label {
                                Layout.alignment: Qt.AlignHCenter
                                visible: root.holidayName(
                                    parent.parent.parent.cell) !== ""
                                text: "•"
                                font.pixelSize: Kirigami.Units.smallSpacing * 2
                                color: root.sameDay(parent.parent.parent.cell,
                                                    root.today)
                                    ? Kirigami.Theme.highlightedTextColor
                                    : Kirigami.Theme.highlightColor
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                root.selected = parent.parent.cell
                                root.shownMonth = root.selected.getMonth()
                                root.shownYear = root.selected.getFullYear()
                            }
                        }
                    }
                }
            }
        }

        // Months
        GridLayout {
            visible: root.tab === 1
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 3
            Repeater {
                model: 12
                QQC2.Button {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    text: Qt.locale().monthName(index, Locale.LongFormat)
                    highlighted: index === root.today.getMonth()
                        && root.shownYear === root.today.getFullYear()
                    onClicked: {
                        root.shownMonth = index
                        root.tab = 0
                    }
                }
            }
        }

        // Years (12-year page)
        GridLayout {
            visible: root.tab === 2
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 3
            Repeater {
                model: 12
                QQC2.Button {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    readonly property int yr: root.shownYear
                        - (root.shownYear % 12) + index
                    text: yr
                    highlighted: yr === root.today.getFullYear()
                    onClicked: {
                        root.shownYear = yr
                        root.tab = 1
                    }
                }
            }
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Kirigami.Theme.textColor
            visible: text !== ""
            text: {
                var parts = []
                var h = root.holidayName(root.selected)
                if (h) parts.push(h)
                if (plasmoid.configuration.astronomicalEvents)
                    parts.push(root.moonPhase(root.selected))
                if (plasmoid.configuration.alternateCalendar)
                    parts.push(i18n("Alternate calendar: not available in this build"))
                return parts.join("  ")
            }
        }

        // Selected time zones (stock popup list)
        Repeater {
            model: plasmoid.configuration.selectedTimeZones
            RowLayout {
                Layout.fillWidth: true
                visible: plasmoid.configuration.selectedTimeZones.length > 1
                    || modelData !== "Local"
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    color: Kirigami.Theme.textColor
                    text: modelData === "Local"
                        ? (root.clock ? root.clock.systemZone() : "Local")
                        : modelData
                }
                PlasmaComponents3.Label {
                    color: Kirigami.Theme.textColor
                    font.bold: root.clock
                        && modelData === plasmoid.configuration.lastSelectedTimezone
                    text: root.clock ? root.clock.timeTextFor(
                        root.clock.zonedDate(root.today,
                            modelData === "Local"
                                ? root.clock.systemZone() : modelData),
                        false) : ""
                }
            }
        }
    }
}
