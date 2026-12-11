extends SceneTree
## Responsive layout check for the top bar (Hud): renders it in a SubViewport at several widths
## with 0..3 companions and fails when a control leaves the screen, two buttons overlap, or the
## bar grows taller than a third of a landscape phone screen.
##
## Usage (from runtime/): godot --headless --path . -s res://tests/layout_check.gd -- [--pack=<dir>]

const WIDTHS := [1600, 1280, 1024, 900, 800, 720, 600, 480, 360]
const MAX_HEIGHT := 240.0

var problems: Array[String] = []
var checked := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	# Headless reports a tiny window, and canvas_items stretch then oversamples fonts to ~2x their real metrics.
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var pack_path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack="):
			pack_path = a.substr(7)
	var r := PackLoader.load_pack(pack_path) if pack_path != "" else PackLoader.load_first_available()
	var pack: ContentPack = r.pack
	var companions: Array = pack.characters.keys().filter(func(id): return str(pack.characters[id].get("kind", "")) == "companion")
	print("pack %s, %d companions available" % [pack.id, companions.size()])
	for n in range(0, mini(companions.size(), 3) + 1):
		for w in WIDTHS:
			await _check(pack, companions.slice(0, n), w)
	if checked == 0:
		problems.append("no layouts checked")
	for p in problems:
		print("  PROBLEM ", p)
	print("RESULT ", "OK" if problems.is_empty() else "FAIL")
	quit(0 if problems.is_empty() else 1)


func _check(pack: ContentPack, party: Array, width: int) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(width, 720)
	vp.disable_3d = true
	root.add_child(vp)
	var ui := Control.new()
	ui.size = Vector2(width, 720)
	ui.theme = UiKit.make_theme()
	vp.add_child(ui)
	var s := GameState.new(pack)
	s.new_game()
	for cid in party:
		s.recruit(cid)
	s.gold = 12345
	var hud := Hud.new()
	ui.add_child(hud)
	hud.bind(s)
	for i in 4:
		await process_frame
	var tag := "w=%d party=%d" % [width, party.size()]
	var rects: Array = []
	for c in _controls(hud):
		var rc: Rect2 = c.get_global_rect()
		if rc.position.x < -0.5 or rc.end.x > width + 0.5:
			problems.append("%s: %s '%s' off screen x=[%.0f, %.0f]" % [tag, c.get_class(), _text(c), rc.position.x, rc.end.x])
		if c is BaseButton:
			for o in rects:
				if rc.grow(-1).intersects(o[0].grow(-1)):
					problems.append("%s: '%s' overlaps '%s'" % [tag, _text(c), o[1]])
			rects.append([rc, _text(c)])
	if hud.size.y > MAX_HEIGHT:
		problems.append("%s: bar is %.0f px tall" % [tag, hud.size.y])
	if OS.has_environment("LAYOUT_DUMP") and width == int(OS.get_environment("LAYOUT_DUMP")):
		_dump(hud, 0)
	checked += 1
	print("  %-18s layout=%-6s height=%3.0f buttons=%d" % [tag, Hud.Layout.keys()[hud.layout], hud.size.y, rects.size()])
	vp.queue_free()
	await process_frame


func _controls(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		if c is Control and (c as Control).is_visible_in_tree():
			if c is BaseButton or c is Label:
				out.append(c)
			out.append_array(_controls(c))
	return out


func _text(c: Control) -> String:
	if c is Button:
		return (c as Button).text
	if c is Label:
		return (c as Label).text
	return c.name


func _dump(n: Node, depth: int) -> void:
	if n is Control and (n as Control).visible:
		var c := n as Control
		print("%s%s %s size=%s min=%s %s" % ["  ".repeat(depth), c.get_class(), c.name, c.size, c.get_combined_minimum_size(), _text(c)])
		for ch in n.get_children():
			_dump(ch, depth + 1)
