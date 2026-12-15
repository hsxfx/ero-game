class_name Intermission
extends RefCounted
## 幕间 catalog: optional mid-chapter systems and all erotic content, never on the ADV line.
## Hub packs (银枝 demo, default `flow: hub`) skip this unless a chapter declares `intermission`.
## ADV rest gates inject 歇一歇; leaving resumes the next script node. Skipping sets no plot flags.

const ENTER_LABEL := "歇一歇"
const LEAVE_LABEL := "该走了"

const FLAG_OPEN := "_intermission"
const FLAG_HOST := "_intermission_host"
const FLAG_RESUME := "_intermission_resume"
const FLAG_PLAY := "_intermission_play"
const FLAG_RESTED := "_im_rested"
const USED_PREFIX := "_im_used:"

const KINDS := ["exhibition", "discreet", "quest_tease", "mid_task", "observed", "fondle", "oral", "mark", "clothes", "service"]
const HOMES := ["inn", "carriage", "shadow", "camp"]
const SLOTS := ["rest", "prep", "train", "shop", "talk", "affair", "skit"]
const SLOT_LABEL := {
	"rest": "休憩", "prep": "战备", "train": "养成", "shop": "商店",
	"talk": "密谈", "affair": "情事", "skit": "小剧场",
}
const KIND_LABEL := {
	"exhibition": "露出", "discreet": "隐蔽", "quest_tease": "办事撩拨", "mid_task": "不停手",
	"observed": "旁观", "fondle": "爱抚", "oral": "口", "mark": "印记", "clothes": "半褪", "service": "侍奉",
}
const HOME_LABEL := {
	"inn": "客栈", "carriage": "马车", "shadow": "影下据点", "camp": "营地",
}


static func catalog(state: GameState) -> Dictionary:
	if state == null or state.pack == null:
		return {}
	var raw = state.pack.chapter(state.chapter_id).get("intermission", {})
	return raw if raw is Dictionary else {}


## True when this chapter has a 幕间 catalog, or the pack is ADV flow (empty shell still opens).
static func available(state: GameState) -> bool:
	if state == null or state.pack == null:
		return false
	if not catalog(state).is_empty():
		return true
	return state.pack.flow() == "adv"


static func is_open(state: GameState) -> bool:
	return state != null and bool(state.flags.get(FLAG_OPEN, false))


static func host_of(state: GameState) -> String:
	return str(state.flags.get(FLAG_HOST, ""))


static func resume_of(state: GameState) -> String:
	return str(state.flags.get(FLAG_RESUME, ""))


static func mark_open(state: GameState, host: String, resume: String) -> void:
	state.flags[FLAG_OPEN] = true
	state.flags[FLAG_HOST] = host
	state.flags[FLAG_RESUME] = resume
	state.flags.erase(FLAG_PLAY)
	state.flags.erase(FLAG_RESTED)


static func mark_closed(state: GameState) -> void:
	state.flags.erase(FLAG_OPEN)
	state.flags.erase(FLAG_HOST)
	state.flags.erase(FLAG_RESUME)
	state.flags.erase(FLAG_PLAY)
	state.flags.erase(FLAG_RESTED)


static func mark_playing(state: GameState, node_id: String) -> void:
	state.flags[FLAG_PLAY] = node_id


static func playing_of(state: GameState) -> String:
	return str(state.flags.get(FLAG_PLAY, ""))


static func background_id(state: GameState) -> String:
	var im := catalog(state)
	var cg := str(im.get("cg", ""))
	if cg != "":
		return cg
	return str(im.get("background", ""))


static func home_id(state: GameState) -> String:
	var h := str(catalog(state).get("home", "inn"))
	return h if h in HOMES else "inn"


static func home_label(state: GameState) -> String:
	return str(HOME_LABEL.get(home_id(state), "据点"))


static func shop_id(state: GameState) -> String:
	return str(catalog(state).get("shop", ""))


static func slot_label(slot: String) -> String:
	return str(SLOT_LABEL.get(slot, slot))


static func kind_labels(kinds: Array) -> String:
	var out: PackedStringArray = []
	for k in kinds:
		out.append(str(KIND_LABEL.get(str(k), k)))
	return " · ".join(out)


static func is_female(pack: ContentPack, cid: String) -> bool:
	if cid == "pc":
		return false
	var c := pack.character(cid)
	return not c.is_empty() and str(c.get("sex", "female")) != "male"


## Catalog node ids (talk / erotic / skit). Used as extra reachability roots.
static func catalog_node_ids(chapter: Dictionary) -> Array:
	var out: Array = []
	var im = chapter.get("intermission", {})
	if not im is Dictionary:
		return out
	for row in im.get("talks", []):
		_append_id(out, row.get("node", ""))
	for row in im.get("erotic", []):
		_append_id(out, row.get("node", ""))
	for row in im.get("skits", []):
		_append_id(out, row.get("node", ""))
	return out


static func _append_id(out: Array, nid) -> void:
	var s := str(nid)
	if s != "" and not s in out:
		out.append(s)


static func is_catalog_node(state: GameState, node_id: String) -> bool:
	return node_id != "" and node_id in catalog_node_ids(state.pack.chapter(state.chapter_id))


static func talks(state: GameState) -> Array:
	return _open_rows(state, catalog(state).get("talks", []), false)


static func erotic(state: GameState) -> Array:
	return _open_rows(state, catalog(state).get("erotic", []), true)


static func skits(state: GameState) -> Array:
	return _open_rows(state, catalog(state).get("skits", []), true)


## 侍奉 modules for a companion: erotic rows whose kinds include service.
static func service_for(state: GameState, companion_id: String) -> Array:
	var out: Array = []
	for row in erotic(state):
		if str(row.get("partner", row.get("companion", ""))) != companion_id:
			continue
		if "service" in row.get("kinds", []):
			out.append(row)
	return out


static func _open_rows(state: GameState, rows, unique: bool) -> Array:
	var out: Array = []
	if not rows is Array:
		return out
	for row in rows:
		if not row is Dictionary:
			continue
		if not Effects.check_all(state, row.get("requires", [])):
			continue
		var pid := str(row.get("partner", row.get("companion", "")))
		if pid != "" and not is_female(state.pack, pid):
			continue
		if unique and bool(state.flags.get(USED_PREFIX + str(row.get("id", "")), false)):
			continue
		out.append(row)
	return out


static func mark_used(state: GameState, entry_id: String) -> void:
	if entry_id != "":
		state.flags[USED_PREFIX + entry_id] = true


static func rested(state: GameState) -> bool:
	return bool(state.flags.get(FLAG_RESTED, false))


static func mark_rested(state: GameState) -> void:
	state.flags[FLAG_RESTED] = true


## Combo key for non-repeat: partner + kinds + setting inside one chapter.
static func combo_key(row: Dictionary) -> String:
	var kinds: Array = row.get("kinds", []).duplicate()
	kinds.sort()
	return "%s|%s|%s" % [str(row.get("partner", row.get("companion", ""))), ",".join(kinds), str(row.get("setting", ""))]
