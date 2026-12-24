// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
//
// koollook_djank -- KWin scripted effect: DJänk drags the window off (or
// onto) the screen. This half only transforms the real window
// (Translation/Opacity via animate/set); a JS effect cannot draw the mascot
// sprite, enumerate outputs, or call D-Bus. The companion script
// koollook_djank_helper computes the free edge, mirrors the decision made
// here, and triggers the layer-shell mascot helper. See README.md.
"use strict";

// ---------------------------------------------------------------------------
// Pure decision/geometry logic. This block is IDENTICAL in the effect
// (kwin/effects/koollook_djank/contents/code/main.js) and in the companion
// script (kwin/scripts/koollook_djank_helper/contents/code/main.js): the two
// run in separate KWin JS contexts with no direct channel between them, so
// both must reach the same edge / cooldown / probability decision from the
// same inputs (mirrored computation). tests/test_djank_kwin.py extracts both
// copies and asserts parity on shared fixtures. Keep them in sync.
// No KWin globals, no I/O, no unseeded randomness in here: deterministic only, and
// loadable under node for unit tests.
// ---------------------------------------------------------------------------

var DJANK_EDGES = ["bottom", "left", "right", "top"];
var DJANK_TRANSITIONS = ["minimize", "close", "open", "restore"];
var DJANK_EASINGS = [
    "Linear", "InQuad", "OutQuad", "InOutQuad", "OutInQuad",
    "InCubic", "OutCubic", "InOutCubic", "OutInCubic",
    "InQuart", "OutQuart", "InOutQuart", "OutInQuart",
    "InQuint", "OutQuint", "InOutQuint", "OutInQuint",
    "InSine", "OutSine", "InOutSine", "OutInSine",
    "InExpo", "OutExpo", "InOutExpo", "OutInExpo",
    "InCirc", "OutCirc", "InOutCirc", "OutInCirc",
    "InElastic", "OutElastic", "InOutElastic", "OutInElastic",
    "InBack", "OutBack", "InOutBack", "OutInBack",
    "InBounce", "OutBounce", "InOutBounce", "OutInBounce"
];
var DJANK_DEFAULTS = {
    EnableMinimize: true,
    EnableClose: true,
    EnableOpen: false, // riskiest transition (geometry may not be final): opt-in
    EnableRestore: true,
    EdgePreference: "bottom,left,right,top",
    SpeedFactor: 1.0,
    Sunglasses: true,
    CooldownMs: 4000,
    Probability: 1.0,
    ReducedMotion: "follow-system",
    RequireMascot: false,
    MascotSizePx: 160,
    EntranceMs: 350,
    GrabMs: 120,
    DragMs: 550,
    TimelineJson: "",
    OutputLayoutJson: "",
    HelperAlive: false
};

function djankIsFiniteNumber(value) {
    return typeof value === "number" && isFinite(value);
}

function djankClampNumber(value, lo, hi, fallback) {
    var n = (typeof value === "string" && value !== "") ? Number(value) : value;
    if (!djankIsFiniteNumber(n)) {
        return fallback;
    }
    if (n < lo) { return lo; }
    if (n > hi) { return hi; }
    return n;
}

function djankToBool(value, fallback) {
    if (typeof value === "boolean") { return value; }
    if (typeof value === "string") {
        var s = value.toLowerCase();
        if (s === "true" || s === "1" || s === "yes") { return true; }
        if (s === "false" || s === "0" || s === "no") { return false; }
    }
    if (typeof value === "number" && isFinite(value)) { return value !== 0; }
    return fallback;
}

// Normalise any rect-ish value ({x,y,width,height}, {x,y,w,h}, or an object
// wrapping one in .geometry, as KWin Output/EffectWindow expose) to a plain
// {x, y, width, height}, or null when unusable.
function djankRectOf(value) {
    var r = value;
    if (r && typeof r === "object" && r.geometry && typeof r.geometry === "object") {
        r = r.geometry;
    }
    if (!r || typeof r !== "object") { return null; }
    var width = djankIsFiniteNumber(r.width) ? r.width : r.w;
    var height = djankIsFiniteNumber(r.height) ? r.height : r.h;
    if (!djankIsFiniteNumber(r.x) || !djankIsFiniteNumber(r.y) ||
            !djankIsFiniteNumber(width) || !djankIsFiniteNumber(height) ||
            width <= 0 || height <= 0) {
        return null;
    }
    return { x: r.x, y: r.y, width: width, height: height };
}

function parseEdgePreference(value) {
    var parts = [];
    if (typeof value === "string") {
        parts = value.split(",");
    } else if (value && typeof value.length === "number") {
        for (var i = 0; i < value.length; i++) { parts.push(value[i]); }
    }
    var result = [];
    for (var j = 0; j < parts.length; j++) {
        var edge = String(parts[j]).replace(/^\s+|\s+$/g, "").toLowerCase();
        if (DJANK_EDGES.indexOf(edge) !== -1 && result.indexOf(edge) === -1) {
            result.push(edge);
        }
    }
    return result.length > 0 ? result : DJANK_EDGES.slice();
}

function djankOverlapLength(aStart, aEnd, bStart, bEnd) {
    var start = Math.max(aStart, bStart);
    var end = Math.min(aEnd, bEnd);
    return end > start ? end - start : 0;
}

// The output a window belongs to: largest overlap area, else nearest centre.
function djankHomeScreen(screens, windowRect) {
    var best = null;
    var bestArea = 0;
    var i, r, area;
    for (i = 0; i < screens.length; i++) {
        r = screens[i];
        area = djankOverlapLength(windowRect.x, windowRect.x + windowRect.width, r.x, r.x + r.width) *
               djankOverlapLength(windowRect.y, windowRect.y + windowRect.height, r.y, r.y + r.height);
        if (area > bestArea) { bestArea = area; best = r; }
    }
    if (best) { return best; }
    var cx = windowRect.x + windowRect.width / 2;
    var cy = windowRect.y + windowRect.height / 2;
    var bestDist = Infinity;
    for (i = 0; i < screens.length; i++) {
        r = screens[i];
        var dx = (r.x + r.width / 2) - cx;
        var dy = (r.y + r.height / 2) - cy;
        var dist = dx * dx + dy * dy;
        if (dist < bestDist) { bestDist = dist; best = r; }
    }
    return best;
}

// True when some other output sits flush against `edge` of `home` and covers
// the segment of that edge the window would cross. Segment-aware: a smaller
// neighbour beside a larger output leaves the rest of the edge free.
function djankEdgeBlocked(screens, home, windowRect, edge) {
    var tolerance = 1; // px; outputs are placed on integer coordinates
    var segStart, segEnd;
    if (edge === "left" || edge === "right") {
        segStart = Math.max(windowRect.y, home.y);
        segEnd = Math.min(windowRect.y + windowRect.height, home.y + home.height);
        if (segEnd <= segStart) { segStart = home.y; segEnd = home.y + home.height; }
    } else {
        segStart = Math.max(windowRect.x, home.x);
        segEnd = Math.min(windowRect.x + windowRect.width, home.x + home.width);
        if (segEnd <= segStart) { segStart = home.x; segEnd = home.x + home.width; }
    }
    for (var i = 0; i < screens.length; i++) {
        var p = screens[i];
        if (p === home) { continue; }
        var flush = false;
        var overlap = 0;
        if (edge === "left") {
            flush = Math.abs((p.x + p.width) - home.x) <= tolerance;
            overlap = djankOverlapLength(segStart, segEnd, p.y, p.y + p.height);
        } else if (edge === "right") {
            flush = Math.abs(p.x - (home.x + home.width)) <= tolerance;
            overlap = djankOverlapLength(segStart, segEnd, p.y, p.y + p.height);
        } else if (edge === "top") {
            flush = Math.abs((p.y + p.height) - home.y) <= tolerance;
            overlap = djankOverlapLength(segStart, segEnd, p.x, p.x + p.width);
        } else { // bottom
            flush = Math.abs(p.y - (home.y + home.height)) <= tolerance;
            overlap = djankOverlapLength(segStart, segEnd, p.x, p.x + p.width);
        }
        if (flush && overlap > 0) { return true; }
    }
    return false;
}

// Pick the first preferred edge of the window's output that has no adjacent
// output covering the window's crossing segment. Fallback when every
// preferred edge is blocked (or layout unknown): the first preference --
// dragging across a neighbour is still better than no animation, and both
// mirrored sides reach the same answer.
function chooseFreeEdge(screens, windowRect, preference) {
    var pref = parseEdgePreference(preference);
    var win = djankRectOf(windowRect);
    var rects = [];
    if (screens && typeof screens.length === "number") {
        for (var i = 0; i < screens.length; i++) {
            var r = djankRectOf(screens[i]);
            if (r) { rects.push(r); }
        }
    }
    if (!win || rects.length === 0) { return pref[0]; }
    var home = djankHomeScreen(rects, win);
    if (!home) { return pref[0]; }
    for (var j = 0; j < pref.length; j++) {
        if (!djankEdgeBlocked(rects, home, win, pref[j])) {
            return pref[j];
        }
    }
    return pref[0];
}

// Translation that moves the window fully past `edge` of its output
// (plus a small margin so no sliver remains). {x, y} in output coordinates.
function exitVector(edge, windowRect, screenRect) {
    var win = djankRectOf(windowRect);
    var screen = djankRectOf(screenRect);
    var margin = 8;
    if (!win) { return { x: 0, y: 0 }; }
    if (!screen) {
        screen = { x: win.x, y: win.y, width: win.width, height: win.height };
    }
    if (edge === "left") {
        return { x: screen.x - (win.x + win.width) - margin, y: 0 };
    }
    if (edge === "right") {
        return { x: (screen.x + screen.width) - win.x + margin, y: 0 };
    }
    if (edge === "top") {
        return { x: 0, y: screen.y - (win.y + win.height) - margin };
    }
    // bottom (and any unknown edge): the default preference head
    return { x: 0, y: (screen.y + screen.height) - win.y + margin };
}

// FNV-1a 32-bit hash of a string, as an unsigned integer. Deterministic
// across contexts and runs; this replaces a random roll for the probability
// decision so effect and script agree without communicating.
function djankHashString(text) {
    var hash = 0x811c9dc5;
    var s = String(text);
    for (var i = 0; i < s.length; i++) {
        hash ^= s.charCodeAt(i) & 0xff;
        hash = (hash * 0x01000193) >>> 0;
        // Fold in the high byte too so non-ASCII captions still spread out.
        hash ^= (s.charCodeAt(i) >> 8) & 0xff;
        hash = (hash * 0x01000193) >>> 0;
    }
    return hash >>> 0;
}

function djankHashUnit(key, transition, bucket) {
    return djankHashString(String(key) + "|" + String(transition) + "|" + String(bucket)) / 4294967296;
}

// Probability decision. bucket is a coarse time bucket (seconds) so the two
// mirrored sides, observing the same transition a few ms apart, roll the
// same value. probability >= 1 always runs (phase-1 default), <= 0 never.
function hashDecision(key, transition, bucket, probability) {
    var p = djankClampNumber(probability, 0, 1, 1);
    if (p >= 1) { return true; }
    if (p <= 0) { return false; }
    return djankHashUnit(key, transition, bucket) < p;
}

// Cooldown decision. state is {lastRunMs: number|null} (a bare number or
// null is also accepted). Pure: the caller records lastRunMs = now only
// when a run actually proceeds, so a failed grab does not eat the cooldown.
function cooldownDecision(state, now, cooldownMs) {
    var last = null;
    if (djankIsFiniteNumber(state)) {
        last = state;
    } else if (state && djankIsFiniteNumber(state.lastRunMs)) {
        last = state.lastRunMs;
    }
    var cooldown = djankClampNumber(cooldownMs, 0, 3600000, DJANK_DEFAULTS.CooldownMs);
    if (last === null || cooldown <= 0 || !djankIsFiniteNumber(now)) {
        return { allowed: true, remainingMs: 0, lastRunMs: last };
    }
    var elapsed = now - last;
    if (elapsed < 0) { elapsed = 0; } // clock skew: treat as just ran
    if (elapsed >= cooldown) {
        return { allowed: true, remainingMs: 0, lastRunMs: last };
    }
    return { allowed: false, remainingMs: cooldown - elapsed, lastRunMs: last };
}

// Validate an easing name against QEasingCurve member names; fall back to
// the given fallback (itself validated), then to InOutCubic.
function easingName(name, fallback) {
    if (typeof name === "string" && DJANK_EASINGS.indexOf(name) !== -1) {
        return name;
    }
    if (typeof fallback === "string" && DJANK_EASINGS.indexOf(fallback) !== -1) {
        return fallback;
    }
    return "InOutCubic";
}

function djankConfigNumber(config, key, camelKey, lo, hi) {
    var value = config ? config[key] : undefined;
    if (value === undefined && config) { value = config[camelKey]; }
    return djankClampNumber(value, lo, hi, DJANK_DEFAULTS[key]);
}

// Phase list for a transition: [{name, durationMs, delayMs, easing}].
// Default entrance -> grab -> drag from EntranceMs/GrabMs/DragMs; a valid
// TimelineJson (array of {name, durationMs, easing}, or {"phases": [...]})
// overrides durations/easings per named phase. SpeedFactor > 1 is faster
// (durations divided by it). Open/restore run the same phases with the
// drag direction reversed by the caller.
function timelinePhases(config, transition) {
    var cfg = config || {};
    var speed = djankConfigNumber(cfg, "SpeedFactor", "speedFactor", 0.1, 4);
    var phases = [
        { name: "entrance", durationMs: djankConfigNumber(cfg, "EntranceMs", "entranceMs", 0, 3000), easing: "OutCubic" },
        { name: "grab", durationMs: djankConfigNumber(cfg, "GrabMs", "grabMs", 0, 3000), easing: "OutQuad" },
        { name: "drag", durationMs: djankConfigNumber(cfg, "DragMs", "dragMs", 0, 3000), easing: "InOutCubic" }
    ];
    var raw = cfg.TimelineJson !== undefined ? cfg.TimelineJson : cfg.timelineJson;
    var parsed = null;
    if (typeof raw === "string" && raw !== "") {
        try { parsed = JSON.parse(raw); } catch (e) { parsed = null; }
    } else if (raw && typeof raw === "object") {
        parsed = raw;
    }
    var list = null;
    if (parsed && typeof parsed.length === "number") {
        list = parsed;
    } else if (parsed && parsed.phases && typeof parsed.phases.length === "number") {
        list = parsed.phases;
    }
    if (list) {
        for (var i = 0; i < list.length; i++) {
            var item = list[i];
            if (!item || typeof item !== "object") { continue; }
            for (var j = 0; j < phases.length; j++) {
                if (phases[j].name === item.name) {
                    phases[j].durationMs = djankClampNumber(
                        item.durationMs !== undefined ? item.durationMs : item.duration,
                        0, 3000, phases[j].durationMs);
                    phases[j].easing = easingName(item.easing, phases[j].easing);
                }
            }
        }
    }
    var delay = 0;
    var result = [];
    for (var k = 0; k < phases.length; k++) {
        var duration = Math.round(phases[k].durationMs / speed);
        result.push({
            name: phases[k].name,
            durationMs: duration,
            delayMs: delay,
            easing: phases[k].easing,
            transition: DJANK_TRANSITIONS.indexOf(transition) !== -1 ? transition : "minimize"
        });
        delay += duration;
    }
    return result;
}

function djankPhaseByName(phases, name) {
    for (var i = 0; i < phases.length; i++) {
        if (phases[i].name === name) { return phases[i]; }
    }
    return { name: name, durationMs: 0, delayMs: 0, easing: "InOutCubic" };
}

function transitionEnabled(config, transition) {
    var cfg = config || {};
    var key = null;
    if (transition === "minimize") { key = "EnableMinimize"; }
    else if (transition === "close") { key = "EnableClose"; }
    else if (transition === "open") { key = "EnableOpen"; }
    else if (transition === "restore") { key = "EnableRestore"; }
    else { return false; }
    return djankToBool(cfg[key], DJANK_DEFAULTS[key]);
}

// Reduced-motion policy: "always" never animates, "never" always does,
// "follow-system" (default) defers to the global animation time factor
// (0 = instant / reduced motion). Unknown factor -> animate.
function reducedMotionBlocks(config, animationTimeFactor) {
    var mode = config && typeof config.ReducedMotion === "string"
        ? config.ReducedMotion : DJANK_DEFAULTS.ReducedMotion;
    if (mode === "always") { return true; }
    if (mode === "never") { return false; }
    return djankIsFiniteNumber(animationTimeFactor) && animationTimeFactor === 0;
}

// Titlebar grab point: horizontally centred, vertically centred in the
// titlebar (decorationHeight px, ~28 when unknown).
function grabPoint(windowRect, decorationHeight) {
    var win = djankRectOf(windowRect);
    if (!win) { return { x: 0, y: 0 }; }
    var titlebar = djankClampNumber(decorationHeight, 0, 200, 28);
    if (titlebar <= 0) { titlebar = 28; }
    return {
        x: Math.round(win.x + win.width / 2),
        y: Math.round(win.y + Math.min(titlebar / 2, win.height / 2))
    };
}

// Window identity computable on both sides (EffectWindow has no documented
// internalId). Only affects probability fairness, so collisions are benign.
function windowKey(windowClass, caption, windowRect) {
    var win = djankRectOf(windowRect);
    var geom = win
        ? [Math.round(win.x), Math.round(win.y), Math.round(win.width), Math.round(win.height)].join(",")
        : "0,0,0,0";
    return String(windowClass || "") + "|" + String(caption || "") + "|" + geom;
}

// Parse the OutputLayoutJson config channel: JSON array of
// {name, x, y, width, height} written by the mascot helper (from the
// companion script's workspace.screens) into the effect's config group.
// Guarded: malformed input yields [] and callers fall back gracefully.
function parseLayoutJson(json) {
    if (typeof json !== "string" || json === "") { return []; }
    var parsed = null;
    try { parsed = JSON.parse(json); } catch (e) { return []; }
    if (!parsed || typeof parsed.length !== "number") { return []; }
    var result = [];
    for (var i = 0; i < parsed.length; i++) {
        var r = djankRectOf(parsed[i]);
        if (r) {
            r.name = parsed[i] && typeof parsed[i].name === "string" ? parsed[i].name : "";
            result.push(r);
        }
    }
    return result;
}

// Coerce a raw readConfig bag into a complete, typed config. Unknown or
// mistyped values fall back to DJANK_DEFAULTS; never throws.
function normalizeConfig(raw) {
    var cfg = raw || {};
    return {
        EnableMinimize: djankToBool(cfg.EnableMinimize, DJANK_DEFAULTS.EnableMinimize),
        EnableClose: djankToBool(cfg.EnableClose, DJANK_DEFAULTS.EnableClose),
        EnableOpen: djankToBool(cfg.EnableOpen, DJANK_DEFAULTS.EnableOpen),
        EnableRestore: djankToBool(cfg.EnableRestore, DJANK_DEFAULTS.EnableRestore),
        EdgePreference: parseEdgePreference(
            typeof cfg.EdgePreference === "string" ? cfg.EdgePreference : DJANK_DEFAULTS.EdgePreference).join(","),
        SpeedFactor: djankClampNumber(cfg.SpeedFactor, 0.1, 4, DJANK_DEFAULTS.SpeedFactor),
        Sunglasses: djankToBool(cfg.Sunglasses, DJANK_DEFAULTS.Sunglasses),
        CooldownMs: Math.round(djankClampNumber(cfg.CooldownMs, 0, 3600000, DJANK_DEFAULTS.CooldownMs)),
        Probability: djankClampNumber(cfg.Probability, 0, 1, DJANK_DEFAULTS.Probability),
        ReducedMotion: (cfg.ReducedMotion === "always" || cfg.ReducedMotion === "never" ||
                        cfg.ReducedMotion === "follow-system")
            ? cfg.ReducedMotion : DJANK_DEFAULTS.ReducedMotion,
        RequireMascot: djankToBool(cfg.RequireMascot, DJANK_DEFAULTS.RequireMascot),
        MascotSizePx: Math.round(djankClampNumber(cfg.MascotSizePx, 16, 1024, DJANK_DEFAULTS.MascotSizePx)),
        EntranceMs: Math.round(djankClampNumber(cfg.EntranceMs, 0, 3000, DJANK_DEFAULTS.EntranceMs)),
        GrabMs: Math.round(djankClampNumber(cfg.GrabMs, 0, 3000, DJANK_DEFAULTS.GrabMs)),
        DragMs: Math.round(djankClampNumber(cfg.DragMs, 0, 3000, DJANK_DEFAULTS.DragMs)),
        TimelineJson: typeof cfg.TimelineJson === "string" ? cfg.TimelineJson : "",
        OutputLayoutJson: typeof cfg.OutputLayoutJson === "string" ? cfg.OutputLayoutJson : "",
        HelperAlive: djankToBool(cfg.HelperAlive, DJANK_DEFAULTS.HelperAlive)
    };
}


// ---------------------------------------------------------------------------
// KWin wiring (scripted effect context only). Globals available here per the
// KWin 6.x scripting API: effects, effect, Effect, KWin, QEasingCurve,
// animate/set/cancel, print, animationTime. NOT available: workspace,
// D-Bus calls, file I/O, timers -- the mascot sprite and D-Bus live in the
// companion script + helper daemon (see README.md). Everything is defensive:
// a throw inside a transition handler must never break window management.
// ---------------------------------------------------------------------------

var djankEffectState = {
    config: normalizeConfig(null),
    lastRunMs: null,
    tracked: [],   // windows with minimizedChanged connected
    active: [],    // {window, ids:[], setIds:[], transition}
    lastTransition: [] // {window, transition, ms} dedupe dual signals
};

function djankEffectLog(message) {
    try {
        if (typeof print === "function") { print("koollook_djank: " + message); }
    } catch (e) { /* logging must never throw */ }
}

function djankEffectReadConfig() {
    var raw = {};
    var keys = Object.keys(DJANK_DEFAULTS);
    for (var i = 0; i < keys.length; i++) {
        try {
            raw[keys[i]] = effect.readConfig(keys[i], DJANK_DEFAULTS[keys[i]]);
        } catch (e) {
            raw[keys[i]] = DJANK_DEFAULTS[keys[i]];
        }
    }
    djankEffectState.config = normalizeConfig(raw);
    return djankEffectState.config;
}

// Date is standard JS and expected in QJSEngine, but not in the documented
// effect surface [uncertain -- verify on Queen]. 0 means "unknown": callers
// then skip cooldown and use bucket 0 rather than blocking forever.
function djankEffectNowMs() {
    try {
        if (typeof Date !== "undefined" && typeof Date.now === "function") {
            var now = Date.now();
            if (djankIsFiniteNumber(now) && now > 0) { return now; }
        }
    } catch (e) { /* fall through */ }
    return 0;
}

function djankEffectAnimationFactor() {
    try {
        if (typeof effects !== "undefined" && djankIsFiniteNumber(effects.animationTimeFactor)) {
            return effects.animationTimeFactor;
        }
    } catch (e) { /* fall through */ }
    return null;
}

// Apply the global animation-speed factor. If the factor zeroes the
// duration but our own policy said to animate (ReducedMotion=never), keep
// the unscaled duration instead of a 0 ms jump.
function djankEffectScaledMs(ms) {
    var duration = Math.max(0, Math.round(ms));
    try {
        if (typeof effect !== "undefined" && typeof effect.animationTime === "function") {
            var scaled = effect.animationTime(duration);
            if (djankIsFiniteNumber(scaled) && scaled > 0) { return Math.round(scaled); }
            if (djankIsFiniteNumber(scaled) && scaled === 0 &&
                    djankEffectState.config.ReducedMotion !== "never") {
                return 0;
            }
        }
    } catch (e) { /* fall through to unscaled */ }
    return duration;
}

function djankEffectCurve(name) {
    try {
        if (typeof QEasingCurve !== "undefined" && QEasingCurve !== null) {
            var value = QEasingCurve[easingName(name, "InOutCubic")];
            if (value !== undefined) { return value; }
            if (QEasingCurve.InOutCubic !== undefined) { return QEasingCurve.InOutCubic; }
        }
    } catch (e) { /* fall through */ }
    return undefined; // omit curve: KWin default applies
}

function djankEffectWindowRect(w) {
    try { return djankRectOf(w.geometry); } catch (e) { return null; }
}

function djankEffectScreenRect(w) {
    try {
        if (w.screen && w.screen.geometry) {
            var r = djankRectOf(w.screen.geometry);
            if (r) { return r; }
        }
    } catch (e) { /* fall through */ }
    try {
        if (typeof effects !== "undefined" && effects.virtualScreenGeometry) {
            return djankRectOf(effects.virtualScreenGeometry);
        }
    } catch (e) { /* fall through */ }
    return null;
}

// Layout for free-edge choice: the helper-written OutputLayoutJson channel
// (the effect cannot enumerate outputs itself), falling back to just the
// window's own output -- with one rect every edge looks free, which is the
// correct answer on a single-output system and a graceful degradation
// before the helper first writes the layout.
function djankEffectScreens(w) {
    var layout = parseLayoutJson(djankEffectState.config.OutputLayoutJson);
    if (layout.length > 0) { return layout; }
    var own = djankEffectScreenRect(w);
    return own ? [own] : [];
}

function djankEffectFilter(w, transition) {
    try {
        if (!w) { return false; }
        if (!(w.normalWindow || w.dialog)) { return false; }
        if (w.dock || w.desktopWindow || w.splash || w.popupWindow ||
                w.specialWindow || w.lockScreen) {
            return false;
        }
        if (w.fullScreen) { return false; }
        if (transition === "close" && w.skipsCloseAnimation) { return false; }
        return true;
    } catch (e) {
        return false;
    }
}

function djankEffectGrabRole(transition) {
    try {
        if (typeof Effect === "undefined") { return undefined; }
        if (transition === "minimize") { return Effect.WindowMinimizedGrabRole; }
        if (transition === "restore") { return Effect.WindowUnminimizedGrabRole; }
        if (transition === "close") { return Effect.WindowClosedGrabRole; }
        if (transition === "open") { return Effect.WindowAddedGrabRole; }
    } catch (e) { /* fall through */ }
    return undefined;
}

// One animate()/set() call, fully guarded. FPx2 from/to MUST be
// {value1, value2} objects (KWin fpx2FromScriptValue reads those
// properties; a JS array [x, y] has neither and silently becomes
// FPx2(0,0)-invalid -- Queen 2026-12-24: minimize drag never moved).
// Callers pass [x, y] pairs; convert here, the single place.
function djankEffectFpx2(value) {
    if (value && typeof value === "object" && typeof value.length === "number") {
        return { value1: value[0], value2: value[1] };
    }
    return value;
}

function djankEffectAnimate(kind, w, attribute, from, to, durationMs, delayMs, curveName) {
    try {
        var settings = {
            window: w,
            duration: durationMs,
            delay: delayMs,
            keepAlive: true,
            animations: [{ type: attribute,
                           from: djankEffectFpx2(from),
                           to: djankEffectFpx2(to), delay: delayMs }]
        };
        var curve = djankEffectCurve(curveName);
        if (curve !== undefined) {
            settings.curve = curve;
            settings.animations[0].curve = curve;
        }
        var fn = (kind === "set")
            ? (typeof set === "function" ? set : null)
            : (typeof animate === "function" ? animate : null);
        if (!fn) { return null; }
        var id = fn(settings);
        return djankIsFiniteNumber(id) ? id : null;
    } catch (e) {
        djankEffectLog("animate failed: " + e);
        return null;
    }
}

function djankEffectCancelIds(ids) {
    for (var i = 0; i < ids.length; i++) {
        try {
            if (typeof cancel === "function") { cancel(ids[i]); }
        } catch (e) { /* already finished is fine */ }
    }
}

function djankEffectCleanupEntry(entry) {
    djankEffectCancelIds(entry.setIds);
    if (entry.transition === "restore" || entry.transition === "open") {
        // Never leave a visible window translated/faded if animationEnded
        // bookkeeping raced the real animations.
        try {
            if (typeof Effect !== "undefined") {
                djankEffectAnimate("set", entry.window, Effect.Translation,
                                   [0, 0], [0, 0], 1, 0, "Linear");
                djankEffectAnimate("set", entry.window, Effect.Opacity,
                                   1.0, 1.0, 1, 0, "Linear");
            }
        } catch (e) { /* best-effort */ }
    }
    var index = djankEffectState.active.indexOf(entry);
    if (index !== -1) { djankEffectState.active.splice(index, 1); }
    try {
        var role = djankEffectGrabRole(entry.transition);
        if (role !== undefined && typeof effect.ungrab === "function") {
            effect.ungrab(entry.window, role);
        }
    } catch (e) { /* ungrab is best-effort */ }
}

// Hard reset: cancel everything for a window, clear transform/opacity,
// ungrab. Maximize/restore geometry changes call this so a stuck or
// in-flight DJänk transform can never block or offset real window
// management -- animation is overlay only, geometry always wins.
function djankEffectResetWindow(w) {
    try {
        for (var i = djankEffectState.active.length - 1; i >= 0; i--) {
            if (djankEffectState.active[i].window === w) {
                djankEffectCancelIds(djankEffectState.active[i].ids);
                djankEffectCleanupEntry(djankEffectState.active[i]);
            }
        }
        if (typeof Effect !== "undefined") {
            djankEffectAnimate("set", w, Effect.Translation, [0, 0], [0, 0], 1, 0, "Linear");
            djankEffectAnimate("set", w, Effect.Opacity, 1.0, 1.0, 1, 0, "Linear");
        }
    } catch (e) { /* reset is best-effort, never throws into KWin */ }
}

function djankEffectOnAnimationEnded(w, animationId) {
    try {
        for (var i = djankEffectState.active.length - 1; i >= 0; i--) {
            var entry = djankEffectState.active[i];
            if (entry.window !== w) { continue; }
            var at = entry.ids.indexOf(animationId);
            if (at !== -1) { entry.ids.splice(at, 1); }
            if (entry.ids.length === 0) { djankEffectCleanupEntry(entry); }
        }
    } catch (e) { /* bookkeeping only */ }
}

function djankEffectRun(transition, w) {
    try {
        var nowDedupe = djankEffectNowMs();
        if (nowDedupe > 0) {
            for (var d = 0; d < djankEffectState.lastTransition.length; d++) {
                var seen = djankEffectState.lastTransition[d];
                if (seen.window === w && seen.transition === transition &&
                        nowDedupe - seen.ms < 500) { return; }
            }
            djankEffectState.lastTransition.push(
                { window: w, transition: transition, ms: nowDedupe });
            if (djankEffectState.lastTransition.length > 32) {
                djankEffectState.lastTransition.shift();
            }
        }
        var config = djankEffectState.config;
        if (!transitionEnabled(config, transition)) { return; }
        if (!djankEffectFilter(w, transition)) { return; }
        if (reducedMotionBlocks(config, djankEffectAnimationFactor())) { return; }
        if (config.RequireMascot && !config.HelperAlive) { return; }

        var rect = djankEffectWindowRect(w);
        if (!rect) { return; }

        var now = djankEffectNowMs();
        if (now > 0) {
            var cooldown = cooldownDecision(
                { lastRunMs: djankEffectState.lastRunMs }, now, config.CooldownMs);
            if (!cooldown.allowed) { return; }
        }
        var bucket = now > 0 ? Math.floor(now / 1000) : 0;
        var key = windowKey(
            (function () { try { return w.windowClass; } catch (e) { return ""; } })(),
            (function () { try { return w.caption; } catch (e) { return ""; } })(),
            rect);
        if (!hashDecision(key, transition, bucket, config.Probability)) { return; }

        // Polite coexistence: first grabber wins, never force. If stock
        // squash/glide/fade grabbed this transition, we stand down (and do
        // not consume the cooldown). The companion script mirrors the same
        // decision inputs; see README for the residual desync risk.
        var role = djankEffectGrabRole(transition);
        if (role !== undefined) {
            var grabbed = false;
            try { grabbed = effect.grab(w, role, false); } catch (e) { grabbed = false; }
            if (!grabbed) { return; }
        }

        var screens = djankEffectScreens(w);
        var edge = chooseFreeEdge(screens, rect, config.EdgePreference);
        var home = screens.length > 0 ? djankHomeScreen(screens, rect) : null;
        var exit = exitVector(edge, rect, home || djankEffectScreenRect(w));

        var phases = timelinePhases(config, transition);
        var entrance = djankPhaseByName(phases, "entrance");
        var grab = djankPhaseByName(phases, "grab");
        var drag = djankPhaseByName(phases, "drag");
        var dragDelay = djankEffectScaledMs(entrance.durationMs + grab.durationMs);
        var dragDuration = Math.max(1, djankEffectScaledMs(drag.durationMs));
        var fadeDuration = Math.max(1, Math.round(dragDuration * 0.3));
        var fadeDelay = dragDelay + Math.max(0, dragDuration - fadeDuration);

        if (typeof Effect === "undefined") { return; }
        var entry = { window: w, ids: [], setIds: [], transition: transition };
        var id;

        if (transition === "minimize" || transition === "close") {
            // Entrance + grab: window waits (no movement) while DJänk pops
            // in; that stillness is the sync slack for the helper. Then the
            // drag: Translation to the exit vector, opacity fading over
            // the last part so the window is gone as it crosses the edge.
            id = djankEffectAnimate("animate", w, Effect.Translation,
                [0, 0], [exit.x, exit.y], dragDuration, dragDelay, drag.easing);
            if (id !== null) { entry.ids.push(id); }
            id = djankEffectAnimate("animate", w, Effect.Opacity,
                1.0, 0.0, fadeDuration, fadeDelay, "InQuad");
            if (id !== null) { entry.ids.push(id); }
        } else {
            // Open / restore: hold the window at the exit offset from the
            // first frame (set, same JS turn, to avoid a flash at the final
            // position), then drag it in to [0, 0] after entrance + grab.
            id = djankEffectAnimate("set", w, Effect.Translation,
                [exit.x, exit.y], [exit.x, exit.y], 1, 0, "Linear");
            if (id !== null) { entry.setIds.push(id); }
            id = djankEffectAnimate("set", w, Effect.Opacity, 0.0, 0.0, 1, 0, "Linear");
            if (id !== null) { entry.setIds.push(id); }
            id = djankEffectAnimate("animate", w, Effect.Translation,
                [exit.x, exit.y], [0, 0], dragDuration, dragDelay, drag.easing);
            if (id !== null) { entry.ids.push(id); }
            id = djankEffectAnimate("animate", w, Effect.Opacity,
                0.0, 1.0, fadeDuration, dragDelay, "OutQuad");
            if (id !== null) { entry.ids.push(id); }
        }

        if (entry.ids.length === 0) {
            // No real animation started: ungrab immediately so stock
            // minimize/close effects are not blocked by our grab.
            djankEffectCleanupEntry(entry);
            djankEffectLog(transition + ": animate returned no ids, ungrabbed");
            return;
        }
        djankEffectState.active.push(entry);
        if (now > 0) { djankEffectState.lastRunMs = now; }
    } catch (e) {
        djankEffectLog("transition " + transition + " failed: " + e);
    }
}

function djankEffectTrackWindow(w) {
    try {
        if (!w || djankEffectState.tracked.indexOf(w) !== -1) { return; }
        if (w.minimizedChanged && typeof w.minimizedChanged.connect === "function") {
            w.minimizedChanged.connect(function () {
                try {
                    djankEffectRun(w.minimized ? "minimize" : "restore", w);
                } catch (e) { /* handler must not throw into KWin */ }
            });
            djankEffectState.tracked.push(w);
        }
        // Maximize/unmaximize/move-resize: real geometry wins instantly.
        var geoSignals = ["geometryChanged", "frameGeometryChanged",
                          "windowFrameGeometryChanged"];
        for (var g = 0; g < geoSignals.length; g++) {
            try {
                var sig = w[geoSignals[g]];
                if (sig && typeof sig.connect === "function") {
                    sig.connect(function () { djankEffectResetWindow(w); });
                }
            } catch (e) { /* signal absent in this context */ }
        }
    } catch (e) { /* untracked window just gets no minimize animation */ }
}

function djankEffectInit() {
    djankEffectReadConfig();
    try {
        if (effect.configChanged && typeof effect.configChanged.connect === "function") {
            effect.configChanged.connect(function () {
                try { djankEffectReadConfig(); } catch (e) { /* keep old config */ }
            });
        }
    } catch (e) { /* config stays at load-time values */ }
    try {
        if (effects.windowAdded && typeof effects.windowAdded.connect === "function") {
            effects.windowAdded.connect(function (w) {
                try {
                    djankEffectTrackWindow(w);
                    var minimized = false;
                    try { minimized = !!w.minimized; } catch (e) { minimized = false; }
                    if (!minimized) { djankEffectRun("open", w); }
                } catch (e) { /* handler must not throw into KWin */ }
            });
        }
    } catch (e) { /* no open animation */ }
    // Effect-context minimize signals (EffectWindow has no reliable
    // minimizedChanged -- that is the script-context Window signal;
    // relying on it alone meant minimize animation never fired on Queen).
    try {
        if (effects.windowMinimized &&
                typeof effects.windowMinimized.connect === "function") {
            effects.windowMinimized.connect(function (w) {
                try { djankEffectRun("minimize", w); } catch (e) { /* no throw */ }
            });
        }
        if (effects.windowUnminimized &&
                typeof effects.windowUnminimized.connect === "function") {
            effects.windowUnminimized.connect(function (w) {
                try { djankEffectRun("restore", w); } catch (e) { /* no throw */ }
            });
        }
    } catch (e) { /* minimizedChanged fallback remains */ }
    try {
        if (effects.windowClosed && typeof effects.windowClosed.connect === "function") {
            effects.windowClosed.connect(function (w) {
                // Notification, not a veto: the app is already closing and
                // this animates the compositor's frozen snapshot.
                try { djankEffectRun("close", w); } catch (e) { /* see above */ }
            });
        }
    } catch (e) { /* no close animation */ }
    try {
        if (effects.windowDeleted && typeof effects.windowDeleted.connect === "function") {
            effects.windowDeleted.connect(function (w) {
                try {
                    for (var i = djankEffectState.active.length - 1; i >= 0; i--) {
                        if (djankEffectState.active[i].window === w) {
                            djankEffectCleanupEntry(djankEffectState.active[i]);
                        }
                    }
                    var at = djankEffectState.tracked.indexOf(w);
                    if (at !== -1) { djankEffectState.tracked.splice(at, 1); }
                } catch (e) { /* bookkeeping only */ }
            });
        }
    } catch (e) { /* bookkeeping may leak until effect reload */ }
    try {
        if (effect.animationEnded && typeof effect.animationEnded.connect === "function") {
            effect.animationEnded.connect(function (w, animationId) {
                djankEffectOnAnimationEnded(w, animationId);
            });
        }
    } catch (e) { /* set() offsets then persist: see README Queen checklist */ }
    try {
        var existing = effects.stackingOrder;
        if (existing && typeof existing.length === "number") {
            for (var i = 0; i < existing.length; i++) {
                djankEffectTrackWindow(existing[i]);
            }
        }
    } catch (e) { /* pre-existing windows untracked until re-added */ }
    djankEffectLog("loaded");
}

if (typeof effects !== "undefined" && typeof effect !== "undefined") {
    try { djankEffectInit(); } catch (e) { djankEffectLog("init failed: " + e); }
}

if (typeof module !== "undefined" && module.exports) {
    module.exports = {
        DJANK_DEFAULTS: DJANK_DEFAULTS,
        parseEdgePreference: parseEdgePreference,
        chooseFreeEdge: chooseFreeEdge,
        exitVector: exitVector,
        hashDecision: hashDecision,
        cooldownDecision: cooldownDecision,
        timelinePhases: timelinePhases,
        easingName: easingName,
        transitionEnabled: transitionEnabled,
        reducedMotionBlocks: reducedMotionBlocks,
        grabPoint: grabPoint,
        windowKey: windowKey,
        parseLayoutJson: parseLayoutJson,
        normalizeConfig: normalizeConfig
    };
}
