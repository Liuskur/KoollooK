// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: root
    spacing: Kirigami.Units.smallSpacing

    property string locationName: ""
    property real latitude: 0
    property real longitude: 0
    property bool showHeading: true

    property int _reqId: 0
    property var _xhr: null
    ListModel { id: suggestionsModel }

    // Don't let an in-flight reply touch ids of a destroyed component.
    Component.onDestruction: {
        _reqId++
        searchDebounce.stop()
        if (_xhr) {
            _xhr.onreadystatechange = null
            _xhr.ontimeout = null
            _xhr.onerror = null
            _xhr.abort()
            _xhr = null
        }
    }

    Timer {
        id: searchDebounce
        interval: 250
        repeat: false
        onTriggered: root._search(locationField.text)
    }

    function _search(query) {
        var q = (query || "").trim()
        if (q.length < 2) {
            suggestionsModel.clear()
            suggestionsPopup.close()
            return
        }
        var reqId = ++_reqId
        var lang = (Qt.locale().name || "en").split(/[_-]/)[0] || "en"
        var url = "https://geocoding-api.open-meteo.com/v1/search?name=" +
                  encodeURIComponent(q) + "&count=8&language=" + encodeURIComponent(lang) + "&format=json"
        var xhr = new XMLHttpRequest()
        root._xhr = xhr
        function fail() {
            if (reqId !== root._reqId) return
            suggestionsModel.clear()
            suggestionsPopup.close()
        }
        xhr.timeout = 8000
        xhr.ontimeout = fail
        xhr.onerror = fail
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            if (reqId !== root._reqId) return
            if (xhr.status !== 200) { fail(); return }
            try {
                var resp = JSON.parse(xhr.responseText)
                var results = (resp && Array.isArray(resp.results)) ? resp.results : []
                suggestionsModel.clear()
                for (var i = 0; i < Math.min(results.length, 8); i++) {
                    var r = results[i]
                    if (!r || typeof r.name !== "string" || r.name.length === 0)
                        continue
                    var lat = Number(r.latitude), lon = Number(r.longitude)
                    if (!isFinite(lat) || !isFinite(lon)
                            || lat < -90 || lat > 90 || lon < -180 || lon > 180)
                        continue
                    var parts = [r.name]
                    if (typeof r.admin1 === "string" && r.admin1.length > 0) parts.push(r.admin1)
                    if (typeof r.country === "string" && r.country.length > 0) parts.push(r.country)
                    suggestionsModel.append({
                        display: parts.join(", "),
                        name: r.name,
                        latitude: lat,
                        longitude: lon
                    })
                }
                if (suggestionsModel.count === 0) {
                    suggestionsPopup.close()
                    return
                }
                if (locationField.activeFocus)
                    suggestionsPopup.open()
            } catch (e) { fail() }
        }
        xhr.open("GET", url)
        xhr.send()
    }

    function applyPick(name, lat, lon, display) {
        var la = Number(lat), lo = Number(lon)
        if (!isFinite(la) || !isFinite(lo)) return
        locationName = typeof name === "string" ? name : ""
        latitude = Math.max(-90, Math.min(90, la))
        longitude = Math.max(-180, Math.min(180, lo))
        locationField.text = (typeof display === "string" && display.length > 0)
            ? display : locationName
        suggestionsPopup.close()
        // Return keyboard focus to the field the user was typing in,
        // so picking a suggestion does not strand focus in the popup.
        locationField.forceActiveFocus()
    }

    Label {
        visible: root.showHeading
        Layout.fillWidth: true
        text: i18n("Location")
        font.bold: true
    }

    TextField {
        id: locationField
        Layout.fillWidth: true
        text: root.locationName
        placeholderText: i18n("City name…")
        onTextEdited: {
            root.locationName = text
            searchDebounce.restart()
        }
        onActiveFocusChanged: {
            if (!activeFocus)
                suggestionsPopup.close()
        }
        Keys.onDownPressed: {
            if (suggestionsPopup.opened && suggestionsModel.count > 0)
                suggestionList.forceActiveFocus()
        }
    }

    Popup {
        id: suggestionsPopup
        parent: locationField
        y: locationField.height
        width: locationField.width
        padding: 0
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

        contentItem: ListView {
            id: suggestionList
            clip: true
            implicitHeight: Math.min(contentHeight, Kirigami.Units.gridUnit * 12)
            model: suggestionsModel
            delegate: ItemDelegate {
                width: suggestionList.width
                text: model.display
                onClicked: root.applyPick(model.name, model.latitude, model.longitude, model.display)
            }
        }
    }

    Kirigami.FormLayout {
        Layout.fillWidth: true
        Label {
            Kirigami.FormData.label: i18n("Latitude:")
            text: isFinite(root.latitude) ? Number(root.latitude).toFixed(5) : "—"
        }
        Label {
            Kirigami.FormData.label: i18n("Longitude:")
            text: isFinite(root.longitude) ? Number(root.longitude).toFixed(5) : "—"
        }
    }
}
