class_name ContentPack
extends RefCounted
## Immutable, validated content loaded from a pack. Runtime state lives in GameState.

var id := ""
var version := ""
var schema_version := ""
var title := ""
var description := ""
var source_path := ""
var manifest := {}
var start := {}
var characters := {}
var chapters := {}
var nodes := {}
var encounters := {}
var items := {}
var rules_entries := {}
var art_slots := {}
var factions := {}


func character(cid: String) -> Dictionary:
	return characters.get(cid, {})


func chapter(cid: String) -> Dictionary:
	return chapters.get(cid, {})


func node(nid: String) -> Dictionary:
	return nodes.get(nid, {})


func encounter(eid: String) -> Dictionary:
	return encounters.get(eid, {})


func item(iid: String) -> Dictionary:
	return items.get(iid, {})


func faction(fid: String) -> Dictionary:
	return factions.get(fid, {})


func art(slot_id: String) -> Dictionary:
	return art_slots.get(slot_id, {})


func entry_chapter_id() -> String:
	return str(manifest.get("entry", {}).get("chapter", chapters.keys()[0] if not chapters.is_empty() else ""))


func default_pc_id() -> String:
	var want := str(start.get("pc", ""))
	if want != "" and characters.has(want):
		return want
	for cid in characters:
		if characters[cid].get("kind", "") == "pc":
			return cid
	return ""


func characters_of_kind(kind: String) -> Array:
	return characters.values().filter(func(c): return c.get("kind", "") == kind)


## Resolves a pack-relative asset path to something load()/FileAccess can open, or "" if missing.
func resolve_asset(rel: String) -> String:
	if rel == "" or source_path == "":
		return ""
	var base := source_path if DirAccess.dir_exists_absolute(source_path) else source_path.get_base_dir()
	var p := base.path_join(rel)
	return p if FileAccess.file_exists(p) else ""
