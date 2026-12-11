extends SceneTree
## Decodes every selected art file of the given packs with Godot's own image loader, the way
## ArtResolver.texture() does at runtime. Files other tools accept can still fail here (for example
## a JPEG whose first segment after SOI is a COM marker), so CI runs this on every pack.
##
## Usage (from runtime/): godot --headless --path . -s res://tests/art_load.gd -- --pack=<dir> [--pack=<dir> ...]
## Exit code 1 when a file is missing, fails to decode, or its size differs from the slot's `size`.


func _init() -> void:
	var packs: Array[String] = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack="):
			packs.append(a.substr(7))
	if packs.is_empty():
		push_error("art_load: pass at least one --pack=<dir>")
		quit(1)
		return
	var failures: Array[String] = []
	var loaded := 0
	for pack in packs:
		var art_dir := pack.path_join("art")
		if not FileAccess.file_exists(art_dir.path_join("art_slots.json")):
			print("art_load: %s has no art/art_slots.json, skipped" % pack)
			continue
		var manifest = JSON.parse_string(FileAccess.get_file_as_string(art_dir.path_join("art_slots.json")))
		if not manifest is Dictionary:
			failures.append("%s: art/art_slots.json missing or not JSON" % pack)
			continue
		var seen := {}
		for s in manifest.get("slots", []):
			if str(s.get("status", "")) != "selected" or str(s.get("file", "")) == "":
				continue
			var file := str(s.file)
			if seen.has(file):
				continue
			seen[file] = true
			var path := art_dir.path_join(file)
			if not FileAccess.file_exists(path):
				failures.append("%s: %s missing" % [s.id, path])
				continue
			var img := Image.load_from_file(path)
			if img == null or img.is_empty():
				failures.append("%s: Godot cannot decode %s" % [s.id, path])
				continue
			var want = s.get("size", [])
			if want is Array and want.size() == 2 and (img.get_width() != int(want[0]) or img.get_height() != int(want[1])):
				failures.append("%s: %s decodes as %dx%d, slot says %dx%d" % [s.id, path, img.get_width(), img.get_height(), want[0], want[1]])
				continue
			loaded += 1
	for f in failures:
		printerr("art_load: " + f)
	print("art_load: %d file(s) decoded, %d failure(s)" % [loaded, failures.size()])
	quit(1 if failures.size() > 0 else 0)
