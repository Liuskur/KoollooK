#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
# Easy update for the KoollooK all-in-one install, same pattern as the
# Digital Clock update.sh: refuse dirty tracked changes, pull
# fast-forward only, print old -> new version, reinstall everything.
# Usage: bash update.sh [--restart] [extra installer args...]
#   --restart   restart plasmashell after install
# Extra args are passed to scripts/install.sh.
set -euo pipefail
cd "$(dirname "$0")"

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

version() {
    local v="0.0.0"
    [ -f VERSION ] && v="$(tr -d '[:space:]' < VERSION)"
    echo "${v}+g$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
}

OLD="$(version)"
git pull --ff-only
NEW="$(version)"
echo "KoollooK all-in-one: $OLD -> $NEW"

RESTART=0
ARGS=()
for arg in "$@"; do
    if [ "$arg" = "--restart" ]; then
        RESTART=1
    else
        ARGS+=("$arg")
    fi
done

# bash explicitly: snapshot pushes do not preserve executable bits.
bash scripts/install.sh "${ARGS[@]}"

if [ "$RESTART" = 1 ]; then
    if command -v kquitapp6 >/dev/null && command -v kstart >/dev/null; then
        kquitapp6 plasmashell || true
        kstart plasmashell >/dev/null 2>&1 || true
    else
        echo "Note: kquitapp6/kstart not found; restart plasmashell manually."
    fi
fi
echo "KoollooK updated to $NEW"
