// SPDX-License-Identifier: MIT
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Item {
    id: card
    property string title: ""
    property string timeLabel: ""
    property color pillColor: "#4B9EFF"
    property color textColor: "#ffffff"

    implicitHeight: Kirigami.Units.gridUnit * 1.45
    height: implicitHeight

    readonly property color _pill: pillColor.a > 0 ? pillColor : "#4B9EFF"
    readonly property color _text: textColor.a > 0 ? textColor : "#ffffff"

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: card._text
        opacity: 0.08
    }

    Rectangle {
        id: pill
        width: 3
        radius: 1.5
        anchors.left: parent.left
        anchors.leftMargin: 6
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 5
        anchors.bottomMargin: 5
        color: card._pill
    }

    PlasmaComponents.Label {
        anchors.left: pill.right
        anchors.leftMargin: 8
        anchors.right: timeTxt.left
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        text: card.title
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: card._text
    }

    PlasmaComponents.Label {
        id: timeTxt
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, Math.max(0, card.width * 0.45))
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignRight
        text: card.timeLabel
        color: card._text
        opacity: 0.55
        font.pointSize: Kirigami.Theme.smallFont.pointSize
    }
}
