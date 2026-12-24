#!/usr/bin/env bash
# System Plymouth theme (needs write to /usr/share/plymouth).
set -euo pipefail
if [[ "$(id -u)" != 0 ]]; then
  echo "Plymouth theme install needs root: pkexec bash $0 (installer does SDDM+Plymouth in one prompt)" >&2
  exit 1
fi
SRC="$(cd "$(dirname "$0")/koollook" && pwd)"
DEST=/usr/share/plymouth/themes/koollook
echo "Installing Plymouth theme to $DEST"
mkdir -p "$DEST"
cp -a "$SRC"/. "$DEST/"
if command -v plymouth-set-default-theme >/dev/null; then
  plymouth-set-default-theme koollook
  if command -v mkinitcpio >/dev/null; then mkinitcpio -P; elif command -v update-initramfs >/dev/null; then update-initramfs -u; fi
fi
echo "Plymouth theme Koollook installed."
