// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// PlasmaAdapter — the ONLY place KoollooK widgets touch Plasma/Qt
// platform interfaces that change between Plasma releases: Intl
// time-zone conversion, locale (KDE regional) formatting, zone names.
// Widgets call these plain functions; when Plasma/Qt changes an
// interface, fix it here and every widget keeps working.
// Interface notes: shared/plasma/README.md (Plasma 6.8 verified).
import QtQuick

QtObject {
    function systemZone() {
        try {
            var z = Intl.DateTimeFormat().resolvedOptions().timeZone
            if (z) return z
        } catch (e) {}
        return "Local"
    }
    function zonedParts(date, tz) {
        try {
            var parts = new Intl.DateTimeFormat("en-GB", {
                timeZone: tz, hourCycle: "h23", year: "numeric",
                month: "2-digit", day: "2-digit", hour: "2-digit",
                minute: "2-digit", second: "2-digit"
            }).formatToParts(date)
            var o = {}
            for (var i = 0; i < parts.length; i++)
                o[parts[i].type] = parseInt(parts[i].value)
            return o
        } catch (e) { return null }
    }
    // Wall-clock Date in tz, as a local Date with the same fields.
    function zonedDate(date, tz) {
        if (tz === systemZone() || tz === "Local") return date
        var p = zonedParts(date, tz)
        if (!p) return date
        return new Date(p.year, p.month - 1, p.day, p.hour, p.minute, p.second)
    }
    function zonePart(date, tz, style) {
        try {
            var parts = new Intl.DateTimeFormat(Qt.locale().name, {
                timeZone: tz, timeZoneName: style
            }).formatToParts(date)
            for (var i = 0; i < parts.length; i++)
                if (parts[i].type === "timeZoneName") return parts[i].value
        } catch (e) {}
        return tz
    }
    // Hover text follows locale settings (KDE regional formats via
    // Qt.locale), not panel 12/24h overrides or hardcoded patterns.
    function localeTimeText(date, tz, withSeconds, showZone) {
        try {
            var opts = { timeZone: tz, hour: "numeric", minute: "2-digit" }
            if (withSeconds) opts.second = "2-digit"
            if (showZone) opts.timeZoneName = "long"
            return new Intl.DateTimeFormat(Qt.locale().name, opts).format(date)
        } catch (e) {
            return Qt.formatTime(zonedDate(date, tz),
                Qt.locale().timeFormat(withSeconds
                    ? Locale.LongFormat : Locale.ShortFormat))
        }
    }
    function localeDateText(date, tz) {
        try {
            return new Intl.DateTimeFormat(Qt.locale().name, {
                timeZone: tz, dateStyle: "full"
            }).format(date)
        } catch (e) {
            return Qt.formatDate(zonedDate(date, tz),
                Qt.locale().dateFormat(Locale.LongFormat))
        }
    }
}
