extends "res://tests/test_base.gd"

const ResPacksScript := preload("res://scripts/pack/res_packs.gd")


func _index() -> Node:
	var r: Node = ResPacksScript.new()
	r.index = {
		"ch01": {"file": "respacks/ch01.aaaaaaaaaa.pck", "bytes": 10, "parent": ""},
		"ch02": {"file": "respacks/ch02.bbbbbbbbbb.pck", "bytes": 10, "parent": "ch01"},
		"ch03": {"file": "respacks/ch03.cccccccccc.pck", "bytes": 10, "parent": "ch02"},
		"side": {"file": "respacks/side.dddddddddd.pck", "bytes": 10, "parent": "ch02"},
	}
	return r


func test_chain_follows_parents() -> void:
	var r := _index()
	eq(r.chain("ch03"), ["ch03", "ch02", "ch01"] as Array[String], "chain")
	eq(r.chain("ch01"), ["ch01"] as Array[String], "root chain")
	eq(r.chain("unknown"), [] as Array[String], "pack without media")
	r.free()


func test_followers_are_the_next_chapters() -> void:
	var r := _index()
	var f: Array[String] = r.followers("ch02")
	f.sort()
	eq(f, ["ch03", "side"] as Array[String], "followers of ch02")
	eq(r.followers("ch01").size(), 3, "everything continues ch01")
	r.free()


func test_ready_needs_the_whole_chain() -> void:
	var r := _index()
	ok(not r.is_ready("ch02"), "nothing mounted yet")
	r._mounted["ch02"] = true
	ok(not r.is_ready("ch02"), "parent still missing")
	r._failed["ch01"] = true
	ok(r.is_ready("ch02"), "a given-up parent no longer blocks")
	ok(r.is_ready("unknown"), "a pack without media is ready")
	r.free()


func test_desktop_has_no_index_and_is_always_ready() -> void:
	var r: Node = ResPacksScript.new()
	ok(r.index.is_empty(), "no index outside the web build")
	ok(r.is_ready("ch01_elven_border_tavern"), "ready without an index")
	r.free()


func test_media_exists_sees_imported_files() -> void:
	ok(ArtResolver.media_exists("res://icon.svg"), "imported resource")
	ok(not ArtResolver.media_exists("res://packs/nope/art/missing.jpg"), "missing file")
