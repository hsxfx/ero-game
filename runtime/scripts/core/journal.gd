class_name Journal
extends RefCounted
## Read-only views over GameState for the journal/codex screen: quest log, bonds, faction
## standing, the good/evil track with recent deeds, and the endings gallery across chapters.
## Authored content comes from `chapters[].journal` (quests, bonds, endings); without it the
## views fall back to what the run state alone can say.

## Lower bounds, highest first.
const AFFINITY_TIERS := [[40, "交心"], [20, "信赖"], [8, "亲近"], [1, "熟识"], [-9, "冷淡"]]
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


## Companions, then NPCs, the player has met: in the party, with an affinity score, or with a
## bond line that currently holds. [{id, name, affinity, tier, in_party, companion, lines: [{kind, kind_name, title, line}]}]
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
			"tier": affinity_tier(aff), "in_party": cid in state.party_ids,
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


# --- storybook -----------------------------------------------------------------------------
# Authored threads live in `chapters[].journal.story`: [{id, kind, done, done_if, hint, show_if,
# closed_if}]. A thread is done when done_if holds; missed when closed_if holds or the chapter has
# ended without it; otherwise its hint shows while show_if holds, and it is only counted while
# it does not. Hints invite, they never tell how a thread turns out.

const THREAD_OPEN := {"main": "眼前的事", "side": "一条未走的岔路", "rumor": "未听完的闲话",
	"bond": "一段未诉的心事", "tender": "一段未曾开始的亲昵", "fork": "另一条路"}
const THREAD_MISSED := {"main": "没走到的一步", "side": "错过的岔路", "rumor": "没听完的闲话",
	"bond": "没说出口的心事", "tender": "没有发生的亲昵", "fork": "没有选的那条路"}


static func _threads(ch: Dictionary) -> Array:
	var story = _journal(ch).get("story", [])
	if story is Array and not story.is_empty():
		return story
	# No authored storybook: the quest log stands in (done quests, visible ones as open threads).
	var out: Array = []
	for q in _journal(ch).get("quests", []):
		out.append({"id": str(q.id), "kind": "main", "done": "了结了「%s」。" % str(q.title),
			"done_if": q.get("done_if", []), "closed_if": q.get("failed_if", []),
			"hint": "「%s」：%s" % [str(q.title), str(q.get("summary", ""))] if str(q.get("summary", "")) != "" else "「%s」" % str(q.title),
			"show_if": q.get("show_if", [])})
	return out


static func _thread_status(state: GameState, t: Dictionary, ended: bool) -> String:
	var done_if: Array = t.get("done_if", [])
	if not done_if.is_empty() and Effects.check_all(state, done_if):
		return "done"
	var closed_if: Array = t.get("closed_if", [])
	if ended or (not closed_if.is_empty() and Effects.check_all(state, closed_if)):
		return "missed"
	return "open" if Effects.check_all(state, t.get("show_if", [])) else "hidden"


## Scene of a node id: the part before "__" (exported packs name nodes `<scene>__<node>`).
static func _scene_of(nid: String) -> String:
	var i := nid.find("__")
	return nid.substr(0, i) if i > 0 else ""


## {scenes_seen, scenes_total, nodes_seen, nodes_total, forks}: how much of the chapter's graph
## this run has read. `forks` counts distinct unread places a read node's choices lead to.
static func coverage(state: GameState) -> Dictionary:
	var scenes := {}
	var seen_scenes := {}
	var seen := 0
	var forks := {}
	for nid in state.pack.nodes:
		var sc := _scene_of(str(nid))
		if sc != "":
			scenes[sc] = true
		if not state.seen_nodes.has(nid):
			continue
		seen += 1
		if sc != "":
			seen_scenes[sc] = true
		var choices: Array = state.pack.nodes[nid].get("choices", [])
		if choices.size() < 2:
			continue
		for c in choices:
			for o in [c, c.get("on_success", {}), c.get("on_failure", {})]:
				var to := str(o.get("next", "")) if o is Dictionary else ""
				if to != "" and state.pack.nodes.has(to) and not state.seen_nodes.has(to):
					forks[to] = true
	return {"scenes_seen": seen_scenes.size(), "scenes_total": scenes.size(), "nodes_seen": seen,
		"nodes_total": state.pack.nodes.size(), "forks": forks.size()}


## The current chapter's storybook: {title, ended, done: [{kind, text}], open: [{kind, label,
## hint}], missed: [{kind, label, hint}], hidden, coverage, archive}. `archive` holds the pages of
## chapters finished earlier in this run (archive_page), oldest first.
static func storybook(state: GameState) -> Dictionary:
	var ch := chapter(state)
	var ended := ending_reached(state, ch) != ""
	var out := {"title": str(ch.get("title", state.pack.title)), "ended": ended, "done": [], "open": [],
		"missed": [], "hidden": 0, "coverage": coverage(state), "archive": state.story_archive}
	for t in _threads(ch):
		var kind := str(t.get("kind", "side"))
		var hint := str(t.get("hint", ""))
		match _thread_status(state, t, ended):
			"done":
				if str(t.get("done", "")) != "":
					out.done.append({"kind": kind, "text": str(t.done)})
			"missed":
				out.missed.append({"kind": kind, "label": str(THREAD_MISSED.get(kind, THREAD_MISSED.side)), "hint": hint})
			"open":
				if hint != "":
					out.open.append({"kind": kind, "label": str(THREAD_OPEN.get(kind, THREAD_OPEN.side)), "hint": hint})
				else:
					out.hidden += 1
			_:
				out.hidden += 1
	return out


## A finished chapter's storybook page, kept when the run moves on to the next chapter:
## {chapter, title, ending, done: [text], missed, scenes_seen, scenes_total}.
static func archive_page(state: GameState) -> Dictionary:
	var sb := storybook(state)
	var ending := ""
	for r in endings(state):
		if r.chapter == state.chapter_id:
			ending = r.reached_title
	return {"chapter": state.chapter_id, "title": sb.title, "ending": ending,
		"done": sb.done.map(func(d): return d.text),
		"missed": sb.missed.size() + sb.open.size() + int(sb.hidden),
		"scenes_seen": sb.coverage.scenes_seen, "scenes_total": sb.coverage.scenes_total}
