class_name Gear
extends RefCounted
## Equipment, consumables and loot.
##
## Five slots per party member (weapon, armor, shield, two accessories). Equipped items leave the
## shared inventory and live in GameState.equipment {creature id: {slot: item id}}; their `mods`
## become creature modifiers with source "equip", so combat and checks pick them up like any
## other modifier. Items:
##   slot: weapon | armor | shield | accessory, tier: 1..5, mods: [{key, value | mode}],
##   two_handed (no shield), equip_requires (checked against the wearer; also gates `use`),
##   aligned: good | evil (display), on_equip: effects applied the first time the item is worn,
##   use: {action, heal, modifiers} (consumables, in and out of combat).
## The runtime gear catalog (res://data/gear.json) is merged under every pack's items, so gear
## carried between chapters always resolves. Shops with `tier` get catalog stock for that tier.

const SLOTS := ["weapon", "armor", "shield", "accessory_1", "accessory_2"]
const SLOT_KINDS := ["weapon", "armor", "shield", "accessory"]
const SLOT_NAMES := {"weapon": "武器", "armor": "护甲", "shield": "盾牌", "accessory_1": "饰品一", "accessory_2": "饰品二", "accessory": "饰品"}
const MOD_SOURCE := "equip"
const BOUND_FLAG := "_gear_bound"
const MAX_TIER := 5
const CATALOG_PATH := "res://data/gear.json"
const SUMMARY_KEYS := ["ac", "attack", "damage", "initiative", "save.all", "check.all"]

static var _catalog: Array = []


static func catalog() -> Array:
	if _catalog.is_empty():
		var f := FileAccess.open(CATALOG_PATH, FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_catalog = d.get("items", [])
	return _catalog


## Adds catalog items the pack does not define and fills tiered shops' stock.
static func merge_into(pack: ContentPack) -> void:
	for it in catalog():
		if not pack.items.has(str(it.id)):
			pack.items[str(it.id)] = it.duplicate(true)
	for sid in pack.shops:
		var shop: Dictionary = pack.shops[sid]
		if not shop.has("tier"):
			continue
		var listed := {}
		for e in shop.get("stock", []):
			listed[str(e.get("item", ""))] = true
		var stock: Array = shop.get("stock", []).duplicate(true)
		for e in tier_stock(int(shop.tier)):
			if not listed.has(e.item):
				stock.append(e)
		shop["stock"] = stock


## Catalog stock for a shop of `tier`: gear of this tier and the one below (one each),
## consumables up to this tier (three each).
static func tier_stock(tier: int) -> Array:
	var out: Array = []
	for it in catalog():
		var t := int(it.get("tier", 1))
		if it.has("slot") and t <= tier and t >= tier - 1:
			out.append({"item": str(it.id), "count": 1})
	for it in catalog():
		if it.has("use") and not it.has("slot") and int(it.get("tier", 1)) <= tier:
			out.append({"item": str(it.id), "count": 3})
	return out


# --- slots -------------------------------------------------------------------

static func slot_kind(def: Dictionary) -> String:
	return str(def.get("slot", ""))


static func is_gear(def: Dictionary) -> bool:
	return slot_kind(def) in SLOT_KINDS


static func slots_for(def: Dictionary) -> Array:
	var k := slot_kind(def)
	if k == "accessory":
		return ["accessory_1", "accessory_2"]
	return [k] if k in SLOT_KINDS else []


static func equipped(state: GameState, cid: String) -> Dictionary:
	return state.equipment.get(cid, {})


static func item_in(state: GameState, cid: String, slot: String) -> String:
	return str(equipped(state, cid).get(slot, ""))


## Bag count plus copies worn by the party.
static func owned(state: GameState, item_id: String) -> int:
	var n := int(state.inventory.get(item_id, 0))
	for cid in state.equipment:
		for s in state.equipment[cid]:
			if str(state.equipment[cid][s]) == item_id:
				n += 1
	return n


## The slot an item would go into: its own slot, or the first free accessory slot (else the first).
static func target_slot(state: GameState, cid: String, def: Dictionary) -> String:
	var slots := slots_for(def)
	if slots.is_empty():
		return ""
	for s in slots:
		if item_in(state, cid, s) == "":
			return s
	return slots[0]


## Requirements are checked against the wearer: a good-hearted companion refuses cursed gear.
static func requirement_reason(state: GameState, cid: String, def: Dictionary) -> String:
	var reqs: Array = []
	for r in def.get("equip_requires", []):
		var rr: Dictionary = r.duplicate(true)
		if str(rr.get("kind", "")) in ["stat", "class", "track", "learned_skill"] and not rr.has("target"):
			rr.target = cid
		reqs.append(rr)
	if Effects.check_all(state, reqs):
		return ""
	if def.has("locked_text"):
		return str(def.locked_text)
	var why := Effects.class_lock_reason(state, reqs)
	return why if why != "" else "条件未满足"


static func equip_block(state: GameState, cid: String, item_id: String) -> String:
	var def := state.pack.item(item_id)
	if not is_gear(def):
		return "这不是装备"
	if not cid in state.party_ids:
		return "不在队伍中"
	if int(state.inventory.get(item_id, 0)) <= 0:
		return "背包里没有这件东西"
	return requirement_reason(state, cid, def)


static func equip(state: GameState, cid: String, item_id: String, slot: String = "") -> Dictionary:
	var why := equip_block(state, cid, item_id)
	if why != "":
		return {"ok": false, "reason": why}
	var def := state.pack.item(item_id)
	if slot == "" or not slot in slots_for(def):
		slot = target_slot(state, cid, def)
	var c := state.creature(cid)
	var worn: Dictionary = state.equipment.get(cid, {}).duplicate()
	var removed: Array = []
	for s in [slot] + _clashing(state, def, slot, worn):
		if str(worn.get(s, "")) != "":
			removed.append(str(worn[s]))
			_to_bag(state, str(worn[s]))
			worn.erase(s)
	state.inventory[item_id] = int(state.inventory[item_id]) - 1
	if int(state.inventory[item_id]) <= 0:
		state.inventory.erase(item_id)
	worn[slot] = item_id
	state.equipment[cid] = worn
	apply(state, c)
	var line := "%s 装备了%s（%s）" % [c.name, item_name(state, item_id), SLOT_NAMES.get(slot, slot)]
	if not removed.is_empty():
		line += "，换下%s" % "、".join(removed.map(func(i): return item_name(state, i)))
	var lines: Array = [line]
	var bound: Dictionary = state.flags.get(BOUND_FLAG, {})
	if not def.get("on_equip", []).is_empty() and not bound.has(item_id):
		bound[item_id] = true
		state.flags[BOUND_FLAG] = bound
		for l in Effects.apply_all(state, def.on_equip, Dice.new(state.rng_seed)):
			if l != "":
				lines.append(l)
	var text := "；".join(lines)
	state.add_journal(text)
	state.changed.emit()
	return {"ok": true, "line": text}


static func unequip(state: GameState, cid: String, slot: String) -> Dictionary:
	var item_id := item_in(state, cid, slot)
	if item_id == "":
		return {"ok": false, "reason": "这个栏位是空的"}
	var worn: Dictionary = state.equipment.get(cid, {}).duplicate()
	worn.erase(slot)
	state.equipment[cid] = worn
	_to_bag(state, item_id)
	var c := state.creature(cid)
	apply(state, c)
	state.changed.emit()
	return {"ok": true, "line": "%s 卸下了%s" % [c.name, item_name(state, item_id)]}


## Returns everything a leaving companion wears to the shared bag.
static func strip(state: GameState, cid: String) -> void:
	for s in equipped(state, cid):
		_to_bag(state, str(state.equipment[cid][s]))
	state.equipment.erase(cid)
	var c := state.creature(cid)
	if c != null:
		c.remove_modifiers_from(MOD_SOURCE)


static func _clashing(state: GameState, def: Dictionary, slot: String, worn: Dictionary) -> Array:
	if slot == "weapon" and def.get("two_handed", false):
		return ["shield"]
	if slot == "shield" and state.pack.item(str(worn.get("weapon", ""))).get("two_handed", false):
		return ["weapon"]
	return []


static func _to_bag(state: GameState, item_id: String) -> void:
	state.inventory[item_id] = int(state.inventory.get(item_id, 0)) + 1


## Rebuilds a creature's gear modifiers from what it wears.
static func apply(state: GameState, c: Creature) -> void:
	if c == null:
		return
	var want: Array = []
	var worn := equipped(state, c.id)
	for slot in SLOTS:
		var iid := str(worn.get(slot, ""))
		if iid == "":
			continue
		var def := state.pack.item(iid)
		var i := 0
		for m in def.get("mods", []):
			var mod: Dictionary = m.duplicate(true)
			mod.id = "equip:%s:%d" % [slot, i]
			mod.source = MOD_SOURCE
			mod.duration = "permanent"
			mod.label = str(def.get("name", iid))
			want.append(mod)
			i += 1
	# Replace in place (add_modifier keeps an existing id's position) so a save/load round trip
	# leaves the modifier list exactly as it was.
	var ids := want.map(func(m): return m.id)
	c.modifiers = c.modifiers.filter(func(m): return m.get("source", "") != MOD_SOURCE or m.id in ids)
	for mod in want:
		c.add_modifier(mod)


static func reapply_all(state: GameState) -> void:
	for cid in state.equipment.keys():
		if not cid in state.party_ids:
			continue
		apply(state, state.creature(cid))


# --- text ----------------------------------------------------------------------

static func item_name(state: GameState, item_id: String) -> String:
	return str(state.pack.item(item_id).get("name", item_id))


static func mods_text(def: Dictionary) -> String:
	var parts: Array = []
	for m in def.get("mods", []):
		parts.append("%s %s" % [Zh.mod_key(str(m.key)), Zh.mod_amount(m)])
	if def.get("two_handed", false):
		parts.append("双手持握")
	return "，".join(parts)


## "圣化 · 武器 · 二阶"
static func tag_text(def: Dictionary) -> String:
	var parts: Array = []
	match str(def.get("aligned", "")):
		"good": parts.append("圣化")
		"evil": parts.append("血契")
	if is_gear(def):
		parts.append(str(SLOT_NAMES.get(slot_kind(def), "")))
	elif def.has("use"):
		parts.append("消耗品")
	if def.has("tier"):
		parts.append("%s阶" % ["一", "二", "三", "四", "五"][clampi(int(def.tier), 1, MAX_TIER) - 1])
	return " · ".join(parts)


static func _totals(def: Dictionary) -> Dictionary:
	var t := {}
	for m in def.get("mods", []):
		var k := str(m.key)
		if m.has("mode"):
			t[k + "@" + str(m.mode)] = 1
		else:
			t[k] = int(t.get(k, 0)) + int(m.get("value", 0))
	return t


## Compares an item with what `cid` wears in the slot it would take (plus a two-handed clash).
## {current: [item ids], diff: [{label, delta, good}], text}
static func compare(state: GameState, cid: String, item_id: String) -> Dictionary:
	var def := state.pack.item(item_id)
	var slot := target_slot(state, cid, def)
	var worn := equipped(state, cid)
	var current: Array = []
	for s in [slot] + _clashing(state, def, slot, worn):
		if str(worn.get(s, "")) != "":
			current.append(str(worn[s]))
	var old := {}
	for iid in current:
		var t := _totals(state.pack.item(iid))
		for k in t:
			old[k] = int(old.get(k, 0)) + int(t[k])
	var fresh := _totals(def)
	var keys: Array = []
	for k in fresh.keys() + old.keys():
		if not k in keys:
			keys.append(k)
	var diff: Array = []
	for k in keys:
		var d := int(fresh.get(k, 0)) - int(old.get(k, 0))
		if d == 0:
			continue
		if "@" in k:
			var p: PackedStringArray = k.split("@")
			var gained := d > 0
			var bad_mode := p[1] == "dis"
			diff.append({"label": "%s%s%s" % [Zh.mod_key(p[0]), "" if gained else "不再", Zh.mod_amount({"mode": p[1]})], "delta": d, "good": gained != bad_mode})
		else:
			diff.append({"label": "%s %s" % [Zh.mod_key(k), Srd.fmt_mod(d)], "delta": d, "good": d > 0})
	var c := state.creature(cid)
	var who := c.name if c != null else cid
	var head := "%s：替换%s" % [who, "、".join(current.map(func(i): return item_name(state, i)))] if not current.is_empty() else "%s：%s栏空着" % [who, SLOT_NAMES.get(slot, slot)]
	var body := "与当前相同" if diff.is_empty() else "，".join(diff.map(func(x): return x.label))
	return {"slot": slot, "current": current, "diff": diff, "text": "%s → %s" % [head, body]}


## Short party-member summary: "护甲等级 15　攻击检定 +2　伤害 +1".
static func summary(c: Creature) -> String:
	var parts: Array = ["%s %d" % [Zh.mod_key("ac"), c.ac()]]
	for k in SUMMARY_KEYS.slice(1):
		var v := c.modifier_total([k])
		if v != 0:
			parts.append("%s %s" % [Zh.mod_key(k), Srd.fmt_mod(v)])
	return "　".join(parts)


# --- consumables -------------------------------------------------------------------

static func use_block(state: GameState, cid: String, item_id: String) -> String:
	var def := state.pack.item(item_id)
	if not def.has("use"):
		return "不能使用"
	if int(state.inventory.get(item_id, 0)) <= 0:
		return "背包里没有这件东西"
	var c := state.creature(cid)
	if c == null or c.dead:
		return "无法使用"
	var why := requirement_reason(state, cid, def)
	if why != "":
		return why
	var use: Dictionary = def.use
	if use.has("heal") and not use.has("modifiers") and c.hp >= c.max_hp:
		return "%s 没有受伤" % c.name
	return ""


## Out-of-combat use (combat uses Combat.act_item on the same inventory).
static func use_item(state: GameState, cid: String, item_id: String, dice: Dice) -> Dictionary:
	var why := use_block(state, cid, item_id)
	if why != "":
		return {"ok": false, "reason": why}
	var def := state.pack.item(item_id)
	var c := state.creature(cid)
	state.inventory[item_id] = int(state.inventory[item_id]) - 1
	if int(state.inventory[item_id]) <= 0:
		state.inventory.erase(item_id)
	var parts: Array = []
	var use: Dictionary = def.use
	if use.has("heal"):
		parts.append("生命值 +%d" % c.heal(dice.roll(str(use.heal)).total))
	for m in use.get("modifiers", []):
		c.add_modifier(m)
		parts.append("%s %s（%s）" % [Zh.mod_key(str(m.get("key", ""))), Zh.mod_amount(m), Zh.duration(str(m.get("duration", "permanent")))])
	var line := "%s 使用了%s：%s" % [c.name, item_name(state, item_id), "，".join(parts)]
	state.add_journal(line)
	state.changed.emit()
	return {"ok": true, "line": line}


# --- loot -------------------------------------------------------------------------

## Loot effect / encounter `loot`: {tier, rolls, chance, slot, items: [{item, chance, count}]}.
## Each listed item drops on its own chance (percent); each of `rolls` draws one catalog item of
## `tier` (optionally one slot kind) on `chance`. Returns "" when nothing drops.
static func roll_loot(state: GameState, e: Dictionary, dice: Dice) -> String:
	var got := {}
	for entry in e.get("items", []):
		if dice.die(100) <= int(entry.get("chance", 100)):
			var iid := str(entry.item)
			got[iid] = int(got.get(iid, 0)) + int(entry.get("count", 1))
	if e.has("tier"):
		var pool: Array = []
		for it in catalog():
			if it.has("slot") and int(it.get("tier", 1)) == int(e.tier) and (not e.has("slot") or str(it.slot) == str(e.slot)):
				pool.append(str(it.id))
		for i in int(e.get("rolls", 1)):
			if not pool.is_empty() and dice.die(100) <= int(e.get("chance", 100)):
				var iid: String = pool[dice.die(pool.size()) - 1]
				got[iid] = int(got.get(iid, 0)) + 1
	if got.is_empty():
		return ""
	var parts: Array = []
	for iid in got:
		state.inventory[iid] = int(state.inventory.get(iid, 0)) + int(got[iid])
		var def := state.pack.item(iid)
		parts.append("%s ×%d%s" % [item_name(state, iid), int(got[iid]), "（%s）" % tag_text(def) if is_gear(def) else ""])
	return "战利品：" + "，".join(parts)
