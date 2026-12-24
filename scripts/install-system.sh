#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
# System-wide KoollooK pieces: SDDM + Plymouth themes + Aurorae engine QML.
# Run as root only, via the installer's single batched pkexec prompt:
#   pkexec bash scripts/install-system.sh <repo-root>
# Idempotent; backs up sddm.conf / plymouthd.conf before first change
# (*.bak-koollook-<timestamp>, kept beside the originals).
# Exit codes: 0 = full install incl. initramfs rebuild;
# 3 = partial: themes installed + Plymouth default set, but initramfs
#     rebuild unavailable/failed (rebuild manually; distinct from a
#     dismissed pkexec prompt, which never reaches this script);
# 1 = hard failure before/without a usable install.
set -euo pipefail

ROOT="${1:?usage: install-system.sh <repo-root>}"
if [[ "$(id -u)" -ne 0 ]]; then
  echo "install-system.sh must run as root (via pkexec from theme/install.sh)" >&2
  exit 1
fi
[[ -d "$ROOT/theme/sddm/Koollook" && -d "$ROOT/theme/plymouth/koollook" && -f "$ROOT/theme/kwin-aurorae/aurorae.qml" ]] || {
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

# --- Aurorae engine QML (dotted stipple on Koollook + KoollookDotted) ---
# System-wide: affects all Aurorae themes. Originals backed up once as
# *.bak-koollook (never overwritten, so restore stays the stock file).
SYS_AURORAE="${KOOLLOOK_SYS_AURORAE:-/usr/share/kwin/aurorae}"
echo "Installing KoollooK Aurorae engine QML -> $SYS_AURORAE"
mkdir -p "$SYS_AURORAE"
for f in aurorae.qml AuroraeButtonGroup.qml AppMenuButton.qml; do
  if [[ -f "$SYS_AURORAE/$f" && ! -f "$SYS_AURORAE/$f.bak-koollook" ]]; then
    cp -a "$SYS_AURORAE/$f" "$SYS_AURORAE/$f.bak-koollook"
    echo "backup: $SYS_AURORAE/$f.bak-koollook"
  fi
  cp -a "$ROOT/theme/kwin-aurorae/$f" "$SYS_AURORAE/$f"
done
echo "Aurorae engine QML installed (dotted stipple: Koollook + KoollookDotted)."

# --- Plymouth ---
echo "Installing Plymouth theme koollook -> /usr/share/plymouth/themes/koollook"
mkdir -p /usr/share/plymouth/themes
rm -rf /usr/share/plymouth/themes/koollook
cp -a "$ROOT/theme/plymouth/koollook" /usr/share/plymouth/themes/koollook
backup /etc/plymouth/plymouthd.conf

PARTIAL=0

# Initramfs tool detection. CachyOS ships dracut (often with Limine)
# and may still carry an mkinitcpio binary with NO presets in
# /etc/mkinitcpio.d -- running `mkinitcpio -P` there just errors
# "No presets found" after the theme already installed. So: dracut
# when present and configured (or when mkinitcpio has no presets),
# mkinitcpio only with presets, then update-initramfs (Debian).
# Dirs are overridable for contract-test simulation only; pkexec
# strips the environment, so real runs always use /etc.
DRACUT_CONF="${KOOLLOOK_DRACUT_CONF:-/etc/dracut.conf}"
DRACUT_CONF_DIR="${KOOLLOOK_DRACUT_CONF_DIR:-/etc/dracut.conf.d}"
MKINITCPIO_PRESET_DIR="${KOOLLOOK_MKINITCPIO_PRESET_DIR:-/etc/mkinitcpio.d}"

has_glob() { # has_glob <dir> <pattern>
  local f
  for f in "$1"/$2; do [[ -e "$f" ]] && return 0; done
  return 1
}
dracut_configured() {
  [[ -f "$DRACUT_CONF" ]] || has_glob "$DRACUT_CONF_DIR" '*.conf'
}
mkinitcpio_presets() {
  has_glob "$MKINITCPIO_PRESET_DIR" '*.preset'
}
initramfs_tool() {
  if command -v dracut >/dev/null && { dracut_configured || ! mkinitcpio_presets; }; then
    echo dracut
  elif command -v mkinitcpio >/dev/null && mkinitcpio_presets; then
    echo mkinitcpio
  elif command -v update-initramfs >/dev/null; then
    echo update-initramfs
  elif command -v dracut >/dev/null; then
    echo dracut
  else
    echo none
  fi
}
rebuild_initramfs() {
  local tool
  tool="$(initramfs_tool)"
  case "$tool" in
    dracut)
      echo "Rebuilding initramfs with dracut (dracut --regenerate-all --force)"
      dracut --regenerate-all --force ;;
    mkinitcpio)
      echo "Rebuilding initramfs with mkinitcpio (mkinitcpio -P)"
      mkinitcpio -P ;;
    update-initramfs)
      echo "Rebuilding initramfs with update-initramfs -u"
      update-initramfs -u ;;
    *)
      echo "No usable initramfs tool found (dracut configured, mkinitcpio" >&2
      echo "presets in $MKINITCPIO_PRESET_DIR, or update-initramfs)." >&2
      return 2 ;;
  esac
}

if command -v plymouth-set-default-theme >/dev/null; then
  if plymouth-set-default-theme koollook; then
    echo "Plymouth default theme: koollook"
  else
    echo "Warning: plymouth-set-default-theme koollook failed; theme" >&2
    echo "files are installed, default theme may be unchanged." >&2
    PARTIAL=1
  fi
  if ! rebuild_initramfs; then
    echo "Warning: initramfs rebuild did not complete. SDDM + Plymouth" >&2
    echo "themes are installed and Plymouth default is set, but the" >&2
    echo "boot splash will not change until you rebuild manually, e.g.:" >&2
    echo "  dracut --regenerate-all --force   # CachyOS / dracut" >&2
    echo "  mkinitcpio -P                     # Arch with presets" >&2
    echo "  update-initramfs -u               # Debian/Ubuntu" >&2
    PARTIAL=1
  fi
else
  echo "plymouth-set-default-theme not found; theme files installed only." >&2
  PARTIAL=1
fi

if [[ "$PARTIAL" -eq 1 ]]; then
  echo "KoollooK system pieces partially installed (SDDM + Plymouth" >&2
  echo "themes in place; initramfs rebuild still needed, see above)." >&2
  exit 3
fi
echo "KoollooK system pieces installed (SDDM + Plymouth)."
