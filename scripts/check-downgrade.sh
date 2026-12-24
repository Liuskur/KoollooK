#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
# Refuse to install a plasmoid over a strictly newer installed copy.
#
# Why: Get New Widgets / the KDE Store can put a newer widget on the
# machine than this checkout (or release bundle) carries, and
# kpackagetool6 --upgrade does not compare versions -- it would silently
# put the older files back. This check runs before anything is
# installed and changes nothing itself.
#
# Usage: bash scripts/check-downgrade.sh [metadata.json ...]
#   No arguments: every plasmoids/*/metadata.json in this repo.
#   Arguments:    the metadata.json files of the plasmoids about to be
#                 installed (used by tests with fixtures).
# Installed copies are looked up under
#   ${XDG_DATA_HOME:-$HOME/.local/share}/plasma/plasmoids/<id>/metadata.json
# Exit: 0 = proceed (absent, equal or older installed),
#       1 = refuse (a newer copy is installed), 2 = check could not run.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"

if ! command -v python3 >/dev/null 2>&1; then
  echo "check-downgrade: python3 not found; cannot compare versions." >&2
  exit 2
fi

# Print "<Id> <Version>" from a metadata.json, nothing on failure.
meta_id_version() {
  python3 - "$1" <<'PY'
import json, sys
try:
    with open(sys.argv[1], encoding="utf-8") as fh:
        k = json.load(fh)["KPlugin"]
    print(k["Id"], k["Version"])
except Exception:
    pass
PY
}

# True if version $1 is strictly newer than version $2.
# Numeric per component; missing components count as 0 (0.7 == 0.7.0).
version_newer() {
  local a b i x y
  IFS=. read -r -a a <<<"$1"
  IFS=. read -r -a b <<<"$2"
  for ((i = 0; i < ${#a[@]} || i < ${#b[@]}; i++)); do
    x="${a[i]:-0}"; y="${b[i]:-0}"
    x="${x//[^0-9]/}"; y="${y//[^0-9]/}"
    x="${x:-0}"; y="${y:-0}"
    if ((10#$x > 10#$y)); then return 0; fi
    if ((10#$x < 10#$y)); then return 1; fi
  done
  return 1
}

files=("$@")
if [[ ${#files[@]} -eq 0 ]]; then
  shopt -s nullglob
  files=("$ROOT"/plasmoids/*/metadata.json)
  shopt -u nullglob
fi
if [[ ${#files[@]} -eq 0 ]]; then
  echo "check-downgrade: no plasmoid metadata found under $ROOT/plasmoids." >&2
  exit 2
fi

# Plasmoids excluded from install/update by default (see
# scripts/install.sh) must not block an update either; explicit
# metadata arguments (tests, deliberate installs) are always checked.
EXCLUDED_PLASMOIDS=" com.koollook.stt com.koollook.sttclip com.koollook.muhurta com.koollook.hora com.koollook.audioviz "

refused=0
for meta in "${files[@]}"; do
  read -r id repo_version <<<"$(meta_id_version "$meta")"
  if [[ $# -eq 0 && "${KOOLLOOK_INCLUDE_EXCLUDED:-0}" != 1 \
        && "$EXCLUDED_PLASMOIDS" == *" $id "* ]]; then
    continue
  fi
  if [[ -z "${id:-}" || -z "${repo_version:-}" ]]; then
    echo "check-downgrade: cannot read Id/Version from $meta." >&2
    exit 2
  fi
  installed_meta="$DATA_HOME/plasma/plasmoids/$id/metadata.json"
  [[ -f "$installed_meta" ]] || continue
  read -r _ installed_version <<<"$(meta_id_version "$installed_meta")"
  [[ -n "${installed_version:-}" ]] || continue
  if version_newer "$installed_version" "$repo_version"; then
    echo "Refusing to downgrade $id: installed $installed_version is newer than this copy's $repo_version." >&2
    echo "  Nothing was changed. Update this checkout first (git pull), or," >&2
    echo "  to downgrade on purpose, remove the installed widget and rerun:" >&2
    echo "    kpackagetool6 -t Plasma/Applet -r $id" >&2
    refused=1
  fi
done

exit "$refused"
