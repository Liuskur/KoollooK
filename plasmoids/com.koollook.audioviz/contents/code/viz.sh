#!/usr/bin/env bash
# PipeWire/Pulse PCM → bar heights for Koollook Wavebar (Plasma 6).
set -euo pipefail
MODE="output"
BARS=48
SENS=40
while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode|--bars|--sensitivity)
      # A trailing flag without a value must not make `shift 2` fail
      # under set -e; keep the default instead.
      if [[ $# -lt 2 ]]; then
        break
      fi
      case "$1" in
        --mode) MODE="$2" ;;
        --bars) BARS="$2" ;;
        --sensitivity) SENS="$2" ;;
      esac
      shift 2
      ;;
    *) shift ;;
  esac
done

# Validate/clamp numerics before they reach viz.py (the QML side already
# clamps; this keeps standalone/hand-edited invocations safe too).
# 10# avoids octal interpretation of values like 08.
clamp_int() {
  local value="$1" fallback="$2" lo="$3" hi="$4"
  if [[ ! "$value" =~ ^[0-9]+$ ]]; then
    printf '%s' "$fallback"
    return
  fi
  value=$((10#$value))
  if (( value < lo )); then
    value=$lo
  elif (( value > hi )); then
    value=$hi
  fi
  printf '%s' "$value"
}
BARS="$(clamp_int "$BARS" 48 1 256)"
SENS="$(clamp_int "$SENS" 40 1 200)"
[[ "$MODE" == "mic" ]] || MODE="output"

HERE="$(cd "$(dirname "$0")" && pwd)"
if [[ ! -f "$HERE/viz.py" ]] || ! command -v parec >/dev/null || ! command -v python3 >/dev/null; then
  echo "koollook audioviz: parec, python3 or viz.py missing" >&2
  exit 127
fi

src=""
if command -v pactl >/dev/null; then
  if [[ "$MODE" == "mic" ]]; then
    src="$(pactl get-default-source 2>/dev/null || true)"
  else
    sink="$(pactl get-default-sink 2>/dev/null || true)"
    [[ -n "$sink" ]] && src="${sink}.monitor"
  fi
fi
# A device name with whitespace/newlines is not a real device; fall back
# to parec's default rather than handing it a bogus -d argument.
if [[ "$src" == *[[:space:]]* ]]; then
  src=""
fi
rec=(parec --raw --rate=16000 --channels=1 --format=s16le)
[[ -n "$src" ]] && rec+=(-d "$src")
exec "${rec[@]}" 2>/dev/null | python3 "$HERE/viz.py" "$BARS" "$SENS"
