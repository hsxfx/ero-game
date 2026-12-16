"""Split Drive 暗红王座 lines into spoken vs narration beats.

Does not rewrite prose. Stage directions, scene cards, and 心理 stay
narration (no speaker). Quoted lines keep their speaker.

Runtime `StageDirections` then packages short 动作 / 短旁白 into the adjacent
spoken box (Drive `Name（动作）：台词`: attach to next speech; trailing only
when no upcoming spoken line). This splitter still emits them as their own
nodes so the graph stays linear.
"""
from __future__ import annotations

import re

SPOKEN_MAX = 72
NARRATION_MAX = 90
STAGE_KEEP = 96
PUNCT_ONLY = re.compile(r"^[\s。！？…’”」\"')）】\]]+$")

SPEAKER = re.compile(r"^(.{1,36}?)（([^）]{0,240})）[：:]\s*(.*)$")
SPEAKER2 = re.compile(r"^([^\s：:]{1,24})[：:]\s*(.*)$")
NOT_SPEAKER = re.compile(r"^(场次|第[一二三四五六七八九十\d]+场|选项|分支|序章|第一|第二|第三|第四|第五|终局|【|\[|\"|「|上篇|下篇|北线|东线|西线|南线)")
BAD_NAME = re.compile(r"[\[\]\"「」]|立绘|差分|画面|场景|站位|汇流|定格|传令|资深执事|基础")
QUOTE_LINE = re.compile(r"^[「“\"].+")
PAREN_BLOCK = re.compile(r"^（.+）$")
THOUGHT_MARK = re.compile(r"(心里|默念|心想|\*[^*]{8,}\*)")
TITLE_SKIP = re.compile(r"^(百万字级|剧本规范|本节承接|所属章节)")

# Longest match wins. Titles like 商队管事·老罗宾 still hit 老罗宾.
ALIASES: list[tuple[str, str]] = [
    ("巴伦·霍格", "pc_default"),
    ("巴伦", "pc_default"),
    ("薇拉·灰烬", "vera"),
    ("薇拉", "vera"),
    ("塞勒涅·月语", "selene"),
    ("塞勒涅", "selene"),
    ("艾莉安娜·银冠", "eliana"),
    ("艾莉安娜", "eliana"),
    ("维多利亚·克劳", "victoria"),
    ("维多利亚", "victoria"),
    ("卡斯帕·文森", "caspar"),
    ("卡斯帕", "caspar"),
    ("博林·铁账", "bolin"),
    ("博林", "bolin"),
    ("大长老奥瑞利安", "aurelian"),
    ("奥瑞利安", "aurelian"),
    ("马拉科", "malaco"),
    ("凯伦", "karen"),
    ("瓦伦丁公爵", "valentine"),
    ("瓦伦丁", "valentine"),
    ("白银面具林赛", "lindsay"),
    ("林赛", "lindsay"),
    ("法尔肯长老", "falken"),
    ("法尔肯", "falken"),
    ("侍女莉莉安", "lilian"),
    ("莉莉安", "lilian"),
    ("马库斯", "marcus"),
    ("老罗宾", "robin"),
    ("罗宾管事", "robin"),
    ("罗宾", "robin"),
    ("瘸子托姆", "tom"),
    ("托姆", "tom"),
    ("大胡子格雷", "grey"),
    ("格雷", "grey"),
    ("老霍尔", "hall"),
    ("霍尔", "hall"),
    ("精灵随从", "elf_attendant"),
    ("精灵车夫", "elf_driver"),
    ("霍恩", "horn"),
    ("索伦", "sorren"),
    ("雷恩", "raine"),
    ("老霍克", "hawk"),
    ("霍克", "hawk"),
    ("断牙吉姆", "jim"),
    ("吉姆", "jim"),
    ("老巴特", "bart"),
    ("巴特", "bart"),
    ("罗兰", "roland"),
    ("洛林", "lorin"),
]


def speaker_id(name: str) -> str:
    n = name.strip().lstrip("【").rstrip("】")
    n = re.sub(r"^[A-Za-z0-9_\-]+$", n, n)
    for alias, sid in ALIASES:
        if alias in n:
            return sid
    if "·" in n:
        tail = n.rsplit("·", 1)[-1]
        for alias, sid in ALIASES:
            if alias in tail:
                return sid
    import hashlib

    return "npc_" + hashlib.sha1(n.encode("utf-8")).hexdigest()[:8]


def display_name(raw: str) -> str:
    n = raw.strip().lstrip("【").rstrip("】")
    if "·" in n and len(n) > 6:
        tail = n.rsplit("·", 1)[-1]
        if 2 <= len(tail) <= 12:
            return tail
    return n[:24]


def split_len(text: str, limit: int) -> list[str]:
    text = text.strip()
    if not text:
        return []
    if len(text) <= limit:
        return [text]
    parts, buf = [], ""
    chunks = re.split(r"(?<=[。！？…])", text)
    for c in chunks:
        if not c:
            continue
        if buf and len(buf) + len(c) > limit:
            parts.append(buf)
            buf = c
        else:
            buf += c
    if buf:
        parts.append(buf)
    out: list[str] = []
    for p in parts:
        if len(p) <= limit:
            out.append(p)
        else:
            i = 0
            while i < len(p):
                rest = p[i:]
                if len(rest) <= limit:
                    out.append(rest)
                    break
                window = rest[:limit]
                cut = -1
                for ch in "，、；： ":
                    cut = max(cut, window.rfind(ch))
                if cut < limit // 3:
                    cut = limit - 1
                out.append(rest[: cut + 1])
                i += cut + 1
    merged: list[str] = []
    for p in out:
        if PUNCT_ONLY.match(p) or p.strip() in ("（", "）", "(", ")"):
            if merged:
                merged[-1] += p
            continue
        merged.append(p)
    return [m for m in merged if m.strip()]


def is_title_card(s: str) -> bool:
    s = s.strip()
    if TITLE_SKIP.search(s):
        return True
    if re.match(r"^(序章|第一幕|第二幕|第三幕|第四幕|第五幕|终局)[：:]", s):
        return True
    if re.match(r"^场次\s*", s) or re.match(r"^第[一二三四五六七八九十\d]+场", s):
        return True
    if s.startswith("【剪影") or s.startswith("切镜"):
        return True
    return False


def _kind_of(line: str) -> str:
    s = line.strip()
    if not s:
        return "empty"
    if PAREN_BLOCK.match(s) or s.startswith("（场景"):
        return "narration"
    if THOUGHT_MARK.search(s) and not QUOTE_LINE.match(s):
        return "narration"
    if QUOTE_LINE.match(s):
        return "spoken"
    if s.startswith("（") and "）" in s[:80]:
        return "narration"
    return "narration"


def beats_from_speaker(name: str, stage: str, rest: str, follow: list[str]) -> list[dict]:
    """One Drive speaker block → narration (stage) then spoken quotes."""
    sid = speaker_id(name)
    out: list[dict] = []
    if stage.strip():
        inner = stage.strip()
        if len(inner) <= STAGE_KEEP:
            out.append({"presentation": "narration", "speaker": None, "text": f"（{inner}）"})
        else:
            for chunk in split_len(inner, NARRATION_MAX):
                out.append({"presentation": "narration", "speaker": None, "text": chunk})
    bits = [rest] + follow
    spoken_buf = ""
    narr_buf = ""

    def flush_spoken():
        nonlocal spoken_buf
        if spoken_buf.strip():
            for chunk in split_len(spoken_buf.strip(), SPOKEN_MAX):
                out.append({"presentation": "spoken", "speaker": sid, "text": chunk, "speaker_raw": name})
        spoken_buf = ""

    def flush_narr():
        nonlocal narr_buf
        if narr_buf.strip():
            for chunk in split_len(narr_buf.strip(), NARRATION_MAX):
                out.append({"presentation": "narration", "speaker": None, "text": chunk})
        narr_buf = ""

    for bit in bits:
        s = bit.strip()
        if not s:
            continue
        kind = _kind_of(s)
        if kind == "spoken":
            flush_narr()
            spoken_buf = (spoken_buf + "\n" + s).strip() if spoken_buf else s
        else:
            flush_spoken()
            narr_buf = (narr_buf + "\n" + s).strip() if narr_buf else s
    flush_spoken()
    flush_narr()
    return out


def beats_from_plain(line: str, last_speaker: str | None) -> list[dict]:
    s = line.strip()
    if not s:
        return []
    if QUOTE_LINE.match(s) and last_speaker:
        return [
            {"presentation": "spoken", "speaker": last_speaker, "text": chunk}
            for chunk in split_len(s, SPOKEN_MAX)
        ]
    return [
        {"presentation": "narration", "speaker": None, "text": chunk}
        for chunk in split_len(s, NARRATION_MAX)
    ]


def parse_speaker_line(s: str) -> tuple[str, str, str] | None:
    s = s.strip()
    if not s or NOT_SPEAKER.match(s):
        return None
    m = SPEAKER.match(s)
    if m:
        name = m.group(1).strip()
        if BAD_NAME.search(name) or name.startswith("第"):
            return None
        return name, m.group(2).strip(), m.group(3).strip()
    m2 = SPEAKER2.match(s)
    if m2 and "（" not in s[:8] and 2 <= len(m2.group(1).strip()) <= 12:
        name = m2.group(1).strip()
        if name in ("选项", "分支", "场次", "上篇", "下篇", "四女") or name.startswith("第"):
            return None
        if BAD_NAME.search(name):
            return None
        if not re.search(r"[\u4e00-\u9fff]", name):
            return None
        return name, "", m2.group(2).strip()
    return None
