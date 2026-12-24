// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// Speech bubble for the DJänk assistant popup. New plasmoid, so this
// file ships in the first release; future releases must follow the
// update-while-running rule (docs/TECHNICAL-APPROACHES.md §1) before
// adding further files the running widget imports.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: bubble

    property string text: ""
    // "left" or "right": which side the tail points to (the mascot).
    property string tailSide: "left"
    property alias content: contentColumn.data

    implicitWidth: Kirigami.Units.gridUnit * 18
    implicitHeight: frame.implicitHeight + Kirigami.Units.smallSpacing

    Rectangle {
        id: frame
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        implicitHeight: contentColumn.implicitHeight
            + Kirigami.Units.largeSpacing * 2
        radius: Kirigami.Units.smallSpacing * 2
        color: Kirigami.Theme.backgroundColor
        border.color: Kirigami.Theme.disabledTextColor
        border.width: 1

        ColumnLayout {
            id: contentColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            QQC2.Label {
                Layout.fillWidth: true
                visible: bubble.text !== ""
                text: bubble.text
                // Thought/inbox text is data, never markup.
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
        }
    }

    // Tail: a rotated square half under the frame, pointing down
    // toward the mascot on the configured side.
    Rectangle {
        width: Kirigami.Units.largeSpacing
        height: width
        rotation: 45
        color: frame.color
        border.color: frame.border.color
        border.width: 1
        x: bubble.tailSide === "right"
            ? frame.width - Kirigami.Units.gridUnit * 2 - width / 2
            : Kirigami.Units.gridUnit * 2 - width / 2
        y: frame.y + frame.height - height / 2
        z: -1
    }
}
