extends SceneTree
## Renders the procedural placeholder of every audio slot in a pack to WAV for previewing:
##   godot --headless --path runtime -s res://tools/render_audio.gd -- --pack=../packs/<id> --out=/tmp/audio [--slot=<id>]
## Slots that already have a usable file are skipped (listen to the file itself).


func _init() -> void:
	var pack := ""
	var out := "user://audio_preview"
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack="):
			pack = a.substr(7)
		elif a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--slot="):
			only = a.substr(7)
	if pack == "":
		print("usage: -- --pack=<pack dir> [--out=<dir>] [--slot=<slot id>]")
		quit(2)
		return
	var r := PackLoader.load_pack(pack)
	if r.pack == null:
		print("pack failed: %s" % "; ".join(r.errors))
		quit(1)
		return
	var audio: AudioResolver = r.pack.audio
	DirAccess.make_dir_recursive_absolute(out)
	var n := 0
	for sid in audio.slots:
		if only != "" and sid != only:
			continue
		var res := audio.resolve(sid)
		if res.source != "placeholder":
			print("skip %s (%s)" % [sid, res.source])
			continue
		var st := audio.stream(sid)
		if st is AudioStreamWAV:
			var path := out.path_join("%s.wav" % sid)
			(st as AudioStreamWAV).save_to_wav(path)
			print("wrote %s  %s" % [path, audio.label(sid)])
			n += 1
	print("rendered %d placeholder(s)" % n)
	quit(0)
