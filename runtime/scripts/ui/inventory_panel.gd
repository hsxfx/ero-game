class_name InventoryPanel
extends PanelContainer
## 背包与装备: pick a party member, see and change their five equipment slots, and use or equip
## items from the shared bag. Every equipment row shows how it compares with what the member
## wears now (inline, so it works on touch screens, and as a tooltip). Rules live in Gear.

signal closed

const GOOD := Color("#8fd694")
const BAD := Color("#f09090")

var state: GameState
var member := ""
var _title: Label
var _gold: Label
var _members: HBoxContainer
var _summary: Label
var _slots: VBoxContainer
var _bag: VBoxContainer
var _msg: Label
var _cols: BoxContainer
var _dice := Dice.new()


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 60
	offset_top = 72
	offset_right = -60
	offset_bottom = -40
	var v := UiKit.vbox(10)
	add_child(v)
	var top := UiKit.hbox(12)
	_title = UiKit.label("背包与装备", 24, UiKit.ACCENT)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	var g := UiKit.hbox(4)
	g.add_child(UiKit.label(UiKit.ICON_GLYPHS.gold, 20, UiKit.HEROIC))
	_gold = UiKit.label("", 20, UiKit.HEROIC)
	g.add_child(_gold)
	top.add_child(g)
	top.add_child(UiKit.button("关闭", close, 90))
	v.add_child(top)
	_members = UiKit.hbox(6)
	v.add_child(_members)
	_summary = UiKit.label("", 14, UiKit.MUTED, true)
	v.add_child(_summary)
	_cols = BoxContainer.new()
	_cols.add_theme_constant_override("separation", 16)
	_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_cols)
	_slots = _column(_cols, "装备栏", 0.8)
	_bag = _column(_cols, "背包", 1.2)
	_msg = UiKit.label("", 15, UiKit.ACCENT_2, true)
	v.add_child(_msg)


func _column(parent: Container, heading: String, ratio: float) -> VBoxContainer:
	var col := UiKit.vbox(6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.size_flags_stretch_ratio = ratio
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


## Narrow (portrait) screens stack the bag under the slots.
func set_compact(on: bool) -> void:
	_cols.vertical = on
	# Stacked, the five slots take their natural height and the bag scrolls in the rest.
	var scroll := _slots.get_parent() as ScrollContainer
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED if on else ScrollContainer.SCROLL_MODE_AUTO
	scroll.get_parent().size_flags_vertical = Control.SIZE_FILL if on else Control.SIZE_EXPAND_FILL


func open(p_state: GameState, cid: String = "") -> void:
	state = p_state
	if cid != "" and cid in state.party_ids:
		member = cid
	elif not member in state.party_ids:
		member = state.pc_id()
	_msg.text = ""
	visible = true
	refresh()


func close() -> void:
	visible = false
	closed.emit()


func select(cid: String) -> void:
	member = cid
	refresh()


func refresh() -> void:
	if state == null:
		return
	_gold.text = "%d 金币" % state.gold
	UiKit.clear(_members)
	for c in state.party():
		var b := UiKit.button(c.name.split(" ")[0], select.bind(c.id), 72)
		b.toggle_mode = true
		b.button_pressed = c.id == member
		_members.add_child(b)
	var c := state.creature(member)
	_summary.text = "%s　%s" % [c.name, Gear.summary(c)]
	_fill_slots(c)
	_fill_bag()


func _card(enabled: bool = true) -> Array:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.style(Color("#22182e"), 8, Color("#4a3560") if enabled else Color("#3a2f44"), 10))
	var v := UiKit.vbox(4)
	card.add_child(v)
	return [card, v]


func _fill_slots(c: Creature) -> void:
	UiKit.clear(_slots)
	for slot in Gear.SLOTS:
		var iid := Gear.item_in(state, c.id, slot)
		var parts := _card(iid != "")
		var v: VBoxContainer = parts[1]
		var h := UiKit.hbox(8)
		v.add_child(h)
		h.add_child(UiKit.label(str(Gear.SLOT_NAMES[slot]), 13, UiKit.MUTED))
		var nm := UiKit.label(Gear.item_name(state, iid) if iid != "" else "（空）", 17, UiKit.TEXT if iid != "" else UiKit.MUTED)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(nm)
		if iid != "":
			h.add_child(UiKit.button("卸下", _unequip.bind(slot), 64))
			var def := state.pack.item(iid)
			v.add_child(UiKit.label(Gear.mods_text(def), 13, UiKit.ACCENT_2, true))
			card_tooltip(parts[0], def)
		_slots.add_child(parts[0])


func card_tooltip(card: Control, def: Dictionary) -> void:
	card.tooltip_text = "%s\n%s" % [Gear.tag_text(def), str(def.get("description", ""))]


## Bag order: equipment, then consumables, then everything else.
func _bag_order() -> Array:
	var ids: Array = state.inventory.keys().filter(func(i): return int(state.inventory[i]) > 0)
	var rank := func(i):
		var d := state.pack.item(str(i))
		return 0 if Gear.is_gear(d) else (1 if d.has("use") else 2)
	ids.sort_custom(func(a, b): return [rank.call(a), int(state.pack.item(str(a)).get("tier", 0)), str(a)] < [rank.call(b), int(state.pack.item(str(b)).get("tier", 0)), str(b)])
	return ids


func _fill_bag() -> void:
	UiKit.clear(_bag)
	var ids := _bag_order()
	if ids.is_empty():
		_bag.add_child(UiKit.label("背包是空的。", 15, UiKit.MUTED, true))
		return
	for iid in ids:
		_bag.add_child(_bag_row(str(iid)))


func _bag_row(iid: String) -> Control:
	var def := state.pack.item(iid)
	var gear := Gear.is_gear(def)
	var usable := def.has("use")
	var block := Gear.equip_block(state, member, iid) if gear else (Gear.use_block(state, member, iid) if usable else "")
	var parts := _card(block == "" or not (gear or usable))
	var v: VBoxContainer = parts[1]
	var h := UiKit.hbox(8)
	v.add_child(h)
	var tex := UiKit.art_icon(state.pack, iid)
	if tex != null:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.custom_minimum_size = Vector2(32, 32)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		h.add_child(tr)
	var aligned := str(def.get("aligned", ""))
	var nm := UiKit.label(str(def.get("name", iid)), 17, GOOD if aligned == "good" else (BAD if aligned == "evil" else UiKit.TEXT))
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(nm)
	h.add_child(UiKit.label("×%d" % int(state.inventory[iid]), 13, UiKit.MUTED))
	if gear:
		var b := UiKit.button("装备", _equip.bind(iid), 64)
		b.disabled = block != ""
		h.add_child(b)
	elif usable:
		var b := UiKit.button("使用", _use.bind(iid), 64)
		b.disabled = block != ""
		h.add_child(b)
	var tag := Gear.tag_text(def)
	if tag != "":
		v.add_child(UiKit.label(tag, 12, UiKit.MUTED))
	if gear:
		v.add_child(UiKit.label(Gear.mods_text(def), 13, UiKit.ACCENT_2, true))
		var cmp := Gear.compare(state, member, iid)
		var line := UiKit.label(cmp.text, 13, _cmp_color(cmp.diff), true)
		v.add_child(line)
		parts[0].tooltip_text = "%s\n%s\n%s" % [str(def.get("description", "")), Gear.mods_text(def), cmp.text]
	else:
		var desc := str(def.get("description", ""))
		if desc != "":
			v.add_child(UiKit.label(desc, 13, UiKit.MUTED, true))
		card_tooltip(parts[0], def)
	if block != "" and (gear or usable):
		v.add_child(UiKit.label(block, 13, BAD, true))
	return parts[0]


func _cmp_color(diff: Array) -> Color:
	var score := 0
	for d in diff:
		score += 1 if d.good else -1
	return GOOD if score > 0 else (BAD if score < 0 else UiKit.MUTED)


func _show(res: Dictionary) -> void:
	_msg.text = str(res.line) if res.ok else str(res.reason)
	_msg.add_theme_color_override("font_color", UiKit.ACCENT_2 if res.ok else BAD)
	refresh()


func _equip(iid: String) -> void:
	_show(Gear.equip(state, member, iid))


func _unequip(slot: String) -> void:
	_show(Gear.unequip(state, member, slot))


func _use(iid: String) -> void:
	_show(Gear.use_item(state, member, iid, _dice))
