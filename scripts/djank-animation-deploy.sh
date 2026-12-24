#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
# Deploy tool for the DJänk animation stack: KWin effect, optional KWin
# helper script, assistant plasmoid, animation bundle and (opt-in) the
# D-Bus assistant service. Also the dev loop around them: build,
# preview, edit (Qt editor / Glaxnimate / Inkscape / Krita) and watch.
#
# Usage: bash scripts/djank-animation-deploy.sh <command> [options]
#   (bash explicitly: snapshot pushes do not preserve executable bits)
#
# Hygiene (docs/TECHNICAL-APPROACHES.md §4): refuse root (everything
# installs into the desktop user's XDG dirs), preflight tools by name,
# downgrade refusal before changing anything, --dry-run prints the
# plan and writes nothing, backup before install + rollback, and no
# shell/compositor restart is ever forced -- KWin is only asked to
# reconfigure, and only when config was actually written.
#
# Environment overrides (tests use these; humans normally need none):
#   KOOLLOOK_DJANK_ROOT       repo root (default: this script's repo)
#   KOOLLOOK_DJANK_NO_CONFIG  1 = never write kwinrc
#   KOOLLOOK_DJANK_NO_DBUS    1 = never ask KWin to reconfigure
#   KOOLLOOK_DJANK_ALLOW_ROOT 1 = allow root (test fixtures in a root
#                             VM with redirected HOME/XDG only)
#   HOME / XDG_DATA_HOME / XDG_CONFIG_HOME / XDG_STATE_HOME as usual.
set -euo pipefail

# --- Fixed interface constants -------------------------------------------
# KWin plugin-enable keys in kwinrc [Plugins]: "<Id>Enabled" for the
# effect and the companion script (docs/DJANK-ANIMATION.md).
EFFECT_ID="koollook_djank"
HELPER_ID="koollook_djank_helper"
KWIN_PLUGIN_KEY="${EFFECT_ID}Enabled"
HELPER_PLUGIN_KEY="${HELPER_ID}Enabled"
PLASMOID_ID="com.koollook.djankassistant"
EFFECT_GROUP="Effect-$EFFECT_ID"
ASSISTANT_DBUS="org.koollook.DjankAssistant.service"
ASSISTANT_UNIT="koollook-djank-assistant.service"
ASSISTANT_DESKTOP="koollook-djank-assistant.desktop"
TOOL_HINT="sudo pacman -S glaxnimate inkscape krita qt6-declarative cmake"

# --- Locations ------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="${KOOLLOOK_DJANK_ROOT:-$(cd "$SCRIPT_DIR/.." && pwd)}"

xdg_dir() { # $1 = env value (may be empty/relative), $2 = HOME-relative fallback
  if [ -n "${1:-}" ]; then
    case "$1" in /*) printf '%s\n' "$1"; return 0 ;; esac
  fi
  if [ -z "${HOME:-}" ]; then
    echo "Error: HOME is not set and no absolute XDG directory was given." >&2
    exit 1
  fi
  printf '%s/%s\n' "$HOME" "$2"
}
DATA_HOME="$(xdg_dir "${XDG_DATA_HOME:-}" ".local/share")"
CONFIG_HOME="$(xdg_dir "${XDG_CONFIG_HOME:-}" ".config")"
STATE_HOME="$(xdg_dir "${XDG_STATE_HOME:-}" ".local/state")"

SRC_EFFECT="$ROOT/kwin/effects/$EFFECT_ID"
SRC_HELPER="$ROOT/kwin/scripts/$HELPER_ID"
SRC_PLASMOID="$ROOT/plasmoids/$PLASMOID_ID"
SRC_BUNDLE="$ROOT/shared/djank-animation"
SRC_ASSISTANT="$ROOT/shared/djank-assistant"
SRC_THOUGHTS="$SRC_BUNDLE/thoughts.json"
# Existing 5-second avatar animations: binaries live only in
# theme/mascot/avatar/ (manifest shared/djank-animation/
# avatar-animations.json); deploy copies the transparent variants
# + still into the bundle, never duplicates them in the repo.
SRC_AVATAR="$ROOT/theme/mascot/avatar"
AVATAR_FILES="waking-transparent.webm working-waiting-transparent.webm making-something-transparent.webm milestone-level-up-transparent.webm idle-connecting-transparent.webm djank-wink-transparent.webm djank-transparent.png"
ANIM_CLI="$ROOT/scripts/djank_animation.py"
BUILD_OUT="${KOOLLOOK_DJANK_BUILD_OUT:-$SRC_BUNDLE/build}"

DST_EFFECT="$DATA_HOME/kwin/effects/$EFFECT_ID"
DST_HELPER="$DATA_HOME/kwin/scripts/$HELPER_ID"
DST_PLASMOID="$DATA_HOME/plasma/plasmoids/$PLASMOID_ID"
DST_BUNDLE="$DATA_HOME/koollook/djank-animation"
DST_ASSISTANT="$DATA_HOME/koollook/djank-assistant"
DST_DBUS_SERVICE="$DATA_HOME/dbus-1/services/$ASSISTANT_DBUS"
DST_UNIT="$CONFIG_HOME/systemd/user/$ASSISTANT_UNIT"
DST_AUTOSTART="$CONFIG_HOME/autostart/$ASSISTANT_DESKTOP"
DST_THOUGHTS="$CONFIG_HOME/koollook/djank-thoughts.json"
DST_AVATAR="$DST_BUNDLE/avatar"
SPLASH_IDS="org.koollook.desktop org.koollook.light.desktop"
SRC_MASCOT="$SRC_BUNDLE/mascot"
DST_MASCOT_BIN="$DATA_HOME/koollook/bin/koollook-djank-mascot"
DST_MASCOT_DBUS="$DATA_HOME/dbus-1/services/org.koollook.DjankMascot.service"
DST_MASCOT_UNIT="$CONFIG_HOME/systemd/user/koollook-djank-mascot.service"
BACKUP_ROOT="$STATE_HOME/koollook/djank-animation-backup"

DRY_RUN=0

# --- Small helpers ---------------------------------------------------------
die() { echo "Error: $*" >&2; exit 1; }

# Animation/pose names become path components; keep them plain names.
validate_name() {
  case "$1" in
    ''|*/*|*..*) die "invalid name (plain name, no path): $1" ;;
  esac
}
warn() { echo "Warning: $*" >&2; }
plan() { # one line of the plan / progress, dry-run aware
  if [ "$DRY_RUN" -eq 1 ]; then echo "dry-run: would $*"; else echo "$*"; fi
}

# Transient avatar state for the assistant plasmoid (making-something
# during progress, milestone-level-up on success). Only when the
# assistant helper is already installed (opt-in respected), never
# fatal, KOOLLOOK_DJANK_NO_STATE=1 disables.
djank_state() { # $1 animation, $2 ttl seconds
  [ "${KOOLLOOK_DJANK_NO_STATE:-0}" = "1" ] && return 0
  [ "$DRY_RUN" -eq 1 ] && return 0
  local helper=""
  if [ -f "$DST_ASSISTANT/djank-assistant.py" ]; then
    helper="$DST_ASSISTANT/djank-assistant.py"
  elif [ -x "$HOME/.local/bin/djank-assistant" ]; then
    "$HOME/.local/bin/djank-assistant" state "$1" --ttl "${2:-30}" \
      >/dev/null 2>&1 || true
    return 0
  else
    return 0
  fi
  command -v python3 >/dev/null 2>&1 || return 0
  python3 "$helper" state "$1" --ttl "${2:-30}" >/dev/null 2>&1 || true
}

refuse_root() {
  if [ "$(id -u)" -eq 0 ] && [ "${KOOLLOOK_DJANK_ALLOW_ROOT:-0}" != "1" ]; then
    echo "Error: run this as the user whose desktop shows DJänk, without sudo." >&2
    echo "Everything installs into that user's XDG directories; as root it" >&2
    echo "would land in root's home and the real desktop would never see it." >&2
    exit 1
  fi
}

require_python3() {
  command -v python3 >/dev/null 2>&1 || die "python3 not found (needed for metadata/version checks and the animation CLI)."
}

# Refuse to rm/replace anything outside the user's XDG data/config
# trees, or the trees themselves. Manifests are data, not authority.
assert_safe_target() {
  case "$1" in
    "$DATA_HOME"/?*|"$CONFIG_HOME"/?*) ;;
    *) die "refusing to touch path outside XDG data/config: $1" ;;
  esac
  case "$1" in
    */../*|*/..) die "refusing path with '..' component: $1" ;;
  esac
}

remove_target() { # file or dir, if present
  assert_safe_target "$1"
  if [ -e "$1" ] || [ -L "$1" ]; then rm -rf -- "$1"; fi
}

copy_dir() { # $1 src dir, $2 dst dir (replaced wholesale)
  assert_safe_target "$2"
  remove_target "$2"
  mkdir -p "$2"
  cp -a "$1/." "$2/"
}

copy_file() { # $1 src file, $2 dst file (replaced)
  assert_safe_target "$2"
  mkdir -p "$(dirname "$2")"
  cp -a "$1" "$2"
}

# Print "<Id> <Version>" from a metadata.json, nothing on failure.
# (Same pattern as scripts/check-downgrade.sh.)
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

# True if version $1 is strictly newer than version $2 (numeric per
# component, missing components count as 0). Same logic as
# scripts/check-downgrade.sh.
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

installed_version() { # $1 = installed package dir; prints version or nothing
  local meta="$1/metadata.json" id ver
  [ -f "$meta" ] || return 0
  read -r id ver <<<"$(meta_id_version "$meta")"
  printf '%s\n' "${ver:-}"
}

# Downgrade guard: refuse if an installed effect/plasmoid/helper is
# strictly newer than this checkout (a store update may have put a
# newer copy on disk; replacing it silently would be a downgrade).
# $1 = force (0/1). Returns nonzero on refusal.
check_downgrade() {
  local force="$1" refused=0 pair src dst id repo_v inst_v
  for pair in "$SRC_EFFECT|$DST_EFFECT" "$SRC_PLASMOID|$DST_PLASMOID" \
              "$SRC_HELPER|$DST_HELPER"; do
    src="${pair%%|*}"; dst="${pair#*|}"
    [ -f "$src/metadata.json" ] || continue
    [ -f "$dst/metadata.json" ] || continue
    read -r id repo_v <<<"$(meta_id_version "$src/metadata.json")"
    inst_v="$(installed_version "$dst")"
    [ -n "${repo_v:-}" ] && [ -n "$inst_v" ] || continue
    if version_newer "$inst_v" "$repo_v"; then
      if [ "$force" -eq 1 ]; then
        warn "downgrading $id: installed $inst_v -> this copy's $repo_v (--force)."
      else
        echo "Refusing to downgrade $id: installed $inst_v is newer than this copy's $repo_v." >&2
        echo "  Nothing was changed. Update this checkout first (git pull), or" >&2
        echo "  rerun with --force to downgrade on purpose." >&2
        refused=1
      fi
    fi
  done
  [ "$refused" -eq 0 ]
}

# --- kwinrc config ---------------------------------------------------------
config_enabled() { [ "${KOOLLOOK_DJANK_NO_CONFIG:-0}" != "1" ]; }

kwriteconfig_bin() {
  if command -v kwriteconfig6 >/dev/null 2>&1; then echo kwriteconfig6
  elif command -v kwriteconfig5 >/dev/null 2>&1; then echo kwriteconfig5
  fi
}

# kwriteconfig6 --file kwinrc --group G --key K VALUE ; --delete if VALUE
# is the sentinel __DELETE__. Skipped in dry-run / NO_CONFIG; a missing
# tool is a named warning, never a mid-install failure.
write_kwinrc() { # $1 group, $2 key, $3 value|__DELETE__
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "dry-run: would write kwinrc [$1] $2=$3"
    return 0
  fi
  config_enabled || { echo "config: skipped [$1] $2 (KOOLLOOK_DJANK_NO_CONFIG=1)"; return 0; }
  local bin; bin="$(kwriteconfig_bin)"
  if [ -z "$bin" ]; then
    warn "kwriteconfig6 not found; not writing kwinrc [$1] $2. Set it in System Settings instead."
    return 0
  fi
  if [ "$3" = "__DELETE__" ]; then
    "$bin" --file kwinrc --group "$1" --key "$2" --delete
  else
    "$bin" --file kwinrc --group "$1" --key "$2" "$3"
  fi
  echo "config: kwinrc [$1] $2=$3"
}

# Read one kwinrc value by parsing the file directly (deterministic,
# no KDE tool needed). Prints nothing if absent.
read_kwinrc() { # $1 group, $2 key
  python3 - "$CONFIG_HOME/kwinrc" "$1" "$2" <<'PY'
import sys
path, group, key = sys.argv[1:4]
try:
    lines = open(path, encoding="utf-8").read().splitlines()
except OSError:
    sys.exit(0)
current = None
for line in lines:
    s = line.strip()
    if s.startswith("[") and s.endswith("]"):
        current = s[1:-1]
    elif current == group and "=" in s:
        k, v = s.split("=", 1)
        if k.strip() == key:
            print(v.strip())
            break
PY
}

# Ask KWin to pick up new config. Only after real config writes;
# skipped in dry-run, NO_CONFIG and NO_DBUS. Missing qdbus is a warning.
kwin_reconfigure() {
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "dry-run: would ask KWin to reconfigure (qdbus6 org.kde.KWin /KWin reconfigure)"
    return 0
  fi
  config_enabled || return 0
  [ "${KOOLLOOK_DJANK_NO_DBUS:-0}" = "1" ] && return 0
  local bin=""
  if command -v qdbus6 >/dev/null 2>&1; then bin=qdbus6
  elif command -v qdbus >/dev/null 2>&1; then bin=qdbus; fi
  if [ -z "$bin" ]; then
    warn "qdbus6 not found; KWin will pick up the config on next login/reconfigure."
    return 0
  fi
  "$bin" org.kde.KWin /KWin reconfigure >/dev/null 2>&1 \
    || warn "$bin org.kde.KWin /KWin reconfigure failed (is KWin running?). Config is written; it applies on next reconfigure/login."
}

# --- Backup / rollback -----------------------------------------------------
# Snapshot every target an install is about to replace, plus the
# relevant kwinrc keys, into $BACKUP_ROOT/<timestamp>/ with a manifest:
#   slot|type|target     type = dir|file|absent, slot = files/<slot>
# kwinrc keys go to kwinrc-keys.txt as group|key|value (__ABSENT__).
BACKUP_DIR=""
make_backup() { # $@ = targets about to be replaced
  local stamp n=0 target slot type
  # Nanosecond stamp: two installs in one second must still order
  # correctly for latest_backup (plain + "-1" suffix sorts wrongly
  # under some locales and rollback restored the older backup).
  stamp="$(date +%Y%m%d-%H%M%S-%N)"
  case "$stamp" in *N) stamp="$(date +%Y%m%d-%H%M%S)" ;; esac
  BACKUP_DIR="$BACKUP_ROOT/$stamp"
  while [ -e "$BACKUP_DIR" ]; do
    n=$((n + 1)); BACKUP_DIR="$BACKUP_ROOT/$stamp-$n"
  done
  mkdir -p "$BACKUP_DIR/files"
  : > "$BACKUP_DIR/manifest.txt"
  slot=0
  for target in "$@"; do
    assert_safe_target "$target"
    if [ -d "$target" ]; then type=dir
    elif [ -e "$target" ]; then type=file
    else type=absent; fi
    if [ "$type" = dir ]; then
      mkdir -p "$BACKUP_DIR/files/$slot"
      cp -a "$target/." "$BACKUP_DIR/files/$slot/"
    elif [ "$type" = file ]; then
      cp -a "$target" "$BACKUP_DIR/files/$slot"
    fi
    printf '%s|%s|%s\n' "$slot" "$type" "$target" >> "$BACKUP_DIR/manifest.txt"
    slot=$((slot + 1))
  done
  {
    local pair group key value
    for pair in "Plugins|$KWIN_PLUGIN_KEY" "Plugins|$HELPER_PLUGIN_KEY" \
                "$EFFECT_GROUP|BundlePath" "$EFFECT_GROUP|ThoughtsPath"; do
      group="${pair%%|*}"; key="${pair#*|}"
      value="$(read_kwinrc "$group" "$key")"
      printf '%s|%s|%s\n' "$group" "$key" "${value:-__ABSENT__}"
    done
  } > "$BACKUP_DIR/kwinrc-keys.txt"
  echo "backup: $BACKUP_DIR"
}

latest_backup() {
  local d latest=""
  [ -d "$BACKUP_ROOT" ] || return 0
  for d in "$BACKUP_ROOT"/*/; do
    [ -f "${d}manifest.txt" ] || continue
    latest="${d%/}"
  done
  printf '%s\n' "$latest"
}

# --- Animation CLI (scripts/djank_animation.py) ----------------------------
have_cli() { [ -f "$ANIM_CLI" ]; }
require_cli() {
  have_cli || die "animation CLI not found: $ANIM_CLI (shared/djank-animation track not present in this checkout?)."
  require_python3
}
run_validate() { require_cli; echo "validate: $SRC_BUNDLE"; python3 "$ANIM_CLI" validate; }
run_build() { # $1 = out dir, $2 = force (0/1, default 0)
  require_cli
  local force="${2:-0}"
  # The default build dir is our own generated output
  # (shared/djank-animation/build, or the explicit
  # KOOLLOOK_DJANK_BUILD_OUT override): redeploy/rebuild replaces it
  # without asking, so a second install never dies on "output
  # directory ... is not empty". A custom --out directory is only
  # replaced when the caller passes --force; the CLI itself still
  # refuses /, $HOME and the asset tree.
  if [ "$1" = "$BUILD_OUT" ]; then force=1; fi
  mkdir -p "$1"
  echo "build: -> $1"
  if [ "$force" -eq 1 ]; then
    python3 "$ANIM_CLI" build --out "$1" --force
  else
    python3 "$ANIM_CLI" build --out "$1"
  fi
}
run_preview() { # $1 = out file
  require_cli
  mkdir -p "$(dirname "$1")"
  echo "preview: -> $1"
  python3 "$ANIM_CLI" preview --out "$1"
}

cmd_build() {
  local out="$BUILD_OUT" force=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --out) [ $# -ge 2 ] || die "build --out needs a directory"; out="$2"; shift 2 ;;
      --force) force=1; shift ;;
      *) die "unknown build option: $1 (see help)" ;;
    esac
  done
  run_validate
  run_build "$out" "$force"
}

cmd_preview() {
  local name="" out=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --out) [ $# -ge 2 ] || die "preview --out needs a file"; out="$2"; shift 2 ;;
      -*) die "unknown preview option: $1 (see help)" ;;
      *) [ -z "$name" ] || die "preview takes at most one name"; name="$1"; shift ;;
    esac
  done
  [ -z "$name" ] || validate_name "$name"
  if [ -z "$out" ]; then
    if [ -n "$name" ]; then out="$BUILD_OUT/preview-$name.html"
    else out="$BUILD_OUT/preview.html"; fi
  fi
  run_preview "$out"
}

cmd_list() { require_cli; python3 "$ANIM_CLI" list; }

# --- Edit ------------------------------------------------------------------
missing_tool() { # $1 = tool name
  echo "Error: $1 not found on PATH." >&2
  echo "Install the editing tools with:" >&2
  echo "    $TOOL_HINT" >&2
  exit 2
}

# Qt editor: build via cmake into shared/djank-animation/editor/build
# when the binary is missing or older than the editor sources, then
# run it with the choreography file for $1 (name, may be empty).
edit_with_editor() {
  local name="$1" editor_dir="$SRC_BUNDLE/editor" bin="" cand choreo=""
  [ -d "$editor_dir" ] || die "editor sources not found: $editor_dir"
  for cand in "$editor_dir/build/djank-animation-editor" \
              "$editor_dir/build/djank_editor" \
              "$editor_dir/build/editor"; do
    [ -x "$cand" ] && { bin="$cand"; break; }
  done
  local stale=0
  if [ -z "$bin" ]; then stale=1
  elif [ -n "$(find "$editor_dir" -path "$editor_dir/build" -prune -o -type f -newer "$bin" -print | head -n 1)" ]; then stale=1; fi
  if [ "$stale" -eq 1 ]; then
    command -v cmake >/dev/null 2>&1 || missing_tool cmake
    echo "editor: building (cmake -S $editor_dir -B $editor_dir/build)"
    cmake -S "$editor_dir" -B "$editor_dir/build"
    cmake --build "$editor_dir/build"
    for cand in "$editor_dir/build/djank-animation-editor" \
                "$editor_dir/build/djank_editor" \
                "$editor_dir/build/editor"; do
      [ -x "$cand" ] && { bin="$cand"; break; }
    done
    [ -n "$bin" ] || die "editor build finished but no editor binary found in $editor_dir/build (expected djank-animation-editor)."
  fi
  if [ -n "$name" ]; then
    for cand in "$SRC_BUNDLE/animations/$name.choreo.json" \
                "$SRC_BUNDLE/animations/$name.json" \
                "$SRC_BUNDLE/animations/$name.lottie.json"; do
      [ -f "$cand" ] && { choreo="$cand"; break; }
    done
    [ -n "$choreo" ] || choreo="$SRC_BUNDLE/animations/$name.json"
  else
    choreo="$SRC_BUNDLE/animations"
    [ -d "$choreo" ] || choreo="$SRC_BUNDLE"
  fi
  echo "editor: $bin $choreo"
  "$bin" "$choreo"
}

cmd_edit() {
  local name="" tool="editor"
  while [ $# -gt 0 ]; do
    case "$1" in
      --tool) [ $# -ge 2 ] || die "edit --tool needs a value"; tool="$2"; shift 2 ;;
      --tool=*) tool="${1#--tool=}"; shift ;;
      -*) die "unknown edit option: $1 (see help)" ;;
      *) [ -z "$name" ] || die "edit takes at most one name"; name="$1"; shift ;;
    esac
  done
  [ -z "$name" ] || validate_name "$name"
  case "$tool" in
    editor) edit_with_editor "$name" ;;
    glaxnimate)
      command -v glaxnimate >/dev/null 2>&1 || missing_tool glaxnimate
      local file=""
      if [ -n "$name" ]; then
        file="$SRC_BUNDLE/animations/$name.lottie.json"
      else
        local f
        for f in "$SRC_BUNDLE"/animations/*.lottie.json; do
          [ -f "$f" ] && { file="$f"; break; }
        done
        [ -n "$file" ] || die "no animations/*.lottie.json under $SRC_BUNDLE to edit."
      fi
      [ -f "$file" ] || die "animation not found: $file"
      echo "glaxnimate: $file"
      glaxnimate "$file"
      ;;
    inkscape|krita)
      command -v "$tool" >/dev/null 2>&1 || missing_tool "$tool"
      local pose=""
      if [ "$tool" = krita ] && [ -n "$name" ] && [ -f "$SRC_BUNDLE/poses/$name.kra" ]; then
        pose="$SRC_BUNDLE/poses/$name.kra"
      elif [ -n "$name" ] && [ -f "$SRC_BUNDLE/poses/$name.svg" ]; then
        pose="$SRC_BUNDLE/poses/$name.svg"
      elif [ -f "$SRC_BUNDLE/poses/peek.svg" ]; then
        pose="$SRC_BUNDLE/poses/peek.svg"
        [ -n "$name" ] && echo "note: poses/$name.svg not found; opening peek.svg instead."
      else
        die "no pose found: $SRC_BUNDLE/poses/${name:-peek}.svg (and no peek.svg fallback)."
      fi
      echo "$tool: $pose"
      "$tool" "$pose"
      ;;
    *) die "unknown --tool: $tool (editor|glaxnimate|inkscape|krita)" ;;
  esac
}

# --- Install / uninstall / rollback ---------------------------------------
# Component table built per invocation: parallel arrays SRC/DST/LABEL,
# kind dir|file. Missing sources are warned about and skipped (tracks
# land in parallel); zero components at all is an error.
COMP_SRC=(); COMP_DST=(); COMP_LABEL=(); COMP_KIND=()
add_component() { # $1 label, $2 src, $3 dst, $4 kind
  if [ "$4" = avatar ] && [ ! -d "$2" ]; then
    warn "skipping $1: source not present: $2 (still mascot only)"; return 0
  fi
  if [ "$4" = dir ] && [ ! -d "$2" ]; then
    warn "skipping $1: source not present: $2"; return 0
  fi
  if [ "$4" = file ] && [ ! -f "$2" ]; then
    warn "skipping $1: source not present: $2"; return 0
  fi
  COMP_LABEL+=("$1"); COMP_SRC+=("$2"); COMP_DST+=("$3"); COMP_KIND+=("$4")
}
build_components() { # $1 = assistant (0/1)
  COMP_SRC=(); COMP_DST=(); COMP_LABEL=(); COMP_KIND=()
  add_component "KWin effect"   "$SRC_EFFECT"   "$DST_EFFECT"   dir
  add_component "KWin helper"   "$SRC_HELPER"   "$DST_HELPER"   dir
  add_component "plasmoid"      "$SRC_PLASMOID" "$DST_PLASMOID" dir
  add_component "bundle"        "$SRC_BUNDLE"   "$DST_BUNDLE"   dir
  add_component "avatar animations" "$SRC_AVATAR" "$DST_AVATAR" avatar
  # Splash cameo: waking into each installed KoollooK look-and-feel
  # splash (Splash.qml Loader degrades to still art when absent).
  local splash_id splash_dst
  for splash_id in $SPLASH_IDS; do
    splash_dst="$DATA_HOME/plasma/look-and-feel/$splash_id/contents/splash"
    if [ -d "$splash_dst" ]; then
      add_component "splash waking ($splash_id)" \
        "$SRC_AVATAR/waking-transparent.webm" \
        "$splash_dst/images/waking-transparent.webm" file
    fi
  done
  if [ "$1" -eq 1 ]; then
    add_component "assistant payload" "$SRC_ASSISTANT" "$DST_ASSISTANT" dir
    add_component "assistant D-Bus service" \
      "$SRC_ASSISTANT/$ASSISTANT_DBUS" "$DST_DBUS_SERVICE" file
    # Source filenames: coordinator names first, assistant track's
    # shorter names as fallback; installed names are fixed either way.
    local unit_src="$SRC_ASSISTANT/$ASSISTANT_UNIT"
    [ -f "$unit_src" ] || unit_src="$SRC_ASSISTANT/djank-assistant.service"
    add_component "assistant systemd unit" "$unit_src" "$DST_UNIT" file
    local desktop_src="$SRC_ASSISTANT/$ASSISTANT_DESKTOP"
    [ -f "$desktop_src" ] || desktop_src="$SRC_ASSISTANT/djank-assistant-autostart.desktop"
    add_component "assistant autostart" "$desktop_src" "$DST_AUTOSTART" file
  fi
}

cmd_install() {
  local enable=1 assistant=0 force=0
  DRY_RUN=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1; shift ;;
      --enable) enable=1; shift ;;
      --no-enable) enable=0; shift ;;
      --assistant) assistant=1; shift ;;
      --force) force=1; shift ;;
      *) die "unknown install option: $1 (see help)" ;;
    esac
  done
  require_python3
  build_components "$assistant"
  djank_state making-something 180
  [ "${#COMP_SRC[@]}" -gt 0 ] || die "nothing to install: no effect/plasmoid/bundle sources under $ROOT."
  check_downgrade "$force" || exit 1

  # Validate + build before touching the installed tree, so a broken
  # animation cannot half-install. Without the CLI (track not landed
  # yet) the raw bundle still installs, loudly.
  if have_cli; then
    if [ "$DRY_RUN" -eq 1 ]; then
      echo "dry-run: would validate and build bundle ($ANIM_CLI validate; build --out $BUILD_OUT --force)"
    else
      run_validate
      run_build "$BUILD_OUT"
    fi
  else
    warn "animation CLI not found ($ANIM_CLI); installing raw bundle without validate/build."
  fi

  # Backup everything about to be replaced (thoughts included: it is
  # only created when absent, and rollback must restore that too).
  local targets=("${COMP_DST[@]}" "$DST_THOUGHTS")
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "dry-run: would back up replaced targets + kwinrc keys to $BACKUP_ROOT/<timestamp>/"
  else
    make_backup "${targets[@]}"
  fi

  local i
  for ((i = 0; i < ${#COMP_SRC[@]}; i++)); do
    plan "install ${COMP_LABEL[i]}: ${COMP_SRC[i]} -> ${COMP_DST[i]}"
    [ "$DRY_RUN" -eq 1 ] && continue
    if [ "${COMP_KIND[i]}" = avatar ]; then
      assert_safe_target "${COMP_DST[i]}"
      remove_target "${COMP_DST[i]}"
      mkdir -p "${COMP_DST[i]}"
      local avatar_file
      for avatar_file in $AVATAR_FILES; do
        if [ -f "${COMP_SRC[i]}/$avatar_file" ]; then
          cp -a "${COMP_SRC[i]}/$avatar_file" "${COMP_DST[i]}/$avatar_file"
        else
          warn "avatar asset missing, skipping: ${COMP_SRC[i]}/$avatar_file"
        fi
      done
    elif [ "${COMP_KIND[i]}" = dir ]; then
      copy_dir "${COMP_SRC[i]}" "${COMP_DST[i]}"
    else
      copy_file "${COMP_SRC[i]}" "${COMP_DST[i]}"
    fi
  done
  # The installed bundle carries sources + built output, never the
  # editor's build tree or Python caches.
  if [ "$DRY_RUN" -eq 0 ] && [ -d "$DST_BUNDLE" ]; then
    rm -rf -- "$DST_BUNDLE/editor/build"
    find "$DST_BUNDLE" -name __pycache__ -type d -prune -exec rm -rf {} + 2>/dev/null || true
    if [ -d "$BUILD_OUT" ]; then
      mkdir -p "$DST_BUNDLE/build"
      cp -a "$BUILD_OUT/." "$DST_BUNDLE/build/"
    fi
  fi

  # Thoughts: user-editable copy, created once, never overwritten.
  if [ -f "$DST_THOUGHTS" ]; then
    echo "thoughts: keeping existing $DST_THOUGHTS (never overwritten)"
  elif [ -f "$SRC_THOUGHTS" ]; then
    plan "install thoughts: $SRC_THOUGHTS -> $DST_THOUGHTS"
    [ "$DRY_RUN" -eq 1 ] || copy_file "$SRC_THOUGHTS" "$DST_THOUGHTS"
  else
    warn "skipping thoughts: source not present: $SRC_THOUGHTS"
  fi

  # Mascot helper: build + install when sources and cmake are present.
  # Failure warns and continues (window still animates, mascot-less);
  # KOOLLOOK_DJANK_NO_BUILD=1 skips. Opt-in enablement stays manual:
  #   systemctl --user enable --now koollook-djank-mascot.service
  if [ -f "$SRC_MASCOT/CMakeLists.txt" ] && [ "${KOOLLOOK_DJANK_NO_BUILD:-0}" != "1" ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
      plan "build mascot helper (cmake) -> $DST_MASCOT_BIN + D-Bus/systemd templates"
    elif command -v cmake >/dev/null 2>&1; then
      if cmake -S "$SRC_MASCOT" -B "$SRC_MASCOT/build" -DCMAKE_BUILD_TYPE=Release >/dev/null 2>&1 \
         && cmake --build "$SRC_MASCOT/build" >/dev/null 2>&1 \
         && [ -f "$SRC_MASCOT/build/koollook-djank-mascot" ]; then
        mkdir -p "$(dirname "$DST_MASCOT_BIN")"
        cp -a "$SRC_MASCOT/build/koollook-djank-mascot" "$DST_MASCOT_BIN"
        sed "s|/usr/bin/koollook-djank-mascot|$DST_MASCOT_BIN|g" \
          "$SRC_MASCOT/org.koollook.DjankMascot.service" > "$DST_MASCOT_DBUS.tmp" \
          && mkdir -p "$(dirname "$DST_MASCOT_DBUS")" && mv "$DST_MASCOT_DBUS.tmp" "$DST_MASCOT_DBUS"
        sed "s|/usr/bin/koollook-djank-mascot|$DST_MASCOT_BIN|g" \
          "$SRC_MASCOT/koollook-djank-mascot.service" > "$DST_MASCOT_UNIT.tmp" \
          && mkdir -p "$(dirname "$DST_MASCOT_UNIT")" && mv "$DST_MASCOT_UNIT.tmp" "$DST_MASCOT_UNIT"
        echo "mascot helper installed: $DST_MASCOT_BIN"
        echo "enable it (opt-in): systemctl --user enable --now koollook-djank-mascot.service"
      else
        warn "mascot helper build failed (needs Qt6 + layer-shell-qt: sudo pacman -S qt6-base qt6-declarative qt6-svg layer-shell-qt cmake); window effect still installs."
      fi
    else
      warn "cmake not found; skipping mascot helper build (sudo pacman -S cmake qt6-declarative layer-shell-qt)."
    fi
  fi

  # Config: --enable (default) turns the effect on and points it at
  # the installed bundle/thoughts. --no-enable touches no KWin config
  # at all (watch --deploy uses it; uninstall is how you disable).
  if [ "$enable" -eq 1 ]; then
    write_kwinrc "Plugins" "$KWIN_PLUGIN_KEY" "true"
    write_kwinrc "Plugins" "$HELPER_PLUGIN_KEY" "true"
    write_kwinrc "$EFFECT_GROUP" "BundlePath" "$DST_BUNDLE"
    write_kwinrc "$EFFECT_GROUP" "ThoughtsPath" "$DST_THOUGHTS"
    kwin_reconfigure
  else
    echo "config: --no-enable, leaving kwinrc untouched."
  fi

  if [ "$DRY_RUN" -eq 1 ]; then
    echo "dry-run: nothing was written."
  else
    djank_state milestone-level-up 30
    echo "installed. Backup of previous state: $BACKUP_DIR"
    echo "rollback: bash scripts/djank-animation-deploy.sh rollback"
  fi
}

cmd_uninstall() {
  DRY_RUN=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1; shift ;;
      *) die "unknown uninstall option: $1 (see help)" ;;
    esac
  done
  local targets=("$DST_EFFECT" "$DST_HELPER" "$DST_PLASMOID" "$DST_BUNDLE"
                 "$DST_ASSISTANT" "$DST_DBUS_SERVICE" "$DST_UNIT" "$DST_AUTOSTART"
                 "$DST_MASCOT_BIN" "$DST_MASCOT_DBUS" "$DST_MASCOT_UNIT"
                 "$DATA_HOME/plasma/look-and-feel/org.koollook.desktop/contents/splash/images/waking-transparent.webm"
                 "$DATA_HOME/plasma/look-and-feel/org.koollook.light.desktop/contents/splash/images/waking-transparent.webm")
  local t
  for t in "${targets[@]}"; do
    if [ -e "$t" ]; then
      plan "remove $t"
      [ "$DRY_RUN" -eq 1 ] || remove_target "$t"
    else
      echo "absent, nothing to remove: $t"
    fi
  done
  write_kwinrc "Plugins" "$KWIN_PLUGIN_KEY" "false"
  write_kwinrc "Plugins" "$HELPER_PLUGIN_KEY" "false"
  kwin_reconfigure
  echo "kept: thoughts ($DST_THOUGHTS) and backups ($BACKUP_ROOT)"
  [ "$DRY_RUN" -eq 1 ] && echo "dry-run: nothing was written."
  return 0
}

cmd_rollback() {
  DRY_RUN=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1; shift ;;
      *) die "unknown rollback option: $1 (see help)" ;;
    esac
  done
  local backup; backup="$(latest_backup)"
  [ -n "$backup" ] || die "no backup found under $BACKUP_ROOT; nothing to roll back to."
  echo "rollback: restoring $backup"
  local slot type target
  while IFS='|' read -r slot type target; do
    [ -n "$slot" ] || continue
    case "$slot" in *[!0-9]*) die "corrupt manifest in $backup: bad slot '$slot'" ;; esac
    assert_safe_target "$target"
    case "$type" in
      absent)
        plan "remove $target (was absent before install)"
        [ "$DRY_RUN" -eq 1 ] || remove_target "$target"
        ;;
      dir)
        plan "restore $target from backup"
        [ "$DRY_RUN" -eq 1 ] || copy_dir "$backup/files/$slot" "$target"
        ;;
      file)
        plan "restore $target from backup"
        [ "$DRY_RUN" -eq 1 ] || copy_file "$backup/files/$slot" "$target"
        ;;
      *) die "corrupt manifest in $backup: unknown type '$type'" ;;
    esac
  done < "$backup/manifest.txt"
  if [ -f "$backup/kwinrc-keys.txt" ]; then
    local group key value
    while IFS='|' read -r group key value; do
      [ -n "$group" ] || continue
      if [ "$value" = "__ABSENT__" ]; then
        write_kwinrc "$group" "$key" "__DELETE__"
      else
        write_kwinrc "$group" "$key" "$value"
      fi
    done < "$backup/kwinrc-keys.txt"
    kwin_reconfigure
  fi
  [ "$DRY_RUN" -eq 1 ] && echo "dry-run: nothing was written."
  return 0
}

# --- Status ----------------------------------------------------------------
cmd_status() {
  local pair label dst ver enabled backup
  echo "repo root:   $ROOT"
  echo "data home:   $DATA_HOME"
  echo "config home: $CONFIG_HOME"
  echo "state home:  $STATE_HOME"
  for pair in "effect|$DST_EFFECT" "helper|$DST_HELPER" \
              "plasmoid|$DST_PLASMOID" "bundle|$DST_BUNDLE" \
              "assistant|$DST_ASSISTANT"; do
    label="${pair%%|*}"; dst="${pair#*|}"
    if [ -d "$dst" ]; then
      ver="$(installed_version "$dst")"
      echo "$label: installed at $dst${ver:+ (version $ver)}"
    else
      echo "$label: not installed ($dst)"
    fi
  done
  local f
  for f in "$DST_DBUS_SERVICE" "$DST_UNIT" "$DST_AUTOSTART" "$DST_THOUGHTS"; do
    if [ -f "$f" ]; then echo "file: present $f"; else echo "file: absent  $f"; fi
  done
  local avatar_file avatar_present=0 avatar_total=0
  for avatar_file in $AVATAR_FILES; do
    avatar_total=$((avatar_total + 1))
    [ -f "$DST_AVATAR/$avatar_file" ] && avatar_present=$((avatar_present + 1))
  done
  echo "avatar animations: $avatar_present/$avatar_total in $DST_AVATAR"
  local splash_id
  for splash_id in $SPLASH_IDS; do
    if [ -f "$DATA_HOME/plasma/look-and-feel/$splash_id/contents/splash/images/waking-transparent.webm" ]; then
      echo "splash waking: present ($splash_id)"
    else
      echo "splash waking: absent ($splash_id; still art only)"
    fi
  done
  enabled="$(read_kwinrc "Plugins" "$KWIN_PLUGIN_KEY")"
  echo "kwinrc [Plugins] $KWIN_PLUGIN_KEY=${enabled:-<unset>}"
  backup="$(latest_backup)"
  echo "latest backup: ${backup:-<none>}"
}

# --- Watch -----------------------------------------------------------------
# Deterministic polling of shared/djank-animation (mtime+size snapshot;
# editor/build and the animation build output are excluded so a rebuild
# cannot retrigger itself). On change: validate+build+preview, and
# with --deploy also install --no-enable. Ctrl-C stops cleanly.
snapshot_bundle() {
  python3 - "$SRC_BUNDLE" <<'PY'
import hashlib, os, sys
root = sys.argv[1]
h = hashlib.sha256()
for dirpath, dirnames, filenames in os.walk(root):
    dirnames[:] = sorted(
        d for d in dirnames
        if d != "__pycache__"
        and os.path.join(dirpath, d) not in (
            os.path.join(root, "build"),
            os.path.join(root, "editor", "build")))
    for name in sorted(filenames):
        p = os.path.join(dirpath, name)
        try:
            st = os.stat(p)
        except OSError:
            continue
        h.update(os.path.relpath(p, root).encode())
        h.update(str(st.st_mtime_ns).encode())
        h.update(str(st.st_size).encode())
print(h.hexdigest())
PY
}

watch_cycle() { # $1 = deploy (0/1)
  run_validate
  run_build "$BUILD_OUT"
  run_preview "$BUILD_OUT/preview.html"
  if [ "$1" -eq 1 ]; then
    cmd_install --no-enable
  fi
}

cmd_watch() {
  local interval=2 deploy=0 once=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --interval) [ $# -ge 2 ] || die "watch --interval needs seconds"; interval="$2"; shift 2 ;;
      --interval=*) interval="${1#--interval=}"; shift ;;
      --deploy) deploy=1; shift ;;
      --once) once=1; shift ;; # hidden: one forced cycle, for tests/smoke
      *) die "unknown watch option: $1 (see help)" ;;
    esac
  done
  case "$interval" in
    ''|*[!0-9.]*|.*|*.*.*) die "watch --interval must be a positive number of seconds: $interval" ;;
  esac
  [ "$interval" = "0" ] && die "watch --interval must be > 0"
  [ -d "$SRC_BUNDLE" ] || die "bundle sources not found: $SRC_BUNDLE"
  require_cli
  if [ "$once" -eq 1 ]; then
    watch_cycle "$deploy"
    return 0
  fi
  trap 'echo "watch: stopped."; exit 0' INT TERM
  echo "watch: polling $SRC_BUNDLE every ${interval}s (Ctrl-C to stop)$([ "$deploy" -eq 1 ] && echo '; --deploy installs on change')"
  local last current
  last="$(snapshot_bundle)"
  while true; do
    sleep "$interval"
    current="$(snapshot_bundle)"
    if [ "$current" != "$last" ]; then
      echo "watch: change detected, rebuilding..."
      # A broken edit must not kill the watcher; the next save retries.
      watch_cycle "$deploy" || warn "watch: cycle failed; fix and save again."
      last="$(snapshot_bundle)"
    fi
  done
}

# --- Help / dispatch -------------------------------------------------------
usage() {
  cat <<EOF
DJänk animation deploy tool

Usage: bash scripts/djank-animation-deploy.sh <command> [options]

Commands:
  build [--out DIR] [--force]  validate + build the animation bundle
                               (default out shared/djank-animation/build
                               is generated output and is replaced on
                               every build/install; a custom --out is
                               only replaced with --force)
  preview [name] [--out FILE]  render a preview (default build/preview[-name].html)
  list                         list animations (via the animation CLI)
  edit [name] [--tool editor|glaxnimate|inkscape|krita]
                               open in an editor (default: Qt editor,
                               built via cmake when missing/stale;
                               glaxnimate: animations/<name>.lottie.json;
                               inkscape/krita: poses/<name>.svg,
                               peek.svg fallback)
  watch [--interval N] [--deploy]
                               poll shared/djank-animation; on change
                               validate+build+preview (--deploy also
                               installs with --no-enable). Ctrl-C stops.
  install [--dry-run] [--enable|--no-enable] [--assistant] [--force]
                               install effect/helper/plasmoid/bundle
                               into XDG dirs, back up what is replaced,
                               create thoughts copy if absent, enable
                               the KWin effect (--no-enable: files only,
                               kwinrc untouched). --assistant also
                               installs the D-Bus assistant service,
                               avatar animations (5s transparent
                               variants into the bundle) and splash
                               waking where look-and-feel is installed,
                               systemd user unit and autostart entry.
                               Refuses to downgrade a newer installed
                               copy unless --force.
  uninstall [--dry-run]        remove installed dirs/files, disable
                               the effect; keeps thoughts and backups.
  rollback [--dry-run]         restore the latest pre-install backup
                               (dirs, files and kwinrc keys).
  status                       show what is installed where.
  help                         this text.

Missing editing tools? $TOOL_HINT
Env: KOOLLOOK_DJANK_ROOT, KOOLLOOK_DJANK_NO_CONFIG,
     KOOLLOOK_DJANK_NO_DBUS, HOME/XDG_* (see script header).
EOF
}

main() {
  local cmd="${1:-help}"
  [ $# -gt 0 ] && shift
  case "$cmd" in
    help|-h|--help) usage ;;
    build)    refuse_root; cmd_build "$@" ;;
    preview)  refuse_root; cmd_preview "$@" ;;
    list)     cmd_list "$@" ;;
    edit)     refuse_root; cmd_edit "$@" ;;
    watch)    refuse_root; cmd_watch "$@" ;;
    install)  refuse_root; cmd_install "$@" ;;
    uninstall) refuse_root; cmd_uninstall "$@" ;;
    rollback) refuse_root; cmd_rollback "$@" ;;
    status)   cmd_status "$@" ;;
    *) echo "Error: unknown command: $cmd" >&2; usage >&2; exit 2 ;;
  esac
}

main "$@"
