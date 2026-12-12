class_name Journal
extends RefCounted
## Read-only views over GameState for the journal/codex screen: quest log, bonds, faction
## standing, the good/evil track with recent deeds, and the endings gallery across chapters.
## Authored content comes from `chapters[].journal` (quests, bonds, endings); without it the
## views fall back to what the run state alone can say.

## Lower bounds, highest first.
const AFFINITY_TIERS := [[40, "交心"], [20, "信赖"], [8, "亲近"], [1, "熟识"], [-9, "冷淡"]]
const DEVOTED_TIER := "深爱"
const BOND_KIND := {"romance": "情缘", "bond": "羁绊", "oath": "誓约", "rift": "裂痕"}
const RECENT_DEEDS := 8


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
