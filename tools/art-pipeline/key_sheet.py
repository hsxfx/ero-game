#!/usr/bin/env python3
"""Key a #00FF00 icon/UI sheet to transparency and split it into cells (docs/art-slots.md, `ui` generation).

    python3 tools/art-pipeline/key_sheet.py SHEET --grid COLSxROWS --out DIR --names a,b,c [--size 256]

Only near-pure green is removed (soft ramp + despill), so greens inside icons survive.
Each cell is trimmed to its content, padded to a square with a ~10% margin and resized
to --size. Writes DIR/<name>.png; then pick each file with art.mjs. Needs Pillow.
"""
import argparse
import os

from PIL import Image


def key(im):
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, _ = px[x, y]
            # How far green dominates the other channels; 0 = not background.
            dom = g - max(r, b)
            if dom > 120 and g > 160:
                px[x, y] = (0, 0, 0, 0)
                continue
            if dom > 40:
                a = int(255 * max(0.0, min(1.0, (120 - dom) / 80)))
                g = max(r, b) + (g - max(r, b)) // 4
                px[x, y] = (r, g, b, a)
    return im


def cell_icon(im, size, margin=0.1):
    box = im.getchannel("A").point(lambda a: 255 if a > 24 else 0).getbbox()
    if not box:
        raise SystemExit("empty cell")
    crop = im.crop(box)
    side = int(max(crop.size) / (1 - 2 * margin))
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.alpha_composite(crop, ((side - crop.width) // 2, (side - crop.height) // 2))
    return sq.resize((size, size), Image.LANCZOS)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("sheet")
    ap.add_argument("--grid", default="1x1")
    ap.add_argument("--out", required=True)
    ap.add_argument("--names", required=True)
    ap.add_argument("--size", type=int, default=256)
    a = ap.parse_args()
    cols, rows = (int(v) for v in a.grid.split("x"))
    names = a.names.split(",")
    if len(names) != cols * rows:
        raise SystemExit(f"--names needs {cols * rows} entries")
    sheet = key(Image.open(a.sheet))
    os.makedirs(a.out, exist_ok=True)
    cw, ch = sheet.width // cols, sheet.height // rows
    for i, name in enumerate(names):
        c, r = i % cols, i // cols
        icon = cell_icon(sheet.crop((c * cw, r * ch, (c + 1) * cw, (r + 1) * ch)), a.size)
        path = os.path.join(a.out, f"{name}.png")
        icon.save(path)
        print(path)


if __name__ == "__main__":
    main()
