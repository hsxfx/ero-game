extends "res://tests/test_base.gd"
## Short 动作 / 旁白 attach to the related spoken box; long scene cards stay separate.


func _nodes() -> Dictionary:
	return {
		"scene": {"id": "scene", "type": "dialogue", "presentation": "narration",
			"text": "（场景：灰桦镇北城门。深秋暴雨如瀑。）", "next": "frag"},
		"frag": {"id": "frag", "type": "dialogue", "presentation": "narration",
			"text": "一百多公斤的巴伦扛着铁箍木箱，眼底却冷得像一潭死水。）", "next": "dir"},
		"dir": {"id": "dir", "type": "dialogue", "presentation": "narration",
			"text": "（缩在城墙根下吐出一口酸痰，斜眼瞄着巴伦直打颤的小腿，嗤笑）", "next": "tom"},
		"tom": {"id": "tom", "type": "dialogue", "presentation": "spoken", "speaker": "tom",
			"text": "“大伙儿快瞧瞧，咱们灰桦镇的‘肥男爵’又给铁鸦商会当牲口啦！”", "next": "grey_dir"},
		"grey_dir": {"id": "grey_dir", "type": "dialogue", "presentation": "narration",
			"text": "（拍着大腿哄笑，冲门洞里排队的几个货郎挤眉弄眼）", "next": "grey"},
		"grey": {"id": "grey", "type": "dialogue", "presentation": "spoken", "speaker": "grey",
			"text": "“别瞎说！人家巴伦·霍格当年在镇南酒馆吹牛。”", "next": "trail"},
		"trail": {"id": "trail", "type": "dialogue", "presentation": "narration",
			"text": "（转身把湿斗篷一甩）", "next": ""},
		"long": {"id": "long", "type": "dialogue", "presentation": "narration",
			"text": "（城门洞外铁靴踩碎水洼的声音由远及近。镇卫兵队长马库斯披着油布斗篷大步走来，腰间挂着一柄崭新得发亮的制式短剑，剑鞘上赫然刻着铁鸦黑甲军的渡鸦徽记。",
			"next": "robin"},
		"robin": {"id": "robin", "type": "dialogue", "presentation": "spoken", "speaker": "robin",
			"text": "“马库斯队长，雨大路滑。”", "next": ""},
	}


func test_complete_short_paren_is_stage() -> void:
	var n := _nodes()
	ok(StageDirections.is_stage(n.dir), "lead-in action is a stage direction")
	ok(StageDirections.is_stage(n.grey_dir), "incoming speaker action is a stage direction")
	ok(StageDirections.is_stage(n.trail), "trailing action is a stage direction")
	ok(not StageDirections.is_stage(n.scene), "scene card stays narration")
	ok(not StageDirections.is_stage(n.frag), "split-scene fragment stays narration")
	ok(not StageDirections.is_stage(n.long), "incomplete long 旁白 stays narration")
	ok(not StageDirections.is_stage(n.tom), "spoken is not a stage direction")
	eq(StageDirections.strip_wrap(str(n.dir.text)), "缩在城墙根下吐出一口酸痰，斜眼瞄着巴伦直打颤的小腿，嗤笑", "strips wrapping 括号")


func test_attach_next_unless_no_upcoming_speech() -> void:
	var n := _nodes()
	eq(StageDirections.attach_to(n, "dir"), "next", "Drive Name（动作）：台词 → next speech")
	eq(StageDirections.attach_to(n, "grey_dir"), "next", "sandwiched action belongs to the incoming speaker")
	eq(StageDirections.attach_to(n, "trail"), "prev", "no upcoming speech → previous speaker")
	eq(StageDirections.attach_to(n, "scene"), "", "scene card does not attach")
	eq(StageDirections.attach_to(n, "long"), "", "long 旁白 does not attach")


func test_collect_puts_action_in_spoken_box() -> void:
	var n := _nodes()
	var tom: Dictionary = StageDirections.collect(n, "tom")
	eq(tom.before.size(), 1, "tom has one lead-in")
	ok(str(tom.before[0]).contains("酸痰"), "tom lead-in is the spit/sneer")
	eq(tom.after.size(), 0, "grey's laugh is not tom's trailing beat")
	var grey: Dictionary = StageDirections.collect(n, "grey")
	eq(grey.before.size(), 1, "grey has the thigh-slap lead-in")
	ok(str(grey.before[0]).contains("拍着大腿"), "incoming speaker owns the sandwiched action")
	eq(grey.after.size(), 1, "grey keeps the trailing cloak toss")
	ok(not str(grey.before[0]).begins_with("（"), "collected text has no wrapping 括号")
	ok(not str(grey.after[0]).ends_with("）"), "trailing text has no wrapping 括号")


func test_prologue_skips_absorbed_dirs_and_keeps_quotes() -> void:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs/crimson_00_prologue"))
	if r.pack == null:
		fail("crimson pack failed: %s" % str(r.errors))
		return
	var p: ContentPack = r.pack
	var s := GameState.new(p)
	s.new_game()
	var run := SceneRunner.new(s, Dice.new(1))
	run.start(str(p.chapter(s.chapter_id).get("entry_node", "")))
	var found := false
	var steps := 0
	while run.active and steps < 40:
		steps += 1
		ok(not StageDirections.should_skip(p, run.node), "absorbed 动作 is not its own box at %s" % str(run.node.get("id", "")))
		var v := run.view()
		if str(v.get("presentation", "")) == "spoken":
			found = true
			ok(str(v.get("speaker", "")) != "", "spoken keeps a speaker")
			ok(str(v.get("text", "")).contains("“") or str(v.get("text", "")).contains("「"), "spoken quote is intact")
			ok(not str(v.get("text", "")).begins_with("（"), "spoken text is not a paren dump")
			ok(v.get("stage_before", []).size() + v.get("stage_after", []).size() > 0, "first spoken carries its 动作")
			var blob := " ".join(v.get("stage_before", [])) + " ".join(v.get("stage_after", []))
			ok(not blob.contains("（") and not blob.contains("）"), "on-box 动作 has no 括号")
			ok(blob.contains("酸痰") or blob.contains("嗤笑") or blob.length() > 4, "动作 meaning is kept")
			break
		run.choose(0)
	ok(found, "reached a spoken line with packaged 动作")
