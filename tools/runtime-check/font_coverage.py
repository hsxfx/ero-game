#!/usr/bin/env python3
"""Fails when player-facing text uses a character the embedded UI font cannot draw.

Web builds have no system font fallback, so a missing glyph shows as a box. Scans every text
file under runtime/ and packs/ (same set the subset is built from) for non-ASCII characters
missing from every font in runtime/fonts/ (the UI font plus its symbol fallbacks). Fix: rerun
tools/fonts/build_cjk_subset.py.

    pip install fonttools brotli && python3 tools/runtime-check/font_coverage.py
"""
import pathlib
import sys
import unicodedata

from fontTools.ttLib import TTFont

ROOT = pathlib.Path(__file__).resolve().parents[2]
FONTS = sorted((ROOT / "runtime" / "fonts").glob("*.woff2"))
TEXT_SUFFIXES = {".gd", ".json"}
IGNORED_CATEGORIES = {"Cc", "Cf", "Zl", "Zp", "Cs", "Co"}


def main():
    cmap = set()
    for f in FONTS:
        cmap |= set(TTFont(f).getBestCmap())
    missing = {}
    for base in ("runtime", "packs"):
        for p in sorted((ROOT / base).rglob("*")):
            if not p.is_file() or p.suffix not in TEXT_SUFFIXES or ".godot" in p.parts:
                continue
            for ch in set(p.read_text(encoding="utf-8")):
                if ord(ch) < 0x80 or unicodedata.category(ch) in IGNORED_CATEGORIES:
                    continue
                if ord(ch) not in cmap:
                    missing.setdefault(ch, p.relative_to(ROOT))
    for ch, where in sorted(missing.items()):
        print(f"::error file={where}::character {ch!r} (U+{ord(ch):04X}) is in none of the runtime/fonts subsets; rerun tools/fonts/build_cjk_subset.py")
    print(f"font coverage: {len(cmap)} code points in {len(FONTS)} fonts, {len(missing)} missing")
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())
