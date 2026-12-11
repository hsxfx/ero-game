class_name RulesWiki
extends RefCounted
## In-game rules reference. Base entries come from res://data/srd/rules_wiki.json
## (SRD 5.1 paraphrase, CC-BY-4.0) plus ero-game house rules; packs may add entries.

const BASE_PATH := "res://data/srd/rules_wiki.json"

var entries := {}
var attribution := ""
var categories: Array = []


static func load_default(pack: ContentPack = null) -> RulesWiki:
	var w := RulesWiki.new()
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE_PATH))
	if typeof(j) == TYPE_DICTIONARY:
		w.attribution = str(j.get("attribution", ""))
		for e in j.get("entries", []):
			w.entries[e.id] = e
	if pack != null:
		for id in pack.rules_entries:
			w.entries[id] = pack.rules_entries[id]
	for e in w.entries.values():
		var c := str(e.get("category", "General"))
		if not c in w.categories:
			w.categories.append(c)
	return w


func entry(id: String) -> Dictionary:
	return entries.get(id, {})


func search(query: String, only_ids: Dictionary = {}) -> Array:
	var q := query.strip_edges().to_lower()
	var out: Array = []
	for e in entries.values():
		if not only_ids.is_empty() and not only_ids.has(e.id):
			continue
		if q == "" or str(e.title).to_lower().contains(q) or str(e.body).to_lower().contains(q):
			out.append(e)
	out.sort_custom(func(a, b): return str(a.title) < str(b.title))
	return out


func source_line(e: Dictionary) -> String:
	match str(e.get("source", "")):
		"srd5.1":
			return "Source: SRD 5.1, CC-BY-4.0"
		"house":
			return "Source: ero-game house rule (not SRD)"
	return "Source: %s" % e.get("source", "content pack")
