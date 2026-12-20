// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: root
    implicitWidth: Kirigami.Units.gridUnit * 28
    implicitHeight: Kirigami.Units.gridUnit * 20

    property alias cfg_sourceMode: sourceCombo.currentIndex
    property alias cfg_barCount: barsSpin.value
    property alias cfg_sensitivity: sensSpin.value
    property alias cfg_innerRadiusPct: innerSpin.value

    QQC2.ScrollView {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth

        Kirigami.FormLayout {
            width: scroll.availableWidth

            QQC2.ComboBox {
                id: sourceCombo
                Kirigami.FormData.label: i18n("Signal:")
                model: [i18n("Microphone"), i18n("Playback (speakers)")]
        }
        QQC2.SpinBox {
            id: barsSpin
            Kirigami.FormData.label: i18n("Bars:")
            from: 16; to: 96; stepSize: 4
        }
        QQC2.SpinBox {
            id: sensSpin
            Kirigami.FormData.label: i18n("Sensitivity:")
            from: 5; to: 100; stepSize: 5
        }
        QQC2.SpinBox {
            id: innerSpin
            Kirigami.FormData.label: i18n("Inner radius (%):")
            from: 10; to: 70; stepSize: 5
        }
        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.7
            text: i18n("Plasma 6 only. Playback uses the default sink monitor (PipeWire/Pulse). Microphone uses the default source.")
        }
        }
    }
}
