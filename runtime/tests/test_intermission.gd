extends "res://tests/test_base.gd"
## 幕间 shell: rest-gate hook, catalog, skip-safe flags, 银枝 hub untouched.


func _ab() -> Dictionary:
	return {"str": 10, "dex": 10, "con": 12, "int": 10, "wis": 10, "cha": 14}


func _pc() -> Dictionary:
	return {"id": "pc", "kind": "pc", "name": "巴伦", "age": 34, "sex": "male",
		"ancestry": "human", "appearance": "human", "abilities": _ab(), "hp": 12}


func _vera() -> Dictionary:
	return {"id": "vera", "kind": "companion", "name": "薇拉", "age": 22, "sex": "female",
		"abilities": _ab(), "hp": 10, "devotion_floor": 8, "default_mode": "follow"}


func _wrap() -> Dictionary:
	return {"recap": "这一夜过完了。", "closed": [{"id": "night", "status": "resolved", "summary": "客栈的一夜已经过去。"}],
		"continuing": [{"id": "road", "summary": "天亮还要赶路。"}], "handoff": "你们出了门。"}


func _intimate_service() -> Dictionary:
	return {
		"id": "im_vera_service", "type": "intimate", "consent": true, "speaker": "vera",
		"participants": ["pc", "vera"], "tags": ["mod_service", "service", "consensual"],
		"text": "薇拉关上门，跪到你两膝之间。她解开你的腰带，把裤子褪到大腿，手指握住你已经硬起来的前端，低头含住，舌头绕着舔，再往下吞。她抬眼看你，含糊说：「今晚我侍奉你。不要就拍我肩膀。」你按着她的后脑抽送了十几下，射在她嘴里。她咽下去，用拇指擦掉唇角，坐回你腿边。",
		"choices": [
			{"id": "ok", "role": "accept", "text": "按着她的后脑，让她含到底", "stamina_cost": 2,
				"effects": [{"kind": "stat", "stat": "charm", "delta": 2}, {"kind": "relationship", "npc": "vera", "delta": 1},
					{"kind": "flag", "flag": "_im_vera_service", "value": true}], "next": ""},
			{"id": "no", "role": "refuse", "text": "拍拍她的肩，今晚不要",
				"effects": [{"kind": "relationship", "npc": "vera", "delta": -1}], "next": ""},
			{"id": "alt", "role": "alternate", "text": "只要她按着你的肩，让你躺平睡",
				"effects": [{"kind": "stat", "stat": "stamina", "delta": 1}], "next": ""},
		],
	}


func _intimate_fondle() -> Dictionary:
	return {
		"id": "im_vera_fondle", "type": "intimate", "consent": true, "speaker": "vera",
		"participants": ["pc", "vera"], "tags": ["mod_fondle", "fondle", "consensual"],
		"text": "她坐到你腿上，把你的手按进领口。你摸到她的乳房，拇指擦过乳尖，她咬住下唇，把裙子往上掀到大腿根，拉着你的手指探进腿间。她已经湿了。你按着阴蒂转了两圈，她把脸埋进你脖子里高潮，大腿夹紧你的手，再软下来。",
		"choices": [
			{"id": "ok", "role": "accept", "text": "手伸进她腿间，按到她高潮", "stamina_cost": 1,
				"effects": [{"kind": "stat", "stat": "charm", "delta": 1}, {"kind": "relationship", "npc": "vera", "delta": 1},
					{"kind": "flag", "flag": "_im_vera_fondle", "value": true}], "next": ""},
			{"id": "no", "role": "refuse", "text": "把她的手从领口拿开",
				"effects": [{"kind": "relationship", "npc": "vera", "delta": -1}], "next": ""},
			{"id": "alt", "role": "alternate", "text": "只握着她的手，不解开衣服",
				"effects": [{"kind": "stat", "stat": "charm", "delta": 1}], "next": ""},
		],
	}


func _adv_docs() -> Array:
	return [{
		"characters": [_pc(), _vera()],
		"chapters": [{
			"id": "c", "title": "灰桦一夜", "entry_node": "arrive", "wrap_node": "end",
			"intermission": {
				"background": "inn_night.scene_bg", "home": "inn", "shop": "inn_counter",
				"talks": [{"id": "talk_vera", "companion": "vera", "node": "im_talk_vera", "label": "问问她累不累",
					"requires": [{"kind": "in_party", "companion": "vera"}]}],
				"erotic": [
					{"id": "svc_vera", "partner": "vera", "node": "im_vera_service", "kinds": ["service", "oral"],
						"setting": "inn", "setting_label": "客栈客房"},
					{"id": "fondle_vera", "partner": "vera", "node": "im_vera_fondle", "kinds": ["fondle"],
						"setting": "inn", "setting_label": "客栈客房"},
				],
				"skits": [{"id": "skit_dog", "node": "im_skit_dog", "title": "门口的影子", "label": "她不肯先进屋"}],
			},
		}],
		"items": [{"id": "potion_healing", "name": "治疗药水", "value": 50, "use": {"heal": "2d4+2", "action": "action"}}],
		"shops": [{"id": "inn_counter", "name": "灰桦杂货", "keeper": "vera", "stock": [{"item": "potion_healing", "count": 2}]}],
		"nodes": [
			{"id": "arrive", "type": "dialogue", "text": "灰桦镇的客栈点着油灯。", "next": "night"},
			{"id": "night", "type": "dialogue", "rest_gate": true, "text": "夜里走廊静下来。正剧停在这一句。",
				"choices": [{"id": "go_on", "text": "继续", "next": "dawn"}]},
			{"id": "dawn", "type": "dialogue", "text": "天亮了。跳过幕间的人也看见同一扇窗。", "next": "end"},
			{"id": "end", "type": "end", "text": "出了门。", "wrap": _wrap()},
			{"id": "im_talk_vera", "type": "dialogue", "speaker": "vera",
				"text": "薇拉靠在门框上：「我还在。你要歇，我就守着。正剧的事，天亮再说。」", "next": ""},
			_intimate_service(),
			_intimate_fondle(),
			{"id": "im_skit_dog", "type": "dialogue", "speaker": "vera",
				"text": "你先一步进屋。她没跟来。回头看，她站在门槛外，手按着刀柄，看走廊那头。\n「里面你歇。门口我来。」\n油灯把她的影子拉得很长。你说进来，她摇头。\n「影子在门外才像回事。」她说完，还是没有跨那一步。",
				"next": ""},
		],
	}]


func _adv_manifest() -> Dictionary:
	var m := _min_manifest()
	m.flow = "adv"
	m.start = {"pc": "pc", "party": ["vera"], "gold": 20}
	return m


func _min_manifest() -> Dictionary:
	return {"schema_version": "0.1.0", "id": "crimson_stub", "version": "1", "title": "幕间试壳", "adult_only": true, "entry": {"chapter": "c"}}


func _load_adv() -> Array:
	var r := PackLoader.from_documents(_adv_manifest(), _adv_docs())
	ok(r.pack != null, "adv stub loads: %s" % str(r.errors))
	if r.pack == null:
		return [null, null, null]
	var s := GameState.new(r.pack)
	s.new_game()
	var d := Dice.new(1)
	return [s, d, SceneRunner.new(s, d)]


func test_hub_placeholder_has_no_intermission_choice() -> void:
	var ctx := new_state(1)
	var r: SceneRunner = ctx[2]
	r.start("rest_do")
	var kinds: Array = r.view().choices.map(func(c): return str(c.kind))
	ok(not "intermission" in kinds, "银枝/占位 rest does not inject 进入幕间: %s" % str(kinds))
	eq(ctx[0].pack.flow(), "hub", "placeholder stays hub")


func test_rest_gate_offers_enter_and_continue() -> void:
	var ctx := _load_adv()
	if ctx[0] == null:
		return
	var r: SceneRunner = ctx[2]
	r.start("night")
	var v := r.view()
	eq(v.choices.size(), 2, "继续 + 歇一歇")
	eq(str(v.choices[0].text), "继续", "continue first so smoke skips 幕间")
	eq(str(v.choices[1].kind), "intermission", "injected gate")
	eq(str(v.choices[1].text), Intermission.ENTER_LABEL, "label")


func test_skip_gate_reaches_dawn_without_im_flags() -> void:
	var ctx := _load_adv()
	if ctx[0] == null:
		return
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	r.start("night")
	r.choose(0)
	eq(str(r.node.get("id", "")), "dawn", "skip goes to next ADV node")
	ok(not Intermission.is_open(s), "幕间 not open")
	ok(not bool(s.flags.get("_im_vera_service", false)), "skip did not play 侍奉")
	ok(not bool(s.flags.get(Intermission.USED_PREFIX + "svc_vera", false)), "skip did not consume the module")


func test_enter_and_leave_resumes_next_adv_node() -> void:
	var ctx := _load_adv()
	if ctx[0] == null:
		return
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	var seen: Array = []
	r.intermission_requested.connect(func(nid): seen.append(nid))
	r.start("night")
	var res := r.choose(1)
	ok(bool(res.get("intermission", false)), "choose 进入幕间")
	eq(seen, ["dawn"], "resume target is the continue next")
	ok(Intermission.is_open(s), "open flag")
	eq(Intermission.host_of(s), "night", "host")
	eq(str(r.node.get("id", "")), "night", "runner stays on the gate")
	r.leave_intermission()
	eq(str(r.node.get("id", "")), "dawn", "leave returns to next ADV node")
	ok(not Intermission.is_open(s), "closed")


func test_catalog_filters_female_party_and_used_rows() -> void:
	var ctx := _load_adv()
	if ctx[0] == null:
		return
	var s: GameState = ctx[0]
	eq(Intermission.talks(s).size(), 1, "vera talk")
	eq(Intermission.erotic(s).size(), 2, "two erotic rows")
	eq(Intermission.service_for(s, "vera").size(), 1, "侍奉")
	eq(Intermission.skits(s).size(), 1, "one skit")
	Intermission.mark_used(s, "svc_vera")
	eq(Intermission.erotic(s).size(), 1, "used 侍奉 hidden")
	eq(Intermission.service_for(s, "vera").size(), 0, "侍奉 consumed")


func test_panel_builds_seven_slots() -> void:
	var ctx := _load_adv()
	if ctx[0] == null:
		return
	var p := IntermissionPanel.new()
	p.open(ctx[0], ctx[1])
	eq(p._slot_btns.size(), 7, "seven slots")
	for id in Intermission.SLOTS:
		ok(p._slot_btns.has(id), "slot %s" % id)
		eq(p._slot_btns[id].text, Intermission.slot_label(id), "label %s" % id)
	ok(p.visible, "visible")
	p._select("affair")
	eq(p.slot, "affair", "情事")
	p.close()
	p.free()


func test_panel_content_starts_below_hud() -> void:
	var p := IntermissionPanel.new()
	eq(p.content_top(), IntermissionPanel.FALLBACK_TOP, "no HUD uses fallback")
	eq(p._margin.get_theme_constant("margin_top"), IntermissionPanel.FALLBACK_TOP, "default margin")
	var hud := Control.new()
	hud.visible = true
	hud.position = Vector2(8, 8)
	hud.size = Vector2(1280, 110)
	p.top_bar = hud
	var want := 8 + 110 + IntermissionPanel.PAD_BELOW_HUD
	eq(p.content_top(), want, "two-row HUD inset")
	eq(p._margin.get_theme_constant("margin_top"), want, "margin follows HUD")
	hud.size.y = 48
	p.clear_hud()
	eq(p.content_top(), 8 + 48 + IntermissionPanel.PAD_BELOW_HUD, "single-row HUD")
	hud.visible = false
	p.clear_hud()
	eq(p.content_top(), IntermissionPanel.FALLBACK_TOP, "hidden HUD falls back")
	p.free()
	hud.free()


func test_nested_dialogue_stays_inside_play_box() -> void:
	var p := IntermissionPanel.new()
	ok(p._mini.embedded, "幕间 mini dialogue is embedded")
	ok(p._play_box.clip_contents, "play box clips overflow")
	var host := Control.new()
	host.size = Vector2(1280, 420)
	var d := DialoguePanel.new()
	d.embedded = true
	host.add_child(d)
	d._reflow()
	eq(d.anchor_top, 1.0, "bottom-anchored in host")
	eq(d.anchor_bottom, 1.0, "bottom-anchored bottom")
	ok(d.offset_top < 0.0, "has height: %s" % d.offset_top)
	ok(absf(d.offset_top) <= host.size.y + 0.5, "does not overflow host: offset_top=%s host=%s" % [d.offset_top, host.size.y])
	d.free()
	host.free()
	p.free()


func test_panel_copy_is_baron_pov_not_meta() -> void:
	var ctx := _load_adv()
	if ctx[0] == null:
		return
	var p := IntermissionPanel.new()
	p.open(ctx[0], ctx[1])
	eq(p._leave_btn.text, Intermission.LEAVE_LABEL, "leave")
	var blob := ""
	for id in Intermission.SLOTS:
		p._select(id)
		blob += _ui_text(p) + " "
	ok(not blob.contains("正剧"), "no 正剧: %s" % blob)
	ok(not blob.contains("下一句"), "no 下一句")
	ok(not blob.contains("旗标"), "no 旗标")
	ok(not blob.contains("按钮"), "no button tutorial")
	ok(blob.contains("我"), "first person")
	ok(p._stage != null, "立绘 stage")
	p.close()
	p.free()


func _ui_text(n: Node) -> String:
	var s := ""
	if n is Label:
		s += (n as Label).text + " "
	elif n is Button:
		s += (n as Button).text + " "
	for c in n.get_children():
		s += _ui_text(c)
	return s


func test_validator_rejects_male_partner_and_plot_flags() -> void:
	var docs := _adv_docs()
	docs[0].characters.append({"id": "kaspar", "kind": "npc", "name": "卡斯帕", "age": 40, "sex": "male",
		"abilities": _ab(), "hp": 8})
	docs[0].chapters[0].intermission.erotic.append({
		"id": "bad_male", "partner": "kaspar", "node": "im_vera_service", "kinds": ["service"], "setting": "hall"})
	var r := PackLoader.from_documents(_adv_manifest(), docs)
	ok(r.pack == null, "male 侍奉 rejected")
	ok(" ".join(r.errors).contains("female"), "female error: %s" % str(r.errors))
	docs = _adv_docs()
	docs[0].nodes[5].choices[0].effects.append({"kind": "flag", "flag": "FLAG_PACT_COVER", "value": true})
	r = PackLoader.from_documents(_adv_manifest(), docs)
	ok(r.pack == null, "plot flag in 幕间 rejected")
	ok(" ".join(r.errors).contains("_im"), "flag prefix: %s" % str(r.errors))


func test_validator_rejects_repeated_erotic_combo() -> void:
	var docs := _adv_docs()
	docs[0].chapters[0].intermission.erotic.append({
		"id": "dup", "partner": "vera", "node": "im_vera_fondle", "kinds": ["fondle"], "setting": "inn"})
	var r := PackLoader.from_documents(_adv_manifest(), docs)
	ok(r.pack == null, "repeat combo rejected")
	ok(" ".join(r.errors).contains("repeats"), "repeat error: %s" % str(r.errors))


func test_ch01_yinzh_untouched() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join("../packs/ch01_elven_border_tavern")
	var r := PackLoader.load_pack(path)
	ok(r.pack != null, "ch01 loads: %s" % str(r.errors))
	if r.pack == null:
		return
	eq(r.pack.flow(), "hub", "银枝 stays hub")
	for cid in r.pack.chapters:
		ok(r.pack.chapters[cid].get("intermission", {}).is_empty() if r.pack.chapters[cid].get("intermission", {}) is Dictionary else true, "no 幕间 catalog on 银枝")
