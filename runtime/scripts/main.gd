extends Node
## Boot: load the best available content pack, show the title screen, then run the chapter:
## hub packs: scene/hub destinations -> dialogue / checks / moral die / intimate scenes / combat.
## ADV packs (`manifest.flow: adv`): linear script, no hub roaming; rest gates may open 幕间.
##
## `-- --smoke-test` runs a scripted headless playthrough (CI) and prints "SMOKE OK";
## `-- --campaign-smoke` plays every chained chapter from the booted pack on and prints "CAMPAIGN OK".
## `-- --demo` plays a paced, visible tour of the placeholder chapter for screen captures.

var world: ChapterWorld
var ui: CanvasLayer
var root_ui: Control
## The current scene's node `background` art (scene_bg / cg slot), behind the top bar and dialogue.
var scene_bg: SceneBackdrop
var hud: Hud
var dialogue: DialoguePanel
var combat: CombatPanel
var wiki_panel: WikiPanel
var sheet: SheetPanel
var journal: JournalPanel
var shop_panel: ShopPanel
var inventory_panel: InventoryPanel
var party_panel: PartyPanel
var intermission: IntermissionPanel
var sync_panel: SyncPanel
var settings_panel: SettingsPanel
var save_panel: SavePanel
var creation: CreationPanel
var _campaign: CampaignSmoke
var title: Control
var toast: Label
var _toast_t := 0.0
var _drag_px := 0.0
var _drag_cancelled := false

const LANDSCAPE := Vector2i(1280, 720)
const PORTRAIT := Vector2i(720, 1280)
## Below this logical width panels drop their side margins and stack their columns.
const COMPACT_W := 900.0


func _ready() -> void:
	UiKit.touch = UiKit.touch or UiKit.detect_touch()
	RenderingServer.set_default_clear_color(UiKit.BG)
	world = ChapterWorld.new()
	add_child(world)
	world.hotspot_activated.connect(_on_hotspot)
	ui = CanvasLayer.new()
	add_child(ui)
	root_ui = Control.new()
	root_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.theme = UiKit.make_theme()
	ui.add_child(root_ui)
	scene_bg = SceneBackdrop.new()
	scene_bg.visible = false
	root_ui.add_child(scene_bg)
	intermission = IntermissionPanel.new()
	root_ui.add_child(intermission)
	intermission.leave_requested.connect(_leave_intermission)
	intermission.open_gear.connect(func(): inventory_panel.open(Game.state))
	intermission.open_party.connect(func(): party_panel.open(Game.state))
	intermission.open_sheet.connect(func(): sheet.open(Game.state))
	intermission.open_shop.connect(_on_shop_requested)
	hud = Hud.new()
	root_ui.add_child(hud)
	intermission.top_bar = hud
	dialogue = DialoguePanel.new()
	root_ui.add_child(dialogue)
	combat = CombatPanel.new()
	root_ui.add_child(combat)
	combat.combat_done.connect(_on_combat_done)
	sheet = SheetPanel.new()
	root_ui.add_child(sheet)
	journal = JournalPanel.new()
	root_ui.add_child(journal)
	shop_panel = ShopPanel.new()
	root_ui.add_child(shop_panel)
	shop_panel.closed.connect(_after_overlay)
	inventory_panel = InventoryPanel.new()
	root_ui.add_child(inventory_panel)
	inventory_panel.closed.connect(_after_overlay)
	party_panel = PartyPanel.new()
	root_ui.add_child(party_panel)
	party_panel.closed.connect(_after_overlay)
	wiki_panel = WikiPanel.new()
	root_ui.add_child(wiki_panel)
	sync_panel = SyncPanel.new()
	root_ui.add_child(sync_panel)
	settings_panel = SettingsPanel.new()
	settings_panel.top_bar = hud
	root_ui.add_child(settings_panel)
	save_panel = SavePanel.new()
	root_ui.add_child(save_panel)
	save_panel.loaded.connect(_enter_loaded)
	save_panel.closed.connect(func(): if title != null and title.visible: _show_title())
	creation = CreationPanel.new()
	root_ui.add_child(creation)
	creation.finished.connect(_start_new_game)
	toast = UiKit.label("", 16, UiKit.ACCENT_2)
	toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	toast.offset_top = -40
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root_ui.add_child(toast)
	for p in [hud, dialogue, combat, sheet, journal, wiki_panel, sync_panel, save_panel, settings_panel, creation, shop_panel, inventory_panel, party_panel, intermission]:
		p.visible = false
	for p in _panels() + [journal]:
		p.set_meta("min_top", p.offset_top)
	for p in _panels():
		p.set_meta("side", p.offset_left)
		p.set_meta("bottom", p.offset_bottom)
	for sc in root_ui.find_children("*", "ScrollContainer", true, false):
		UiKit.drag_scroll(sc)
	hud.resized.connect(_clear_hud)
	root_ui.resized.connect(_layout_for_size)
	get_viewport().size_changed.connect(_apply_orientation)
	_apply_orientation()
	_layout_for_size()
	hud.open_sheet.connect(func(): sheet.open(Game.state))
	hud.open_journal.connect(func(): journal.open(Game.state))
	hud.open_levelup.connect(func(): sheet.open(Game.state, "levelup"))
	hud.open_inventory.connect(func(): inventory_panel.open(Game.state))
	hud.open_party.connect(func(): party_panel.open(Game.state))
	hud.open_wiki.connect(func(): wiki_panel.open())
	hud.save_pressed.connect(func(): save_panel.open(SavePanel.Mode.SAVE))
	hud.load_pressed.connect(func(): save_panel.open(SavePanel.Mode.LOAD))
	hud.sync_pressed.connect(func(): sync_panel.open())
	hud.settings_pressed.connect(func(): settings_panel.open())
	sync_panel.closed.connect(func(): if title != null and title.visible: _show_title())
	hud.menu_pressed.connect(_show_title)
	Game.toast.connect(_toast)
	Game.sync.completed.connect(func(op, okk, code, _b): if op != "list": _toast("同步%s：%s（%d）" % [str({"push": "上传", "pull": "下载", "delete": "删除"}.get(op, op)), "成功" if okk else "失败", code]))

	Game.pack_loaded.connect(func(p: ContentPack): AudioBus.bind(p.audio))
	if not Game.boot_pack():
		_show_error()
		return
	await ResPacks.ensure(Game.pack.id)
	if "--smoke-test" in OS.get_cmdline_user_args():
		_smoke_test.call_deferred()
		return
	if "--campaign-smoke" in OS.get_cmdline_user_args():
		_campaign = CampaignSmoke.new(self)
		_campaign.run.call_deferred()
		return
	if Game.prefer_main_campaign():
		await ResPacks.ensure(Game.pack.id)
	_show_title()
	print("startup: title after %d ms" % Time.get_ticks_msec())
	if "--demo" in OS.get_cmdline_user_args():
		_demo.call_deferred()


func _process(delta: float) -> void:
	if _toast_t > 0:
		_toast_t -= delta
		if _toast_t <= 0:
			toast.text = ""
	if Game.pack != null:
		Game.pack.art.pump()
	if scene_bg != null:
		scene_bg.visible = scene_bg.has_backdrop() and (dialogue.visible or combat.visible) and not intermission.visible and (title == null or not title.visible)
		var hub := Game.pack == null or not Game.pack.is_adv()
		world.visible = hub
		world.active = hub and Game.state != null and not dialogue.visible and not combat.visible and not shop_panel.visible and not inventory_panel.visible and not party_panel.visible and not sheet.visible and not journal.visible and not wiki_panel.visible and not sync_panel.visible and not save_panel.visible and not settings_panel.visible and not creation.visible and not intermission.visible and (title == null or not title.visible)
		dialogue.suppressed = intermission.visible
		if intermission.visible:
			dialogue.visible = false
		dialogue.paused = combat.visible or shop_panel.visible or inventory_panel.visible or party_panel.visible or sheet.visible or journal.visible or wiki_panel.visible or sync_panel.visible or save_panel.visible or settings_panel.visible or creation.visible or intermission.visible or (title != null and title.visible)


## Phones and tablets held upright get a portrait base resolution instead of a squeezed
## landscape one. Skipped when embedded in a SubViewport (layout tests drive the size there).
func _apply_orientation() -> void:
	if get_viewport() != get_window():
		return
	var win := get_window()
	var want := PORTRAIT if win.size.y > win.size.x else LANDSCAPE
	if win.content_scale_size != want:
		win.content_scale_size = want


func _panels() -> Array:
	return [combat, sheet, wiki_panel, sync_panel, save_panel, shop_panel, inventory_panel, party_panel]


func is_compact() -> bool:
	return root_ui.size.x < COMPACT_W


func _layout_for_size() -> void:
	var compact := is_compact()
	for p in _panels():
		p.offset_left = 8.0 if compact else float(p.get_meta("side"))
		p.offset_right = -p.offset_left
		p.offset_bottom = -8.0 if compact else float(p.get_meta("bottom"))
	combat.set_compact(compact)
	wiki_panel.set_compact(compact)
	shop_panel.set_compact(compact)
	inventory_panel.set_compact(compact)
	party_panel.set_compact(compact)
	_fit_world()
	if title != null and title.visible and title.get_meta("compact", false) != compact:
		_show_title()


## Fits the hub of destinations below the top bar so every tap target stays on screen.
func _fit_world() -> void:
	var view := root_ui.size
	if view.x <= 0 or world.map_size.x <= 0:
		return
	var top := hud.position.y + hud.size.y if hud.visible and is_compact() else 0.0
	var avail := Vector2(view.x, view.y - top)
	var k := minf(avail.x / world.map_size.x, avail.y / world.map_size.y)
	world.scale = Vector2(k, k)
	world.position = Vector2((view.x - world.map_size.x * k) / 2, top + (avail.y - world.map_size.y * k) / 2)


## Finger drags scroll lists and text; once a drag really scrolls, the button the finger
## started on gets a release far outside itself so it doesn't fire.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_drag_px = 0.0
		_drag_cancelled = false
	elif event is InputEventScreenDrag:
		_drag_px += absf(event.relative.y)
		if UiKit.touch_drag(event.position, event.relative.y) and _drag_px > 12 and not _drag_cancelled:
			_drag_cancelled = true
			var up := InputEventMouseButton.new()
			up.button_index = MOUSE_BUTTON_LEFT
			up.pressed = false
			up.position = Vector2(-10000, -10000)
			up.global_position = up.position
			Input.parse_input_event(up)


## Panels open below the top bar, which grows to two or three rows on narrow screens.
func _clear_hud() -> void:
	var bottom := hud.position.y + hud.size.y + 6
	for p in _panels() + [journal]:
		p.offset_top = maxf(float(p.get_meta("min_top")), bottom)
	intermission.clear_hud()
	if dialogue != null:
		dialogue.hud_floor = bottom
	_fit_world()


func _toast(t: String) -> void:
	toast.text = t
	_toast_t = 3.0


func _show_error() -> void:
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var l := UiKit.label("没有可游玩的内容包。\n\n" + "\n".join(Game.load_errors), 16, UiKit.TEXT, true)
	l.custom_minimum_size.x = 800
	p.add_child(l)
	root_ui.add_child(p)


func _show_title() -> void:
	if title != null:
		title.queue_free()
	for p in [hud, dialogue, combat, sheet, journal, shop_panel, inventory_panel, party_panel, intermission]:
		p.visible = false
	if scene_bg != null:
		scene_bg.clear(false)
	var bg := Control.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	title = bg
	var art := UiKit.ui_texture(Game.pack, "title_screen")
	if art != null:
		var tr := TextureRect.new()
		tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		tr.texture = art
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.add_child(tr)
		var shade := ColorRect.new()
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shade.color = Color(0.07, 0.04, 0.1, 0.35)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.add_child(shade)
	var compact := is_compact()
	bg.set_meta("compact", compact)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	UiKit.drag_scroll(scroll)
	bg.add_child(scroll)
	var center := MarginContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("margin_left", 16 if compact else 80)
	center.add_theme_constant_override("margin_right", 16 if compact else 0)
	center.add_theme_constant_override("margin_top", 16 if compact else 60)
	center.add_theme_constant_override("margin_bottom", 16)
	scroll.add_child(center)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_FILL if compact else Control.SIZE_SHRINK_BEGIN
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.add_theme_stylebox_override("panel", UiKit.style(Color(0.11, 0.07, 0.15, 0.82), 16, Color("#4a3560"), 24))
	center.add_child(card)
	var v := UiKit.vbox(14)
	v.custom_minimum_size.x = 0 if compact else 520
	card.add_child(v)
	v.add_child(UiKit.label("ero-game", 48, UiKit.ACCENT))  # zh-ok: product name
	v.add_child(UiKit.label(Game.pack.title, 24, UiKit.TEXT, true))
	v.add_child(UiKit.label("内容包版本 %s · 数据格式 %s" % [Game.pack.version, Game.pack.schema_version], 13, UiKit.MUTED, true))
	v.add_child(UiKit.label("仅限成人。所有角色均已年满 18 岁。", 14, UiKit.MUTED))
	_add_campaign_switch(v)
	v.add_child(UiKit.button("新游戏", _new_game))
	var latest := SaveManager.latest_slot()
	var cont := UiKit.button("继续（%s）" % Zh.slot(latest) if latest != "" else "继续", func(): if Game.load_game(latest).ok: _enter_loaded())
	cont.disabled = latest == ""
	v.add_child(cont)
	var load_b := UiKit.button("读取存档", func(): save_panel.open(SavePanel.Mode.LOAD))
	load_b.disabled = latest == ""
	v.add_child(load_b)
	v.add_child(UiKit.button("规则百科", func(): wiki_panel.bind(Game.wiki, Game.state); wiki_panel.open()))
	v.add_child(UiKit.button("云同步", func(): sync_panel.open()))
	v.add_child(UiKit.button("设置", func(): settings_panel.open()))
	if Game.state != null:
		v.add_child(UiKit.button("返回游戏", _resume_game))
	root_ui.add_child(bg)
	root_ui.move_child(bg, 0)
	var first := Game.pack.chapter(Game.pack.entry_chapter_id())
	Game.pack.art.prefetch([str(first.get("map", {}).get("background", ""))])
	_prefetch_nodes([str(first.get("entry_node", ""))])
	UiKit.focus_later(v.get_child(4) as Button)
	AudioBus.on_title()


func _add_campaign_switch(v: VBoxContainer) -> void:
	var camps: Array = PackLoader.list_campaigns(Game.pack_path)
	if camps.size() < 2:
		return
	v.add_child(UiKit.label("战役", 14, UiKit.MUTED))
	var start_id := str(PackLoader.manifest_at(Game.start_pack_path).get("id", "")) if Game.start_pack_path != "" else ""
	if start_id == "" and Game.pack != null:
		start_id = Game.pack.id
	for c in camps:
		var path := str(c.path)
		var selected: bool = start_id == str(c.pack_id)
		var label := str(c.title)
		if str(c.role) == "demo" and not label.contains("演示"):
			label += "（演示）"
		if selected:
			label = "当前 · " + label
		var b := UiKit.button(label, func(): _switch_campaign(path))
		b.disabled = selected
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		v.add_child(b)


func _switch_campaign(path: String) -> void:
	if not Game.select_campaign(path):
		_toast("内容包载入失败：%s" % "; ".join(Game.load_errors))
		return
	ResPacks.ensure(Game.pack.id)
	_show_title()


func _resume_game() -> void:
	title.visible = false
	hud.visible = true
	AudioBus.on_map(Game.state.chapter_id)
	if Game.runner.active:
		AudioBus.on_node(Game.runner.view())


## PC death is the only game over. The autosave from before the fatal scene is kept.
func _show_game_over() -> void:
	for p in [hud, dialogue, combat, sheet, journal, intermission]:
		p.visible = false
	var bg := PanelContainer.new()
	bg.name = "GameOver"
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", UiKit.style(UiKit.BG, 0))
	var center := CenterContainer.new()
	bg.add_child(center)
	var v := UiKit.vbox(14)
	v.custom_minimum_size.x = minf(520, root_ui.size.x - 32)
	center.add_child(v)
	var hero := Game.state.pc()
	v.add_child(UiKit.label("游戏结束", 48, UiKit.ACCENT))
	v.add_child(UiKit.label("%s 死去了。" % (hero.name if hero else "你"), 20, UiKit.TEXT, true))
	var buttons: Array[Button] = []
	if FileAccess.file_exists(SaveManager.slot_path(Game.RISK_SLOT)):
		buttons.append(UiKit.button("重试这一幕（危险前自动存档）", func(): bg.queue_free(); if Game.load_game(Game.RISK_SLOT).ok: _enter_loaded()))
	var cont := UiKit.button("读取自动存档", func(): bg.queue_free(); if Game.load_game().ok: _enter_loaded())
	cont.disabled = not FileAccess.file_exists(SaveManager.slot_path(Game.AUTOSAVE_SLOT))
	buttons.append(cont)
	buttons.append(UiKit.button("返回标题", func(): bg.queue_free(); _show_title()))
	for b in buttons:
		v.add_child(b)
	root_ui.add_child(bg)
	UiKit.focus_later(buttons.filter(func(b): return not b.disabled)[0])


func _new_game() -> void:
	if not Game.boot_start_pack():
		_toast("内容包载入失败：%s" % "; ".join(Game.load_errors))
		return
	if Game.pack.locks_pc():
		_start_new_game({})
		return
	creation.open(Game.pack, Game.pack.default_pc_id())


## `choices` from the creation screen; {} keeps the pack's default PC.
func _start_new_game(choices: Dictionary) -> void:
	Game.new_game()
	if not choices.is_empty():
		_apply_creation(choices)
	_enter_chapter()
	var entry := str(Game.pack.chapter(Game.state.chapter_id).get("entry_node", ""))
	if entry != "":
		Game.runner.start(entry)


func _apply_creation(choices: Dictionary) -> void:
	var pid := Game.state.pc_id()
	Game.state.apply_build(CharacterBuilder.build(Game.pack, pid, choices), CharacterBuilder.flags_for(Game.pack, pid, choices))


func _enter_chapter() -> void:
	if title != null:
		title.visible = false
	world.setup(Game.state)
	hud.bind(Game.state)
	hud.visible = true
	_fit_world.call_deferred()
	dialogue.visible = false
	combat.abandon()
	shop_panel.visible = false
	party_panel.visible = false
	intermission.visible = false
	dialogue.suppressed = false
	var cc := root_ui.get_node_or_null("ChapterComplete")  # zh-ok: node name
	if cc != null:
		cc.queue_free()
	dialogue.bind(Game.runner, Game.pack)
	Game.runner.combat_requested.connect(_on_combat_requested)
	Game.runner.node_changed.connect(func(_v): _prefetch_nodes(next_node_ids(Game.runner.node)))
	_prefetch_chapter()
	Game.runner.shop_requested.connect(_on_shop_requested)
	Game.runner.intermission_requested.connect(_on_intermission_requested)
	Game.runner.ended.connect(_on_scene_ended)
	Game.runner.node_changed.connect(AudioBus.on_node)
	Game.runner.node_changed.connect(_show_node_background)
	Game.runner.ended.connect(func(reason):
		if reason != "chapter_end":
			scene_bg.clear())
	world.visible = not Game.pack.is_adv()
	AudioBus.on_map(Game.state.chapter_id)
	wiki_panel.bind(Game.wiki, Game.state)


## A node without its own background keeps the one the scene last showed. ADV crossfades.
func _show_node_background(v: Dictionary) -> void:
	var bg := str(v.get("background", ""))
	if bg != "":
		scene_bg.show_slot(Game.pack, bg)


## After a load: a save taken mid-scene continues on the node it was taken on.
func _enter_loaded() -> void:
	_enter_chapter()
	if Game.state.node_id == "":
		return
	if Intermission.is_open(Game.state):
		var play := Intermission.playing_of(Game.state)
		var host := Intermission.host_of(Game.state)
		var resume_host := host if host != "" else Game.state.node_id
		Game.runner.resume(resume_host)
		_on_intermission_requested(Intermission.resume_of(Game.state))
		if play != "" and Intermission.is_catalog_node(Game.state, play):
			intermission._play({"node": play, "id": ""})
		return
	Game.runner.resume(Game.state.node_id)


## Every node id a node can lead to (choices, check outcomes, branches), at any depth.
static func next_node_ids(v: Variant, out: Array = []) -> Array:
	if v is Dictionary:
		for k in v:
			if k == "next" and v[k] is String and v[k] != "" and not v[k] in out:
				out.append(v[k])
			else:
				next_node_ids(v[k], out)
	elif v is Array:
		for e in v:
			next_node_ids(e, out)
	return out


## Backgrounds and speaker portraits of upcoming nodes load while the player is still reading.
func _prefetch_nodes(node_ids: Array) -> void:
	var pack := Game.pack
	var ids: Array = []
	for nid in node_ids:
		var n := pack.node(str(nid))
		if n.is_empty():
			continue
		ids.append(str(n.get("background", "")))
		var sp := str(n.get("speaker", ""))
		if n.has("portrait"):
			ids.append(str(n.portrait))
		elif sp != "":
			ids.append(pack.character_art_id(sp, "portrait"))
	pack.art.prefetch(ids)


func _prefetch_chapter() -> void:
	var ids: Array = []
	for c in Game.state.party():
		ids.append(Game.pack.character_art_id(c.id, "portrait"))
	Game.pack.art.prefetch(ids)
	_prefetch_nodes(world.visible_hotspots().map(func(h): return str(h.get("node", ""))))


func _on_hotspot(h: Dictionary) -> void:
	Game.runner.start(str(h.node))


func _on_combat_requested(eid: String, _node: Dictionary) -> void:
	dialogue.visible = false
	AudioBus.on_combat(eid)
	combat.start(Game.runner.make_combat(), Game.state)


func _on_shop_requested(shop_id: String) -> void:
	dialogue.visible = false
	shop_panel.open(Game.state, shop_id)


func _on_intermission_requested(_resume: String) -> void:
	dialogue.suppressed = true
	dialogue.visible = false
	intermission.open(Game.state, Game.dice)
	hud.refresh()


func _leave_intermission() -> void:
	intermission.close()
	dialogue.suppressed = false
	if Game.runner != null and Game.runner.active:
		Game.runner.leave_intermission()
	hud.refresh()


func _after_overlay() -> void:
	if intermission.visible:
		dialogue.visible = false
		hud.refresh()
		return
	dialogue.visible = Game.runner != null and Game.runner.active
	hud.refresh()


func _on_combat_done(outcome: String) -> void:
	AudioBus.on_combat_end(outcome)
	Game.runner.resolve_combat(outcome)
	hud.refresh()


func _on_scene_ended(reason: String) -> void:
	dialogue.show_summary_then_hide()
	hud.refresh()
	if reason == "game_over":
		_show_game_over()
		return
	if reason == "adv_break":
		_toast("正剧中断：这一句没有下一句。")
		return
	AudioBus.on_map(Game.state.chapter_id)
	Game.save_game(Game.AUTOSAVE_SLOT)
	if reason == "chapter_end":
		_show_chapter_complete()


## Offers the next chapter when a pack continuing this one is installed.
func _show_chapter_complete() -> void:
	var nexts := Game.next_pack_paths()
	if nexts.is_empty():
		_toast("本章完成！（下一章将在内容包提供后载入）")
		return
	var bg := PanelContainer.new()
	bg.name = "ChapterComplete"
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", UiKit.style(Color(UiKit.BG, 0.92), 0))
	var center := CenterContainer.new()
	bg.add_child(center)
	var v := UiKit.vbox(14)
	v.custom_minimum_size.x = minf(520, root_ui.size.x - 32)
	center.add_child(v)
	v.add_child(UiKit.label("本章完成", 40, UiKit.ACCENT))
	v.add_child(UiKit.label("进度已存入自动存档。接下来会沿用你的旗标、金币、经验、物品、职业技能、同伴和好感。", 16, UiKit.TEXT, true))
	var go: Button = null
	for path in nexts:
		var b := UiKit.button("进入：%s" % str(PackLoader.manifest_at(path).get("title", path.get_file())), func(): bg.queue_free(); _continue_campaign(path))
		v.add_child(b)
		if go == null:
			go = b
	v.add_child(UiKit.button("留在本章据点", func(): bg.queue_free()))
	root_ui.add_child(bg)
	UiKit.focus_later(go)


func _continue_campaign(path: String = "") -> Dictionary:
	var r := Game.continue_campaign(path)
	if not r.ok:
		_toast(r.error)
		return r
	_enter_chapter()
	Game.save_game(Game.AUTOSAVE_SLOT)
	var entry := str(Game.pack.chapter(Game.state.chapter_id).get("entry_node", ""))
	if entry != "":
		Game.runner.start(entry)
	return r


# --- CI smoke test -------------------------------------------------------------

func _smoke_test() -> void:
	print("smoke pack: %s (%s)" % [Game.pack.id, Game.pack_path])
	await _smoke_walk()


# --- demo tour (screen capture) ----------------------------------------------

func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _demo_choose(i: int, pause: float = 2.2) -> void:
	if Game.runner.active and i < Game.runner.view().choices.size():
		Game.runner.choose(i)
	await _wait(pause)


func _demo_fight(turn_pause: float) -> void:
	var n := 0
	while combat.cb != null and combat.cb.outcome == "" and n < 80:
		n += 1
		var cb := combat.cb
		if cb.is_player_turn():
			combat._refresh()
			await _wait(turn_pause)
			var t := combat._target()
			if t != "":
				cb.act_attack(cb.current(), t)
			combat._refresh()
			await _wait(turn_pause)
			cb.end_turn()
		cb.run_until_player()
		combat._refresh()
		await _wait(turn_pause)
	await _wait(1.5)
	if combat.cb != null:
		combat._finish()
	await _wait(2.0)


func _demo() -> void:
	SaveManager.save_dir = "user://demo_saves"
	if Game.pack.id != "placeholder-chapter":
		await _demo_tour()
		return
	await _wait(2.5)
	Game.new_game(7)
	_enter_chapter()
	await _wait(2.5)
	Game.runner.start(str(Game.pack.chapter(Game.state.chapter_id).get("entry_node", "")))
	await _wait(3.0)
	await _demo_choose(0)
	Game.runner.start("lyra_intro")
	await _wait(2.5)
	await _demo_choose(1, 3.0)
	await _demo_choose(0)
	Game.runner.start("mirelle_intro")
	await _wait(2.0)
	await _demo_choose(0)
	while Game.runner.active and Game.runner.view().choices.size() > 0:
		await _demo_choose(0, 1.2)
	Game.state.flags["heard_rumor"] = true
	Game.runner.start("brawl_start")
	await _wait(2.5)
	await _demo_choose(0, 1.0)
	await _demo_fight(0.9)
	for _i in 3:
		if Game.runner.active and Game.runner.view().choices.size() > 0:
			await _demo_choose(0, 3.0)
	Game.state.set_mode("lyra", "attack")
	Game.runner.start("hexer_meet")
	await _wait(3.0)
	await _demo_choose(0, 1.0)
	await _demo_fight(0.9)
	if Game.runner.active:
		await _demo_choose(0, 2.0)
	Game.runner.start("lyra_backroom")
	await _wait(3.5)
	await _demo_choose(Game.runner.view().choices.size() - 1, 3.0)
	sheet.open(Game.state)
	await _wait(3.5)
	sheet.visible = false
	wiki_panel.open("opportunity_attacks")
	await _wait(3.5)
	wiki_panel.open("spell_hold_person")
	await _wait(3.0)
	wiki_panel.visible = false
	await _wait(1.5)
	get_tree().quit(0)


## Pack-agnostic screen-capture tour: title, the entry chapter's opening scenes (rolls preferred,
## the alternate path on intimate beats), one fight, then sheet and rules wiki.
func _demo_tour() -> void:
	await _wait(3.0)
	Game.new_game(11)
	_enter_chapter()
	await _wait(2.0)
	Game.runner.start(str(Game.pack.chapter(Game.state.chapter_id).get("entry_node", "")))
	await _wait(3.0)
	var steps := 0
	var fought := false
	var after_fight := 0
	while steps < 60 and after_fight < 6:
		steps += 1
		if combat.visible:
			await _demo_fight(0.8)
			fought = true
			continue
		if not Game.runner.active:
			if Game.pack.is_adv():
				break
			var spot := _demo_next_hotspot()
			if spot.is_empty():
				break
			Game.runner.start(str(spot.node))
			await _wait(2.5)
			continue
		if intermission.visible:
			_leave_intermission()
			await _wait(1.0)
			continue
		var choices: Array = Game.runner.view().choices
		var pick := -1
		var intimate := str(Game.runner.node.get("type", "")) == "intimate"
		for i in choices.size():
			if not choices[i].enabled or choices[i].kind == "intermission":
				continue
			if intimate and str(choices[i].get("role", "")) == "alternate":
				pick = i
				break
			if pick < 0 or (not intimate and str(choices[i].get("kind", "")) != "" and str(choices[pick].get("kind", "")) == ""):
				pick = i
		if pick < 0:
			break
		await _demo_choose(pick, 3.2 if str(choices[pick].get("kind", "")) != "" else 2.4)
		if fought:
			after_fight += 1
		elif steps == 14:
			var fight := _demo_first_combat()
			for cid in Game.pack.characters:
				if str(Game.pack.characters[cid].get("kind", "")) == "companion" and Game.state.party_ids.size() < 3:
					Effects.apply(Game.state, {"kind": "recruit", "companion": cid}, Game.runner.dice)
			if fight != "":
				Game.runner.start(fight)
				await _wait(1.5)
	if Game.runner.active:
		Game.runner._finish("map")
	dialogue.visible = false
	await _wait(2.5)
	sheet.open(Game.state)
	await _wait(3.5)
	sheet.visible = false
	for t in JournalPanel.TABS:
		journal.open(Game.state, t[0])
		await _wait(2.0)
	journal.visible = false
	wiki_panel.open("ability_checks")
	await _wait(3.5)
	wiki_panel.visible = false
	await _wait(1.0)
	get_tree().quit(0)


func _demo_first_combat() -> String:
	for nid in Game.pack.nodes:
		if str(Game.pack.nodes[nid].get("type", "")) == "combat":
			return str(nid)
	return ""


func _demo_next_hotspot() -> Dictionary:
	for h in Game.pack.chapter(Game.state.chapter_id).get("map", {}).get("hotspots", []):
		if Effects.check_all(Game.state, h.get("requires", [])) and not Game.state.seen_nodes.has(str(h.node)):
			return h
	return {}


## Pack-agnostic smoke, the same for every pack: play the entry chapter through the real UI,
## taking the first enabled choice, returning to hub destinations (unseen first) whenever a scene
## ends with `next: ""`, autoplaying every fight; then sheet / wiki / save / load.
func _smoke_walk() -> void:
	SaveManager.save_dir = "user://smoke_saves"
	Game.new_game(42)
	var err := _smoke_create()
	if err != "":
		print("SMOKE FAILED: " + err)
		get_tree().quit(1)
		return
	_enter_chapter()
	var r := _smoke_play_chapter()
	if r.has("error"):
		print("SMOKE FAILED: " + r.error)
		get_tree().quit(1)
		return
	sheet.open(Game.state)
	sheet.open(Game.state, "class")
	sheet.show_tab("stats")
	for t in JournalPanel.TABS:
		journal.open(Game.state, t[0])
	await get_tree().process_frame
	journal.visible = false
	wiki_panel.open()
	settings_panel.open()
	settings_panel.close()
	var audio_ok := _smoke_audio(r.fights)
	var game_over: bool = r.reason == "game_over"
	var gear := _smoke_gear()
	var worn: Dictionary = Game.state.equipment.duplicate(true)
	var sr := Game.save_game("smoke") if not game_over else {"ok": true}
	var lr := Game.load_game("smoke") if not game_over else {"ok": true}
	if not game_over and Game.state.equipment != worn:
		print("SMOKE FAILED: equipment changed across save/load")  # zh-ok: smoke-test log
		lr.ok = false
	_clear_saves()
	await get_tree().process_frame
	await get_tree().process_frame
	print("smoke walk: nodes:%d/%d fights:%d trades:%d gear:%d steps:%d map:%d backgrounds:%d/%d end:%s save:%s load:%s" % [r.visited, Game.pack.nodes.size(), r.fights, r.trades, gear, r.steps, r.map, r.bg_shown, r.bg_nodes, r.reason, sr.ok, lr.ok])  # zh-ok: smoke-test log
	var bg_ok: bool = r.bg_nodes == 0 or r.bg_shown > 0
	if not bg_ok:
		print("SMOKE FAILED: nodes have background art but none was shown")  # zh-ok: smoke-test log
	var ok: bool = audio_ok and bg_ok and sr.ok and lr.ok and r.visited >= mini(3, Game.pack.nodes.size()) and r.reason in ["chapter_end", "game_over"]
	print("SMOKE OK" if ok else "SMOKE FAILED")
	get_tree().quit(0 if ok else 1)


## Runs the character-creation screen with a non-default origin; returns "" or the error.
func _smoke_create() -> String:
	if Game.pack.locks_pc():
		print("smoke locked PC: %s" % Game.state.pc().name)  # zh-ok: smoke-test log
		return ""
	creation.open(Game.pack, Game.state.pc_id())
	creation.select_origin("tiefling_bloodline")
	for i in CreationPanel.STEPS.size() - 1:
		creation._go_next()
	if creation.step != CreationPanel.STEPS.size() - 1 or creation.step_block() != "":
		return "creation stuck at step %d: %s" % [creation.step, creation.step_block()]  # zh-ok: smoke-test log
	creation.visible = false
	_apply_creation(creation.choices)
	print("smoke creation: %s %s/%s hp:%d ac:%d" % [Game.state.pc().name, Game.state.pc().data.get("ancestry", ""), Game.state.pc().current_class, Game.state.pc().max_hp, Game.state.pc().ac()])  # zh-ok: smoke-test log
	return ""


func _clear_saves() -> void:
	if DirAccess.dir_exists_absolute(SaveManager.save_dir):
		for f in DirAccess.get_files_at(SaveManager.save_dir):
			DirAccess.remove_absolute(SaveManager.save_dir.path_join(f))


## Plays the current chapter from its entry node until it ends (see _smoke_walk).
## Returns {reason, visited, fights, steps, map} or {error}.
func _smoke_play_chapter() -> Dictionary:
	var last := {"reason": ""}
	Game.runner.ended.connect(func(reason): last.reason = reason)
	Game.runner.start(str(Game.pack.chapter(Game.state.chapter_id).get("entry_node", "")))
	var visited := {}
	var fights := 0
	var trades := 0
	var traded_at := {}
	var steps := 0
	var map_visits := 0
	var bg_nodes := 0
	var bg_shown := 0
	while steps < 2000:
		steps += 1
		if not Game.runner.active:
			if last.reason in ["chapter_end", "game_over"]:
				break
			if last.reason == "adv_break" or Game.pack.is_adv():
				return {"error": "ADV chapter left the script at step %d" % steps}  # zh-ok: smoke-test log
			var spot := _smoke_hotspot()
			if spot.is_empty() or map_visits > 200:
				break
			map_visits += 1
			last.reason = ""
			Game.runner.start(str(spot.node))
			continue
		visited[str(Game.runner.node.get("id", ""))] = true
		var bg := str(Game.runner.node.get("background", ""))
		if bg != "" and str(Game.pack.art.resolve(bg).get("path", "")) != "":
			bg_nodes += 1
			if scene_bg.texture != null:
				bg_shown += 1
		if combat.visible:
			fights += 1
			combat.autoplay()
			combat._finish()
			continue
		if shop_panel.visible:
			trades += _smoke_trade()
			shop_panel.close()
		if intermission.visible:
			_leave_intermission()
			continue
		var choices: Array = Game.runner.view().choices
		var traded: bool = traded_at.has(str(Game.runner.node.get("id", "")))
		var pick := -1
		for i in choices.size():
			if choices[i].enabled and choices[i].kind != "intermission" and not (traded and choices[i].kind == "shop"):
				pick = i
				break
		if pick >= 0 and choices[pick].kind == "shop":
			traded_at[str(Game.runner.node.get("id", ""))] = true
		if pick < 0:
			return {"error": "no enabled choice at node %s" % Game.runner.node.get("id", "?")}  # zh-ok: smoke-test log
		Game.runner.choose(pick)
	return {"reason": last.reason, "visited": visited.size(), "fights": fights, "trades": trades, "steps": steps, "map": map_visits, "bg_nodes": bg_nodes, "bg_shown": bg_shown}


## Opens the bag and equips every piece of gear the PC can wear; returns how many were equipped.
func _smoke_gear() -> int:
	inventory_panel.open(Game.state)
	var n := 0
	for iid in Game.state.inventory.keys():
		if Gear.equip_block(Game.state, Game.state.pc_id(), str(iid)) == "":
			inventory_panel._equip(str(iid))
			n += 1
	inventory_panel.close()
	party_panel.open(Game.state)
	party_panel.close()
	return n


## Buys and sells one of whatever the open shop allows; returns the number of trades made.
func _smoke_trade() -> int:
	var n := 0
	for rows_buy in [[Shop.buy_rows(Game.state, shop_panel.shop_id), true], [Shop.sell_rows(Game.state, shop_panel.shop_id), false]]:
		for r in rows_buy[0]:
			if r.enabled:
				shop_panel._trade(str(r.item), rows_buy[1])
				n += 1
				break
	return n


func _smoke_hotspot() -> Dictionary:
	var open: Array = []
	for h in Game.pack.chapter(Game.state.chapter_id).get("map", {}).get("hotspots", []):
		if Effects.check_all(Game.state, h.get("requires", [])):
			if not Game.state.seen_nodes.has(str(h.node)):
				return h
			open.append(h)
	return open[Game.state.seen_nodes.size() % open.size()] if not open.is_empty() else {}


## Packs with audio slots must have started music, and every slot played must resolve to a file
## or a placeholder; a pack that fought must have switched to a combat track.
func _smoke_audio(fights: int) -> bool:
	var a: AudioResolver = Game.pack.audio
	var played: Array = AudioBus.history
	print("smoke audio: %d starts, last music %s, ambience %s" % [played.size(), AudioBus.current.music, AudioBus.current.ambience])  # zh-ok: smoke-test log
	if not a.has_manifest():
		return true
	if played.is_empty():
		print("SMOKE FAILED: pack declares audio but nothing played")
		return false
	for sid in played:
		if a.resolve(str(sid)).source == "":
			print("SMOKE FAILED: audio slot %s resolves nowhere" % sid)
			return false
	if fights > 0 and not played.any(func(sid): return str(AudioResolver.parse_id(str(sid)).get("type", "")) == "combat_bgm"):
		print("SMOKE FAILED: fights happened but no combat_bgm played")
		return false
	return true
