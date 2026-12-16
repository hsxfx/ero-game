extends "res://tests/test_base.gd"
## 暗红王座 pack-local equipment: start loadout, 幕间 shops, carry, act tiers.

const ALL := [
	"packs/crimson_00_prologue",
	"packs/crimson_01a", "packs/crimson_01b", "packs/crimson_01c",
	"packs/crimson_02a", "packs/crimson_02b", "packs/crimson_02c",
	"packs/crimson_03a", "packs/crimson_03b", "packs/crimson_03c", "packs/crimson_03d",
	"packs/crimson_04a", "packs/crimson_04b", "packs/crimson_04c",
	"packs/crimson_05a", "packs/crimson_05b",
	"packs/crimson_06a", "packs/crimson_06b",
]


func _repo_pack(rel: String) -> Dictionary:
	var path := ProjectSettings.globalize_path("res://").path_join("..").path_join(rel)
	return PackLoader.load_pack(path)


func _boot(rel: String) -> GameState:
	var r := _repo_pack(rel)
	ok(r.pack != null, "%s loads: %s" % [rel, str(r.errors)])
	if r.pack == null:
		return null
	var s := GameState.new(r.pack)
	s.new_game()
	return s


func _shop_gear(s: GameState) -> Array:
	var sid := Intermission.shop_id(s)
	var kinds := {}
	for e in s.pack.shop(sid).get("stock", []):
		var def: Dictionary = s.pack.item(str(e.get("item", "")))
		if Gear.is_gear(def):
			kinds[Gear.slot_kind(def)] = true
	return kinds.keys()


func test_prologue_start_loadout() -> void:
	var s := _boot("packs/crimson_00_prologue")
	if s == null:
		return
	eq(Gear.item_in(s, s.pc_id(), "weapon"), "cr_ash_longsword", "巴伦起手灰桦长剑")
	eq(Gear.item_in(s, s.pc_id(), "armor"), "cr_travel_jack", "巴伦起手行路絮甲")
	eq(Gear.item_in(s, s.pc_id(), "accessory_1"), "cr_ashgold_token", "巴伦起手灰金铜徽")
	eq(Gear.item_in(s, "vera", "weapon"), "cr_shadow_dirk", "薇拉起手影刃")
	ok(not s.inventory.has("cr_ash_longsword"), "起手装备不在背包")
	eq(s.pc().modifier_total(["damage"]), 1, "长剑伤害加成")
	ok(s.pc().ac() > s.pc().base_ac, "絮甲护甲等级已加上（%d > %d）" % [s.pc().ac(), s.pc().base_ac])
	ok(s.pack.item("cr_ash_longsword").get("name", "").begins_with("灰桦"), "pack-local 灰桦长剑")
	ok(not str(s.pack.item("cr_ash_longsword").get("name", "")).contains("隼"), "不是银枝隼羽货")


func test_prologue_shop_sells_real_gear() -> void:
	var s := _boot("packs/crimson_00_prologue")
	if s == null:
		return
	eq(Intermission.shop_id(s), "bolin_anvil", "幕间店")
	var st := Shop.stock(s, "bolin_anvil")
	ok(st.has("cr_ash_buckler") and st.has("cr_ash_longsword"), "铁砧窖卖武器和盾")
	ok(not st.has("gear_falcon_plate"), "未灌银枝目录板甲")
	ok(not s.pack.shop("bolin_anvil").has("tier"), "不定阶，避免灌运行时目录")
	s.gold = 80
	var ac_before := s.pc().ac()
	var buy := Shop.buy(s, "bolin_anvil", "cr_ash_buckler")
	ok(buy.ok, "买得下灰木圆盾: %s" % buy.get("reason", buy.get("line", "")))
	ok(Gear.equip(s, s.pc_id(), "cr_ash_buckler").ok, "装备圆盾")
	eq(Gear.item_in(s, s.pc_id(), "shield"), "cr_ash_buckler", "盾栏")
	eq(s.pc().ac(), ac_before + 1, "盾再加一")


func test_every_crimson_pack_has_act_shop_and_loadout() -> void:
	for rel in ALL:
		var s := _boot(rel)
		if s == null:
			continue
		var sid := Intermission.shop_id(s)
		ok(sid != "", "%s 幕间有店" % rel)
		ok(not s.pack.shop(sid).is_empty(), "%s 店有数据" % rel)
		ok(not s.pack.shop(sid).has("tier"), "%s 店不定阶" % rel)
		var kinds := _shop_gear(s)
		ok("weapon" in kinds, "%s 店卖武器" % rel)
		ok("armor" in kinds, "%s 店卖护甲" % rel)
		ok("accessory" in kinds, "%s 店卖饰品" % rel)
		ok(Gear.item_in(s, s.pc_id(), "weapon") != "", "%s 巴伦有武器" % rel)
		ok(Gear.item_in(s, s.pc_id(), "armor") != "", "%s 巴伦有护甲" % rel)
		ok(Gear.is_gear(s.pack.item(Gear.item_in(s, s.pc_id(), "weapon"))), "%s 武器可装备" % rel)
		var worn := Gear.item_in(s, s.pc_id(), "weapon")
		ok(str(worn).begins_with("cr_"), "%s 起手是暗红货 %s" % [rel, worn])


func test_act_shops_scale() -> void:
	var early := _boot("packs/crimson_00_prologue")
	var mid := _boot("packs/crimson_03a")
	var late := _boot("packs/crimson_06a")
	if early == null or mid == null or late == null:
		return
	eq(int(early.pack.item("cr_ash_longsword").get("tier", 0)), 1, "序章一阶")
	eq(int(mid.pack.item("cr_iron_raven_blade").get("tier", 0)), 3, "铁鸦三阶")
	eq(int(late.pack.item("cr_crimson_blade").get("tier", 0)), 5, "王刃五阶")
	ok(Shop.stock(mid, Intermission.shop_id(mid)).has("cr_iron_raven_blade"), "铁鸦店卖战刃")
	ok(Shop.stock(late, Intermission.shop_id(late)).has("cr_crimson_blade"), "新朝账房卖王刃")
	ok(Shop.stock(late, Intermission.shop_id(late)).has("cr_new_god_plate"), "新朝账房卖板甲")


func test_aligned_gear_in_later_shops() -> void:
	var s := _boot("packs/crimson_01a")
	if s == null:
		return
	var st := Shop.stock(s, "bolin_anvil")
	ok(st.has("cr_saint_beads") and st.has("cr_blood_thorn"), "第一幕上善恶饰品都在")
	ok(Gear.equip_block(s, s.pc_id(), "cr_blood_thorn").contains("恶途") or int(s.inventory.get("cr_blood_thorn", 0)) == 0, "中立拦血刺")
	s.gold = 200
	ok(Shop.buy(s, "bolin_anvil", "cr_blood_thorn").ok, "买下血刺戒")
	ok(Gear.equip_block(s, s.pc_id(), "cr_blood_thorn").contains("恶途"), "中立戴不上")
	s.alignment.good_evil = -20
	ok(Gear.equip(s, s.pc_id(), "cr_blood_thorn").ok, "恶途可戴")


func test_carry_keeps_pack_gear() -> void:
	var prev := _boot("packs/crimson_00_prologue")
	var nxt_pack := _repo_pack("packs/crimson_01a")
	if prev == null or nxt_pack.pack == null:
		return
	prev.gold = 40
	ok(Shop.buy(prev, "bolin_anvil", "cr_ash_buckler").ok, "序章买盾")
	ok(Gear.equip(prev, prev.pc_id(), "cr_ash_buckler").ok, "戴上")
	var now := GameState.new(nxt_pack.pack)
	now.new_game()
	var dropped: Dictionary = now.carry_from(prev)
	eq(dropped.get("dropped_items", []), [], "暗红色不丢")
	eq(Gear.item_in(now, now.pc_id(), "weapon"), "cr_ash_longsword", "长剑带到第一幕")
	eq(Gear.item_in(now, now.pc_id(), "shield"), "cr_ash_buckler", "盾带到第一幕")
	eq(now.pc().ac(), prev.pc().ac(), "护甲加值还在")


func test_finale_still_knows_prologue_gear() -> void:
	var r := _repo_pack("packs/crimson_06b")
	ok(r.pack != null, "终局下 loads: %s" % str(r.errors))
	if r.pack == null:
		return
	ok(not r.pack.item("cr_ash_longsword").is_empty(), "终局下仍认得序章灰桦长剑")
	eq(str(r.pack.item("cr_ash_longsword").get("name", "")), "灰桦长剑", "继承名称")


func test_cloak_is_equippable() -> void:
	var s := _boot("packs/crimson_00_prologue")
	if s == null:
		return
	s.gold = 40
	ok(Shop.buy(s, "bolin_anvil", "black_cloak").ok, "买斗篷")
	ok(Gear.is_gear(s.pack.item("black_cloak")), "斗篷是饰品")
	ok(Gear.equip(s, s.pc_id(), "black_cloak").ok, "可装备")
	eq(Gear.item_in(s, s.pc_id(), "accessory_2"), "black_cloak", "第二饰品栏")
