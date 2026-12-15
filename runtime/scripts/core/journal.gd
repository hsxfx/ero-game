class_name Journal
extends RefCounted
## Read-only views over GameState for the journal/codex screen: storybook, dialogue history,
## quest log, bonds, faction standing, the good/evil track with recent deeds, and the endings
## gallery across chapters.
## Authored content comes from `chapters[].journal` (quests, bonds, endings); without it the
## views fall back to what the run state alone can say. The storybook never invents plot:
## done beats and open clues are derived from seen nodes, visible map hotspots, shown choices
## and already-visible quest steps.

## Lower bounds, highest first.
const AFFINITY_TIERS := [[40, "交心"], [20, "信赖"], [8, "亲近"], [1, "熟识"], [-9, "冷淡"]]
const DEVOTED_TIER := "深爱"
const BOND_KIND := {"romance": "情缘", "bond": "羁绊", "oath": "誓约", "rift": "裂痕"}
const RECENT_DEEDS := 8
const STORYBOOK_STAGE_RANK := {"meet": 0, "party": 1, "climax": 2, "wrap": 3}
const STORY_STAGE_NAME := {"meet": "初见", "party": "同行", "climax": "高潮", "wrap": "收束"}


static func chapter(state: GameState) -> Dictionary:
	return state.pack.chapter(state.chapter_id)


static func _journal(ch: Dictionary) -> Dictionary:
	var j = ch.get("journal", {})
	return j if j is Dictionary else {}


## Ending flag of a chapter: explicit `ending_flag`, else `chapter<N>_ending` from a "chNN" id.
static func ending_flag(ch: Dictionary) -> String:
	var f := str(ch.get("ending_flag", ""))
	if f != "":
		return f
	var re := RegEx.create_from_string("^ch0*(\\d+)$")
	var m := re.search(str(ch.get("id", "")))
	return "chapter%s_ending" % m.get_string(1) if m != null else ""


static func ending_reached(state: GameState, ch: Dictionary) -> String:
	var f := ending_flag(ch)
	var v = state.flags.get(f, "") if f != "" else ""
	return str(v) if v is String else ""


# --- quest log -----------------------------------------------------------------------------

## Quests of the current chapter: [{id, title, summary, status, steps: [{text, done}]}], with
## status "active" | "done" | "failed"; active first. Hidden quests (show_if unmet) are skipped.
static func quests(state: GameState) -> Array:
	var ch := chapter(state)
	var out: Array = []
	for q in _journal(ch).get("quests", []):
		if not Effects.check_all(state, q.get("show_if", [])):
			continue
		var status := "active"
		if not q.get("failed_if", []).is_empty() and Effects.check_all(state, q.failed_if):
			status = "failed"
		elif not q.get("done_if", []).is_empty() and Effects.check_all(state, q.done_if):
			status = "done"
		var steps: Array = []
		for st in q.get("steps", []):
			if Effects.check_all(state, st.get("show_if", [])):
				steps.append({"text": str(st.text), "done": not st.get("done_if", []).is_empty() and Effects.check_all(state, st.done_if)})
		out.append({"id": str(q.id), "title": str(q.title), "summary": str(q.get("summary", "")), "status": status, "steps": steps})
	if out.is_empty() and not ch.is_empty():
		var done := ending_reached(state, ch) != ""
		out.append({"id": "_main", "title": str(ch.get("title", state.pack.title)), "summary": "把这一章走到底。", "status": "done" if done else "active", "steps": []})
	var rank := {"active": 0, "done": 1, "failed": 2}
	out.sort_custom(func(a, b): return rank[a.status] < rank[b.status])
	return out


# --- bonds and standing --------------------------------------------------------------------

static func affinity_tier(v: int) -> String:
	for t in AFFINITY_TIERS:
		if v >= int(t[0]):
			return str(t[1])
	return "疏远"


## Tier of one character: devoted retainers are always 深爱 (their floor), others by score.
static func tier_of(state: GameState, cid: String) -> String:
	if state.is_devoted(cid):
		return DEVOTED_TIER
	return affinity_tier(int(state.relationships.get(cid, 0)))


## Mood from the last affinity change; "" when nothing has moved yet.
static func mood(state: GameState, cid: String) -> String:
	if not state.moods.has(cid):
		return ""
	var d := int(state.moods[cid])
	var devoted := state.is_devoted(cid)
	if d <= -5:
		return "气得发抖，却还是跟着你" if devoted else "怒气未消"
	if d < 0:
		return "心里有疙瘩，嘴上不说" if devoted else "心存芥蒂"
	if d >= 4:
		return "满心欢喜"
	return "心情不错"


## Companions, then NPCs, the player has met: in the party, with an affinity score, or with a
## bond line that currently holds. [{id, name, affinity, tier, mood, devoted, in_party, companion, lines: [{kind, kind_name, title, line}]}]
static func bonds(state: GameState) -> Array:
	var authored: Dictionary = _journal(chapter(state)).get("bonds", {})
	var out: Array = []
	var ids: Array = state.party_ids.slice(1)
	for c in state.pack.characters_of_kind("companion") + state.pack.characters_of_kind("npc"):
		if not c.id in ids and (state.relationships.has(c.id) or authored.has(c.id)):
			ids.append(c.id)
	for cid in ids:
		var lines: Array = []
		for b in authored.get(cid, []):
			if Effects.check_all(state, b.get("requires", [])):
				var kind := str(b.get("kind", "bond"))
				lines.append({"kind": kind, "kind_name": str(BOND_KIND.get(kind, "羁绊")), "title": str(b.get("title", "")), "line": str(b.line)})
		var aff := int(state.relationships.get(cid, 0))
		if lines.is_empty() and not cid in state.party_ids and not state.relationships.has(cid):
			continue
		out.append({"id": cid, "name": str(state.pack.character(cid).get("name", cid)), "affinity": aff,
			"tier": tier_of(state, cid), "mood": mood(state, cid), "devoted": state.is_devoted(cid), "in_party": cid in state.party_ids,
			"companion": str(state.pack.character(cid).get("kind", "")) == "companion", "lines": lines})
	return out


## [{id, name, value, tier, description}] for every faction of the pack.
static func factions(state: GameState) -> Array:
	var out: Array = []
	for fid in state.pack.factions:
		var f: Dictionary = state.pack.factions[fid]
		var v := int(state.reputation.get(fid, 0))
		out.append({"id": fid, "name": str(f.get("name", fid)), "value": v, "tier": Morality.rep_tier(v), "description": str(f.get("description", ""))})
	return out


# --- moral track ---------------------------------------------------------------------------

## {value, alignment, tendency, deeds: newest first [{text, delta, chapter}]}
static func moral(state: GameState) -> Dictionary:
	var deeds: Array = state.deeds.slice(maxi(0, state.deeds.size() - RECENT_DEEDS))
	deeds.reverse()
	return {"value": int(state.alignment.get("good_evil", 0)), "alignment": state.alignment_name(),
		"tendency": Zh.track(state.tendency()), "deeds": deeds}


## 0..1 position of a good/evil value on the meter (evil left, good right).
static func meter(value: int) -> float:
	return clampf((float(value) + Morality.LIMIT) / (2.0 * Morality.LIMIT), 0.0, 1.0)


# --- endings gallery -----------------------------------------------------------------------

## One row per chapter, earlier packs first: {chapter, title, reached, reached_title, entries:
## [{value, title, line, path, reached}]}. Unreached endings keep their path but hide their text.
static func endings(state: GameState) -> Array:
	var chapters: Array = []
	for c in state.pack.chain_chapters:
		chapters.append(c.chapter)
	for cid in state.pack.chapters:
		chapters.append(state.pack.chapters[cid])
	var out: Array = []
	for ch in chapters:
		var reached := ending_reached(state, ch)
		var entries: Array = []
		var reached_title := ""
		for e in _journal(ch).get("endings", []):
			var hit := str(e.value) == reached
			if hit:
				reached_title = str(e.title)
			entries.append({"value": str(e.value), "title": str(e.title), "line": str(e.get("line", "")), "path": str(e.get("path", "any")), "reached": hit})
		if reached != "" and reached_title == "":
			entries.append({"value": reached, "title": "已达成的结局", "line": "", "path": "any", "reached": true})
			reached_title = "已达成的结局"
		out.append({"chapter": str(ch.get("id", "")), "title": str(ch.get("title", "")), "reached": reached, "reached_title": reached_title, "entries": entries})
	return out


# --- dialogue history ----------------------------------------------------------------------

## Newest first. Each entry is a dict with kind "line" | "choice" | "note".
static func dialogue_history(state: GameState) -> Array:
	var out: Array = state.dialogue_log.duplicate(true)
	out.reverse()
	return out


# --- storybook (done beats, open clues, protagonist-POV people) -----------------------------

## {done, clues, people}. Done/clues never include unseen node text, hidden quests, or
## hotspots whose requires have not passed. people[].pov is the PC's current belief:
## characters[].storybook / `_studio/storybook.json` (meet/party/climax/wrap), else a derived memory.
## Never bios, secrets, or unseen nodes.
static func storybook(state: GameState) -> Dictionary:
	return {"done": _story_done(state), "clues": _story_clues(state), "people": people(state)}


## Characters the PC has actually met, with a POV intro for the current story stage.
## [{id, name, pov, stage, kind, affinity, tier, in_party, companion}]
static func people(state: GameState) -> Array:
	var by := {}
	for b in bonds(state):
		by[b.id] = b
	for cid in _heard_ids(state):
		if by.has(cid):
			continue
		var d: Dictionary = state.pack.character(cid)
		if d.is_empty() or str(d.get("kind", "")) in ["pc", "monster"]:
			continue
		var aff := int(state.relationships.get(cid, 0))
		by[cid] = {"id": cid, "name": str(d.get("name", cid)), "affinity": aff, "tier": affinity_tier(aff),
			"in_party": cid in state.party_ids, "companion": str(d.get("kind", "")) == "companion", "lines": []}
	var out: Array = []
	for cid in by:
		var p: Dictionary = by[cid].duplicate(true)
		var st := _current_stage(state, str(cid))
		var pov := str(st.get("pov", "")).strip_edges()
		if pov == "":
			pov = _derived_pov(state, str(cid), p)
		p.pov = pov
		p.stage = str(st.get("stage", st.get("id", st.get("flag", ""))))
		p.stage_name = str(STORY_STAGE_NAME.get(p.stage, p.stage))
		p.kind = str(st.get("kind", p.stage))
		out.append(p)
	out.sort_custom(func(a, b):
		if a.in_party != b.in_party:
			return a.in_party
		return str(a.name) < str(b.name))
	return out


static func _story_done(state: GameState) -> Array:
	var out: Array = []
	var seen := {}
	for row in endings(state):
		if str(row.get("reached", "")) == "":
			continue
		_story_add(out, seen, "chapter", str(row.title), str(row.get("reached_title", "")))
	for q in quests(state):
		if q.id == "_main" and q.status != "done":
			continue
		if q.status == "done":
			_story_add(out, seen, "quest", str(q.title), str(q.get("summary", "")))
		elif q.status == "active":
			for st in q.steps:
				if st.done:
					_story_add(out, seen, "step", str(st.text), str(q.title))
	var ch := chapter(state)
	if state.pack.is_adv():
		for e in state.dialogue_log:
			if str(e.get("kind", "")) != "line":
				continue
			var nid := str(e.get("node", ""))
			var n: Dictionary = state.pack.node(nid) if nid != "" else {}
			if n.is_empty() or str(n.get("type", "")) in ["end", "switch"]:
				continue
			var who := str(e.get("name", "")).strip_edges()
			var snippet := _snippet(str(e.get("text", "")), 36)
			if snippet == "":
				continue
			_story_add(out, seen, "beat", snippet, who)
	else:
		for h in ch.get("map", {}).get("hotspots", []):
			var nid := str(h.get("node", ""))
			if nid == "" or not state.seen_nodes.has(nid):
				continue
			var label := str(h.get("label", h.get("id", "")))
			_story_add(out, seen, "place", label, _node_memory(state, nid))
	for e in state.dialogue_log:
		if str(e.get("kind", "")) == "note" and str(e.get("text", "")).strip_edges() != "":
			_story_add(out, seen, "note", str(e.text), "")
	for d in state.deeds:
		_story_add(out, seen, "deed", str(d.get("text", "")), "")
	return out


static func _story_clues(state: GameState) -> Array:
	var out: Array = []
	var seen := {}
	for q in quests(state):
		if q.status != "active" or q.id == "_main":
			continue
		var any_open := false
		for st in q.steps:
			if not st.done:
				any_open = true
				_story_add(out, seen, "step", str(st.text), str(q.title))
		if not any_open and q.steps.is_empty():
			_story_add(out, seen, "quest", str(q.title), str(q.get("summary", "")))
	var ch := chapter(state)
	var visitable := {}
	if state.pack.is_adv():
		for nid in state.seen_nodes:
			var n: Dictionary = state.pack.node(str(nid))
			if n.is_empty() or str(n.get("type", "")) in ["end", "switch"]:
				continue
			visitable[str(nid)] = _node_memory(state, str(nid))
	else:
		for h in ch.get("map", {}).get("hotspots", []):
			if not Effects.check_all(state, h.get("requires", [])):
				continue
			var nid := str(h.get("node", ""))
			var label := str(h.get("label", h.get("id", "")))
			visitable[nid] = label
			if nid == "" or state.seen_nodes.has(nid):
				continue
			_story_add(out, seen, "place", label, "还没走近")
	for miss in _open_missed_choices(state, visitable):
		_story_add(out, seen, "choice", miss.title, miss.detail)
	return out


## Shown choices on a still-reachable visited hotspot that the PC has never taken.
static func _open_missed_choices(state: GameState, visitable: Dictionary) -> Array:
	var taken := {}
	var offered := {}
	for e in state.dialogue_log:
		var nid := str(e.get("node", ""))
		if nid == "":
			continue
		if str(e.get("kind", "")) == "choice":
			if not taken.has(nid):
				taken[nid] = {}
			var key := str(e.get("choice_id", ""))
			if key == "":
				key = str(e.get("text", ""))
			taken[nid][key] = true
			taken[nid][str(e.get("text", ""))] = true
		elif str(e.get("kind", "")) == "line":
			var off = e.get("offered", [])
			if off is Array and not off.is_empty():
				offered[nid] = off
	var out: Array = []
	for nid in visitable:
		if not state.seen_nodes.has(nid):
			continue
		var got: Dictionary = taken.get(nid, {})
		for o in offered.get(nid, []):
			var oid := str(o.get("id", ""))
			var text := str(o.get("text", "")).strip_edges()
			if text == "":
				continue
			if got.has(oid) or got.has(text):
				continue
			out.append({"title": "当时没有选：%s" % text, "detail": str(visitable[nid])})
	return out


static func _story_add(out: Array, seen: Dictionary, kind: String, title: String, detail: String) -> void:
	var t := title.strip_edges()
	if t == "" or seen.has(t):
		return
	seen[t] = true
	out.append({"kind": kind, "title": t, "detail": detail.strip_edges()})


static func _heard_ids(state: GameState) -> Array:
	var ids: Array = []
	for e in state.dialogue_log:
		var sp := str(e.get("speaker", ""))
		if sp != "" and not sp in ids:
			ids.append(sp)
	for nid in state.seen_nodes:
		var sp := str(state.pack.node(str(nid)).get("speaker", ""))
		if sp != "" and not sp in ids:
			ids.append(sp)
	return ids


static func _portrait_stages(state: GameState, cid: String) -> Array:
	var out: Array = []
	for st in state.pack.character(cid).get("storybook", []):
		out.append(_as_storybook_stage(st))
	if out.is_empty():
		for e in state.pack.storybook.get("entries", []):
			if str(e.get("character_id", "")) != cid:
				continue
			for st in e.get("intros", []):
				out.append(_as_storybook_stage(st))
	for c in state.pack.chain_chapters:
		var p = _journal(c.chapter).get("portraits", {})
		if p is Dictionary and p.has(cid):
			for st in p[cid]:
				out.append(_as_storybook_stage(st))
	var cur = _journal(chapter(state)).get("portraits", {})
	if cur is Dictionary and cur.has(cid):
		for st in cur[cid]:
			out.append(_as_storybook_stage(st))
	for st in state.pack.character(cid).get("story_stages", []):
		out.append(_as_storybook_stage(st))
	return out


## Map studio `stage`/`text` (and legacy portraits `id`/`pov`) onto one journal stage dict.
static func _as_storybook_stage(st) -> Dictionary:
	if not st is Dictionary:
		return {}
	var text := str(st.get("text", st.get("pov", ""))).strip_edges()
	var stage := str(st.get("stage", st.get("id", st.get("kind", ""))))
	return {
		"id": stage,
		"stage": stage,
		"kind": str(st.get("kind", stage)),
		"pov": text,
		"flag": str(st.get("flag", "")),
		"requires": _norm_storybook_requires(st.get("requires", [])),
	}


## Compiler emits a runtime requirement array; `_studio/storybook.json` still has IR `{flag, eq}`.
static func _norm_storybook_requires(raw) -> Array:
	if raw is Array:
		var out: Array = []
		for r in raw:
			out.append_array(_norm_storybook_requires(r))
		return out
	if not raw is Dictionary:
		return []
	if str(raw.get("kind", "")) != "":
		return [raw]
	if raw.has("flag"):
		if raw.get("eq", true) == false:
			return [{"kind": "not_flag", "flag": str(raw.flag)}]
		return [{"kind": "flag", "flag": str(raw.flag)}]
	return []


## Highest matching stage wins (meet → party → climax → wrap). Untyped stages: last match.
static func _current_stage(state: GameState, cid: String) -> Dictionary:
	var hit := {}
	var rank := -1
	for st in _portrait_stages(state, cid):
		if not st is Dictionary or not _stage_active(state, st) or str(st.get("pov", "")).strip_edges() == "":
			continue
		var r := int(STORYBOOK_STAGE_RANK.get(str(st.get("stage", "")), -1))
		if r >= rank:
			rank = r
			hit = st
	return hit


static func _stage_active(state: GameState, st: Dictionary) -> bool:
	var reqs: Array = st.get("requires", []).duplicate()
	var flag := str(st.get("flag", ""))
	if flag != "":
		reqs.append({"kind": "flag", "flag": flag})
	return reqs.is_empty() or Effects.check_all(state, reqs)


static func _derived_pov(state: GameState, cid: String, person: Dictionary) -> String:
	var parts: Array = []
	if person.get("in_party", false):
		parts.append("与你同行。")
	if int(person.get("affinity", 0)) != 0:
		parts.append("眼下你们的关系是%s。" % person.get("tier", affinity_tier(int(person.affinity))))
	for l in person.get("lines", []):
		var title := str(l.get("title", "")).strip_edges()
		if title != "":
			parts.append("你记得你们之间的「%s」。" % title)
	var first := ""
	var last := ""
	for e in state.dialogue_log:
		if str(e.get("kind", "")) != "line" or str(e.get("speaker", "")) != cid:
			continue
		var t := str(e.get("text", "")).strip_edges()
		if t == "":
			continue
		if first == "":
			first = t
		last = t
	if first != "":
		parts.append("初见时你听见：%s" % _snippet(first))
	if last != "" and last != first:
		parts.append("最近一次，你听见：%s" % _snippet(last))
	if parts.is_empty():
		return "你已经见过%s。" % person.get("name", cid)
	return " ".join(parts)


static func _node_memory(state: GameState, nid: String) -> String:
	var n: Dictionary = state.pack.node(nid)
	var text := _plain(state, str(n.get("text", ""))).strip_edges()
	if text == "":
		return "已经去过"
	return _snippet(text)


static func _plain(state: GameState, text: String) -> String:
	var out := text
	var pc := state.pc()
	if pc != null:
		out = out.replace("{pc}", pc.name)
	for cid in state.pack.characters:
		if out.contains("{" + cid + "}"):
			out = out.replace("{" + cid + "}", str(state.pack.character(cid).get("name", cid)))
	return out


static func _snippet(text: String, n := 48) -> String:
	var s := text.strip_edges().replace("\n", " ")
	for sep in ["。", "！", "？"]:
		var i := s.find(sep)
		if i >= 0 and i < n:
			return s.substr(0, i + 1)
	if s.length() <= n:
		return s
	return s.substr(0, n) + "……"
