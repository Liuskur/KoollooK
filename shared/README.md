# Shared Koollook components

`glass/` is QML module `org.koollook.glass` (`KoollookFrame`, `LiquidGlass`, `KoollookColors`, shaders).

`location/` is QML module `org.koollook.location` (`LocationSearch` via Open-Meteo geocoding).

`appearance/ConfigAppearance.qml` is the common Appearance settings page (Copy/Paste style, glass/solid, refraction, blur).

`scripts/sync-shared.sh` copies these into each plasmoid so Store packages stay self-contained:

- `contents/ui/org/koollook/glass/`
- `contents/ui/org/koollook/location/`
- `contents/ui/config/ConfigAppearance.qml`

Do not edit copies inside `plasmoids/`; edit here.

`plasma/` is QML module `org.koollook.plasma` (`PlasmaAdapter`: all
Plasma/Qt platform touchpoints + Plasma 6.8 interface notes).

`clock/CalendarPopup.qml` and `mask/MaskLabel.qml` are the reusable
calendar popup and KoollooK mask label (digital clock; other widgets
may adopt the mask).

`scripts/sync-shared.sh` also vendors those into
`com.koollook.digitalclock` (`contents/ui/org/koollook/plasma/`,
`contents/ui/CalendarPopup.qml`, `contents/ui/MaskLabel.qml`).

License: MIT (see `/LICENSE`).
