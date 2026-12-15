class_name ShopPanel
extends PanelContainer
## Shop screen for a `shop` node: buy and sell lists with live prices, stock, gold and the
## reputation / alignment price modifiers that apply. Prices and rules live in Shop.

signal closed

var state: GameState
var shop_id := ""
var _title: Label
var _gold: Label
var _mods: Label
var _buy: VBoxContainer
var _sell: VBoxContainer
var _msg: Label
var _cols: BoxContainer


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 60
	offset_top = 72
	offset_right = -60
	offset_bottom = -40
	var v := UiKit.vbox(10)
	add_child(v)
	var top := UiKit.hbox(12)
	_title = UiKit.label("", 24, UiKit.ACCENT, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	var g := UiKit.hbox(4)
	g.add_child(UiKit.label(UiKit.ICON_GLYPHS.gold, 20, UiKit.HEROIC))
	_gold = UiKit.label("", 20, UiKit.HEROIC)
	g.add_child(_gold)
	top.add_child(g)
	top.add_child(UiKit.button("离开", close, 90))
	v.add_child(top)
	_mods = UiKit.label("", 14, UiKit.MUTED, true)
	v.add_child(_mods)
	_cols = BoxContainer.new()
	_cols.add_theme_constant_override("separation", 16)
	_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_cols)
	_buy = _column(_cols, "购买")
	_sell = _column(_cols, "出售")
	_msg = UiKit.label("", 15, UiKit.ACCENT_2, true)
	v.add_child(_msg)


func _column(parent: Container, heading: String) -> VBoxContainer:
	var col := UiKit.vbox(6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(col)
	col.add_child(UiKit.label(heading, 20, UiKit.ACCENT_2))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	UiKit.drag_scroll(scroll)
	var list := UiKit.vbox(8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return list


## Narrow (portrait) screens stack the sell list under the buy list.
func set_compact(on: bool) -> void:
	_cols.vertical = on


func open(p_state: GameState, p_shop_id: String) -> void:
	state = p_state
	shop_id = p_shop_id
	_msg.text = ""
	visible = true
	UiKit.ui_sfx("shop")
	refresh()


func close() -> void:
	visible = false
	closed.emit()


func refresh() -> void:
	var shop := state.pack.shop(shop_id)
	var keeper := str(shop.get("keeper", ""))
	_title.text = str(shop.get("name", "商店")) + ("　·　" + str(state.pack.character(keeper).get("name", "")) if keeper != "" else "")
	_gold.text = "%d 金币" % state.gold
	var f := Shop.factor(state, shop)
	var parts: Array = f.parts.map(func(p): return "%s %s%d%%" % [p.label, "+" if int(p.pct) > 0 else "", int(p.pct)])
	_mods.text = "价格：" + ("标准" if parts.is_empty() else "；".join(parts) + "（合计 ×%.2f）" % float(f.value))
	_fill(_buy, Shop.buy_rows(state, shop_id), true)
	_fill(_sell, Shop.sell_rows(state, shop_id), false)


func _fill(list: VBoxContainer, rows: Array, buying: bool) -> void:
	UiKit.clear(list)
	if rows.is_empty():
		list.add_child(UiKit.label("暂无可买的货物。" if buying else ("你没有能卖给这家店的东西。" if state.pack.shop(shop_id).get("buys", true) else "这家店不收货。"), 15, UiKit.MUTED, true))
		return
	for r in rows:
		list.add_child(_row(r, buying))


func _row(r: Dictionary, buying: bool) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.style(Color("#22182e"), 8, Color("#4a3560") if r.enabled else Color("#3a2f44"), 10))
	var v := UiKit.vbox(4)
	card.add_child(v)
	var h := UiKit.hbox(8)
	v.add_child(h)
	var tex := UiKit.art_icon(state.pack, str(r.item))
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.custom_minimum_size = Vector2(32, 32)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h.add_child(tr)
	var count := int(r.count)
	var qty := ("库存 不限" if count < 0 else "库存 %d" % count) if buying else "持有 %d" % count
	var nm := UiKit.label(str(r.name), 17, UiKit.TEXT, true)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(nm)
	h.add_child(UiKit.label(qty, 13, UiKit.MUTED))
	h.add_child(UiKit.label("%d 金" % int(r.price), 17, UiKit.HEROIC))
	var b := UiKit.button("买" if buying else "卖", func(): _trade(str(r.item), buying), 64)
	b.disabled = not r.enabled
	if not r.enabled:
		b.tooltip_text = str(r.reason)
	h.add_child(b)
	var def := state.pack.item(str(r.item))
	if Gear.is_gear(def) or def.has("tier"):
		v.add_child(UiKit.label(Gear.tag_text(def), 12, UiKit.MUTED, true))
	if Gear.is_gear(def):
		v.add_child(UiKit.label(Gear.mods_text(def), 13, UiKit.ACCENT_2, true))
		if buying:
			var cmp := Gear.compare(state, state.pc_id(), str(r.item))
			var cl := UiKit.label(cmp.text, 13, UiKit.MUTED, true)
			v.add_child(cl)
			card.tooltip_text = "%s\n%s" % [str(r.description), cmp.text]
	elif str(r.description) != "":
		v.add_child(UiKit.label(str(r.description), 13, UiKit.MUTED, true))
	if not r.enabled:
		v.add_child(UiKit.label(str(r.reason), 13, Color("#f09090"), true))
	return card


func _trade(item_id: String, buying: bool) -> void:
	var res := Shop.buy(state, shop_id, item_id) if buying else Shop.sell(state, shop_id, item_id)
	_msg.text = str(res.line) if res.ok else str(res.reason)
	_msg.add_theme_color_override("font_color", UiKit.ACCENT_2 if res.ok else Color("#f09090"))
	if res.ok:
		UiKit.ui_sfx("coin")
	refresh()
