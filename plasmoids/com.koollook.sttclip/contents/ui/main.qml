// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as Plasma5Support
import "org/koollook/glass"

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    Plasmoid.icon: "audio-input-microphone"
    toolTipMainText: i18n("Koollook STT Clip")
    toolTipSubText: i18n("Live dictation clip")
    preferredRepresentation: fullRepresentation
    switchWidth: Kirigami.Units.gridUnit * 10
    switchHeight: Kirigami.Units.gridUnit * 8

    KoollookColors {
        id: colors
        styleMode: Plasmoid.configuration.styleMode
        appearance: Plasmoid.configuration.appearance
    }

    readonly property string homeDir: {
        var u = StandardPaths.writableLocation(StandardPaths.HomeLocation).toString()
        return u.replace(/^file:\/\//, "")
    }
    readonly property string clipFile: homeDir + "/.local/state/koollook/clip.txt"
    readonly property string statusFile: homeDir + "/.local/state/koollook/status"
    readonly property string sttBin: homeDir + "/.local/bin/koollook-stt"
    property string clipText: ""
    property string listenStatus: "stopped"
    property string lastAction: ""
    // Set by the reload probe: helper absent vs installed-and-idle.
    property bool helperMissing: false
    property string lastError: ""

    function syncCommands() {
        var js = Plasmoid.configuration.commandsJson || ""
        if (!js.length || js.length > 65536)
            return
        // Never hand corrupt JSON to the daemon (it could overwrite the
        // last good command set); shellQuote keeps it one argument.
        try {
            JSON.parse(js)
        } catch (e) {
            return
        }
        runner.exec(shellQuote(sttBin) + " --write-commands-json "
                    + shellQuote(js) + " 2>/dev/null")
    }

    function sendClip() {
        if (helperMissing) {
            lastError = i18n("STT helper not installed: %1", sttBin)
            return
        }
        lastError = ""
        runner.exec(shellQuote(sttBin) + " --send-clip 2>/dev/null")
    }
    function deleteClip() {
        if (helperMissing) {
            lastError = i18n("STT helper not installed: %1", sttBin)
            return
        }
        lastError = ""
        runner.exec(shellQuote(sttBin) + " --clear-clip 2>/dev/null")
    }

    // In-flight reload tracking, as in the STT widget: no shell pile-up
    // from the poll timer, and a hung reload cannot wedge updates.
    property string _reloadCmd: ""
    property double _reloadSinceMs: 0

    function reloadClip() {
        var cmd = "cat -- " + shellQuote(clipFile)
            + " 2>/dev/null; echo; echo __KOOLLOOK_STATUS_9f3__; cat -- "
            + shellQuote(statusFile) + " 2>/dev/null"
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
            if (source.indexOf("__KOOLLOOK_STATUS_9f3__") !== -1) {
                // Last marker wins: dictated text may contain marker-like
                // lines. Cap the clip kept for display.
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
                // Normalise: only an explicit "listening" is listening;
                // a missing/empty/garbled status file is idle, not stale.
                root.listenStatus = st.split(/\s+/)[0] === "listening"
                    ? "listening" : "stopped"
            }
        }
    }

    Timer {
        id: pollTimer
        interval: 400
        running: true
        repeat: true
        onTriggered: root.reloadClip()
    }

    function shellQuote(t) {
        return "'" + String(t).replace(/'/g, "'\\''") + "'"
    }

    Connections {
        target: Plasmoid.configuration
        function onCommandsJsonChanged() { root.syncCommands() }
    }

    Component.onCompleted: {
        syncCommands()
        reloadClip()
    }
    Component.onDestruction: {
        pollTimer.stop()
        if (_reloadCmd.length)
            runner.disconnectSource(_reloadCmd)
    }

    compactRepresentation: MouseArea {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 4
        Layout.minimumHeight: Kirigami.Units.iconSizes.small
        onClicked: root.expanded = !root.expanded
        RowLayout {
            anchors.fill: parent
            Kirigami.Icon {
                source: "audio-input-microphone"
                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                Layout.preferredHeight: Kirigami.Units.iconSizes.small
                color: colors.foreground
                isMask: true
            }
            PlasmaComponents.Label {
                text: root.listenStatus === "listening" ? i18n("STT") : i18n("Clip")
                color: colors.foreground
            }
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: Kirigami.Units.gridUnit * 18
        Layout.preferredHeight: Kirigami.Units.gridUnit * 14
        Layout.minimumWidth: Kirigami.Units.gridUnit * 10
        Layout.minimumHeight: Kirigami.Units.gridUnit * 8

        KoollookFrame {
            anchors.fill: parent
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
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
                PlasmaComponents.Label {
                    text: i18n("STT clip")
                    font.weight: Font.DemiBold
                    color: colors.foreground
                }
                Item { Layout.fillWidth: true }
                PlasmaComponents.Label {
                    text: root.listenStatus === "listening" ? i18n("listening") : i18n("idle")
                    color: colors.foreground
                    opacity: 0.7
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                }
            }

            PlasmaComponents.ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                PlasmaComponents.Label {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: root.clipText.length ? root.clipText : i18n("Dictate to fill this clip. Say “%1” to send, “%2” to clear.",
                        String(Plasmoid.configuration.sendClipPhrase || "send clip").slice(0, 80),
                        String(Plasmoid.configuration.deleteClipPhrase || "delete clip").slice(0, 80))
                    textFormat: Text.PlainText
                    color: colors.foreground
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
                    text: i18n("Delete clip")
                    focusPolicy: Qt.NoFocus
                    enabled: !root.helperMissing
                    onClicked: root.deleteClip()
                }
                Item { Layout.fillWidth: true }
                PlasmaComponents.Button {
                    text: i18n("Send clip")
                    focusPolicy: Qt.NoFocus
                    enabled: !root.helperMissing
                    onClicked: root.sendClip()
                }
            }
        }
    }
}
