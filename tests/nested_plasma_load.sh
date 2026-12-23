#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
# Runtime load test: every KoollooK plasmoid inside a hidden, nested
# Plasma 6 session, so QML load errors surface in CI/on a test machine
# instead of on the user's desktop.
#
# The nested session is fully private: its own HOME, XDG dirs, runtime
# dir and D-Bus (dbus-run-session), a KWin virtual-backend Wayland
# socket, and its own plasmashell. Nothing touches the real desktop,
# its config, or its session bus. Cleanup kills only the PIDs this
# script started.
#
# What it does:
#   1. installs each plasmoid from this repo into the private home
#      with kpackagetool6,
#   2. starts kwin_wayland (virtual) + plasmashell,
#   3. adds each widget to a desktop containment and tries to open its
#      configuration dialog, via plasmashell evaluateScript over qdbus,
#   4. saves screenshots (spectacle, if present) and logs,
#   5. fails if the plasmashell log carries QML errors/warnings that
#      reference a com.koollook plasmoid.
#
# Usage: bash tests/nested_plasma_load.sh [--only <id>] [--out <dir>]
#                                         [--keep] [--dry-run]
#                                         [--two-instances <id>]
#   --only <id>   test one plasmoid, e.g. com.koollook.digitalclock
#   --out <dir>   where logs/screenshots go (default: a temp dir,
#                 printed at the end; kept on failure)
#   --keep        keep the private home after the run
#   --dry-run     print the plan and preflight results, run nothing
#   --two-instances <id>
#                 also add a second instance of <id> with different
#                 config (per-instance isolation check; known pairs:
#                 digitalclock mask text, weather location, calendar
#                 first day of week; other ids get a second instance
#                 with default config)
# Exit: 0 = all widgets loaded clean, 1 = a check failed,
#       2 = preflight missing tools (nothing was run).
#
# NOTE: authored and syntax/preflight-checked without a Plasma
# session available; first real run is on Queen/Castle. If a step
# misbehaves there, the log in --out says which.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ONLY=""
OUT=""
KEEP=0
DRY_RUN=0
TWO_INSTANCES=""

usage() {
  sed -n '3,37p' "$0" | sed 's/^# \{0,1\}//'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --only) ONLY="${2:?--only needs a plasmoid id}"; shift ;;
    --out) OUT="${2:?--out needs a directory}"; shift ;;
    --keep) KEEP=1 ;;
    --dry-run) DRY_RUN=1 ;;
    --two-instances) TWO_INSTANCES="${2:?--two-instances needs a plasmoid id}"; shift ;;
    *) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
  esac
  shift
done

# --- widget list -----------------------------------------------------
shopt -s nullglob
WIDGET_DIRS=("$ROOT"/plasmoids/com.koollook.*)
shopt -u nullglob
IDS=()
for d in "${WIDGET_DIRS[@]}"; do
  id="$(basename "$d")"
  [[ -n "$ONLY" && "$id" != "$ONLY" ]] && continue
  IDS+=("$id")
done
if [[ ${#IDS[@]} -eq 0 ]]; then
  echo "no plasmoids matched under $ROOT/plasmoids${ONLY:+ for --only $ONLY}" >&2
  exit 2
fi

# --- preflight -------------------------------------------------------
QDBUS=""
for tool in qdbus6 qdbus-qt6; do
  if command -v "$tool" >/dev/null 2>&1; then QDBUS="$tool"; break; fi
done
MISSING=()
for tool in kwin_wayland plasmashell kpackagetool6 dbus-run-session python3; do
  command -v "$tool" >/dev/null 2>&1 || MISSING+=("$tool")
done
[[ -n "$QDBUS" ]] || MISSING+=("qdbus6 (or qdbus-qt6)")
HAVE_SPECTACLE=0
command -v spectacle >/dev/null 2>&1 && HAVE_SPECTACLE=1

echo "Nested Plasma load test"
echo "  repo:     $ROOT"
echo "  widgets:  ${IDS[*]}"
echo "  qdbus:    ${QDBUS:-not found}"
echo "  spectacle: $([[ $HAVE_SPECTACLE -eq 1 ]] && echo yes || echo 'no (screenshots skipped)')"
if [[ ${#MISSING[@]} -gt 0 ]]; then
  echo "  missing:  ${MISSING[*]}"
else
  echo "  missing:  none"
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo
  echo "Dry run -- plan:"
  echo "  1. private HOME/XDG/runtime dir under a temp dir"
  echo "  2. kpackagetool6 -t Plasma/Applet -i each plasmoid dir"
  echo "  3. dbus-run-session + kwin_wayland --virtual + plasmashell"
  echo "  4. evaluateScript: addWidget each id, open its config dialog"
  echo "  5. screenshot per widget (spectacle), scan plasmashell log"
  echo "     for QML errors/warnings referencing com.koollook"
  echo "  6. kill only the PIDs started here; report PASS/FAIL per widget"
  [[ -n "$TWO_INSTANCES" ]] && echo "  7. second instance of $TWO_INSTANCES with different config"
  if [[ ${#MISSING[@]} -gt 0 ]]; then
    echo "A real run would stop at preflight (exit 2) until the missing"
    echo "tools above are installed."
  fi
  exit 0
fi

if [[ ${#MISSING[@]} -gt 0 ]]; then
  echo "Preflight failed; install the missing tools and rerun." >&2
  exit 2
fi

# --- private session -------------------------------------------------
WORK="$(mktemp -d -t koollook-nested-XXXXXX)"
OUT="${OUT:-$WORK/out}"
mkdir -p "$OUT" "$WORK/home" "$WORK/runtime"
chmod 700 "$WORK/runtime"
export HOME="$WORK/home"
export XDG_CONFIG_HOME="$WORK/home/.config"
export XDG_DATA_HOME="$WORK/home/.local/share"
export XDG_CACHE_HOME="$WORK/home/.cache"
export XDG_RUNTIME_DIR="$WORK/runtime"
export WAYLAND_DISPLAY="koollook-nested-$$"
export QT_QPA_PLATFORM=wayland
export KDE_FULL_SESSION=true
mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME"

PIDS=()
cleanup() {
  local pid
  for pid in "${PIDS[@]+"${PIDS[@]}"}"; do
    kill "$pid" 2>/dev/null || true
  done
  sleep 1
  for pid in "${PIDS[@]+"${PIDS[@]}"}"; do
    kill -9 "$pid" 2>/dev/null || true
  done
  if [[ "$KEEP" -eq 0 && "$FAILED" -eq 0 ]]; then
    rm -rf "$WORK"
  else
    echo "kept: $WORK (logs/screenshots in $OUT)"
  fi
}
FAILED=0
trap cleanup EXIT

echo "installing widgets into private home..."
for id in "${IDS[@]}"; do
  if ! kpackagetool6 -t Plasma/Applet -i "$ROOT/plasmoids/$id" \
        >"$OUT/install-$id.log" 2>&1; then
    echo "FAIL $id: kpackagetool6 install failed (see $OUT/install-$id.log)"
    FAILED=1
  fi
done
[[ "$FAILED" -eq 1 ]] && exit 1

# Inner session: D-Bus + KWin + plasmashell, all ours.
cat >"$WORK/inner.sh" <<'INNER'
#!/usr/bin/env bash
set -uo pipefail
kwin_wayland --virtual --width 1600 --height 1000 \
  --socket "$WAYLAND_DISPLAY" >"$OUT/kwin.log" 2>&1 &
echo $! >"$WORK/kwin.pid"
for _ in $(seq 1 50); do
  [[ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ]] && break
  sleep 0.2
done
plasmashell >"$OUT/plasmashell.log" 2>&1 &
echo $! >"$WORK/plasmashell.pid"
wait
INNER
chmod +x "$WORK/inner.sh"
export WORK OUT
dbus-run-session -- bash "$WORK/inner.sh" >"$OUT/dbus.log" 2>&1 &
PIDS+=($!)

# Wait for the inner script to report plasmashell's PID, then recover
# the private session-bus address from its environment so qdbus below
# talks to the nested shell, never the real one.
SHELL_PID=""
for _ in $(seq 1 100); do
  if [[ -f "$WORK/plasmashell.pid" ]]; then
    SHELL_PID="$(cat "$WORK/plasmashell.pid")"
    break
  fi
  sleep 0.2
done
if [[ -z "$SHELL_PID" ]] || ! kill -0 "$SHELL_PID" 2>/dev/null; then
  echo "FAIL: plasmashell did not start (see $OUT/plasmashell.log, $OUT/kwin.log)"
  FAILED=1
  exit 1
fi
PIDS+=("$SHELL_PID")
[[ -f "$WORK/kwin.pid" ]] && PIDS+=("$(cat "$WORK/kwin.pid")")

# Recover the private session-bus address from plasmashell's environ.
BUS="$(tr '\0' '\n' </proc/"$SHELL_PID"/environ 2>/dev/null \
       | sed -n 's/^DBUS_SESSION_BUS_ADDRESS=//p' | head -1)"
if [[ -z "$BUS" ]]; then
  echo "FAIL: cannot read private D-Bus address from plasmashell environ"
  FAILED=1
  exit 1
fi
export DBUS_SESSION_BUS_ADDRESS="$BUS"

for _ in $(seq 1 100); do
  "$QDBUS" org.kde.plasmashell /PlasmaShell \
    org.kde.PlasmaShell.evaluateScript 'print("ready")' \
    >/dev/null 2>&1 && break
  sleep 0.3
done

evaluate() {
  "$QDBUS" org.kde.plasmashell /PlasmaShell \
    org.kde.PlasmaShell.evaluateScript "$1" 2>&1
}

for id in "${IDS[@]}"; do
  echo "widget: $id"
  result="$(evaluate "
    var d = desktops()[0];
    var w = d.addWidget('$id');
    if (!w) { print('ADD-FAILED $id'); }
    else {
      print('ADDED $id');
      try {
        if (w.configure) { w.configure(); print('CONFIG-OPENED $id'); }
        else { print('CONFIG-NO-API $id'); }
      } catch (e) { print('CONFIG-ERROR $id ' + e); }
    }
  ")"
  echo "$result" | tee "$OUT/evaluate-$id.log"
  if ! grep -q "ADDED $id" <<<"$result"; then
    echo "FAIL $id: addWidget did not confirm"
    FAILED=1
  fi
  sleep 1
  if [[ "$HAVE_SPECTACLE" -eq 1 ]]; then
    spectacle -b -n -o "$OUT/$id.png" >/dev/null 2>&1 || true
  fi
done


if [[ -n "$TWO_INSTANCES" ]]; then
  echo "widget: $TWO_INSTANCES (second instance, different config)"
  case "$TWO_INSTANCES" in
    com.koollook.digitalclock) CFG_JS="w2.currentConfigGroup = ['General']; w2.writeConfig('koollookMaskEnabled', true); w2.writeConfig('koollookMaskText', 'B');" ;;
    com.koollook.weather) CFG_JS="w2.currentConfigGroup = ['General']; w2.writeConfig('location', 'Tartu, Estonia, EE');" ;;
    com.koollook.calendar) CFG_JS="w2.currentConfigGroup = ['General']; w2.writeConfig('firstDayOfWeek', 0);" ;;
    *) CFG_JS="" ;;
  esac
  result="$(evaluate "
    var d = desktops()[0];
    var w2 = d.addWidget('$TWO_INSTANCES');
    if (!w2) { print('ADD2-FAILED $TWO_INSTANCES'); }
    else {
      $CFG_JS
      if (w2.reloadConfig) w2.reloadConfig();
      print('ADDED2 $TWO_INSTANCES');
    }
  ")"
  echo "$result" | tee "$OUT/evaluate-$TWO_INSTANCES-second.log"
  if ! grep -q "ADDED2 $TWO_INSTANCES" <<<"$result"; then
    echo "FAIL $TWO_INSTANCES: second instance addWidget did not confirm"
    FAILED=1
  fi
  sleep 1
fi

sleep 2
# QML problems that name one of our plasmoids fail the run; unrelated
# shell noise is reported but does not.
if grep -iE 'com\.koollook' "$OUT/plasmashell.log" \
     | grep -iqE 'error|warning|failed|not a type|is not defined'; then
  echo "FAIL: QML errors/warnings referencing com.koollook in plasmashell log:"
  grep -iE 'com\.koollook' "$OUT/plasmashell.log" \
    | grep -iE 'error|warning|failed|not a type|is not defined' | head -40
  FAILED=1
fi

if [[ "$FAILED" -eq 0 ]]; then
  echo "PASS: ${#IDS[@]} widget(s) loaded in nested Plasma, no KoollooK QML errors"
  echo "logs/screenshots: $OUT"
else
  echo "FAIL: see $OUT"
fi
exit "$FAILED"
