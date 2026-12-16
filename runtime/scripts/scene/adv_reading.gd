class_name AdvReading
extends RefCounted
## ADV reading quality: strip leftover parentheses, skip empty leftover pages, and
## glue speech that the importer hard-cut mid-clause. Also builds the lightweight
## person/place glossary used to colour dialogue and open a single-intro popup.

const BUNDLE_MAX := 240
const LOOK := 12
const PERSON_COLOR := "8fd3c7"
const PLACE_COLOR := "e0b060"
const ORPHAN_MARKS := "。！？…’”」\"')）】] "
const PLACE_SUFFIX := "镇城馆殿巷栈门坞港村堡营府院寺塔桥街市会宫店铺楼阁堂厅库棚"

## Drive / import aliases (same list as tools/crimson-import/beats.py).
const ALIASES: Array = [
	["巴伦·霍格", "pc_default"], ["巴伦", "pc_default"],
	["薇拉·灰烬", "vera"], ["薇拉", "vera"],
	["塞勒涅·月语", "selene"], ["塞勒涅", "selene"],
	["艾莉安娜·银冠", "eliana"], ["艾莉安娜", "eliana"],
	["维多利亚·克劳", "victoria"], ["维多利亚", "victoria"],
	["卡斯帕·文森", "caspar"], ["卡斯帕", "caspar"],
	["博林·铁账", "bolin"], ["博林", "bolin"],
	["大长老奥瑞利安", "aurelian"], ["奥瑞利安", "aurelian"],
	["马拉科", "malaco"], ["凯伦", "karen"],
	["瓦伦丁公爵", "valentine"], ["瓦伦丁", "valentine"],
	["白银面具林赛", "lindsay"], ["林赛", "lindsay"],
	["法尔肯长老", "falken"], ["法尔肯", "falken"],
	["侍女莉莉安", "lilian"], ["莉莉安", "lilian"],
	["马库斯", "marcus"], ["老罗宾", "robin"], ["罗宾管事", "robin"], ["罗宾", "robin"],
	["瘸子托姆", "tom"], ["托姆", "tom"],
	["大胡子格雷", "grey"], ["格雷", "grey"],
	["老霍尔", "hall"], ["霍尔", "hall"],
	["精灵随从", "elf_attendant"], ["精灵车夫", "elf_driver"],
	["霍恩", "horn"], ["索伦", "sorren"], ["雷恩", "raine"],
	["老霍克", "hawk"], ["霍克", "hawk"],
	["断牙吉姆", "jim"], ["吉姆", "jim"],
	["老巴特", "bart"], ["巴特", "bart"],
	["罗兰", "roland"], ["洛林", "lorin"],
]


static func clean(text: String) -> String:
	var t := text
	for ch in ["（", "）", "(", ")"]:
		t = t.replace(ch, "")
	return t.strip_edges()


static func is_orphan_text(text: String) -> bool:
	var t := clean(text)
	if t == "":
		return true
	if t.length() > 4:
		return false
	for i in t.length():
		if not ORPHAN_MARKS.contains(t.substr(i, 1)):
			return false
	return true


static func is_orphan_node(n: Dictionary) -> bool:
	if n.is_empty() or str(n.get("type", "dialogue")) != "dialogue":
		return false
	if not n.get("choices", []).is_empty():
		return false
	return is_orphan_text(str(n.get("text", "")))


static func is_incomplete(text: String) -> bool:
	var t := clean(text).strip_edges()
	if t == "":
		return true
	while t != "" and "”」\"'）)".contains(t.substr(t.length() - 1, 1)):
		t = t.substr(0, t.length() - 1).strip_edges()
	if t == "":
		return true
	return not "。！？…".contains(t.substr(t.length() - 1, 1))


static func bundle(pack: ContentPack, node_id: String, fmt: Callable) -> Dictionary:
	var empty := {"text": "", "last_id": node_id, "skip": []}
	if pack == null or node_id == "":
		return empty
	var n: Dictionary = pack.node(node_id)
	if n.is_empty():
		return empty
	var text := clean(str(fmt.call(str(n.get("text", "")))))
	var last := node_id
	var skip: Array = []
	if str(n.get("type", "dialogue")) != "dialogue":
		return {"text": text, "last_id": last, "skip": skip}
	var speaker := str(n.get("speaker", ""))
	var pres := str(n.get("presentation", "spoken" if speaker != "" else "narration"))
	var nid := str(n.get("next", ""))
	for _i in LOOK:
		if nid == "" or nid == last or not pack.nodes.has(nid):
			break
		if StageDirections.should_skip(pack, pack.node(nid)):
			break
		var nxt: Dictionary = pack.node(nid)
		if str(nxt.get("type", "dialogue")) != "dialogue" or not nxt.get("choices", []).is_empty():
			break
		var nxt_pres := str(nxt.get("presentation", "spoken" if str(nxt.get("speaker", "")) != "" else "narration"))
		if nxt_pres != pres:
			break
		if pres == "spoken" and str(nxt.get("speaker", "")) != speaker:
			break
		var piece := clean(str(fmt.call(str(nxt.get("text", "")))))
		var orphan := is_orphan_text(str(nxt.get("text", "")))
		if piece == "" and not orphan:
			break
		# Narration keeps its own pages (title cards, scene cards). Only glue
		# leftover punct/paren pages, and spoken lines cut mid-clause.
		if pres != "spoken" and not orphan:
			break
		if not orphan and not is_incomplete(text):
			break
		if text.length() >= BUNDLE_MAX:
			break
		text += piece
		skip.append(nid)
		last = nid
		nid = str(nxt.get("next", ""))
	return {"text": text, "last_id": last, "skip": skip}


## Person and place surfaces, longest first. `{surface, kind, id, color, meta}`.
static func terms(pack: ContentPack) -> Array:
	if pack == null:
		return []
	var by := {}
	for cid in pack.characters:
		var d: Dictionary = pack.character(cid)
		if d.is_empty() or str(d.get("kind", "")) == "monster":
			continue
		var nm := str(d.get("name", "")).strip_edges()
		_add_person(by, nm, cid)
		if "·" in nm:
			var bits := nm.split("·")
			_add_person(by, bits[0], cid)
			_add_person(by, bits[bits.size() - 1], cid)
		if nm.begins_with("老") or nm.begins_with("小"):
			_add_person(by, nm.substr(1), cid)
	for pair in ALIASES:
		var sid := str(pair[1])
		if pack.characters.has(sid) or sid == pack.default_pc_id():
			_add_person(by, str(pair[0]), sid)
	for p in _places(pack):
		_add_term(by, p, "place", p, PLACE_COLOR)
	var out: Array = by.values()
	out.sort_custom(func(a, b): return str(a.surface).length() > str(b.surface).length())
	return out


static func colorize(text: String, pack: ContentPack) -> String:
	if text == "" or pack == null:
		return text
	var list: Array = terms(pack)
	if list.is_empty():
		return text
	var out := ""
	var i := 0
	while i < text.length():
		var hit := {}
		var hit_len := 0
		for t in list:
			var n := str(t.surface).length()
			if n <= hit_len or i + n > text.length():
				continue
			if text.substr(i, n) == str(t.surface):
				hit = t
				hit_len = n
		if hit_len > 0:
			out += "[color=#%s][url=%s]%s[/url][/color]" % [hit.color, hit.meta, hit.surface]
			i += hit_len
		else:
			out += text.substr(i, 1)
			i += 1
	return out


static func intro(state: GameState, meta: String) -> Dictionary:
	var kind := meta.get_slice(":", 0)
	var key := meta.substr(kind.length() + 1) if meta.contains(":") else meta
	if kind == "person":
		return _person_intro(state, key)
	if kind == "place":
		return _place_intro(state, key)
	return {"title": key, "body": "", "kind": kind, "id": key}


static func _person_intro(state: GameState, cid: String) -> Dictionary:
	var d: Dictionary = state.pack.character(cid) if state != null and state.pack != null else {}
	var title := str(d.get("name", cid))
	var body := ""
	if state != null:
		for p in Journal.people(state):
			if str(p.get("id", "")) == cid:
				body = str(p.get("pov", "")).strip_edges()
				title = str(p.get("name", title))
				break
	if body == "":
		body = str(d.get("bio", "")).strip_edges()
	if body == "":
		body = str(d.get("appearance", "")).strip_edges()
	if body.length() < 8 and title != "":
		body = "你已经见过%s。" % title
	return {"title": title, "body": _clip(body, 160), "kind": "person", "id": cid}


static func _place_intro(state: GameState, name: String) -> Dictionary:
	var body := ""
	if state != null and state.pack != null:
		for nid in state.pack.nodes:
			var n: Dictionary = state.pack.nodes[nid]
			var raw := clean(str(n.get("text", "")))
			if raw.begins_with("场景：") and raw.contains(name):
				body = raw
				break
		if body == "":
			for nid in state.seen_nodes if state.seen_nodes != null else {}:
				var raw := clean(str(state.pack.node(str(nid)).get("text", "")))
				if raw.contains(name) and raw.length() > name.length() + 4:
					body = raw
					break
		if body == "":
			for ch in state.pack.chapters.values():
				for row in ch.get("intermission", {}).get("erotic", []):
					if str(row.get("setting_label", "")) == name:
						body = "你在幕间到过%s。" % name
						break
				if body != "":
					break
	if body == "":
		body = "你记下了这个名字。"
	return {"title": name, "body": _clip(body, 160), "kind": "place", "id": name}


static func _places(pack: ContentPack) -> Array:
	var seen := {}
	var out: Array = []
	for nid in pack.nodes:
		var raw := clean(str(pack.nodes[nid].get("text", "")))
		_harvest_scene(seen, out, raw)
		_harvest_suffixes(seen, out, raw)
	for ch in pack.chapters.values():
		for h in ch.get("map", {}).get("hotspots", []):
			_add_place(seen, out, str(h.get("label", "")))
		var im = ch.get("intermission", {})
		if im is Dictionary:
			for row in im.get("erotic", []):
				_add_place(seen, out, str(row.get("setting_label", "")))
	return out


static func _harvest_scene(seen: Dictionary, out: Array, text: String) -> void:
	if not text.begins_with("场景：") and not text.begins_with("场景:"):
		return
	var rest := text.substr(3).strip_edges()
	var loc := rest
	for sep in ["。", "，", "、", " ", "　", "：", ":"]:
		var i := loc.find(sep)
		if i > 0:
			loc = loc.substr(0, i)
	_add_place(seen, out, loc)
	_split_place(seen, out, loc)


static func _harvest_suffixes(seen: Dictionary, out: Array, text: String) -> void:
	var n := text.length()
	for i in n:
		if not PLACE_SUFFIX.contains(text.substr(i, 1)):
			continue
		for span in range(3, 7):
			if i + 1 - span < 0:
				continue
			var cand := text.substr(i + 1 - span, span)
			if _looks_like_place(cand):
				_add_place(seen, out, cand)


static func _looks_like_place(s: String) -> bool:
	if s.length() < 3:
		return false
	for ch in ["的", "了", "着", "过", "是", "在", "这", "那", "一", "不", "我", "你", "他"]:
		if s.contains(ch):
			return false
	for i in s.length():
		var c := s.substr(i, 1)
		if c == "“" or c == "”" or c == "「" or c == "」" or c == "，" or c == "。" or c == "！":
			return false
	return true


static func _split_place(seen: Dictionary, out: Array, loc: String) -> void:
	for i in loc.length():
		if not PLACE_SUFFIX.contains(loc.substr(i, 1)):
			continue
		if i >= 1:
			_add_place(seen, out, loc.substr(0, i + 1))


static func _add_person(by: Dictionary, surface: String, cid: String) -> void:
	_add_term(by, surface, "person", cid, PERSON_COLOR)


static func _add_term(by: Dictionary, surface: String, kind: String, id: String, color: String) -> void:
	var s := surface.strip_edges()
	if s.length() < 2 or s == "你":
		return
	if by.has(s) and str(by[s].kind) == "person" and kind == "place":
		return
	by[s] = {"surface": s, "kind": kind, "id": id, "color": color, "meta": "%s:%s" % [kind, id]}


static func _add_place(seen: Dictionary, out: Array, name: String) -> void:
	var s := name.strip_edges()
	if s.length() < 2 or seen.has(s):
		return
	seen[s] = true
	out.append(s)


static func _clip(text: String, n: int) -> String:
	var s := text.strip_edges().replace("\n", " ")
	if s.length() <= n:
		return s
	for sep in ["。", "！", "？"]:
		var i := s.find(sep)
		if i >= 0 and i < n:
			return s.substr(0, i + 1)
	return s.substr(0, n) + "……"
