#!/usr/bin/env python3
"""Locked rule: every player-visible runtime string is Simplified Chinese.

Scans GDScript string literals under runtime/scripts and the visible fields of the runtime's
JSON data (SRD wiki, spells, bundled placeholder pack) for Latin words. Dice notation
(1d6, d20, 2d8+3) is the only Latin allowed, matching tools/pack-export's zh-CN guard.

Not scanned (developer-facing): comments, dictionary keys, lowercase identifiers
(ids, slot ids, paths, modifier keys), print/push_warning/push_error/assert arguments,
the pack validator/loader/art and audio resolver diagnostics, tests, and lines marked `# zh-ok`.

Exit code 1 lists every offending string as file:line.
"""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
RUNTIME = ROOT / "runtime"
DEV_ONLY = {"scripts/pack/pack_validator.gd", "scripts/pack/pack_loader.gd", "scripts/pack/art_resolver.gd",
            "scripts/pack/audio_resolver.gd", "scripts/dev/campaign_smoke.gd"}
VISIBLE_KEYS = {"text", "name", "title", "label", "description", "body", "bio", "lean_label", "bark", "intro_bark",
                "locked_text", "roll_text", "reason", "summary", "notes_visible", "hint", "blurb"}
JSON_SCOPES = ["data/srd/rules_wiki.json", "data/srd/spells.json", "data/classes.json", "data/creation.json", "packs/placeholder"]

STR_RE = re.compile(r'"((?:[^"\\]|\\.)*)"')
DEV_CALL = re.compile(r"\b(print|printerr|push_warning|push_error|assert|print_debug)\s*\(")
IDENT = re.compile(r"^[a-z0-9_.#:/\-+%=,*?<>!\[\]{}()|^$\\]*$")
TOKEN = re.compile(r"[A-Za-z0-9]+")
DICE = re.compile(r"^\d*d\d+$")
# License names that CC-BY attribution must spell out.
LICENSE_WORDS = {"SRD", "CC", "BY"}
FMT = re.compile(r"%[-+0-9.]*[sdfxXc%]")
BBCODE = re.compile(r"\[/?[a-z_]+(=[^\]]*)?\]")
HEX = re.compile(r"#[0-9a-fA-F]{3,8}\b")
TEMPLATE = re.compile(r"\{[a-z_][a-z0-9_]*\}")


GODOT_NAMES = {"Button", "Label", "RichTextLabel", "LineEdit", "ItemList", "ProgressBar", "PanelContainer",
               "HBoxContainer", "VBoxContainer", "ScrollContainer", "TextureRect", "Control"}
NODE_NAME = re.compile(r"^\s*[\w.]*\bname\s*=\s*\"[A-Za-z]+\"\s*$")


def latin_words(s: str) -> list:
    if s in GODOT_NAMES:
        return []
    s = s.replace("\\n", " ").replace("\\t", " ")
    s = BBCODE.sub(" ", FMT.sub("0", HEX.sub(" ", TEMPLATE.sub(" ", s))))
    return [t for t in TOKEN.findall(s) if re.search(r"[A-Za-z]", t) and not DICE.match(t.lower()) and t not in LICENSE_WORDS]


def scan_gd(path: pathlib.Path, rel: str, out: list) -> None:
    for i, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        code = line.split("#", 1)[0] if not re.search(r'"[^"]*#', line) else line
        stripped = line.strip()
        if stripped.startswith("#") or stripped.startswith("##") or "# zh-ok" in line:
            continue
        if NODE_NAME.match(line) or DEV_CALL.search(line) or stripped.startswith("class_name") or stripped.startswith("extends"):
            continue
        for m in STR_RE.finditer(code):
            s = m.group(1)
            after = code[m.end():].lstrip()
            if after.startswith(":") and not after.startswith(":="):
                continue  # dictionary key
            if IDENT.match(s):
                continue
            words = latin_words(s)
            if words:
                out.append(f"{rel}:{i}: \"{s}\" -> {' '.join(words[:5])}")


def scan_json(o, where: str, out: list) -> None:
    if isinstance(o, list):
        for i, v in enumerate(o):
            scan_json(v, f"{where}[{i}]", out)
    elif isinstance(o, dict):
        for k, v in o.items():
            if k in VISIBLE_KEYS and isinstance(v, str):
                words = latin_words(v)
                if words:
                    out.append(f"{where}.{k}: \"{v[:60]}\" -> {' '.join(words[:5])}")
            else:
                scan_json(v, f"{where}.{k}", out)


def main() -> int:
    out: list = []
    for p in sorted((RUNTIME / "scripts").rglob("*.gd")):
        rel = p.relative_to(RUNTIME).as_posix()
        if rel not in DEV_ONLY:
            scan_gd(p, rel, out)
    for scope in JSON_SCOPES:
        base = RUNTIME / scope
        files = sorted(base.rglob("*.json")) if base.is_dir() else [base]
        for f in files:
            if f.name == "art_slots.json":
                continue
            data = json.loads(f.read_text(encoding="utf-8"))
            if f.name == "rules_wiki.json":
                data = data.get("entries", data)
            scan_json(data, f.relative_to(RUNTIME).as_posix(), out)
    for line in out:
        print(line)
    print(f"zh-CN visible-text check: {len(out)} English string(s)")
    return 1 if out else 0


if __name__ == "__main__":
    sys.exit(main())
