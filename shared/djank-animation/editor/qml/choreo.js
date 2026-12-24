// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// Choreography logic for the DJänk timeline editor: a JS mirror of
// scripts/djank_animation.py (validate / sample / chooseEdge).
// Keep the rules in sync; tests/test_djank_animation.py checks the
// markers, and the Python validator is the authority on save-to-repo.
.pragma library

var POSES = ["peek", "grab", "drag", "wave", "deliver", "think",
             "idle", "sleep"];
var POSE_NAMES = POSES.concat(POSES.map(function (p) {
    return p + "-sunglasses";
}));
var ANCHORS = ["window-titlebar", "screen-edge", "window-center",
               "helper-corner", "notification-corner", "offscreen"];
var EASINGS = ["linear", "ease-in", "ease-out", "ease-in-out",
               "step"];
var EDGES = ["bottom", "right", "left", "top"];
var EDGE_PREFERENCES = ["auto"].concat(EDGES);
var TARGETS = ["mascot", "window"];

function isNumber(v) {
    return typeof v === "number" && isFinite(v);
}

function isSlug(v) {
    return typeof v === "string" && /^[a-z0-9]+(-[a-z0-9]+)*$/.test(v);
}

function contains(list, value) {
    return list.indexOf(value) >= 0;
}

// Mirror of validate_choreo() in scripts/djank_animation.py.
// Returns an array of human-readable errors ([] means valid).
function validateChoreo(data) {
    var errs = [];
    if (!data || typeof data !== "object" || Array.isArray(data)) {
        return ["choreo: top level must be a JSON object"];
    }
    var allowed = ["id", "version", "durationMs", "edgePreference",
                   "loop", "tracks"];
    Object.keys(data).forEach(function (key) {
        if (!contains(allowed, key)) {
            errs.push("choreo: unknown key '" + key + "' (typo?)");
        }
    });
    allowed.forEach(function (key) {
        if (!(key in data)) {
            errs.push("choreo: missing required key '" + key + "'");
        }
    });
    if ("id" in data && !isSlug(data.id)) {
        errs.push("choreo: id must be a lowercase slug");
    }
    if ("version" in data
            && !(Number.isInteger(data.version) && data.version >= 1)) {
        errs.push("choreo: version must be an integer >= 1");
    }
    if ("durationMs" in data
            && !(Number.isInteger(data.durationMs)
                 && data.durationMs >= 100
                 && data.durationMs <= 30000)) {
        errs.push("choreo: durationMs must be an integer in "
                  + "100..30000");
    }
    if ("edgePreference" in data
            && !contains(EDGE_PREFERENCES, data.edgePreference)) {
        errs.push("choreo: edgePreference not in "
                  + EDGE_PREFERENCES.join("/"));
    }
    if ("loop" in data && typeof data.loop !== "boolean") {
        errs.push("choreo: loop must be true or false");
    }
    if (!Array.isArray(data.tracks) || data.tracks.length === 0) {
        errs.push("choreo: tracks must be a non-empty list");
        return errs;
    }
    var ranges = {dx: [-4000, 4000], dy: [-4000, 4000],
                  scale: [0.05, 4], opacity: [0, 1],
                  rotation: [-360, 360]};
    var kfKeys = ["t", "pose", "anchor", "dx", "dy", "scale",
                  "opacity", "rotation", "easing"];
    var seenTargets = {};
    data.tracks.forEach(function (track, ti) {
        var tw = "tracks[" + ti + "]";
        if (!track || typeof track !== "object") {
            errs.push(tw + ": must be an object");
            return;
        }
        if (!contains(TARGETS, track.target)) {
            errs.push(tw + ": target not in " + TARGETS.join("/"));
            return;
        }
        if (seenTargets[track.target]) {
            errs.push(tw + ": duplicate track for target '"
                      + track.target + "'");
        }
        seenTargets[track.target] = true;
        var kfs = track.keyframes;
        if (!Array.isArray(kfs) || kfs.length < 2) {
            errs.push(tw + ": keyframes must be a list of >= 2");
            return;
        }
        var prevT = null;
        kfs.forEach(function (kf, ki) {
            var kw = tw + " keyframes[" + ki + "]";
            if (!kf || typeof kf !== "object") {
                errs.push(kw + ": must be an object");
                return;
            }
            Object.keys(kf).forEach(function (key) {
                if (!contains(kfKeys, key)) {
                    errs.push(kw + ": unknown key '" + key + "'");
                }
            });
            kfKeys.forEach(function (key) {
                if (!(key in kf)) {
                    errs.push(kw + ": missing required key '" + key
                              + "'");
                }
            });
            if (!isNumber(kf.t) || kf.t < 0 || kf.t > 1) {
                errs.push(kw + ": t must be a number in 0..1");
            } else {
                if (prevT !== null && kf.t <= prevT) {
                    errs.push(kw + ": t must be strictly greater "
                              + "than the previous keyframe t");
                }
                prevT = kf.t;
            }
            if (track.target === "mascot"
                    && !contains(POSE_NAMES, kf.pose)) {
                errs.push(kw + ": mascot pose not in "
                          + POSE_NAMES.join("/"));
            }
            if (track.target === "window" && kf.pose !== null) {
                errs.push(kw + ": window pose must be null");
            }
            if (!contains(ANCHORS, kf.anchor)) {
                errs.push(kw + ": anchor not in " + ANCHORS.join("/"));
            }
            if (!contains(EASINGS, kf.easing)) {
                errs.push(kw + ": easing not in " + EASINGS.join("/"));
            }
            Object.keys(ranges).forEach(function (field) {
                var r = ranges[field];
                if (field in kf
                        && (!isNumber(kf[field])
                            || kf[field] < r[0] || kf[field] > r[1])) {
                    errs.push(kw + ": " + field + " must be a number "
                              + "in " + r[0] + ".." + r[1]);
                }
            });
        });
        if (kfs[0].t !== 0) {
            errs.push(tw + ": first keyframe t must be 0");
        }
        if (kfs[kfs.length - 1].t !== 1) {
            errs.push(tw + ": last keyframe t must be 1");
        }
    });
    if (!seenTargets.mascot) {
        errs.push("choreo: a mascot track is required");
    }
    return errs;
}

function easingValue(name, u) {
    u = Math.min(1, Math.max(0, u));
    if (name === "ease-in") { return u * u; }
    if (name === "ease-out") { return 1 - (1 - u) * (1 - u); }
    if (name === "ease-in-out") { return u * u * (3 - 2 * u); }
    if (name === "step") { return u >= 1 ? 1 : 0; }
    return u;
}

// Mirror of sample_track(): numeric fields interpolate with the
// starting keyframe's easing; pose/anchor are discrete and
// anchor/nextAnchor/anchorBlend tween the anchor point itself.
function sampleTrack(keyframes, t) {
    t = Math.min(1, Math.max(0, t));
    var last = keyframes[keyframes.length - 1];
    if (t >= last.t) {
        return {pose: last.pose, anchor: last.anchor,
                nextAnchor: last.anchor, anchorBlend: 0,
                dx: last.dx, dy: last.dy, scale: last.scale,
                opacity: last.opacity, rotation: last.rotation};
    }
    for (var i = 0; i + 1 < keyframes.length; i++) {
        var a = keyframes[i], b = keyframes[i + 1];
        if (a.t <= t && t < b.t) {
            var e = easingValue(a.easing, (t - a.t) / (b.t - a.t));
            function mix(f) { return a[f] + (b[f] - a[f]) * e; }
            return {pose: a.pose, anchor: a.anchor,
                    nextAnchor: b.anchor, anchorBlend: e,
                    dx: mix("dx"), dy: mix("dy"), scale: mix("scale"),
                    opacity: mix("opacity"), rotation: mix("rotation")};
        }
    }
    return null;
}

function sampleChoreo(data, t) {
    var tracks = {};
    data.tracks.forEach(function (track) {
        tracks[track.target] = sampleTrack(track.keyframes, t);
    });
    return {id: data.id, t: t, durationMs: data.durationMs,
            elapsedMs: data.durationMs * t, loop: data.loop,
            edgePreference: data.edgePreference, tracks: tracks};
}

// Anchor point inside a preview rectangle of width w, height h.
// The fake window occupies the middle; keep in sync with Main.qml's
// fake window geometry.
function anchorPoint(anchor, w, h) {
    switch (anchor) {
    case "window-titlebar": return {x: w / 2, y: h / 2 - 80};
    case "screen-edge": return {x: w / 2, y: h - 8};
    case "window-center": return {x: w / 2, y: h / 2};
    case "helper-corner": return {x: w - 70, y: h - 70};
    case "notification-corner": return {x: w - 80, y: 60};
    case "offscreen": return {x: w / 2, y: h + 70};
    default: return {x: w / 2, y: h / 2};
    }
}

function blendedAnchor(sample, w, h) {
    var a = anchorPoint(sample.anchor, w, h);
    var b = anchorPoint(sample.nextAnchor, w, h);
    return {x: a.x + (b.x - a.x) * sample.anchorBlend,
            y: a.y + (b.y - a.y) * sample.anchorBlend};
}

// Mirror of choose_edge(): preference wins when free (no adjacent
// output), else nearest free edge, else fallback bottom.
function adjacentEdges(screen, screens) {
    var tol = 2, adj = {};
    screens.forEach(function (other) {
        if (other === screen) { return; }
        var vOverlap = Math.min(screen.y + screen.height,
                                other.y + other.height)
            - Math.max(screen.y, other.y) > tol;
        var hOverlap = Math.min(screen.x + screen.width,
                                other.x + other.width)
            - Math.max(screen.x, other.x) > tol;
        if (vOverlap
                && Math.abs(screen.x + screen.width - other.x) <= tol) {
            adj.right = true;
        }
        if (vOverlap
                && Math.abs(other.x + other.width - screen.x) <= tol) {
            adj.left = true;
        }
        if (hOverlap
                && Math.abs(screen.y + screen.height - other.y)
                   <= tol) {
            adj.bottom = true;
        }
        if (hOverlap
                && Math.abs(other.y + other.height - screen.y)
                   <= tol) {
            adj.top = true;
        }
    });
    return adj;
}

function chooseEdge(request) {
    var screens = request.screens, win = request.window;
    var preference = request.preference || "auto";
    var cx = win.x + win.width / 2, cy = win.y + win.height / 2;
    var screen = null;
    screens.forEach(function (cand) {
        if (!screen && cand.x <= cx && cx < cand.x + cand.width
                && cand.y <= cy && cy < cand.y + cand.height) {
            screen = cand;
        }
    });
    if (!screen) {
        var best = null;
        screens.forEach(function (cand) {
            var d = Math.pow(cand.x + cand.width / 2 - cx, 2)
                + Math.pow(cand.y + cand.height / 2 - cy, 2);
            if (best === null || d < best) { best = d; screen = cand; }
        });
    }
    var adj = adjacentEdges(screen, screens);
    var free = EDGES.filter(function (e) { return !adj[e]; });
    var result = {
        screen: ("id" in screen) ? screen.id : screens.indexOf(screen),
        freeEdges: free,
        adjacentEdges: EDGES.filter(function (e) { return adj[e]; }),
        preference: preference
    };
    if (preference !== "auto" && contains(free, preference)) {
        result.edge = preference;
        result.reason = "preference";
        return result;
    }
    if (free.length === 0) {
        result.edge = "bottom";
        result.reason = "fallback-bottom";
        return result;
    }
    var dist = {
        bottom: screen.y + screen.height - cy,
        top: cy - screen.y,
        left: cx - screen.x,
        right: screen.x + screen.width - cx
    };
    var edge = free[0];
    free.forEach(function (e) {
        if (dist[e] < dist[edge]) { edge = e; }
    });
    result.edge = edge;
    result.reason = preference === "auto" ? "nearest-free"
        : "preference-blocked-nearest-free";
    return result;
}

// Insert a copy of `keyframe` at time t (kept sorted, endpoints and
// duplicate times refused). Returns the new index or -1.
function addKeyframe(keyframes, keyframe, t) {
    if (t <= 0 || t >= 1) { return -1; }
    for (var i = 0; i < keyframes.length; i++) {
        if (Math.abs(keyframes[i].t - t) < 0.0005) { return -1; }
    }
    var copy = JSON.parse(JSON.stringify(keyframe));
    copy.t = Math.round(t * 1000) / 1000;
    keyframes.push(copy);
    keyframes.sort(function (a, b) { return a.t - b.t; });
    return keyframes.indexOf(copy);
}

// Remove keyframe at index; endpoints and the last pair stay.
function removeKeyframe(keyframes, index) {
    if (keyframes.length <= 2 || index <= 0
            || index >= keyframes.length - 1) {
        return false;
    }
    keyframes.splice(index, 1);
    return true;
}
