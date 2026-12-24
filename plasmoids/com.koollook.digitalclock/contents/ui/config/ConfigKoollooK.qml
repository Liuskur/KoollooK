// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// KoollooK mask configuration page of com.koollook.digitalclock;
// appears as the "KoollooK" category in its Configure dialog.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: root
    implicitWidth: Kirigami.Units.gridUnit * 28
    implicitHeight: Kirigami.Units.gridUnit * 24

    property alias cfg_koollookMaskEnabled: maskCheck.checked
    property alias cfg_koollookMaskText: maskTextField.text
    property alias cfg_koollookMaskFontFamily: maskFontFamily.text
    property alias cfg_koollookMaskFontSize: maskFontSize.value
    property alias cfg_koollookMaskColor: maskColorField.text
    property alias cfg_clockTextColor: clockColorField.text
    property alias cfg_gradientEnabled: gradientCheck.checked
    property alias cfg_gradientColor: gradientColorField.text
    property alias cfg_gradientAngle: gradientAngle.value
    property alias cfg_gradientOpacity: gradientOpacity.value
    property bool cfg_koollookMaskEnabledDefault: false
    property string cfg_koollookMaskTextDefault: "🥕"
    property string cfg_koollookMaskFontFamilyDefault: ""
    property int cfg_koollookMaskFontSizeDefault: 0
    property string cfg_koollookMaskColorDefault: ""
    property string cfg_clockTextColorDefault: "#e7bf7e"
    property bool cfg_gradientEnabledDefault: false
    property string cfg_gradientColorDefault: "#00d3b8"
    property int cfg_gradientAngleDefault: 90
    property int cfg_gradientOpacityDefault: 35

    QQC2.ScrollView {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        topPadding: Kirigami.Units.largeSpacing

        Kirigami.FormLayout {
            width: scroll.availableWidth

            QQC2.CheckBox {
                id: maskCheck
                Kirigami.FormData.label: i18n("KoollooK mask:")
                text: i18n("Hide the clock")
            }

            QQC2.TextField {
                id: maskTextField
                Kirigami.FormData.label: i18n("Show instead:")
                Layout.fillWidth: true
                placeholderText: i18n("Text to show instead of the clock")
            }

            QQC2.TextField {
                id: maskFontFamily
                Kirigami.FormData.label: i18n("Mask font family:")
                Layout.fillWidth: true
                placeholderText: Kirigami.Theme.defaultFont.family
            }

            QQC2.SpinBox {
                id: maskFontSize
                Kirigami.FormData.label: i18n("Mask font size:")
                from: 0; to: 96
                textFromValue: function(v) {
                    return v === 0
                        ? i18n("Automatic")
                        : v + " px"
                }
            }

            QQC2.TextField {
                id: clockColorField
                Kirigami.FormData.label: i18n("Clock text color:")
                Layout.fillWidth: true
                placeholderText: i18n("#e7bf7e elephant yellow; empty = theme")
            }

            QQC2.TextField {
                id: maskColorField
                Kirigami.FormData.label: i18n("Mask color:")
                Layout.fillWidth: true
                placeholderText: i18n("Empty = follow clock color")
            }

            QQC2.CheckBox {
                id: gradientCheck
                Kirigami.FormData.label: i18n("Gradient overlay:")
                text: i18n("Show gradient overlay")
            }

            QQC2.TextField {
                id: gradientColorField
                Kirigami.FormData.label: i18n("Gradient color:")
                Layout.fillWidth: true
                enabled: gradientCheck.checked
                placeholderText: "#00d3b8"
            }

            QQC2.SpinBox {
                id: gradientAngle
                Kirigami.FormData.label: i18n("Gradient angle:")
                from: 0; to: 360
                enabled: gradientCheck.checked
                textFromValue: function(v) { return v + "°" }
            }

            QQC2.SpinBox {
                id: gradientOpacity
                Kirigami.FormData.label: i18n("Gradient opacity:")
                from: 0; to: 100
                enabled: gradientCheck.checked
                textFromValue: function(v) { return v + " %" }
            }

            Rectangle {
                Kirigami.FormData.label: i18n("Preview:")
                Layout.fillWidth: false
                Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                Layout.maximumWidth: Kirigami.Units.gridUnit * 16
                implicitHeight: previewLabel.implicitHeight + Kirigami.Units.largeSpacing * 2
                color: Kirigami.Theme.backgroundColor
                border.color: Kirigami.Theme.disabledTextColor
                border.width: 1
                radius: Kirigami.Units.smallSpacing

                QQC2.Label {
                    id: previewLabel
                    anchors.centerIn: parent
                    width: parent.width - Kirigami.Units.largeSpacing * 2
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    font.italic: !maskCheck.checked || maskTextField.text === ""
                    font.family: maskCheck.checked && maskTextField.text !== "" && maskFontFamily.text !== "" ? maskFontFamily.text : Kirigami.Theme.defaultFont.family
                    font.pixelSize: maskCheck.checked && maskTextField.text !== "" && maskFontSize.value > 0 ? maskFontSize.value : Kirigami.Theme.defaultFont.pixelSize
                    color: maskColorField.text !== "" ? maskColorField.text : (clockColorField.text !== "" ? clockColorField.text : Kirigami.Theme.textColor)
                    opacity: (!maskCheck.checked || maskTextField.text === "") ? 0.7 : 1
                    text: {
                        if (!maskCheck.checked)
                            return i18n("The mask is off; the clock is shown normally.")
                        if (maskTextField.text === "")
                            return i18n("(blank — the clock area will be empty)")
                        return maskTextField.text
                    }
                }
            }

            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: i18n("When the mask is on, the panel clock is replaced by this text. You can also toggle it from the clock's right-click menu. An empty text leaves the clock area blank.")
            }
        }
    }
}
