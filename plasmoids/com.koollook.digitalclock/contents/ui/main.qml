// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// KoollooK Digital Clock: stock KDE Plasma digital clock parity
// (popup, copy formats, Appearance/Calendar/Time Zones) + unique
// KoollooK mask. Theme-susceptible: colors/fonts from Kirigami.Theme
// and themed controls only; nothing hardcoded. Stock Plasma 6.8
// exports no DigitalClock/CalendarView QML types (verified on
// Queen), so own implementation, no private-API dependency.
// Platform touchpoints: PlasmaAdapter (shared/plasma), vendored to
// contents/ui/org/koollook/plasma and imported by relative path:
// contents/ui is not on the QML import path, so a bare
// `import org.koollook.plasma` fails on Plasma 6.8 (Queen-verified).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import "org/koollook/plasma"

PlasmoidItem {
    id: root
    readonly property bool masked: plasmoid.configuration.koollookMaskEnabled
    readonly property string maskText: plasmoid.configuration.koollookMaskText
    readonly property int secondsMode: plasmoid.configuration.showSecondsMode
    readonly property string zone: plasmoid.configuration.lastSelectedTimezone
    property date now: new Date()

    // Platform interfaces live in shared/plasma/PlasmaAdapter.qml
    // (org.koollook.plasma); this widget only calls plain functions.
    PlasmaAdapter { id: plasma }
    function systemZone() { return plasma.systemZone() }
    function effectiveZone() {
        return (zone === "" || zone === "Local") ? systemZone() : zone
    }
    function zonedDate(date, tz) { return plasma.zonedDate(date, tz) }
    function zonePart(date, tz, style) {
        return plasma.zonePart(date, tz, style)
    }
    function zoneLabel() {
        return plasma.zonePart(now, effectiveZone(),
            plasmoid.configuration.displayTimezoneAs === 1 ? "long" : "short")
    }
    readonly property bool zoneIsDifferent: effectiveZone() !== systemZone()
    readonly property bool showZone:
        plasmoid.configuration.showTimezoneMode === 1 || zoneIsDifferent
    function timeTextFor(date, withSeconds) {
        var use24 = plasmoid.configuration.use24hFormat
        var fmt
        if (use24 === 1) fmt = withSeconds ? "HH:mm:ss" : "HH:mm"
        else if (use24 === 0) fmt = withSeconds ? "h:mm:ss AP" : "h:mm AP"
        else fmt = Qt.locale().timeFormat(withSeconds
            ? Locale.LongFormat : Locale.ShortFormat)
        return Qt.formatTime(date, fmt)
    }
    function displayDate() { return zonedDate(now, effectiveZone()) }
    function timeText() {
        var t = timeTextFor(displayDate(), secondsMode === 2)
        return showZone ? t + " " + zoneLabel() : t
    }
    function dateTextFor(date) {
        var fmt = plasmoid.configuration.dateFormat
        if (fmt === "shortDate")
            return Qt.formatDate(date, Qt.locale().dateFormat(Locale.ShortFormat))
        if (fmt === "longDate")
            return Qt.formatDate(date, Qt.locale().dateFormat(Locale.LongFormat))
        if (fmt === "custom")
            return Qt.formatDate(date, plasmoid.configuration.customDateFormat)
        return Qt.formatDate(date, fmt)
    }
    function dateText() { return dateTextFor(displayDate()) }
    function copyText(text) {
        clipboardHelper.text = text
        clipboardHelper.selectAll()
        clipboardHelper.copy()
    }
    toolTipMainText: masked ? maskText
        : plasma.localeTimeText(now, effectiveZone(), secondsMode >= 1, showZone)
    toolTipSubText: masked ? "" : plasma.localeDateText(now, effectiveZone())
        + (zoneIsDifferent ? " (" + effectiveZone() + ")" : "")
    Timer {
        interval: root.secondsMode === 2 ? 250 : 1000
        running: true
        repeat: true
        onTriggered: root.now = new Date()
    }
    QQC2.TextArea { id: clipboardHelper; visible: false }

    // Copy formats are grouped in a submenu of our own context menu
    // (below, in compactRepresentation): PlasmaCore.Action is a QAction
    // binding with no children/default property on Plasma 6.8 (verified
    // on Queen), and the stock submenu comes from the private
    // ClipboardMenu type, which an official plugin must not depend on.
    // QQC2.Menu is the public, themed route. Hide stays a contextual
    // action too, so it remains reachable from the shell menu.
    PlasmaCore.Action {
        id: maskAction
        text: i18n("Hide Clock (KoollooK Mask)")
        icon.name: "view-hidden"
        checkable: true
        checked: root.masked
        onTriggered: plasmoid.configuration.koollookMaskEnabled = checked
    }
    Plasmoid.contextualActions: [maskAction]

    // Panel entries of the shell context menu, kept in our menu
    // below a separator like the stock clock: they are the
    // containment's own internal actions. "add widgets" is
    // libplasma's Add or Manage Widgets action; the containment
    // "configure" action is relabelled Show/Hide Panel
    // Configuration by PanelView. Binding text/icon/enabled/
    // visible to the QActions keeps shell wording, locale and
    // locked-widgets state; triggering them is the official route
    // (no private APIs). Refreshed when the menu opens, in case
    // the containment was not set yet at creation.
    property var addWidgetsAction: null
    property var panelConfigAction: null
    function refreshPanelActions() {
        try {
            var containment = Plasmoid.containment
            addWidgetsAction = containment
                ? containment.internalAction("add widgets") : null
            panelConfigAction = containment
                ? containment.internalAction("configure") : null
        } catch (e) {
            addWidgetsAction = null
            panelConfigAction = null
        }
    }
    Component.onCompleted: refreshPanelActions()
    function panelActionText(action, fallback) {
        // Shell action text may carry a mnemonic marker.
        return action && action.text
            ? action.text.replace(/&(?=\w)/g, "") : fallback
    }

    compactRepresentation: MouseArea {
        id: compact
        // Follow Plasma desktop theme panel colors, not app style.
        Kirigami.Theme.colorSet: Kirigami.Theme.Complementary
        Kirigami.Theme.inherit: false
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: function(mouse) {
            if (mouse.button === Qt.RightButton)
                contextMenu.popup()
            else
                root.expanded = !root.expanded
        }
        onWheel: function(wheel) {
            if (!plasmoid.configuration.wheelChangesTimezone) return
            var zones = plasmoid.configuration.selectedTimeZones
            if (!zones || zones.length < 2) return
            var idx = zones.indexOf(root.zone)
            if (idx < 0) idx = 0
            idx = (idx + (wheel.angleDelta.y > 0 ? 1 : zones.length - 1))
                  % zones.length
            plasmoid.configuration.lastSelectedTimezone = zones[idx]
            wheel.accepted = true
        }
        readonly property bool dateBeside:
            plasmoid.configuration.dateLocation === 1
        Layout.minimumWidth: Math.max(clockLayout.implicitWidth,
            root.masked ? maskLabel.implicitWidth : 0)
            + Kirigami.Units.smallSpacing * 2
        Layout.minimumHeight: clockLayout.implicitHeight
        Layout.preferredWidth: Layout.minimumWidth
        Layout.preferredHeight: Layout.minimumHeight
        implicitWidth: Layout.minimumWidth
        implicitHeight: Layout.minimumHeight
        GridLayout {
            id: clockLayout
            anchors.fill: parent
            columns: compact.dateBeside ? 2 : 1
            columnSpacing: Kirigami.Units.smallSpacing
            rowSpacing: 0
            opacity: root.masked ? 0 : 1
            visible: opacity > 0
            PlasmaComponents3.Label {
                Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                Layout.fillWidth: true
                Layout.fillHeight: true
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: root.timeText()
                font.bold: plasmoid.configuration.boldText
                font.italic: plasmoid.configuration.italicText
                font.family: plasmoid.configuration.textStyleMode === 1
                    && plasmoid.configuration.fontFamily !== ""
                    ? plasmoid.configuration.fontFamily
                    : Kirigami.Theme.defaultFont.family
                font.pixelSize: plasmoid.configuration.textStyleMode === 1
                    && plasmoid.configuration.fontSize > 0
                    ? plasmoid.configuration.fontSize
                    : Kirigami.Units.gridUnit * 4
                fontSizeMode: plasmoid.configuration.textStyleMode === 1
                    && plasmoid.configuration.fontSize > 0
                    ? Text.FixedSize : Text.Fit
                minimumPixelSize: Kirigami.Theme.smallFont.pixelSize
            }
            PlasmaComponents3.Label {
                Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
                Layout.fillWidth: true
                Layout.fillHeight: true
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                visible: plasmoid.configuration.showDate
                text: root.dateText()
                opacity: 0.8
                font.bold: plasmoid.configuration.boldText
                font.italic: plasmoid.configuration.italicText
                font.family: plasmoid.configuration.textStyleMode === 1
                    && plasmoid.configuration.fontFamily !== ""
                    ? plasmoid.configuration.fontFamily
                    : Kirigami.Theme.defaultFont.family
                font.pixelSize: plasmoid.configuration.textStyleMode === 1
                    && plasmoid.configuration.fontSize > 0
                    ? plasmoid.configuration.fontSize
                    : Kirigami.Units.gridUnit * 4
                fontSizeMode: plasmoid.configuration.textStyleMode === 1
                    && plasmoid.configuration.fontSize > 0
                    ? Text.FixedSize : Text.Fit
                minimumPixelSize: Kirigami.Theme.smallFont.pixelSize
            }
        }

        QQC2.Menu {
            id: contextMenu
            onAboutToShow: root.refreshPanelActions()
            Kirigami.Theme.colorSet: Kirigami.Theme.View
            Kirigami.Theme.inherit: false
            palette.window: Kirigami.Theme.backgroundColor
            palette.windowText: Kirigami.Theme.textColor
            palette.highlight: Kirigami.Theme.highlightColor
            palette.highlightedText: Kirigami.Theme.highlightedTextColor
            background: Rectangle {
                color: Kirigami.Theme.backgroundColor
                border.color: Kirigami.Theme.disabledTextColor
                radius: Kirigami.Units.smallSpacing
            }
            QQC2.Menu {
                palette.window: Kirigami.Theme.backgroundColor
                palette.windowText: Kirigami.Theme.textColor
                palette.highlight: Kirigami.Theme.highlightColor
                palette.highlightedText: Kirigami.Theme.highlightedTextColor
                background: Rectangle {
                    color: Kirigami.Theme.backgroundColor
                    border.color: Kirigami.Theme.disabledTextColor
                    radius: Kirigami.Units.smallSpacing
                }
                title: i18n("Copy to Clipboard")
                icon.name: "edit-copy"
                QQC2.MenuItem {
                    text: root.timeTextFor(root.displayDate(), false)
                    onTriggered: root.copyText(text)
                }
                QQC2.MenuItem {
                    text: root.timeTextFor(root.displayDate(), true) + " "
                        + root.zonePart(root.now, root.effectiveZone(), "long")
                    onTriggered: root.copyText(text)
                }
                QQC2.MenuItem {
                    text: Qt.formatDate(root.displayDate(),
                        Qt.locale().dateFormat(Locale.ShortFormat))
                    onTriggered: root.copyText(text)
                }
                QQC2.MenuItem {
                    text: Qt.formatDate(root.displayDate(),
                        Qt.locale().dateFormat(Locale.LongFormat))
                    onTriggered: root.copyText(text)
                }
                QQC2.MenuItem {
                    text: Qt.formatDate(root.displayDate(),
                            Qt.locale().dateFormat(Locale.LongFormat))
                        + " " + root.timeTextFor(root.displayDate(), false)
                    onTriggered: root.copyText(text)
                }
                QQC2.MenuItem {
                    text: Qt.formatDate(root.displayDate(), "yyyy-MM-dd")
                    onTriggered: root.copyText(text)
                }
                QQC2.MenuItem {
                    text: Qt.formatDateTime(root.displayDate(),
                                            "yyyy-MM-dd HH:mm")
                    onTriggered: root.copyText(text)
                }
                QQC2.MenuSeparator {}
                QQC2.MenuItem {
                    text: i18n("Other Calendars")
                    icon.name: "view-calendar"
                    enabled: false
                }
            }
            QQC2.MenuSeparator {}
            QQC2.MenuItem {
                text: i18n("Hide Clock (KoollooK Mask)")
                icon.name: "view-hidden"
                checkable: true
                checked: root.masked
                onTriggered: plasmoid.configuration.koollookMaskEnabled = checked
            }
            QQC2.MenuItem {
                text: i18n("Configure...")
                icon.name: "configure"
                onTriggered: {
                    try { plasmoid.action("configure").trigger() }
                    catch (e) {}
                }
            }
            QQC2.MenuSeparator {
                visible: addWidgetsItem.visible || panelConfigItem.visible
            }
            QQC2.MenuItem {
                id: addWidgetsItem
                text: root.panelActionText(root.addWidgetsAction,
                    i18n("Add or Manage Widgets…"))
                icon.name: root.addWidgetsAction
                    && root.addWidgetsAction.icon.name
                    ? root.addWidgetsAction.icon.name : "list-add"
                visible: !!root.addWidgetsAction
                    && root.addWidgetsAction.visible
                enabled: !!root.addWidgetsAction
                    && root.addWidgetsAction.enabled
                onTriggered: root.addWidgetsAction.trigger()
            }
            QQC2.MenuItem {
                id: panelConfigItem
                text: root.panelActionText(root.panelConfigAction,
                    i18n("Show Panel Configuration"))
                icon.name: root.panelConfigAction
                    && root.panelConfigAction.icon.name
                    ? root.panelConfigAction.icon.name : "configure"
                visible: !!root.panelConfigAction
                    && root.panelConfigAction.visible
                enabled: !!root.panelConfigAction
                    && root.panelConfigAction.enabled
                onTriggered: root.panelConfigAction.trigger()
            }
        }
        MaskLabel {
            id: maskLabel
            anchors.centerIn: parent
            visible: root.masked
            text: root.maskText
            maskFontFamily: plasmoid.configuration.koollookMaskFontFamily
            maskFontSize: plasmoid.configuration.koollookMaskFontSize
        }
    }
    fullRepresentation: PlasmaExtras.Representation {
        contentItem: CalendarPopup { clock: root }
    }
}
