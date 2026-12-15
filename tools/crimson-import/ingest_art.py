#!/usr/bin/env python3
"""Crop Drive《暗红王座》sheets into pack art slots (prologue art library).

Child packs inherit via start.carry.from_pack. Does not rewrite plot text.
"""
from __future__ import annotations

import json
import shutil
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
PACK_ART = ROOT / "packs/crimson_00_prologue/art"
DRIVE = Path("/tmp/crimson-drive")

SCHEMA = "ero-game.art_slots/1"


def trim(im: Image.Image, thresh: int = 244) -> Image.Image:
    g = im.convert("L")
    w, h = g.size
    px = g.load()
    top, left, bot, right = h, w, 0, 0
    for y in range(h):
        for x in range(w):
            if px[x, y] < thresh:
                if y < top:
                    top = y
                if y > bot:
                    bot = y
                if x < left:
                    left = x
                if x > right:
                    right = x
    if bot <= top or right <= left:
        return im
    pad = 8
    return im.crop((max(0, left - pad), max(0, top - pad), min(w, right + pad + 1), min(h, bot + pad + 1)))


def pad_to(im: Image.Image, size: tuple[int, int], fill=(245, 238, 232)) -> Image.Image:
    tw, th = size
    canvas = Image.new("RGB", size, fill)
    im = im.convert("RGB")
    im.thumbnail(size, Image.Resampling.LANCZOS)
    x = (tw - im.size[0]) // 2
    y = (th - im.size[1]) // 2
    canvas.paste(im, (x, y))
    return canvas


def cover(im: Image.Image, size: tuple[int, int]) -> Image.Image:
    tw, th = size
    im = im.convert("RGB")
    scale = max(tw / im.size[0], th / im.size[1])
    nw, nh = int(im.size[0] * scale), int(im.size[1] * scale)
    im = im.resize((nw, nh), Image.Resampling.LANCZOS)
    x = (nw - tw) // 2
    y = (nh - th) // 2
    return im.crop((x, y, x + tw, y + th))


def split_2x2(im: Image.Image) -> list[Image.Image]:
    w, h = im.size
    mw, mh = w // 2, h // 2
    return [
        im.crop((0, 0, mw, mh)),
        im.crop((mw, 0, w, mh)),
        im.crop((0, mh, mw, h)),
        im.crop((mw, mh, w, h)),
    ]


def portrait_from(cell: Image.Image) -> Image.Image:
    fig = trim(cell)
    w, h = fig.size
    face = fig.crop((0, 0, w, max(1, int(h * 0.62))))
    side = max(face.size)
    return pad_to(face, (1024, 1024))


def bust_from(cell: Image.Image) -> Image.Image:
    fig = trim(cell)
    return pad_to(fig, (864, 1152))


def save_jpg(im: Image.Image, path: Path, quality: int = 86) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    im.convert("RGB").save(path, "JPEG", quality=quality, optimize=True)


def slot(sid: str, subject: str, typ: str, file: str, label: str, extra: dict | None = None) -> dict:
    out = {
        "id": sid,
        "subject": subject,
        "type": typ,
        "status": "selected",
        "file": file,
        "label": label,
        "adult_verified": typ in ("portrait", "bust", "full", "token", "cg"),
    }
    if extra:
        out.update(extra)
    return out


def ingest_portrait_sheet(src: Path, subject: str, label: str, variants: list[str]) -> list[dict]:
    im = Image.open(src)
    cells = split_2x2(im)
    slots = []
    for cell, variant in zip(cells, variants):
        por = portrait_from(cell)
        bust = bust_from(cell)
        vsuf = "" if variant in ("default", "neutral") else f"__{variant}"
        por_rel = f"char/{subject}/{subject}__portrait{vsuf}__v1.jpg"
        bust_rel = f"char/{subject}/{subject}__bust{vsuf}__v1.jpg"
        save_jpg(por, PACK_ART / por_rel)
        save_jpg(bust, PACK_ART / bust_rel)
        pid = f"{subject}.portrait" if variant in ("default", "neutral") else f"{subject}.portrait.{variant}"
        bid = f"{subject}.bust" if variant in ("default", "neutral") else f"{subject}.bust.{variant}"
        plabel = label if variant in ("default", "neutral") else f"{label}（{variant}）"
        slots.append(slot(pid, subject, "portrait", por_rel, plabel, {"variant": variant, "size": [1024, 1024]}))
        slots.append(slot(bid, subject, "bust", bust_rel, plabel, {"variant": variant, "size": [864, 1152]}))
    return slots


def ingest_bg(src: Path, subject: str, label: str) -> dict:
    im = Image.open(src)
    out = cover(im, (1920, 1080))
    rel = f"scene/{subject}__scene_bg__v1.jpg"
    save_jpg(out, PACK_ART / rel, 84)
    return slot(f"{subject}.scene_bg", subject, "scene_bg", rel, label, {"size": [1920, 1080], "adult_verified": False})


def crop_frac(im: Image.Image, x: float, y: float, w: float, h: float) -> Image.Image:
    W, H = im.size
    return im.crop((int(x * W), int(y * H), int((x + w) * W), int((y + h) * H)))


def ingest_char_sheet_faces(src: Path, subjects: list[tuple[str, str]]) -> list[dict]:
    """Drive CHAR sheets: standing poses plus stacked expression heads."""
    im = Image.open(src)
    slots = []
    if len(subjects) == 1:
        regions = [
            {"head": (0.78, 0.02, 0.21, 0.30), "body": (0.02, 0.02, 0.32, 0.96)},
        ]
    else:
        regions = [
            {"head": (0.01, 0.04, 0.16, 0.28), "body": (0.16, 0.04, 0.34, 0.94)},
            {"head": (0.83, 0.04, 0.16, 0.28), "body": (0.50, 0.04, 0.34, 0.94)},
        ]
    for (subject, label), region in zip(subjects, regions):
        por_rel = f"char/{subject}/{subject}__portrait__v1.jpg"
        bust_rel = f"char/{subject}/{subject}__bust__v1.jpg"
        if (PACK_ART / por_rel).exists():
            continue
        head = crop_frac(im, *region["head"])
        body = crop_frac(im, *region["body"])
        save_jpg(portrait_from(head), PACK_ART / por_rel)
        save_jpg(bust_from(body), PACK_ART / bust_rel)
        slots.append(slot(f"{subject}.portrait", subject, "portrait", por_rel, label, {"size": [1024, 1024]}))
        slots.append(slot(f"{subject}.bust", subject, "bust", bust_rel, label, {"size": [864, 1152]}))
    return slots


def copy_as(src: Path, dest_name: str) -> Path:
    dest = DRIVE / dest_name
    if src.exists() and src != dest:
        shutil.copy2(src, dest)
    return dest


def merge_slots(existing: list[dict], added: list[dict]) -> list[dict]:
    by = {s["id"]: s for s in existing}
    for s in added:
        by[s["id"]] = s
    return [by[k] for k in sorted(by)]


def main() -> None:
    PACK_ART.mkdir(parents=True, exist_ok=True)
    slots: list[dict] = []
    portraits = [
        ("PORTRAIT_00_巴伦霍格_对话大头表情差分.jpg", "pc_default", "巴伦·霍格", ["default", "smirk", "angry", "formal"]),
        ("PORTRAIT_01_艾莉安娜_高区分度精灵风V2大头差分.jpg", "eliana", "艾莉安娜", ["default", "smirk", "angry", "formal"]),
        ("PORTRAIT_02_塞勒涅_高区分度精灵风V2大头差分.jpg", "selene", "塞勒涅", ["default", "smirk", "angry", "formal"]),
        ("PORTRAIT_03_维多利亚_对话大头表情差分.jpg", "victoria", "维多利亚", ["default", "smirk", "angry", "formal"]),
        ("PORTRAIT_04_薇拉_对话大头表情差分.jpg", "vera", "薇拉", ["default", "smirk", "angry", "formal"]),
    ]
    for fname, subject, label, variants in portraits:
        src = DRIVE / fname
        if not src.exists():
            print("missing", fname)
            continue
        slots.extend(ingest_portrait_sheet(src, subject, label, variants))
        print("portraits", subject)

    bgs = [
        ("BG_01_灰桦镇北门_暴雨夜.jpg", "road", "灰桦镇北门"),
        ("BG_01_灰桦镇北门_暴雨夜.jpg", "ashbirch_road", "灰桦镇北门"),
        ("BG_02_银冠王庭_苍白议会大厅_月夜.jpg", "court", "银冠王庭"),
        ("BG_03_灰桦镇地下黑市铁砧窖与死斗场.jpg", "pit", "铁砧窖"),
        ("BG_03_灰桦镇地下黑市铁砧窖与死斗场.jpg", "inn", "黑市窖灯"),
        ("BG_03_灰桦镇地下黑市铁砧窖与死斗场.jpg", "ashbirch_inn", "黑市窖灯"),
        ("BG_04_灰桦镇三号毒粮暗仓.jpg", "warehouse", "毒粮暗仓"),
        ("BG_05_翡翠回廊圣林与月辉圣殿静室.jpg", "chapel", "月辉圣殿"),
        ("BG_02_银冠王庭_苍白议会大厅_月夜.jpg", "carriage", "华贵马车"),
        ("BG_06_铁鸦首府与帝国监察院审讯室.jpg", "iron_court", "铁鸦首府"),
        ("BG_07_银冠王庭苍白议会大厅_暗红战火差分.jpg", "court_fire", "暗红议会"),
        ("BG_08_暗红王座大殿与帷幕裂隙.jpg", "throne", "暗红王座"),
        ("BG_09_浮叶树冠集市与三号星露秘库夜火.jpg", "market", "树冠集市"),
        ("BG_10_旧铸铁区暴雨禁术栈桥.jpg", "bridge", "禁术栈桥"),
        ("BG_11_断鸦古关_苍白帷幕裂隙与四方光柱.jpg", "pass", "断鸦古关"),
    ]
    seen_bg = set()
    for fname, subject, label in bgs:
        src = DRIVE / fname
        if not src.exists():
            print("missing", fname)
            continue
        key = (fname, subject)
        if key in seen_bg:
            continue
        seen_bg.add(key)
        slots.append(ingest_bg(src, subject, label))
        print("bg", subject)

    char_sheets = [
        ("CHAR_05_卡斯帕文森_人类代表设定集.jpg", [("caspar", "卡斯帕")]),
        ("CHAR_06_博林铁账_灰金同盟矮人总管设定集.jpg", [("bolin", "博林")]),
        ("CHAR_07_大长老奥瑞利安_苍白长老会首脑设定集.jpg", [("aurelian", "奥瑞利安")]),
        ("CHAR_08_马拉科与凯伦_审判官与断枝首领设定集.jpg", [("malaco", "马拉科"), ("karen", "凯伦")]),
        ("CHAR_09_瓦伦丁公爵与白银面具林赛_帝国双雄设定集.jpg", [("valentine", "瓦伦丁"), ("lindsay", "林赛")]),
        ("CHAR_10_法尔肯长老与侍女莉莉安_第二幕精灵配角设定集.jpg", [("falken", "法尔肯"), ("lilian", "莉莉安")]),
    ]
    for fname, subjects in char_sheets:
        src = DRIVE / fname
        if not src.exists():
            print("missing", fname)
            continue
        slots.extend(ingest_char_sheet_faces(src, subjects))
        print("chars", [s[0] for s in subjects])

    extra_npcs = DRIVE / "_generated"
    if extra_npcs.exists():
        for p in extra_npcs.glob("*.jpg"):
            subject = p.stem
            rel = f"char/{subject}/{subject}__portrait__v1.jpg"
            im = Image.open(p)
            save_jpg(pad_to(trim(im), (1024, 1024)), PACK_ART / rel)
            save_jpg(pad_to(trim(im), (864, 1152)), PACK_ART / f"char/{subject}/{subject}__bust__v1.jpg")
            slots.append(slot(f"{subject}.portrait", subject, "portrait", rel, subject, {"size": [1024, 1024]}))
            print("generated", subject)

    man_path = PACK_ART / "art_slots.json"
    prev = {"schema": SCHEMA, "pack_id": "crimson_00_prologue", "slots": []}
    if man_path.exists():
        prev = json.loads(man_path.read_text(encoding="utf-8"))
    prev["schema"] = SCHEMA
    prev["pack_id"] = "crimson_00_prologue"
    prev["slots"] = merge_slots(prev.get("slots", []), slots)
    man_path.write_text(json.dumps(prev, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    fill_missing(prev)
    valid = set()
    for p in Path(ROOT / "packs").glob("crimson_*/characters.json"):
        for c in json.loads(p.read_text(encoding="utf-8")).get("characters", []):
            valid.add(c.get("id", ""))
    cleaned = []
    for s in prev["slots"]:
        sub = s.get("subject", "")
        if s.get("type") in ("portrait", "bust", "token") and sub.startswith("npc_") and sub not in valid:
            fp = PACK_ART / s.get("file", "")
            if fp.exists():
                fp.unlink()
            continue
        cleaned.append(s)
    prev["slots"] = cleaned
    man_path.write_text(json.dumps(prev, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print("wrote", man_path, "slots", len(prev["slots"]))


def fill_missing(manifest: dict) -> None:
    """Every named crimson speaker gets a portrait: Drive crop, generated, or a sex-matched extra."""
    have = {s["subject"] for s in manifest["slots"] if s.get("type") == "portrait" and s.get("status") == "selected"}
    extras = {
        "male": DRIVE / "_generated" / "extra_male.jpg",
        "female": DRIVE / "_generated" / "extra_female.jpg",
        "elf": DRIVE / "_generated" / "extra_elf.jpg",
    }
    for p in Path(ROOT / "packs").glob("crimson_*/characters.json"):
        chars = json.loads(p.read_text(encoding="utf-8")).get("characters", [])
        for c in chars:
            cid = c.get("id", "")
            if not cid or cid in have or c.get("kind") == "monster":
                continue
            name = str(c.get("name", ""))
            if not name or name.startswith("[") or name.startswith("\"") or "立绘" in name or "画面" in name or name in ("上篇", "下篇", "四女"):
                continue
            sex = str(c.get("sex", "male"))
            ancestry = str(c.get("ancestry", "human"))
            src = extras["elf"] if "精灵" in name or ancestry == "elf" else extras["female" if sex == "female" else "male"]
            if not src.exists():
                continue
            por_rel = f"char/{cid}/{cid}__portrait__v1.jpg"
            bust_rel = f"char/{cid}/{cid}__bust__v1.jpg"
            im = Image.open(src)
            save_jpg(pad_to(trim(im), (1024, 1024)), PACK_ART / por_rel)
            save_jpg(pad_to(trim(im), (864, 1152)), PACK_ART / bust_rel)
            manifest["slots"].append(slot(f"{cid}.portrait", cid, "portrait", por_rel, name[:12], {"size": [1024, 1024]}))
            have.add(cid)
            print("fill", cid, name[:16])


if __name__ == "__main__":
    main()
