extends "res://tests/test_base.gd"
## Shops (prices, stock, buy/sell, gates), reward bundles, XP level-ups and the shop node.

const SHOP := "faelwen_counter"


func _shop(s: GameState) -> Dictionary:
	return s.pack.shop(SHOP)


func test_standard_price_and_sell_rate() -> void:
	var s: GameState = new_state()[0]
	var f := Shop.factor(s, _shop(s))
	eq(f.value, 1.0, "neutral PC, neutral reputation: no modifier")
	eq(f.parts, [], "no parts listed")
	eq(Shop.buy_price(s, _shop(s), "potion_healing"), 50, "buy = item value")
	eq(Shop.sell_price(s, _shop(s), "potion_healing"), 25, "sell = half value")


func test_reputation_and_alignment_move_prices() -> void:
	var s: GameState = new_state()[0]
	s.reputation["lantern_leaf"] = 60
	eq(Shop.buy_price(s, _shop(s), "potion_healing"), 40, "trusted regular: -20%")
	s.alignment.good_evil = 40
	eq(Shop.buy_price(s, _shop(s), "potion_healing"), 35, "good PC at a good-leaning keeper: another -10%")
	eq(Shop.factor(s, _shop(s)).parts.size(), 2, "both parts explained")
	s.reputation["lantern_leaf"] = -60
	s.alignment.good_evil = -40
	eq(Shop.buy_price(s, _shop(s), "potion_healing"), 73, "hated and evil: +20% +25%")
	eq(Shop.sell_price(s, _shop(s), "potion_healing"), 17, "selling pays less when prices are up")
	ok(Shop.factor(s, _shop(s)).parts[1].label.contains("恶名"), "zh reason names the PC's infamy")


func test_buy_spends_gold_and_stock() -> void:
	var s: GameState = new_state()[0]
	s.gold = 120
	var before := int(s.inventory.get("potion_healing", 0))
	var r := Shop.buy(s, SHOP, "potion_healing")
	ok(r.ok, "bought")
	eq(s.gold, 70, "paid 50")
	eq(int(s.inventory.potion_healing), before + 1, "in inventory")
	eq(int(Shop.stock(s, SHOP).potion_healing), 3, "stock 4 -> 3")
	eq(int(Shop.stock(s, SHOP).silk_rope), -1, "unlimited stays unlimited")
	ok(Shop.buy(s, SHOP, "silk_rope").ok, "unlimited item")
	eq(int(Shop.stock(s, SHOP).silk_rope), -1, "still unlimited")
	s.gold = 10
	var poor := Shop.buy(s, SHOP, "antitoxin")
	ok(not poor.ok and poor.reason == "金币不足", "not enough gold")
	eq(s.gold, 10, "no charge on failure")


func test_sold_out_rows_disappear() -> void:
	var s: GameState = new_state()[0]
	s.gold = 1000
	ok(Shop.buy(s, SHOP, "antitoxin").ok and Shop.buy(s, SHOP, "antitoxin").ok, "two antitoxins")
	var again := Shop.buy(s, SHOP, "antitoxin")
	ok(not again.ok, "third fails: sold out")
	ok(not Shop.buy_rows(s, SHOP).any(func(r): return r.item == "antitoxin"), "sold-out goods leave the list")


func test_item_requires_gate_with_locked_text() -> void:
	var s: GameState = new_state()[0]
	s.gold = 1000
	var row: Dictionary = Shop.buy_rows(s, SHOP).filter(func(r): return r.item == "leafweave_cloak")[0]
	ok(not row.enabled, "cloak locked for strangers")
	ok(str(row.reason).contains("声望"), "locked_text shown: %s" % row.reason)
	ok(not Shop.buy(s, SHOP, "leafweave_cloak").ok, "cannot buy while locked")
	s.reputation["lantern_leaf"] = 20
	ok(Shop.buy(s, SHOP, "leafweave_cloak").ok, "trusted regulars can buy it")


func test_sell_and_buy_back() -> void:
	var s: GameState = new_state()[0]
	s.inventory["hexer_charm"] = 1
	s.gold = 0
	var r := Shop.sell(s, SHOP, "hexer_charm")
	ok(r.ok, "sold")
	eq(s.gold, 40, "half of 80")
	ok(not s.inventory.has("hexer_charm"), "removed from inventory")
	eq(int(Shop.stock(s, SHOP).hexer_charm), 1, "now on the shelf")
	s.gold = 100
	ok(Shop.buy(s, SHOP, "hexer_charm").ok, "bought back")
	eq(s.gold, 20, "at the buy price (80)")
	ok(not Shop.sell(s, SHOP, "nothing_here").ok, "cannot sell what you lack")


func test_unsellable_items_stay_out_of_the_sell_list() -> void:
	var s: GameState = new_state()[0]
	var pack: ContentPack = s.pack
	pack.items["quest_letter"] = {"id": "quest_letter", "name": "信", "value": 30, "sellable": false}
	pack.items["pebble"] = {"id": "pebble", "name": "石子", "value": 0}
	s.inventory["quest_letter"] = 1
	s.inventory["pebble"] = 3
	var ids: Array = Shop.sell_rows(s, SHOP).map(func(r): return r.item)
	ok(not "quest_letter" in ids, "sellable: false hidden")
	ok(not "pebble" in ids, "worthless items hidden")
	ok(not Shop.sell(s, SHOP, "quest_letter").ok, "and refused")
	pack.items.erase("quest_letter")
	pack.items.erase("pebble")


func test_stock_survives_save_and_load() -> void:
	var st: Array = new_state()
	var s: GameState = st[0]
	s.gold = 200
	Shop.buy(s, SHOP, "potion_healing")
	var s2 := GameState.new(s.pack)
	s2.load_save(JSON.parse_string(JSON.stringify(s.to_save())))
	eq(int(Shop.stock(s2, SHOP).potion_healing), 3, "remaining stock restored")
	eq(s2.gold, 150, "gold restored")


func test_reward_bundle_and_level_up() -> void:
	var st: Array = new_state()
	var s: GameState = st[0]
	var d: Dice = st[1]
	s.gold = 0
	var line := Effects.apply(s, {"kind": "reward", "tier": "major", "label": "悬赏", "gold": 120, "xp": 300, "items": {"hexer_charm": 1}}, d)
	ok(line.begins_with("【重赏】悬赏："), "major headline: %s" % line)
	ok(line.contains("金币 +120") and line.contains("经验值 +300") and line.contains("咒术师的护符"), "all parts listed")
	ok(line.contains("升到 2 级"), "level-up announced: %s" % line)
	eq(s.gold, 120, "gold")
	eq(s.xp, 300, "xp")
	eq(s.pc().level, 2, "PC levelled")
	eq(int(s.inventory.hexer_charm), 1, "item")
	eq(int(s.flags._major_rewards), 1, "major rewards counted")
	ok(Effects.apply(s, {"kind": "reward", "gold": 5}, d).begins_with("【奖励】"), "normal tier headline")


func test_xp_effect_reports_level_up() -> void:
	var st: Array = new_state()
	var s: GameState = st[0]
	var hp0 := s.pc().max_hp
	var line := Effects.apply(s, {"kind": "xp", "amount": 900}, st[1])
	ok(line.begins_with("经验值 +900"), "xp line")
	ok(line.contains("升到 3 级") and line.contains("%d →" % hp0), "level and max HP shown: %s" % line)
	eq(Effects.apply(s, {"kind": "xp", "amount": 10}, st[1]), "经验值 +10", "no level-up, no extra text")


func test_class_gated_stock_names_the_class() -> void:
	var s: GameState = new_state()[0]
	var shop: Dictionary = _shop(s).duplicate(true)
	shop.stock.append({"item": "hexer_charm", "requires": [{"kind": "class", "class": "warlock"}]})
	s.pack.shops[SHOP] = shop
	ok(Shop.lock_reason(s, shop, "hexer_charm").begins_with("需要职业："), "class gate explained: %s" % Shop.lock_reason(s, shop, "hexer_charm"))


func test_level_up_line_names_new_class_skills() -> void:
	var st: Array = new_state()
	var s: GameState = st[0]
	ok(ClassSystem.change_class(s, s.pc(), "rogue", "multiclass").ok, "multiclass")
	var line := Effects.apply(s, {"kind": "reward", "xp": 300}, st[1])
	ok(line.contains("习得「%s」" % s.pack.class_skill("rogue_expertise").get("name", "")), "new skill in the log: %s" % line)


func test_shop_node_trade_then_leave() -> void:
	var st: Array = new_state()
	var s: GameState = st[0]
	var runner: SceneRunner = st[2]
	var asked: Array = []
	runner.shop_requested.connect(func(id): asked.append(id))
	runner.start("faelwen_shop")
	var v := runner.view()
	eq(v.choices.map(func(c): return c.text), ["交易", "离开"], "trade + leave")
	eq(v.choices[0].kind, "shop", "trade choice kind")
	runner.choose(0)
	eq(asked, [SHOP], "UI asked to open the shop")
	ok(runner.active and str(runner.node.id) == "faelwen_shop", "still at the counter")
	runner.choose(1)
	ok(not runner.active, "leaving returns to the chapter hub")


func test_validator_checks_shops_and_rewards() -> void:
	var r := PackLoader.load_pack(PLACEHOLDER)
	eq(r.warnings, [], "placeholder has a major reward and valid shops")
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLACEHOLDER + "/manifest.json"))
	var docs: Array = []
	for f in m.content:
		docs.append(JSON.parse_string(FileAccess.get_file_as_string(PLACEHOLDER + "/" + f)))
	m.shops[0].stock.append({"item": "no_such_item"})
	m.shops[0].keeper = "nobody"
	m.shops[0].prefers = "chaotic"
	docs.append({"nodes": [{"id": "bad_shop", "type": "shop", "shop": "missing", "next": ""},
		{"id": "bad_reward", "effects": [{"kind": "reward", "tier": "huge", "items": {"ghost": 1}}], "next": ""}]})
	var bad := PackLoader.from_documents(m, docs)
	var errs := " | ".join(bad.errors)
	for want in ["stock item no_such_item missing", "keeper nobody", "prefers must be", "shop missing missing", "reward item ghost unknown", "tier must be"]:
		ok(errs.contains(want), "error mentions '%s'" % want)
	for n in docs[2].nodes:
		if n.id == "hexer_fight":
			n.on_victory.effects = n.on_victory.effects.filter(func(e): return e.kind != "reward")
	docs.pop_back()
	m.shops[0].stock.pop_back()
	m.shops[0].keeper = "faelwen"
	m.shops[0].prefers = "good"
	var warn := PackLoader.from_documents(m, docs)
	ok(" ".join(warn.warnings).contains("no major reward"), "missing major reward warns")


func test_shop_panel_and_xp_chip_build() -> void:
	var s: GameState = new_state()[0]
	s.gold = 60
	var p := ShopPanel.new()
	p.open(s, SHOP)
	ok(p._title.text.begins_with("菲尔温的柜台"), "title")
	eq(p._mods.text, "价格：标准", "no modifiers")
	ok(p._buy.get_child_count() >= 3, "buy rows")
	p._trade("potion_healing", true)
	eq(s.gold, 10, "bought through the panel")
	ok(p._msg.text.begins_with("买下"), "result shown")
	eq(p._gold.text, "10 金币", "gold label refreshed")
	p.free()
	var chip := UiKit.xp_chip(s.pack, 2, 450)
	ok(chip.tooltip_text.contains("升到 3 级还需 450"), "xp chip tooltip: %s" % chip.tooltip_text)
	chip.free()
