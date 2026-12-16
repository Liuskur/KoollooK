// SPDX-License-Identifier: MIT
// BBC Weather (same ion as Plasma Weather Report). Optional: NOAA, DWD, wetter.com, EnvCan, Open-Meteo.
import QtQuick
import org.kde.plasma.plasma5support as Plasma5Support

QtObject {
    id: root

    property string source: "bbcukmet|weather|Tallinn, Estonia, EE|588409"
    property real latitude: 59.43696
    property real longitude: 24.75353
    property int temperatureUnit: 0
    property bool loading: false
    property string error: ""
    property bool hasData: false
    property real temperature: 0
    property real feelsLike: 0
    property real humidity: 0
    property real pressure: 0
    property real windSpeed: 0
    property int windDir: 0
    property string windDirText: ""
    property int weatherCode: 0
    property bool isNight: false
    property string conditionText: ""
    property string iconName: "weather-none-available"
    property string credit: ""
    property var daily: []
    property var hourly: []
    property var todaySlots: []
    readonly property var slotHours: [6, 9, 12, 15, 18, 21]
    property int _reqId: 0
    property int _pendingReq: 0
    property var _xhr: null
    property bool _alive: true

    // --- small sanitising helpers: everything arriving from config, a
    // data engine or the network is untrusted shape-wise. NaN/Infinity
    // must never reach a layout or a Math.round() in the UI.
    function _num(value, fallback) {
        if (value === undefined || value === null || value === "")
            return fallback
        var n = typeof value === "number" ? value : parseFloat(value)
        return isFinite(n) ? n : fallback
    }
    function _clamp(value, lo, hi) {
        return Math.max(lo, Math.min(hi, value))
    }
    function _str(value) {
        return typeof value === "string" ? value : ""
    }
    function _arr(value) {
        return Array.isArray(value) ? value : []
    }

    // A failed refresh must always clear `loading` (it used to stay true
    // forever when stale data was on screen), but must not paint an error
    // banner over that stale data either.
    function _fetchFailed(message) {
        loading = false
        error = hasData ? "" : message
    }

    function _cancelPending() {
        _reqId++
        _pendingReq = 0
        if (_xhr) {
            try { _xhr.abort() } catch (e) {}
            _xhr = null
        }
        if (watchdog)
            watchdog.stop()
    }

    function _beginRequest() {
        // Supersede any in-flight request: bump the id first so the old
        // callback (fired by abort()) is recognised as stale.
        var reqId = ++_reqId
        _pendingReq = reqId
        if (_xhr) {
            try { _xhr.abort() } catch (e) {}
            _xhr = null
        }
        if (watchdog)
            watchdog.restart()
        return reqId
    }

    // Returns false for stale callbacks / after destruction.
    function _endRequest(reqId) {
        if (!_alive || reqId !== _reqId)
            return false
        _pendingReq = 0
        _xhr = null
        if (watchdog)
            watchdog.stop()
        return true
    }

    function _isOm() {
        return source === "openmeteo" || source.indexOf("openmeteo|") === 0
    }

    function _isBbc() {
        return source.indexOf("bbcukmet|") === 0
    }

    property var engine: Plasma5Support.DataSource {
        engine: "weather"
        interval: 30 * 60 * 1000
        connectedSources: {
            if (root._isOm() || root._isBbc())
                return []
            return root.source.length ? [root.source] : []
        }
        onNewData: function (sourceName, data) {
            if (!root._alive || sourceName !== root.source
                    || !data || typeof data !== "object")
                return
            root._applyEngine(data)
        }
    }

    property var fallbackTimer: Timer {
        interval: 4000
        repeat: false
        onTriggered: {
            if (!root._alive || root.hasData)
                return
            if (root._isBbc())
                root._fetchBbc()
            else
                root._fetchFailed(i18n("Could not load forecast"))
        }
    }

    // QML XMLHttpRequest has no reliable timeout; without this a hung
    // connection left `loading` true (and the old request able to land
    // on top of a newer one) indefinitely.
    property var watchdog: Timer {
        interval: 20000
        repeat: false
        onTriggered: {
            if (!root._alive || root._pendingReq === 0)
                return
            root._cancelPending()
            root._fetchFailed(i18n("Could not load forecast"))
        }
    }

    function refresh() {
        if (!_alive)
            return
        _cancelPending()
        if (fallbackTimer)
            fallbackTimer.stop()
        loading = true
        error = ""
        if (_isOm()) {
            _fetchOpenMeteo()
            return
        }
        if (!source.length) {
            error = i18n("Pick a weather station")
            loading = false
            return
        }
        if (_isBbc()) {
            _fetchBbc()
            return
        }
        try {
            engine.disconnectSource(source)
            engine.removeSource(source)
            engine.connectSource(source)
        } catch (e) {
        }
        if (fallbackTimer)
            fallbackTimer.restart()
    }

    function formatTemp(celsius) {
        if (celsius === undefined || celsius === null || celsius === "")
            return "—"
        var n = Number(celsius)
        if (!isFinite(n))
            return "—"
        var v = temperatureUnit === 1 ? (n * 9 / 5 + 32) : n
        return Math.round(v) + "°"
    }

    function formatHour(hour) {
        hour = ((Math.round(_num(hour, 0)) % 24) + 24) % 24
        var loc = Qt.locale()
        var d = new Date(2000, 0, 1, hour, 0, 0)
        var fmt = loc.timeFormat(Locale.ShortFormat)
        var i, c, twelve
        twelve = false
        for (i = 0; i < fmt.length; i++) {
            c = fmt.charAt(i)
            if (c === "a" || c === "A" || c === "p" || c === "P")
                twelve = true
        }
        if (!twelve)
            return loc.toString(d, "HH")
        return loc.toString(d, "h ap")
    }

    function windArrow() {
        var dirs = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
        // Only a real compass point may become an SVG element id; anything
        // else from an engine would spam "element not found" warnings.
        if (dirs.indexOf(windDirText) >= 0)
            return windDirText
        var idx = Math.round(_num(windDir, 0) / 22.5) % 16
        return dirs[(idx + 16) % 16]
    }

    function _dayName(dt) {
        var names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        var i = dt && !isNaN(dt.getTime()) ? dt.getDay() : 0
        return names[i]
    }

    function _hourIsNight(hh) {
        return hh < 6 || hh >= 21
    }

    function _slotMatch(hh) {
        var si
        for (si = 0; si < slotHours.length; si++) {
            if (slotHours[si] === hh)
                return true
        }
        return false
    }

    function _pad2(n) {
        n = Math.round(_num(n, 0))
        return (n >= 0 && n < 10 ? "0" : "") + n
    }

    function _ymdFromDate(dt) {
        if (!dt || isNaN(dt.getTime()))
            return ""
        return dt.getFullYear() + "-" + _pad2(dt.getMonth() + 1) + "-" + _pad2(dt.getDate())
    }

    function _todayYmd() {
        return _ymdFromDate(new Date())
    }

    function _shiftYmd(ymd, days) {
        var p = String(ymd || "").split("-")
        if (p.length < 3)
            return ymd
        var y = parseInt(p[0], 10)
        var m = parseInt(p[1], 10)
        var d = parseInt(p[2], 10)
        if (!isFinite(y) || !isFinite(m) || !isFinite(d))
            return ymd
        var dt = new Date(y, m - 1, d + Math.round(_num(days, 0)))
        var out = _ymdFromDate(dt)
        return out.length ? out : ymd
    }

    function _bbcDay(forecasts, ymd) {
        var out = { sum: ({}), reports: [] }
        forecasts = _arr(forecasts)
        var d, entry, srep, rep, r, hh, dest
        for (d = 0; d < forecasts.length; d++) {
            entry = forecasts[d]
            if (!entry || typeof entry !== "object")
                continue
            srep = (entry.summary && typeof entry.summary.report === "object" && entry.summary.report)
                ? entry.summary.report : {}
            if (srep.localDate === ymd) {
                if (srep.maxTempC !== null && srep.maxTempC !== undefined)
                    out.sum = srep
                else if (!out.sum.localDate)
                    out.sum = srep
            }
            rep = (entry.detailed) ? _arr(entry.detailed.reports) : []
            for (r = 0; r < rep.length; r++) {
                if (!rep[r] || typeof rep[r] !== "object")
                    continue
                hh = parseInt(String(rep[r].timeslot || "99").split(":")[0], 10)
                dest = srep.localDate || ""
                if (hh < 6)
                    dest = _shiftYmd(dest, 1)
                if (dest === ymd)
                    out.reports.push(rep[r])
            }
        }
        return out
    }

    function _bbcSlotsFromReports(reports, fallbackType, onlyPresent) {
        var byHour = ({})
        reports = _arr(reports)
        var r, ts, hh
        for (r = 0; r < reports.length; r++) {
            if (!reports[r] || typeof reports[r] !== "object")
                continue
            ts = String(reports[r].timeslot || "")
            hh = parseInt(ts.split(":")[0], 10)
            if (hh >= 0 && hh <= 23)
                byHour[hh] = reports[r]
        }
        var slots = []
        var s, hour, hit
        for (s = 0; s < slotHours.length; s++) {
            hour = slotHours[s]
            hit = byHour[hour] || byHour[hour + 1] || byHour[hour - 1]
            if (onlyPresent && !hit)
                continue
            slots.push({
                hour: hour,
                label: formatHour(hour),
                icon: hit ? _bbcIcon(hit.weatherType, _hourIsNight(hour)) : "weather-none-available",
                temp: hit ? formatTemp(hit.temperatureC) : "—"
            })
        }
        return slots
    }

    function _nextSixSlots() {
        var h = new Date().getHours()
        var start = Math.ceil(h / 3) * 3
        var ymd = _todayYmd()
        if (start >= 24) {
            start = 0
            ymd = _shiftYmd(ymd, 1)
        }
        var out = []
        var i, hour
        hour = start
        for (i = 0; i < 6; i++) {
            out.push({ hour: hour, ymd: ymd })
            hour += 3
            if (hour >= 24) {
                hour = 0
                ymd = _shiftYmd(ymd, 1)
            }
        }
        return out
    }

    function _bbcHourlyNext(forecasts) {
        var steps = _nextSixSlots()
        var hours = []
        var i, step, pack, byHour, r, ts, hh, hit
        for (i = 0; i < steps.length; i++) {
            step = steps[i]
            pack = _bbcDay(forecasts, step.ymd)
            byHour = ({})
            for (r = 0; r < pack.reports.length; r++) {
                ts = String(pack.reports[r].timeslot || "")
                hh = parseInt(ts.split(":")[0], 10)
                if (hh >= 0 && hh <= 23)
                    byHour[hh] = pack.reports[r]
            }
            hit = byHour[step.hour] || byHour[step.hour + 1] || byHour[step.hour - 1]
            hours.push({
                hour: step.hour,
                label: formatHour(step.hour),
                icon: hit ? _bbcIcon(hit.weatherType, _hourIsNight(step.hour)) : "weather-none-available",
                temp: hit ? formatTemp(hit.temperatureC) : "—"
            })
        }
        return hours
    }

    function _omHourlyNext(byKey) {
        if (!byKey || typeof byKey !== "object")
            byKey = {}
        var steps = _nextSixSlots()
        var hours = []
        var i, step, hit
        for (i = 0; i < steps.length; i++) {
            step = steps[i]
            hit = byKey[step.ymd + "-" + step.hour]
            hours.push({
                hour: step.hour,
                label: formatHour(step.hour),
                icon: hit ? hit.icon : "weather-none-available",
                temp: hit ? hit.temp : "—"
            })
        }
        return hours
    }

    function _toC(value, unit) {
        if (value === undefined || value === null || value === "")
            return 0
        var n = parseFloat(value)
        if (!isFinite(n))
            return 0
        if (unit === 6002)
            return (n - 32) * 5 / 9
        if (unit === 6000)
            return n - 273.15
        return n
    }

    function _icon(code, night) {
        if (code === 0) return night ? "weather-clear-night" : "weather-clear"
        if (code === 1) return night ? "weather-few-clouds-night" : "weather-few-clouds"
        if (code === 2) return night ? "weather-clouds-night" : "weather-clouds"
        if (code === 3) return night ? "weather-clouds-night" : "weather-clouds"
        if (code === 45 || code === 48) return "weather-fog"
        if (code >= 51 && code <= 57) return night ? "weather-showers-scattered-night" : "weather-showers-scattered"
        if (code === 66 || code === 67) return "weather-freezing-rain"
        if (code >= 61 && code <= 65) return night ? "weather-showers-night" : "weather-showers"
        if (code >= 71 && code <= 77) return "weather-snow-scattered"
        if (code >= 80 && code <= 82) return night ? "weather-showers-night" : "weather-showers"
        if (code === 85 || code === 86) return "weather-snow"
        if (code >= 95 && code <= 99) return night ? "weather-storm-night" : "weather-storm"
        return "weather-none-available"
    }

    function _condition(code) {
        if (code === 0) return i18n("Clear")
        if (code === 1) return i18n("Mainly clear")
        if (code === 2) return i18n("Partly cloudy")
        if (code === 3) return i18n("Overcast")
        if (code === 45 || code === 48) return i18n("Fog")
        if (code >= 51 && code <= 57) return i18n("Drizzle")
        if (code >= 61 && code <= 67) return i18n("Rain")
        if (code >= 71 && code <= 77) return i18n("Snow")
        if (code >= 80 && code <= 82) return i18n("Showers")
        if (code >= 85 && code <= 86) return i18n("Snow showers")
        if (code >= 95) return i18n("Thunderstorm")
        return i18n("Unknown")
    }

    function _applyEngine(d) {
        if (!d || typeof d !== "object")
            return
        var unit = d["Temperature Unit"]
        if (d["Temperature"] === undefined && d["Current Conditions"] === undefined
                && d["Short Forecast Day 0"] === undefined)
            return
        temperature = _toC(d["Temperature"], unit)
        var feelRaw = d["Windchill"] !== undefined ? d["Windchill"] : d["Heat Index"]
        feelsLike = (feelRaw !== undefined && feelRaw !== ""
                     && isFinite(parseFloat(feelRaw)))
            ? _toC(feelRaw, unit) : temperature
        humidity = _clamp(_num(d["Humidity"], 0), 0, 100)
        pressure = Math.max(0, _num(d["Pressure"], 0))
        windSpeed = Math.max(0, _num(d["Wind Speed"], 0))
        windDirText = _str(d["Wind Direction"])
        conditionText = _str(d["Current Conditions"])
        iconName = _str(d["Condition Icon"]) || "weather-none-available"
        credit = _str(d["Credit"])
        var days = []
        // Cap the day count: a bogus huge value with no forecast keys
        // would otherwise spin this loop for a very long time.
        var n = parseInt(d["Total Weather Days"] || "7", 10)
        n = isFinite(n) ? _clamp(n, 0, 14) : 7
        var i
        for (i = 1; i < n && days.length < 7; i++) {
            var raw = d["Short Forecast Day " + i]
            if (!raw)
                continue
            var t = ("" + raw).split("|")
            var icon = t.length > 1 ? t[1] : "weather-none-available"
            days.push({
                name: t[0] || "",
                icon: icon,
                high: t.length > 3 ? formatTemp(_toC(t[3], unit)) : "—",
                low: t.length > 4 ? formatTemp(_toC(t[4], unit)) : "—",
                slots: [{ hour: 12, label: formatHour(12), icon: icon, temp: t.length > 3 ? formatTemp(_toC(t[3], unit)) : "—" }]
            })
        }
        if (days.length)
            daily = days
        if (conditionText.length || days.length) {
            hasData = true
            loading = false
            error = ""
        }
    }

    function _bbcIcon(type, night) {
        var n = parseInt(type, 10)
        var dark = night === true
        if (n === 0 || n === 1) return dark ? "weather-clear-night" : "weather-clear"
        if (n === 2 || n === 3) return dark ? "weather-few-clouds-night" : "weather-few-clouds"
        if (n >= 4 && n <= 8) return dark ? "weather-clouds-night" : "weather-clouds"
        if (n === 9 || n === 10) return dark ? "weather-showers-scattered-night" : "weather-showers-scattered"
        if (n >= 11 && n <= 18) return dark ? "weather-showers-night" : "weather-showers"
        if (n >= 19 && n <= 22) return "weather-snow"
        if (n >= 23 && n <= 30) return dark ? "weather-storm-night" : "weather-storm"
        return "weather-none-available"
    }

    function _fetchBbc() {
        var parts = String(source || "").split("|")
        var id = parts[parts.length - 1]
        if (!id || !/^[0-9]+$/.test(id)) {
            _fetchFailed(i18n("Pick a weather station"))
            return
        }
        var reqId = _beginRequest()
        var xhr = new XMLHttpRequest()
        _xhr = xhr
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            if (!root._endRequest(reqId))
                return
            if (xhr.status !== 200) {
                root._fetchFailed(i18n("Could not load forecast"))
                return
            }
            try {
                var txt = xhr.responseText
                if (!txt || !txt.length || root._applyBbc(JSON.parse(txt)) === false)
                    root._fetchFailed(i18n("Could not load forecast"))
            } catch (e) {
                // Partial data from elsewhere still counts as data.
                if (root.conditionText.length)
                    root.hasData = true
                root._fetchFailed(i18n("Could not read forecast"))
            }
        }
        try {
            xhr.open("GET", "https://weather-broker-cdn.api.bbci.co.uk/en/forecast/aggregated/" + id)
            xhr.send()
        } catch (e) {
            if (_endRequest(reqId))
                _fetchFailed(i18n("Could not load forecast"))
        }
    }

    function _applyBbc(j) {
        if (!j || typeof j !== "object")
            return false
        var forecasts = _arr(j.forecasts)
        if (!forecasts.length || !forecasts[0] || typeof forecasts[0] !== "object")
            return false
        isNight = !!j.isNight
        var today = forecasts[0]
        var sum = (today.summary && typeof today.summary.report === "object" && today.summary.report)
            ? today.summary.report : {}
        var reports = (today.detailed) ? _arr(today.detailed.reports) : []
        var nowR = (reports.length && reports[0] && typeof reports[0] === "object")
            ? reports[0] : sum
        var tC = nowR.temperatureC
        if (tC === null || tC === undefined)
            tC = sum.maxTempC
        temperature = _num(tC, 0)
        feelsLike = _num(nowR.feelsLikeTemperatureC, temperature)
        humidity = _clamp(_num(nowR.humidity, 0), 0, 100)
        pressure = Math.max(0, _num(nowR.pressure, 0))
        var kph = Math.max(0, _num(nowR.windSpeedKph, _num(sum.windSpeedKph, 0)))
        windSpeed = kph / 3.6
        windDirText = _str(nowR.windDirectionAbbreviation) || _str(sum.windDirectionAbbreviation)
        conditionText = _str(nowR.enhancedWeatherDescription) || _str(nowR.weatherTypeText)
            || _str(sum.enhancedWeatherDescription) || _str(sum.weatherTypeText)
        iconName = _bbcIcon(nowR.weatherType !== undefined ? nowR.weatherType : sum.weatherType, isNight)
        credit = "BBC Weather"
        var todayYmd = _todayYmd()
        hourly = _bbcHourlyNext(forecasts)
        todaySlots = hourly
        var days = []
        var k, ymd, pack, dt, hi, lo
        for (k = 1; k <= 7; k++) {
            ymd = _shiftYmd(todayYmd, k)
            pack = _bbcDay(forecasts, ymd)
            dt = new Date(ymd + "T12:00:00")
            hi = pack.sum.maxTempC
            if (hi === null || hi === undefined)
                hi = pack.sum.mostLikelyHighTemperatureC
            lo = pack.sum.minTempC
            if (lo === null || lo === undefined)
                lo = pack.sum.mostLikelyLowTemperatureC
            days.push({
                name: _dayName(dt),
                ymd: ymd,
                icon: _bbcIcon(pack.sum.weatherType, false),
                high: formatTemp(hi),
                low: formatTemp(lo),
                slots: _bbcSlotsFromReports(pack.reports, pack.sum.weatherType)
            })
        }
        daily = days
        hasData = true
        loading = false
        error = ""
        return true
    }

    function _omCoords() {
        // Config is user-editable; clamp on read and fall back to the
        // defaults for NaN rather than querying latitude=NaN.
        var lat = _clamp(_num(latitude, 59.43696), -90, 90)
        var lon = _clamp(_num(longitude, 24.75353), -180, 180)
        var parts = String(source || "").split("|")
        if (parts.length >= 4 && parts[0] === "openmeteo") {
            var ll = parts[parts.length - 1].split(",")
            if (ll.length === 2) {
                var a = Number(ll[0])
                var b = Number(ll[1])
                if (isFinite(a) && isFinite(b)) {
                    lat = _clamp(a, -90, 90)
                    lon = _clamp(b, -180, 180)
                }
            }
        }
        return { lat: lat, lon: lon }
    }

    function _fetchOpenMeteo() {
        var reqId = _beginRequest()
        var xhr = new XMLHttpRequest()
        _xhr = xhr
        var c = _omCoords()
        var url = "https://api.open-meteo.com/v1/forecast"
            + "?latitude=" + c.lat
            + "&longitude=" + c.lon
            + "&current=temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,pressure_msl,wind_speed_10m,wind_direction_10m,is_day"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_sum"
            + "&hourly=temperature_2m,weather_code,is_day"
            // wind_speed_unit=ms: the API default is km/h, the UI shows m/s
            + "&forecast_days=8&timezone=auto&wind_speed_unit=ms"
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE)
                return
            if (!root._endRequest(reqId))
                return
            if (xhr.status !== 200) {
                root._fetchFailed(i18n("Could not load forecast"))
                return
            }
            try {
                if (root._applyOm(JSON.parse(xhr.responseText)) === false)
                    root._fetchFailed(i18n("Could not load forecast"))
            } catch (e) {
                root._fetchFailed(i18n("Could not read forecast"))
            }
        }
        try {
            xhr.open("GET", url)
            xhr.send()
        } catch (e) {
            if (_endRequest(reqId))
                _fetchFailed(i18n("Could not load forecast"))
        }
    }

    function _omSlots(ymd, byKey) {
        if (!byKey || typeof byKey !== "object")
            byKey = {}
        var slots = []
        var s, hour, hit
        for (s = 0; s < slotHours.length; s++) {
            hour = slotHours[s]
            hit = byKey[ymd + "-" + hour]
            slots.push({
                hour: hour,
                label: formatHour(hour),
                icon: hit ? hit.icon : "weather-none-available",
                temp: hit ? hit.temp : "—"
            })
        }
        return slots
    }

    function _applyOm(resp) {
        if (!resp || typeof resp !== "object"
                || !resp.current || typeof resp.current !== "object")
            return false
        var cur = resp.current
        temperature = _num(cur.temperature_2m, 0)
        feelsLike = _num(cur.apparent_temperature, temperature)
        humidity = _clamp(_num(cur.relative_humidity_2m, 0), 0, 100)
        pressure = Math.max(0, _num(cur.pressure_msl, 0))
        windSpeed = Math.max(0, _num(cur.wind_speed_10m, 0))
        windDir = ((Math.round(_num(cur.wind_direction_10m, 0)) % 360) + 360) % 360
        windDirText = ""
        weatherCode = Math.round(_num(cur.weather_code, 0))
        isNight = cur.is_day === 0
        conditionText = _condition(weatherCode)
        iconName = _icon(weatherCode, isNight)
        credit = "Open-Meteo"
        var dly = (resp.daily && typeof resp.daily === "object") ? resp.daily : {}
        var times = _arr(dly.time)
        var dailyCode = _arr(dly.weather_code)
        var dailyMax = _arr(dly.temperature_2m_max)
        var dailyMin = _arr(dly.temperature_2m_min)
        var h = (resp.hourly && typeof resp.hourly === "object") ? resp.hourly : {}
        var ht = _arr(h.time)
        var hTemp = _arr(h.temperature_2m)
        var hCode = _arr(h.weather_code)
        var hIsDay = _arr(h.is_day)
        var byKey = ({})
        var j, hd, key
        // Parallel arrays may be short/mismatched; cap the scan as well.
        for (j = 0; j < ht.length && j < 24 * 16; j++) {
            hd = new Date(ht[j])
            if (isNaN(hd.getTime()))
                continue
            key = hd.getFullYear() + "-" + ("0" + (hd.getMonth() + 1)).slice(-2)
                + "-" + ("0" + hd.getDate()).slice(-2) + "-" + hd.getHours()
            byKey[key] = {
                icon: _icon(Math.round(_num(hCode[j], -1)), hIsDay[j] === 0),
                temp: formatTemp(hTemp[j]),
                at: hd
            }
        }
        var ymd0 = _todayYmd()
        var days = []
        var i, dt, ymd, noon
        for (i = 0; i < times.length && i < 16 && days.length < 7; i++) {
            ymd = times[i]
            if (typeof ymd !== "string" || ymd === ymd0)
                continue
            dt = new Date(ymd + "T12:00:00")
            if (isNaN(dt.getTime()))
                continue
            noon = byKey[ymd + "-12"] || byKey[ymd + "-15"]
            days.push({
                name: _dayName(dt),
                ymd: ymd,
                icon: noon ? noon.icon : _icon(Math.round(_num(dailyCode[i], -1)), false),
                high: formatTemp(dailyMax[i]),
                low: formatTemp(dailyMin[i]),
                slots: _omSlots(ymd, byKey)
            })
        }
        daily = days
        hourly = _omHourlyNext(byKey)
        todaySlots = hourly
        hasData = true
        loading = false
        error = ""
        return true
    }

    Component.onCompleted: refresh()
    Component.onDestruction: {
        // Stop timers and invalidate any in-flight XHR callback so nothing
        // touches this object after it is gone.
        _alive = false
        _cancelPending()
        if (fallbackTimer)
            fallbackTimer.stop()
    }
    onSourceChanged: refresh()
    onLatitudeChanged: if (_isOm()) refresh()
    onLongitudeChanged: if (_isOm()) refresh()
    onTemperatureUnitChanged: refresh()
}
