// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// DJänk assistant helper plasmoid (com.koollook.djankassistant).
//
// Behaviour contract:
// - Opt-in: notification delivery is off by default. Even when on,
//   this widget only *displays* entries the separate djank-assistant
//   helper wrote to its local inbox file
//   (${XDG_STATE_HOME:-~/.local/state}/koollook/djank-assistant/inbox.json).
//   It never replaces, mirrors, or intercepts the system notification
//   daemon (org.freedesktop.Notifications).
// - Never steals focus: new entries only change the mascot pose and
//   badge. The popup opens solely on a user click / contextual action,
//   and every button is Qt.NoFocus.
// - Graceful degradation: no helper, no inbox file, malformed JSON,
//   blocked local-file reads, and missing images all leave a working
//   mascot with thoughts instead of an error box.
// - Defensive config reads: a cfg_* entry added in a later release
//   can read as undefined in a still-running plasmashell
//   (docs/TECHNICAL-APPROACHES.md §1), so every read has a fallback
//   that reproduces the kcfg default. kcfg entries are never renamed.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtCore as QtCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PlasmaComponents3
// Plasma 6 moved the executable engine to Plasma5Support; there is no
// PlasmaCore.DataSource anymore.
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    // --- defensive config reads -------------------------------------
    function cfgBool(name, fallback) {
        var v = plasmoid.configuration[name]
        return v === undefined || v === null ? fallback : !!v
    }
    function cfgInt(name, fallback, lo, hi) {
        var v = plasmoid.configuration[name]
        if (v === undefined || v === null || isNaN(v))
            return fallback
        return Math.max(lo, Math.min(hi, Math.round(v)))
    }
    function cfgString(name, fallback) {
        var v = plasmoid.configuration[name]
        return v === undefined || v === null ? fallback : String(v)
    }

    readonly property bool cfgEnabled: cfgBool("enabled", true)
    readonly property bool cfgShowThoughts: cfgBool("showThoughts", true)
    readonly property int cfgThoughtIntervalMin:
        cfgInt("thoughtIntervalMin", 15, 1, 240)
    readonly property bool cfgSunglasses: cfgBool("sunglasses", true)
    readonly property bool cfgReducedMotion: cfgBool("reducedMotion", false)
    readonly property bool cfgNotificationDelivery:
        cfgBool("notificationDelivery", false)
    readonly property bool cfgBoothEvents: cfgBool("boothEvents", true)
    readonly property string cfgCorner: {
        var c = cfgString("corner", "bottom-right")
        var valid = ["top-left", "top-right", "bottom-left", "bottom-right"]
        return valid.indexOf(c) >= 0 ? c : "bottom-right"
    }
    readonly property int cfgSnoozeMinutes: cfgInt("snoozeMinutes", 30, 1, 1440)
    readonly property string cfgHelperPath: cfgString("helperPath", "")
    // Existing 5-second avatar animations (theme/mascot/avatar/,
    // manifest shared/djank-animation/avatar-animations.json).
    // Assets are NOT duplicated into this package: deploy installs
    // the transparent variants to the bundle avatar dir below; a
    // Store-only install without them keeps the still mascot.
    readonly property bool cfgAvatarAnimations:
        cfgBool("avatarAnimations", true)
    readonly property string cfgAvatarPath: cfgString("avatarPath", "")

    // Kirigami durations are scaled by the system animation duration
    // factor, so a factor of 0 (animations off) yields 0 here and the
    // bob stops even without the reduced-motion setting.
    readonly property int animMs: Kirigami.Units.longDuration
    readonly property bool motionAllowed:
        cfgEnabled && !cfgReducedMotion && animMs > 0
    readonly property bool avatarAllowed:
        motionAllowed && cfgAvatarAnimations && !snoozed
    readonly property string avatarDir: cfgAvatarPath !== ""
        ? (cfgAvatarPath.charAt(cfgAvatarPath.length - 1) === "/"
            ? cfgAvatarPath : cfgAvatarPath + "/")
        : QtCore.StandardPaths.writableLocation(
              QtCore.StandardPaths.GenericDataLocation)
          + "/koollook/djank-animation/avatar/"
    // name -> bounded loops (parity with avatar-animations.json;
    // a test asserts this table). Idle/snoozed/error/beat = still.
    readonly property var avatarLoops: ({
        "waking": 1, "working-waiting": 2, "making-something": 2,
        "milestone-level-up": 1, "idle-connecting": 1,
        "djank-wink": 1
    })
    property string avatarAnimation: ""
    property bool summonedOnce: false
    property string lastEntryId: ""
    property string lastStateKey: ""

    function playAvatar(name) {
        if (!avatarAllowed || avatarLoops[name] === undefined)
            return
        avatarAnimation = name
    }
    function avatarSource(name) {
        return name === "" ? "" : "file://" + avatarDir + name
            + "-transparent.webm"
    }
    // Fallback derivation for inbox entries written before the
    // helper carried `animation` (same table as PROTOCOL.md).
    function entryAnimation(e) {
        if (!e)
            return ""
        if (e.animation && avatarLoops[e.animation] !== undefined)
            return e.animation
        if (e.kind === "booth") {
            if (e.eventType === "track-started")
                return "milestone-level-up"
            if (e.eventType === "clipping")
                return "working-waiting"
            if (e.eventType === "stream-live")
                return "idle-connecting"
            if (e.eventType === "recording")
                return e.payload && e.payload.state === "stopped"
                    ? "milestone-level-up" : "making-something"
            return "" // beat, error: still pose + badge
        }
        return "working-waiting"
    }

    // --- state --------------------------------------------------------
    property bool snoozed: false
    property var entries: []
    property var dismissedIds: []
    readonly property int unreadCount: entries.length
    readonly property bool hasUnread: unreadCount > 0
    readonly property string lang:
        Qt.locale().name.indexOf("et") === 0 ? "et" : "en"

    // Embedded fallback thoughts, identical ids/text to the bundled
    // contents/thoughts.json (a test asserts parity). The JSON copy is
    // loaded over XHR when local-file reads are allowed and then wins,
    // so editing thoughts.json is enough on such systems; where the
    // read is blocked the widget still works from this copy.
    property var thoughts: [
        { "id": "djank-thought-01", "en": "Carrots first. Then the drop.", "et": "Esmalt porgandid. Siis drop." },
        { "id": "djank-thought-02", "en": "A quiet desktop is a fast desktop.", "et": "Vaikne töölaud on kiire töölaud." },
        { "id": "djank-thought-03", "en": "Check the levels before the crowd does.", "et": "Kontrolli tasemeid enne, kui rahvas seda teeb." },
        { "id": "djank-thought-04", "en": "Estonian sounds best in Estonian.", "et": "Eesti keel kõlab kõige paremini eesti keeles." },
        { "id": "djank-thought-05", "en": "Hydrate. Even rabbits forget.", "et": "Joo vett. Isegi jänesed unustavad." },
        { "id": "djank-thought-06", "en": "One clean transition beats ten busy ones.", "et": "Üks puhas üleminek on parem kui kümme segast." },
        { "id": "djank-thought-07", "en": "Your data stays yours. That is the whole point.", "et": "Sinu andmed jäävad sinu omaks. See ongi kogu mõte." },
        { "id": "djank-thought-08", "en": "Stretch your ears. And your back.", "et": "Siruta kõrvu. Ja selga ka." },
        { "id": "djank-thought-09", "en": "Old hardware, new tricks, no landfill.", "et": "Vana riistvara, uued trikid, prügimäeta." },
        { "id": "djank-thought-10", "en": "If it clips, it is not louder. It is just broken.", "et": "Kui see klipib, pole see valjem. See on lihtsalt katki." },
        { "id": "djank-thought-11", "en": "Save early. Commit often. Dance anyway.", "et": "Salvesta varakult. Commiti tihti. Tantsi ikkagi." },
        { "id": "djank-thought-12", "en": "Sunglasses on. Worries off.", "et": "Päikeseprillid ees. Mured maas." }
    ]
    property int thoughtIndex: 0
    readonly property string currentThought: {
        if (!cfgShowThoughts || thoughts.length === 0)
            return ""
        var t = thoughts[Math.min(thoughtIndex, thoughts.length - 1)]
        return t[lang] || t.en || ""
    }

    function nextThought() {
        if (thoughts.length < 2)
            return
        var next = thoughtIndex
        while (next === thoughtIndex)
            next = Math.floor(Math.random() * thoughts.length)
        thoughtIndex = next
        playAvatar("djank-wink")
    }

    function loadThoughts() {
        try {
            var xhr = new XMLHttpRequest()
            xhr.onreadystatechange = function() {
                if (xhr.readyState !== XMLHttpRequest.DONE)
                    return
                try {
                    var parsed = JSON.parse(xhr.responseText)
                    var list = parsed && parsed.thoughts
                    if (list && list.length > 0 && list[0].id && list[0].en)
                        root.thoughts = list
                } catch (e) {
                    // Keep the embedded copy; a blocked or malformed
                    // thoughts.json must never break the widget.
                }
            }
            xhr.open("GET", Qt.resolvedUrl("../thoughts.json"))
            xhr.send()
        } catch (e) {
            // Same graceful fallback as above.
        }
    }

    // --- inbox polling ------------------------------------------------
    // Fixed command string, no interpolation: the path is resolved by
    // the shell from XDG_STATE_HOME/HOME. Absent file -> empty stdout
    // -> empty inbox, which is the normal no-helper state.
    readonly property string pollCmd:
        "cat -- \"${XDG_STATE_HOME:-$HOME/.local/state}"
        + "/koollook/djank-assistant/inbox.json\" 2>/dev/null || true"

    function quoteArg(t) {
        return "'" + String(t).replace(/'/g, "'\\''") + "'"
    }

    function dismissCommand(id) {
        if (cfgHelperPath !== "")
            return quoteArg(cfgHelperPath) + " dismiss " + quoteArg(id)
                + " # djank-dismiss"
        return "if [ -x \"$HOME/.local/bin/djank-assistant\" ]; then "
            + "\"$HOME/.local/bin/djank-assistant\" dismiss " + quoteArg(id)
            + "; elif [ -f \"$HOME/.local/share/koollook/djank-assistant/djank-assistant.py\" ]; then "
            + "python3 \"$HOME/.local/share/koollook/djank-assistant/djank-assistant.py\" dismiss "
            + quoteArg(id) + "; fi # djank-dismiss"
    }

    function pollInbox() {
        if (!cfgEnabled || (!cfgNotificationDelivery && !cfgBoothEvents))
            return
        runner.connectSource(pollCmd)
    }

    function handleInbox(text) {
        var list = []
        try {
            var parsed = JSON.parse(text)
            list = parsed && parsed.entries ? parsed.entries
                : (parsed && parsed.length !== undefined ? parsed : [])
        } catch (e) {
            list = []
        }
        var kept = []
        for (var i = 0; i < list.length; i++) {
            var e = list[i]
            if (!e || !e.id || !e.title)
                continue
            if (dismissedIds.indexOf(String(e.id)) >= 0)
                continue
            var kind = e.kind || "notification"
            if (kind === "booth" && !cfgBoothEvents)
                continue
            if (kind !== "booth" && !cfgNotificationDelivery)
                continue
            kept.push(e)
        }
        kept.sort(function(a, b) {
            return String(b.created || "") < String(a.created || "") ? -1 : 1
        })
        // Pose + badge only. Never auto-expand, never take focus.
        entries = kept
        // Transient progress state (deploy/install/editor) wins over
        // entry animation; both are bounded and expiry-checked.
        var state = parsed && parsed.state ? parsed.state : null
        var stateKey = state ? String(state.animation || "") + "@"
            + String(state.created || "") : ""
        if (state && stateKey !== lastStateKey) {
            lastStateKey = stateKey
            var ageSec = (Date.now()
                - Date.parse(String(state.created || ""))) / 1000
            var ttl = Number(state.ttlSec || 30)
            if (ageSec >= -5 && ageSec <= ttl)
                playAvatar(String(state.animation || ""))
        } else if (kept.length > 0
                && String(kept[0].id) !== lastEntryId) {
            lastEntryId = String(kept[0].id)
            playAvatar(entryAnimation(kept[0]))
        }
    }

    function dismissEntry(id) {
        var sid = String(id)
        if (dismissedIds.indexOf(sid) < 0)
            dismissedIds = dismissedIds.concat([sid])
        entries = entries.filter(function(e) { return String(e.id) !== sid })
        // Persist through the helper when it exists; if it does not,
        // the session-local dismissal above still applies and the
        // entry can only reappear after a plasmashell restart.
        runner.connectSource(dismissCommand(sid))
    }

    function dismissAll() {
        var current = entries.slice()
        for (var i = 0; i < current.length; i++)
            dismissEntry(current[i].id)
        if (current.length > 0)
            playAvatar("milestone-level-up")
    }

    function openAction(url) {
        // Only on an explicit user click, and only web/mail links:
        // inbox content is data from other programs, not instructions.
        var u = String(url || "")
        if (u.indexOf("https://") === 0 || u.indexOf("http://") === 0
                || u.indexOf("mailto:") === 0)
            Qt.openUrlExternally(u)
    }

    function snooze() {
        avatarAnimation = ""
        snoozed = true
        root.expanded = false
        snoozeTimer.restart()
    }

    Plasma5Support.DataSource {
        id: runner
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            disconnectSource(sourceName)
            if (sourceName === root.pollCmd)
                root.handleInbox(data["stdout"] || "")
            else if (sourceName.indexOf("# djank-dismiss") >= 0)
                root.pollInbox()
        }
    }

    Timer {
        interval: 5000
        running: root.cfgEnabled
            && (root.cfgNotificationDelivery || root.cfgBoothEvents)
        repeat: true
        onTriggered: root.pollInbox()
    }
    Timer {
        interval: root.cfgThoughtIntervalMin * 60000
        running: root.cfgEnabled && root.cfgShowThoughts && !root.snoozed
        repeat: true
        onTriggered: root.nextThought()
    }
    Timer {
        id: snoozeTimer
        interval: root.cfgSnoozeMinutes * 60000
        running: false
        repeat: false
        onTriggered: root.snoozed = false
    }

    Component.onCompleted: {
        thoughtIndex = Math.floor(Math.random() * thoughts.length)
        loadThoughts()
        pollInbox()
        // Login greeting: waking once per plasmashell session.
        playAvatar("waking")
    }
    onExpandedChanged: {
        if (expanded && !summonedOnce) {
            summonedOnce = true
            if (avatarAnimation === "")
                playAvatar("waking")
        }
    }

    // --- shell integration ---------------------------------------------
    Plasmoid.icon: "face-smile"
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    switchWidth: Kirigami.Units.gridUnit * 10
    switchHeight: Kirigami.Units.gridUnit * 8
    toolTipMainText: !cfgEnabled ? i18n("DJänk is disabled")
        : snoozed ? i18n("DJänk is snoozing")
        : hasUnread ? i18n("Unread messages: %1", unreadCount)
        : i18n("DJänk Assistant")
    toolTipSubText: cfgEnabled ? i18n("Click to talk to DJänk") : ""

    PlasmaCore.Action {
        id: summonAction
        text: root.expanded ? i18n("Dismiss DJänk") : i18n("Summon DJänk")
        icon.name: "face-smile"
        onTriggered: root.expanded = !root.expanded
    }
    PlasmaCore.Action {
        id: thoughtAction
        text: i18n("New thought")
        icon.name: "view-refresh"
        enabled: root.cfgEnabled && root.cfgShowThoughts
        onTriggered: root.nextThought()
    }
    PlasmaCore.Action {
        id: snoozeAction
        text: root.snoozed ? i18n("Wake DJänk") : i18n("Snooze DJänk")
        icon.name: "chronometer-pause"
        enabled: root.cfgEnabled
        onTriggered: {
            if (root.snoozed) {
                root.snoozed = false
                snoozeTimer.stop()
            } else {
                root.snooze()
            }
        }
    }
    Plasmoid.contextualActions: [summonAction, thoughtAction, snoozeAction]

    // --- compact representation -----------------------------------------
    compactRepresentation: MouseArea {
        id: compact
        Layout.minimumWidth: Kirigami.Units.gridUnit * 2
        Layout.minimumHeight: Kirigami.Units.gridUnit * 2
        Layout.preferredWidth: Layout.minimumWidth
        Layout.preferredHeight: Layout.minimumHeight
        implicitWidth: Layout.minimumWidth
        implicitHeight: Layout.minimumHeight
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded

        Item {
            id: mascotWrap
            // Not anchors.fill: the bob animation owns y.
            anchors.left: parent.left
            anchors.right: parent.right
            height: parent.height
            opacity: root.cfgEnabled && !root.snoozed ? 1 : 0.45

            Image {
                id: mascot
                anchors.fill: parent
                anchors.margins: Kirigami.Units.smallSpacing / 2
                fillMode: Image.PreserveAspectFit
                smooth: true
                source: Qt.resolvedUrl(root.hasUnread && !root.snoozed
                    ? "../images/djank-deliver.svg"
                    : "../images/djank-idle.svg")
            }

            // 5-second avatar animation over the still pose. Loader
            // isolates QtMultimedia: missing module/codec/file
            // leaves the still mascot (see DjankAvatarPlayer.qml).
            // Visibility-gated + bounded loops; finished -> still.
            Loader {
                id: compactAvatar
                anchors.fill: parent
                anchors.margins: Kirigami.Units.smallSpacing / 2
                active: root.avatarAllowed && !root.expanded
                    && root.avatarAnimation !== "" && compact.visible
                source: Qt.resolvedUrl("DjankAvatarPlayer.qml")
                onLoaded: {
                    item.source = root.avatarSource(root.avatarAnimation)
                    item.loops = root.avatarLoops[root.avatarAnimation] || 1
                    item.active = true
                }
                Connections {
                    target: compactAvatar.item
                    function onFinished() {
                        if (!root.expanded)
                            root.avatarAnimation = ""
                    }
                }
            }

            // Sunglasses overlay, aligned to the placeholder SVGs'
            // eye coordinates (48,62) and (80,62) in a 128 viewBox.
            Item {
                visible: root.cfgSunglasses
                anchors.fill: mascot
                Rectangle {
                    width: parent.width * 0.24
                    height: parent.height * 0.13
                    radius: height / 2
                    color: "#14141a"
                    x: parent.width * 0.375 - width / 2
                    y: parent.height * 0.484 - height / 2
                }
                Rectangle {
                    width: parent.width * 0.24
                    height: parent.height * 0.13
                    radius: height / 2
                    color: "#14141a"
                    x: parent.width * 0.625 - width / 2
                    y: parent.height * 0.484 - height / 2
                }
                Rectangle {
                    width: parent.width * 0.16
                    height: Math.max(2, parent.height * 0.03)
                    color: "#14141a"
                    x: parent.width * 0.42
                    y: parent.height * 0.484 - height / 2
                }
            }

            // Idle bob: small, slow, and fully off under reduced
            // motion or a zero system animation duration factor.
            SequentialAnimation on y {
                running: root.motionAllowed && compact.visible
                    && !root.snoozed
                loops: Animation.Infinite
                NumberAnimation {
                    from: 0
                    to: -Kirigami.Units.smallSpacing
                    duration: Math.max(1, root.animMs * 2)
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    from: -Kirigami.Units.smallSpacing
                    to: 0
                    duration: Math.max(1, root.animMs * 2)
                    easing.type: Easing.InOutSine
                }
            }
        }

        Rectangle {
            visible: root.hasUnread
            anchors.top: parent.top
            anchors.right: parent.right
            width: Math.max(Kirigami.Units.gridUnit,
                badgeLabel.implicitWidth + Kirigami.Units.smallSpacing)
            height: Kirigami.Units.gridUnit
            radius: height / 2
            color: Kirigami.Theme.negativeTextColor
            PlasmaComponents3.Label {
                id: badgeLabel
                anchors.centerIn: parent
                text: root.unreadCount
                color: Kirigami.Theme.backgroundColor
                font.bold: true
                font.pixelSize: Kirigami.Units.gridUnit * 0.7
            }
        }
    }

    // --- full representation ----------------------------------------------
    fullRepresentation: Item {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 18
        Layout.minimumHeight: Kirigami.Units.gridUnit * 14
        Layout.preferredWidth: Kirigami.Units.gridUnit * 22
        Layout.preferredHeight: Kirigami.Units.gridUnit * 20

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing

            // Avatar animation in the popup while it plays;
            // otherwise the still pose underneath shows.
            Item {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Kirigami.Units.gridUnit * 7
                Layout.preferredHeight: Kirigami.Units.gridUnit * 7
                Image {
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    source: Qt.resolvedUrl(root.hasUnread
                        ? "../images/djank-deliver.svg"
                        : "../images/djank-idle.svg")
                }
                Loader {
                    id: fullAvatar
                    anchors.fill: parent
                    active: root.avatarAllowed && root.expanded
                        && root.avatarAnimation !== ""
                    source: Qt.resolvedUrl("DjankAvatarPlayer.qml")
                    onLoaded: {
                        item.source =
                            root.avatarSource(root.avatarAnimation)
                        item.loops =
                            root.avatarLoops[root.avatarAnimation] || 1
                        item.active = true
                    }
                    Connections {
                        target: fullAvatar.item
                        function onFinished() {
                            root.avatarAnimation = ""
                        }
                    }
                }
                PlasmaComponents3.Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.bottom
                    visible: root.avatarAnimation !== ""
                    text: root.avatarAnimation
                    font: Kirigami.Theme.smallFont
                    opacity: 0.7
                }
            }

            DjankBubble {
                Layout.fillWidth: true
                tailSide: root.cfgCorner.indexOf("right") >= 0
                    ? "right" : "left"
                text: !root.cfgEnabled
                    ? i18n("DJänk is disabled")
                    : root.snoozed
                    ? i18n("DJänk is snoozing. Thoughts and popups are paused; unread messages still wait here.")
                    : root.currentThought

                Repeater {
                    model: root.entries
                    delegate: ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing / 2

                        PlasmaComponents3.Label {
                            Layout.fillWidth: true
                            text: modelData.title
                            textFormat: Text.PlainText
                            font.bold: true
                            wrapMode: Text.Wrap
                        }
                        PlasmaComponents3.Label {
                            Layout.fillWidth: true
                            visible: !!modelData.body
                            text: modelData.body || ""
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                        }
                        PlasmaComponents3.Label {
                            Layout.fillWidth: true
                            visible: !!modelData.app
                            text: i18n("via %1", modelData.app || "")
                            textFormat: Text.PlainText
                            opacity: 0.7
                            font: Kirigami.Theme.smallFont
                        }
                        RowLayout {
                            spacing: Kirigami.Units.smallSpacing
                            QQC2.Button {
                                visible: !!modelData.actionUrl
                                text: i18n("Open")
                                focusPolicy: Qt.NoFocus
                                onClicked: root.openAction(modelData.actionUrl)
                            }
                            QQC2.Button {
                                text: i18n("Dismiss")
                                focusPolicy: Qt.NoFocus
                                onClicked: root.dismissEntry(modelData.id)
                            }
                        }
                    }
                }

                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    visible: root.cfgEnabled && !root.hasUnread
                    text: root.cfgNotificationDelivery
                        ? i18n("No unread messages.")
                        : i18n("Notification delivery is off. DJänk only shows Booth events and thoughts. Turn delivery on in Configure if you want helper notifications here.")
                    wrapMode: Text.Wrap
                    opacity: 0.8
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                QQC2.Button {
                    visible: !root.cfgEnabled
                    text: i18n("Enable DJänk")
                    focusPolicy: Qt.NoFocus
                    onClicked: plasmoid.configuration.enabled = true
                }
                QQC2.Button {
                    visible: root.cfgEnabled && root.cfgShowThoughts
                    text: i18n("New thought")
                    focusPolicy: Qt.NoFocus
                    onClicked: root.nextThought()
                }
                QQC2.Button {
                    visible: root.cfgEnabled
                    text: root.snoozed ? i18n("Wake DJänk")
                        : i18n("Snooze DJänk")
                    focusPolicy: Qt.NoFocus
                    onClicked: {
                        if (root.snoozed) {
                            root.snoozed = false
                            snoozeTimer.stop()
                        } else {
                            root.snooze()
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                QQC2.Button {
                    visible: root.hasUnread
                    text: i18n("Dismiss all")
                    focusPolicy: Qt.NoFocus
                    onClicked: root.dismissAll()
                }
            }

            Item { Layout.fillHeight: true }
        }
    }
}
