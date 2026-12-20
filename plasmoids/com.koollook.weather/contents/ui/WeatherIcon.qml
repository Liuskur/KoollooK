// SPDX-License-Identifier: MIT
// Same icon names and full-color glyphs as Plasma Weather Report (Breeze weather-*).
//
// One coherent size scale, all multiples of Kirigami.Units.gridUnit (≈ the
// height of a line of body text), so icons stay balanced against the text
// next to them at any font/DPI setting instead of mixing icon-size tokens
// with ad-hoc multipliers:
//   compact (panel)  1.00 × gridUnit  ≈ one line of DemiBold text
//   daily rows       1.25 × gridUnit  ≈ one list row
//   hourly strip     1.50 × gridUnit  focal glyph above a temperature
//   hero             3.50 × gridUnit  ≈ the 2×gridUnit temperature plus
//                                     its condition / feels-like lines
// Call sites pick a step via `size`; the box is always square so the glyph
// can never be stretched by a layout (daily cells are wider than tall —
// there the icon is centred in a fill-width cell, see main.qml).
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Kirigami.Icon {
    id: root

    property string iconName: "weather-none-available"
    // Edge length of the square icon box, in pixels.
    property real size: Kirigami.Units.gridUnit * 1.5

    readonly property real _safeSize: isFinite(size) && size > 0
        ? size : Kirigami.Units.gridUnit

    // Only plain Breeze icon names reach the theme lookup. Anything else
    // (empty, a path/URL or junk from a data engine) would just produce
    // "icon not found" warning spam and a blank glyph.
    source: iconName && /^[a-z0-9][a-z0-9-]*$/.test(iconName)
        ? iconName : "weather-none-available"
    isMask: false
    // Draw at exactly the requested size instead of snapping the glyph to a
    // standard icon size that no longer matches its layout box. The weather
    // glyphs are vector/full-colour and scale cleanly.
    roundToIconSize: false

    // No explicit width/height: they follow the implicit size outside
    // layouts, and the Layout hints below inside them — either way the
    // box stays square instead of a layout writing one dimension only.
    implicitWidth: _safeSize
    implicitHeight: _safeSize
    // In a layout the box stays square at `size`; it must not be stretched
    // wider than tall (or squeezed) by fill/alignment.
    Layout.preferredWidth: _safeSize
    Layout.preferredHeight: _safeSize
    Layout.minimumWidth: _safeSize
    Layout.minimumHeight: _safeSize
    Layout.maximumWidth: _safeSize
    Layout.maximumHeight: _safeSize
    Layout.alignment: Qt.AlignCenter
}
