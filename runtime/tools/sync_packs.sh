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
  rm -rf "$dst/$id/studio"  # Studio authoring sources; the runtime only reads the exported pack files.
  # UI art (png: frames, icons, rings) stays lossless so nine-slice borders and thin lines don't
  # pick up artifacts.
  find "$dst/$id" -name '*.png' | while read -r f; do
    [ -f "$f.import" ] || printf '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=0\n' > "$f.import"
  done
  # Photos (jpg/webp) import as lossy WebP at the project's resolution cap, slightly more
  # compressed than the project default: they are most of every chapter's download.
  find "$dst/$id" \( -name '*.jpg' -o -name '*.jpeg' -o -name '*.webp' \) | while read -r f; do
    [ -f "$f.import" ] || printf '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\ncompress/mode=1\ncompress/lossy_quality=0.75\nprocess/size_limit=2048\n' > "$f.import"
  done
  echo "bundled $id"
done
