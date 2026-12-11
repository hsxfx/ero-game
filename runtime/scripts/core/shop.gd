class_name Shop
extends RefCounted
## Shops declared in the pack's `shops` collection (see packs/schema/README.md#shops).
##
## Buy price = item value (or the stock entry's `price`) × markup × price factor, at least 1.
## Sell price = item value × sell_rate ÷ price factor, rounded down.
## The price factor starts at 1 and moves with the PC's reputation with the shop's `faction`
## (±REP_SWING at ±REP_CAP) and with how the PC's good/evil standing meets the keeper's `prefers`.
## Remaining stock lives in state.flags["_shop_stock"][shop_id][item] (-1 = unlimited), so it
## is saved with the run; items the player sells are added to it and can be bought back.

const STOCK_FLAG := "_shop_stock"
const REP_CAP := 60
const REP_SWING := 0.2
const ALIGN_DISCOUNT := 0.1
const ALIGN_SURCHARGE := 0.25
const FACTOR_MIN := 0.5
const FACTOR_MAX := 2.0
const DEFAULT_SELL_RATE := 0.5


## Price factor and its parts [{label, pct}] (pct > 0 means dearer for the buyer).
static func factor(state: GameState, shop: Dictionary) -> Dictionary:
	var parts: Array = []
	var f := 1.0
	var fac := str(shop.get("faction", ""))
	if fac != "":
		var rep := clampi(int(state.reputation.get(fac, 0)), -REP_CAP, REP_CAP)
		var d := -REP_SWING * rep / float(REP_CAP)
		if absf(d) >= 0.005:
			f += d
			parts.append({"label": "%s声望（%s）" % [str(state.pack.faction(fac).get("name", fac)), Morality.rep_tier(rep)], "pct": roundi(d * 100)})
	var prefers := str(shop.get("prefers", ""))
	var ge := int(state.alignment.get("good_evil", 0))
	var side := "good" if ge >= Morality.ALIGN_THRESHOLD else ("evil" if ge <= -Morality.ALIGN_THRESHOLD else "")
	if prefers in ["good", "evil"] and side != "":
		var keeper := _keeper_name(state, shop)
		if side == prefers:
			f -= ALIGN_DISCOUNT
			parts.append({"label": "%s欣赏你的%s" % [keeper, "善行" if side == "good" else "狠辣"], "pct": -roundi(ALIGN_DISCOUNT * 100)})
		else:
			f += ALIGN_SURCHARGE
			parts.append({"label": "%s提防你的%s" % [keeper, "善名" if side == "good" else "恶名"], "pct": roundi(ALIGN_SURCHARGE * 100)})
	return {"value": clampf(f, FACTOR_MIN, FACTOR_MAX), "parts": parts}


static func _keeper_name(state: GameState, shop: Dictionary) -> String:
	var k := str(shop.get("keeper", ""))
	return str(state.pack.character(k).get("name", "店主")) if k != "" else "店主"


static func _entry(shop: Dictionary, item_id: String) -> Dictionary:
	for e in shop.get("stock", []):
		if str(e.get("item", "")) == item_id:
			return e
	return {}


static func base_value(state: GameState, shop: Dictionary, item_id: String) -> int:
	var e := _entry(shop, item_id)
	return int(e.price) if e.has("price") else int(state.pack.item(item_id).get("value", 0))


static func buy_price(state: GameState, shop: Dictionary, item_id: String) -> int:
	var v := base_value(state, shop, item_id) * float(shop.get("markup", 1.0)) * float(factor(state, shop).value)
	return maxi(roundi(v), 1)


static func sell_price(state: GameState, shop: Dictionary, item_id: String) -> int:
	var v := int(state.pack.item(item_id).get("value", 0))
	return floori(v * float(shop.get("sell_rate", DEFAULT_SELL_RATE)) / float(factor(state, shop).value))


## Remaining stock {item: count}, -1 = unlimited. Created from the pack on first visit.
static func stock(state: GameState, shop_id: String) -> Dictionary:
	var all: Dictionary = state.flags.get(STOCK_FLAG, {})
	if not all.has(shop_id):
		var s := {}
		for e in state.pack.shop(shop_id).get("stock", []):
			s[str(e.item)] = int(e.get("count", -1))
		all[shop_id] = s
		state.flags[STOCK_FLAG] = all
	return all[shop_id]


## Unmet item or stock-entry requirement for buying, or "".
static func lock_reason(state: GameState, shop: Dictionary, item_id: String) -> String:
	for src in [_entry(shop, item_id), state.pack.item(item_id)]:
		var reqs: Array = src.get("requires", [])
		if not Effects.check_all(state, reqs):
			if src.has("locked_text"):
				return str(src.locked_text)
			var why := Effects.class_lock_reason(state, reqs)
			return why if why != "" else "条件未满足"
	return ""


## Rows for the buy list: [{item, name, description, price, count, enabled, reason}].
static func buy_rows(state: GameState, shop_id: String) -> Array:
	var shop := state.pack.shop(shop_id)
	var out: Array = []
	var st := stock(state, shop_id)
	for iid in st:
		var n := int(st[iid])
		if n == 0:
			continue
		var e := _entry(shop, iid)
		if e.get("hidden_if_locked", false) and lock_reason(state, shop, iid) != "":
			continue
		out.append(_row(state, shop, iid, buy_price(state, shop, iid), n, _buy_block(state, shop, iid, n)))
	return out


## Rows for the sell list: inventory items the shop will take.
static func sell_rows(state: GameState, shop_id: String) -> Array:
	var shop := state.pack.shop(shop_id)
	var out: Array = []
	if not shop.get("buys", true):
		return out
	for iid in state.inventory:
		var n := int(state.inventory[iid])
		if n <= 0 or not sellable(state, iid):
			continue
		var p := sell_price(state, shop, iid)
		out.append(_row(state, shop, iid, p, n, "" if p > 0 else "不值钱"))
	return out


static func sellable(state: GameState, item_id: String) -> bool:
	var it := state.pack.item(item_id)
	return not it.is_empty() and it.get("sellable", int(it.get("value", 0)) > 0)


static func _row(state: GameState, _shop: Dictionary, iid: String, price: int, count: int, reason: String) -> Dictionary:
	var it := state.pack.item(iid)
	return {"item": iid, "name": str(it.get("name", iid)), "description": str(it.get("description", "")),
		"price": price, "count": count, "enabled": reason == "", "reason": reason}


static func _buy_block(state: GameState, shop: Dictionary, iid: String, n: int) -> String:
	var r := lock_reason(state, shop, iid)
	if r != "":
		return r
	if n == 0:
		return "已售罄"
	if state.gold < buy_price(state, shop, iid):
		return "金币不足"
	return ""


## Buys one unit. Returns {ok, line} or {ok: false, reason}.
static func buy(state: GameState, shop_id: String, item_id: String) -> Dictionary:
	var shop := state.pack.shop(shop_id)
	var st := stock(state, shop_id)
	if shop.is_empty() or not st.has(item_id):
		return {"ok": false, "reason": "店里没有这件货"}
	var block := _buy_block(state, shop, item_id, int(st[item_id]))
	if block != "":
		return {"ok": false, "reason": block}
	var price := buy_price(state, shop, item_id)
	state.gold -= price
	if int(st[item_id]) > 0:
		st[item_id] = int(st[item_id]) - 1
	state.inventory[item_id] = int(state.inventory.get(item_id, 0)) + 1
	var line := "买下 %s ×1（金币 -%d，余 %d）" % [state.pack.item(item_id).get("name", item_id), price, state.gold]
	state.add_journal(line)
	state.changed.emit()
	return {"ok": true, "line": line, "price": price}


## Sells one unit. Returns {ok, line} or {ok: false, reason}.
static func sell(state: GameState, shop_id: String, item_id: String) -> Dictionary:
	var shop := state.pack.shop(shop_id)
	if shop.is_empty() or not shop.get("buys", true):
		return {"ok": false, "reason": "这家店不收货"}
	if int(state.inventory.get(item_id, 0)) <= 0:
		return {"ok": false, "reason": "你没有这件东西"}
	if not sellable(state, item_id):
		return {"ok": false, "reason": "这件东西卖不得"}
	var price := sell_price(state, shop, item_id)
	if price <= 0:
		return {"ok": false, "reason": "不值钱"}
	state.gold += price
	state.inventory[item_id] = int(state.inventory[item_id]) - 1
	if int(state.inventory[item_id]) <= 0:
		state.inventory.erase(item_id)
	var st := stock(state, shop_id)
	if int(st.get(item_id, 0)) >= 0:
		st[item_id] = int(st.get(item_id, 0)) + 1
	var line := "卖出 %s ×1（金币 +%d，余 %d）" % [state.pack.item(item_id).get("name", item_id), price, state.gold]
	state.add_journal(line)
	state.changed.emit()
	return {"ok": true, "line": line, "price": price}
