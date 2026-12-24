// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
//
// DJänk mascot overlay scene. The C++ host (src/main.cpp) makes this
// Window a layer-shell overlay surface anchored to all four output
// edges (or, in the no-LayerShellQt fallback build, a frameless
// transparent always-on-top window), sets the Play properties below
// and calls play(). Coordinates are output-local logical pixels; the
// mascot Item moves inside the transparent surface.
//
// Timeline (close/minimize = drag out):
//   peek   -- enter from the chosen edge to the grab point
//             (entranceMs; this phase is the sync slack: the real
//             window only starts moving at the grab phase)
//   grab   -- pause + squash on the titlebar grab point (grabMs)
//   drag   -- drag off the same edge, mascot and window together
//             (dragMs), then hide
// Open/restore run the same timeline in reverse (drag in from the
// edge, grab pause, peek back out alone).
//
// Never steals focus: no focusable items, no Keys handlers, the host
// sets keyboard interactivity none / WindowDoesNotAcceptFocus.
// Click-through: the host gives the surface an empty Wayland input
// region; the disabled MouseArea below only guarantees this scene
// itself never handles input either.
import QtQuick
import QtQuick.Window

Window {
    id: root
    visible: false
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
           | Qt.WindowDoesNotAcceptFocus
    title: "DJänk"

    // Play parameters, set by the host before play() is called.
    property string transition: "close"
    property string edge: "bottom"
    property int grabX: 0
    property int grabY: 0
    property int entranceMs: 450
    property int grabMs: 250
    property int dragMs: 600
    property bool sunglasses: false
    property bool reducedMotion: false
    property int mascotSize: 192
    // file:// URL of the pose directory, trailing slash included.
    property string poseDir: ""
    // Optional speech-bubble text. Empty = no bubble. Not part of the
    // phase-1 D-Bus Play signature; kept so notification delivery can
    // reuse this scene later by setting one property.
    property string speechText: ""
    // Existing 5-second avatar animation mode (PlayAvatar D-Bus):
    // corner cameo, bounded loops, Loader-isolated QtMultimedia.
    property string avatarAnimation: ""
    property string avatarDir: ""
    readonly property var avatarLoops: ({
        "waking": 1, "working-waiting": 2, "making-something": 2,
        "milestone-level-up": 1, "idle-connecting": 1,
        "djank-wink": 1
    })
    function playAvatar(name) {
        if (avatarLoops[name] === undefined || reducedMotion) {
            playbackFinished();
            return;
        }
        timeline.stop();
        avatarAnimation = name;
    }

    // Current pose name: "peek" -> "grab" -> "drag" (drag-out) or the
    // reverse order for drag-in transitions.
    property string phase: "peek"
    readonly property bool dragIn: transition === "open"
                                   || transition === "restore"
    readonly property string poseSuffix: sunglasses ? "-sunglasses" : ""
    readonly property string poseSource: poseDir.length > 0
        ? poseDir + phase + poseSuffix + ".svg" : ""

    // Computed mascot positions (top-left of the mascot Item).
    property real startX: 0
    property real startY: 0
    property real grabPosX: 0
    property real grabPosY: 0
    property real endX: 0
    property real endY: 0
    property int phase1Ms: 450
    property int phase3Ms: 600

    // Orient the sprite to the edge it peeks from. Poses are drawn
    // upright peeking over a bottom edge; rotate for the other edges.
    readonly property real edgeRotation: edge === "top" ? 180
        : edge === "left" ? 90
        : edge === "right" ? -90 : 0

    signal playbackFinished()

    function computePositions() {
        var size = mascotSize;
        grabPosX = grabX - size / 2;
        grabPosY = grabY - size / 2;
        // Peek position: mostly hidden past the edge, aligned with
        // the grab point's projection onto that edge.
        var peekX = grabPosX;
        var peekY = grabPosY;
        // Fully-off position past the same edge (drag exit / entry).
        var offX = grabPosX;
        var offY = grabPosY;
        if (edge === "left") {
            peekX = -size * 0.55;
            offX = -size * 1.2;
        } else if (edge === "right") {
            peekX = root.width - size * 0.45;
            offX = root.width + size * 0.2;
        } else if (edge === "top") {
            peekY = -size * 0.55;
            offY = -size * 1.2;
        } else {
            // "bottom", and the fallback for any unknown edge string.
            peekY = root.height - size * 0.45;
            offY = root.height + size * 0.2;
        }
        if (dragIn) {
            startX = offX;
            startY = offY;
            endX = peekX;
            endY = peekY;
            phase1Ms = dragMs;
            phase3Ms = entranceMs;
        } else {
            startX = peekX;
            startY = peekY;
            endX = offX;
            endY = offY;
            phase1Ms = entranceMs;
            phase3Ms = dragMs;
        }
    }

    function play() {
        timeline.stop();
        computePositions();
        phase = dragIn ? "drag" : "peek";
        mascot.x = startX;
        mascot.y = startY;
        mascotInner.scaleX = 1;
        mascotInner.scaleY = 1;
        timeline.restart();
    }

    function stopPlayback() {
        timeline.stop();
        avatarAnimation = "";
    }

    Item {
        id: mascot
        visible: root.avatarAnimation === ""
        width: root.mascotSize
        height: root.mascotSize

        Item {
            id: mascotInner
            anchors.fill: parent
            rotation: root.edgeRotation
            transformOrigin: Item.Center

            Image {
                id: poseImage
                anchors.fill: parent
                source: root.poseSource
                fillMode: Image.PreserveAspectFit
                smooth: true
                asynchronous: true
                sourceSize.width: root.mascotSize * 2
                sourceSize.height: root.mascotSize * 2
            }
        }

        // Optional speech bubble, above the mascot. Reused later for
        // notification delivery; empty speechText keeps it hidden.
        Rectangle {
            id: bubble
            visible: root.speechText.length > 0
            width: Math.min(bubbleText.implicitWidth + 24,
                            root.mascotSize * 1.6)
            height: bubbleText.implicitHeight + 18
            x: (parent.width - width) / 2
            y: -height - 8
            radius: 10
            color: "#ffffff"
            opacity: 0.95
            border.width: 1
            border.color: "#333333"

            Text {
                id: bubbleText
                anchors.centerIn: parent
                width: parent.width - 24
                text: root.speechText
                color: "#1a1a1a"
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    // Input is never handled here: the surface is click-through at
    // the compositor (empty input region set by the host), and this
    // disabled MouseArea documents that the scene wants no clicks.
    MouseArea {
        anchors.fill: parent
        enabled: false
    }

    Loader {
        id: avatarLoader
        width: root.mascotSize
        height: root.mascotSize
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 24
        active: root.avatarAnimation !== "" && root.visible
        source: Qt.resolvedUrl("AvatarPlayer.qml")
        onLoaded: {
            item.source = root.avatarDir + root.avatarAnimation
                + "-transparent.webm";
            item.loops = root.avatarLoops[root.avatarAnimation] || 1;
            item.active = true;
        }
        Connections {
            target: avatarLoader.item
            function onFinished() {
                root.avatarAnimation = "";
                root.playbackFinished();
            }
        }
    }

    SequentialAnimation {
        id: timeline

        // Phase 1: enter from the edge to the grab point (drag-out)
        // or drag in from off-edge to the grab point (drag-in).
        ParallelAnimation {
            NumberAnimation {
                target: mascot
                property: "x"
                to: root.grabPosX
                duration: root.phase1Ms
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: mascot
                property: "y"
                to: root.grabPosY
                duration: root.phase1Ms
                easing.type: Easing.OutCubic
            }
        }

        ScriptAction {
            script: root.phase = "grab"
        }

        // Phase 2: grab pause with a small squash. The host zeroes
        // grabMs under reduced motion, so this collapses to nothing.
        SequentialAnimation {
            NumberAnimation {
                target: mascotInner
                property: "scaleY"
                to: root.reducedMotion ? 1 : 0.92
                duration: root.grabMs / 2
                easing.type: Easing.OutQuad
            }
            NumberAnimation {
                target: mascotInner
                property: "scaleY"
                to: 1
                duration: root.grabMs - root.grabMs / 2
                easing.type: Easing.InQuad
            }
        }

        ScriptAction {
            script: root.phase = root.dragIn ? "peek" : "drag"
        }

        // Phase 3: drag off the edge together with the window
        // (drag-out) or peek back out alone (drag-in), then hide.
        ParallelAnimation {
            NumberAnimation {
                target: mascot
                property: "x"
                to: root.endX
                duration: root.phase3Ms
                easing.type: Easing.InCubic
            }
            NumberAnimation {
                target: mascot
                property: "y"
                to: root.endY
                duration: root.phase3Ms
                easing.type: Easing.InCubic
            }
        }

        ScriptAction {
            script: root.playbackFinished()
        }
    }
}
