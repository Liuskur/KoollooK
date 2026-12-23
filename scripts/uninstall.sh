#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
# Idempotent per-user uninstall of KoollooK plasmoids.
#
# - Removes each com.koollook.* plasmoid with kpackagetool6 when it
#   is listed as installed; not-installed is success (exit 0).
# - Works without any install manifest: the plasmoid list comes
#   from this repo's plasmoids/ directory when present, else from
#   the built-in list below.
# - Refuses to run as root: widgets live in the desktop user's
#   ~/.local, and removing root's copies would do nothing useful.
# - Only prunes parent directories that are empty afterwards and
#   that KoollooK installs create (~/.local/share/plasma/plasmoids
#   is left alone if anything else is in it).
# - User config and the STT clip/state are NOT deleted.
#
# Usage: bash scripts/uninstall.sh [--dry-run] [--help]
set -uo pipefail

DRY_RUN=0
case "${1:-}" in
  "") ;;
  --dry-run) DRY_RUN=1 ;;
  -h|--help)
    sed -n '4,21p' "$0" | sed 's/^# \{0,1\}//'
    exit 0 ;;
  *) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
esac

if [[ "$(id -u)" -eq 0 ]]; then
  echo "Error: run uninstall.sh as the user whose desktop shows the widgets, without sudo." >&2
  exit 1
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IDS=()
shopt -s nullglob
for d in "$ROOT"/plasmoids/com.koollook.*; do
  [[ -d "$d" ]] && IDS+=("$(basename "$d")")
done
shopt -u nullglob
if [[ ${#IDS[@]} -eq 0 ]]; then
  IDS=(com.koollook.audioviz com.koollook.calendar
       com.koollook.digitalclock com.koollook.hora
       com.koollook.muhurta com.koollook.planisphere
       com.koollook.stt com.koollook.sttclip com.koollook.weather)
fi

DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
PLASMOID_DIR="$DATA_HOME/plasma/plasmoids"

installed_ids() {
  if command -v kpackagetool6 >/dev/null 2>&1; then
    kpackagetool6 -t Plasma/Applet --list 2>/dev/null || true
  fi
}
LISTED="$(installed_ids)"

removed=0
for id in "${IDS[@]}"; do
  if [[ -d "$PLASMOID_DIR/$id" ]] || grep -qx "$id" <<<"$LISTED"; then
    if [[ "$DRY_RUN" -eq 1 ]]; then
      echo "would remove $id"
    elif command -v kpackagetool6 >/dev/null 2>&1 \
        && kpackagetool6 -t Plasma/Applet -r "$id" >/dev/null 2>&1; then
      echo "removed $id"
    elif [[ -d "$PLASMOID_DIR/$id" ]]; then
      # kpackagetool6 unavailable or refused: the per-user package
      # directory is ours to remove, and only that directory.
      rm -rf -- "$PLASMOID_DIR/$id"
      echo "removed $id (package directory)"
    else
      echo "warning: $id listed but could not be removed" >&2
      continue
    fi
    removed=$((removed + 1))
  else
    echo "not installed: $id (ok)"
  fi
done

# Empty-parent cleanup: only directories we create on install,
# only when empty, never above the plasmoids directory.
if [[ "$DRY_RUN" -eq 0 ]]; then
  rmdir "$PLASMOID_DIR" 2>/dev/null || true
fi

echo "uninstall: $removed plasmoid(s) removed, config and STT state kept"
exit 0
