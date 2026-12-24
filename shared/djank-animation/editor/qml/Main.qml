// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// DJänk animation timeline editor: scrub, edit keyframes, live
// preview with fake window/edge, validate-then-save. Logic mirror
// of scripts/djank_animation.py lives in choreo.js; file access is
// the FileIO context object from src/main.cpp. A missing pose image
// or invalid file degrades to a status message, never a blank app.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "choreo.js" as Choreo

ApplicationWindow {
    id: root
    width: 1120
    height: 740
    visible: true
    title: qsTr("DJänk animation editor / animatsiooni redaktor")

    property var choreo: null
    property string filePath: initialFile
    property string statusText: ""
    property string errorText: ""
    property real scrubT: 0
    property int trackIndex: 0
    property int keyframeIndex: 0
    property bool playing: false
    property bool sunglasses: false
    property var sampled: null
    // Existing 5-second avatar animations as editor status:
    // waking on load, making-something while preview plays,
    // working-waiting on validation errors, milestone on save.
    // Bounded + Loader-isolated (AvatarPlayer.qml); absent asset
    // or QtMultimedia simply shows nothing extra.
    property string avatarAnimation: ""
    readonly property var avatarLoops: ({
        "waking": 1, "working-waiting": 2, "making-something": 2,
        "milestone-level-up": 1, "idle-connecting": 1,
        "djank-wink": 1
    })
    function playAvatar(name) {
        if (avatarLoops[name] !== undefined)
            avatarAnimation = name;
    }
    function avatarSource(name) {
        // Repo layout: <root>/shared/djank-animation/animations/x
        //   -> <root>/theme/mascot/avatar/
        // Installed bundle: <bundle>/animations/x -> <bundle>/avatar/
        var path = root.filePath || "";
        var marker = "/shared/djank-animation/";
        var idx = path.indexOf(marker);
        var dir;
        if (idx >= 0)
            dir = path.substring(0, idx) + "/theme/mascot/avatar/";
        else
            dir = path.replace(/\/animations\/[^/]*$/, "/avatar/");
        return "file://" + dir + name + "-transparent.webm";
    }

    function currentTrack() {
        if (!root.choreo || !root.choreo.tracks
                || root.trackIndex >= root.choreo.tracks.length) {
            return null;
        }
        return root.choreo.tracks[root.trackIndex];
    }

    function currentKeyframe() {
        var track = root.currentTrack();
        if (!track || root.keyframeIndex >= track.keyframes.length) {
            return null;
        }
        return track.keyframes[root.keyframeIndex];
    }

    function trackLabels() {
        if (!root.choreo || !root.choreo.tracks) {
            return [];
        }
        return root.choreo.tracks.map(function (track) {
            return track.target === "mascot"
                ? qsTr("mascot / maskott") : qsTr("window / aken");
        });
    }

    function keyframeModel() {
        var track = root.currentTrack();
        return track ? track.keyframes : [];
    }

    function refreshSample() {
        if (!root.choreo || !root.choreo.tracks) {
            root.sampled = null;
            return;
        }
        try {
            root.sampled = Choreo.sampleChoreo(root.choreo,
                                               root.scrubT);
        } catch (e) {
            root.sampled = null;
            root.errorText = String(e);
        }
    }

    function showValidation() {
        var errors = root.choreo
            ? Choreo.validateChoreo(root.choreo) : [];
        root.errorText = errors.join("\n");
        return errors;
    }

    function loadFile(path) {
        root.filePath = path;
        var text = fileIO.readFile(path);
        if (!text) {
            root.statusText = qsTr("Cannot read file / Faili ei saa "
                                   + "lugeda: ") + fileIO.lastError;
            root.choreo = null;
            root.sampled = null;
            return;
        }
        try {
            root.choreo = JSON.parse(text);
        } catch (e) {
            root.statusText = qsTr("Invalid JSON [JavaScript Object "
                                   + "Notation] / Vigane JSON: ")
                + String(e);
            root.choreo = null;
            root.sampled = null;
            return;
        }
        root.trackIndex = 0;
        root.keyframeIndex = 0;
        root.scrubT = 0;
        root.playing = false;
        var errors = root.showValidation();
        root.refreshSample();
        root.playAvatar(errors.length === 0
            ? "waking" : "working-waiting");
        root.statusText = errors.length === 0
            ? qsTr("Loaded / Laaditud: ") + path
            : qsTr("Loaded with errors, fix before saving / "
                   + "Laaditud vigadega, paranda enne salvestamist");
    }

    function save() {
        if (!root.choreo) {
            root.statusText = qsTr("Nothing to save / Pole midagi "
                                   + "salvestada");
            return;
        }
        var errors = root.showValidation();
        if (errors.length > 0) {
            root.playAvatar("working-waiting");
            root.statusText = qsTr("Not saved: validation failed / "
                                   + "Ei salvestanud: kontroll "
                                   + "ebaõnnestus");
            return;
        }
        var text = JSON.stringify(root.choreo, null, 2) + "\n";
        if (fileIO.writeFile(root.filePath, text)) {
            root.playAvatar("milestone-level-up");
            root.statusText = qsTr("Saved / Salvestatud: ")
                + root.filePath;
        } else {
            root.statusText = qsTr("Save failed / Salvestamine "
                                   + "ebaõnnestus: ")
                + fileIO.lastError;
        }
    }

    function editChoreo(mutator) {
        if (!root.choreo) {
            return;
        }
        var copy = JSON.parse(JSON.stringify(root.choreo));
        mutator(copy);
        root.choreo = copy;
        root.showValidation();
        root.refreshSample();
    }

    function applyField(field, value) {
        var ti = root.trackIndex;
        var ki = root.keyframeIndex;
        root.editChoreo(function (copy) {
            copy.tracks[ti].keyframes[ki][field] = value;
        });
    }

    function setKeyframeTime(value) {
        var track = root.currentTrack();
        if (!track) {
            return;
        }
        if (root.keyframeIndex <= 0
                || root.keyframeIndex >= track.keyframes.length - 1) {
            root.statusText = qsTr("Endpoint keyframes stay at "
                                   + "t=0 and t=1 / Otspunktid "
                                   + "jäävad t=0 ja t=1");
            return;
        }
        var ti = root.trackIndex;
        var ki = root.keyframeIndex;
        var rounded = Math.round(value * 1000) / 1000;
        root.editChoreo(function (copy) {
            var kfs = copy.tracks[ti].keyframes;
            kfs[ki].t = rounded;
            kfs.sort(function (a, b) { return a.t - b.t; });
        });
        var updated = root.currentTrack().keyframes;
        for (var i = 0; i < updated.length; i++) {
            if (updated[i].t === rounded) {
                root.keyframeIndex = i;
                break;
            }
        }
        root.scrubT = rounded;
        root.refreshSample();
    }

    function addKeyframe() {
        var kf = root.currentKeyframe();
        if (!kf) {
            return;
        }
        var ti = root.trackIndex;
        var at = root.scrubT;
        var newIndex = -1;
        root.editChoreo(function (copy) {
            newIndex = Choreo.addKeyframe(
                copy.tracks[ti].keyframes, kf, at);
        });
        if (newIndex < 0) {
            root.statusText = qsTr("Cannot add here (endpoint or "
                                   + "duplicate time) / Siia ei saa "
                                   + "lisada");
        } else {
            root.keyframeIndex = newIndex;
            root.statusText = qsTr("Keyframe added / "
                                   + "Võtmekaader lisatud");
        }
    }

    function deleteKeyframe() {
        var ti = root.trackIndex;
        var ki = root.keyframeIndex;
        var removed = false;
        root.editChoreo(function (copy) {
            removed = Choreo.removeKeyframe(
                copy.tracks[ti].keyframes, ki);
        });
        if (!removed) {
            root.statusText = qsTr("Endpoints cannot be deleted / "
                                   + "Otskaadreid ei saa kustutada");
        } else {
            root.keyframeIndex = Math.max(0, ki - 1);
            root.statusText = qsTr("Keyframe deleted / "
                                   + "Võtmekaader kustutatud");
        }
    }

    function mascotSample() {
        return root.sampled && root.sampled.tracks.mascot
            ? root.sampled.tracks.mascot : null;
    }

    function windowSample() {
        return root.sampled && root.sampled.tracks.window
            ? root.sampled.tracks.window : null;
    }

    function mascotPose() {
        var m = root.mascotSample();
        if (!m || !m.pose) {
            return "idle";
        }
        if (root.sunglasses && m.pose.indexOf("sunglasses") < 0) {
            return m.pose + "-sunglasses";
        }
        return m.pose;
    }

    function mascotSource() {
        return "file://" + posesDir + "/" + root.mascotPose() + ".svg";
    }

    function sampleX(sample, fallback) {
        if (!sample) {
            return fallback;
        }
        var p = Choreo.blendedAnchor(sample, stage.width,
                                     stage.height);
        return p.x + sample.dx * 0.25;
    }

    function sampleY(sample, fallback) {
        if (!sample) {
            return fallback;
        }
        var p = Choreo.blendedAnchor(sample, stage.width,
                                     stage.height);
        return p.y + sample.dy * 0.25;
    }

    Component.onCompleted: root.loadFile(root.filePath)

    Timer {
        interval: 33
        repeat: true
        running: root.playing && root.choreo !== null
        onTriggered: {
            var duration = root.choreo.durationMs;
            var next = root.scrubT + interval / duration;
            if (next >= 1) {
                if (root.choreo.loop) {
                    next = next % 1;
                } else {
                    next = 1;
                    root.playing = false;
                }
            }
            root.scrubT = next;
            root.refreshSample();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            TextField {
                id: fileField
                Layout.fillWidth: true
                text: root.filePath
                placeholderText: qsTr("Choreography file / "
                                      + "Koreograafia fail")
                onEditingFinished: root.filePath = text
            }

            Button {
                text: qsTr("Reload / Laadi uuesti")
                onClicked: root.loadFile(fileField.text)
            }

            Button {
                text: qsTr("Save / Salvesta")
                onClicked: {
                    root.filePath = fileField.text;
                    root.save();
                }
            }
        }

        Label {
            Layout.fillWidth: true
            text: root.statusText
            wrapMode: Text.Wrap
        }

        Label {
            Layout.fillWidth: true
            visible: root.errorText.length > 0
            text: root.errorText
            color: "#c0392b"
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            Rectangle {
                id: stage
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: "#1b2740"
                border.color: "#0072ce"
                border.width: 2
                clip: true

                Rectangle {
                    id: fakeWindow
                    width: 300
                    height: 190
                    x: root.sampleX(root.windowSample(),
                                    stage.width / 2) - width / 2
                    y: root.sampleY(root.windowSample(),
                                    stage.height / 2) - height / 2
                    color: "#2a3448"
                    border.color: "#8fb8dd"
                    border.width: 2
                    radius: 8
                    opacity: root.windowSample()
                        ? root.windowSample().opacity : 1
                    scale: root.windowSample()
                        ? root.windowSample().scale : 1
                    rotation: root.windowSample()
                        ? root.windowSample().rotation : 0

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 30
                        color: "#0072ce"
                        radius: 8

                        Label {
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("Fake window / Näidisaken")
                            color: "white"
                        }
                    }
                }

                Rectangle {
                    id: edgeBar
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 14
                    color: "#0072ce"
                }

                Label {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.bottom: edgeBar.top
                    text: qsTr("screen edge / ekraani serv")
                    color: "#cfe6fa"
                }

                Image {
                    id: mascotImage
                    width: 150
                    height: 150
                    x: root.sampleX(root.mascotSample(),
                                    stage.width / 2) - width / 2
                    y: root.sampleY(root.mascotSample(),
                                    stage.height / 2) - height / 2
                    source: root.mascotSource()
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    opacity: root.mascotSample()
                        ? root.mascotSample().opacity : 1
                    scale: root.mascotSample()
                        ? root.mascotSample().scale : 1
                    rotation: root.mascotSample()
                        ? root.mascotSample().rotation : 0
                }

                Rectangle {
                    anchors.centerIn: mascotImage
                    width: 150
                    height: 150
                    visible: mascotImage.status === Image.Error
                    color: "#f07d1a"
                    radius: 12

                    Label {
                        anchors.centerIn: parent
                        width: parent.width - 16
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: qsTr("Pose image missing / Asendi "
                                   + "pilt puudub: ")
                            + root.mascotPose()
                    }
                }
            }

            ColumnLayout {
                Layout.preferredWidth: 350
                Layout.fillHeight: true
                spacing: 6

                Label {
                    text: qsTr("Track / Rada")
                    font.bold: true
                }

                ComboBox {
                    id: trackCombo
                    Layout.fillWidth: true
                    model: root.trackLabels()
                    currentIndex: root.trackIndex
                    onActivated: function (index) {
                        root.trackIndex = index;
                        root.keyframeIndex = 0;
                        root.refreshSample();
                    }
                }

                Label {
                    text: qsTr("Keyframes / Võtmekaadrid")
                    font.bold: true
                }

                ListView {
                    id: keyframeList
                    Layout.fillWidth: true
                    Layout.preferredHeight: 150
                    clip: true
                    model: root.keyframeModel()
                    currentIndex: root.keyframeIndex

                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: keyframeList.width
                        height: 30
                        color: index === root.keyframeIndex
                            ? "#0072ce" : "transparent"

                        Label {
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: "t=" + modelData.t + "  "
                                + (modelData.pose || "window") + "  "
                                + modelData.anchor
                            color: index === root.keyframeIndex
                                ? "white" : root.palette.text
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: {
                                root.keyframeIndex = index;
                                root.scrubT = modelData.t;
                                root.refreshSample();
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Button {
                        text: qsTr("Add at scrub / Lisa siia")
                        onClicked: root.addKeyframe()
                    }

                    Button {
                        text: qsTr("Delete / Kustuta")
                        onClicked: root.deleteKeyframe()
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 6

                    Label { text: qsTr("Time t / Aeg t") }
                    RowLayout {
                        Layout.fillWidth: true
                        Slider {
                            id: timeSlider
                            Layout.fillWidth: true
                            from: 0
                            to: 1
                            value: root.currentKeyframe()
                                ? root.currentKeyframe().t : 0
                            onMoved: root.setKeyframeTime(value)
                        }
                        SpinBox {
                            from: 0
                            to: 1000
                            value: root.currentKeyframe()
                                ? Math.round(
                                      root.currentKeyframe().t * 1000)
                                : 0
                            onValueModified:
                                root.setKeyframeTime(value / 1000)
                        }
                    }

                    Label { text: qsTr("Pose / Asend") }
                    ComboBox {
                        Layout.fillWidth: true
                        enabled: root.currentTrack()
                            && root.currentTrack().target === "mascot"
                        model: Choreo.POSE_NAMES
                        currentIndex: root.currentKeyframe()
                            ? Choreo.POSE_NAMES.indexOf(
                                  root.currentKeyframe().pose)
                            : 0
                        onActivated: root.applyField("pose",
                                                     currentText)
                    }

                    Label { text: qsTr("Anchor / Ankur") }
                    ComboBox {
                        Layout.fillWidth: true
                        model: Choreo.ANCHORS
                        currentIndex: root.currentKeyframe()
                            ? Choreo.ANCHORS.indexOf(
                                  root.currentKeyframe().anchor)
                            : 0
                        onActivated: root.applyField("anchor",
                                                     currentText)
                    }

                    Label { text: qsTr("Easing / Pehmendus") }
                    ComboBox {
                        Layout.fillWidth: true
                        model: Choreo.EASINGS
                        currentIndex: root.currentKeyframe()
                            ? Choreo.EASINGS.indexOf(
                                  root.currentKeyframe().easing)
                            : 0
                        onActivated: root.applyField("easing",
                                                     currentText)
                    }

                    Label { text: "dx" }
                    SpinBox {
                        Layout.fillWidth: true
                        from: -4000
                        to: 4000
                        stepSize: 10
                        editable: true
                        value: root.currentKeyframe()
                            ? Math.round(root.currentKeyframe().dx) : 0
                        onValueModified: root.applyField("dx", value)
                    }

                    Label { text: "dy" }
                    SpinBox {
                        Layout.fillWidth: true
                        from: -4000
                        to: 4000
                        stepSize: 10
                        editable: true
                        value: root.currentKeyframe()
                            ? Math.round(root.currentKeyframe().dy) : 0
                        onValueModified: root.applyField("dy", value)
                    }

                    Label { text: qsTr("Scale % / Skaala %") }
                    SpinBox {
                        Layout.fillWidth: true
                        from: 5
                        to: 400
                        editable: true
                        value: root.currentKeyframe()
                            ? Math.round(
                                  root.currentKeyframe().scale * 100)
                            : 100
                        onValueModified:
                            root.applyField("scale", value / 100)
                    }

                    Label { text: qsTr("Opacity % / Läbipaistmatus %") }
                    SpinBox {
                        Layout.fillWidth: true
                        from: 0
                        to: 100
                        editable: true
                        value: root.currentKeyframe()
                            ? Math.round(
                                  root.currentKeyframe().opacity * 100)
                            : 100
                        onValueModified:
                            root.applyField("opacity", value / 100)
                    }

                    Label { text: qsTr("Rotation ° / Pööre °") }
                    SpinBox {
                        Layout.fillWidth: true
                        from: -360
                        to: 360
                        editable: true
                        value: root.currentKeyframe()
                            ? Math.round(
                                  root.currentKeyframe().rotation)
                            : 0
                        onValueModified:
                            root.applyField("rotation", value)
                    }

                    Label { text: qsTr("Edge / Serv") }
                    ComboBox {
                        Layout.fillWidth: true
                        model: Choreo.EDGE_PREFERENCES
                        currentIndex: root.choreo
                            ? Choreo.EDGE_PREFERENCES.indexOf(
                                  root.choreo.edgePreference)
                            : 0
                        onActivated: {
                            var pref = currentText;
                            root.editChoreo(function (copy) {
                                copy.edgePreference = pref;
                            });
                        }
                    }

                    Label { text: qsTr("Duration ms / Kestus ms") }
                    SpinBox {
                        Layout.fillWidth: true
                        from: 100
                        to: 30000
                        stepSize: 100
                        editable: true
                        value: root.choreo ? root.choreo.durationMs
                                           : 1000
                        onValueModified: {
                            var ms = value;
                            root.editChoreo(function (copy) {
                                copy.durationMs = ms;
                            });
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    CheckBox {
                        text: qsTr("Loop / Korda")
                        checked: root.choreo ? root.choreo.loop
                                              : false
                        onToggled: {
                            var on = checked;
                            root.editChoreo(function (copy) {
                                copy.loop = on;
                            });
                        }
                    }

                    CheckBox {
                        text: qsTr("Sunglasses / Päikeseprillid")
                        checked: root.sunglasses
                        onToggled: root.sunglasses = checked
                    }
                }

                Item { Layout.fillHeight: true }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Button {
                text: root.playing ? qsTr("Pause / Paus")
                                   : qsTr("Play / Esita")
                onClicked: {
                    if (!root.playing && root.scrubT >= 1) {
                        root.scrubT = 0;
                    }
                    root.playing = !root.playing;
                    if (root.playing)
                        root.playAvatar("making-something");
                    root.refreshSample();
                }
            }

            Slider {
                id: scrubSlider
                Layout.fillWidth: true
                from: 0
                to: 1
                value: root.scrubT
                onMoved: {
                    root.scrubT = value;
                    root.refreshSample();
                }
            }

            Label {
                text: root.choreo
                    ? Math.round(root.choreo.durationMs * root.scrubT)
                        + " / " + root.choreo.durationMs + " ms"
                    : "0 ms"
            }
        }
    }

    // Avatar status animation, bottom-right corner, click-through
    // (no MouseArea), bounded; hidden when finished/failed.
    Loader {
        id: avatarLoader
        width: 140
        height: 140
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 12
        active: root.avatarAnimation !== "" && root.visible
        source: Qt.resolvedUrl("AvatarPlayer.qml")
        onLoaded: {
            item.source = root.avatarSource(root.avatarAnimation);
            item.loops = root.avatarLoops[root.avatarAnimation] || 1;
            item.active = true;
        }
        Connections {
            target: avatarLoader.item
            function onFinished() { root.avatarAnimation = ""; }
        }
    }
}
