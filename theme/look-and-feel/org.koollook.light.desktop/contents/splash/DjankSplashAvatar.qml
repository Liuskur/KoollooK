// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// Bounded player for the existing 5-second DJänk avatar animations
// (transparent VP9 .webm, alpha preserved by VideoOutput).
//
// Loaded through a Loader from main.qml on purpose: QtMultimedia is
// the only import here, so a system without it (or without the codec
// or the asset file) fails this Loader alone and the widget keeps
// its still SVG mascot -- graceful degradation, never a broken
// plasmoid (docs/TECHNICAL-APPROACHES.md §2). Playback is bounded:
// `loops` full plays, then `finished`; the parent also stops it
// when hidden, snoozed, or under reduced motion. No audio track is
// expected; volume is forced to 0 regardless.
import QtQuick
import QtMultimedia

Item {
    id: root

    property url source
    property int loops: 1
    // Parent gate: visibility + motion-allowed + animation wanted.
    property bool active: false
    readonly property bool failed: player.error !== MediaPlayer.NoError
    property int playsDone: 0

    signal finished()

    function restart() {
        playsDone = 0
        player.stop()
        player.position = 0
        if (active && source.toString().length > 0)
            player.play()
    }

    onSourceChanged: restart()
    onActiveChanged: {
        if (active)
            restart()
        else
            player.pause()
    }
    Component.onDestruction: player.stop()

    MediaPlayer {
        id: player
        source: root.source
        audioOutput: AudioOutput { volume: 0; muted: true }
        videoOutput: video
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.EndOfMedia) {
                root.playsDone += 1
                if (root.active && root.playsDone < root.loops) {
                    position = 0
                    play()
                } else {
                    root.finished()
                }
            }
        }
        onErrorOccurred: function(error, errorString) {
            // Missing file/codec: parent sees `failed` and shows the
            // still pose. Never an error box in the panel.
            root.finished()
        }
    }

    VideoOutput {
        id: video
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectFit
    }
}
