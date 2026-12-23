// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import QtCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    switchWidth: Kirigami.Units.gridUnit * 8
    switchHeight: Kirigami.Units.gridUnit * 8
    preferredRepresentation: compactRepresentation

    readonly property string homeDir: {
        var u = StandardPaths.writableLocation(StandardPaths.HomeLocation).toString()
        return u.replace(/^file:\/\//, "")
    }
    readonly property string clipFile: homeDir + "/.local/state/koollook/clip.txt"
    readonly property string sttBin: homeDir + "/.local/bin/koollook-stt"
    property string clipText: ""
    property string listenStatus: "stopped"
    property string sourcesText: ""
    // Set by the reload probe: distinguishes "helper not installed"
    // from a helper that is installed and simply stopped.
    property bool helperMissing: false
    // Named start failure (helper present but never reaches
    // "listening", e.g. whisper binary/model missing): shown in the
    // popup instead of silently staying stopped. No respawn loop:
    // start is only ever user-triggered here.
    property string lastError: ""
    property double _startPendingSinceMs: 0
    readonly property bool listening: listenStatus === "listening"

    Plasmoid.icon: listening ? "audio-input-microphone" : "microphone-sensitivity-muted"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    toolTipMainText: i18n("Koollook STT")
    toolTipSubText: {
        var st = listening ? i18n("Listening") : i18n("Stopped")
        if (clipText.length)
            return st + "\n" + clipText.slice(0, 500)
        return st
    }

    function shellQuote(t) {
        return "'" + String(t).replace(/'/g, "'\\''") + "'"
    }

    // In-flight reload tracking: the 500ms timer must not pile up shells
    // if --status hangs, but a hung reload must not wedge updates either.
    property string _reloadCmd: ""
    property double _reloadSinceMs: 0

    function reload() {
        var cmd = "cat -- " + shellQuote(clipFile)
            + " 2>/dev/null; echo; echo __KOOLLOOK_STATUS_9f3__; "
            + shellQuote(sttBin) + " --status 2>/dev/null | head -1"
            + "; echo __KOOLLOOK_HELPER_9f3__; test -x "
            + shellQuote(sttBin) + " && echo present || echo missing"
        if (_reloadCmd === cmd) {
            if (Date.now() - _reloadSinceMs < 5000)
                return
            runner.disconnectSource(cmd)
        }
        _reloadCmd = cmd
        _reloadSinceMs = Date.now()
        runner.exec(cmd)
    }

    // sttBin is quoted everywhere: a home path with spaces/quotes must
    // neither break the command nor inject into it. stderr is dropped so
    // a missing binary does not spam the journal on every poll/click.
    function start() {
        if (helperMissing) {
            lastError = i18n("STT helper not installed: %1", sttBin)
            return
        }
        lastError = ""
        _startPendingSinceMs = Date.now()
        runner.exec(shellQuote(sttBin) + " --start 2>/dev/null")
    }
    function stop() { runner.exec(shellQuote(sttBin) + " --stop 2>/dev/null") }
    function toggle() { runner.exec(shellQuote(sttBin) + " --toggle 2>/dev/null") }
    function sendClip() { runner.exec(shellQuote(sttBin) + " --send-clip 2>/dev/null") }
    function deleteClip() { runner.exec(shellQuote(sttBin) + " --clear-clip 2>/dev/null") }
    function listSources() { runner.exec(shellQuote(sttBin) + " --list-sources 2>/dev/null") }

    Plasma5Support.DataSource {
        id: runner
        engine: "executable"
        connectedSources: []
        function exec(cmd) { connectSource(cmd) }
        onNewData: function(source, data) {
            disconnectSource(source)
            if (source === root._reloadCmd)
                root._reloadCmd = ""
            var out = (data && data["stdout"]) ? String(data["stdout"]) : ""
            if (source.indexOf("--list-sources") !== -1) {
                root.sourcesText = out.trim().slice(0, 4000)
                return
            }
            if (source.indexOf("__KOOLLOOK_STATUS_9f3__") !== -1) {
                // Split on the LAST marker: dictated text may itself
                // contain marker-like lines. Cap the clip kept for
                // display so a corrupt/huge clip file cannot hang layout.
                var marker = "\n__KOOLLOOK_STATUS_9f3__\n"
                var at = out.lastIndexOf(marker)
                var clip = at === -1 ? out : out.slice(0, at)
                var st = at === -1 ? "" : out.slice(at + marker.length).trim()
                var helperAt = st.indexOf("__KOOLLOOK_HELPER_9f3__")
                if (helperAt !== -1) {
                    root.helperMissing =
                        st.slice(helperAt).indexOf("missing") !== -1
                    st = st.slice(0, helperAt).trim()
                }
                root.clipText = clip.slice(-20000)
                if (st.indexOf("running") === 0) {
                    root.listenStatus = "listening"
                    root._startPendingSinceMs = 0
                    root.lastError = ""
                } else if (root._startPendingSinceMs > 0
                        && Date.now() - root._startPendingSinceMs > 4000
                        && !root.helperMissing) {
                    root._startPendingSinceMs = 0
                    root.lastError = i18n("STT helper did not start listening. Check that the whisper binary and model are installed, then try again.")
                }
                else if (st.indexOf("stopped") === 0 || !st.length)
                    // Empty = binary missing/not running; do not stay
                    // stuck on a stale "listening".
                    root.listenStatus = "stopped"
                else
                    root.listenStatus = st.split(/\s+/)[0].slice(0, 32)
            }
        }
    }

    Timer {
        id: pollTimer
        interval: 500
        running: true
        repeat: true
        onTriggered: root.reload()
    }

    Component.onCompleted: reload()
    Component.onDestruction: {
        pollTimer.stop()
        if (_reloadCmd.length)
            runner.disconnectSource(_reloadCmd)
    }

    PlasmaCore.Action {
        id: startAction
        text: i18n("Start listening")
        icon.name: "media-playback-start"
        enabled: !root.listening
        onTriggered: root.start()
    }
    PlasmaCore.Action {
        id: stopAction
        text: i18n("Stop listening")
        icon.name: "media-playback-stop"
        enabled: root.listening
        onTriggered: root.stop()
    }
    PlasmaCore.Action {
        id: toggleAction
        text: i18n("Toggle listening")
        icon.name: "media-playback-pause"
        onTriggered: root.toggle()
    }
    PlasmaCore.Action {
        id: sendAction
        text: i18n("Send clip")
        icon.name: "document-send"
        enabled: root.clipText.length > 0
        onTriggered: root.sendClip()
    }
    PlasmaCore.Action {
        id: deleteAction
        text: i18n("Delete clip")
        icon.name: "edit-delete"
        enabled: root.clipText.length > 0
        onTriggered: root.deleteClip()
    }

    Plasmoid.contextualActions: [startAction, stopAction, toggleAction, sendAction, deleteAction]

    compactRepresentation: MouseArea {
        id: compact
        Layout.minimumWidth: Kirigami.Units.iconSizes.small
        Layout.minimumHeight: Kirigami.Units.iconSizes.small
        Layout.preferredWidth: Layout.minimumWidth
        Layout.preferredHeight: Layout.minimumHeight
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        hoverEnabled: true
        property bool wasExpanded: false

        onPressed: wasExpanded = root.expanded
        onClicked: function(mouse) {
            if (mouse.button === Qt.MiddleButton)
                root.toggle()
            else
                root.expanded = !wasExpanded
        }

        Kirigami.Icon {
            anchors.fill: parent
            source: Plasmoid.icon
            active: compact.containsMouse || root.listening
        }
    }

    fullRepresentation: ColumnLayout {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 12
        Layout.preferredWidth: Kirigami.Units.gridUnit * 16
        Layout.minimumHeight: Kirigami.Units.gridUnit * 10
        Layout.preferredHeight: Kirigami.Units.gridUnit * 12
        spacing: Kirigami.Units.smallSpacing

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: root.lastError.length > 0 && !root.helperMissing
            type: Kirigami.MessageType.Error
            text: root.lastError
        }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: root.helperMissing
            type: Kirigami.MessageType.Warning
            text: i18n("STT helper not installed") + "\n"
                + i18n("The koollook-stt helper (~/.local/bin/koollook-stt) is missing. Install the KoollooK accessibility pack, then reopen this widget.")
        }

        RowLayout {
            Layout.fillWidth: true
            Kirigami.Icon {
                source: Plasmoid.icon
                Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
            }
            PlasmaComponents.Label {
                text: i18n("Koollook STT")
                font.weight: Font.DemiBold
            }
            Item { Layout.fillWidth: true }
            PlasmaComponents.Label {
                text: root.listening ? i18n("listening") : i18n("stopped")
                opacity: 0.7
            }
        }

        PlasmaComponents.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            PlasmaComponents.Label {
                width: parent.width
                wrapMode: Text.Wrap
                text: root.clipText.length ? root.clipText : i18n("Clip empty. Start listening, then say send clip.")
                textFormat: Text.PlainText
                opacity: root.clipText.length ? 1 : 0.55
                background: Rectangle {
                    visible: root.clipText.length === 0
                    color: Kirigami.Theme.backgroundColor
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            PlasmaComponents.Button {
                text: root.listening ? i18n("Stop") : i18n("Start")
                focusPolicy: Qt.NoFocus
                enabled: !root.helperMissing
                icon.name: root.listening ? "media-playback-stop" : "media-playback-start"
                onClicked: root.listening ? root.stop() : root.start()
            }
            Item { Layout.fillWidth: true }
            PlasmaComponents.Button {
                text: i18n("Delete clip")
                focusPolicy: Qt.NoFocus
                enabled: root.clipText.length > 0
                onClicked: root.deleteClip()
            }
            PlasmaComponents.Button {
                text: i18n("Send clip")
                focusPolicy: Qt.NoFocus
                enabled: root.clipText.length > 0
                onClicked: root.sendClip()
            }
        }

        PlasmaComponents.Button {
            Layout.fillWidth: true
            focusPolicy: Qt.NoFocus
            text: i18n("Audio sources")
            icon.name: "audio-input-microphone"
            onClicked: root.listSources()
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            visible: root.sourcesText.length > 0
            wrapMode: Text.Wrap
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            opacity: 0.8
            text: root.sourcesText
            textFormat: Text.PlainText
        }
    }
}
