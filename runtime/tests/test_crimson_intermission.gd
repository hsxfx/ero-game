extends "res://tests/test_base.gd"
## 暗红王座 幕间 catalogs: 序章 + 第一幕 packs load, female-only, skip-safe.


func _repo_pack(rel: String) -> Dictionary:
	var path := ProjectSettings.globalize_path("res://").path_join("..").path_join(rel)
	return PackLoader.load_pack(path)


func _load(rel: String) -> Array:
	var r := _repo_pack(rel)
	ok(r.pack != null, "%s loads: %s" % [rel, str(r.errors)])
	if r.pack == null:
		return [null, null, null]
	var s := GameState.new(r.pack)
	s.new_game()
	var d := Dice.new(1)
	return [s, d, SceneRunner.new(s, d)]


func test_prologue_catalog_and_gate() -> void:
	var ctx := _load("packs/crimson_00_prologue")
	if ctx[0] == null:
		return
	var s: GameState = ctx[0]
	eq(s.pack.flow(), "adv", "序章 adv")
	eq(str(s.pack.character("vera").get("devotion_floor", 0)), "20", "薇拉 devotion_floor")
	eq(Intermission.talks(s).size(), 1, "vera talk")
	eq(Intermission.erotic(s).size(), 5, "five 序章 erotic")
	eq(Intermission.service_for(s, "vera").size(), 1, "侍奉")
	ok(Intermission.erotic(s).any(func(row): return str(row.get("id", "")) == "deflower_vera"), "破处 row")
	eq(Intermission.skits(s).size(), 3, "three skits")
	var r: SceneRunner = ctx[2]
	r.start("s_inn")
	var resume := str(r.node.get("next", ""))
	eq(r.view().choices.size(), 2, "继续 + 进入幕间")
	eq(str(r.view().choices[1].kind), "intermission", "gate")
	r.choose(0)
	eq(str(r.node.get("id", "")), resume, "skip continues the Drive script")
	ok(resume != "" and resume != "s_inn", "rest gate has a next line")
	ok(not bool(s.flags.get("_im_vera_service", false)), "skip did not play 侍奉")
	ok(not bool(s.flags.get("_im_vera_deflower", false)), "skip did not play 破处")


func test_act1_catalogs_female_and_unique() -> void:
	for rel in ["packs/crimson_01a", "packs/crimson_01b", "packs/crimson_01c"]:
		var r := _repo_pack(rel)
		ok(r.pack != null, "%s loads: %s" % [rel, str(r.errors)])
		if r.pack == null:
			continue
		eq(r.pack.flow(), "adv", "%s adv" % rel)
		var s := GameState.new(r.pack)
		s.new_game()
		ok(Intermission.erotic(s).size() >= 4, "%s has erotic rows" % rel)
		ok(Intermission.skits(s).size() >= 3, "%s has skits" % rel)
		ok(Intermission.service_for(s, "vera").size() >= 1, "%s 薇拉侍奉" % rel)
		ok(int(r.pack.character("vera").get("devotion_floor", 0)) >= 1, "%s 薇拉 devoted" % rel)
		for cid in ["selene", "eliana", "victoria"]:
			var ch: Dictionary = r.pack.character(cid)
			if ch.is_empty():
				continue
			ok(not ch.has("devotion_floor"), "%s %s has no devotion_floor" % [rel, cid])
		for row in Intermission.erotic(s):
			ok(Intermission.is_female(s.pack, str(row.get("partner", ""))), "%s partner female" % row.get("id"))


func test_yinzh_still_untouched() -> void:
	var r := _repo_pack("packs/ch01_elven_border_tavern")
	ok(r.pack != null, "ch01 loads")
	if r.pack == null:
		return
	eq(r.pack.flow(), "hub", "银枝 hub")
