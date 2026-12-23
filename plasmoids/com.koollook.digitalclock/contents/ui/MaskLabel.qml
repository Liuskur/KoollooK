// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// KoollooK mask label: replacement text shown instead of a widget's
// real content. Own font family/size, independent of the widget font;
// empty family / 0 size = theme font (theme-susceptible).
// Reusable by any KoollooK widget: bind text/fontFamily/fontSize to
// its koollookMask* configuration keys.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

QQC2.Label {
    property string maskFontFamily: ""
    property int maskFontSize: 0
    color: Kirigami.Theme.textColor
    font.family: maskFontFamily !== "" ? maskFontFamily
                                       : Kirigami.Theme.defaultFont.family
    font.pixelSize: maskFontSize > 0 ? maskFontSize
                                     : Kirigami.Theme.defaultFont.pixelSize
    elide: Text.ElideRight
}
