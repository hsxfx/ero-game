extends Node
## Boot: load the best available content pack, show the title screen, then run the chapter:
## exploration map -> dialogue / checks / moral die / intimate scenes / combat, all from the pack.
##
## `-- --smoke-test` runs a scripted headless playthrough (CI) and prints "SMOKE OK".
## `-- --demo` plays a paced, visible tour of the placeholder chapter for screen captures.

var world: ChapterWorld
var ui: CanvasLayer
var root_ui: Control
var hud: Hud
var dialogue: DialoguePanel
var combat: CombatPanel
var wiki_panel: WikiPanel
var sheet: SheetPanel
var title: Control
var toast: Label
var _toast_t := 0.0


func _ready() -> void:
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
	hud = Hud.new()
	root_ui.add_child(hud)
	dialogue = DialoguePanel.new()
	root_ui.add_child(dialogue)
	combat = CombatPanel.new()
	root_ui.add_child(combat)
	combat.combat_done.connect(_on_combat_done)
	sheet = SheetPanel.new()
	root_ui.add_child(sheet)
	wiki_panel = WikiPanel.new()
	root_ui.add_child(wiki_panel)
	toast = UiKit.label("", 16, UiKit.ACCENT_2)
	toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	toast.offset_top = -40
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root_ui.add_child(toast)
	for p in [hud, dialogue, combat, sheet, wiki_panel]:
		p.visible = false
	hud.open_sheet.connect(func(): sheet.open(Game.state))
	hud.open_wiki.connect(func(): wiki_panel.open())
	hud.save_pressed.connect(func(): Game.save_game("slot1"))
	hud.load_pressed.connect(func(): if Game.load_game("slot1").ok: _enter_chapter())
	hud.sync_pressed.connect(func(): Game.push_save("slot1"))
	hud.menu_pressed.connect(_show_title)
	Game.toast.connect(_toast)
	Game.sync.completed.connect(func(op, okk, code, _b): _toast("Sync %s: %s (%d)" % [op, "ok" if okk else "failed", code]))

	if not Game.boot_pack():
		_show_error()
		return
	if "--smoke-test" in OS.get_cmdline_user_args():
		_smoke_test.call_deferred()
		return
	_show_title()
	if "--demo" in OS.get_cmdline_user_args():
		_demo.call_deferred()


func _process(delta: float) -> void:
	if _toast_t > 0:
		_toast_t -= delta
		if _toast_t <= 0:
			toast.text = ""
	if world != null:
		world.active = Game.state != null and not dialogue.visible and not combat.visible and not sheet.visible and not wiki_panel.visible and (title == null or not title.visible)


func _toast(t: String) -> void:
	toast.text = t
	_toast_t = 3.0


func _show_error() -> void:
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var l := UiKit.label("No playable content pack.\n\n" + "\n".join(Game.load_errors), 16, UiKit.TEXT, true)
	l.custom_minimum_size.x = 800
	p.add_child(l)
	root_ui.add_child(p)


func _show_title() -> void:
	if title != null:
		title.queue_free()
	for p in [hud, dialogue, combat, sheet]:
		p.visible = false
	var bg := PanelContainer.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", UiKit.style(UiKit.BG, 0, Color.TRANSPARENT, 0))
	title = bg
	var art := UiKit.ui_texture(Game.pack, "title_screen")
	if art != null:
		var tr := TextureRect.new()
		tr.texture = art
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.add_child(tr)
		var shade := ColorRect.new()
		shade.color = Color(0.07, 0.04, 0.1, 0.35)
		bg.add_child(shade)
	var center := MarginContainer.new()
	center.add_theme_constant_override("margin_left", 80)
	center.add_theme_constant_override("margin_top", 60)
	bg.add_child(center)
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	card.add_theme_stylebox_override("panel", UiKit.style(Color(0.11, 0.07, 0.15, 0.82), 16, Color("#4a3560"), 24))
	center.add_child(card)
	var v := UiKit.vbox(14)
	v.custom_minimum_size.x = 520
	card.add_child(v)
	v.add_child(UiKit.label("ero-game", 48, UiKit.ACCENT))
	v.add_child(UiKit.label(Game.pack.title, 24, UiKit.TEXT, true))
	v.add_child(UiKit.label("Pack %s v%s · schema %s\n%s" % [Game.pack.id, Game.pack.version, Game.pack.schema_version, Game.pack_path], 13, UiKit.MUTED, true))
	v.add_child(UiKit.label("Adults only. All characters are 18+.", 14, UiKit.MUTED))
	v.add_child(UiKit.button("New Game", _new_game))
	var cont := UiKit.button("Continue (autosave)", func(): if Game.load_game().ok: _enter_chapter())
	cont.disabled = not FileAccess.file_exists(SaveManager.slot_path(Game.AUTOSAVE_SLOT))
	v.add_child(cont)
	var load1 := UiKit.button("Load slot 1", func(): if Game.load_game("slot1").ok: _enter_chapter())
	load1.disabled = not FileAccess.file_exists(SaveManager.slot_path("slot1"))
	v.add_child(load1)
	v.add_child(UiKit.button("Rules Reference (SRD 5.1)", func(): wiki_panel.bind(Game.wiki, Game.state); wiki_panel.open()))
	if Game.state != null:
		v.add_child(UiKit.button("Back to game", func(): title.visible = false; hud.visible = true))
	root_ui.add_child(bg)
	root_ui.move_child(bg, 0)
	UiKit.focus_later(v.get_child(4) as Button)


## PC death is the only game over. The autosave from before the fatal scene is kept.
func _show_game_over() -> void:
	for p in [hud, dialogue, combat, sheet]:
		p.visible = false
	var bg := PanelContainer.new()
	bg.name = "GameOver"
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.add_theme_stylebox_override("panel", UiKit.style(UiKit.BG, 0))
	var center := CenterContainer.new()
	bg.add_child(center)
	var v := UiKit.vbox(14)
	v.custom_minimum_size.x = 520
	center.add_child(v)
	var hero := Game.state.pc()
	v.add_child(UiKit.label("Game Over", 48, UiKit.ACCENT))
	v.add_child(UiKit.label("%s has died." % (hero.name if hero else "You"), 20, UiKit.TEXT, true))
	var cont := UiKit.button("Load autosave", func(): bg.queue_free(); if Game.load_game().ok: _enter_chapter())
	cont.disabled = not FileAccess.file_exists(SaveManager.slot_path(Game.AUTOSAVE_SLOT))
	v.add_child(cont)
	v.add_child(UiKit.button("Title screen", func(): bg.queue_free(); _show_title()))
	root_ui.add_child(bg)
	UiKit.focus_later(cont if not cont.disabled else v.get_child(3) as Button)


func _new_game() -> void:
	Game.new_game()
	_enter_chapter()
	var entry := str(Game.pack.chapter(Game.state.chapter_id).get("entry_node", ""))
	if entry != "":
		Game.runner.start(entry)


func _enter_chapter() -> void:
	if title != null:
		title.visible = false
	world.setup(Game.state)
	hud.bind(Game.state)
	hud.visible = true
	dialogue.visible = false
	dialogue.bind(Game.runner, Game.pack)
	Game.runner.combat_requested.connect(_on_combat_requested)
	Game.runner.ended.connect(_on_scene_ended)
	wiki_panel.bind(Game.wiki, Game.state)


func _on_hotspot(h: Dictionary) -> void:
	Game.runner.start(str(h.node))


func _on_combat_requested(_eid: String, _node: Dictionary) -> void:
	dialogue.visible = false
	combat.start(Game.runner.make_combat(), Game.state)


func _on_combat_done(outcome: String) -> void:
	Game.runner.resolve_combat(outcome)
	hud.refresh()


func _on_scene_ended(reason: String) -> void:
	dialogue.show_summary_then_hide()
	hud.refresh()
	if reason == "game_over":
		_show_game_over()
		return
	Game.save_game(Game.AUTOSAVE_SLOT)
	if reason == "chapter_end":
		_toast("Chapter complete! (next chapter loads from the pack when available)")


# --- CI smoke test -------------------------------------------------------------

func _smoke_test() -> void:
	print("smoke pack: %s (%s)" % [Game.pack.id, Game.pack_path])
	if Game.pack.id != "placeholder-chapter":
		await _smoke_walk()
		return
	var steps: Array[String] = []
	SaveManager.save_dir = "user://smoke_saves"
	Game.new_game(42)
	_enter_chapter()
	Game.runner.start(str(Game.pack.chapter(Game.state.chapter_id).get("entry_node", "")))
	steps.append("intro:" + str(dialogue.visible))
	Game.runner.choose(0)
	Game.runner.start("lyra_intro")
	Game.runner.choose(0)
	Game.runner.choose(0)
	steps.append("party:%d" % Game.state.party_ids.size())
	Game.state.set_mode("lyra", "defend")
	Game.runner.start("brawl_start")
	Game.runner.choose(0)
	steps.append("combat:" + str(combat.visible))
	if not combat.visible:
		print("SMOKE FAILED: brawl did not start a fight")
		get_tree().quit(1)
		return
	combat.autoplay()
	combat._finish()
	steps.append("after:" + Game.runner.node.get("id", "map"))
	while Game.runner.active and Game.runner.view().choices.size() > 0:
		Game.runner.choose(0)
	Game.state.flags["brawl_done"] = true
	Game.runner.start("lyra_backroom")
	if Game.runner.active:
		Game.runner.choose(0)
	steps.append("charm:%d" % Game.state.pc().charm)
	sheet.open(Game.state)
	wiki_panel.open("house_moral_die")
	steps.append("wiki:%d" % Game.state.used_rules.size())
	var sr := Game.save_game("smoke")
	var lr := Game.load_game("smoke")
	steps.append("save:%s load:%s" % [sr.ok, lr.ok])
	for f in DirAccess.get_files_at(SaveManager.save_dir):
		DirAccess.remove_absolute(SaveManager.save_dir.path_join(f))
	await get_tree().process_frame
	await get_tree().process_frame
	print("smoke steps: ", ", ".join(steps))
	var ok: bool = sr.ok and lr.ok and Game.state.party_ids.size() >= 2 and Game.state.used_rules.size() > 5
	print("SMOKE OK" if ok else "SMOKE FAILED")
	get_tree().quit(0 if ok else 1)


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
			var foes := cb.opponents_of(cb.pc())
			if not foes.is_empty():
				cb.act_attack(cb.current(), foes[0].id)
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
			var spot := _demo_next_hotspot()
			if spot.is_empty():
				break
			Game.runner.start(str(spot.node))
			await _wait(2.5)
			continue
		var choices: Array = Game.runner.view().choices
		var pick := -1
		var intimate := str(Game.runner.node.get("type", "")) == "intimate"
		for i in choices.size():
			if not choices[i].enabled:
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


## Pack-agnostic smoke: walk the entry chapter taking the first enabled choice, autoplay
## every fight through the real UI, then sheet / wiki / save / load.
func _smoke_walk() -> void:
	SaveManager.save_dir = "user://smoke_saves"
	Game.new_game(42)
	_enter_chapter()
	Game.runner.start(str(Game.pack.chapter(Game.state.chapter_id).get("entry_node", "")))
	var visited := {}
	var fights := 0
	var steps := 0
	while Game.runner.active and steps < 400:
		steps += 1
		visited[str(Game.runner.node.get("id", ""))] = true
		if combat.visible:
			fights += 1
			combat.autoplay()
			combat._finish()
			continue
		var choices: Array = Game.runner.view().choices
		var pick := -1
		for i in choices.size():
			if choices[i].enabled:
				pick = i
				break
		if pick < 0:
			print("SMOKE FAILED: no enabled choice at node %s" % Game.runner.node.get("id", "?"))
			get_tree().quit(1)
			return
		Game.runner.choose(pick)
	sheet.open(Game.state)
	wiki_panel.open()
	var sr := Game.save_game("smoke")
	var lr := Game.load_game("smoke")
	for f in DirAccess.get_files_at(SaveManager.save_dir):
		DirAccess.remove_absolute(SaveManager.save_dir.path_join(f))
	await get_tree().process_frame
	await get_tree().process_frame
	print("smoke walk: nodes:%d fights:%d steps:%d ended:%s save:%s load:%s" % [visited.size(), fights, steps, not Game.runner.active, sr.ok, lr.ok])
	var ok: bool = sr.ok and lr.ok and visited.size() >= 3 and not Game.runner.active
	print("SMOKE OK" if ok else "SMOKE FAILED")
	get_tree().quit(0 if ok else 1)
