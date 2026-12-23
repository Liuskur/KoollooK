// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.plasmoid

ColumnLayout {
    id: root
    spacing: Kirigami.Units.smallSpacing

    property string source: ""
    property string locationName: ""
    property string provider: ""
    property string placeInfo: ""
    property real latitude: 0
    property real longitude: 0

    property var ionIds: ["bbcukmet", "noaa", "dwd", "wettercom", "envcan"]
    property var ionNames: ({
        "bbcukmet": "BBC Weather",
        "noaa": "NOAA",
        "dwd": "Deutscher Wetterdienst",
        "wettercom": "wetter.com",
        "envcan": "Environment Canada",
        "openmeteo": "Open-Meteo"
    })
    property var hits: []
    property int searchGen: 0
    property int pending: 0
    property bool userPicked: false
    property bool everSearched: false
    property bool _syncing: false
    property bool _alive: true
    property string _currentQuery: ""
    // Validate-source names still awaited for the current search, so a
    // duplicate/late DataSource update cannot decrement `pending` twice
    // or leak results from a previous query into this one.
    property var _awaiting: ({})
    readonly property bool searching: pending > 0
    readonly property bool hasSource: source.length > 0

    function providerLabel(id) {
        if (ionNames && ionNames[id])
            return ionNames[id]
        if (id === "bbcukmet")
            return "BBC Weather"
        if (id === "noaa")
            return "NOAA"
        if (id === "dwd")
            return "Deutscher Wetterdienst"
        if (id === "wettercom")
            return "wetter.com"
        if (id === "envcan")
            return "Environment Canada"
        if (id === "openmeteo")
            return "Open-Meteo"
        return id
    }

    function qualityOf(id) {
        if (id === "noaa" || id === "envcan")
            return 3
        if (id === "bbcukmet" || id === "openmeteo")
            return 2
        if (id === "dwd")
            return 1
        if (id === "wettercom")
            return -1
        return 1
    }

    function _clampCoord(value, lo, hi) {
        var n = Number(value)
        return isFinite(n) ? Math.max(lo, Math.min(hi, n)) : 0
    }

    function restoreSaved() {
        var c = Plasmoid.configuration
        source = typeof c.source === "string" ? c.source : ""
        locationName = typeof c.location === "string" ? c.location : ""
        provider = typeof c.provider === "string" ? c.provider : ""
        placeInfo = typeof c.placeInfo === "string" ? c.placeInfo : ""
        latitude = _clampCoord(c.latitude, -90, 90)
        longitude = _clampCoord(c.longitude, -180, 180)
        userPicked = false
    }

    function applyHit(h, fromUser) {
        if (!h)
            return
        if (fromUser)
            userPicked = true
        else if (userPicked)
            return
        source = typeof h.src === "string" ? h.src : ""
        provider = typeof h.provider === "string" ? h.provider : ""
        locationName = typeof h.display === "string" ? h.display : ""
        placeInfo = typeof h.placeInfo === "string" ? h.placeInfo : ""
        if (h.hasCoords && isFinite(Number(h.latitude)) && isFinite(Number(h.longitude))) {
            latitude = _clampCoord(h.latitude, -90, 90)
            longitude = _clampCoord(h.longitude, -180, 180)
        }
    }

    function parseValidate(sourceName, data) {
        var out = []
        if (!data || typeof data !== "object")
            return out
        var pid = String(sourceName).split("|")[0]
        var v = data["validate"]
        if (typeof v === "string" && v.indexOf("|") >= 0) {
            var p = v.split("|")
            if (p.length >= 2 && p[1] === "valid") {
                pid = p[0]
                var prefix = p[0] + "|weather|"
                var i = 2
                if (p[i] === "multiple" || p[i] === "single")
                    i++
                while (i < p.length) {
                    if (p[i] === "place" && i + 1 < p.length) {
                        var name = p[i + 1]
                        var extra = ""
                        var src = prefix + name
                        i += 2
                        if (i < p.length && p[i] === "extra" && i + 1 < p.length) {
                            extra = p[i + 1]
                            src = prefix + name + "|" + extra
                            i += 2
                        }
                        out.push({
                            display: name,
                            src: src,
                            provider: pid,
                            placeInfo: extra.length ? (name + "|" + extra) : name,
                            hasCoords: false,
                            latitude: 0,
                            longitude: 0,
                            quality: qualityOf(pid)
                        })
                    } else {
                        i++
                    }
                }
            }
            return out
        }
        var keys = Object.keys(data)
        var k
        for (k = 0; k < keys.length; k++) {
            var key = keys[k]
            if (key === "validate" || key === "engine")
                continue
            if (key.indexOf("|weather|") < 0)
                continue
            var terms = key.split("|")
            var val = data[key]
            var label = (typeof val === "string" && val.length) ? val : (terms.length > 2 ? terms[2] : key)
            out.push({
                display: label,
                src: key,
                provider: terms[0],
                placeInfo: terms.slice(2).join("|"),
                hasCoords: false,
                latitude: 0,
                longitude: 0,
                quality: qualityOf(terms[0])
            })
        }
        return out
    }

    function addHits(list) {
        if (!Array.isArray(list) || !list.length)
            return
        var i, j, h, dup
        var next = hits.slice()
        for (i = 0; i < list.length; i++) {
            h = list[i]
            if (!h || typeof h.src !== "string" || !h.src.length)
                continue
            if (typeof h.display !== "string")
                h.display = h.src
            if (!isFinite(Number(h.quality)))
                h.quality = 0
            dup = false
            for (j = 0; j < next.length; j++) {
                if (next[j].src === h.src) {
                    dup = true
                    break
                }
            }
            if (!dup)
                next.push(h)
        }
        next.sort(function (a, b) {
            if (b.quality !== a.quality)
                return b.quality - a.quality
            return String(a.display).localeCompare(String(b.display))
        })
        hits = next
        // Rebuilding the model drops the list selection; remember the
        // picked source so a late-arriving provider cannot visually
        // un-pick what the user already chose.
        var pickedSrc = userPicked ? source : ""
        _syncing = true
        resultsModel.clear()
        for (i = 0; i < next.length; i++)
            resultsModel.append(next[i])
        if (!userPicked && next.length) {
            applyHit(next[0], false)
            locationList.currentIndex = 0
        } else if (pickedSrc.length) {
            locationList.currentIndex = -1
            for (i = 0; i < next.length; i++) {
                if (next[i].src === pickedSrc) {
                    locationList.currentIndex = i
                    break
                }
            }
        }
        _syncing = false
    }

    function doneOne(gen) {
        if (gen !== searchGen)
            return
        if (pending > 0)
            pending -= 1
        if (pending <= 0)
            searchTimeout.stop()
    }

    function search(query) {
        var q = String(query || "").trim()
        // Invalidate any in-flight search first — including when the
        // query was just cleared, or its late results would repopulate
        // the emptied list.
        searchGen += 1
        _awaiting = {}
        _currentQuery = q
        userPicked = false
        hits = []
        _syncing = true
        resultsModel.clear()
        locationList.currentIndex = -1
        _syncing = false
        if (q.length < 2) {
            pending = 0
            valSrc.connectedSources = []
            searchTimeout.stop()
            if (everSearched)
                restoreSaved()
            return
        }
        everSearched = true
        var gen = searchGen
        var rawIds = (Array.isArray(ionIds) && ionIds.length)
            ? ionIds : ["bbcukmet", "noaa", "dwd", "wettercom", "envcan"]
        var ids = []
        var i
        for (i = 0; i < rawIds.length && ids.length < 12; i++) {
            // Ion ids come from the engine; only plain ids are safe to
            // embed in a source name, and Open-Meteo is searched below.
            if (typeof rawIds[i] === "string"
                    && /^[a-z0-9_-]+$/i.test(rawIds[i])
                    && rawIds[i] !== "openmeteo"
                    && ids.indexOf(rawIds[i]) < 0)
                ids.push(rawIds[i])
        }
        pending = ids.length + 1
        var srcs = []
        var awaiting = {}
        for (i = 0; i < ids.length; i++) {
            var srcName = ids[i] + "|validate|" + q
            srcs.push(srcName)
            awaiting[srcName] = true
        }
        _awaiting = awaiting
        valSrc.connectedSources = srcs
        searchOpenMeteo(q, gen)
        searchTimeout.restart()
    }

    function searchOpenMeteo(q, gen) {
        var xhr = new XMLHttpRequest()
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            if (gen !== root.searchGen)
                return
            var list = []
            try {
                if (xhr.status === 200 && xhr.responseText) {
                    var resp = JSON.parse(xhr.responseText)
                    var rs = (resp && Array.isArray(resp.results)) ? resp.results : []
                    var i, r, parts, display, src
                    for (i = 0; i < rs.length; i++) {
                        r = rs[i]
                        if (!r || typeof r.name !== "string" || !r.name.length
                                || !isFinite(Number(r.latitude))
                                || !isFinite(Number(r.longitude)))
                            continue
                        r.latitude = root._clampCoord(r.latitude, -90, 90)
                        r.longitude = root._clampCoord(r.longitude, -180, 180)
                        parts = [r.name]
                        if (r.admin1)
                            parts.push(r.admin1)
                        if (r.country)
                            parts.push(r.country)
                        display = parts.join(", ")
                        src = "openmeteo|weather|" + display + "|" + r.latitude + "," + r.longitude
                        list.push({
                            display: display,
                            src: src,
                            provider: "openmeteo",
                            placeInfo: display + "|" + r.latitude + "," + r.longitude,
                            hasCoords: true,
                            latitude: r.latitude,
                            longitude: r.longitude,
                            quality: qualityOf("openmeteo")
                        })
                    }
                }
            } catch (e) {
            }
            if (!root._alive)
                return
            root.addHits(list)
            root.doneOne(gen)
        }
        try {
            xhr.open("GET", "https://geocoding-api.open-meteo.com/v1/search?name="
                     + encodeURIComponent(q) + "&count=8&language=en&format=json")
            xhr.send()
        } catch (e) {
            if (gen === root.searchGen)
                root.doneOne(gen)
        }
    }

    Plasma5Support.DataSource {
        id: ionSrc
        engine: "weather"
        connectedSources: ["ions"]
        onNewData: function (sourceName, data) {
            if (sourceName !== "ions" || !data)
                return
            var keys = Object.keys(data)
            var ids = []
            var names = {
                "bbcukmet": "BBC Weather",
                "noaa": "NOAA",
                "dwd": "Deutscher Wetterdienst",
                "wettercom": "wetter.com",
                "envcan": "Environment Canada",
                "openmeteo": "Open-Meteo"
            }
            var k, info
            for (k = 0; k < keys.length; k++) {
                if (keys[k] === "engine" || data[keys[k]] === null
                        || data[keys[k]] === undefined)
                    continue
                info = String(data[keys[k]]).split("|")
                if (info.length > 1 && /^[a-z0-9_-]+$/i.test(info[1])) {
                    if (info[0].length)
                        names[info[1]] = info[0]
                    if (info[1] !== "openmeteo" && ids.indexOf(info[1]) < 0
                            && ids.length < 12)
                        ids.push(info[1])
                }
            }
            if (ids.length)
                root.ionIds = ids
            root.ionNames = names
        }
    }

    Plasma5Support.DataSource {
        id: valSrc
        engine: "weather"
        connectedSources: []
        onNewData: function (sourceName, data) {
            // Only the first answer per validate source of the *current*
            // query counts; repeats and stragglers from an older query
            // are dropped instead of polluting this search.
            if (!root._alive || !root._awaiting[sourceName])
                return
            var awaiting = root._awaiting
            delete awaiting[sourceName]
            root._awaiting = awaiting
            root.addHits(root.parseValidate(sourceName, data))
            root.doneOne(root.searchGen)
        }
    }

    ListModel { id: resultsModel }

    Timer {
        id: searchDelay
        interval: 500
        onTriggered: root.search(searchField.text)
    }

    Timer {
        id: searchTimeout
        interval: 8000
        onTriggered: {
            // Give up waiting, but keep _awaiting: a provider answering
            // just after the timeout may still add its hits (doneOne is
            // a no-op once pending reaches 0).
            root.pending = 0
        }
    }

    Kirigami.FormLayout {
        Layout.fillWidth: true
        Label {
            Kirigami.FormData.label: i18n("Location:")
            Layout.fillWidth: true
            elide: Text.ElideRight
            opacity: root.hasSource ? 1 : 0.75
            text: root.hasSource ? (root.locationName || root.placeInfo || root.source) : i18n("None selected")
            textFormat: Text.PlainText
        }
        Label {
            Kirigami.FormData.label: root.hasSource ? i18n("Provider:") : ""
            Layout.fillWidth: true
            elide: Text.ElideRight
            opacity: root.hasSource ? 1 : 0
            text: root.hasSource ? root.providerLabel(root.provider) : ""
            textFormat: Text.PlainText
        }
    }

    Kirigami.SearchField {
        id: searchField
        Layout.fillWidth: true
        focus: true
        placeholderText: root.hasSource ? i18n("Enter new location") : i18n("Enter location")
        onTextChanged: searchDelay.restart()
        Keys.onUpPressed: function (event) {
            if (locationList.currentIndex > 0)
                locationList.currentIndex--
            event.accepted = true
        }
        Keys.onDownPressed: function (event) {
            if (locationList.currentIndex < locationList.count - 1)
                locationList.currentIndex++
            event.accepted = true
        }
    }

    ListView {
        id: locationList
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: Kirigami.Units.gridUnit * 10
        clip: true
        model: resultsModel
        keyNavigationEnabled: true
        onCurrentIndexChanged: {
            if (root._syncing || currentIndex < 0 || currentIndex >= count)
                return
            root.applyHit(resultsModel.get(currentIndex), true)
        }
        delegate: ItemDelegate {
            width: ListView.view ? ListView.view.width : 0
            text: i18nc("A weather station location and the weather service it comes from",
                        "%1 (%2)", model.display || "", root.providerLabel(model.provider || ""))
            highlighted: ListView.isCurrentItem
            onClicked: {
                if (index < 0 || index >= resultsModel.count)
                    return
                locationList.currentIndex = index
                root.applyHit(resultsModel.get(index), true)
                // Mouse pick must not strand keyboard focus in the
                // list; the search field is where typing continues.
                searchField.forceActiveFocus()
            }
        }

        Kirigami.PlaceholderMessage {
            anchors.centerIn: parent
            width: Math.max(0, parent.width - Kirigami.Units.largeSpacing * 4)
            visible: locationList.count === 0 && !root.searching
            text: {
                if (searchField.text.trim().length >= 2)
                    return i18n("No weather stations found for '%1'", searchField.text)
                if (root.hasSource)
                    return i18n("Search for a weather station to change your location")
                return i18n("Search for a weather station to set your location")
            }
        }

        BusyIndicator {
            anchors.centerIn: parent
            running: locationList.count === 0 && root.searching
            visible: running
        }
    }

    Component.onCompleted: searchField.forceActiveFocus()
    Component.onDestruction: {
        _alive = false
        searchGen += 1
        _awaiting = {}
        searchDelay.stop()
        searchTimeout.stop()
        valSrc.connectedSources = []
    }
}
