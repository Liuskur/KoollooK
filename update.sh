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
# === TEMPORARY: DJänk animation cleanup (2026-12-27) BEGIN ===
# One-time cleanup, Rait 2026-12-27: the GitHub connector deletes one
# file per commit, so this block makes the Queen update do the whole
# removal as ONE commit, then strips itself from update.sh in that
# same commit. Mascot art (theme/mascot) is never touched.
# Self-editing safety: first entry re-execs a copy of this script
# (.update-cleanup-tmp.sh, untracked) so bash never reads update.sh
# while the block rewrites it; after the cleanup commit it execs the
# cleaned update.sh with the original args to finish the update.
if [ "${KOOLLOOK_DJANK_CLEANUP_STATE:-}" != "done" ]; then
    if [ "${KOOLLOOK_DJANK_CLEANUP_STATE:-}" != "cleanup" ]; then
        cp update.sh .update-cleanup-tmp.sh
        KOOLLOOK_DJANK_CLEANUP_STATE=cleanup exec bash .update-cleanup-tmp.sh "$@"
    fi
    echo "Temporary cleanup: removing DJänk animation work in one commit..."
    DJANK_PATHS=(
        "plasmoids/com.koollook.djankassistant/contents/ui/config/ConfigGeneral.qml"
        "plasmoids/com.koollook.djankassistant/contents/ui/main.qml"
        "plasmoids/com.koollook.djankassistant/metadata.json"
        "scripts/djank-animation-deploy.sh"
        "scripts/djank_animation.py"
        "scripts/generate-djank-poses.py"
        "scripts/install-animation-tools.sh"
        "shared/animation-tools/tools.json"
        "shared/djank-animation/README.md"
        "shared/djank-animation/animations/close-drag.choreo.json"
        "shared/djank-animation/animations/close-drag.lottie.json"
        "shared/djank-animation/animations/idle-thought.choreo.json"
        "shared/djank-animation/animations/idle-thought.lottie.json"
        "shared/djank-animation/animations/minimize-drag.choreo.json"
        "shared/djank-animation/animations/minimize-drag.lottie.json"
        "shared/djank-animation/animations/notification-delivery.choreo.json"
        "shared/djank-animation/animations/notification-delivery.lottie.json"
        "shared/djank-animation/animations/peek.choreo.json"
        "shared/djank-animation/animations/peek.lottie.json"
        "shared/djank-animation/animations/pop-in.choreo.json"
        "shared/djank-animation/animations/pop-in.lottie.json"
        "shared/djank-animation/avatar-animations.json"
        "shared/djank-animation/editor/CMakeLists.txt"
        "shared/djank-animation/editor/qml/AvatarPlayer.qml"
        "shared/djank-animation/editor/qml/Main.qml"
        "shared/djank-animation/editor/qml/choreo.js"
        "shared/djank-animation/editor/src/main.cpp"
        "shared/djank-animation/mascot/CMakeLists.txt"
        "shared/djank-animation/mascot/README.md"
        "shared/djank-animation/mascot/koollook-djank-mascot.service"
        "shared/djank-animation/mascot/org.koollook.DjankMascot.service"
        "shared/djank-animation/mascot/org.koollook.DjankMascot.xml"
        "shared/djank-animation/mascot/qml/AvatarPlayer.qml"
        "shared/djank-animation/mascot/qml/Main.qml"
        "shared/djank-animation/mascot/src/main.cpp"
        "shared/djank-animation/poses/deliver-sunglasses.svg"
        "shared/djank-animation/poses/deliver.svg"
        "shared/djank-animation/poses/drag-sunglasses.svg"
        "shared/djank-animation/poses/drag.svg"
        "shared/djank-animation/poses/grab-sunglasses.svg"
        "shared/djank-animation/poses/grab.svg"
        "shared/djank-animation/poses/idle-sunglasses.svg"
        "shared/djank-animation/poses/idle.svg"
        "shared/djank-animation/poses/peek-sunglasses.svg"
        "shared/djank-animation/poses/peek.svg"
        "shared/djank-animation/poses/sleep-sunglasses.svg"
        "shared/djank-animation/poses/sleep.svg"
        "shared/djank-animation/poses/think-sunglasses.svg"
        "shared/djank-animation/poses/think.svg"
        "shared/djank-animation/poses/wave-sunglasses.svg"
        "shared/djank-animation/poses/wave.svg"
        "shared/djank-animation/thoughts.json"
        "shared/djank-assistant/PROTOCOL.md"
        "shared/djank-assistant/README.md"
        "shared/djank-assistant/djank-assistant-autostart.desktop"
        "shared/djank-assistant/djank-assistant.py"
        "shared/djank-assistant/djank-assistant.service"
        "shared/djank-assistant/org.koollook.DjankAssistant.service"
        "shared/djank-assistant/org.koollook.DjankAssistant.xml"
        "tests/test_djank_animation.py"
        "tests/test_djank_assistant.py"
        "tests/test_djank_avatar.py"
        "tests/test_djank_deploy.py"
        "tests/test_djank_kwin.py"
        "tests/test_djank_mascot.py"
        "tests/test_install_animation_tools.py"
        "theme/look-and-feel/org.koollook.desktop/contents/splash/DjankSplashAvatar.qml"
        "theme/look-and-feel/org.koollook.light.desktop/contents/splash/DjankSplashAvatar.qml"
    )
    DJANK_PRESENT="$(git ls-files -- "${DJANK_PATHS[@]}" | wc -l)"
    DJANK_PRESENT="$(echo "$DJANK_PRESENT" | tr -d '[:space:]')"
    echo "Temporary cleanup: $DJANK_PRESENT animation file(s) still tracked."
    # Strip this block from update.sh into a candidate, validate it
    # before touching the tree.
    DJANK_CLEANED="$(mktemp)"
    awk '
        /^# === TEMPORARY: DJänk animation cleanup .* BEGIN ===$/ { skip = 1; next }
        /^# === TEMPORARY: DJänk animation cleanup END ===$/ { skip = 0; next }
        !skip { print }
    ' update.sh > "$DJANK_CLEANED"
    if grep -q "TEMPORARY: DJänk animation cleanup" "$DJANK_CLEANED" || ! bash -n "$DJANK_CLEANED"; then
        echo "Error: temporary cleanup could not strip itself from update.sh; aborting update." >&2
        echo "Nothing was changed. Recovery: git status; then re-run: bash update.sh --restart" >&2
        rm -f "$DJANK_CLEANED" .update-cleanup-tmp.sh
        exit 1
    fi
    if [ "$DJANK_PRESENT" -gt 0 ]; then
        git rm -q --ignore-unmatch -- "${DJANK_PATHS[@]}"
    fi
    cat "$DJANK_CLEANED" > update.sh
    rm -f "$DJANK_CLEANED"
    git add update.sh
    if git diff --cached --quiet; then
        echo "Temporary cleanup: nothing to commit; continuing update."
    else
        echo "Temporary cleanup: committing deletions + update.sh self-removal..."
        if ! git commit -q -m "Remove DJänk animation work (to be reworked later)"; then
            echo "Error: temporary cleanup commit failed; aborting update." >&2
            echo "Deletions and the cleaned update.sh are staged. Recovery:" >&2
            echo "  git status" >&2
            echo "  git commit -m 'Remove DJänk animation work (to be reworked later)'" >&2
            echo "  git push origin $BRANCH" >&2
            echo "  bash update.sh --restart" >&2
            rm -f .update-cleanup-tmp.sh
            exit 1
        fi
        echo "Temporary cleanup: pushing one commit to origin $BRANCH..."
        if ! git push origin "$BRANCH"; then
            echo "Error: temporary cleanup push failed; aborting update." >&2
            echo "The cleanup commit exists locally. Recovery:" >&2
            echo "  git pull --rebase origin $BRANCH" >&2
            echo "  git push origin $BRANCH" >&2
            echo "  bash update.sh --restart" >&2
            rm -f .update-cleanup-tmp.sh
            exit 1
        fi
        echo "Temporary cleanup: done, one commit pushed. Continuing update..."
    fi
    rm -f .update-cleanup-tmp.sh
    KOOLLOOK_DJANK_CLEANUP_STATE=done exec bash update.sh "$@"
fi
# === TEMPORARY: DJänk animation cleanup END ===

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
