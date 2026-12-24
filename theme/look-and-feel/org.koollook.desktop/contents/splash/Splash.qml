import QtQuick

// KoollooK dark splash: griffin knight + DJ rabbit art, full-bleed.
// Art source: theme/splash/griffin-splash-plain.webp (Rait's griffin,
// plain). Installer/package copy it into splash/images/ (not duplicated
// in the repo).
// Light global theme keeps the griffin-mark splash; this art is dark-only.
Rectangle {
    id: root
    color: "#0d151b"

    property int stage: 0

    Image {
        id: art
        anchors.fill: parent
        source: "images/griffin-splash-plain.webp"
        fillMode: Image.PreserveAspectCrop
        smooth: true
        opacity: 0
        scale: 1.04

        NumberAnimation on opacity {
            from: 0
            to: 1
            duration: 700
            easing.type: Easing.OutCubic
        }
        NumberAnimation on scale {
            from: 1.04
            to: 1
            duration: 1600
            easing.type: Easing.OutCubic
        }
    }

    Rectangle {
        id: bar
        width: Math.min(parent.width, parent.height) * 0.23
        height: 3
        radius: 1.5
        color: "#e7bf7e"
        opacity: 0.85
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 72
        transformOrigin: Item.Left
        scale: 0
        SequentialAnimation on scale {
            running: true
            PauseAnimation { duration: 900 }
            NumberAnimation { from: 0; to: 1; duration: 700; easing.type: Easing.OutCubic }
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 36
        text: "KoollooK"
        color: "#e7bf7e"
        font.pixelSize: 18
        opacity: 0.7
    }

    // DJänk waking cameo (existing 5-second avatar animation).
    // The asset is NOT duplicated into this package: the deploy
    // script copies waking-transparent.webm into splash/images/
    // when this look-and-feel is installed. Absent asset, missing
    // QtMultimedia, or a splash shorter than the clip all degrade
    // to the still art above -- Loader isolates the import.
    Loader {
        id: djankWaking
        width: Math.min(parent.width, parent.height) * 0.22
        height: width
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 36
        source: "DjankSplashAvatar.qml"
        onLoaded: {
            item.source = Qt.resolvedUrl(
                "images/waking-transparent.webm");
            item.loops = 1;
            item.active = true;
        }
    }
}
