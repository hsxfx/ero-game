#!/usr/bin/env bash
# Web export with chapter media split out of the main pck:
#   <out>/index.{html,js,wasm,pck}            base build: engine, scripts, fonts, every pack's JSON
#   <out>/respacks/<pack>.<hash>.pck          one per content pack: its art/audio, loaded on demand
# res://respacks.json (inside index.pck) lists the resource packs; scripts/pack/res_packs.gd
# downloads a chapter's pack (and its parents') when that chapter boots, and the next chapters'
# in the background. Names carry a content hash so servers can cache them forever.
#
# Desktop and Android presets are untouched and still bundle everything.
# Usage (from runtime/): tools/export_web.sh <out dir>   (needs GODOT, default ~/godot/godot)
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
out="$(mkdir -p "$1" && cd "$1" && pwd)"
godot="${GODOT:-$HOME/godot/godot}"
cd "$here"

presets_bak="$(mktemp)"
cp export_presets.cfg "$presets_bak"
cleanup() { cp "$presets_bak" export_presets.cfg; rm -f "$presets_bak" respacks.json; }
trap cleanup EXIT

tools/sync_packs.sh > /dev/null
"$godot" --headless --path . --import > /dev/null 2>&1 || true

media_re='\.(jpg|jpeg|png|webp|ogg|wav|mp3)$'
next_preset="$(grep -c '^\[preset\.[0-9]*\]$' "$presets_bak")"
web_options="$(sed -n '/^\[preset\.0\.options\]/,/^\[preset\.1\]/p' "$presets_bak" | sed '1d;$d')"
rm -rf "$out/respacks"
mkdir -p "$out/respacks"
index="{"
sep=""
for dir in packs/*/; do
  id="$(basename "$dir")"
  [ -f "$dir/manifest.json" ] || continue
  files="$(find "$dir" -type f | { grep -iE "$media_re" || true; } | sort | sed 's#^#"res://#; s#$#"#' | paste -sd, -)"
  [ -n "$files" ] || continue
  cp "$presets_bak" export_presets.cfg
  printf '\n[preset.%d]\n\nname="WebRespack"\nplatform="Web"\nrunnable=false\ndedicated_server=false\ncustom_features=""\nexport_filter="resources"\nexport_files=PackedStringArray(%s)\ninclude_filter=""\nexclude_filter=""\nexport_path=""\nencryption_include_filters=""\nencryption_exclude_filters=""\nencrypt_pck=false\nencrypt_directory=false\n\n[preset.%d.options]\n\n%s\n' "$next_preset" "$files" "$next_preset" "$web_options" >> export_presets.cfg
  raw="$(mktemp --suffix=.pck)"
  "$godot" --headless --path . --export-pack "WebRespack" "$raw" > "$out/respacks/.export.log" 2>&1 || { tail -5 "$out/respacks/.export.log" >&2; exit 1; }
  name="$(python3 tools/respack.py "$raw" "$id" "$out/respacks")"
  rm -f "$raw" "$out/respacks/.export.log"
  bytes="$(stat -c %s "$out/respacks/$name")"
  parent="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("start",{}).get("carry",{}).get("from_pack",""))' "$dir/manifest.json")"
  index+="$sep\"$id\":{\"file\":\"respacks/$name\",\"bytes\":$bytes,\"parent\":\"$parent\"}"
  sep=","
  echo "respack $id: $name ($((bytes / 1024)) KiB)"
done
index+="}"
printf '{"format":"ero-game.respacks/1","packs":%s}\n' "$index" > respacks.json

# Base: the Web preset minus pack media (their .import remaps and imported textures go with them).
cp "$presets_bak" export_presets.cfg
python3 - <<'EOF'
import re
p = "export_presets.cfg"
s = open(p).read()
head, sep, rest = s.partition('name="Web"\n')
media = ",".join(f"packs/*.{e}" for e in ("jpg", "jpeg", "png", "webp", "ogg", "wav", "mp3"))
rest = re.sub(r'^exclude_filter="([^"]*)"', lambda m: f'exclude_filter="{m.group(1)},{media}"' if m.group(1) else f'exclude_filter="{media}"', rest, count=1, flags=re.M)
open(p, "w").write(head + sep + rest)
EOF
"$godot" --headless --path . --export-release "Web" "$out/index.html" > /dev/null 2>&1
test -s "$out/index.pck" || { echo "web export failed" >&2; exit 1; }
echo "base index.pck: $(( $(stat -c %s "$out/index.pck") / 1024 )) KiB"
