// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// Configuration page for com.koollook.djankassistant. Opens fine
// without the djank-assistant helper installed: every setting here is
// meaningful for the mascot alone, and the notification section says
// plainly what the helper adds (docs/TECHNICAL-APPROACHES.md §2).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: root
    implicitWidth: Kirigami.Units.gridUnit * 28
    implicitHeight: Kirigami.Units.gridUnit * 30

    property alias cfg_enabled: enabledCheck.checked
    property alias cfg_showThoughts: thoughtsCheck.checked
    property alias cfg_thoughtIntervalMin: thoughtIntervalSpin.value
    property alias cfg_sunglasses: sunglassesCheck.checked
    property alias cfg_reducedMotion: reducedMotionCheck.checked
    property alias cfg_notificationDelivery: notificationCheck.checked
    property alias cfg_boothEvents: boothCheck.checked
    property string cfg_corner: "bottom-right"
    property alias cfg_snoozeMinutes: snoozeSpin.value
    property alias cfg_helperPath: helperPathField.text
    property alias cfg_avatarAnimations: avatarCheck.checked
    property alias cfg_avatarPath: avatarPathField.text

    // Defaults must match contents/config/main.xml exactly, or
    // reset-to-defaults would jump (TECHNICAL-APPROACHES §9.1).
    property bool cfg_enabledDefault: true
    property bool cfg_showThoughtsDefault: true
    property int cfg_thoughtIntervalMinDefault: 15
    property bool cfg_sunglassesDefault: true
    property bool cfg_reducedMotionDefault: false
    property bool cfg_notificationDeliveryDefault: false
    property bool cfg_boothEventsDefault: true
    property string cfg_cornerDefault: "bottom-right"
    property int cfg_snoozeMinutesDefault: 30
    property string cfg_helperPathDefault: ""
    property bool cfg_avatarAnimationsDefault: true
    property string cfg_avatarPathDefault: ""

    readonly property var cornerValues:
        ["top-left", "top-right", "bottom-left", "bottom-right"]

    QQC2.ScrollView {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        topPadding: Kirigami.Units.largeSpacing

        Kirigami.FormLayout {
            width: scroll.availableWidth

            QQC2.CheckBox {
                id: enabledCheck
                Kirigami.FormData.label: i18n("DJänk:")
                text: i18n("Enabled")
            }
            QQC2.CheckBox {
                id: sunglassesCheck
                Kirigami.FormData.label: i18n("Appearance:")
                text: i18n("Sunglasses")
                enabled: enabledCheck.checked
            }
            QQC2.CheckBox {
                id: reducedMotionCheck
                text: i18n("Reduced motion (no idle bobbing)")
                enabled: enabledCheck.checked
            }
            QQC2.CheckBox {
                id: avatarCheck
                text: i18n("Play DJänk avatar animations")
                enabled: enabledCheck.checked
                    && !reducedMotionCheck.checked
            }
            QQC2.TextField {
                id: avatarPathField
                Kirigami.FormData.label: i18n("Avatar animations:")
                Layout.fillWidth: true
                enabled: enabledCheck.checked && avatarCheck.checked
                placeholderText:
                    i18n("Automatic (deploy script location)")
            }
            QQC2.ComboBox {
                id: cornerCombo
                Kirigami.FormData.label: i18n("Preferred corner:")
                enabled: enabledCheck.checked
                model: [i18n("Top left"), i18n("Top right"),
                    i18n("Bottom left"), i18n("Bottom right")]
                // Show the effective value; write only on activation,
                // so merely opening this page never rewrites config.
                currentIndex: Math.max(0,
                    root.cornerValues.indexOf(root.cfg_corner))
                onActivated: root.cfg_corner =
                    root.cornerValues[currentIndex]
            }

            QQC2.CheckBox {
                id: thoughtsCheck
                Kirigami.FormData.label: i18n("Thoughts:")
                text: i18n("Show rotating thoughts")
                enabled: enabledCheck.checked
            }
            QQC2.SpinBox {
                id: thoughtIntervalSpin
                Kirigami.FormData.label: i18n("New thought every:")
                from: 1
                to: 240
                enabled: enabledCheck.checked && thoughtsCheck.checked
                textFromValue: function(v) {
                    return i18n("%1 min", v)
                }
            }
            QQC2.SpinBox {
                id: snoozeSpin
                Kirigami.FormData.label: i18n("Snooze for:")
                from: 1
                to: 1440
                enabled: enabledCheck.checked
                textFromValue: function(v) {
                    return i18n("%1 min", v)
                }
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                type: Kirigami.MessageType.Information
                visible: true
                text: i18n("Notification delivery is opt-in and off by default. DJänk never replaces or mirrors the system notification daemon; when delivery is on, it only displays entries the separate djank-assistant helper wrote to its local inbox file. Without the helper, DJänk still shows thoughts and Booth events that arrive the same way.")
            }
            QQC2.CheckBox {
                id: notificationCheck
                Kirigami.FormData.label: i18n("Delivery:")
                text: i18n("Deliver helper notifications in the speech bubble")
                enabled: enabledCheck.checked
            }
            QQC2.CheckBox {
                id: boothCheck
                text: i18n("Show DJ Booth events")
                enabled: enabledCheck.checked
            }
            QQC2.TextField {
                id: helperPathField
                Kirigami.FormData.label: i18n("Helper program:")
                Layout.fillWidth: true
                enabled: enabledCheck.checked
                placeholderText:
                    i18n("Automatic (standard locations)")
            }
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                opacity: 0.8
                text: i18n("The helper path is only used to dismiss entries permanently. Leave it empty unless djank-assistant is installed somewhere unusual.")
            }
        }
    }
}
