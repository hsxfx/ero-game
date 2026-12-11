extends SceneTree
## Resolves and loads every selected art slot of every bundled pack inside an exported build.
## Exports drop the source images (only `<file>.import` remaps and `.godot/imported/*.ctex` ship),
## so checks that pass on loose files in ../packs can still leave an export with no art.
##
## Usage:
##   godot --headless --main-pack build/windows/ero-game.exe -s tools/runtime-check/export_art.gd
##   godot --headless --path <apk assets/ dir> -s tools/runtime-check/export_art.gd
##   godot --headless --main-pack build/web/index.pck -s tools/runtime-check/export_art.gd -- --respacks=build/web
## The web base pck carries no pack media: `--respacks=<web dir>` mounts every pack listed in
## res://respacks.json first, as scripts/pack/res_packs.gd does in the browser.
## Exit code 1 when any selected slot falls back to a placeholder or its texture fails to load.


func _init() -> void:
	var failures: Array[String] = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--respacks="):
			var web_dir := a.substr(11)
			var index = JSON.parse_string(FileAccess.get_file_as_string("res://respacks.json"))
			if not index is Dictionary:
				print("EXPORT ART FAILED: --respacks given but res://respacks.json is missing")
				quit(1)
				return
			for id in index.get("packs", {}):
				var f := web_dir.path_join(str(index.packs[id].file))
				if not ProjectSettings.load_resource_pack(f, false):
					failures.append("%s: resource pack %s failed to mount" % [id, f])
	var packs := 0
	var loaded := 0
	for id in DirAccess.get_directories_at("res://packs"):
		var dir := "res://packs".path_join(id)
		if not FileAccess.file_exists(dir.path_join("art/art_slots.json")):
			continue
		var art := ArtResolver.load_dir(dir)
		packs += 1
		for sid in art.slots:
			var s: Dictionary = art.slots[sid]
			if str(s.get("status", "")) != "selected" or str(s.get("file", "")) == "":
				continue
			var r := art.resolve(sid)
			if r.fallback == "placeholder":
				failures.append("%s %s: resolves to placeholder (%s)" % [id, sid, s.file])
			elif art.texture(sid) == null:
				failures.append("%s %s: texture failed to load (%s)" % [id, sid, r.path])
			else:
				loaded += 1
	for f in failures.slice(0, 40):
		printerr("export_art: " + f)
	if packs == 0 or loaded == 0 or not failures.is_empty():
		print("EXPORT ART FAILED: %d packs, %d slots loaded, %d failures" % [packs, loaded, failures.size()])
		quit(1)
		return
	print("EXPORT ART OK: %d packs, %d slots loaded" % [packs, loaded])
	quit(0)
