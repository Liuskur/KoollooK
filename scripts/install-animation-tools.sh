#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
# Install the surveyed DJänk animation tools on CachyOS from the
# single-source manifest shared/animation-tools/tools.json (verified
# package names only; see docs/ANIMATION-TOOLS.md). Native packages
# only. Source order: a pacman repo package is preferred most; AUR
# is very much accepted and is opted for when a tool is AUR-only or
# clearly better/newer there, including in core when it is the best
# fit. Install order follows that: repo batch via pacman first, AUR
# batch via the helper second. AUR packages build from PKGBUILDs,
# so review them when the helper shows them, as with any AUR install.
#
# Run as your normal user, never as root: repo packages go through
# sudo pacman, AUR packages through your helper (paru or yay,
# detected, never assumed) running as you. Invoke via bash; snapshot
# pushes do not preserve exec bits.
set -uo pipefail

VALID_GROUPS="core vector raster 3d video runtime helpers all"

usage() {
    cat <<'EOF'
Usage: bash scripts/install-animation-tools.sh [options]

Install DJänk animation tools on CachyOS (native packages only,
from shared/animation-tools/tools.json). Run as your normal user,
never as root: repo packages use sudo pacman internally, AUR
packages use a detected helper (paru or yay) as your user. Repo
packages install first, AUR packages second: a repo package is
preferred most, AUR is opted for when a tool is AUR-only or clearly
better/newer there. AUR packages build from PKGBUILDs; review them
when the helper shows them, as with any AUR install.

Selection (default: --core; --list/--check default to everything):
  --core            Core DJänk pipeline set (default for install)
  --all             Core plus every optional verified tool
  --group NAME      One group: core vector raster 3d video runtime
                    helpers all (repeatable, selections union)

Modes (default: install):
  --list            Table of tool/package/origin/groups/purpose
  --check           Installed/missing per package (pacman -Q);
                    exit 1 if anything selected is missing
  --dry-run         Print the exact commands, change nothing
  --yes, -y         Skip the confirmation prompt (the package
                    manager still shows its own prompt)
  --log FILE        Log file (default:
                    ${XDG_STATE_HOME:-~/.local/state}/koollook/install-animation-tools.log;
                    install mode only, never written by --dry-run)
  --help, -h        This help

Already-installed packages are skipped (pacman -Q). Installs run as
one batch per origin; if a batch fails it is retried package by
package so failures are named in the summary, and the exit code is
nonzero if anything failed.

Environment:
  KOOLLOOK_TOOLS_MANIFEST   Manifest path override (tests/fixtures)
  KOOLLOOK_AUR_HELPER       Helper command to use, or "none" to
                            force no helper (default: detect paru,
                            then yay; a helper is never bootstrapped)
EOF
}

die() { echo "Error: $*" >&2; exit 1; }

# Transient DJänk avatar state (working-waiting while waiting for
# confirmation, making-something during install, milestone-level-up
# on success). Only when the assistant helper is already installed
# (opt-in respected), never fatal, KOOLLOOK_DJANK_NO_STATE=1 off.
djank_state() {
    [ "${KOOLLOOK_DJANK_NO_STATE:-0}" = "1" ] && return 0
    local helper="${XDG_DATA_HOME:-$HOME/.local/share}/koollook/djank-assistant/djank-assistant.py"
    if [ -f "$helper" ] && command -v python3 >/dev/null 2>&1; then
        python3 "$helper" state "$1" --ttl "${2:-30}" >/dev/null 2>&1 || true
    elif [ -x "$HOME/.local/bin/djank-assistant" ]; then
        "$HOME/.local/bin/djank-assistant" state "$1" --ttl "${2:-30}" >/dev/null 2>&1 || true
    fi
}

MODE="install"
MODE_SET=0
ASSUME_YES=0
LOG_FILE=""
SELECT_GROUPS=()
EXPLICIT_SELECTION=0

set_mode() {
    if [ "$MODE_SET" -eq 1 ] && [ "$MODE" != "$1" ]; then
        echo "Error: conflicting modes --$MODE and --$1." >&2
        exit 2
    fi
    MODE="$1"
    MODE_SET=1
}

add_group() {
    local g
    for g in $VALID_GROUPS; do
        if [ "$g" = "$1" ]; then
            SELECT_GROUPS+=("$1")
            EXPLICIT_SELECTION=1
            return 0
        fi
    done
    echo "Error: unknown group '$1' (valid: $VALID_GROUPS)." >&2
    exit 2
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --help|-h) usage; exit 0 ;;
        --list) set_mode list ;;
        --check) set_mode check ;;
        --dry-run) set_mode dry-run ;;
        --core) add_group core ;;
        --all) add_group all ;;
        --group)
            [ "$#" -ge 2 ] || { echo "Error: --group needs a name." >&2; exit 2; }
            add_group "$2"; shift ;;
        --group=*) add_group "${1#--group=}" ;;
        --yes|-y) ASSUME_YES=1 ;;
        --log)
            [ "$#" -ge 2 ] || { echo "Error: --log needs a path." >&2; exit 2; }
            LOG_FILE="$2"; shift ;;
        --log=*) LOG_FILE="${1#--log=}" ;;
        *) echo "Error: unknown option '$1' (see --help)." >&2; exit 2 ;;
    esac
    shift
done

# Never root: sudo is used internally for repo packages, and an AUR
# helper must run as the user. The env override exists only so tests
# can run in a root VM against stubbed commands and a temp HOME.
if [ "${EUID:-$(id -u)}" -eq 0 ] && [ "${KOOLLOOK_ANIMATION_ALLOW_ROOT:-0}" != "1" ]; then
    die "refusing to run as root. Run as your normal user; the script uses sudo for repo packages and your AUR helper as you."
fi

command -v python3 >/dev/null 2>&1 || die "python3 not found (needed to read the tools manifest)."

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
MANIFEST="${KOOLLOOK_TOOLS_MANIFEST:-$SCRIPT_DIR/../shared/animation-tools/tools.json}"
[ -f "$MANIFEST" ] || die "manifest not found: $MANIFEST"

if [ "$EXPLICIT_SELECTION" -eq 0 ]; then
    if [ "$MODE" = "list" ] || [ "$MODE" = "check" ]; then
        SELECT_GROUPS=(all)
    else
        SELECT_GROUPS=(core)
    fi
fi
SELECTION_DESC="${SELECT_GROUPS[*]}"

# Read + validate the manifest (deterministic check before any
# package manager runs) and emit selected entries as TSV.
ENTRIES="$(python3 - "$MANIFEST" "${SELECT_GROUPS[@]}" <<'PY'
import json
import re
import sys

manifest_path, wanted = sys.argv[1], set(sys.argv[2:])
valid_groups = {"core", "vector", "raster", "3d", "video", "runtime", "helpers", "all"}
try:
    with open(manifest_path, encoding="utf-8") as fh:
        data = json.load(fh)
except (OSError, ValueError) as exc:
    print(f"Error: cannot read manifest {manifest_path}: {exc}", file=sys.stderr)
    sys.exit(1)
tools = data.get("tools") if isinstance(data, dict) else None
if not isinstance(tools, list) or not tools:
    print("Error: manifest has no tools list.", file=sys.stderr)
    sys.exit(1)
seen = set()
for entry in tools:
    try:
        tool = entry["tool"]
        package = entry["package"]
        origin = entry["origin"]
        groups = entry["groups"]
        purpose = entry["purpose"]
        licence = entry["licence"]
        verified = entry["verified"]
    except (KeyError, TypeError) as exc:
        print(f"Error: manifest entry missing field: {entry!r} ({exc})", file=sys.stderr)
        sys.exit(1)
    if verified is not True:
        print(f"Error: manifest entry not verified: {package}", file=sys.stderr)
        sys.exit(1)
    if origin not in ("repo", "aur"):
        print(f"Error: manifest entry {package} has bad origin {origin!r}", file=sys.stderr)
        sys.exit(1)
    if not isinstance(groups, list) or not groups or not set(groups) <= valid_groups:
        print(f"Error: manifest entry {package} has bad groups {groups!r}", file=sys.stderr)
        sys.exit(1)
    if not re.fullmatch(r"[a-z0-9@._+-]+", package):
        print(f"Error: manifest entry has bad package name {package!r}", file=sys.stderr)
        sys.exit(1)
    if package in seen:
        print(f"Error: duplicate package in manifest: {package}", file=sys.stderr)
        sys.exit(1)
    seen.add(package)
    if "all" in wanted or wanted & set(groups):
        fields = [tool, package, origin, ",".join(groups), purpose, licence]
        print("\t".join(str(f).replace("\t", " ").replace("\n", " ") for f in fields))
PY
)" || die "manifest validation failed: $MANIFEST"
[ -n "$ENTRIES" ] || die "no tools selected by: $SELECTION_DESC"

TOOLS=(); PACKAGES=(); ORIGINS=(); GROUPS_CSV=(); PURPOSES=(); LICENCES=()
while IFS=$'\t' read -r tool package origin groups purpose licence; do
    TOOLS+=("$tool"); PACKAGES+=("$package"); ORIGINS+=("$origin")
    GROUPS_CSV+=("$groups"); PURPOSES+=("$purpose"); LICENCES+=("$licence")
done <<< "$ENTRIES"

if [ "$MODE" = "list" ]; then
    printf '%-24s %-24s %-6s %-28s %s\n' "TOOL" "PACKAGE" "ORIGIN" "GROUPS" "PURPOSE"
    for i in "${!PACKAGES[@]}"; do
        printf '%-24s %-24s %-6s %-28s %s\n' \
            "${TOOLS[$i]}" "${PACKAGES[$i]}" "${ORIGINS[$i]}" "${GROUPS_CSV[$i]}" "${PURPOSES[$i]}"
    done
    exit 0
fi

HAVE_PACMAN=0
command -v pacman >/dev/null 2>&1 && HAVE_PACMAN=1

# Prints "name version" via pacman -Q; fails when not installed.
installed_version() {
    [ "$HAVE_PACMAN" -eq 1 ] || return 1
    pacman -Q "$1" 2>/dev/null
}

if [ "$MODE" = "check" ]; then
    [ "$HAVE_PACMAN" -eq 1 ] || die "pacman not found; --check needs pacman (CachyOS/Arch)."
    missing=()
    printf '%-10s %-24s %-18s %-6s %s\n' "STATUS" "PACKAGE" "VERSION" "ORIGIN" "TOOL"
    for i in "${!PACKAGES[@]}"; do
        if out="$(installed_version "${PACKAGES[$i]}")"; then
            version="${out##* }"
            printf '%-10s %-24s %-18s %-6s %s\n' \
                "installed" "${PACKAGES[$i]}" "$version" "${ORIGINS[$i]}" "${TOOLS[$i]}"
        else
            printf '%-10s %-24s %-18s %-6s %s\n' \
                "missing" "${PACKAGES[$i]}" "-" "${ORIGINS[$i]}" "${TOOLS[$i]}"
            missing+=("${PACKAGES[$i]}")
        fi
    done
    echo "Selection: $SELECTION_DESC (${#PACKAGES[@]} packages, ${#missing[@]} missing)"
    [ "${#missing[@]}" -eq 0 ] || exit 1
    exit 0
fi

# Install / dry-run: split the selection into already-installed and
# to-install, per origin.
ALREADY=(); REPO_TODO=(); AUR_TODO=()
for i in "${!PACKAGES[@]}"; do
    if installed_version "${PACKAGES[$i]}" >/dev/null; then
        ALREADY+=("${PACKAGES[$i]}")
    elif [ "${ORIGINS[$i]}" = "aur" ]; then
        AUR_TODO+=("${PACKAGES[$i]}")
    else
        REPO_TODO+=("${PACKAGES[$i]}")
    fi
done

detect_helper() {
    if [ -n "${KOOLLOOK_AUR_HELPER:-}" ]; then
        [ "$KOOLLOOK_AUR_HELPER" = "none" ] && return 1
        echo "$KOOLLOOK_AUR_HELPER"
        return 0
    fi
    local h
    for h in paru yay; do
        if command -v "$h" >/dev/null 2>&1; then
            echo "$h"
            return 0
        fi
    done
    return 1
}

HELPER=""
if [ "${#AUR_TODO[@]}" -gt 0 ]; then
    HELPER="$(detect_helper)" || HELPER=""
fi

helper_instructions() {
    echo "No AUR helper found (looked for paru, then yay)."
    echo "CachyOS normally ships paru; install paru or yay by your usual route, then re-run."
    echo "This script does not bootstrap a helper."
}

echo "Selection: $SELECTION_DESC"
if [ "${#ALREADY[@]}" -gt 0 ]; then
    echo "Already installed (skipping): ${ALREADY[*]}"
fi
if [ "${#REPO_TODO[@]}" -eq 0 ] && [ "${#AUR_TODO[@]}" -eq 0 ]; then
    echo "Nothing to do: everything selected is already installed."
    exit 0
fi
[ "${#REPO_TODO[@]}" -gt 0 ] && echo "To install (repo): ${REPO_TODO[*]}"
if [ "${#AUR_TODO[@]}" -gt 0 ]; then
    echo "To install (AUR): ${AUR_TODO[*]}"
    echo "AUR packages build from PKGBUILDs; review them when the helper shows them, as with any AUR install."
fi

if [ "$MODE" = "dry-run" ]; then
    echo "Dry run, exact commands (nothing will be changed):"
    if [ "${#REPO_TODO[@]}" -gt 0 ]; then
        echo "sudo pacman -S --needed ${REPO_TODO[*]}"
    fi
    if [ "${#AUR_TODO[@]}" -gt 0 ]; then
        if [ -n "$HELPER" ]; then
            echo "$HELPER -S --needed ${AUR_TODO[*]}"
        else
            helper_instructions
            echo "# after installing a helper, e.g.:"
            echo "paru -S --needed ${AUR_TODO[*]}"
            exit 1
        fi
    fi
    exit 0
fi

if [ "${#REPO_TODO[@]}" -gt 0 ] && [ "$HAVE_PACMAN" -eq 0 ]; then
    die "pacman not found; repo packages need pacman (CachyOS/Arch)."
fi

if [ "$ASSUME_YES" -ne 1 ]; then
    djank_state working-waiting 60
    printf 'Proceed with the install above? [y/N] '
    read -r answer || answer=""
    case "$answer" in
        y|Y|yes|YES|Yes) ;;
        *) echo "Aborted; nothing installed."; exit 1 ;;
    esac
fi

# Log (install mode only).
LOG_PATH="${LOG_FILE:-${XDG_STATE_HOME:-$HOME/.local/state}/koollook/install-animation-tools.log}"
if mkdir -p "$(dirname "$LOG_PATH")" 2>/dev/null && touch "$LOG_PATH" 2>/dev/null; then
    :
else
    echo "Warning: cannot write log file $LOG_PATH; continuing without a log." >&2
    LOG_PATH=""
fi
log_line() {
    [ -n "$LOG_PATH" ] || return 0
    printf '%s %s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$*" >> "$LOG_PATH" || true
}
say() { echo "$*"; log_line "$*"; }

djank_state making-something 600
log_line "install-animation-tools selection=$SELECTION_DESC already=${ALREADY[*]:-} repo=${REPO_TODO[*]:-} aur=${AUR_TODO[*]:-} helper=${HELPER:-none}"

SUCCEEDED=(); FAILED=()

# One batch per origin; on batch failure retry package by package so
# the summary names exactly what failed instead of aborting silently.
run_batch() {
    local origin="$1"; shift
    local pkgs=("$@")
    local cmd=()
    if [ "$origin" = "repo" ]; then
        cmd=(sudo pacman -S --needed "${pkgs[@]}")
    else
        cmd=("$HELPER" -S --needed "${pkgs[@]}")
    fi
    say "+ ${cmd[*]}"
    if "${cmd[@]}"; then
        SUCCEEDED+=("${pkgs[@]}")
        return 0
    fi
    if [ "${#pkgs[@]}" -eq 1 ]; then
        say "Failed: ${pkgs[0]}"
        FAILED+=("${pkgs[0]}")
        return 1
    fi
    say "Batch failed; retrying individually to isolate the failure."
    local pkg single=()
    for pkg in "${pkgs[@]}"; do
        if [ "$origin" = "repo" ]; then
            single=(sudo pacman -S --needed "$pkg")
        else
            single=("$HELPER" -S --needed "$pkg")
        fi
        say "+ ${single[*]}"
        if "${single[@]}"; then
            SUCCEEDED+=("$pkg")
        else
            say "Failed: $pkg"
            FAILED+=("$pkg")
        fi
    done
    return 1
}

[ "${#REPO_TODO[@]}" -gt 0 ] && run_batch repo "${REPO_TODO[@]}"
if [ "${#AUR_TODO[@]}" -gt 0 ]; then
    if [ -n "$HELPER" ]; then
        run_batch aur "${AUR_TODO[@]}"
    else
        helper_instructions
        log_line "no AUR helper found; not installed: ${AUR_TODO[*]}"
        FAILED+=("${AUR_TODO[@]}")
    fi
fi

echo "Summary (selection: $SELECTION_DESC):"
[ "${#ALREADY[@]}" -gt 0 ] && echo "  already installed: ${ALREADY[*]}"
[ "${#SUCCEEDED[@]}" -gt 0 ] && echo "  installed: ${SUCCEEDED[*]}"
if [ "${#FAILED[@]}" -gt 0 ]; then
    echo "  failed: ${FAILED[*]}"
fi
[ -n "$LOG_PATH" ] && echo "Log: $LOG_PATH"
log_line "summary already=${ALREADY[*]:-} installed=${SUCCEEDED[*]:-} failed=${FAILED[*]:-}"

if [ "${#FAILED[@]}" -ne 0 ]; then
    djank_state working-waiting 30
    exit 1
fi
djank_state milestone-level-up 30
exit 0
