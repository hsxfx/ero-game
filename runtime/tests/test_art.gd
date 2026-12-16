extends "res://tests/test_base.gd"

const CH01 := "res://../packs/ch01_elven_border_tavern"


func _ch01() -> ArtResolver:
	return ArtResolver.load_dir(ProjectSettings.globalize_path("res://").path_join("../packs/ch01_elven_border_tavern"))


func test_ch01_manifest_loads_clean() -> void:
	var a := _ch01()
	ok(a.has_manifest(), "ch01 art_slots.json found")
	eq(a.errors, [], "no errors")
	ok(a.slots.size() >= 10, "slots indexed")


func test_exact_and_bare_ids() -> void:
	var a := _ch01()
	var r := a.resolve("lyria.portrait.smile")
	eq(r.fallback, "exact", "exact variant")
	ok(r.path.ends_with("char/lyria/lyria__portrait__smile__v2.jpg"), "path")
	r = a.resolve("lyria.full")
	eq(r.fallback, "exact", "bare id that exists is the default slot")
	r = a.resolve("tavern_exterior.scene_bg")
	eq(r.slot.variant, "dusk", "bare scene_bg = default (dusk)")
	r = a.resolve("pc_default.portrait")
	eq(r.fallback, "exact", "bare portrait id is the default variant")
	eq(r.slot.id, "pc_default.portrait", "bare id slot")


func test_variant_fallbacks() -> void:
	var a := _ch01()
	var r := a.resolve("tavern_exterior.scene_bg.rain")
	eq(r.slot.id, "tavern_exterior.scene_bg", "missing variant -> slot default")
	r = a.resolve("lyria.portrait.angry")
	eq(r.fallback, "default", "missing expression -> default portrait")
	eq(r.slot.id, "lyria.portrait", "bare default chosen")
	r = a.resolve("pc_default.portrait.surprised")
	eq(r.fallback, "exact", "new expression variant")
	r = a.resolve("nobody.bust")
	eq(r.fallback, "placeholder", "unknown subject -> placeholder")
	eq(r.path, "", "no path")
	r = a.resolve("garbage")
	eq(r.fallback, "placeholder", "malformed id never crashes")


func test_crop_full_fallback_and_texture() -> void:
	var a := _ch01()
	var only_full := ArtResolver.new()
	only_full.art_dir = a.art_dir
	only_full.load_manifest({"schema": ArtResolver.SCHEMA, "slots": [a.slots["lyria.full"]]})
	var r := only_full.resolve("lyria.bust")
	eq(r.fallback, "crop_full", "bust from full")
	ok(r.crop.size != Vector2.ZERO, "crop rect")
	var full_tex := a.texture("lyria.full")
	ok(full_tex != null, "full texture loads")
	if full_tex != null:
		var declared: Array = a.slots["lyria.full"].get("size", [])
		if declared.size() == 2:
			eq(full_tex.get_size(), Vector2(declared[0], declared[1]), "texture matches declared size")
	var cropped := only_full.texture("lyria.portrait")
	ok(cropped != null and full_tex != null and cropped.get_width() < full_tex.get_width(), "cropped portrait smaller than full")


func test_adult_verified_enforced() -> void:
	var a := ArtResolver.new()
	a.load_manifest({"schema": ArtResolver.SCHEMA, "slots": [
		{"id": "x.full", "subject": "x", "type": "full", "status": "selected", "file": "x.jpg"},
		{"id": "bg.scene_bg", "subject": "bg", "type": "scene_bg", "status": "selected", "file": "bg.jpg"},
		{"id": "y.wing", "subject": "y", "type": "wing", "status": "needed"}]})
	var joined := " ".join(a.errors)
	ok(joined.contains("x.full is selected but not adult_verified"), "character art must be adult_verified")
	ok(not joined.contains("bg.scene_bg is selected"), "backgrounds exempt")
	ok(joined.contains("y.wing type wing"), "type checked")


func test_cg_slots() -> void:
	var a := _ch01()
	var r := a.resolve("heroic_oath.cg")
	eq(r.fallback, "exact", "selected cg resolves")
	eq(str(r.slot.path), "heroic", "cg path field")
	r = a.resolve("nyx_pact_sealed.cg.explicit")
	eq(r.fallback, "exact", "explicit slot is a selected fallback")
	eq(str(r.slot.fallback_of), "nyx_pact_sealed.cg", "fallback names its suggestive cut")
	eq(str(r.slot.rating), "suggestive", "fallback shows the suggestive cut")
	eq(r.path, a.resolve("nyx_pact_sealed.cg").path, "fallback reuses the suggestive file")
	r = a.resolve("icon_d20.ui")
	eq(r.fallback, "exact", "ui slot resolves")
	var b := ArtResolver.new()
	b.load_manifest({"schema": ArtResolver.SCHEMA, "slots": [
		{"id": "a.cg", "subject": "a", "type": "cg", "status": "selected", "file": "a.jpg", "rating": "sfw"},
		{"id": "b.cg", "subject": "b", "type": "cg", "status": "needed", "rating": "explicit"},
		{"id": "c.cg", "subject": "c", "type": "cg", "status": "needed", "rating": "lewd"}]})
	var joined := " ".join(b.errors)
	ok(joined.contains("a.cg is selected but not adult_verified"), "cg must be adult_verified")
	ok(joined.contains("b.cg is explicit but not consent: true"), "consent required")
	ok(joined.contains("c.cg bad rating lewd"), "rating checked")


func test_token_and_icon_slots() -> void:
	var a := _ch01()
	eq(a.resolve("wren.token").fallback, "exact", "party token resolves")
	eq(str(a.resolve("cellar_rat.token").slot.get("ring", "")), "enemy", "enemy token ring recorded")
	eq(a.resolve("potion_healing.icon").fallback, "exact", "item icon resolves")
	eq(a.resolve("hotspot_door.icon").fallback, "exact", "hotspot icon resolves")
	eq(a.resolve("maelis.token").fallback, "portrait", "missing token falls back to the portrait")
	ok(a.texture("guard.token") != null, "token png loads")
	eq(str(a.resolve("wren.portrait.smile").slot.get("label", "")), "葳恩（微笑）", "zh-CN player-visible label")
	eq(a.label("wren.token"), "葳恩", "label() reads the slot label")
	ok(a.label("maelis.token") != "" and a.label("maelis.token") == a.resolve("maelis.token").slot.get("label", ""), "missing token takes the fallback portrait's label")
	eq(a.label("nobody.portrait"), "", "unknown slot has no label (never the id)")
	var r := PackLoader.load_pack(PLACEHOLDER)
	ok(r.pack != null, "loads")
	eq(r.warnings, [], "art refs resolve to declared slots")
	var p: ContentPack = r.pack
	eq(p.character_art_id("lyra"), "lyra.portrait", "conventional slot id")
	eq(p.character_art_id("lyra", "portrait", "blush"), "lyra.portrait.blush", "variant id")
	var s := p.art_slot("lyra.portrait.blush")
	eq(s.fallback, "placeholder", "needed slot -> placeholder")
	eq(s.placeholder_color, "#8fd3c7", "placeholder color from slot entry")
	ok(p.art.texture("lyra.portrait") == null, "no texture for needed slot")


func test_continued_pack_inherits_art() -> void:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs/ch02_ashen_ford"))
	ok(r.pack != null, "ch02 loads: %s" % str(r.errors))
	if r.pack == null:
		return
	var a: ArtResolver = r.pack.art
	ok(a.parent != null, "ch01 art attached as parent")
	eq(a.resolve("ivette.portrait").fallback, "exact", "own slot")
	ok(a.resolve("ivette.portrait").path.contains("ch02_ashen_ford"), "own slot from ch02")
	eq(a.resolve("wren.portrait.smile").fallback, "exact", "inherited character variant")
	ok(a.resolve("wren.portrait.smile").path.contains("ch01_elven_border_tavern"), "inherited from ch01")
	ok(a.texture("wren.portrait") != null, "inherited texture loads")
	eq(a.resolve("ghost.portrait").fallback, "placeholder", "unknown subject stays a placeholder")
	eq(r.warnings.filter(func(w): return w.contains("not declared")), [], "inherited refs count as declared")


func test_art_inherits_through_the_whole_chain() -> void:
	var r := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs/ch03_saltmist_harbor"))
	ok(r.pack != null, "ch03 loads: %s" % str(r.errors))
	if r.pack == null:
		return
	var a: ArtResolver = r.pack.art
	ok(a.parent != null and a.parent.parent != null, "ch02 and ch01 attached")
	ok(a.resolve("selin.portrait").path.contains("ch03_saltmist_harbor"), "own slot from ch03")
	ok(a.resolve("ivette.portrait").path.contains("ch02_ashen_ford"), "ch02 character")
	ok(a.resolve("brom.portrait").path.contains("ch01_elven_border_tavern"), "ch01 character two levels up")
	eq(r.pack.character_art_id("karan_boss", "token"), "karan.token", "monster uses its character's token")
	eq(a.resolve("karan.token").fallback, "exact", "token selected")
	eq(r.warnings.filter(func(w): return w.contains("not declared")), [], "chain refs count as declared")
	var r4 := PackLoader.load_pack(ProjectSettings.globalize_path("res://").path_join("../packs/ch04_sunken_bell"))
	ok(r4.pack != null, "ch04 loads: %s" % str(r4.errors))
	if r4.pack == null:
		return
	ok(r4.pack.art.resolve("marta.portrait").path.contains("ch04_sunken_bell"), "own slot from ch04")
	ok(r4.pack.art.resolve("nyx.portrait").path.contains("ch01_elven_border_tavern"), "ch01 character three levels up")
	eq(r4.warnings.filter(func(w): return w.contains("not declared")), [], "ch04 refs count as declared")


func test_bad_art_refs_warn() -> void:
	var a := ArtResolver.new()
	a.load_manifest({"schema": ArtResolver.SCHEMA, "slots": [{"id": "p.portrait", "subject": "p", "type": "portrait", "status": "needed"}]})
	var w := PackValidator.art_warnings({"characters": [{"id": "p", "kind": "pc", "art": {"portrait": "p.portrait", "bust": "ghost.bust", "full": "not-an-id"}}]}, a)
	eq(w.size(), 2, "two warnings: %s" % str(w))


func test_cpu_image_is_isolated_rgba8() -> void:
	var a := _ch01()
	var bust := a.cpu_image("lyria.bust")
	ok(bust != null, "cpu bust from file")
	eq(bust.get_format(), Image.FORMAT_RGBA8, "rgba8 copy")
	var full := a.cpu_image("lyria.full")
	ok(full != null, "cpu full")
	var only_full := ArtResolver.new()
	only_full.art_dir = a.art_dir
	only_full.load_manifest({"schema": ArtResolver.SCHEMA, "slots": [a.slots["lyria.full"]]})
	var cropped := only_full.cpu_image("lyria.bust")
	ok(cropped != null, "crop fallback is a CPU image, not an AtlasTexture")
	if cropped != null and full != null:
		ok(cropped.get_width() < full.get_width(), "cpu crop is smaller than full")
	eq(a.cpu_image("nobody.bust"), null, "missing slot")


func test_crop_is_an_atlas_region() -> void:
	var a := _ch01()
	var only_full := ArtResolver.new()
	only_full.art_dir = a.art_dir
	only_full.load_manifest({"schema": ArtResolver.SCHEMA, "slots": [a.slots["lyria.full"]]})
	var bust := only_full.texture("lyria.bust")
	ok(bust is AtlasTexture, "crop fallback is an AtlasTexture, not a copied image")
	if bust is AtlasTexture:
		var full: Texture2D = (bust as AtlasTexture).atlas
		var c: Rect2 = ArtResolver.CROPS["bust"]
		eq(bust.get_size(), (c.size * Vector2(full.get_size())).floor(), "region size follows the crop rect")
		ok(bust.get_image() != null, "region image readable (tokens are cut from it)")


func test_texture_cache_is_bounded_and_prefetch_pumps() -> void:
	var a := _ch01()
	var ids: Array = a.slots.keys().filter(func(id): return a.resolve(id).path != "")
	ok(ids.size() > ArtResolver.CACHE_MAX, "enough slots to overflow the cache")
	var few := ids.slice(0, 3)
	a.prefetch(few)
	eq(a.pending_prefetches(), 3, "loose files queue for pumping")
	a.prefetch(few)
	eq(a.pending_prefetches(), 3, "prefetching twice does not queue twice")
	for i in 3:
		a.pump()
	eq(a.pending_prefetches(), 0, "one texture per pump")
	ok(a._tex_cache.has(few[0]), "prefetched texture cached")
	for id in ids.slice(0, ArtResolver.CACHE_MAX + 4):
		a.texture(id)
	eq(a._tex_cache.size(), ArtResolver.CACHE_MAX, "cache capped")
	ok(not a._tex_cache.has(ids[0]), "least recently used evicted")
