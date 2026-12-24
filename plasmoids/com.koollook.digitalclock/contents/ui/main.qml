// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// KoollooK Digital Clock: stock KDE Plasma digital clock parity
// (popup, copy formats, Appearance/Calendar/Time Zones) + unique
// KoollooK mask. Clock text defaults to elephant yellow #e7bf7e
// (dark-theme white substitute), configurable; gradient overlay
// configurable, off by default. Other colors/fonts Kirigami.Theme. Stock Plasma 6.8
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
    // Elephant yellow default; empty config = theme foreground.
    readonly property string clockColor:
        plasmoid.configuration.clockTextColor !== ""
            ? plasmoid.configuration.clockTextColor : ""
    readonly property string maskColor:
        plasmoid.configuration.koollookMaskColor !== ""
            ? plasmoid.configuration.koollookMaskColor : clockColor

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
    // PlasmaExtras.Menu (native QMenu, taskmanager/kicker pattern) is
    // the public route: QQC2.Menu on Queen 6.8.4 showed only the Copy
    // submenu entry, swallowing Hide/Configure/panel entries, and
    // popup() anchored it over the panel. Hide stays a contextual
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
    // Configuration by PanelView. Entries are always shown with
    // EN/ET fallback labels (never silently hidden when the
    // QAction is null or visible=false, as on Queen 6.8.4);
    // triggering the action is the official route (no private
    // APIs). Refreshed when the menu opens, in case the
    // containment was not set yet at creation.
    property var addWidgetsAction: null
    property var panelConfigAction: null
    property bool panelDiagLogged: false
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
        if (!panelDiagLogged) {
            panelDiagLogged = true
            console.log("KoollooK clock panel actions: containment="
                + !!Plasmoid.containment
                + " location=" + Plasmoid.location
                + " addWidgets=" + !!addWidgetsAction
                + " visible=" + (addWidgetsAction
                    ? addWidgetsAction.visible : "-")
                + " configure=" + !!panelConfigAction
                + " visible=" + (panelConfigAction
                    ? panelConfigAction.visible : "-"))
        }
    }
    function triggerPanelAction(action, name) {
        if (action)
            action.trigger()
        else
            console.log("KoollooK clock: panel action unavailable: "
                + name)
    }
    // Applet's own config dialog: Plasma 6 route is the attached
    // Plasmoid.internalAction("configure"); Plasma 5
    // plasmoid .action("configure") no longer exists (Queen 1.1.26:
    // Configure... silently did nothing). Distinct from the
    // containment "configure" action (Show Panel Configuration).
    function openConfigure() {
        var action = Plasmoid.internalAction("configure")
        if (action)
            action.trigger()
        else
            console.log("KoollooK clock: configure action unavailable")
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
            if (mouse.button === Qt.RightButton) {
                root.refreshPanelActions()
                contextMenu.openRelative()
            }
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
                color: root.clockColor !== "" ? root.clockColor : Kirigami.Theme.textColor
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
                color: root.clockColor !== "" ? root.clockColor : Kirigami.Theme.textColor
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

        // Configurable gradient overlay (off by default; stock
        // clock has none). Rotated gradient wash over clock area.
        Rectangle {
            anchors.fill: parent
            visible: plasmoid.configuration.gradientEnabled && !root.masked
            opacity: plasmoid.configuration.gradientOpacity / 100
            rotation: plasmoid.configuration.gradientAngle - 90
            scale: 1.5
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop {
                    position: 1.0
                    color: plasmoid.configuration.gradientColor
                }
            }
        }

        PlasmaExtras.Menu {
            id: contextMenu
            visualParent: compact
            // Adjacent to the panel, clear of it, like stock:
            // placement follows the panel edge.
            placement: {
                if (Plasmoid.location === PlasmaCore.Types.LeftEdge)
                    return PlasmaExtras.Menu.RightPosedTopAlignedPopup
                if (Plasmoid.location === PlasmaCore.Types.TopEdge)
                    return PlasmaExtras.Menu.BottomPosedLeftAlignedPopup
                if (Plasmoid.location === PlasmaCore.Types.RightEdge)
                    return PlasmaExtras.Menu.LeftPosedTopAlignedPopup
                return PlasmaExtras.Menu.TopPosedLeftAlignedPopup
            }
            PlasmaExtras.MenuItem {
                id: copyItem
                text: i18n("Copy to Clipboard")
                icon: "edit-copy"
                property PlasmaExtras.Menu submenu: PlasmaExtras.Menu {
                    visualParent: copyItem.action
                    PlasmaExtras.MenuItem {
                        text: root.timeTextFor(root.displayDate(), false)
                        onClicked: root.copyText(text)
                    }
                    PlasmaExtras.MenuItem {
                        text: root.timeTextFor(root.displayDate(), true)
                            + " " + root.zonePart(root.now,
                                root.effectiveZone(), "long")
                        onClicked: root.copyText(text)
                    }
                    PlasmaExtras.MenuItem {
                        text: Qt.formatDate(root.displayDate(),
                            Qt.locale().dateFormat(Locale.ShortFormat))
                        onClicked: root.copyText(text)
                    }
                    PlasmaExtras.MenuItem {
                        text: Qt.formatDate(root.displayDate(),
                            Qt.locale().dateFormat(Locale.LongFormat))
                        onClicked: root.copyText(text)
                    }
                    PlasmaExtras.MenuItem {
                        text: Qt.formatDate(root.displayDate(),
                                Qt.locale().dateFormat(Locale.LongFormat))
                            + " " + root.timeTextFor(
                                root.displayDate(), false)
                        onClicked: root.copyText(text)
                    }
                    PlasmaExtras.MenuItem {
                        text: Qt.formatDate(root.displayDate(),
                            "yyyy-MM-dd")
                        onClicked: root.copyText(text)
                    }
                    PlasmaExtras.MenuItem {
                        text: Qt.formatDateTime(root.displayDate(),
                            "yyyy-MM-dd HH:mm")
                        onClicked: root.copyText(text)
                    }
                    PlasmaExtras.MenuItem { separator: true }
                    PlasmaExtras.MenuItem {
                        text: i18n("Other Calendars")
                        icon: "view-calendar"
                        enabled: false
                    }
                }
            }
            PlasmaExtras.MenuItem { separator: true }
            PlasmaExtras.MenuItem {
                text: i18n("Hide Clock (KoollooK Mask)")
                icon: "view-hidden"
                checkable: true
                checked: root.masked
                onClicked: plasmoid.configuration.koollookMaskEnabled
                    = !root.masked
            }
            PlasmaExtras.MenuItem {
                text: i18n("Configure...")
                icon: "configure"
                onClicked: root.openConfigure()
            }
            PlasmaExtras.MenuItem { separator: true }
            PlasmaExtras.MenuItem {
                text: root.panelActionText(root.addWidgetsAction,
                    i18n("Add or Manage Widgets…"))
                icon: root.addWidgetsAction
                    && root.addWidgetsAction.icon
                    ? root.addWidgetsAction.icon : "list-add"
                enabled: !root.addWidgetsAction
                    || root.addWidgetsAction.enabled
                onClicked: root.triggerPanelAction(
                    root.addWidgetsAction, "add widgets")
            }
            PlasmaExtras.MenuItem {
                text: root.panelActionText(root.panelConfigAction,
                    i18n("Show Panel Configuration"))
                icon: root.panelConfigAction
                    && root.panelConfigAction.icon
                    ? root.panelConfigAction.icon : "configure"
                enabled: !root.panelConfigAction
                    || root.panelConfigAction.enabled
                onClicked: root.triggerPanelAction(
                    root.panelConfigAction, "configure")
            }
        }
        MaskLabel {
            id: maskLabel
            anchors.centerIn: parent
            visible: root.masked
            text: root.maskText
            maskFontFamily: plasmoid.configuration.koollookMaskFontFamily
            maskFontSize: plasmoid.configuration.koollookMaskFontSize
            maskColor: root.maskColor
        }
    }
    fullRepresentation: PlasmaExtras.Representation {
        contentItem: CalendarPopup { clock: root }
    }
}
