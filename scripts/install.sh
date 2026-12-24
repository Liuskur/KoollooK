#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Package and install Koollook Plasma applets and theme.
# Excluded for now (not installed/upgraded by default):
#   com.koollook.stt com.koollook.sttclip com.koollook.muhurta
#   com.koollook.hora com.koollook.audioviz
# Opt back in with --include-excluded or KOOLLOOK_INCLUDE_EXCLUDED=1
# (that also re-enables the STT helper/tray steps).
# SDDM+Plymouth system install via pkexec (theme/install.sh);
# opt out with --no-system or KOOLLOOK_SYSTEM=0.
# KOOLLOOK_NO_RELOAD=1 skips the plasmashell reload at the end
# (update.sh --no-restart sets it).
set -euo pipefail

EXCLUDED_PLASMOIDS=(com.koollook.stt com.koollook.sttclip com.koollook.muhurta com.koollook.hora com.koollook.audioviz)
INCLUDE_EXCLUDED="${KOOLLOOK_INCLUDE_EXCLUDED:-0}"
THEME_ARGS=()
for arg in "$@"; do
  case "$arg" in
    --include-excluded) INCLUDE_EXCLUDED=1 ;;
    --no-system|--system) THEME_ARGS+=("$arg") ;;
    *) echo "Error: unknown option: $arg (only --include-excluded/--no-system)" >&2; exit 2 ;;
  esac
done
export KOOLLOOK_INCLUDE_EXCLUDED="$INCLUDE_EXCLUDED"
is_excluded() {
  [ "$INCLUDE_EXCLUDED" = 1 ] && return 1
  local id
  for id in "${EXCLUDED_PLASMOIDS[@]}"; do
    [ "$1" = "$id" ] && return 0
  done
  return 1
}
if [ "$INCLUDE_EXCLUDED" != 1 ]; then
  echo "Skipping excluded plasmoids (opt in: --include-excluded): ${EXCLUDED_PLASMOIDS[*]}"
fi

# Widgets install into the desktop user's ~/.local, never root's.
if [ "$(id -u)" -eq 0 ]; then
    echo "Error: run install.sh as the user whose desktop shows the widgets, without sudo." >&2
    exit 1
fi
missing=()
for tool in python3 kpackagetool6; do
    command -v "$tool" >/dev/null 2>&1 || missing+=("$tool")
done
if [ "${#missing[@]}" -gt 0 ]; then
    echo "Error: missing required tool(s): ${missing[*]}" >&2
    echo "KoollooK needs a Plasma 6 desktop (kpackagetool6) plus python3." >&2
    exit 1
fi
# bash invocations below: snapshot pushes do not preserve exec bits.
ROOT="$(cd "$(dirname "$0")" && pwd)/.."
ROOT="$(cd "$ROOT" && pwd)"
# Never put an older plasmoid over a newer installed one (e.g. from
# Get New Widgets); kpackagetool6 --upgrade does not compare versions.
bash "$ROOT/scripts/check-downgrade.sh"
bash "$ROOT/scripts/package.sh"
for f in "$ROOT/dist"/com.koollook.*.plasmoid; do
  base="$(basename "$f")"
  id="${base%-*.plasmoid}"
  if is_excluded "$id"; then
    echo "skipped (excluded): $id"
    continue
  fi
  kpackagetool6 -t Plasma/Applet -u "$f" 2>/dev/null || kpackagetool6 -t Plasma/Applet -i "$f"
done
bash "$ROOT/theme/install.sh" "${THEME_ARGS[@]+"${THEME_ARGS[@]}"}"
# Konsole colour schemes: plain files Konsole reads from the user's
# data dir; no kpackagetool type exists for them.
konsole_dir="${XDG_DATA_HOME:-$HOME/.local/share}/konsole"
mkdir -p "$konsole_dir"
cp -a "$ROOT"/theme/konsole/*.colorscheme "$konsole_dir/"
echo "Konsole schemes installed to $konsole_dir"
if [ "$INCLUDE_EXCLUDED" = 1 ]; then
bash "$ROOT/accessibility/koollook-stt/install.sh"

python3 - <<'PY'
from pathlib import Path
plugin = "com.koollook.stt"
p = Path.home() / ".config/plasma-org.kde.plasma.desktop-appletsrc"
if not p.is_file():
    raise SystemExit(0)
text = p.read_text()
out = []
changed = False
for line in text.splitlines(True):
    raw = line.rstrip("\n")
    key = None
    for k in ("extraItems", "knownItems", "hiddenItems"):
        if raw.startswith(k + "="):
            key = k
            break
    if key is None:
        out.append(line)
        continue
    items = [x for x in raw.split("=", 1)[1].split(",") if x]
    if key == "hiddenItems":
        if plugin in items:
            items = [x for x in items if x != plugin]
            changed = True
    elif plugin not in items:
        items.append(plugin)
        changed = True
    out.append(key + "=" + ",".join(items) + "\n")
if changed:
    p.write_text("".join(out))
    print("system tray: enabled", plugin)
PY
fi

echo "Koollook widgets and theme updated locally."
# DJänk animation (window effect + assistant) is opt-in and never
# enabled by the suite installer. Deploy/enable explicitly:
echo "DJänk animation (opt-in): bash scripts/djank-animation-deploy.sh install --assistant"
echo "Animation tools:          bash scripts/install-animation-tools.sh --check"
if [ "$INCLUDE_EXCLUDED" = 1 ]; then
  echo "STT tray: com.koollook.stt (middle-click toggle)."
fi

reload_plasmashell() {
  local uid xrd
  uid="$(id -u)"
  xrd="${XDG_RUNTIME_DIR:-/run/user/$uid}"
  export XDG_RUNTIME_DIR="$xrd"
  export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$xrd/bus}"
  [[ -S "$xrd/wayland-0" ]] && export WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-0}"
  export DISPLAY="${DISPLAY:-:0}"
  echo "plasmashell --replace"
  kquitapp6 plasmashell >/dev/null 2>&1 || true
  sleep 0.4
  nohup plasmashell --replace >/tmp/koollook-plasmashell-replace.log 2>&1 &
  disown || true
}
if [ "${KOOLLOOK_NO_RELOAD:-0}" = 1 ]; then
  echo "Skipping plasmashell reload (KOOLLOOK_NO_RELOAD=1)."
else
  reload_plasmashell
fi
