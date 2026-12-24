#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Build separate KDE Store release package per installable unit.
# Suite bundle only with KOOLLOOK_SUITE=1 (avoids byte triplication in CI).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
SUITE_VER="$(tr -d '[:space:]' < "$ROOT/VERSION")"

if command -v 7z >/dev/null 2>&1; then
  zip_add() { 7z a -tzip -mx=9 "$1" "${@:2}" >/dev/null; }
elif command -v zip >/dev/null 2>&1; then
  zip_add() { zip -r -9 "$1" "${@:2}" >/dev/null; }
else
  echo "need 7z or zip" >&2
  exit 1
fi
command -v zstd >/dev/null || { echo "need zstd" >&2; exit 1; }

bash "$ROOT/scripts/sync-shared.sh" # bash: snapshot pushes strip exec bits
python3 "$ROOT/scripts/build-translations.py"

rm -rf "$DIST"
mkdir -p "$DIST"

pack_zst() {
  local out="$1"
  shift
  rm -f "$out"
  tar -C "$ROOT" \
    --exclude 'theme/window-decoration/kdecoration-kde2/build' \
    --exclude 'theme/window-decoration/kdecoration-kde2/.git' \
    -c LICENSE theme/CREDITS.md "$@" | zstd -19 -o "$out"
  echo "wrote $out"
}

# KDE Store unit: tar.gz whose root is the unit folder itself
# (metadata.json at <Unit>/metadata.json), installable via
# kpackagetool6 / System Settings Get New where the type supports it.
pack_unit() {
  local slug="$1" src="$2"
  local base tmp out
  base="$(basename "$src")"
  tmp="$(mktemp -d)"
  cp -a "$ROOT/$src" "$tmp/$base"
  cp -a "$ROOT/LICENSE" "$tmp/$base/LICENSE"
  # Dark splash art lives once in theme/splash/; inject into the
  # look-and-feel package so the store unit is self-contained.
  # Aurorae decorations need the KoollooK engine QML for dotted
  # stipple (main Koollook + KoollookDotted); ship it in the unit.
  if [[ "$base" == "Koollook" || "$base" == "KoollookDotted" ]]; then
    mkdir -p "$tmp/$base/kwin-aurorae"
    cp -a "$ROOT/theme/kwin-aurorae/"*.qml "$ROOT/theme/kwin-aurorae/"*.qml.license \
      "$tmp/$base/kwin-aurorae/"
  fi
  if [[ "$base" == "org.koollook.desktop" ]]; then
    mkdir -p "$tmp/$base/contents/splash/images"
    cp -a "$ROOT/theme/splash/griffin-splash-plain.webp" \
      "$tmp/$base/contents/splash/images/griffin-splash-plain.webp"
  fi
  rm -rf "$tmp/$base/src" "$tmp/$base/build" "$tmp/$base/.git"
  out="$DIST/${slug}-${SUITE_VER}.tar.gz"
  rm -f "$out"
  tar -C "$tmp" -czf "$out" "$base"
  rm -rf "$tmp"
  echo "wrote $out"
}

package_one() {
  local id="$1"
  local dir="$ROOT/plasmoids/$id"
  local ver tmp out
  ver="$(sed -n 's/.*"Version": *"\([^"]*\)".*/\1/p' "$dir/metadata.json" | head -1)"
  [[ -n "$ver" ]] || { echo "no Version in $dir/metadata.json" >&2; exit 1; }
  tmp="$(mktemp -d)"
  cp -a "$dir"/. "$tmp/"
  cp -a "$ROOT/LICENSE" "$tmp/LICENSE"
  out="$DIST/${id}-${ver}.plasmoid"
  rm -f "$out"
  (
    cd "$tmp"
    zip_add "$out" metadata.json contents LICENSE
  )
  rm -rf "$tmp"
  echo "wrote $out"
}

package_one com.koollook.planisphere
package_one com.koollook.calendar
package_one com.koollook.weather
package_one com.koollook.sttclip
package_one com.koollook.stt
package_one com.koollook.audioviz
package_one com.koollook.muhurta
package_one com.koollook.hora
package_one com.koollook.digitalclock
package_one com.koollook.djankassistant

# --- Separate release package per installable unit (KDE Store shape) ---
for c in "$ROOT"/theme/color-schemes/*.colors; do
  name="$(basename "$c" .colors)"
  tmp="$(mktemp -d)"; cp -a "$c" "$tmp/"; cp -a "$ROOT/LICENSE" "$tmp/"
  tar -C "$tmp" -czf "$DIST/koollook-color-${name}-${SUITE_VER}.tar.gz" .
  rm -rf "$tmp"; echo "wrote $DIST/koollook-color-${name}-${SUITE_VER}.tar.gz"
done
# Konsole schemes: one package per scheme, .colorscheme at root,
# same shape as the KDE color schemes above. The koollook-*.tar.gz
# glob in SHA256SUMS (and the suite bundle) covers these already.
for c in "$ROOT"/theme/konsole/*.colorscheme; do
  name="$(basename "$c" .colorscheme)"
  tmp="$(mktemp -d)"; cp -a "$c" "$c.license" "$tmp/"; cp -a "$ROOT/LICENSE" "$tmp/"
  tar -C "$tmp" -czf "$DIST/koollook-konsole-${name}-${SUITE_VER}.tar.gz" .
  rm -rf "$tmp"; echo "wrote $DIST/koollook-konsole-${name}-${SUITE_VER}.tar.gz"
done
pack_unit koollook-icons theme/icons/Koollook
pack_unit koollook-plasma-style theme/plasma/desktoptheme/Koollook
pack_unit koollook-plasma-style-eesti theme/plasma/desktoptheme/KoollookEesti
pack_unit koollook-plasma-style-liwi theme/plasma/desktoptheme/KoollookLiwi
pack_unit koollook-window-decoration theme/window-decoration/Koollook
pack_unit koollook-window-decoration-dotted theme/window-decoration/KoollookDotted
pack_unit koollook-look-and-feel theme/look-and-feel/org.koollook.desktop
pack_unit koollook-look-and-feel-light theme/look-and-feel/org.koollook.light.desktop
pack_zst "$DIST/koollook-sddm-${SUITE_VER}.tar.zst" theme/sddm
pack_zst "$DIST/koollook-plymouth-${SUITE_VER}.tar.zst" theme/plymouth
pack_zst "$DIST/koollook-accessibility-${SUITE_VER}.tar.zst" accessibility
# DJänk animation units: KWin effect + companion script (KDE Store
# shape, kpackagetool6 --type KWin/Effect resp. KWin/Script), the
# editable animation bundle + assistant payload, the existing
# 5-second avatar animations (transparent variants only, from
# theme/mascot/avatar -- never duplicated in the repo), and the tools
# installer manifest. Enabling is opt-in via
# scripts/djank-animation-deploy.sh; packaging never enables anything.
pack_unit koollook-djank-effect kwin/effects/koollook_djank
pack_unit koollook-djank-helper-script kwin/scripts/koollook_djank_helper
pack_zst "$DIST/koollook-djank-animation-${SUITE_VER}.tar.zst" \
  shared/djank-animation shared/djank-assistant shared/animation-tools \
  theme/mascot/avatar/waking-transparent.webm \
  theme/mascot/avatar/working-waiting-transparent.webm \
  theme/mascot/avatar/making-something-transparent.webm \
  theme/mascot/avatar/milestone-level-up-transparent.webm \
  theme/mascot/avatar/idle-connecting-transparent.webm \
  theme/mascot/avatar/djank-wink-transparent.webm \
  theme/mascot/avatar/djank-transparent.png \
  scripts/djank-animation-deploy.sh scripts/djank_animation.py \
  scripts/generate-djank-poses.py scripts/install-animation-tools.sh \
  docs/ANIMATION-TOOLS.md docs/DJANK-ANIMATION.md

for d in "$ROOT"/theme/wallpapers/*; do
  [[ -d "$d" ]] || continue
  name="$(basename "$d")"
  pack_unit "koollook-wallpaper-${name}" "theme/wallpapers/$name"
done

cp -a "$ROOT/README.md" "$DIST/README.md"
cp -a "$ROOT/LICENSE" "$DIST/LICENSE"
cp -a "$ROOT/TESTERS.md" "$DIST/TESTERS.md"
cp -a "$ROOT/RELEASE-NOTES.md" "$DIST/RELEASE-NOTES.md"
cp -a "$ROOT/scripts/install-release.sh" "$DIST/install.sh"
chmod 755 "$DIST/install.sh"

(
  cd "$DIST"
  sha256sum -- com.koollook*.plasmoid koollook-*.tar.gz koollook-*.tar.zst \
    README.md LICENSE TESTERS.md RELEASE-NOTES.md install.sh > SHA256SUMS
)

if [[ "${KOOLLOOK_SUITE:-0}" == "1" ]]; then
STAGE="$(mktemp -d)"
mkdir -p "$STAGE/koollook-${SUITE_VER}"
cp -a "$DIST"/com.koollook*.plasmoid "$DIST"/koollook-*.tar.gz "$DIST"/koollook-*.tar.zst \
  "$DIST/README.md" "$DIST/LICENSE" "$DIST/TESTERS.md" "$DIST/RELEASE-NOTES.md" \
  "$DIST/install.sh" "$DIST/SHA256SUMS" \
  "$STAGE/koollook-${SUITE_VER}/"
ARCHIVE="$DIST/koollook-${SUITE_VER}.tar.zst"
rm -f "$ARCHIVE"
tar -C "$STAGE" -c "koollook-${SUITE_VER}" | zstd -19 -o "$ARCHIVE"
rm -rf "$STAGE"
echo "wrote $ARCHIVE"
(
  cd "$DIST"
  sha256sum -- "koollook-${SUITE_VER}.tar.zst" >> SHA256SUMS
)
fi
ls -1 "$DIST"
