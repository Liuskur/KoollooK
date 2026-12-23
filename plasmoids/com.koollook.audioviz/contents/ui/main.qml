// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import "org/koollook/glass"

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    Plasmoid.icon: "audio-input-microphone"
    toolTipMainText: i18n("Koollook Wavebar")
    toolTipSubText: i18n("Microphone or speaker level")
    preferredRepresentation: fullRepresentation
    switchWidth: Kirigami.Units.gridUnit * 8
    switchHeight: Kirigami.Units.gridUnit * 8

    KoollookColors {
        id: colors
        styleMode: Plasmoid.configuration.styleMode
        appearance: Plasmoid.configuration.appearance
    }

    property var bars: []

    function _clampInt(v, lo, hi, fallback) {
        var n = Number(v)
        return isFinite(n) ? Math.max(lo, Math.min(hi, Math.round(n))) : fallback
    }
    function shellQuote(t) {
        return "'" + String(t).replace(/'/g, "'\\''") + "'"
    }

    // Clamp on read (ranges match the config UI): hand-edited config must
    // not reach the shell command or the painter out of range.
    readonly property int barCount: _clampInt(Plasmoid.configuration.barCount, 16, 96, 48)
    readonly property int sensitivity: _clampInt(Plasmoid.configuration.sensitivity, 5, 100, 40)
    readonly property int innerRadiusPct: _clampInt(Plasmoid.configuration.innerRadiusPct, 10, 70, 35)

    readonly property string vizScript: {
        var u = Qt.resolvedUrl("../code/viz.sh").toString().replace(/^file:\/\//, "")
        try {
            return decodeURIComponent(u)
        } catch (e) {
            return u
        }
    }

    readonly property string vizCmd: {
        var mode = Plasmoid.configuration.sourceMode === 0 ? "mic" : "output"
        // Quoted script path + clamped integers only: nothing from config
        // is interpolated into the shell unvalidated.
        return "bash " + shellQuote(vizScript)
            + " --mode " + mode
            + " --bars " + barCount
            + " --sensitivity " + sensitivity
    }

    // Watchdog state: viz.py emits a line per audio chunk even in
    // silence, so no valid data for a while means the pipeline died
    // (missing parec/python/device) or hung.
    property double _lastDataMs: Date.now()
    // True when the viz pipeline has produced nothing for a while
    // (missing parec/python/device): say so instead of freezing.
    property bool pipelineStale: false
    property int _staleLimitMs: 10000
    // Respawn-loop protection: after this many consecutive stale
    // cycles with no data at all, stop reconnecting and offer a
    // manual restart instead of looping forever on a missing
    // device/binary. Any valid data resets the counter.
    property int _staleCycles: 0
    property bool pipelineStopped: false
    function restartPipeline() {
        _staleCycles = 0
        pipelineStopped = false
        pipelineStale = false
        _staleLimitMs = 10000
        _lastDataMs = Date.now()
        viz.connectedSources = []
        reconnectTimer.restart()
    }

    function _restartViz() {
        // Avoid restarting an identical, already-connected source.
        if (viz.connectedSources.length === 1
                && viz.connectedSources[0] === root.vizCmd)
            return
        viz.connectedSources = [root.vizCmd]
    }

    Plasma5Support.DataSource {
        id: viz
        engine: "executable"
        connectedSources: [root.vizCmd]
        onNewData: function(source, data) {
            if (!data)
                return
            var line = String(data["stdout"] || "").trim().split("\n").pop() || ""
            if (!line.length)
                return
            var parts = line.split(/\s+/)
            var out = []
            // Cap work per line; viz.py emits at most barCount values.
            for (var i = 0; i < parts.length && out.length < 256; i++) {
                var v = parseFloat(parts[i])
                if (isFinite(v))
                    out.push(Math.max(0, Math.min(1, v)))
            }
            if (out.length) {
                root.bars = out
                root._lastDataMs = Date.now()
                root.pipelineStale = false
                root._staleCycles = 0
                root.pipelineStopped = false
                root._staleLimitMs = 10000
            }
        }
    }

    Timer {
        id: watchdog
        interval: 5000
        running: true
        repeat: true
        onTriggered: {
            if (Date.now() - root._lastDataMs < root._staleLimitMs)
                return
            if (root.pipelineStopped)
                return
            root.pipelineStale = true
            root._staleCycles += 1
            if (root._staleCycles >= 5) {
                // Rapid/never-producing pipeline: stop, do not loop.
                root.pipelineStopped = true
                viz.connectedSources = []
                return
            }
            // Reconnect with growing backoff (cap 60s) rather than
            // freezing forever or respawn-looping on a missing device.
            root._lastDataMs = Date.now()
            root._staleLimitMs = Math.min(60000, root._staleLimitMs * 2)
            viz.connectedSources = []
            reconnectTimer.restart()
        }
    }
    Timer {
        id: reconnectTimer
        interval: 150
        repeat: false
        onTriggered: viz.connectedSources = [root.vizCmd]
    }

    Component.onDestruction: {
        watchdog.stop()
        reconnectTimer.stop()
        viz.connectedSources = []
    }

    Connections {
        target: Plasmoid.configuration
        function onSourceModeChanged() { root._restartViz() }
        function onBarCountChanged() { root._restartViz() }
        function onSensitivityChanged() { root._restartViz() }
    }

    fullRepresentation: Item {
        id: fullRep
        Layout.preferredWidth: Kirigami.Units.gridUnit * 12
        Layout.preferredHeight: Kirigami.Units.gridUnit * 12
        Layout.minimumWidth: Kirigami.Units.gridUnit * 6
        Layout.minimumHeight: Kirigami.Units.gridUnit * 6

        KoollookFrame {
            anchors.fill: parent
        }

        Canvas {
            id: wave
            anchors.fill: parent
            anchors.margins: Kirigami.Units.smallSpacing
            onPaint: {
                var ctx = getContext("2d")
                if (!ctx)
                    return
                ctx.reset()
                var n = root.bars ? root.bars.length : 0
                if (!n || !isFinite(width) || !isFinite(height)
                        || width <= 0 || height <= 0)
                    return
                var cx = width / 2
                var cy = height / 2
                var maxR = Math.min(cx, cy) * 0.92
                if (!(maxR > 0))
                    return
                // Clamped on read; re-clamp so arc() never gets a
                // negative/oversized radius (it throws, every frame).
                var inner = Math.max(0, Math.min(maxR,
                    maxR * (root.innerRadiusPct / 100)))
                var bw = Math.max(2, (2 * Math.PI * inner) / n * 0.55)
                var col = colors.foreground
                ctx.fillStyle = Qt.rgba(col.r, col.g, col.b, 0.92)
                ctx.strokeStyle = Qt.rgba(col.r, col.g, col.b, 0.25)
                ctx.beginPath()
                ctx.arc(cx, cy, inner * 0.85, 0, Math.PI * 2)
                ctx.stroke()
                for (var i = 0; i < n; i++) {
                    var a = (i / n) * Math.PI * 2 - Math.PI / 2
                    var v = isFinite(root.bars[i])
                        ? Math.max(0, Math.min(1, root.bars[i])) : 0
                    var h = inner + v * (maxR - inner)
                    var x0 = cx + Math.cos(a) * inner
                    var y0 = cy + Math.sin(a) * inner
                    var x1 = cx + Math.cos(a) * h
                    var y1 = cy + Math.sin(a) * h
                    ctx.lineWidth = bw
                    ctx.lineCap = "round"
                    ctx.beginPath()
                    ctx.moveTo(x0, y0)
                    ctx.lineTo(x1, y1)
                    ctx.strokeStyle = Qt.rgba(col.r, col.g, col.b, 0.9)
                    ctx.stroke()
                }
            }
        }

        Kirigami.InlineMessage {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Kirigami.Units.largeSpacing
            visible: root.pipelineStale
            type: Kirigami.MessageType.Warning
            text: root.pipelineStopped
                ? i18n("Audio visualizer stopped after repeated failures. Check the microphone/speaker and that parec is installed, then restart it.")
                : i18n("No audio data. Check the microphone/speaker and that parec is installed.")
            actions: [
                Kirigami.Action {
                    text: i18n("Restart visualizer")
                    visible: root.pipelineStopped
                    onTriggered: root.restartPipeline()
                }
            ]
        }

        Timer {
            id: paintTimer
            interval: 33
            running: fullRep.visible
            repeat: true
            onTriggered: wave.requestPaint()
            Component.onDestruction: stop()
        }
    }
}
