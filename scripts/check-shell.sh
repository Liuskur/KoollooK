#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
# Run shellcheck over KoollooK shell scripts when it is installed;
# cleanly skip (exit 0) when it is not, so CI/dev machines without
# shellcheck do not fail for a missing optional tool.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if ! command -v shellcheck >/dev/null 2>&1; then
  echo "check-shell: shellcheck not found, skipping shell static analysis"
  exit 0
fi
mapfile -t scripts < <(
  find "$ROOT/scripts" "$ROOT/tests" "$ROOT/theme" "$ROOT/accessibility" \
       "$ROOT/plasmoids" -name '*.sh' -type f 2>/dev/null | sort
  [[ -f "$ROOT/update.sh" ]] && echo "$ROOT/update.sh"
)
if [[ ${#scripts[@]} -eq 0 ]]; then
  echo "check-shell: no shell scripts found under $ROOT"
  exit 0
fi
echo "check-shell: shellcheck ${#scripts[@]} script(s)"
shellcheck --severity=warning "${scripts[@]}"
