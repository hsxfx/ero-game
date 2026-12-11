#!/usr/bin/env bash
# Copies every repo-level content pack (packs/<id>/ with a manifest.json) into
# runtime/packs/<id>/ so exported builds bundle it under res://packs/.
# The editor and headless runs already read ../packs directly; exports cannot.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
src="$here/../packs"
dst="$here/packs"
[ -d "$src" ] || exit 0
for dir in "$src"/*/; do
  id="$(basename "$dir")"
  case "$id" in schema|template|placeholder) continue ;; esac
  [ -f "$dir/manifest.json" ] || { echo "skip $id (no manifest.json)"; continue; }
  rm -rf "${dst:?}/$id"
  cp -r "$dir" "$dst/$id"
  echo "bundled $id"
done
