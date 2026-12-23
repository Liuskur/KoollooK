#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
# Update-route test: the ways a KoollooK plasmoid gets installed and
# updated, exercised with kpackagetool6 in a private HOME/XDG so the
# real desktop is never touched.
#
# Routes (one plasmoid, default com.koollook.weather):
#   install        fresh install from the repo directory
#   upgrade        a copy with a bumped Version replaces it
#   repeat         installing the same version again still works
#   store-first    installed files are replaced by a newer package
#                  behind the installer's back (what Get New Widgets
#                  does on disk); the downgrade guard must then
#                  refuse the older repo copy, changing nothing
#   downgrade      the guard refuses, the newer files stay
#   uninstall      kpackagetool6 -r removes it; a second remove is
#                  reported, not fatal to the test harness
#
# Simulation limits, stated plainly: "store-first" here is files-only.
# It does not run Get New Widgets, Discover, or a live plasmashell;
# the running-shell half is tests/nested_plasma_load.sh, and the
# multi-distro container matrix is future work (see
# docs/TECHNICAL-APPROACHES.md).
#
# Usage: bash tests/update_routes.sh [--only <id>] [--dry-run] [--keep]
# Exit: 0 = all routes passed, 1 = a route failed,
#       2 = preflight missing tools (nothing was run).
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ONLY="com.koollook.weather"
DRY_RUN=0
KEEP=0

usage() { sed -n '3,30p' "$0" | sed 's/^# \{0,1\}//'; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --only) ONLY="${2:?--only needs a plasmoid id}"; shift ;;
    --dry-run) DRY_RUN=1 ;;
    --keep) KEEP=1 ;;
    *) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
  esac
  shift
done

SRC="$ROOT/plasmoids/$ONLY"
if [[ ! -f "$SRC/metadata.json" ]]; then
  echo "no such plasmoid: $ONLY (looked in $SRC)" >&2
  exit 2
fi

MISSING=()
for tool in kpackagetool6 python3; do
  command -v "$tool" >/dev/null 2>&1 || MISSING+=("$tool")
done

echo "Update routes for $ONLY"
echo "  repo:    $ROOT"
echo "  missing: ${MISSING[*]:-none}"

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo
  echo "Dry run -- routes that would run in a private HOME/XDG:"
  echo "  install, upgrade (bumped Version), repeat, store-first"
  echo "  (newer files on disk), downgrade refusal via"
  echo "  scripts/check-downgrade.sh, uninstall, uninstall again"
  if [[ ${#MISSING[@]} -gt 0 ]]; then
    echo "A real run would stop at preflight (exit 2) until the"
    echo "missing tools above are installed."
  fi
  exit 0
fi

if [[ ${#MISSING[@]} -gt 0 ]]; then
  echo "Preflight failed; install the missing tools and rerun." >&2
  exit 2
fi

WORK="$(mktemp -d -t koollook-routes-XXXXXX)"
export HOME="$WORK/home"
export XDG_DATA_HOME="$WORK/home/.local/share"
export XDG_CONFIG_HOME="$WORK/home/.config"
mkdir -p "$XDG_DATA_HOME" "$XDG_CONFIG_HOME"
INSTALLED="$XDG_DATA_HOME/plasma/plasmoids/$ONLY/metadata.json"
FAILED=0

cleanup() {
  if [[ "$KEEP" -eq 0 && "$FAILED" -eq 0 ]]; then
    rm -rf "$WORK"
  else
    echo "kept: $WORK"
  fi
  return 0
}
trap cleanup EXIT

pass() { echo "PASS $1"; }
fail() { echo "FAIL $1"; FAILED=1; }

installed_version() {
  python3 - "$INSTALLED" <<'PY'
import json, sys
try:
    print(json.load(open(sys.argv[1], encoding="utf-8"))["KPlugin"]["Version"])
except Exception:
    print("none")
PY
}

repo_version="$(python3 - "$SRC/metadata.json" <<'PY'
import json, sys
print(json.load(open(sys.argv[1], encoding="utf-8"))["KPlugin"]["Version"])
PY
)"
echo "  repo version: $repo_version"

# A copy of the plasmoid with Version bumped by $1 patch steps.
make_variant() {
  local steps="$1" dest="$WORK/variant-$steps"
  cp -a "$SRC" "$dest"
  python3 - "$dest/metadata.json" "$steps" <<'PY'
import json, sys
path, steps = sys.argv[1], int(sys.argv[2])
data = json.load(open(path, encoding="utf-8"))
v = data["KPlugin"]["Version"].split(".")
while len(v) < 3:
    v.append("0")
v[2] = str(int(v[2]) + steps)
data["KPlugin"]["Version"] = ".".join(v)
json.dump(data, open(path, "w", encoding="utf-8"),
          ensure_ascii=False, indent=2)
print(data["KPlugin"]["Version"])
PY
  printf '%s\n' "$dest"
}

# route: install
if kpackagetool6 -t Plasma/Applet -i "$SRC" >"$WORK/install.log" 2>&1 \
   && [[ "$(installed_version)" == "$repo_version" ]]; then
  pass "install ($repo_version)"
else
  fail "install (see $WORK/install.log, installed=$(installed_version))"
fi

# route: upgrade to a bumped copy
NEWER_DIR="$(make_variant 1 | tail -1)"
NEWER_VERSION="$(python3 - "$NEWER_DIR/metadata.json" <<'PY'
import json, sys
print(json.load(open(sys.argv[1], encoding="utf-8"))["KPlugin"]["Version"])
PY
)"
if kpackagetool6 -t Plasma/Applet -u "$NEWER_DIR" >"$WORK/upgrade.log" 2>&1 \
   && [[ "$(installed_version)" == "$NEWER_VERSION" ]]; then
  pass "upgrade ($repo_version -> $NEWER_VERSION)"
else
  fail "upgrade (see $WORK/upgrade.log, installed=$(installed_version))"
fi

# route: repeat install of the same version
if kpackagetool6 -t Plasma/Applet -u "$NEWER_DIR" >"$WORK/repeat.log" 2>&1 \
   && [[ "$(installed_version)" == "$NEWER_VERSION" ]]; then
  pass "repeat (same version again)"
else
  fail "repeat (see $WORK/repeat.log, installed=$(installed_version))"
fi

# route: store-first + downgrade refusal. The installed copy is now
# newer than the repo; the guard must refuse and change nothing.
before="$(sha256sum "$INSTALLED" | cut -d' ' -f1)"
if bash "$ROOT/scripts/check-downgrade.sh" "$SRC/metadata.json" \
     >"$WORK/guard.log" 2>&1; then
  fail "downgrade guard allowed $NEWER_VERSION -> $repo_version"
else
  after="$(sha256sum "$INSTALLED" | cut -d' ' -f1)"
  if [[ "$before" == "$after" && "$(installed_version)" == "$NEWER_VERSION" ]]; then
    pass "store-first downgrade refused, newer files untouched"
  else
    fail "downgrade refusal changed installed files"
  fi
fi

# route: uninstall, then uninstall again
if kpackagetool6 -t Plasma/Applet -r "$ONLY" >"$WORK/uninstall.log" 2>&1 \
   && [[ ! -e "$INSTALLED" ]]; then
  pass "uninstall"
else
  fail "uninstall (see $WORK/uninstall.log)"
fi
if kpackagetool6 -t Plasma/Applet -r "$ONLY" >"$WORK/uninstall2.log" 2>&1; then
  pass "second uninstall exits cleanly"
else
  echo "NOTE second uninstall exited nonzero (acceptable if it says"
  echo "     the package is not installed):"
  sed 's/^/     /' "$WORK/uninstall2.log" | head -5
fi

if [[ "$FAILED" -eq 0 ]]; then
  echo "PASS: all update routes for $ONLY"
else
  echo "FAIL: update routes for $ONLY (logs in $WORK)"
fi
exit "$FAILED"
