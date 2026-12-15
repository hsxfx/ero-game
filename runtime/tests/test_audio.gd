extends "res://tests/test_base.gd"


func _packs_dir() -> String:
	return ProjectSettings.globalize_path("res://").path_join("../packs")


func _load(pack_id: String) -> ContentPack:
	var r := PackLoader.load_pack(_packs_dir().path_join(pack_id))
	if r.pack == null:
		fail("%s failed: %s" % [pack_id, str(r.errors)])
	return r.pack


func _audio_warnings(pack_id: String) -> Array:
	var r := PackLoader.load_pack(_packs_dir().path_join(pack_id))
	return r.warnings.filter(func(w): return str(w).begins_with("audio_slots.json"))


func test_packs_declare_audio_cleanly() -> void:
	for pid in ["ch01_elven_border_tavern", "ch02_ashen_ford", "ch03_saltmist_harbor", "ch04_sunken_bell", "ch05_falcon_city"]:
		var p := _load(pid)
		if p == null:
			continue
		ok(p.audio.has_manifest(), "%s has audio_slots.json" % pid)
		eq(p.audio.errors, [], "%s audio errors" % pid)
		eq(_audio_warnings(pid), [], "%s audio warnings" % pid)


func test_ch01_tavern_combat_map_hooks() -> void:
	var a := _load("ch01_elven_border_tavern").audio
	eq(a.title_music(), "silverbranch_tavern.scene_bgm.night", "title")
	eq(a.map_music("ch01"), "silverbranch_tavern.scene_bgm.night", "ch01 map")
	eq(a.node_music("s02_common_room__x", "tavern_interior.scene_bg"), "silverbranch_tavern.scene_bgm", "tavern by day")
	eq(a.node_music("s04_evening__x", "tavern_interior.scene_bg.night"), "silverbranch_tavern.scene_bgm.night", "longest background prefix wins")
	eq(a.node_music("s06_cellar_fight__x", "tavern_cellar.scene_bg"), "tavern_cellar.scene_bgm", "cellar")
	eq(a.node_music("x", "arrival.cg"), "", "unhooked background keeps current music")
	eq(a.combat_music("enc_cellar_ambush"), "cellar_ambush.combat_bgm", "named encounter")
	eq(a.combat_music("enc_somewhere_else"), "skirmish.combat_bgm", "default combat")
	eq(a.node_ambience("s05_nsfw_beats__dance_watch", "intimate"), "candlelight.intimate_ambience", "intimate default")
	eq(a.node_ambience("s02_common_room__x", "dialogue"), "", "no ambience outside intimate nodes")
	eq(a.ui_sfx("dice"), "dice.ui_sfx", "ui dice")
	eq(a.label("silverbranch_tavern.scene_bgm.night"), "银枝酒馆·炉火夜曲", "zh label")


func test_chained_packs_inherit_audio() -> void:
	var a := _load("ch03_saltmist_harbor").audio
	ok(a.parent != null and a.parent.parent != null, "ch03 -> ch02 -> ch01")
	eq(a.map_music("ch03"), "saltmist_harbor.scene_bgm", "own map")
	eq(a.combat_music("enc_blacktide_raid"), "blacktide_raid.combat_bgm", "own combat")
	eq(a.ui_sfx("click"), "click.ui_sfx", "ui inherited from ch01")
	eq(a.resolve("click.ui_sfx").source, "placeholder", "inherited slot resolves")
	ok(a.stream("click.ui_sfx") != null, "inherited stream renders")
	eq(a.node_music("s07_blacktide__x", "blacktide_deck.scene_bg"), "blacktide.scene_bgm", "node prefix hook")
	eq(a.node_music("s04_brom__x", "broken_mast_pit.scene_bg"), "broken_mast.scene_bgm", "background prefix covers variants")


func test_placeholder_streams_loop_seamlessly() -> void:
	var a := _load("ch01_elven_border_tavern").audio
	var st := a.stream("silverbranch_tavern.scene_bgm")
	ok(st is AudioStreamWAV, "placeholder is a WAV stream")
	if st is AudioStreamWAV:
		var w := st as AudioStreamWAV
		eq(w.loop_mode, AudioStreamWAV.LOOP_FORWARD, "bgm loops")
		var secs := float(a.slots["silverbranch_tavern.scene_bgm"].placeholder.seconds)
		eq(w.data.size(), int(secs * AudioSynth.RATE) * 2, "recipe length of 16-bit mono")
		var first := w.data.decode_s16(0)
		var last := w.data.decode_s16(w.data.size() - 2)
		ok(absi(first - last) < 2500, "loop seam is continuous (%d vs %d)" % [first, last])
		ok(a.stream("silverbranch_tavern.scene_bgm") == st, "cached")
	var click := a.stream("click.ui_sfx")
	ok(click is AudioStreamWAV and (click as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED, "ui sfx is one-shot")


func test_every_preset_renders() -> void:
	for preset in AudioSynth.PRESETS:
		var w := AudioSynth.render({"preset": preset, "seconds": 2}, "t")
		ok(w.data.size() > 0, "%s has samples" % preset)
		eq(w.loop_mode == AudioStreamWAV.LOOP_FORWARD, preset in AudioSynth.LOOPING, "%s loop mode" % preset)
	var a := AudioSynth.render({"preset": "noise_bed", "seconds": 2}, "same")
	var b := AudioSynth.render({"preset": "noise_bed", "seconds": 2}, "same")
	eq(a.data, b.data, "deterministic per seed key")



func test_triads_follow_the_mode() -> void:
	eq(AudioSynth._triad(1, "major"), [0, 4, 7], "I")
	eq(AudioSynth._triad(6, "major"), [9, 12, 16], "vi")
	eq(AudioSynth._triad(5, "minor"), [7, 10, 14], "v in natural minor")
	eq(AudioSynth._triad(7, "minor"), [10, 14, 17], "VII")


func test_mood_recipes_render_and_differ() -> void:
	var recs := [
		{"preset": "lute", "progression": [1, 4, 5, 1], "bpm": 96, "seconds": 3},
		{"preset": "drone", "tension": 2, "seconds": 3},
		{"preset": "bells", "strikes": 3, "seconds": 3},
		{"preset": "pad", "progression": [1, 6, 4, 5], "seconds": 3},
		{"preset": "pulse", "style": "war", "seconds": 3},
		{"preset": "pulse", "style": "tense", "seconds": 3},
		{"preset": "silence", "bed": "rain", "seconds": 3},
	]
	var seen := {}
	for r in recs:
		var w := AudioSynth.render(r, "mood")
		eq(w.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s loops" % str(r))
		eq(w.data.size(), int(3 * AudioSynth.RATE) * 2, "%s loop length" % str(r))
		ok(not seen.has(w.data), "%s sounds different from the others" % str(r))
		seen[w.data] = true
	for bed in AudioSynth.BEDS:
		var plain := AudioSynth.render({"preset": "pad", "seconds": 2}, "b")
		var mixed := AudioSynth.render({"preset": "pad", "seconds": 2, "bed": bed}, "b")
		ok(plain.data != mixed.data, "bed %s is audible" % bed)
		eq(mixed.data, AudioSynth.render({"preset": "pad", "seconds": 2, "bed": bed}, "b").data, "bed %s deterministic" % bed)


## Scenes within a chapter should not all share one placeholder sound.
func test_scene_placeholders_vary_per_pack() -> void:
	for pid in ["ch01_elven_border_tavern", "ch02_ashen_ford", "ch03_saltmist_harbor", "ch04_sunken_bell", "ch05_falcon_city"]:
		var p := _load(pid)
		if p == null:
			continue
		var kinds := {}
		var scenes := 0
		for id in p.audio.slots:
			var slot: Dictionary = p.audio.slots[id]
			if str(slot.type) != "scene_bgm" or slot.has("file"):
				continue
			scenes += 1
			var ph: Dictionary = slot.get("placeholder", {})
			kinds["%s+%s" % [ph.get("preset", ""), ph.get("bed", "")]] = true
		ok(kinds.size() >= mini(scenes, 3), "%s: %d scene placeholders use %d distinct recipes" % [pid, scenes, kinds.size()])


func test_license_rules() -> void:
	var a := AudioResolver.new()
	a.load_manifest({"schema": AudioResolver.SCHEMA, "slots": [
		{"id": "x.scene_bgm", "subject": "x", "type": "scene_bgm", "status": "selected", "file": "bgm/x__scene_bgm__v1.ogg", "label": "甲"},
		{"id": "y.scene_bgm", "subject": "y", "type": "scene_bgm", "status": "candidate", "file": "bgm/y__scene_bgm__v1.ogg", "label": "乙",
			"license": {"spdx": "unknown", "author": "someone"}},
		{"id": "z.scene_bgm", "subject": "z", "type": "scene_bgm", "status": "candidate", "file": "bgm/z__scene_bgm__v1.ogg", "label": "丙",
			"license": {"spdx": "CC-BY-4.0", "author": "someone"}},
		{"id": "w.scene_bgm", "subject": "w", "type": "scene_bgm", "status": "selected", "file": "bgm/w__scene_bgm__v1.ogg", "label": "丁",
			"license": {"spdx": "CC0-1.0", "author": "someone", "source_url": "https://example.org/w"}},
		{"id": "v.ui_sfx", "subject": "v", "type": "scene_bgm", "status": "needed", "label": "戊"},
	]})
	var joined := "\n".join(a.errors)
	ok(joined.contains("x.scene_bgm has a file but no license"), "file without license rejected")
	ok(joined.contains("y.scene_bgm license unknown"), "non-redistributable license rejected")
	ok(joined.contains("z.scene_bgm license CC-BY-4.0 needs source_url"), "CC-BY needs source")
	ok(not joined.contains("w.scene_bgm"), "CC0 with source is fine")
	ok(joined.contains("v.ui_sfx id does not match type"), "id/type mismatch")


func test_missing_file_falls_back_to_placeholder() -> void:
	var a := AudioResolver.new()
	a.audio_dir = "res://nowhere"
	a.load_manifest({"schema": AudioResolver.SCHEMA, "slots": [
		{"id": "x.combat_bgm", "subject": "x", "type": "combat_bgm", "status": "selected", "file": "bgm/x__combat_bgm__v1.ogg", "label": "甲",
			"license": {"spdx": "original", "author": "我们"}}]})
	eq(a.errors, [], "valid manifest")
	eq(a.resolve("x.combat_bgm").source, "placeholder", "declared but file missing -> placeholder")
	eq(a.resolve("x.combat_bgm.variant").slot.get("id", ""), "x.combat_bgm", "variant falls back to bare id")
	eq(a.resolve("nobody.combat_bgm").source, "", "undeclared -> nothing")
	ok(a.stream("x.combat_bgm") is AudioStreamWAV, "renders the combat placeholder")


func test_audio_bus_settings_and_cues() -> void:
	var bus = load("res://scripts/autoload/audio_bus.gd").new()
	bus._ready()
	var path := "user://test_audio_settings.cfg"
	bus.music_volume = 0.25
	bus.sfx_volume = 0.0
	bus.muted = true
	bus.save_settings(path)
	bus.music_volume = 1.0
	bus.muted = false
	bus.load_settings(path)
	eq(bus.music_volume, 0.25, "music volume persisted")
	eq(bus.sfx_volume, 0.0, "sfx volume persisted")
	eq(bus.muted, true, "mute persisted")
	ok(AudioServer.is_bus_mute(0), "master muted")
	ok(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")) - linear_to_db(0.25)) < 0.01, "music bus volume")
	eq(AudioServer.get_bus_send(AudioServer.get_bus_index("Ambience")), &"Music", "ambience follows the music slider")
	DirAccess.remove_absolute(path)
	bus.muted = false
	bus.apply_settings()
	bus.bind(_load("ch01_elven_border_tavern").audio)
	bus.on_map("ch01")
	eq(bus.current.music, "silverbranch_tavern.scene_bgm.night", "map music")
	bus.on_node({"id": "s06_cellar_fight__a", "type": "dialogue", "background": "tavern_cellar.scene_bg"})
	eq(bus.current.music, "tavern_cellar.scene_bgm", "cellar music")
	bus.on_combat("enc_cellar_ambush")
	eq(bus.current.music, "cellar_ambush.combat_bgm", "combat music")
	bus.on_node({"id": "s06_cellar_fight__b", "type": "dialogue", "background": "arrival.cg"})
	eq(bus.current.music, "tavern_cellar.scene_bgm", "back to scene music after combat")
	bus.on_node({"id": "s05_nsfw_beats__dance_watch", "type": "intimate", "background": "sera_dance.cg"})
	eq(bus.current.ambience, "candlelight.intimate_ambience", "intimate ambience")
	ok(bus.now_playing().contains("烛光低语") and bus.now_playing().contains("占位音"), "now playing names the placeholder")
	bus.on_node({"id": "s05_nsfw_beats__after", "type": "dialogue", "background": "tavern_backyard.scene_bg.night"})
	eq(bus.current.ambience, "", "ambience stops after the intimate node")
	bus.stop_all()
	bus.free()


func test_ch04_hooks_and_inherited_default_combat() -> void:
	var a := _load("ch04_sunken_bell").audio
	eq(a.map_music("ch04"), "sunken_bell_isle.scene_bgm", "ch04 map")
	eq(a.node_music("s06_night__x", "sunken_bell_isle.scene_bg.night"), "sunken_bell_isle.scene_bgm.night", "night variant")
	eq(a.combat_music("enc_bell_temple"), "bell_temple.combat_bgm", "own combat")
	eq(a.combat_music("enc_village_militia"), "skirmish.combat_bgm", "default combat inherited from ch01")
	eq(a.node_ambience("s06_night__nyx_contract__6", "intimate"), "tide_bell.intimate_ambience", "ch04 intimate")
	eq(a.node_music("s06_night__wren_tide", "tideline.scene_bg"), "tideline.scene_bgm", "tideline has its own music")
	eq(a.node_music("s06_night__nyx_contract", "nyx_room.scene_bg"), "nyx_room.scene_bgm", "nyx room")
	eq(a.node_music("x", "temple_steps.scene_bg"), "cliff_temple.scene_bgm", "temple steps share the temple music")
	var c1 := _load("ch01_elven_border_tavern").audio
	eq(c1.node_music("s05_nsfw_beats__dream_start", "ember_dream.scene_bg"), "ember_dream.scene_bgm", "ch01 dream")
	eq(c1.node_music("s05_nsfw_beats__massage_start", "bathhouse.scene_bg"), "bathhouse.scene_bgm", "ch01 bathhouse")


func test_ch05_scenes_encounters_and_sfx() -> void:
	var a := _load("ch05_falcon_city").audio
	eq(a.title_music(), "falcon_city.scene_bgm", "ch05 title")
	eq(a.map_music("ch05"), "falcon_city.scene_bgm", "ch05 map")
	for bg in ["falcon_city.scene_bg", "falcon_city.scene_bg.dawn", "river_delta.scene_bg", "falcon_hall.scene_bg", "feather_yard.scene_bg",
			"envoy_house.scene_bg", "archive.scene_bg", "dawn_hall.scene_bg", "halfblood_lane.scene_bg", "regent_ballroom.scene_bg", "falcon_tower.scene_bg"]:
		var want: String = bg.replace("scene_bg", "scene_bgm")
		eq(a.node_music("x", bg), want, "ch05 background %s" % bg)
	eq(a.combat_music("enc_arena"), "arena.combat_bgm", "arena")
	eq(a.combat_music("enc_tower_guard"), "tower_guard.combat_bgm", "tower guard")
	eq(a.combat_music("enc_elven_raid"), "elven_raid.combat_bgm", "elven raid")
	eq(a.node_ambience("s07_dawnhall__x", "intimate"), "dawn_vigil.intimate_ambience", "ch05 intimate")
	eq(a.ui_sfx("victory"), "falcon_victory.ui_sfx", "own victory sting")
	eq(a.ui_sfx("click"), "click.ui_sfx", "click inherited from ch01")
	for id in a.slots:
		ok(a.stream(id) != null, "%s renders" % id)


func test_runtime_sfx_catalog_and_pack_override() -> void:
	var bus = load("res://scripts/autoload/audio_bus.gd").new()
	bus._ready()
	ok(not bus.catalog_events().is_empty(), "catalog loaded")
	for ev in AudioResolver.UI_EVENTS:
		ok(ev in bus.catalog_events(), "catalog has %s" % ev)
		ok(bus.catalog_stream(ev) != null, "catalog stream %s" % ev)
	bus.sfx("click")
	bus.sfx("hit")
	ok("click" in bus.sfx_history and "hit" in bus.sfx_history, "events recorded without a pack")
	eq(bus.history, [], "sfx does not pollute music history")
	bus.bind(_load("ch01_elven_border_tavern").audio)
	eq(bus.audio.resolve("click.ui_sfx").source, "placeholder", "ch01 click is still a placeholder")
	var n: int = bus.sfx_history.size()
	bus.sfx("click")
	eq(bus.sfx_history.size(), n + 1, "placeholder pack still plays catalog click")
	bus.sfx("")
	eq(bus.sfx_history.size(), n + 1, "empty event is ignored")
	for ev in ["rain", "whisper", "bell", "chain", "hoof"]:
		ok(bus.catalog_stream(ev) != null, "script cue stream %s" % ev)
	bus.sfx_history.clear()
	bus.scan_script_cues("暴雨中响起清脆整齐的马蹄声。")
	ok("rain" in bus.sfx_history and "hoof" in bus.sfx_history, "prologue rain and hoof")
	var after_rain: int = bus.sfx_history.size()
	bus.scan_script_cues("雨声哗啦啦敲打着瓦片")
	eq(bus.sfx_history.size(), after_rain, "rain cooldown skips the next line")
	bus.scan_script_cues("【本节新增关键美术 / 角色 / 场景 / 音效需求清单】冷铁镣铐碰撞拖拽声、马蹄声")
	eq(bus.sfx_history.size(), after_rain, "appendix dump is not played")
	bus.scan_script_cues("耳畔响起低沉诡谲的金属低语回音。")
	ok("whisper" in bus.sfx_history, "interrogation metal whisper")
	var after_whisper: int = bus.sfx_history.size()
	bus.scan_script_cues("黑石银号的加密对账单不会。")
	eq(bus.sfx_history.size(), after_whisper, "bank 银号 is not a horn")
	bus.scan_script_cues("帐外忽然传来三声凄厉而悠长的银号声")
	ok("horn" in bus.sfx_history, "act5 传令银号")
	bus.scan_script_cues("音效：极低沉的古钟回响伴随锁链绷断般的脆鸣")
	ok("bell" in bus.sfx_history, "act4 古钟")
	bus.free()


func test_crimson_prologue_audio_hooks() -> void:
	var a := _load("crimson_00_prologue").audio
	ok(a.has_manifest(), "crimson_00 has audio_slots.json")
	eq(a.errors, [], "crimson_00 audio errors")
	eq(a.title_music(), "ashbirch_rain.scene_bgm", "title rain")
	eq(a.node_music("x", "road.scene_bg"), "ashbirch_rain.scene_bgm", "road")
	eq(a.node_music("x", "pit.scene_bg"), "pit.scene_bgm", "interrogation")
	eq(a.node_music("x", "court.scene_bg"), "court.scene_bgm", "court")
	eq(a.combat_music("enc_any"), "skirmish.combat_bgm", "default combat")
	eq(a.node_ambience("n", "intimate"), "candle.intimate_ambience", "幕间")
	var later := _load("crimson_03c").audio
	ok(later.parent != null, "03c inherits audio chain")
	eq(later.node_music("x", "pit.scene_bg"), "pit.scene_bgm", "interrogation BGM inherited")
	eq(later.ui_sfx("click"), "", "ui stays on runtime catalog")
