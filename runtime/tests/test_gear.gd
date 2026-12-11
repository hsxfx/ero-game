extends "res://tests/test_base.gd"
## Equipment slots, compare, aligned gear, consumables, loot, tiered shop stock and persistence.


func _give(s: GameState, iid: String, n: int = 1) -> void:
	s.inventory[iid] = int(s.inventory.get(iid, 0)) + n


func _armed(s: GameState) -> void:
	_give(s, "gear_steel_shortsword")
	Gear.equip(s, s.pc_id(), "gear_steel_shortsword")


func test_catalog_merged_and_start_equipment() -> void:
	var s: GameState = new_state()[0]
	ok(s.pack.items.has("gear_falcon_plate"), "runtime gear catalog merged into the pack")
	var saved: Dictionary = s.pack.start.duplicate(true)
	s.pack.start["equipment"] = {s.pc_id(): {"weapon": "gear_steel_shortsword"}}
	s.new_game()
	s.pack.start = saved
	eq(Gear.item_in(s, s.pc_id(), "weapon"), "gear_steel_shortsword", "pack start equipment worn")
	eq(s.pc().modifier_total(["damage"]), 1, "shortsword damage +1 applied")
	ok(not s.inventory.has("gear_steel_shortsword"), "start equipment is not also in the bag")


func test_equip_swap_and_unequip() -> void:
	var s: GameState = new_state()[0]
	var pc := s.pc()
	var ac0 := pc.ac()
	_give(s, "gear_padded_jack")
	_give(s, "gear_fine_chain_shirt")
	ok(Gear.equip(s, pc.id, "gear_padded_jack").ok, "equip jack")
	eq(pc.ac(), ac0 + 1, "AC +1")
	ok(not s.inventory.has("gear_padded_jack"), "equipped item leaves the bag")
	var r := Gear.equip(s, pc.id, "gear_fine_chain_shirt")
	ok(r.ok and r.line.contains("换下絮甲"), "swap names the replaced item: %s" % r.line)
	eq(pc.ac(), ac0 + 2, "AC +2, jack bonus gone")
	eq(int(s.inventory.gear_padded_jack), 1, "jack back in the bag")
	ok(Gear.unequip(s, pc.id, "armor").ok, "unequip")
	eq(pc.ac(), ac0, "AC back to base")
	eq(Gear.equip(s, pc.id, "gear_ghost").reason, "这不是装备", "unknown item refused")


func test_two_handed_and_accessory_slots() -> void:
	var s: GameState = new_state()[0]
	var pid := s.pc_id()
	_give(s, "gear_wooden_buckler")
	_give(s, "gear_runed_greatsword")
	Gear.equip(s, pid, "gear_wooden_buckler")
	Gear.equip(s, pid, "gear_runed_greatsword")
	eq(Gear.item_in(s, pid, "shield"), "", "two-handed weapon takes the shield off")
	eq(int(s.inventory.gear_wooden_buckler), 1, "shield back in the bag")
	Gear.equip(s, pid, "gear_wooden_buckler")
	eq(Gear.item_in(s, pid, "weapon"), "", "shield takes a two-handed weapon off")
	for iid in ["gear_lucky_coin", "gear_hunters_charm", "gear_ring_of_warding"]:
		_give(s, iid)
		Gear.equip(s, pid, iid)
	eq(Gear.item_in(s, pid, "accessory_1"), "gear_ring_of_warding", "third accessory replaces the first slot")
	eq(Gear.item_in(s, pid, "accessory_2"), "gear_hunters_charm", "second accessory kept")


func test_aligned_gear_and_blood_price() -> void:
	var s: GameState = new_state()[0]
	var pid := s.pc_id()
	_give(s, "gear_bloodprice_dagger")
	_give(s, "gear_sanctified_mace")
	ok(Gear.equip_block(s, pid, "gear_bloodprice_dagger").contains("恶途"), "neutral PC refused: %s" % Gear.equip_block(s, pid, "gear_bloodprice_dagger"))
	s.alignment.good_evil = -20
	var r := Gear.equip(s, pid, "gear_bloodprice_dagger")
	ok(r.ok, "evil PC equips")
	eq(int(s.alignment.good_evil), -23, "blood price: good/evil -3 on first equip")
	Gear.unequip(s, pid, "weapon")
	Gear.equip(s, pid, "gear_bloodprice_dagger")
	eq(int(s.alignment.good_evil), -23, "price is paid once")
	ok(Gear.equip_block(s, pid, "gear_sanctified_mace").contains("善途"), "evil PC can't hold sanctified gear")
	s.recruit("lyra")
	eq(Gear.equip_block(s, "lyra", "gear_sanctified_mace"), "", "good-hearted companion can (checked against the wearer)")
	ok(Gear.equip_block(s, "lyra", "gear_bloodprice_dagger") != "", "and refuses cursed gear")


func test_compare_text() -> void:
	var s: GameState = new_state()[0]
	var pid := s.pc_id()
	_give(s, "gear_padded_jack")
	_give(s, "gear_studded_leather")
	var empty := Gear.compare(s, pid, "gear_padded_jack")
	ok(empty.text.contains("护甲栏空着") and empty.text.contains("护甲等级 +1"), "empty slot compare: %s" % empty.text)
	Gear.equip(s, pid, "gear_padded_jack")
	var c := Gear.compare(s, pid, "gear_studded_leather")
	ok(c.text.contains("替换絮甲") and c.text.contains("护甲等级 +1"), "replacement delta: %s" % c.text)
	ok(c.text.contains("隐匿检定劣势"), "drawback listed: %s" % c.text)
	eq(c.diff.filter(func(d): return not d.good).size(), 1, "stealth disadvantage counted as a drawback")
	eq(Gear.compare(s, pid, "gear_padded_jack").text.ends_with("与当前相同"), true, "same item")


func test_consumables_out_of_combat() -> void:
	var st: Array = new_state()
	var s: GameState = st[0]
	var pc := s.pc()
	_armed(s)
	_give(s, "gear_tonic_minor", 2)
	ok(Gear.use_block(s, pc.id, "gear_tonic_minor").contains("没有受伤"), "no healing at full HP")
	pc.hp = 1
	var r := Gear.use_item(s, pc.id, "gear_tonic_minor", st[1])
	ok(r.ok and pc.hp > 1, "healed: %s" % r.line)
	eq(int(s.inventory.gear_tonic_minor), 1, "one used")
	_give(s, "gear_whetstone_oil")
	Gear.use_item(s, pc.id, "gear_whetstone_oil", st[1])
	eq(pc.modifier_total(["damage"]), 3, "oil +2 on top of the shortsword +1")
	pc.expire("encounter")
	eq(pc.modifier_total(["damage"]), 1, "oil wears off after the next fight; gear stays")
	_give(s, "gear_holy_water")
	ok(Gear.use_block(s, pc.id, "gear_holy_water").contains("善途"), "aligned consumable gated")


func test_consumable_in_combat_uses_shared_bag() -> void:
	var st: Array = new_state()
	var s: GameState = st[0]
	_give(s, "gear_tonic_greater")
	var cb := Combat.new(st[1])
	cb.setup(s.party(), SceneRunner.build_enemies(s.pack, s.pack.encounter("tavern_brawl")))
	cb.inventory = s.inventory
	cb.item_defs = s.pack.items
	s.pc().hp = 1
	ok(cb.act_item(s.pc(), "gear_tonic_greater"), "catalog potion usable in combat")
	ok(s.pc().hp > 1, "healed")
	eq(int(s.inventory.get("gear_tonic_greater", 0)), 0, "spent from the shared bag")


func test_item_requirement_counts_worn_items() -> void:
	var s: GameState = new_state()[0]
	_armed(s)
	ok(Effects.check(s, {"kind": "item", "item": "gear_steel_shortsword"}), "worn sword satisfies an item requirement")


func test_save_load_and_dismiss() -> void:
	var s: GameState = new_state()[0]
	_armed(s)
	s.recruit("lyra")
	_give(s, "gear_wooden_buckler")
	Gear.equip(s, "lyra", "gear_wooden_buckler")
	var ac := s.creature("lyra").ac()
	var s2 := GameState.new(s.pack)
	s2.load_save(JSON.parse_string(JSON.stringify(s.to_save())))
	eq(Gear.item_in(s2, "lyra", "shield"), "gear_wooden_buckler", "equipment saved")
	eq(s2.creature("lyra").ac(), ac, "gear bonus applied once after load (no duplicates)")
	eq(s2.pc().modifier_total(["damage"]), 1, "PC weapon bonus once")
	s2.dismiss("lyra")
	eq(int(s2.inventory.get("gear_wooden_buckler", 0)), 1, "leaving companion returns gear to the bag")
	ok(not s2.equipment.has("lyra"), "no equipment left for her")


func test_loot_tables() -> void:
	var st: Array = new_state()
	var s: GameState = st[0]
	var line := Gear.roll_loot(s, {"items": [{"item": "gear_lucky_coin", "chance": 100, "count": 2}]}, st[1])
	ok(line.begins_with("战利品：") and line.contains("幸运铜币 ×2"), "listed item drops: %s" % line)
	eq(int(s.inventory.gear_lucky_coin), 2, "in the bag")
	var before := s.inventory.size()
	var tl := Gear.roll_loot(s, {"tier": 3, "rolls": 2, "slot": "armor"}, st[1])
	ok(tl.contains("护甲") and tl.contains("三阶"), "tier draw tagged: %s" % tl)
	ok(s.inventory.size() > before, "tier loot added")
	eq(Gear.roll_loot(s, {"tier": 2, "chance": 1, "rolls": 0}, st[1]), "", "nothing dropped -> no line")
	var rw := Effects.apply(s, {"kind": "reward", "tier": "major", "gold": 10, "loot": {"items": [{"item": "gear_falcon_signet"}]}}, st[1])
	ok(rw.contains("隼印戒"), "reward effect carries loot: %s" % rw)


func test_encounter_loot_on_victory() -> void:
	var st: Array = new_state()
	var s: GameState = st[0]
	var runner: SceneRunner = st[2]
	runner.start("brawl")
	var lines := runner.resolve_combat("victory")
	ok(lines.any(func(l): return l.contains("小瓶回春剂")), "encounter loot listed: %s" % [lines])


func test_tiered_shop_stock() -> void:
	var s: GameState = new_state()[0]
	var st := Shop.stock(s, "faelwen_counter")
	ok(st.has("gear_balanced_longsword") and st.has("gear_padded_jack"), "tier 2 shop sells tier 1-2 gear")
	ok(not st.has("gear_runed_greatsword"), "no tier 3 gear")
	eq(int(st.gear_tonic_minor), 3, "consumables stocked")
	eq(int(st.potion_healing), 4, "authored stock kept")
	var t5: Array = Gear.tier_stock(5).map(func(e): return e.item)
	ok("gear_falcon_plate" in t5 and "gear_dawnbrand" in t5 and not "gear_padded_jack" in t5, "tier 5 scales up")


func test_validator_checks_gear() -> void:
	var r := PackLoader.from_documents({"schema_version": "0.1.0", "id": "t", "version": "1", "title": "t", "adult_only": true,
		"entry": {"chapter": "c", "node": "n"}, "start": {"pc": "p", "equipment": {"p": {"weapon": "gear_padded_jack"}}},
		"shops": [{"id": "s", "name": "店", "tier": 9, "stock": []}]},
		[{"items": [{"id": "x", "name": "怪", "slot": "hat", "mods": [{"key": "ac"}]}],
		"nodes": [{"id": "n", "type": "end", "effects": [{"kind": "loot", "tier": 7}]}]}])
	var all := "\n".join(r.errors)
	for want in ["does not fit that slot", "tier must be 1..5", "slot must be one of", "mods need key", "loot tier must be 1..5"]:
		ok(all.contains(want), "validator: %s" % want)


func test_inventory_panel_builds() -> void:
	var s: GameState = new_state()[0]
	_give(s, "gear_padded_jack")
	_give(s, "gear_tonic_minor")
	var p := InventoryPanel.new()
	p.open(s)
	ok(p.visible, "opens")
	p._equip("gear_padded_jack")
	eq(Gear.item_in(s, s.pc_id(), "armor"), "gear_padded_jack", "equip through the panel")
	ok(p._msg.text.contains("装备了絮甲"), "result shown: %s" % p._msg.text)
	p.set_compact(true)
	ok(p._cols.vertical, "stacks on narrow screens")
	p.free()


func test_equipment_carries_to_next_chapter() -> void:
	var root := ProjectSettings.globalize_path("res://../packs")
	var prev := GameState.new(PackLoader.load_pack(root.path_join("ch01_elven_border_tavern")).pack)
	prev.new_game()
	prev.chapter_id = "ch01"
	prev.recruit("brom")
	var pc := prev.pc_id()
	for iid in ["gear_steel_shortsword", "gear_padded_jack", "gear_lucky_coin"]:
		_give(prev, iid)
		eq(Gear.equip(prev, pc, iid).ok, true, "equip " + iid)
	_give(prev, "gear_wooden_buckler")
	Gear.equip(prev, "brom", "gear_wooden_buckler")
	var ac := prev.pc().ac()
	var now := GameState.new(PackLoader.load_pack(root.path_join("ch02_ashen_ford")).pack)
	now.new_game()
	now.carry_from(prev)
	eq(now.equipment.get(pc, {}), prev.equipment[pc], "PC gear carried")
	eq(now.pc().ac(), ac, "armor bonus re-applied")
	eq(now.pc().modifier_total(["damage"]), prev.pc().modifier_total(["damage"]), "weapon bonus re-applied")
	if "brom" in now.party_ids:
		eq(now.equipment.get("brom", {}).get("shield"), "gear_wooden_buckler", "companion gear carried")
	else:
		eq(int(now.inventory.get("gear_wooden_buckler", 0)), 1, "gear of a companion left behind goes to the bag")
