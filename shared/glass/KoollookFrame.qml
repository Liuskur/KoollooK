// SPDX-License-Identifier: MIT
import QtQuick
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami

// Shared frame: one place for styleMode (glass/solid/clear/plasma/chameleon/inverse/koollook).
Item {
    id: frame
    anchors.fill: parent

    // Config may be missing keys (old rc files) or hold out-of-range
    // values (hand-edited / pasted presets): fall back to schema
    // defaults and clamp to the config UI ranges instead of feeding
    // undefined/NaN into shader uniforms.
    function _num(v, fallback, lo, hi) {
        return (typeof v === "number" && isFinite(v))
            ? Math.max(lo, Math.min(hi, v)) : fallback
    }
    readonly property int styleMode: Math.round(_num(Plasmoid.configuration.styleMode, 0, 0, 6))
    readonly property bool hideFrame: Plasmoid.configuration.hideFrame === true
        || Plasmoid.configuration.hideFrame === 1

    KoollookColors {
        id: pal
        styleMode: frame.styleMode
        appearance: Math.round(frame._num(Plasmoid.configuration.appearance, 0, 0, 2))
    }
    readonly property alias colors: pal

    LiquidGlass {
        id: glass
        anchors.fill: parent
        visible: pal.usesBackdropShader && !pal.isClear
        radius: frame.hideFrame ? 0 : frame._num(Plasmoid.configuration.cornerRadius, 64, 0, 200)
        roundness: frame._num(Plasmoid.configuration.roundnessX10, 75, 20, 100) / 10
        refractThickness: (pal.isClear || frame.hideFrame) ? 0 : frame._num(Plasmoid.configuration.refractThickness, 35, 1, 80)
        refractIOR: frame._num(Plasmoid.configuration.refractIORx100, 170, 100, 400) / 100
        refractScale: (pal.isClear || frame.hideFrame) ? 0 : frame._num(Plasmoid.configuration.refractScale, 65, 0, 300)
        tint: pal.glassTint
        tintAlpha: pal.isClear ? 0 : (pal.isGlass ? frame._num(Plasmoid.configuration.tintAlphaPct, 22, 0, 100) / 100 : pal.glassTintAlpha)
        chromaStrength: pal.isClear || frame.hideFrame ? 0 : frame._num(Plasmoid.configuration.chromaStrengthPct, 28, 0, 100) / 100
        specStrength: (pal.showSpecular && !frame.hideFrame) ? frame._num(Plasmoid.configuration.specStrengthPct, 70, 0, 100) / 100 : 0
        specEnabled: pal.showSpecular && !frame.hideFrame
        blurRadius: pal.isClear ? 0 : frame._num(Plasmoid.configuration.blurRadiusPx, 2, 0, 100)
        realtimeRefraction: Plasmoid.configuration.realtimeRefraction === true
            || Plasmoid.configuration.realtimeRefraction === 1
        fallbackOpacity: pal.isClear || frame.hideFrame ? 0 : pal.glassFallbackOpacity
        solidMode: pal.isSolid
        solidColor: pal.solidBackground
        solidColorBottom: "transparent"
    }

    Rectangle {
        anchors.fill: parent
        visible: pal.isPlasma && !pal.isClear
        color: Kirigami.Theme.backgroundColor
        opacity: frame.hideFrame ? 0 : 0.82
        radius: frame.hideFrame ? 0 : Math.min(width, height) * 0.08
        border.width: frame.hideFrame || pal.isClear ? 0 : 1
        border.color: Kirigami.Theme.highlightColor
    }
}
