// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.workspace.calendar as PlasmaCalendar
import "org/koollook/glass"

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    Plasmoid.icon: "office-calendar"
    toolTipMainText: i18n("Koollook Calendar")
    toolTipSubText: i18n("Month calendar with holidays")
    preferredRepresentation: fullRepresentation
    switchWidth: Kirigami.Units.gridUnit * 12
    switchHeight: Kirigami.Units.gridUnit * 12

    property date today: new Date()

    KoollookColors {
        id: colors
        styleMode: Plasmoid.configuration.styleMode
        appearance: Plasmoid.configuration.appearance
    }

    function pluginIds() {
        var p = Plasmoid.configuration.enabledCalendarPlugins
        if (p === undefined || p === null || p === "")
            return ["holidaysevents", "astronomicalevents"]
        var raw = typeof p === "string" ? p.split(",") : p
        if (!raw || typeof raw.length !== "number")
            return ["holidaysevents", "astronomicalevents"]
        var a = []
        for (var i = 0; i < raw.length; i++) {
            // Hand-edited config may hold non-strings/blanks; the backend
            // expects plugin id strings only.
            if (typeof raw[i] !== "string")
                continue
            var id = raw[i].trim()
            if (id.length > 0 && a.indexOf(id) === -1)
                a.push(id)
        }
        return a
    }

    readonly property int lookaheadDays: {
        var n = Plasmoid.configuration.eventLookaheadDays
        if (n === 7 || n === 14 || n === 30 || n === 60)
            return n
        return 14
    }

    // 0=Sunday..6=Saturday; clamp hand-edited config so the backend and
    // weekday-name lookups never see an out-of-range day.
    readonly property int firstDow: {
        var n = Number(Plasmoid.configuration.firstDayOfWeek)
        return isFinite(n) ? Math.max(0, Math.min(6, Math.round(n))) : 1
    }

    PlasmaCalendar.EventPluginsManager {
        id: eventPlugins
        enabledPlugins: root.pluginIds()
        Component.onCompleted: populateEnabledPluginsList(root.pluginIds())
        onPluginsChanged: initialLoad.restart()
    }

    PlasmaCalendar.Calendar {
        id: cal0
        days: 7
        weeks: 6
        firstDayOfWeek: root.firstDow
        today: root.today
        Component.onCompleted: { if (daysModel) daysModel.setPluginsManager(eventPlugins) }
    }
    PlasmaCalendar.Calendar {
        id: cal1
        days: 7
        weeks: 6
        firstDayOfWeek: root.firstDow
        today: root.today
        Component.onCompleted: {
            if (daysModel)
                daysModel.setPluginsManager(eventPlugins)
            var d = new Date(root.today.getFullYear(), root.today.getMonth() + 1, 1)
            goToYearAndMonth(d.getFullYear(), d.getMonth() + 1)
        }
    }
    PlasmaCalendar.Calendar {
        id: cal2
        days: 7
        weeks: 6
        firstDayOfWeek: root.firstDow
        today: root.today
        Component.onCompleted: {
            if (daysModel)
                daysModel.setPluginsManager(eventPlugins)
            var d = new Date(root.today.getFullYear(), root.today.getMonth() + 2, 1)
            goToYearAndMonth(d.getFullYear(), d.getMonth() + 1)
        }
    }

    function _daysModelForDate(d) {
        if (!d || isNaN(d.getTime()))
            return null
        var y = d.getFullYear()
        var m = d.getMonth()
        if (y === cal0.year && m === cal0.month - 1)
            return cal0.daysModel
        if (y === cal1.year && m === cal1.month - 1)
            return cal1.daysModel
        if (y === cal2.year && m === cal2.month - 1)
            return cal2.daysModel
        // Beyond the three loaded months (e.g. 60-day lookahead late in a
        // month): no model, rather than querying the wrong month.
        return null
    }

    // Milliseconds for a backend date value, 0 if missing/invalid/not a Date.
    function _timeMs(v) {
        if (!v || typeof v.getTime !== "function")
            return 0
        var t = v.getTime()
        return isFinite(t) ? t : 0
    }

    function _pillColor(ev) {
        if (!ev)
            return colors.todayAccent
        var c = ev.eventColor ? String(ev.eventColor) : ""
        // Only pass well-formed hex colours on; anything else would make
        // the delegate's colour assignment warn on every rebuild.
        if (/^#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$/.test(c)
                && c !== "#000000" && c !== "#00000000")
            return c
        if (ev.eventType === "Holiday")
            return "#FF6B6B"
        if (ev.eventType === "Todo")
            return "#FF9500"
        if (ev.eventType === "Journal")
            return "#34C759"
        return colors.todayAccent
    }

    function _formatTime(ev) {
        if (!ev)
            return ""
        if (ev.isAllDay)
            return i18n("All day")
        if (!_timeMs(ev.startDateTime))
            return ""
        return Qt.formatTime(ev.startDateTime, "hh:mm")
    }

    ListModel { id: eventsModel }

    function rebuildEvents() {
        eventsModel.clear()
        var now = new Date()
        var todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate())
        var weekEndDay = todayStart.getDay()
        var daysUntilNextWeek
        if (firstDow === 1)
            daysUntilNextWeek = weekEndDay === 0 ? 1 : (8 - weekEndDay)
        else
            daysUntilNextWeek = weekEndDay === 0 ? 7 : (7 - weekEndDay)
        // Calendar arithmetic, not +86400000ms, so DST transitions cannot
        // duplicate/skip a day; lookaheadDays is whitelisted above.
        var weekEnd = new Date(now.getFullYear(), now.getMonth(),
                               now.getDate() + daysUntilNextWeek)
        var todayEvents = []
        var weekEvents = []
        var upcomingEvents = []
        var seen = ({})
        var d, dm, raw, ei, events, i, ev, key, entry, dTime, dayOffset
        for (dayOffset = 0; dayOffset < lookaheadDays; dayOffset++) {
            d = new Date(now.getFullYear(), now.getMonth(), now.getDate() + dayOffset)
            dm = _daysModelForDate(d)
            if (!dm || typeof dm.eventsForDate !== "function")
                continue
            raw = dm.eventsForDate(d)
            if (!raw || typeof raw.length !== "number" || raw.length === 0)
                continue
            events = []
            for (ei = 0; ei < raw.length; ei++) {
                if (raw[ei])
                    events.push(raw[ei])
            }
            events.sort(function (a, b) {
                if (a.isAllDay && !b.isAllDay)
                    return -1
                if (!a.isAllDay && b.isAllDay)
                    return 1
                return root._timeMs(a.startDateTime) - root._timeMs(b.startDateTime)
            })
            for (i = 0; i < events.length; i++) {
                ev = events[i]
                key = String(ev.title || "") + "|" + _timeMs(ev.startDateTime)
                if (seen[key])
                    continue
                seen[key] = true
                entry = {
                    isHeader: false,
                    title: String(ev.title || ""),
                    pillColor: String(_pillColor(ev)),
                    timeLabel: ""
                }
                dTime = d.getTime()
                if (dTime === todayStart.getTime()) {
                    entry.timeLabel = _formatTime(ev)
                    todayEvents.push(entry)
                } else if (d < weekEnd) {
                    entry.timeLabel = Qt.formatDate(d, "ddd d")
                    weekEvents.push(entry)
                } else {
                    entry.timeLabel = Qt.formatDate(d, "MMM d")
                    upcomingEvents.push(entry)
                }
            }
        }
        function appendSection(title, list) {
            var n
            if (!list.length)
                return
            eventsModel.append({ isHeader: true, title: title, pillColor: "", timeLabel: "" })
            for (n = 0; n < list.length; n++)
                eventsModel.append(list[n])
        }
        appendSection(i18n("Events today"), todayEvents)
        appendSection(i18n("This week"), weekEvents)
        appendSection(i18n("Upcoming"), upcomingEvents)
    }

    Timer {
        id: rebuildDebounce
        interval: 120
        repeat: false
        onTriggered: root.rebuildEvents()
    }

    Timer {
        id: initialLoad
        interval: 700
        repeat: false
        onTriggered: root.rebuildEvents()
    }

    Connections {
        target: cal0.daysModel
        function onAgendaUpdated() { rebuildDebounce.restart() }
    }
    Connections {
        target: cal1.daysModel
        function onAgendaUpdated() { rebuildDebounce.restart() }
    }
    Connections {
        target: cal2.daysModel
        function onAgendaUpdated() { rebuildDebounce.restart() }
    }
    Connections {
        target: Plasmoid.configuration
        function onEnabledCalendarPluginsChanged() {
            eventPlugins.enabledPlugins = root.pluginIds()
            eventPlugins.populateEnabledPluginsList(root.pluginIds())
            initialLoad.restart()
        }
        function onEventLookaheadDaysChanged() { rebuildDebounce.restart() }
        function onFirstDayOfWeekChanged() { rebuildDebounce.restart() }
    }

    Component.onCompleted: initialLoad.start()
    Component.onDestruction: {
        rebuildDebounce.stop()
        initialLoad.stop()
    }

    fullRepresentation: Item {
        id: calRoot
        Layout.preferredWidth: Kirigami.Units.gridUnit * 32
        Layout.preferredHeight: Kirigami.Units.gridUnit * 18
        Layout.minimumWidth: Kirigami.Units.gridUnit * 12
        Layout.minimumHeight: Kirigami.Units.gridUnit * 12
        clip: true
        readonly property real innerPad: {
            // A NaN/negative cornerRadius must not reach anchors.margins.
            var r = Number(Plasmoid.configuration.cornerRadius)
            if (!isFinite(r))
                r = 48
            r = Math.max(0, Math.min(28, r * 0.18))
            return Math.max(Kirigami.Units.largeSpacing,
                Plasmoid.configuration.hideFrame ? Kirigami.Units.smallSpacing : r)
        }
        readonly property bool showEvents: width >= Kirigami.Units.gridUnit * 16

        KoollookFrame { anchors.fill: parent }

        Item {
            id: body
            anchors.fill: parent
            anchors.margins: calRoot.innerPad

            Item {
                id: eventsPane
                visible: calRoot.showEvents
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: calRoot.showEvents ? Math.floor(parent.width / 2) - Kirigami.Units.smallSpacing : 0

                ListView {
                    anchors.fill: parent
                    clip: true
                    spacing: 4
                    model: eventsModel
                    delegate: eventDelegate
                    visible: eventsModel.count > 0
                }

                PlasmaComponents.Label {
                    anchors.centerIn: parent
                    visible: eventsModel.count === 0
                    width: Math.max(0, parent.width - 8)
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                    text: i18n("No upcoming events")
                    color: colors.foreground
                    opacity: 0.4
                }
            }

            Item {
                id: monthPane
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                anchors.left: calRoot.showEvents ? eventsPane.right : parent.left
                anchors.leftMargin: calRoot.showEvents ? Kirigami.Units.smallSpacing * 2 : 0

                MonthGrid {
                    id: monthView
                    anchors.fill: parent
                    today: root.today
                    showWeekNumbers: !!Plasmoid.configuration.showWeekNumbers
                    firstDayOfWeek: root.firstDow
                    eventPluginsManager: eventPlugins
                }
            }
        }
    }

    Component {
        id: eventDelegate
        Item {
            width: ListView.view ? ListView.view.width : 100
            height: model.isHeader ? Kirigami.Units.gridUnit * 1.1 : Kirigami.Units.gridUnit * 1.5

            PlasmaComponents.Label {
                visible: model.isHeader
                anchors.fill: parent
                text: model.title || ""
                textFormat: Text.PlainText
                color: colors.foreground
                opacity: 0.55
                font.weight: Font.DemiBold
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                verticalAlignment: Text.AlignBottom
            }

            EventCard {
                visible: !model.isHeader
                anchors.fill: parent
                title: model.title || ""
                timeLabel: model.timeLabel || ""
                pillColor: model.pillColor || colors.todayAccent
                textColor: colors.foreground
            }
        }
    }
}
