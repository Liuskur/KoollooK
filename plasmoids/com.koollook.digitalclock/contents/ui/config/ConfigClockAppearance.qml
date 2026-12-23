// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// Stock Appearance page parity. Themed controls only.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: root
    implicitWidth: Kirigami.Units.gridUnit * 30
    implicitHeight: Kirigami.Units.gridUnit * 28

    property alias cfg_showDate: showDate.checked
    property alias cfg_dateLocation: dateLocation.currentIndex
    property alias cfg_showSecondsMode: secondsMode.currentIndex
    property alias cfg_showTimezoneMode: tzMode.currentIndex
    property alias cfg_displayTimezoneAs: tzAs.currentIndex
    property int cfg_use24hFormat
    property string cfg_dateFormat
    property alias cfg_customDateFormat: customFormat.text
    property alias cfg_textStyleMode: textMode.currentIndex
    property alias cfg_fontFamily: fontFamily.text
    property alias cfg_fontSize: fontSize.value
    property alias cfg_boldText: boldText.checked
    property alias cfg_italicText: italicText.checked
    property bool cfg_showDateDefault: true
    property int cfg_dateLocationDefault: 0
    property int cfg_showSecondsModeDefault: 1
    property int cfg_showTimezoneModeDefault: 0
    property int cfg_displayTimezoneAsDefault: 0
    property int cfg_use24hFormatDefault: 2
    property string cfg_dateFormatDefault: "shortDate"
    property string cfg_customDateFormatDefault: "yyyy-MM-dd"
    property int cfg_textStyleModeDefault: 0
    property string cfg_fontFamilyDefault: ""
    property int cfg_fontSizeDefault: 0
    property bool cfg_boldTextDefault: false
    property bool cfg_italicTextDefault: false

    QQC2.ScrollView {
        id: scroll
        anchors.fill: parent
        clip: true
        contentWidth: availableWidth
        topPadding: Kirigami.Units.largeSpacing
        Kirigami.FormLayout {
            width: scroll.availableWidth

            RowLayout {
                Kirigami.FormData.label:
                    i18n("Information:")
                QQC2.CheckBox {
                    id: showDate
                    text: i18n("Show date")
                }
                QQC2.ComboBox {
                    id: dateLocation
                    enabled: showDate.checked
                    model: [
                        i18n("Adaptive location"),
                        i18n("Beside time"),
                        i18n("Below time")
                    ]
                }
            }
            QQC2.ComboBox {
                id: secondsMode
                Kirigami.FormData.label:
                    i18n("Show seconds:")
                model: [
                    i18n("Never"),
                    i18n("Only in the tooltip"),
                    i18n("Always")
                ]
            }
            ColumnLayout {
                Kirigami.FormData.label:
                    i18n("Show time zone:")
                QQC2.ComboBox {
                    id: tzMode
                    model: [
                        i18n("Only when different from local time zone"),
                        i18n("Always")
                    ]
                }
            }
            QQC2.ComboBox {
                id: tzAs
                Kirigami.FormData.label:
                    i18n("Display time zone as:")
                model: [
                    i18n("Code"),
                    i18n("Name")
                ]
            }
            QQC2.ComboBox {
                id: timeDisplay
                Kirigami.FormData.label:
                    i18n("Time display:")
                model: [
                    i18n("12-hour"),
                    i18n("24-hour"),
                    i18n("Use region defaults")
                ]
                // Effective: anything but 0/1 means region defaults (2)
                // in main.qml; show that instead of a blank combo.
                currentIndex: root.cfg_use24hFormat === 0 ? 0
                    : root.cfg_use24hFormat === 1 ? 1 : 2
                onActivated: root.cfg_use24hFormat = currentIndex
            }
            RowLayout {
                Kirigami.FormData.label:
                    i18n("Date format:")
                QQC2.ComboBox {
                    id: dateFormatCombo
                    model: [
                        i18n("Short date"),
                        i18n("Long date"),
                        i18n("Custom")
                    ]
                    currentIndex: root.cfg_dateFormat === "longDate" ? 1
                        : root.cfg_dateFormat === "custom" ? 2 : 0
                    onActivated: root.cfg_dateFormat =
                        ["shortDate", "longDate", "custom"][currentIndex]
                }
                QQC2.Label {
                    text: Qt.formatDate(new Date(),
                        dateFormatCombo.currentIndex === 1
                            ? Qt.locale().dateFormat(Locale.LongFormat)
                            : dateFormatCombo.currentIndex === 2
                              ? customFormat.text
                              : Qt.locale().dateFormat(Locale.ShortFormat))
                }
            }
            QQC2.TextField {
                id: customFormat
                visible: dateFormatCombo.currentIndex === 2
                Kirigami.FormData.label:
                    i18n("Custom format:")
                placeholderText: "yyyy-MM-dd"
            }
            ColumnLayout {
                Kirigami.FormData.label:
                    i18n("Text display:")
                QQC2.ComboBox {
                    id: textMode
                    model: [
                        i18n("Automatic"),
                        i18n("Manual")
                    ]
                }
                QQC2.Label {
                    visible: textMode.currentIndex === 0
                    wrapMode: Text.Wrap
                    text: i18n("Text will follow the system font and expand to fill the available space.")
                }
            }
            QQC2.TextField {
                id: fontFamily
                visible: textMode.currentIndex === 1
                Kirigami.FormData.label:
                    i18n("Font family:")
                placeholderText: Kirigami.Theme.defaultFont.family
            }
            QQC2.SpinBox {
                id: fontSize
                visible: textMode.currentIndex === 1
                Kirigami.FormData.label:
                    i18n("Font size:")
                from: 0; to: 96
                textFromValue: function(v) {
                    return v === 0
                        ? i18n("Automatic")
                        : v + " px"
                }
            }
            QQC2.CheckBox {
                id: boldText
                Kirigami.FormData.label:
                    i18n("Text:")
                text: i18n("Bold")
            }
            QQC2.CheckBox {
                id: italicText
                text: i18n("Italic")
            }
        }
    }
}
