#!/usr/bin/env python3
"""Builds the UI fonts every build embeds (runtime/fonts/*.woff2).

Web exports cannot fall back to system fonts, so without an embedded CJK font all zh-CN text
renders as boxes. The subset is Noto Sans SC (SIL OFL 1.1) at weight 400 limited to ASCII,
Latin-1, general and CJK punctuation, full-width forms, all of GB2312 (6763 hanzi) and every
character used anywhere in runtime/ and packs/ text files. Used symbols Noto Sans SC lacks
(combat and stat glyphs) come from Noto Sans Symbols and Symbols 2 subsets, which the theme
chains as fallbacks.

    pip install fonttools brotli
    g=https://github.com/google/fonts/raw/main/ofl
    curl -sSLo /tmp/NotoSansSC.ttf "$g/notosanssc/NotoSansSC%5Bwght%5D.ttf"
    curl -sSLo /tmp/Sym.ttf "$g/notosanssymbols/NotoSansSymbols%5Bwght%5D.ttf"
    curl -sSLo /tmp/Sym2.ttf "$g/notosanssymbols2/NotoSansSymbols2-Regular.ttf"
    python3 tools/fonts/build_cjk_subset.py /tmp/NotoSansSC.ttf /tmp/Sym.ttf /tmp/Sym2.ttf

tools/runtime-check/font_coverage.py fails CI when new text uses a character outside the subset;
rerun this script then.
"""
import pathlib
import sys

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = pathlib.Path(__file__).resolve().parents[2]
FONTS = ROOT / "runtime" / "fonts"
OUTS = ["NotoSansSC-Regular-subset.woff2", "NotoSansSymbols-subset.woff2", "NotoSansSymbols2-subset.woff2"]
TEXT_SUFFIXES = {".gd", ".json", ".md", ".txt", ".csv"}


def gb2312_chars():
    out = set()
    for hi in range(0xA1, 0xF8):
        for lo in range(0xA1, 0xFF):
            try:
                out.add(bytes([hi, lo]).decode("gb2312"))
            except UnicodeDecodeError:
                pass
    return out


def used_chars():
    out = set()
    for base in ("runtime", "packs"):
        for p in (ROOT / base).rglob("*"):
            if p.is_file() and p.suffix in TEXT_SUFFIXES and ".godot" not in p.parts:
                try:
                    out |= set(p.read_text(encoding="utf-8"))
                except UnicodeDecodeError:
                    pass
    return out


def wanted():
    chars = {chr(c) for c in range(0x20, 0x7F)} | {chr(c) for c in range(0xA0, 0x100)}
    for lo, hi in ((0x2000, 0x206F), (0x3000, 0x303F), (0xFF00, 0xFFEF)):
        chars |= {chr(c) for c in range(lo, hi + 1)}
    return chars | gb2312_chars() | used_chars()


def build(src, chars, out):
    font = TTFont(src)
    if "fvar" in font:
        font = instancer.instantiateVariableFont(font, {"wght": 400})
    cmap = font.getBestCmap()
    unicodes = [ord(c) for c in chars if ord(c) in cmap]
    opts = subset.Options()
    opts.flavor = "woff2"
    opts.layout_features = ["*"]
    opts.name_IDs = ["*"]
    opts.notdef_outline = True
    sub = subset.Subsetter(opts)
    sub.populate(unicodes=unicodes)
    sub.subset(font)
    path = FONTS / out
    font.flavor = "woff2"
    font.save(path)
    print(f"wrote {path.relative_to(ROOT)} ({path.stat().st_size // 1024} KiB, {len(unicodes)} code points)")
    return set(chr(u) for u in unicodes)


# Godot sizes a line by the tallest font in the fallback chain, and the symbol fonts are much
# taller than Noto Sans SC (about 2.1 em vs 1.45 em), so their vertical metrics are rewritten to
# the base font's. Glyphs may overhang the box; Godot does not clip them.
def match_metrics(path, base):
    font = TTFont(path)
    scale = font["head"].unitsPerEm / base["head"].unitsPerEm
    for table, attrs in (("hhea", ("ascent", "descent", "lineGap")), ("OS/2", ("sTypoAscender", "sTypoDescender", "sTypoLineGap", "usWinAscent", "usWinDescent"))):
        for a in attrs:
            setattr(font[table], a, round(getattr(base[table], a) * scale))
    font.flavor = "woff2"
    font.save(path)


def main(sources):
    FONTS.mkdir(parents=True, exist_ok=True)
    todo = {c for c in wanted() if len(c) == 1}
    symbols = {c for c in used_chars() if ord(c) >= 0x80}
    todo -= build(sources[0], todo, OUTS[0])
    todo &= symbols
    base = TTFont(FONTS / OUTS[0])
    for src, out in zip(sources[1:], OUTS[1:]):
        todo -= build(src, todo, out)
        match_metrics(FONTS / out, base)
    left = sorted(c for c in todo if c.isprintable() and not c.isspace())
    if left:
        print("not covered by any source font: " + " ".join(f"U+{ord(c):04X}" for c in left))


if __name__ == "__main__":
    main(sys.argv[1:] if len(sys.argv) > 1 else ["/tmp/NotoSansSC.ttf", "/tmp/Sym.ttf", "/tmp/Sym2.ttf"])
