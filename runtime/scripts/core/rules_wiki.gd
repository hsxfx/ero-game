class_name RulesWiki
extends RefCounted
## In-game rules reference. Base entries come from res://data/srd/rules_wiki.json
## (SRD 5.1 paraphrase, CC-BY-4.0) plus ero-game house rules; packs may add entries.

const BASE_PATH := "res://data/srd/rules_wiki.json"
## Category ids the pack exporter writes, shown under the base wiki's Chinese categories.
const CATEGORY_IDS := {"srd": "核心规则", "house": "本作规则"}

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
			var e: Dictionary = pack.rules_entries[id].duplicate()
			var cat := str(e.get("category", ""))
			if CATEGORY_IDS.has(cat):
				e.category = CATEGORY_IDS[cat]
			w.entries[id] = e
	for e in w.entries.values():
		var c := str(e.get("category", "通用"))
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
			return "来源：《系统参考文档 5.1》（SRD 5.1），依 CC-BY-4.0 授权使用"
		"house":
			return "来源：本作自定规则（非 SRD 内容）"
	return "来源：%s" % e.get("source", "内容包")
