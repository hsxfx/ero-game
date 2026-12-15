#!/usr/bin/env python3
"""Map Drive《暗红王座》分幕 txt into chained ADV packs.

Does not rewrite dialogue or scene-description prose. Meta packing notes
(大纲备注, 结算面板, 规范说明) are dropped; rest gates, wrap, checks and
lite fights are framework around the script.
"""
from __future__ import annotations

import argparse
import json
import re
import shutil
from pathlib import Path

from beats import (
    beats_from_plain,
    beats_from_speaker,
    display_name,
    is_title_card,
    parse_speaker_line,
    speaker_id,
    split_len,
    NARRATION_MAX,
)

ROOT = Path(__file__).resolve().parents[2]
SCRIPTS_DEFAULT = Path(
    "/cursor/stores/bc-75515dff-a7b7-45eb-b39b-e67dc185c20d/internal/crimson-scripts"
)

PACKS = [
    ("crimson_00_prologue", "00_序章_灰桦镇与窃契之夜.txt", "crimson_00", "序章：灰桦镇与窃契之夜", None, True),
    ("crimson_01a", "01_第一幕上_灰桦镇暗网与圣女初遇.txt", "crimson_01a", "第一幕上：灰桦镇暗网与圣女初遇", "crimson_00_prologue", False),
    ("crimson_01b", "01_第一幕下A_黑骑压境与维多利亚初交锋.txt", "crimson_01b", "第一幕下A：黑骑压境与维多利亚初交锋", "crimson_01a", False),
    ("crimson_01c", "01_第一幕下B_教廷伏击与启程翡翠回廊.txt", "crimson_01c", "第一幕下B：教廷伏击与启程翡翠回廊", "crimson_01b", False),
    ("crimson_02a", "02_第二幕上_翡翠回廊暗潮与断枝借刀.txt", "crimson_02a", "第二幕上：翡翠回廊暗潮与断枝借刀", "crimson_01c", False),
    ("crimson_02b", "02_第二幕中_圣辉静室与圣女初次破戒.txt", "crimson_02b", "第二幕中：圣辉静室与圣女初次破戒", "crimson_02a", False),
    ("crimson_02c", "02_第二幕下_公主密约暗门与二阶权柄.txt", "crimson_02c", "第二幕下：公主密约暗门与二阶权柄", "crimson_02b", False),
    ("crimson_03a", "03_第三幕壹_铁鸦首府与公爵鸿门宴.txt", "crimson_03a", "第三幕壹：铁鸦首府与公爵鸿门宴", "crimson_02c", False),
    ("crimson_03b", "03_第三幕贰_雨夜剥离禁术与忠犬挡刀.txt", "crimson_03b", "第三幕贰：雨夜剥离禁术与忠犬挡刀", "crimson_03a", False),
    ("crimson_03c", "03_第三幕叁_审讯室反杀与策反维多利亚.txt", "crimson_03c", "第三幕叁：审讯室反杀与策反维多利亚", "crimson_03b", False),
    ("crimson_03d", "03_第三幕肆_暗宅修罗场与老皇驾崩.txt", "crimson_03d", "第三幕肆：暗宅修罗场与老皇驾崩", "crimson_03c", False),
    ("crimson_04a", "04_第四幕上_重返银冠王庭与四方合围.txt", "crimson_04a", "第四幕上：重返银冠王庭与四方合围", "crimson_03d", False),
    ("crimson_04b", "04_第四幕中_月辉圣坛公审与圣女臣服.txt", "crimson_04b", "第四幕中：月辉圣坛公审与圣女臣服", "crimson_04a", False),
    ("crimson_04c", "04_第四幕下_王座反噬与艾莉安娜折服.txt", "crimson_04c", "第四幕下：王座反噬与艾莉安娜折服", "crimson_04b", False),
    ("crimson_05a", "05_第五幕上_白银面具与真相引爆.txt", "crimson_05a", "第五幕上：白银面具与真相引爆", "crimson_04c", False),
    ("crimson_05b", "05_第五幕下_四女反杀执棋者与夺权.txt", "crimson_05b", "第五幕下：四女反杀执棋者与夺权", "crimson_05a", False),
    ("crimson_06a", "06_终局上_暗红王座新神登基.txt", "crimson_06a", "终局上：暗红王座新神登基", "crimson_05b", False),
    ("crimson_06b", "06_终局下_无冕阴影与三大BE.txt", "crimson_06b", "终局下：无冕阴影与三大BE", "crimson_06a", False),
]

NEXT_TITLE = {PACKS[i][0]: PACKS[i + 1][3] for i in range(len(PACKS) - 1)}
NEXT_TITLE[PACKS[-1][0]] = "终局已至"

HEROINES = ("vera", "selene", "eliana", "victoria")
HEROINE_NAMES = {
    "vera": "薇拉",
    "selene": "塞勒涅",
    "eliana": "艾莉安娜",
    "victoria": "维多利亚",
}

SKILL_MAP = [
    ("欺瞒", "deception"),
    ("洞悉", "insight"),
    ("威吓", "intimidation"),
    ("说服", "persuasion"),
    ("调查", "investigation"),
    ("奥秘", "arcana"),
    ("察觉", "perception"),
    ("交涉", "persuasion"),
    ("潜行", "stealth"),
]

MALE_HINT = re.compile(
    r"队长|执事|审判官|公爵|脚夫|管事|卫兵|打手|赌客|税官|书吏|副官|队正|矮人|男人|老爷|皇帝|皇储|马库斯|卡斯帕|马拉科|博林|霍恩|罗宾|格雷|托姆|吉姆|林赛|瓦伦丁|奥瑞利安|索伦|凯伦|雷恩|霍克|霍尔"
)

SKIP_LINE = re.compile(
    r"(大纲备注|剧本规范|本节承接|所属章节|写作规范|核心出场|百万字级|结算面板|状态维度|附录：|"
    r"美术需求|CG_END|CG_BE|Loop\s*\d|当前结算详情|激活邪术|启动资金|核心同伴|"
    r"现场伪装走向|情报与暗线|后续剧情承接|极简大纲)"
)

SCENE_HEAD = re.compile(
    r"^(场次\s*[0-9A-Za-z\-]+[：:]|第[一二三四五六七八九十\d]+场|第一部分|第二部分|"
    r"第三部分|第四部分|【剪影|切镜[一二三四五六七八九十]|"
    r"终局|隐藏真结局|BE\s*\d)"
)

CHOICE_HEAD = re.compile(r"^【(分支选择|核心分支|关键|方向提示)")
OPTION_HEAD = re.compile(
    r"^(?:[•▶\*]\s*)?(?:选项\s*[A-Z0-9]+|分支\s*[0-9A-Z]+|[A-Z]\s*[：:])"
)
OPTION_HEAD2 = re.compile(r"^[•▶]\s*(?:分支|选项)")
CHECK_OK = re.compile(r"【检定成功")
CHECK_FAIL = re.compile(r"【检定失败")
CHECK_HINT = re.compile(r"检定提示|可接.{0,6}检定|此处可接")
MERGE_LINE = re.compile(r"无论选择|剧情汇入|汇入本场")
SPEAKER = re.compile(r"^(.{1,36}?)（([^）]{0,200})）[：:]\s*(.*)$")
SPEAKER2 = re.compile(r"^([^\s：:]{1,24})[：:]\s*(.*)$")
NOT_SPEAKER = re.compile(r"^(场次|第[一二三四五六七八九十\d]+场|选项|分支|序章|第一|第二|第三|第四|第五|终局|【)")

FIGHT_SCENE = re.compile(r"伏击|挡刀|斩杀马拉科|血刃狂潮|死刃")
REST_SCENE = re.compile(r"幕间|客栈|旅店|过夜|驿馆|静夜|子夜|窃契之夜|酒馆")
FLAG_RE = re.compile(r"FLAG_[A-Z0-9_]+")
PACK_OUTCOME_FLAGS = {
    "crimson_00_prologue": ["FLAG_PACT_COVER"],
    "crimson_01a": ["FLAG_SMUGGLE_LEDGER"],
    "crimson_02b": ["FLAG_SAINTESS_VOW"],
    "crimson_02c": ["FLAG_PRINCESS_DEAL"],
    "crimson_03b": ["FLAG_REP_FATE"],
    "crimson_03c": ["FLAG_SPY_COMPROMISE"],
    "crimson_04b": ["FLAG_COUNCIL_PURGE"],
    "crimson_05a": ["FLAG_TRUE_EXPLOSION"],
    "crimson_05b": ["FLAG_TRUE_EXPLOSION"],
}

ABS = {"str": 10, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 10}
MERGE_TEXT = "棋局继续往前走。"


def dump(obj) -> str:
    return json.dumps(obj, ensure_ascii=False, indent=1) + "\n"


def is_meta(line: str) -> bool:
    s = line.strip()
    if not s:
        return True
    if SKIP_LINE.search(s):
        return True
    if s.startswith("```") or s.startswith("`【"):
        return True
    if s.startswith("* ") or s.startswith("＊"):
        return True
    if re.match(r"^\t", line) and len(s) < 40:
        return True
    return False


def is_scene_head(s: str) -> bool:
    s = s.strip()
    if SCENE_HEAD.search(s):
        return True
    if re.match(r"^第[一二三四五六七八九十\d]+场", s):
        return True
    return False


def is_option(s: str) -> bool:
    s = s.strip()
    if OPTION_HEAD.match(s) or OPTION_HEAD2.match(s):
        return True
    if re.match(r"^选项\s*[ABC][：:（]", s):
        return True
    return False


def is_choice_open(s: str) -> bool:
    return bool(CHOICE_HEAD.match(s.strip()) or s.strip().startswith("▶ 分支") or s.strip().startswith("• 选项"))


def bg_for(title: str, fallback: str) -> str:
    pairs = [
        ("客栈", "inn"), ("旅店", "inn"), ("酒馆", "inn"), ("书房", "inn"),
        ("货栈", "warehouse"), ("棚", "warehouse"), ("粮仓", "warehouse"),
        ("死斗", "pit"), ("窖", "pit"), ("铁笼", "pit"),
        ("教堂", "chapel"), ("圣坛", "chapel"), ("圣殿", "chapel"),
        ("马车", "carriage"), ("车厢", "carriage"),
        ("王庭", "court"), ("王座", "court"), ("公堂", "court"),
        ("审讯", "court"), ("暗宅", "court"),
        ("北门", "road"), ("官道", "road"), ("林缘", "road"), ("营帐", "road"),
    ]
    for k, v in pairs:
        if k in title:
            return f"{v}.scene_bg"
    return fallback


def pick_skill(text: str) -> str:
    for zh, sk in SKILL_MAP:
        if zh in text:
            return sk
    return "insight"


def split_text(text: str) -> list[str]:
    return split_len(text, NARRATION_MAX)


class Packer:
    def __init__(self, pack_id: str, chapter_id: str, title: str, source: str, is_main: bool, parent: str | None):
        self.pack_id = pack_id
        self.chapter_id = chapter_id
        self.title = title
        self.source = source
        self.is_main = is_main
        self.parent = parent
        self.nodes: list[dict] = []
        self.speakers: dict[str, str] = {}
        self.flags: set[str] = set()
        self.encounters: list[dict] = []
        self.monsters: list[dict] = []
        self.rest_ids: list[str] = []
        self.scenes: list[str] = []
        self.has_major = False
        self.fight_n = 0
        self.fallback_bg = "road.scene_bg"
        self._i = 0
        self.overlay: dict = {}

    def nid(self, prefix: str = "s") -> str:
        self._i += 1
        return f"{prefix}_{self._i:04d}"

    def add_flag(self, name: str, value=True):
        self.flags.add(name)
        return {"kind": "flag", "flag": name, "value": value}

    def add_node(self, node: dict) -> str:
        if "id" not in node:
            node["id"] = self.nid()
        if "type" not in node:
            node["type"] = "dialogue"
        if "background" not in node:
            node["background"] = self.fallback_bg
        self.nodes.append(node)
        return node["id"]

    def emit_text(self, text: str, speaker: str | None, bg: str, extra: dict | None = None) -> list[str]:
        beats = beats_from_plain(text, speaker) if not speaker else beats_from_speaker(self.speakers.get(speaker, speaker), "", text, [])
        if speaker:
            for b in beats:
                if b.get("presentation") == "spoken":
                    b["speaker"] = speaker
        return self.emit_beats(beats, bg, extra)

    def emit_beats(self, beats: list[dict], bg: str, extra: dict | None = None) -> list[str]:
        ids = []
        for b in beats:
            n = {
                "type": "dialogue",
                "text": b["text"],
                "background": bg,
                "presentation": b.get("presentation") or ("spoken" if b.get("speaker") else "narration"),
            }
            if b.get("speaker"):
                n["speaker"] = b["speaker"]
                raw = b.get("speaker_raw") or self.speakers.get(b["speaker"], b["speaker"])
                self.speakers[b["speaker"]] = display_name(str(raw))
            if extra:
                n.update(extra)
                extra = None
            ids.append(self.add_node(n))
        return ids

    def link(self, ids: list[str]):
        for a, b in zip(ids, ids[1:]):
            self.nodes_by_id()[a]["next"] = b

    def nodes_by_id(self) -> dict[str, dict]:
        return {n["id"]: n for n in self.nodes}

    def last_id(self) -> str | None:
        return self.nodes[-1]["id"] if self.nodes else None

    def note_speaker(self, raw: str) -> str:
        sid = speaker_id(raw)
        self.speakers[sid] = display_name(raw)
        return sid


def parse_linear(pk: Packer, lines: list[str], bg: str) -> list[str]:
    ids: list[str] = []
    last_sid: str | None = None
    i = 0
    while i < len(lines):
        s = lines[i].strip()
        if not s or is_meta(s) or s in ("---", "——") or is_title_card(s) or s == pk.title:
            i += 1
            continue
        parsed = parse_speaker_line(s)
        if parsed:
            name, stage, rest = parsed
            sid = pk.note_speaker(name)
            follow: list[str] = []
            j = i + 1
            while j < len(lines):
                nxt = lines[j].strip()
                if not nxt:
                    j += 1
                    continue
                if is_meta(nxt) or is_scene_head(nxt) or is_option(nxt) or CHOICE_HEAD.match(nxt) or CHECK_OK.search(nxt) or CHECK_FAIL.search(nxt):
                    break
                if parse_speaker_line(nxt):
                    break
                if nxt.startswith("（") and nxt.endswith("）") and len(nxt) > 12:
                    break
                follow.append(nxt)
                j += 1
            ids.extend(pk.emit_beats(beats_from_speaker(name, stage, rest, follow), bg))
            last_sid = sid
            i = j
            continue
        ids.extend(pk.emit_beats(beats_from_plain(s, last_sid), bg))
        inferred = None
        for alias, sid in (("巴伦", "pc_default"), ("薇拉", "vera"), ("塞勒涅", "selene"), ("艾莉安娜", "eliana"), ("维多利亚", "victoria")):
            if alias in s and re.search(r"(道|说|问|喝|骂|笑)", s):
                inferred = sid
                break
        if inferred:
            last_sid = inferred
        i += 1
    return ids


def parse_linear_ids(pk: Packer, lines: list[str], bg: str) -> list[str]:
    before = len(pk.nodes)
    parse_linear(pk, lines, bg)
    new = pk.nodes[before:]
    ids = [n["id"] for n in new]
    for a, b in zip(ids, ids[1:]):
        n = next(x for x in pk.nodes if x["id"] == a)
        if "next" not in n and not n.get("choices") and n.get("type") not in ("check", "combat", "end", "switch"):
            n["next"] = b
    return ids


def option_label(line: str) -> str:
    s = line.strip()
    s = re.sub(r"^[•▶\*]\s*", "", s)
    return s[:120]


def parse_option_body(pk: Packer, lines: list[str], bg: str, merge_id: str, flag: str) -> str:
    """Return entry node id of this option chain."""
    skill_src = "\n".join(lines[:4])
    has_ok = any(CHECK_OK.search(x) for x in lines)
    has_fail = any(CHECK_FAIL.search(x) for x in lines)
    hint = any(CHECK_HINT.search(x) for x in lines) or has_ok
    ok_i = next((i for i, x in enumerate(lines) if CHECK_OK.search(x)), None)
    fail_i = next((i for i, x in enumerate(lines) if CHECK_FAIL.search(x)), None)

    def chain(chunk: list[str]) -> str | None:
        ids = parse_linear_ids(pk, chunk, bg)
        if not ids:
            n = pk.add_node({"type": "dialogue", "text": "……", "background": bg, "next": merge_id})
            ids = [n]
        else:
            last = next(x for x in pk.nodes if x["id"] == ids[-1])
            if last.get("type") not in ("check", "combat", "end", "switch"):
                last["next"] = merge_id
        first = next(x for x in pk.nodes if x["id"] == ids[0])
        first.setdefault("effects", []).append(pk.add_flag(flag))
        return ids[0]

    if hint and has_ok and has_fail and ok_i is not None and fail_i is not None:
        pre = lines[: min(ok_i, fail_i)]
        if fail_i > ok_i:
            ok_chunk, fail_chunk = lines[ok_i + 1 : fail_i], lines[fail_i + 1 :]
        else:
            fail_chunk, ok_chunk = lines[fail_i + 1 : ok_i], lines[ok_i + 1 :]
        parse_linear_ids(pk, pre, bg)
        ok_id = chain(ok_chunk)
        fail_id = chain(fail_chunk)
        chk = {
            "type": "check",
            "text": "\n".join(x.strip() for x in pre[-2:] if x.strip() and not is_meta(x)) or "检定。",
            "background": bg,
            "check": {"skill": pick_skill(skill_src + "\n".join(pre)), "dc": 13},
            "on_success": {"next": ok_id, "effects": [pk.add_flag(flag + "_ok")]},
            "on_failure": {"next": fail_id, "effects": [pk.add_flag(flag + "_fail")]},
        }
        if not pk.has_major:
            chk["on_success"]["effects"].append(
                {"kind": "reward", "tier": "major", "label": "关键检定", "gold": 80, "xp": 120}
            )
            pk.has_major = True
        cid = pk.add_node(chk)
        return cid
    entry = chain(lines)
    return entry


def parse_choice_block(pk: Packer, header: str, lines: list[str], bg: str) -> tuple[str, int]:
    """Parse from first option; return (choice_node_id, lines_consumed).

    Emit order is choice → option chains → merge so the main path is
    prefix → choice → option → merge → following scene, with no skip.
    """
    opts = []
    i = 0
    while i < len(lines):
        s = lines[i].strip()
        if is_scene_head(s) or MERGE_LINE.search(s):
            break
        if is_option(s) or OPTION_HEAD2.match(s):
            label = option_label(s)
            body = []
            j = i + 1
            while j < len(lines):
                t = lines[j].strip()
                if is_option(t) or is_scene_head(t) or MERGE_LINE.search(t) or t == "---":
                    break
                if CHOICE_HEAD.match(t) and j > i:
                    break
                body.append(lines[j])
                j += 1
            opts.append((label, body))
            i = j
            continue
        if CHOICE_HEAD.match(s) and opts:
            break
        i += 1
        if opts:
            # skip non-option lines only before the first option
            break
    consumed = i
    merge_id = pk.nid()
    choices = []
    head = header.strip() or "选择"
    cid = pk.add_node({"type": "dialogue", "text": head, "background": bg, "choices": []})
    for n, (label, body) in enumerate(opts or [("继续", [])]):
        letter = chr(ord("a") + n)
        flag = f"c_{pk._i}_{letter}"
        entry = parse_option_body(pk, body, bg, merge_id, flag)
        choices.append({"id": f"opt_{pk._i}_{letter}", "text": label, "next": entry})
    if not choices:
        choices.append({"id": f"opt_{pk._i}_a", "text": "继续", "next": merge_id})
    next(x for x in pk.nodes if x["id"] == cid)["choices"] = choices
    pk.add_node({"id": merge_id, "type": "dialogue", "text": MERGE_TEXT, "background": bg, "presentation": "narration"})
    return cid, consumed


def parse_script(pk: Packer, text: str) -> None:
    raw_lines = text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
    # drop trailing settlement / appendix
    cut = len(raw_lines)
    for i, l in enumerate(raw_lines):
        if re.search(r"结算面板|附录：Loop|新增关键结局 CG", l):
            cut = i
            break
    raw_lines = raw_lines[:cut]
    scenes: list[tuple[str, list[str]]] = []
    cur_title = pk.title
    buf: list[str] = []
    for l in raw_lines:
        s = l.strip()
        if is_scene_head(s) and not is_option(s):
            if buf:
                scenes.append((cur_title, buf))
            cur_title = s
            buf = []
            pk.scenes.append(s)
        else:
            buf.append(l)
    if buf:
        scenes.append((cur_title, buf))
    if not scenes:
        scenes = [(pk.title, raw_lines)]

    first_rest = True
    entry_chain: list[str] = []
    prev_tail: str | None = None

    for title, body in scenes:
        bg = bg_for(title, pk.fallback_bg)
        scene_ids: list[str] = []
        # title card — Drive heading, not a rewrite
        tid = pk.add_node({"type": "dialogue", "text": title, "background": bg, "presentation": "narration"})
        scene_ids.append(tid)
        rest_here = (bool(REST_SCENE.search(title)) or ("幕间" in title)) and title != pk.title
        fight_here = bool(FIGHT_SCENE.search(title)) and title != pk.title
        if rest_here:
            node = next(n for n in pk.nodes if n["id"] == tid)
            node["rest_gate"] = True
            pk.rest_ids.append(tid)
            if first_rest and pk.pack_id == "crimson_00_prologue":
                # keep test hook id
                pass
            first_rest = False

        i = 0
        pending: list[str] = []

        def flush_pending():
            nonlocal pending
            if pending:
                scene_ids.extend(parse_linear_ids(pk, pending, bg))
                pending = []

        while i < len(body):
            s = body[i].strip()
            if is_meta(s) and not s:
                i += 1
                continue
            if is_choice_open(s) or is_option(s):
                flush_pending()
                header = s
                rest = body[i:]
                # if this line is only a header, options follow
                cid, consumed = parse_choice_block(pk, header, rest[1:] if CHOICE_HEAD.match(s) else rest, bg)
                scene_ids.append(cid)
                merge_n = next((n for n in reversed(pk.nodes) if n.get("text") == MERGE_TEXT), None)
                if merge_n:
                    scene_ids.append(merge_n["id"])
                i = i + (1 if CHOICE_HEAD.match(s) else 0) + consumed
                if i == 0:
                    i += 1
                continue
            pending.append(body[i])
            i += 1
        flush_pending()

        if fight_here:
            fid = add_fight(pk, title, bg)
            byf = pk.nodes_by_id()
            after_id = byf[fid].get("on_victory", {}).get("next")
            body_first = scene_ids[1] if len(scene_ids) > 1 else None
            if after_id and body_first:
                byf[after_id]["next"] = body_first
            # title → fight → 兵器入鞘 → scene body
            scene_ids.insert(1, fid)
            if after_id:
                scene_ids.insert(2, after_id)

        # link scene nodes that lack next
        by = pk.nodes_by_id()
        ordered = [x for x in scene_ids if x in by]
        for a, b in zip(ordered, ordered[1:]):
            n = by[a]
            if n.get("type") in ("check", "combat", "end", "switch"):
                if n.get("type") == "combat":
                    n.setdefault("on_victory", {})["next"] = n.get("on_victory", {}).get("next") or b
                    n.setdefault("on_defeat", {})["next"] = n.get("on_defeat", {}).get("next") or b
                continue
            if not n.get("next") and not n.get("choices"):
                n["next"] = b
        if prev_tail:
            pn = by.get(prev_tail)
            if pn and not pn.get("next") and not pn.get("choices") and pn.get("type") not in ("check", "combat", "end", "switch"):
                pn["next"] = ordered[0]
            elif pn and pn.get("type") == "combat":
                pn.setdefault("on_victory", {}).setdefault("next", ordered[0])
                pn.setdefault("on_defeat", {}).setdefault("next", ordered[0])
            elif pn and pn.get("choices"):
                pass
            elif pn and pn.get("type") == "check":
                pn.get("on_success", {}).setdefault("next", ordered[0])
                pn.get("on_failure", {}).setdefault("next", ordered[0])
        if ordered:
            prev_tail = ordered[-1]
            # if last is merge/dialogue without next, keep as tail
            last = by[ordered[-1]]
            if last.get("choices"):
                # tail is merge of last choice — find nodes pointing nowhere later
                prev_tail = find_dangling(pk) or prev_tail
        entry_chain.append(ordered[0] if ordered else tid)

    split_ending_parts(pk)
    alias_entry(pk)
    if not pk.rest_ids:
        mid = pk.nodes[max(1, min(len(pk.nodes) - 2, len(pk.nodes) // 2))]
        if mid.get("type") == "dialogue" and mid["id"] != "s_start":
            mid["rest_gate"] = True
            pk.rest_ids.append(mid["id"])
    rest_target = next((r for r in pk.rest_ids if r != "s_start"), None)
    if rest_target:
        alias_id(pk, rest_target, "s_inn")
    add_wrap(pk)
    fix_ending_hub(pk)


def find_dangling(pk: Packer) -> str | None:
    pointed = set()
    for n in pk.nodes:
        if n.get("next"):
            pointed.add(n["next"])
        for c in n.get("choices", []):
            if c.get("next"):
                pointed.add(c["next"])
        for k in ("on_success", "on_failure", "on_victory", "on_defeat"):
            if isinstance(n.get(k), dict) and n[k].get("next"):
                pointed.add(n[k]["next"])
    tails = [n["id"] for n in pk.nodes if n["id"] not in pointed and n.get("type") != "end"]
    return tails[-1] if tails else None


def remap_id(pk: Packer, old: str, new: str) -> None:
    if old == new:
        return
    for n in pk.nodes:
        if n["id"] == old:
            n["id"] = new
        if n.get("next") == old:
            n["next"] = new
        for c in n.get("choices", []):
            if c.get("next") == old:
                c["next"] = new
            for k in ("on_success", "on_failure"):
                if isinstance(c.get(k), dict) and c[k].get("next") == old:
                    c[k]["next"] = new
        for k in ("on_success", "on_failure", "on_victory", "on_defeat"):
            if isinstance(n.get(k), dict) and n[k].get("next") == old:
                n[k]["next"] = new
    pk.rest_ids = [new if x == old else x for x in pk.rest_ids]


def split_ending_parts(pk: Packer) -> None:
    """终局下: 第一部分/BE parts become a choice hub instead of a linear dump."""
    labels = ("第一部分", "第二部分", "第三部分", "第四部分")
    marks = []
    for n in pk.nodes:
        t = str(n.get("text", ""))[:12]
        if t.startswith(labels):
            marks.append(n["id"])
    if len(marks) < 2:
        return
    by = {n["id"]: n for n in pk.nodes}
    ids = [n["id"] for n in pk.nodes]
    # previous node pointing at first mark -> choice hub
    first = marks[0]
    hub = pk.add_node(
        {
            "type": "dialogue",
            "text": "终局分叉。选一条路走到头。",
            "background": pk.fallback_bg,
            "choices": [
                {"id": f"end_part_{i}", "text": by[mid].get("text", "结局")[:40], "next": mid}
                for i, mid in enumerate(marks)
            ],
        }
    )
    for n in pk.nodes:
        if n.get("next") == first:
            n["next"] = hub
        for c in n.get("choices", []):
            if c.get("next") == first:
                c["next"] = hub
    # each part's last node (the one before next mark) goes to wrap later via stitch; cut the bridge
    for a, b in zip(marks, marks[1:] + [None]):
        ia = ids.index(a)
        ib = ids.index(b) if b else len(ids)
        if ia < ib:
            last = by[ids[ib - 1]]
            if last.get("type") == "dialogue" and not last.get("choices"):
                last["next"] = "s_end"


def fix_ending_hub(pk: Packer) -> None:
    hub = next((n for n in pk.nodes if str(n.get("text", "")).startswith("终局分叉")), None)
    if hub is None:
        return
    parts = [
        n for n in pk.nodes
        if str(n.get("text", "")).startswith(("第一部分", "第二部分", "第三部分", "第四部分"))
    ]
    if len(parts) < 2:
        return
    hub["choices"] = [
        {"id": f"end_part_{i}", "text": str(p.get("text", "结局"))[:40], "next": p["id"]}
        for i, p in enumerate(parts)
    ]


def alias_entry(pk: Packer) -> None:
    if not pk.nodes:
        return
    remap_id(pk, pk.nodes[0]["id"], "s_start")


def alias_id(pk: Packer, old: str, new: str) -> None:
    if any(n["id"] == new for n in pk.nodes):
        return
    remap_id(pk, old, new)


def add_fight(pk: Packer, title: str, bg: str) -> str:
    pk.fight_n += 1
    eid = f"enc_{pk.pack_id[-3:]}_{pk.fight_n}"
    mid = f"thug_{pk.fight_n}"
    pk.monsters.append(
        {
            "id": mid,
            "kind": "monster",
            "name": "伏击打手",
            "level": 1,
            "hp": 12,
            "ac": 12,
            "abilities": {"str": 13, "dex": 12, "con": 12, "int": 8, "wis": 10, "cha": 8},
            "attacks": [{"id": f"{mid}_melee", "name": "短棍", "ability": "str", "proficient": True, "damage": "1d6", "damage_type": "bludgeoning", "range": 5}],
        }
    )
    pk.encounters.append(
        {
            "id": eid,
            "name": "突发交手",
            "combat": "lite",
            "monsters": [{"ref": mid, "count": 2}],
            "rewards": [{"kind": "reward", "tier": "major", "label": "击退伏击", "gold": 60, "xp": 100}] if not pk.has_major else [{"kind": "gold", "delta": 12}],
        }
    )
    if not pk.has_major:
        pk.has_major = True
    after = pk.nid()
    fid = pk.add_node(
        {
            "type": "combat",
            "text": title,
            "background": bg,
            "encounter": eid,
            "on_victory": {"next": after, "effects": [pk.add_flag(f"fought_{pk.fight_n}")]},
            "on_defeat": {
                "next": after,
                "effects": [{"kind": "stat", "stat": "stamina", "delta": -2}, pk.add_flag(f"fought_{pk.fight_n}")],
            },
        }
    )
    pk.add_node({"id": after, "type": "dialogue", "text": "兵器入鞘。正剧还在往下走。", "background": bg, "presentation": "narration"})
    return fid


def stitch_graph(pk: Packer) -> None:
    """Fill missing next without stitching into choice option subgraphs (that loops).

    Choice blocks emit as choice → option bodies → merge, so each merge continues
    to the node after it (the next scene beat or the next choice).
    """
    by = {n["id"]: n for n in pk.nodes}
    ids = [n["id"] for n in pk.nodes]
    choice_idxs = [i for i, nid in enumerate(ids) if by[nid].get("choices")]
    merge_idxs = [i for i, nid in enumerate(ids) if by[nid].get("text") == MERGE_TEXT]
    option_zone: set[str] = set()
    for ci in choice_idxs:
        next_choice = next((j for j in choice_idxs if j > ci), len(ids))
        mj = next((j for j in merge_idxs if ci < j < next_choice), None)
        if mj is None:
            continue
        option_zone.update(ids[ci + 1 : mj])
        after = ids[mj + 1] if mj + 1 < len(ids) else "s_end"
        by[ids[mj]]["next"] = after

    def skip_zone(j: int) -> str:
        while j < len(ids) and ids[j] in option_zone:
            j += 1
        return ids[j] if j < len(ids) else "s_end"

    for i, nid in enumerate(ids):
        n = by[nid]
        t = n.get("type", "dialogue")
        nxt = skip_zone(i + 1)
        if t in ("end", "switch"):
            continue
        if t == "check":
            n.setdefault("on_success", {}).setdefault("next", nxt)
            n.setdefault("on_failure", {}).setdefault("next", nxt)
            continue
        if t == "combat":
            n.setdefault("on_victory", {}).setdefault("next", nxt)
            n.setdefault("on_defeat", {}).setdefault("next", nxt)
            continue
        if n.get("choices"):
            for c in n["choices"]:
                c.setdefault("next", nxt)
            continue
        if not n.get("next"):
            n["next"] = nxt


def add_wrap(pk: Packer) -> None:
    stitch_graph(pk)
    closed = []
    for i, sc in enumerate(pk.scenes[:6] or [pk.title]):
        closed.append({"id": f"beat_{i+1}", "status": "resolved", "summary": sc[:80]})
    if not closed:
        closed = [{"id": "script", "status": "resolved", "summary": "本章正剧已走完。"}]
    continuing = [{"id": "next_act", "summary": NEXT_TITLE[pk.pack_id]}]
    wrap = {
        "recap": f"{pk.title}的正剧已经走完。",
        "closed": closed,
        "continuing": continuing,
        "handoff": f"下一程：{NEXT_TITLE[pk.pack_id]}",
    }
    end_id = "s_end"
    if any(n["id"] == end_id for n in pk.nodes):
        end_id = pk.nid("end")
    # retarget dangling next=s_end placeholders after we know id
    for n in pk.nodes:
        if n.get("next") == "s_end":
            n["next"] = end_id
        for c in n.get("choices", []):
            if c.get("next") == "s_end":
                c["next"] = end_id
        for k in ("on_success", "on_failure", "on_victory", "on_defeat"):
            if isinstance(n.get(k), dict) and n[k].get("next") == "s_end":
                n[k]["next"] = end_id
    pk.add_node(
        {
            "id": end_id,
            "type": "end",
            "background": pk.fallback_bg,
            "text": "这一章的正剧到此收住。",
            "effects": [{"kind": "flag", "flag": f"{pk.chapter_id}_ending", "value": "done"}]
            + [{"kind": "flag", "flag": f, "value": True} for f in PACK_OUTCOME_FLAGS.get(pk.pack_id, [])],
            "wrap": wrap,
        }
    )
    pk.flags.add(f"{pk.chapter_id}_ending")
    for f in PACK_OUTCOME_FLAGS.get(pk.pack_id, []):
        pk.flags.add(f)
    if not pk.has_major:
        # attach major to first check or last dialogue before end
        for n in pk.nodes:
            if n.get("type") == "check":
                n.setdefault("on_success", {}).setdefault("effects", []).append(
                    {"kind": "reward", "tier": "major", "label": "看清局势", "gold": 80, "xp": 120}
                )
                pk.has_major = True
                break
        if not pk.has_major:
            for n in pk.nodes:
                if n.get("type") == "dialogue" and n["id"] not in ("s_end", end_id):
                    n.setdefault("effects", []).append(
                        {"kind": "reward", "tier": "major", "label": "推进正剧", "gold": 50, "xp": 80}
                    )
                    pk.has_major = True
                    break


def pc_char() -> dict:
    return {
        "id": "pc_default",
        "kind": "pc",
        "name": "巴伦·霍格",
        "age": 24,
        "ancestry": "human",
        "appearance": "human",
        "class": "fighter",
        "level": 1,
        "hp_per_level": 6,
        "proficiency_bonus": 2,
        "abilities": {"str": 14, "dex": 12, "con": 14, "int": 12, "wis": 13, "cha": 15},
        "proficiencies": {"skills": ["insight", "persuasion", "investigation", "deception", "perception", "intimidation"], "saves": ["str", "con"]},
        "ac": 15,
        "hp": 12,
        "attacks": [{"id": "pc_melee", "name": "长剑", "ability": "str", "proficient": True, "damage": "1d8", "damage_type": "slashing", "range": 5}],
        "features": [{"id": "second_wind", "name": "回气", "type": "heal", "action": "bonus", "heal": "1d10+level", "uses": 1, "recharge": "short_rest", "target": "self"}],
        "resources": {"charm": 10, "stamina": 10, "stamina_max": 10},
        "combat_role": "tank",
        "sex": "male",
    }


def companion(cid: str, name: str, klass: str, role: str, devoted: bool) -> dict:
    skills = {
        "vera": ["stealth", "perception", "insight", "investigation"],
        "selene": ["insight", "religion", "persuasion", "medicine"],
        "eliana": ["insight", "persuasion", "deception", "history"],
        "victoria": ["insight", "investigation", "intimidation", "perception"],
    }[cid]
    c = {
        "id": cid,
        "kind": "companion",
        "name": name,
        "age": 22 if cid == "vera" else 24,
        "ancestry": "human",
        "appearance": "human",
        "class": klass,
        "level": 1,
        "hp_per_level": 5,
        "proficiency_bonus": 2,
        "abilities": {"str": 10, "dex": 16, "con": 12, "int": 12, "wis": 14, "cha": 13},
        "proficiencies": {"skills": skills, "saves": ["dex", "int"]},
        "ac": 14,
        "hp": 9,
        "attacks": [{"id": f"{cid}_melee", "name": "短剑", "ability": "dex", "proficient": True, "damage": "1d6", "damage_type": "piercing", "range": 5}],
        "resources": {"charm": 0, "stamina": 10, "stamina_max": 10},
        "combat_role": role,
        "default_mode": "follow",
        "sex": "female",
        "values": {"good_evil": 0},
        "storybook": [
            {"stage": "meet", "text": f"你记得{name}。她站在棋盘上，还不是你的人。"},
            {
                "stage": "party",
                "text": f"你回头就能看见{name}。她未必服你，却已经走进你这一边。",
                "requires": [{"kind": "in_party", "companion": cid}],
            },
        ],
    }
    if devoted:
        c["devotion_floor"] = 20
        c["storybook"][0]["text"] = "你记得薇拉站在你身侧。她不抢话，可你一回头总能看见她。"
        c["storybook"][1]["text"] = "你从出发起就知道她跟着。她会皱眉，却从不走开。"
    return c


def npc_char(cid: str, name: str) -> dict:
    male = bool(MALE_HINT.search(name))
    return {
        "id": cid,
        "kind": "npc",
        "name": name[:24],
        "age": 28,
        "ancestry": "human",
        "appearance": "human",
        "abilities": dict(ABS),
        "hp": 8,
        "ac": 11,
        "sex": "male" if male else "female",
    }


def build_characters(pk: Packer) -> list[dict]:
    out = [pc_char(), companion("vera", "薇拉", "rogue", "damage", True),
           companion("selene", "塞勒涅", "cleric", "support", False),
           companion("eliana", "艾莉安娜", "fighter", "control", False),
           companion("victoria", "维多利亚", "fighter", "tank", False)]
    seen = {c["id"] for c in out}
    for sid, name in pk.speakers.items():
        if sid in seen or sid == "pc_default":
            continue
        out.append(npc_char(sid, name))
        seen.add(sid)
    out.extend(pk.monsters)
    for extra in pk.overlay.get("characters", []):
        if extra.get("id") not in seen:
            out.append(extra)
            seen.add(extra["id"])
    return out


def build_manifest(pk: Packer, all_flags: list[str]) -> dict:
    flags = {f: ("" if f.endswith("_ending") else False) for f in sorted(set(all_flags) | pk.flags)}
    flags.setdefault("path", "undecided")
    m = {
        "schema_version": "0.1.0",
        "id": pk.pack_id,
        "version": "0.1.0",
        "title": "暗红王座" if pk.is_main else pk.title,
        "description": f"{pk.title}。正剧通道，台词按分幕填入。",
        "adult_only": True,
        "combat": "lite",
        "flow": "adv",
        "language": "zh-CN",
        "authors": ["ero-game crimson import"],
        "license": {"content": "pack", "srd": "CC-BY-4.0 (SRD 5.1) - see ATTRIBUTION.md"},
        "entry": {"chapter": pk.chapter_id},
        "start": {
            "pc": "pc_default",
            "party": ["vera"],
            "inventory": {},
            "gold": 20,
            "flags": flags,
            "alignment": {"good_evil": 0, "law_chaos": 0},
        },
        "moral_die": "1d6",
        "moral_tables": {
            "default": [
                {"max": -3, "branch": "evil"},
                {"min": -2, "max": 2, "branch": "grey"},
                {"min": 3, "branch": "heroic"},
            ]
        },
        "factions": [
            {"id": "ashbirch", "name": "灰桦镇", "initial": 0, "description": "北境起点。"},
            {"id": "ashgold", "name": "灰金同盟", "initial": 5, "description": "矮人黑市与放贷。博林管账。"},
        ],
        "content": ["characters.json", "chapters.json", "nodes.json", "encounters.json", "items.json"]
        + (["shops.json"] if pk.overlay.get("shops") else []),
    }
    if pk.is_main:
        m["campaign"] = {"id": "crimson_throne", "title": "暗红王座", "role": "main"}
    if pk.parent:
        m["start"]["carry"] = {
            "from_pack": pk.parent,
            "flags": sorted(set(all_flags) | pk.flags),
            "characters": ["pc_default", "vera", "selene", "eliana", "victoria"],
        }
    return m


def build_chapters(pk: Packer) -> dict:
    steps = []
    for i, sc in enumerate(pk.scenes[:8] or [pk.title]):
        steps.append({"text": sc[:40], "done_if": [{"kind": "seen", "node": "s_start"}]})
    return {
        "chapters": [
            {
                "id": pk.chapter_id,
                "title": pk.title,
                "entry_node": "s_start",
                "wrap_node": "s_end" if any(n["id"] == "s_end" for n in pk.nodes) else pk.nodes[-1]["id"],
                "ending_flag": f"{pk.chapter_id}_ending",
                "intermission": pk.overlay.get("intermission")
                or {
                    "background": "inn.scene_bg",
                    "home": "inn",
                    "talks": [],
                    "erotic": [],
                    "skits": [],
                },
                "journal": {
                    "quests": [
                        {
                            "id": "q_adv",
                            "title": "把正剧走完",
                            "summary": "沿分幕台词走到本章收束。",
                            "steps": steps or [{"text": "往前走。", "done_if": [{"kind": "seen", "node": "s_start"}]}],
                            "done_if": [{"kind": "flag", "flag": f"{pk.chapter_id}_ending", "value": "done"}],
                        }
                    ],
                    "bonds": {
                        "vera": [{"kind": "bond", "title": "身侧", "line": "你不叫我，我也在。"}]
                    },
                    "endings": [
                        {"value": "done", "path": "any", "title": "本章收束", "line": "正剧还在往下接。"}
                    ],
                },
            }
        ]
    }


def build_art(pk: Packer) -> dict:
    bgs = {n.get("background") for n in pk.nodes if n.get("background")} | {"inn.scene_bg"}
    im = pk.overlay.get("intermission") or {}
    if im.get("background"):
        bgs.add(im["background"])
    if im.get("cg"):
        bgs.add(im["cg"])
    slots = []
    seen = set()
    colors = {
        "road.scene_bg": "#2a1018",
        "inn.scene_bg": "#3a2418",
        "warehouse.scene_bg": "#2a2418",
        "pit.scene_bg": "#1a1010",
        "chapel.scene_bg": "#202028",
        "carriage.scene_bg": "#241818",
        "court.scene_bg": "#181828",
        "ashbirch_inn.scene_bg": "#3a2418",
        "ashbirch_road.scene_bg": "#2a1018",
    }
    for bg in sorted(bgs):
        sub = bg.split(".")[0]
        slots.append({"id": bg, "subject": sub, "type": "scene_bg", "status": "needed", "placeholder_color": colors.get(bg, "#201018")})
        seen.add(bg)
    for cid, col in [("pc_default", "#d8a070"), ("vera", "#c07090"), ("selene", "#e8d080"), ("eliana", "#c0e0c0"), ("victoria", "#6090c0")]:
        sid = f"{cid}.portrait"
        slots.append({"id": sid, "subject": cid, "type": "portrait", "status": "needed", "placeholder_color": col})
        seen.add(sid)
    for cid in pk.speakers:
        sid = f"{cid}.portrait"
        if sid not in seen:
            slots.append({"id": sid, "subject": cid, "type": "portrait", "status": "needed", "placeholder_color": "#6a5a7a"})
            seen.add(sid)
    for s in pk.overlay.get("art_slots", []):
        if s.get("id") not in seen:
            slots.append(s)
            seen.add(s["id"])
    return {"schema": "ero-game.art_slots/1", "pack_id": pk.pack_id, "slots": slots}


def _keep_selected_art(art_dir: Path, built: dict) -> dict:
    prev_path = art_dir / "art_slots.json"
    if not prev_path.exists():
        return built
    try:
        prev = json.loads(prev_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return built
    keep = {
        s["id"]: s
        for s in prev.get("slots", [])
        if s.get("status") == "selected" and s.get("file") and (art_dir / s["file"]).exists()
    }
    out = []
    seen = set()
    for s in built.get("slots", []):
        sid = s.get("id")
        if sid in keep:
            merged = dict(s)
            merged.update({k: keep[sid][k] for k in keep[sid] if k in ("status", "file", "size", "adult_verified", "label", "variant")})
            out.append(merged)
        else:
            out.append(s)
        seen.add(sid)
    for sid, s in keep.items():
        if sid not in seen:
            out.append(s)
    built["slots"] = out
    return built


def write_pack(pk: Packer, out_dir: Path, attr_src: Path, flag_pool: list[str]) -> None:
    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "art").mkdir(exist_ok=True)
    # wrap_node must exist as s_end
    end_nodes = [n for n in pk.nodes if n.get("type") == "end"]
    if end_nodes and end_nodes[-1]["id"] != "s_end":
        remap_id(pk, end_nodes[-1]["id"], "s_end")
    (out_dir / "manifest.json").write_text(dump(build_manifest(pk, flag_pool)), encoding="utf-8")
    (out_dir / "chapters.json").write_text(dump(build_chapters(pk)), encoding="utf-8")
    (out_dir / "nodes.json").write_text(dump({"nodes": pk.nodes}), encoding="utf-8")
    (out_dir / "characters.json").write_text(dump({"characters": build_characters(pk)}), encoding="utf-8")
    (out_dir / "encounters.json").write_text(dump({"encounters": pk.encounters}), encoding="utf-8")
    (out_dir / "items.json").write_text(dump({"items": pk.overlay.get("items") or []}), encoding="utf-8")
    if pk.overlay.get("shops"):
        (out_dir / "shops.json").write_text(dump({"shops": pk.overlay["shops"]}), encoding="utf-8")
    (out_dir / "art" / "art_slots.json").write_text(dump(_keep_selected_art(out_dir / "art", build_art(pk))), encoding="utf-8")
    (out_dir / "module-notes.md").write_text(
        f"# {pk.pack_id}\n\nADV `flow: adv`，分幕正剧填入。系统（商店、侍奉、小剧场）只在幕间。\n",
        encoding="utf-8",
    )
    dest = out_dir / "ATTRIBUTION.md"
    if attr_src.exists() and attr_src.resolve() != dest.resolve():
        shutil.copy(attr_src, dest)


def collect_flags(text: str) -> list[str]:
    return sorted(set(FLAG_RE.findall(text)))


def apply_overlay(pk: Packer) -> None:
    """Graft #126 幕间 catalogs (talks/erotic/skits/shop) onto Drive-filled packs."""
    path = Path(__file__).resolve().parent / "catalogs" / f"{pk.pack_id}.json"
    if not path.exists():
        return
    ov = json.loads(path.read_text(encoding="utf-8"))
    pk.overlay = ov
    have = {n["id"] for n in pk.nodes}
    for n in ov.get("nodes", []):
        nid = n.get("id")
        if nid and nid not in have:
            pk.nodes.append(n)
            have.add(nid)


def pack_one(spec, scripts: Path, packs: Path, attr: Path, flag_pool: list[str]) -> Packer:
    pid, fname, chid, title, parent, is_main = spec
    src = scripts / fname
    text = src.read_text(encoding="utf-8")
    pk = Packer(pid, chid, title, fname, is_main, parent)
    parse_script(pk, text)
    apply_overlay(pk)
    write_pack(pk, packs / pid, attr, flag_pool + collect_flags(text))
    return pk


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--scripts", type=Path, default=SCRIPTS_DEFAULT)
    ap.add_argument("--out", type=Path, default=ROOT / "packs")
    ap.add_argument("--only", default="")
    args = ap.parse_args()
    attr = ROOT / "packs" / "crimson_00_prologue" / "ATTRIBUTION.md"
    flag_pool: list[str] = []
    for spec in PACKS:
        src = args.scripts / spec[1]
        if src.exists():
            flag_pool.extend(collect_flags(src.read_text(encoding="utf-8")))
        flag_pool.append(f"{spec[2]}_ending")
    for fs in PACK_OUTCOME_FLAGS.values():
        flag_pool.extend(fs)
    flag_pool = sorted(set(flag_pool))
    for spec in PACKS:
        if args.only and spec[0] != args.only:
            continue
        pk = pack_one(spec, args.scripts, args.out, attr, flag_pool)
        print(f"{spec[0]}: nodes={len(pk.nodes)} rest={pk.rest_ids} fights={pk.fight_n} speakers={len(pk.speakers)} scenes={len(pk.scenes)}")


if __name__ == "__main__":
    main()
