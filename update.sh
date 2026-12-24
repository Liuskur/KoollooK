#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
# Easy update for the KoollooK all-in-one install: refuse dirty
# tracked changes, pull fast-forward only, print old -> new version
# and the changelog since the old version, reinstall everything.
# Usage: bash update.sh [--restart|--no-restart] [extra installer args...]
#   --restart     restart plasmashell after install, without asking
#   --no-restart  never restart; do it yourself when it suits you
#   (neither)     ask on a terminal; default to not restarting
#   --include-excluded  also install the plasmoids excluded by
#                 default (stt, sttclip, muhurta, hora, audioviz);
#                 KOOLLOOK_INCLUDE_EXCLUDED=1 does the same
# Extra args are passed to scripts/install.sh.
set -euo pipefail
cd "$(dirname "$0")"

# Widgets install into the desktop user's ~/.local; as root they
# would land in root's home and the real desktop would never see them.
if [ "$(id -u)" -eq 0 ]; then
    echo "Error: run update.sh as the user whose desktop shows the widgets, without sudo." >&2
    exit 1
fi

# Preflight: fail here with a clear name, not mid-install.
missing=()
for tool in git python3 kpackagetool6; do
    command -v "$tool" >/dev/null 2>&1 || missing+=("$tool")
done
if [ "${#missing[@]}" -gt 0 ]; then
    echo "Error: missing required tool(s): ${missing[*]}" >&2
    echo "KoollooK needs a Plasma 6 desktop (kpackagetool6) plus git and python3." >&2
    exit 1
fi

if [ ! -d .git ]; then
    echo "Error: update.sh must run from a git clone of KoollooK." >&2
    echo "Clone: git clone git@github.com:Liuskur/KoollooK.git" >&2
    exit 1
fi
if ! git diff --quiet || ! git diff --cached --quiet; then
    echo "Error: tracked files have local changes; commit or stash first." >&2
    git status --short
    exit 1
fi

RESTART=ask
ARGS=()
for arg in "$@"; do
    case "$arg" in
        --restart) RESTART=yes ;;
        --no-restart) RESTART=no ;;
        --include-excluded) export KOOLLOOK_INCLUDE_EXCLUDED=1; ARGS+=("$arg") ;;
        *) ARGS+=("$arg") ;;
    esac
done

version() {
    local v="0.0.0"
    [ -f VERSION ] && v="$(tr -d '[:space:]' < VERSION)"
    echo "${v}+g$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
}

OLD="$(version)"
OLD_VER=""
[ -f VERSION ] && OLD_VER="$(tr -d '[:space:]' < VERSION)"
# Explicit origin + branch: branch upstream may point elsewhere
# (Queen had origin2); Rait directed updates pull from origin.
BRANCH="$(git branch --show-current)"
[ -n "$BRANCH" ] || BRANCH=main
git pull --ff-only origin "$BRANCH"
NEW="$(version)"
echo "KoollooK all-in-one: $OLD -> $NEW"

# What changed since the version this checkout was on: CHANGELOG
# sections above the old version's heading (Unreleased included).
if [ -n "$OLD_VER" ] && [ -f CHANGELOG.md ]; then
    awk -v old="$OLD_VER" '
        /^## / { if ($2 == old) exit; show = 1 }
        show { print }
    ' CHANGELOG.md
    echo
fi

# A store update may have installed a newer plasmoid than this
# checkout carries; refuse to put the older files back.
bash scripts/check-downgrade.sh

# Decide before installing: scripts/install.sh reloads plasmashell
# itself unless KOOLLOOK_NO_RELOAD=1, so --no-restart must reach it.
if [ "$RESTART" = ask ]; then
    if [ -t 0 ]; then
        echo "Plasma keeps running the old widget code until plasmashell restarts."
        read -r -p "Restart plasmashell after installing? [y/N] " answer || answer=""
        case "$answer" in
            [yY]*) RESTART=yes ;;
            *) RESTART=no ;;
        esac
    else
        RESTART=no
    fi
fi
if [ "$RESTART" = no ]; then
    export KOOLLOOK_NO_RELOAD=1
fi

# bash explicitly: snapshot pushes do not preserve executable bits.
bash scripts/install.sh "${ARGS[@]+"${ARGS[@]}"}"

if [ "$RESTART" = no ]; then
    echo "Restart plasmashell when it suits you to load the new version:"
    echo "    kquitapp6 plasmashell; kstart plasmashell"
fi
echo "KoollooK updated to $NEW"
