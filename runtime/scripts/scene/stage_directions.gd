class_name StageDirections
extends RefCounted
## Packages short ADV 动作 / stage directions / 短旁白 into the related spoken box.
##
## Attachment rule (Drive `Name（动作）：台词`, proximity + speaker context):
## 1. Only a *complete* parenthetical beat — text that starts with （ and ends with ） —
##    and is at most STAGE_MAX characters after stripping those wraps, counts as a
##    stage direction. Title cards, `（场景…`, 切镜/画面, incomplete split-scene
##    chunks, and long cinematic 旁白 stay their own narration boxes.
## 2. A stage direction attaches to the **next** spoken line when one is reachable
##    through a run of other stage directions (Drive writes the action *before* the
##    quote of that speaker). That is how you tell an incoming speaker's gesture
##    from the previous speaker's last word.
## 3. If there is no upcoming spoken line (end of a chain, or the next beat is a
##    long scene / choice / rest), it attaches to the **previous** spoken line as a
##    trailing beat.
## 4. SceneRunner skips absorbed direction nodes so they never occupy their own box.
##    Display strips the wrapping parentheses, never adds new ones; spoken lines
##    stay normal weight and size.

const STAGE_MAX := 96
const LOOK := 8
const SCENE_HEAD := ["场景", "切镜", "画面", "定格", "镜头"]


static func strip_wrap(text: String) -> String:
	var t := text.strip_edges()
	if (t.begins_with("（") and t.ends_with("）")) or (t.begins_with("(") and t.ends_with(")")):
		return t.substr(1, t.length() - 2).strip_edges()
	return t


static func is_spoken(n: Dictionary) -> bool:
	if n.is_empty() or str(n.get("type", "dialogue")) != "dialogue":
		return false
	if str(n.get("presentation", "")) == "narration":
		return false
	return str(n.get("speaker", "")) != "" or str(n.get("presentation", "")) == "spoken"


static func is_stage(n: Dictionary) -> bool:
	if n.is_empty() or str(n.get("type", "dialogue")) != "dialogue":
		return false
	if is_spoken(n):
		return false
	if not n.get("choices", []).is_empty():
		return false
	var raw := str(n.get("text", "")).strip_edges()
	if raw == "" or not _complete_paren(raw):
		return false
	var inner := strip_wrap(raw)
	if inner.length() > STAGE_MAX or inner == "":
		return false
	if _is_title(inner) or _is_scene_head(inner):
		return false
	return true


static func should_skip(pack: ContentPack, n: Dictionary) -> bool:
	if pack == null or n.is_empty():
		return false
	return attach_to(pack.nodes, str(n.get("id", ""))) != ""


static func attach_to(nodes: Dictionary, nid: String) -> String:
	if nid == "" or not nodes.has(nid):
		return ""
	var n: Dictionary = nodes[nid]
	if not is_stage(n):
		return ""
	if _spoken_ahead(nodes, str(n.get("next", ""))) != "":
		return "next"
	if _spoken_behind(nodes, nid) != "":
		return "prev"
	return ""


static func collect(nodes: Dictionary, spoken_id: String) -> Dictionary:
	var before: Array = []
	var after: Array = []
	if spoken_id == "" or not nodes.has(spoken_id) or not is_spoken(nodes[spoken_id]):
		return {"before": before, "after": after}
	var pid := _previous_id(nodes, spoken_id)
	var guard := 0
	while pid != "" and guard < LOOK:
		guard += 1
		if attach_to(nodes, pid) != "next":
			break
		before.push_front(AdvReading.clean(strip_wrap(str(nodes[pid].get("text", "")))))
		pid = _previous_id(nodes, pid)
	var nid := str(nodes[spoken_id].get("next", ""))
	guard = 0
	while nid != "" and nodes.has(nid) and guard < LOOK:
		guard += 1
		if attach_to(nodes, nid) != "prev":
			break
		after.append(AdvReading.clean(strip_wrap(str(nodes[nid].get("text", "")))))
		nid = str(nodes[nid].get("next", ""))
	return {"before": before, "after": after}


static func _complete_paren(t: String) -> bool:
	return (t.begins_with("（") and t.ends_with("）")) or (t.begins_with("(") and t.ends_with(")"))


static func _is_title(t: String) -> bool:
	if t.begins_with("【") or t.begins_with("场次"):
		return true
	return t.begins_with("序章") or (t.begins_with("第") and t.contains("幕"))


static func _is_scene_head(t: String) -> bool:
	for h in SCENE_HEAD:
		if t.begins_with(h):
			return true
	return false


static func _spoken_ahead(nodes: Dictionary, start_id: String) -> String:
	var id := start_id
	for _i in LOOK:
		if id == "" or not nodes.has(id):
			return ""
		var n: Dictionary = nodes[id]
		if is_spoken(n):
			return id
		if not is_stage(n):
			return ""
		id = str(n.get("next", ""))
	return ""


static func _spoken_behind(nodes: Dictionary, nid: String) -> String:
	var id := _previous_id(nodes, nid)
	for _i in LOOK:
		if id == "" or not nodes.has(id):
			return ""
		var n: Dictionary = nodes[id]
		if is_spoken(n):
			return id
		if not is_stage(n):
			return ""
		id = _previous_id(nodes, id)
	return ""


static func _previous_id(nodes: Dictionary, nid: String) -> String:
	if nid == "":
		return ""
	var via_choice := ""
	for id in nodes:
		var n: Dictionary = nodes[id]
		if str(n.get("next", "")) == nid:
			return id
		for ch in n.get("choices", []):
			if ch is Dictionary and str(ch.get("next", "")) == nid:
				via_choice = id
	return via_choice
