#!/usr/bin/env python3
from beats import (
    beats_from_plain,
    beats_from_speaker,
    parse_speaker_line,
    speaker_id,
    split_len,
)


def test_aliases():
    assert speaker_id("巴伦·霍格") == "pc_default"
    assert speaker_id("瘦脚夫·瘸子托姆") == "tom"
    assert speaker_id("商队管事·老罗宾") == "robin"
    assert speaker_id("镇卫兵队长·马库斯") == "marcus"
    assert speaker_id("精灵随从") == "elf_attendant"
    assert speaker_id("薇拉") == "vera"


def test_speaker_split_stage_vs_quote():
    name, stage, rest = parse_speaker_line(
        "巴伦·霍格（抹了一把脸上的雨水，咧开嘴）："
    )
    assert name == "巴伦·霍格"
    beats = beats_from_speaker(name, stage, rest, ["“老霍尔，话可不能这么说。”"])
    kinds = [(b["presentation"], b.get("speaker"), b["text"][:4]) for b in beats]
    assert kinds[0][0] == "narration" and kinds[0][1] is None
    assert any(b["presentation"] == "spoken" and b["speaker"] == "pc_default" for b in beats)
    assert all("老霍尔" in b["text"] for b in beats if b["presentation"] == "spoken")


def test_orphan_quote_keeps_last_speaker():
    beats = beats_from_plain("“今儿这箱货沉得邪乎。”", "pc_default")
    assert beats[0]["presentation"] == "spoken"
    assert beats[0]["speaker"] == "pc_default"


def test_scene_paren_is_narration():
    beats = beats_from_plain("（场景：灰桦镇北城门。深秋暴雨如瀑。）", None)
    assert beats[0]["presentation"] == "narration"
    assert beats[0]["speaker"] is None


def test_long_quote_splits_on_sentence():
    q = (
        "“大伙儿快瞧瞧，咱们灰桦镇的‘肥男爵’又给铁鸦商会当牲口啦！"
        "我说霍格，你这身肥膘少说二百来斤，再扛个百十斤的铁箍箱子，"
        "城门洞这块青石板都要被你踩裂喽！”"
    )
    beats = beats_from_plain(q, "tom")
    assert all(b["presentation"] == "spoken" for b in beats)
    assert len(beats) >= 2
    assert all(len(b["text"]) <= 72 for b in beats)
    assert all(b["text"].strip() not in ("？", "”", "）") for b in beats)


def test_split_does_not_orphan_parens_or_punct():
    long = "（" + "啊" * 40 + "。" + "吧" * 40 + "。）"
    parts = split_len(long, 90)
    assert parts
    assert all(p.strip() not in ("）", "（", "？", "”") for p in parts)
    hard = "再说了，这批货是副执事大人点名要亲自过眼的‘紧俏货’，老霍克那张大嘴巴喝高了什么都往外秃噜，哪有你这种全镇没一个熟人、死了都没人问津的死胖子安全？"
    quoted = "“" + hard + "”"
    bits = split_len(quoted, 72)
    assert bits
    assert all(b.strip() not in ("？", "”", "“") for b in bits)
    assert not any(AdvReading_orphan(b) for b in bits)


def AdvReading_orphan(p: str) -> bool:
    t = p.strip()
    return t in ("）", "（", "？", "”", "！")


def test_long_stage_is_not_wrapped_then_split():
    stage = "城门洞外铁靴踩碎水洼的声音由远及近。" * 4
    beats = beats_from_speaker("马库斯", stage, "", [])
    assert all(b["presentation"] == "narration" for b in beats)
    assert not any(b["text"].strip() in ("）", "（") for b in beats)
    assert not any(b["text"].startswith("（") and not b["text"].endswith("）") for b in beats)


if __name__ == "__main__":
    test_aliases()
    test_speaker_split_stage_vs_quote()
    test_orphan_quote_keeps_last_speaker()
    test_scene_paren_is_narration()
    test_long_quote_splits_on_sentence()
    test_split_does_not_orphan_parens_or_punct()
    test_long_stage_is_not_wrapped_then_split()
    print("beats_test OK")
