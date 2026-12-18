#!/usr/bin/env bash
# Regenerate fixed-size griffin icons from src/griffin-*.png (512x512 masters).
# Requires ImageMagick (magick or convert). Scalable SVGs embed PNGs and are
# maintained by hand; there is no true vector master yet.
set -euo pipefail
cd "$(dirname "$0")/Koollook"
MAGICK="$(command -v magick || command -v convert || true)"
[[ -n "$MAGICK" ]] || { echo "need ImageMagick" >&2; exit 1; }
for size in 16 22 24 32 48 64 128 256; do
  "$MAGICK" src/griffin-regular.png -resize "${size}x${size}" "apps/$size/koollook.png"
  "$MAGICK" src/griffin-white.png   -resize "${size}x${size}" "apps/$size/koollook-white.png"
  "$MAGICK" src/griffin-char.png    -resize "${size}x${size}" "apps/$size/koollook-char.png"
  "$MAGICK" src/griffin-regular.png -resize "${size}x${size}" "places/$size/start-here-kde.png"
done
echo "griffin icons regenerated (symbolic/white places variants are hand-maintained)"
