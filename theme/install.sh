#!/usr/bin/env bash
# Install KoollooK theme (Porgand's native theme suite; also standalone):
# color schemes, Plasma style, window decorations, look-and-feel, KWin effects.
# Flags: KOOLLOOK_APPLY=0 files only; KOOLLOOK_SYSTEM_AURORAE=1 also overwrite
# system Aurorae engine QML (all themes affected); APPLY_LAYOUT=1 apply LNF layout.
# System pieces (SDDM + Plymouth) install via one batched pkexec prompt;
# opt out with --no-system or KOOLLOOK_SYSTEM=0. Dismissing the prompt
# skips them gracefully; the user-local install still succeeds.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOME_SHARE="${XDG_DATA_HOME:-$HOME/.local/share}"
APPLY_LAYOUT="${APPLY_LAYOUT:-0}"
APPLY="${KOOLLOOK_APPLY:-1}"
SYSTEM_AURORAE="${KOOLLOOK_SYSTEM_AURORAE:-0}"
SYSTEM="${KOOLLOOK_SYSTEM:-1}"
for arg in "$@"; do
  case "$arg" in
    --no-system) SYSTEM=0 ;;
    --system) SYSTEM=1 ;;
    *) echo "Error: unknown option: $arg (only --system/--no-system)" >&2; exit 2 ;;
  esac
done

# Preflight: fail before mutating anything.
[[ -n "${HOME:-}" && "$HOME" == /* ]] || { echo "HOME must be an absolute path" >&2; exit 1; }
[[ "$HOME_SHARE" == /* ]] || { echo "XDG_DATA_HOME must be absolute: $HOME_SHARE" >&2; exit 1; }
if [[ "$APPLY" == 1 ]] && ! command -v kwriteconfig6 >/dev/null; then
  echo "kwriteconfig6 not found; install KDE Plasma 6 tools or run KOOLLOOK_APPLY=0" >&2
  exit 1
fi

mkdir -p "$HOME_SHARE/color-schemes" \
         "$HOME_SHARE/aurorae/themes" \
         "$HOME_SHARE/plasma/look-and-feel" \
         "$HOME_SHARE/plasma/desktoptheme" \
         "$HOME_SHARE/icons" \
         "$HOME_SHARE/wallpapers" \
         "$HOME_SHARE/sddm/themes"

cp -a "$ROOT/theme/color-schemes/"*.colors "$HOME_SHARE/color-schemes/"
rm -rf "$HOME_SHARE/aurorae/themes/Koollook"
cp -a "$ROOT/theme/window-decoration/Koollook" "$HOME_SHARE/aurorae/themes/Koollook"
rm -rf "$HOME_SHARE/aurorae/themes/KoollookDotted"
cp -a "$ROOT/theme/window-decoration/KoollookDotted" "$HOME_SHARE/aurorae/themes/KoollookDotted"
mkdir -p "$HOME_SHARE/kwin/aurorae"
cp -a "$ROOT/theme/kwin-aurorae/"*.qml "$HOME_SHARE/kwin/aurorae/"
SYS_AURORAE="/usr/share/kwin/aurorae"
if [[ "$SYSTEM_AURORAE" == 1 ]]; then
  echo "WARNING: overwriting system Aurorae engine QML in $SYS_AURORAE (affects ALL Aurorae themes; backups: *.bak-koollook, restore by copying them back)"
  for f in aurorae.qml AuroraeButtonGroup.qml AppMenuButton.qml; do
    if [[ -f "$SYS_AURORAE/$f" && ! -f "$SYS_AURORAE/$f.bak-koollook" ]]; then
      cp -a "$SYS_AURORAE/$f" "$SYS_AURORAE/$f.bak-koollook"
    fi
    cp -a "$ROOT/theme/kwin-aurorae/$f" "$SYS_AURORAE/$f"
  done
  echo "System Aurorae engine QML replaced."
else
  echo "Note: dotted stipple in Aurorae themes needs the KoollooK Aurorae engine QML;"
  echo "      re-run with KOOLLOOK_SYSTEM_AURORAE=1 (sudo) to install it system-wide."
  echo "      The QML dotted decoration (org.koollook.dotted) works without it."
fi
mkdir -p "$HOME_SHARE/kwin/decorations"
rm -rf "$HOME_SHARE/kwin/decorations/org.koollook.dotted"
cp -a "$ROOT/theme/window-decoration/org.koollook.dotted" "$HOME_SHARE/kwin/decorations/org.koollook.dotted"
rm -rf "$HOME_SHARE/plasma/look-and-feel/org.koollook.desktop"
cp -a "$ROOT/theme/look-and-feel/org.koollook.desktop" "$HOME_SHARE/plasma/look-and-feel/"
# Griffin plain splash art: single source theme/splash/, copied into
# the installed dark look-and-feel (Splash.qml references it relative).
mkdir -p "$HOME_SHARE/plasma/look-and-feel/org.koollook.desktop/contents/splash/images"
cp -a "$ROOT/theme/splash/griffin-splash-plain.webp" \
  "$HOME_SHARE/plasma/look-and-feel/org.koollook.desktop/contents/splash/images/griffin-splash-plain.webp"
rm -rf "$HOME_SHARE/plasma/look-and-feel/org.koollook.light.desktop"
cp -a "$ROOT/theme/look-and-feel/org.koollook.light.desktop" "$HOME_SHARE/plasma/look-and-feel/"
for style in Koollook KoollookEesti KoollookLiwi; do
  rm -rf "$HOME_SHARE/plasma/desktoptheme/$style"
  cp -a "$ROOT/theme/plasma/desktoptheme/$style" "$HOME_SHARE/plasma/desktoptheme/$style"
done
rm -rf "$HOME_SHARE/icons/Koollook"
mkdir -p "$HOME_SHARE/icons/Koollook"
cp -a "$ROOT/theme/icons/Koollook/index.theme" "$ROOT/theme/icons/Koollook/apps" "$ROOT/theme/icons/Koollook/places" "$HOME_SHARE/icons/Koollook/"
command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1 || true
for d in "$ROOT/theme/wallpapers/"*; do
  [[ -d "$d" ]] || continue
  name="$(basename "$d")"
  rm -rf "$HOME_SHARE/wallpapers/$name"
  cp -a "$d" "$HOME_SHARE/wallpapers/$name"
done
rm -rf "$HOME_SHARE/sddm/themes/Koollook"
cp -a "$ROOT/theme/sddm/Koollook" "$HOME_SHARE/sddm/themes/Koollook"

if [[ "$APPLY" != 1 ]]; then
  echo "KoollooK theme files installed to $HOME_SHARE (KOOLLOOK_APPLY=0: nothing applied)."
  echo "Apply in System Settings: Global Theme Koollook / Koollook Light."
  exit 0
fi

# Accent first, so applying the color scheme materializes it.
kwriteconfig6 --file kdeglobals --group General --key AccentColor "231,191,126"
kwriteconfig6 --file kdeglobals --group General --key LastUsedCustomAccentColor "231,191,126"

if command -v plasma-apply-colorscheme >/dev/null; then
  plasma-apply-colorscheme Koollook >/dev/null || true
fi
if command -v plasma-apply-icontheme >/dev/null; then
  plasma-apply-icontheme Koollook >/dev/null || true
fi
if command -v plasma-apply-desktoptheme >/dev/null; then
  plasma-apply-desktoptheme Koollook >/dev/null || true
fi

kwriteconfig6 --file kdeglobals --group General --key ColorScheme Koollook
kwriteconfig6 --file kdeglobals --group Icons --key Theme Koollook
kwriteconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage org.koollook.desktop
kwriteconfig6 --file plasmarc --group Theme --key name Koollook
kwriteconfig6 --file ksplashrc --group KSplash --key Engine KSplashQML
kwriteconfig6 --file ksplashrc --group KSplash --key Theme org.koollook.desktop
WP="$HOME_SHARE/wallpapers/Koollook-GriffinNight/contents/images/2560x1440.webp"
if command -v plasma-apply-wallpaperimage >/dev/null && [[ -f "$WP" ]]; then
  plasma-apply-wallpaperimage "$WP" >/dev/null 2>&1 || true
fi

kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key library org.kde.kwin.aurorae.v2
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme '__aurorae__svg__Koollook'
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnLeft M
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnRight _IAX
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key BorderSizeAuto false
kwriteconfig6 --file kwinrc --group Plugins --key translucencyEnabled true
kwriteconfig6 --file kwinrc --group Plugins --key hidecursorEnabled true
kwriteconfig6 --file kwinrc --group Plugins --key slideEnabled false
kwriteconfig6 --file kwinrc --group Effect-translucency --key IndividualMenuConfig true
kwriteconfig6 --file kwinrc --group Effect-translucency --key ExcludeFullScreen true
kwriteconfig6 --file kwinrc --group Effect-translucency --key MoveResize 63
kwriteconfig6 --file kwinrc --group Effect-translucency --key DropdownMenus 66
kwriteconfig6 --file kwinrc --group Effect-translucency --key PopupMenus 66
kwriteconfig6 --file kwinrc --group Effect-translucency --key TornOffMenus 67
kwriteconfig6 --file kwinrc --group Windows --key Placement Smart
kwriteconfig6 --file kwinrc --group TabBox --key LayoutName thumbnail_grid
kwriteconfig6 --file kwinrc --group WindowSwitcher --key LayoutName thumbnail_grid

if command -v qdbus6 >/dev/null; then
  qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
elif command -v qdbus >/dev/null; then
  qdbus org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true
fi

if [[ "$APPLY_LAYOUT" == 1 ]] && command -v lookandfeeltool >/dev/null; then
  lookandfeeltool -a org.koollook.desktop
fi

DECO="$ROOT/theme/window-decoration/kdecoration-kde2"
if command -v cmake >/dev/null && [[ -f "$DECO/CMakeLists.txt" ]]; then
  # Build recovery: always configure in a fresh build directory
  # (never reuse a half-configured one), and retry once from
  # scratch if configure/build/install fails, so a failed run
  # cannot poison the next one. Build dirs are removed either way.
  kde2_ok=0
  for attempt in 1 2; do
    KDE2_BUILD="$(mktemp -d)"
    if cmake -B "$KDE2_BUILD" -S "$DECO" \
        -DCMAKE_INSTALL_PREFIX="${HOME}/.local" \
        -DCMAKE_BUILD_TYPE=Release >/tmp/koollook-kde2-cmake.log 2>&1 \
      && cmake --build "$KDE2_BUILD" -j"$(nproc)" >/tmp/koollook-kde2-build.log 2>&1 \
      && cmake --install "$KDE2_BUILD" >/tmp/koollook-kde2-install.log 2>&1; then
      kde2_ok=1
    fi
    rm -rf -- "$KDE2_BUILD"
    [[ "$kde2_ok" -eq 1 ]] && break
    echo "KDE 2 decoration build attempt $attempt failed; retrying from a clean build directory" >&2
  done
  if [[ "$kde2_ok" -eq 1 ]]; then
    echo "Koollook KDE 2 decoration installed to ~/.local"
  else
    echo "KDE 2 decoration build skipped (see /tmp/koollook-kde2-*.log)"
  fi
fi

echo "KoollooK theme installed and applied (dark; elephant-bone accent #e7bf7e)."
echo "Window decorations: Koollook (default), Koollook Dotted (Aurorae + QML), KDE 2 (if built)."
echo "Global themes: Koollook (dark) and Koollook Light. Colors: Dark, Light, Aqua, Eesti, Liwi."
echo "Griffin is the Porgand default icon (launcher: start-here-kde)."
# System pieces: SDDM + Plymouth, one batched pkexec elevation.
if [[ "$SYSTEM" == 1 ]]; then
  # install-system.sh exit codes: 0 full, 3 partial (themes installed,
  # initramfs rebuild still needed), 1 hard failure. pkexec itself
  # returns 126 when the prompt is dismissed / authorization refused,
  # before the script ever runs -- report that as skipped, not failed,
  # and never call a partial install "skipped".
  report_system_result() { # report_system_result <rc> <via>
    case "$1" in
      0) echo "SDDM + Plymouth KoollooK themes installed system-wide." ;;
      3) echo "System pieces partially installed: SDDM + Plymouth themes" >&2
         echo "are in place; rebuild initramfs manually (see above) for" >&2
         echo "the boot splash to change. User install unaffected." >&2 ;;
      126) echo "System pieces skipped (admin prompt dismissed). Re-run theme/install.sh to retry, or --no-system to silence." ;;
      *) echo "System pieces failed ($2 exit $1); user install unaffected." >&2
         echo "Re-run theme/install.sh to retry, or --no-system to silence." >&2 ;;
    esac
  }
  if [[ "$(id -u)" -eq 0 ]]; then
    sys_rc=0
    bash "$ROOT/scripts/install-system.sh" "$ROOT" || sys_rc=$?
    report_system_result "$sys_rc" "install-system.sh"
  elif command -v pkexec >/dev/null; then
    echo "System pieces: SDDM theme + Plymouth theme need one admin prompt (pkexec)."
    echo "Dismiss it to skip them; everything user-local is already installed."
    sys_rc=0
    SHELL=/bin/bash pkexec bash "$ROOT/scripts/install-system.sh" "$ROOT" || sys_rc=$?
    report_system_result "$sys_rc" "pkexec"
  else
    echo "pkexec not found; skipping SDDM/Plymouth system install (install polkit, or KOOLLOOK_SYSTEM=0)."
  fi
else
  echo "System pieces skipped (--no-system / KOOLLOOK_SYSTEM=0): SDDM + Plymouth not installed."
fi
