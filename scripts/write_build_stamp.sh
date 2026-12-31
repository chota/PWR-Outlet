#!/bin/sh
# Write the short git SHA for this build. Never write into the source tree.
set -eu

stamp="unknown"
root="${SRCROOT:-}"
if [ -z "$root" ]; then
  root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
fi

if command -v git >/dev/null 2>&1 && git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  short=$(git -C "$root" rev-parse --short HEAD 2>/dev/null || true)
  if [ -n "$short" ]; then
    stamp="$short"
    if [ -n "$(git -C "$root" status --porcelain 2>/dev/null || true)" ]; then
      stamp="${stamp}-dirty"
    fi
  fi
fi

out_dir="${DERIVED_FILE_DIR:-}"
if [ -z "$out_dir" ]; then
  echo "DERIVED_FILE_DIR is required" >&2
  exit 1
fi
mkdir -p "$out_dir"
printf '%s\n' "$stamp" > "${out_dir}/OutletCommit.txt"

bundle_dir="${TARGET_BUILD_DIR:-}/${UNLOCALIZED_RESOURCES_FOLDER_PATH:-}"
if [ -n "${TARGET_BUILD_DIR:-}" ] && [ -n "${UNLOCALIZED_RESOURCES_FOLDER_PATH:-}" ]; then
  mkdir -p "$bundle_dir"
  cp "${out_dir}/OutletCommit.txt" "${bundle_dir}/OutletCommit.txt"
fi
