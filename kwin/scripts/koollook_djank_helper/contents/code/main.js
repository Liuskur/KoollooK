// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
//
// koollook_djank_helper -- companion KWin script for the koollook_djank
// effect. Computes the free screen edge from workspace.screens, mirrors
// the effect's cooldown/probability decision, publishes the output layout
// to the assistant, and triggers the mascot helper over D-Bus. It never
// moves real windows and never draws. See README.md.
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
// KWin wiring (companion script context only). Globals available here per
// the KWin 6.x scripting API: workspace, options, KWin, readConfig,
// registerShortcut, registerScreenEdge, callDBus, print. A KWin script
// cannot transform windows (writing frameGeometry is a real move -- never
// done here) and cannot draw; it observes transitions, computes the free
// edge from workspace.screens, mirrors the effect's decision, and triggers
// the mascot helper over D-Bus. Everything is defensive: a throw inside a
// handler must never break window management.
//
// D-Bus contracts (fixed; helper daemon is a separate track):
//   org.koollook.DjankAssistant /org/koollook/DjankAssistant
//       org.koollook.DjankAssistant.SetOutputLayout(layoutJson: string)
//       layoutJson = JSON array of {name, x, y, width, height}; the
//       assistant writes it to [Effect-koollook_djank] OutputLayoutJson
//       and calls reconfigureEffect, because scripts cannot write config.
//   org.koollook.DjankMascot /org/koollook/DjankMascot
//       org.koollook.DjankMascot.Play(transition: string, edge: string,
//           grabX: int, grabY: int, entranceMs: int, grabMs: int,
//           dragMs: int, sunglasses: bool)
//       transition in {minimize, close, open, restore, preview},
//       edge in {bottom, left, right, top}, grab point in global
//       (virtual-screen) coordinates, durations already speed-scaled.
// ---------------------------------------------------------------------------

var djankScriptState = {
    config: normalizeConfig(null),
    lastRunMs: null,
    panicDisabled: false,
    tracked: [] // {window, rect} with minimizedChanged/closed connected
};

function djankScriptLog(message) {
    try {
        if (typeof print === "function") { print("koollook_djank_helper: " + message); }
    } catch (e) { /* logging must never throw */ }
}

function djankScriptReadConfig() {
    var raw = {};
    var keys = Object.keys(DJANK_DEFAULTS);
    for (var i = 0; i < keys.length; i++) {
        try {
            raw[keys[i]] = (typeof readConfig === "function")
                ? readConfig(keys[i], DJANK_DEFAULTS[keys[i]])
                : DJANK_DEFAULTS[keys[i]];
        } catch (e) {
            raw[keys[i]] = DJANK_DEFAULTS[keys[i]];
        }
    }
    djankScriptState.config = normalizeConfig(raw);
    return djankScriptState.config;
}

// Date is standard JS and expected in QJSEngine, but not in the documented
// script surface [uncertain -- verify on Queen]. 0 means "unknown": callers
// then skip cooldown and use bucket 0 rather than blocking forever.
function djankScriptNowMs() {
    try {
        if (typeof Date !== "undefined" && typeof Date.now === "function") {
            var now = Date.now();
            if (djankIsFiniteNumber(now) && now > 0) { return now; }
        }
    } catch (e) { /* fall through */ }
    return 0;
}

function djankScriptScreens() {
    var result = [];
    try {
        var screens = workspace.screens;
        if (screens && typeof screens.length === "number") {
            for (var i = 0; i < screens.length; i++) {
                var r = djankRectOf(screens[i]);
                if (r) {
                    var name = "";
                    try { name = String(screens[i].name || ""); } catch (e) { name = ""; }
                    r.name = name;
                    result.push(r);
                }
            }
        }
    } catch (e) { /* empty layout: edge choice falls back to preference */ }
    return result;
}

function djankScriptSendLayout() {
    try {
        if (typeof callDBus !== "function") { return; }
        var layout = djankScriptScreens();
        var json = "";
        try { json = JSON.stringify(layout); } catch (e) { json = ""; }
        if (!json) { return; }
        callDBus("org.koollook.DjankAssistant", "/org/koollook/DjankAssistant",
                 "org.koollook.DjankAssistant", "SetOutputLayout", json);
    } catch (e) {
        djankScriptLog("SetOutputLayout failed: " + e);
    }
}

function djankScriptEffectActive() {
    try {
        if (typeof workspace.isEffectActive === "function") {
            return !!workspace.isEffectActive("koollook_djank");
        }
    } catch (e) { /* unknown: assume active, mascot without window drag
                     is the lesser failure and is logged in README */ }
    return true;
}

function djankScriptWindowRect(w, fallback) {
    try {
        var r = djankRectOf(w.frameGeometry);
        if (r) { return r; }
    } catch (e) { /* fall through */ }
    return fallback || null;
}

// Decoration (titlebar) height estimate: client area starts below the
// titlebar, so clientGeometry.y - frameGeometry.y; ~28 when unavailable.
function djankScriptDecorationHeight(w, rect) {
    try {
        var client = djankRectOf(w.clientGeometry);
        if (client && rect) {
            var height = client.y - rect.y;
            if (djankIsFiniteNumber(height) && height > 0 && height <= 200) {
                return height;
            }
        }
    } catch (e) { /* fall through */ }
    return 28;
}

function djankScriptFilter(w, transition) {
    try {
        if (!w) { return false; }
        if (!(w.normalWindow || w.dialog)) { return false; }
        if (w.dock || w.desktopWindow || w.splash || w.popupWindow ||
                w.specialWindow) {
            return false;
        }
        if (w.fullScreen) { return false; }
        return true;
    } catch (e) {
        return false;
    }
}

// Mirrored decision: same inputs, same pure functions as the effect, so
// mascot and window move together or not at all. Known residual desync
// sources (grab lost to a stock effect, signal timing skew across the
// 1 s hash bucket) are documented in README.md; probability defaults to
// 1.0 in phase 1 for exactly this reason.
function djankScriptRun(transition, w, snapshotRect) {
    try {
        if (djankScriptState.panicDisabled) { return; }
        var config = djankScriptState.config;
        if (!transitionEnabled(config, transition)) { return; }
        if (!djankScriptFilter(w, transition)) { return; }
        // No animationTimeFactor in script context [uncertain]: the
        // follow-system case is enforced by the effect and by the helper
        // reading kdeglobals; "always" is enforced here too.
        if (reducedMotionBlocks(config, null)) { return; }
        if (!djankScriptEffectActive()) { return; }

        var rect = djankScriptWindowRect(w, snapshotRect);
        if (!rect) { return; }

        var now = djankScriptNowMs();
        if (now > 0) {
            var cooldown = cooldownDecision(
                { lastRunMs: djankScriptState.lastRunMs }, now, config.CooldownMs);
            if (!cooldown.allowed) { return; }
        }
        var bucket = now > 0 ? Math.floor(now / 1000) : 0;
        var key = windowKey(
            (function () {
                try { return w.resourceClass || w.windowClass; } catch (e) { return ""; }
            })(),
            (function () { try { return w.caption; } catch (e) { return ""; } })(),
            rect);
        if (!hashDecision(key, transition, bucket, config.Probability)) { return; }

        var edge = chooseFreeEdge(djankScriptScreens(), rect, config.EdgePreference);
        var grab = grabPoint(rect, djankScriptDecorationHeight(w, rect));
        var phases = timelinePhases(config, transition);
        var entrance = djankPhaseByName(phases, "entrance");
        var grabPhase = djankPhaseByName(phases, "grab");
        var drag = djankPhaseByName(phases, "drag");

        if (typeof callDBus !== "function") { return; }
        callDBus("org.koollook.DjankMascot", "/org/koollook/DjankMascot",
                 "org.koollook.DjankMascot", "Play",
                 transition, edge, grab.x, grab.y,
                 Math.round(entrance.durationMs), Math.round(grabPhase.durationMs),
                 Math.round(drag.durationMs), config.Sunglasses);
        if (now > 0) { djankScriptState.lastRunMs = now; }
    } catch (e) {
        djankScriptLog("transition " + transition + " failed: " + e);
    }
}

function djankScriptTrackWindow(w) {
    try {
        if (!w) { return; }
        for (var i = 0; i < djankScriptState.tracked.length; i++) {
            if (djankScriptState.tracked[i].window === w) { return; }
        }
        var entry = { window: w, rect: djankScriptWindowRect(w, null) };
        djankScriptState.tracked.push(entry);
        if (w.minimizedChanged && typeof w.minimizedChanged.connect === "function") {
            w.minimizedChanged.connect(function () {
                try {
                    entry.rect = djankScriptWindowRect(w, entry.rect);
                    djankScriptRun(w.minimized ? "minimize" : "restore", w, entry.rect);
                } catch (e) { /* handler must not throw into KWin */ }
            });
        }
        if (w.frameGeometryChanged && typeof w.frameGeometryChanged.connect === "function") {
            w.frameGeometryChanged.connect(function () {
                try { entry.rect = djankScriptWindowRect(w, entry.rect); } catch (e) { /* snapshot only */ }
            });
        }
        if (w.closed && typeof w.closed.connect === "function") {
            w.closed.connect(function () {
                // Notification, not a veto: geometry may already be gone,
                // hence the snapshot kept from frameGeometryChanged.
                try { djankScriptRun("close", w, entry.rect); } catch (e) { /* see above */ }
            });
        }
    } catch (e) { /* untracked window just gets no mascot */ }
}

function djankScriptPreview() {
    try {
        var w = null;
        try { w = workspace.activeWindow; } catch (e) { w = null; }
        if (!w) { return; }
        var rect = djankScriptWindowRect(w, null);
        if (!rect) { return; }
        var config = djankScriptState.config;
        var edge = chooseFreeEdge(djankScriptScreens(), rect, config.EdgePreference);
        var grab = grabPoint(rect, djankScriptDecorationHeight(w, rect));
        var phases = timelinePhases(config, "minimize");
        if (typeof callDBus !== "function") { return; }
        // Preview is helper-only: a script cannot poke the effect into
        // animating a window that is not transitioning [uncertain].
        callDBus("org.koollook.DjankMascot", "/org/koollook/DjankMascot",
                 "org.koollook.DjankMascot", "Play",
                 "preview", edge, grab.x, grab.y,
                 Math.round(djankPhaseByName(phases, "entrance").durationMs),
                 Math.round(djankPhaseByName(phases, "grab").durationMs),
                 Math.round(djankPhaseByName(phases, "drag").durationMs),
                 config.Sunglasses);
    } catch (e) {
        djankScriptLog("preview failed: " + e);
    }
}

function djankScriptInit() {
    djankScriptReadConfig();
    djankScriptSendLayout();
    try {
        if (workspace.screensChanged && typeof workspace.screensChanged.connect === "function") {
            workspace.screensChanged.connect(function () {
                try { djankScriptSendLayout(); } catch (e) { /* layout stays stale */ }
            });
        }
    } catch (e) { /* layout sent once at load only */ }
    try {
        if (workspace.windowAdded && typeof workspace.windowAdded.connect === "function") {
            workspace.windowAdded.connect(function (w) {
                try {
                    djankScriptTrackWindow(w);
                    var minimized = false;
                    try { minimized = !!w.minimized; } catch (e) { minimized = false; }
                    if (!minimized) {
                        djankScriptRun("open", w, djankScriptWindowRect(w, null));
                    }
                } catch (e) { /* handler must not throw into KWin */ }
            });
        }
    } catch (e) { /* no mascot triggers */ }
    try {
        var existing = workspace.stackingOrder;
        if (existing && typeof existing.length === "number") {
            for (var i = 0; i < existing.length; i++) {
                djankScriptTrackWindow(existing[i]);
            }
        }
    } catch (e) { /* pre-existing windows untracked until re-added */ }
    try {
        if (typeof registerShortcut === "function") {
            // Unbound by default; assign in System Settings -> Shortcuts.
            // [uncertain: whether an empty sequence registers cleanly on
            // 6.8.4 -- Queen checklist in README.md.]
            registerShortcut("KoollooK DJänk Preview",
                             "Preview the DJänk mascot animation on the active window",
                             "", function () { djankScriptPreview(); });
            registerShortcut("KoollooK DJänk Panic Disable",
                             "Toggle DJänk mascot triggers off/on for this session",
                             "", function () {
                                 djankScriptState.panicDisabled =
                                     !djankScriptState.panicDisabled;
                                 djankScriptLog("panicDisabled=" +
                                                djankScriptState.panicDisabled);
                             });
        }
    } catch (e) { /* shortcuts are optional */ }
    djankScriptLog("loaded");
}

if (typeof workspace !== "undefined") {
    try { djankScriptInit(); } catch (e) { djankScriptLog("init failed: " + e); }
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
