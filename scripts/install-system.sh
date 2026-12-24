#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
# System-wide KoollooK pieces: SDDM theme + Plymouth theme.
# Run as root only, via the installer's single batched pkexec prompt:
#   pkexec bash scripts/install-system.sh <repo-root>
# Idempotent; backs up sddm.conf / plymouthd.conf before first change
# (*.bak-koollook-<timestamp>, kept beside the originals).
set -euo pipefail

ROOT="${1:?usage: install-system.sh <repo-root>}"
if [[ "$(id -u)" -ne 0 ]]; then
  echo "install-system.sh must run as root (via pkexec from theme/install.sh)" >&2
  exit 1
fi
[[ -d "$ROOT/theme/sddm/Koollook" && -d "$ROOT/theme/plymouth/koollook" ]] || {
  echo "KoollooK theme sources not found under $ROOT/theme" >&2; exit 1; }

STAMP="$(date +%Y%m%d%H%M%S)"
backup() { # backup <file>: once per run, only if it exists
  [[ -f "$1" ]] && cp -a "$1" "$1.bak-koollook-$STAMP" && echo "backup: $1.bak-koollook-$STAMP"
  return 0
}

# --- SDDM ---
echo "Installing SDDM theme Koollook -> /usr/share/sddm/themes/Koollook"
mkdir -p /usr/share/sddm/themes
rm -rf /usr/share/sddm/themes/Koollook
cp -a "$ROOT/theme/sddm/Koollook" /usr/share/sddm/themes/Koollook
SDDM_CONF=/etc/sddm.conf
backup "$SDDM_CONF"
python3 - "$SDDM_CONF" <<'PY'
import re, sys
from pathlib import Path
p = Path(sys.argv[1])
text = p.read_text() if p.is_file() else ""
if re.search(r"(?m)^\[Theme\]\s*$", text):
    if re.search(r"(?ms)^\[Theme\]\s*$.*?^Current\s*=", text):
        text = re.sub(r"(?ms)(^\[Theme\]\s*$.*?^Current\s*=)[^\n]*",
                      r"\g<1>Koollook", text, count=1)
    else:
        text = re.sub(r"(?m)^(\[Theme\]\s*)$", r"\1\nCurrent=Koollook",
                      text, count=1)
else:
    text = text.rstrip("\n") + ("\n" if text else "") + "[Theme]\nCurrent=Koollook\n"
p.write_text(text)
print("sddm.conf: [Theme] Current=Koollook")
PY

# --- Plymouth ---
echo "Installing Plymouth theme koollook -> /usr/share/plymouth/themes/koollook"
mkdir -p /usr/share/plymouth/themes
rm -rf /usr/share/plymouth/themes/koollook
cp -a "$ROOT/theme/plymouth/koollook" /usr/share/plymouth/themes/koollook
backup /etc/plymouth/plymouthd.conf
if command -v plymouth-set-default-theme >/dev/null; then
  plymouth-set-default-theme koollook
  echo "Plymouth default theme: koollook (rebuilding initramfs)"
  if command -v mkinitcpio >/dev/null; then
    mkinitcpio -P
  elif command -v update-initramfs >/dev/null; then
    update-initramfs -u
  else
    echo "No mkinitcpio/update-initramfs found; rebuild initramfs manually." >&2
  fi
else
  echo "plymouth-set-default-theme not found; theme files installed only." >&2
fi
echo "KoollooK system pieces installed (SDDM + Plymouth)."
