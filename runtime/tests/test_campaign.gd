extends "res://tests/test_base.gd"
## Chapter-to-chapter carryover between the repo's ch01 and ch02 packs (manifest `start.carry`).

const PACKS := "res://../packs"


func _pack(id: String) -> ContentPack:
	return PackLoader.load_pack(ProjectSettings.globalize_path(PACKS).path_join(id)).pack


func test_next_packs_follow_carry_from() -> void:
	var dir := ProjectSettings.globalize_path(PACKS).path_join("ch01_elven_border_tavern")
	var nexts := PackLoader.next_packs("ch01_elven_border_tavern", dir)
	ok(not nexts.is_empty(), "ch01 has a continuation")
	eq(nexts[0].get_file(), "ch02_ashen_ford", "ch02 continues ch01")
	eq(PackLoader.next_packs("ch03_saltmist_harbor", dir)[0].get_file(), "ch04_sunken_bell", "main line sorts before side stories")
	eq(PackLoader.find_pack("ch03_saltmist_harbor", dir).get_file(), "ch03_saltmist_harbor", "find by id")
	eq(PackLoader.find_pack("no_such_pack", dir), "", "unknown id")


func test_continued_pack_inherits_item_definitions() -> void:
	var ch02 := _pack("ch02_ashen_ford")
	ok(not ch02.item("corin_iou").is_empty(), "own item")
	eq(str(ch02.item("silverbough_draught").get("name", "")), str(_pack("ch01_elven_border_tavern").item("silverbough_draught").get("name", "")), "ch01 item known in ch02")
	ok(not _pack("ch04_sunken_bell").item("oswin_ledger").is_empty(), "inherited up the whole chain")


func test_carry_from_previous_chapter() -> void:
	var ch01 := _pack("ch01_elven_border_tavern")
	var prev := GameState.new(ch01)
	prev.new_game()
	prev.chapter_id = "ch01"
	prev.recruit("brom")
	prev.flags["path"] = "villain"
	prev.flags["nyx_pact"] = true
	prev.flags["only_in_ch01"] = 3
	prev.gold = 123
	prev.gain_xp(900)
	prev.relationships["wren"] = 21
	prev.relationships["brom"] = -4
	prev.alignment.good_evil = -30
	prev.inventory["silverbough_draught"] = 2
	var pc := prev.pc()
	var skill := ""
	for sid in ch01.class_skills:
		if not sid in pc.learned_skills:
			skill = str(sid)
			break
	ClassSystem.learn(prev, pc, skill, true)
	var lvl := pc.level
	var hp := pc.max_hp
	var brom := prev.creature("brom")
	pc.hp = 1
	pc.stamina = 0
	Effects.apply(prev, {"kind": "injury", "target": "pc"}, Dice.new(1))
	for f in brom.features:
		if f.has("uses"):
			brom.feature_uses[f.id] = 0
	for k in brom.spell_slots_max:
		brom.spell_slots[k] = 0

	var now := GameState.new(_pack("ch02_ashen_ford"))
	now.new_game()
	var r := now.carry_from(prev)
	eq(r.dropped_items, [], "nothing dropped")
	eq(now.flags.get("path"), "villain", "listed flag carried")
	eq(now.flags.get("nyx_pact"), true, "listed flag carried")
	ok(not now.flags.has("only_in_ch01"), "unlisted flag not carried")
	eq(now.flags.get("ch01_imported"), true, "recap skipped")
	eq(now.gold, 123, "gold")
	eq(now.xp, prev.xp, "xp")
	eq(now.relationships, {"wren": 21, "brom": -4}, "relationships")
	eq(now.alignment.good_evil, -30, "alignment")
	eq(now.inventory.get("silverbough_draught"), 2, "inventory")
	eq(now.party_ids, ["pc_default", "wren", "brom"], "party")
	eq(now.pc().level, lvl, "level")
	eq(now.pc().max_hp, hp, "max HP")
	eq(now.pc().hp, hp, "rested: HP")
	eq(now.pc().stamina, now.pc().stamina_max, "rested: stamina")
	eq(now.pc().modifier_total(["attack"]), pc.modifier_total(["attack"]) + 1, "rested: injury gone")
	for f in now.creature("brom").features:
		if f.has("uses"):
			eq(int(now.creature("brom").feature_uses.get(f.id, 0)), int(f.uses), "rested: %s uses" % f.id)
	eq(now.creature("brom").spell_slots, now.creature("brom").spell_slots_max, "rested: spell slots")
	ok(skill in now.pc().learned_skills, "class skill %s carried" % skill)
	eq(now.creature("brom").faction, "party", "companion stays in the party")
