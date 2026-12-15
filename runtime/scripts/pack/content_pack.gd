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
var art := ArtResolver.new()
var audio := AudioResolver.new()
var factions := {}
## Class catalog: runtime defaults (res://data/classes.json) with the pack's `classes` merged over them.
var classes := {}
var class_skills := {}
## Chapters of the packs this one continues, oldest first: [{pack_id, chapter}] (PackLoader).
var chain_chapters: Array = []
## Optional `_studio/storybook.json` sidecar (ero-studio.storybook/1). Characters also carry compiled `storybook`.
var storybook := {}
## The current run's character-creation result, merged over the pack PC (GameState owns it).
var _overridden := {}
var shops := {}


func character(cid: String) -> Dictionary:
	return _overridden.get(cid, characters.get(cid, {}))


func set_character_override(cid: String, over: Dictionary) -> void:
	if over.is_empty():
		_overridden.erase(cid)
		return
	var d: Dictionary = characters.get(cid, {}).duplicate(true)
	d.merge(over.duplicate(true), true)
	_overridden[cid] = d


func clear_character_overrides() -> void:
	_overridden.clear()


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


func class_def(cid: String) -> Dictionary:
	return classes.get(cid, {})


## Skill dict with its owning class id under "class"; {} when unknown.
func class_skill(sid: String) -> Dictionary:
	return class_skills.get(sid, {})


func set_classes(pack_classes: Array) -> void:
	classes = ClassSystem.merge_catalog(pack_classes)
	class_skills = ClassSystem.skill_index(classes)


func shop(sid: String) -> Dictionary:
	return shops.get(sid, {})


## Resolves an art slot id (see ArtResolver); always returns a dict, placeholder when missing.
func art_slot(slot_id: String) -> Dictionary:
	return art.resolve(slot_id)


## Slot id for a character's art of the given type: explicit `art.<type>` in the character, else
## the conventional "<character id>.<type>[.<variant>]".
func character_art_id(char_id: String, type: String = "portrait", variant: String = "") -> String:
	var explicit := str(character(char_id).get("art", {}).get(type, ""))
	var base := explicit if explicit != "" else ArtResolver.slot_id(char_id, type)
	if variant == "":
		return base
	var p := ArtResolver.parse_id(base)
	return ArtResolver.slot_id(p.subject, p.type, variant) if not p.is_empty() else base


## `hub` = destination list (银枝 demo). `adv` = linear script runner. Default hub.
func flow() -> String:
	var f := str(manifest.get("flow", "hub"))
	return f if f in ["hub", "adv"] else "hub"


func entry_chapter_id() -> String:
	return str(manifest.get("entry", {}).get("chapter", chapters.keys()[0] if not chapters.is_empty() else ""))


## Pack combat profile: `"lite"` (暗红王座 ADV) or `"full"` (银枝 SRD). Default full.
func combat_profile() -> String:
	return Combat.normalize_profile(str(manifest.get("combat", Combat.PROFILE_FULL)))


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


func is_adv() -> bool:
	return flow() == "adv"


## Title 新游戏 for campaign.role:main locks the pack PC (巴伦·霍格). Demo packs keep create-character.
func locks_pc() -> bool:
	return str(manifest.get("campaign", {}).get("role", "")) == "main"


## Resolves a pack-relative asset path to something load()/FileAccess can open, or "" if missing.
func resolve_asset(rel: String) -> String:
	if rel == "" or source_path == "":
		return ""
	var base := source_path if DirAccess.dir_exists_absolute(source_path) else source_path.get_base_dir()
	var p := base.path_join(rel)
	return p if ArtResolver.media_exists(p) else ""
