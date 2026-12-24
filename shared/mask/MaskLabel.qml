// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// KoollooK mask label: replacement text shown instead of a widget's
// real content. Own font family/size, independent of the widget font;
// empty family / 0 size = theme font (theme-susceptible).
// Empty maskColor = caller/clock color (theme foreground default).
// Reusable by any KoollooK widget: bind text/fontFamily/fontSize to
// its koollookMask* configuration keys.
import QtQuick
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kirigami as Kirigami

PlasmaComponents3.Label {
    property string maskFontFamily: ""
    property int maskFontSize: 0
    property string maskColor: ""
    color: maskColor !== "" ? maskColor : Kirigami.Theme.textColor
    font.family: maskFontFamily !== "" ? maskFontFamily
                                       : Kirigami.Theme.defaultFont.family
    font.pixelSize: maskFontSize > 0 ? maskFontSize
                                     : Kirigami.Units.gridUnit * 4
    fontSizeMode: maskFontSize > 0 ? Text.FixedSize : Text.Fit
    minimumPixelSize: Kirigami.Theme.smallFont.pixelSize
    elide: Text.ElideRight
}
