class_name CampaignSmoke
extends RefCounted
## `-- --campaign-smoke` (CI): drives main.gd's smoke walk through every chained chapter.

var main: Node


func _init(p_main: Node) -> void:
	main = p_main


## Full campaign: plays the booted pack's chapter, then every pack that continues it, in a
## chain. At each boundary: a save/load round trip must restore the state exactly, then the next
## chapter must start with the created PC and the carried flags, gold, XP, inventory, party,
## levels, class skills, relationships and worn gear (manifest `start.carry`), and survive another round trip.
func run() -> void:
	SaveManager.save_dir = "user://campaign_saves"
	main._clear_saves()
	Game.new_game(42)
	var problems: Array = []
	var err: String = main._smoke_create()
	if err != "":
		problems.append(err)
	main._enter_chapter()
	var chain: Array = []
	while true:
		var r: Dictionary = main._smoke_play_chapter()
		var pid := Game.pack.id
		chain.append(pid)
		if r.has("error") or r.reason != "chapter_end":
			problems.append("%s: chapter did not finish (%s)" % [pid, r.get("error", r.get("reason", ""))])
			break
		var st := Game.state
		var pc := st.pc()
		print("campaign %s: nodes:%d fights:%d gold:%d xp:%d level:%d party:%s skills:%s relationships:%s" % [pid, r.visited, r.fights, st.gold, st.xp, pc.level, ",".join(st.party_ids), ",".join(pc.learned_skills), JSON.stringify(st.relationships)])
		var gear: int = main._smoke_gear()
		print("campaign %s: equipped %d, worn %s" % [pid, gear, JSON.stringify(st.equipment)])
		round_trip(pid + " end", problems)
		if Game.next_pack_paths().is_empty():
			break
		var prev := Game.state
		var cr := Game.continue_campaign()
		if not cr.ok:
			problems.append("%s: cannot continue (%s)" % [pid, cr.error])
			break
		for k in ["dropped_items", "dropped_party"]:
			if not cr[k].is_empty():
				problems.append("%s -> %s: %s %s" % [pid, Game.pack.id, k, cr[k]])
		main._enter_chapter()
		var settings: Node = main.get_node_or_null("/root/Settings")
		if settings != null and not is_same(Game.runner.read_log, settings.read_set(Game.pack.id)):
			problems.append("%s: runner not bound to the read log" % Game.pack.id)
		problems.append_array(carry_problems(prev, Game.state))
		round_trip(Game.pack.id + " start", problems)
		var entry := Game.pack.node(str(Game.pack.chapter(Game.state.chapter_id).get("entry_node", "")))
		var recap: Array = entry.get("choices", []).filter(func(c): return str(c.get("id", "")) == "start_imported")
		if not recap.is_empty() and not Effects.check_all(Game.state, recap[0].get("requires", [])):
			problems.append("%s: imported start is locked, the recap would ask again" % Game.pack.id)
	main._new_game()
	if Game.pack.id != chain[0]:
		problems.append("new game after %s starts in %s, not %s" % [chain[-1], Game.pack.id, chain[0]])
	elif Game.pack.locks_pc():
		if main.creation.visible:
			problems.append("main campaign opened create-character")
	elif main.creation.pack != Game.pack:
		problems.append("new game after %s starts in %s, not %s" % [chain[-1], Game.pack.id, chain[0]])
	main.creation.visible = false
	main._clear_saves()
	for p in problems:
		print("CARRY PROBLEM " + p)
	var ok: bool = problems.is_empty() and chain.size() >= 2
	print("campaign: %s" % " -> ".join(chain))
	print("CAMPAIGN OK" if ok else "CAMPAIGN FAILED")
	main.get_tree().quit(0 if ok else 1)


## Saves, loads and compares everything but playtime; the run continues from the loaded state.
func round_trip(tag: String, problems: Array) -> void:
	var before: Dictionary = JSON.parse_string(JSON.stringify(Game.state.to_save()))
	var sr := Game.save_game("campaign")
	var lr := Game.load_game("campaign") if sr.ok else sr
	if not lr.ok:
		problems.append("%s: save/load failed (%s)" % [tag, lr.error])
		return
	main._enter_chapter()
	var after: Dictionary = JSON.parse_string(JSON.stringify(Game.state.to_save()))
	for k in before:
		if k != "playtime_s" and JSON.stringify(before[k]) != JSON.stringify(after.get(k)):
			problems.append("%s: %s changed in save/load (%s -> %s)" % [tag, k, JSON.stringify(before[k]).left(160), JSON.stringify(after.get(k)).left(160)])


func carry_problems(prev: GameState, now: GameState) -> Array:
	var out: Array = []
	var tag := "%s -> %s" % [prev.pack.id, now.pack.id]
	var carry: Dictionary = now.pack.start.get("carry", {})
	for f in carry.get("flags", []):
		if prev.flags.has(f) and JSON.stringify(now.flags.get(f)) != JSON.stringify(prev.flags[f]):
			out.append("%s: flag %s is %s, was %s" % [tag, f, now.flags.get(f), prev.flags[f]])
	if not now.flags.get(prev.chapter_id + "_imported", false):
		out.append("%s: %s_imported not set" % [tag, prev.chapter_id])
	for k in ["gold", "xp"]:
		if now.get(k) != prev.get(k):
			out.append("%s: %s %s, was %s" % [tag, k, now.get(k), prev.get(k)])
	if JSON.stringify(now.pc_build) != JSON.stringify(prev.pc_build) or now.pc().name != prev.pc().name:
		out.append("%s: character-creation build not carried (PC %s, was %s)" % [tag, now.pc().name, prev.pc().name])
	if now.pc().current_class != prev.pc().current_class or JSON.stringify(now.pc().abilities) != JSON.stringify(prev.pc().abilities):
		out.append("%s: PC class/abilities %s %s, were %s %s" % [tag, now.pc().current_class, now.pc().abilities, prev.pc().current_class, prev.pc().abilities])
	if JSON.stringify(now.relationships) != JSON.stringify(prev.relationships):
		out.append("%s: relationships %s, were %s" % [tag, now.relationships, prev.relationships])
	if JSON.stringify(now.alignment) != JSON.stringify(prev.alignment):
		out.append("%s: alignment %s, was %s" % [tag, now.alignment, prev.alignment])
	if now.party_ids != prev.party_ids:
		out.append("%s: party %s, was %s" % [tag, now.party_ids, prev.party_ids])
	for iid in prev.inventory:
		if now.inventory.get(iid) != prev.inventory[iid] and not now.pack.item(iid).is_empty():
			out.append("%s: item %s x%s, was x%s" % [tag, iid, now.inventory.get(iid), prev.inventory[iid]])
	for cid in prev.equipment:
		if cid in now.party_ids and JSON.stringify(now.equipment.get(cid, {})) != JSON.stringify(prev.equipment[cid]):
			out.append("%s: %s equipment %s, was %s" % [tag, cid, now.equipment.get(cid, {}), prev.equipment[cid]])
	for cid in prev.party_ids:
		var a: Creature = prev.creatures.get(cid)
		var b: Creature = now.creatures.get(cid)
		if a == null:
			continue
		if b == null:
			out.append("%s: %s not carried" % [tag, cid])
			continue
		if a.level != b.level or a.max_hp != b.max_hp:
			out.append("%s: %s level %d / max HP %d, was %d / %d" % [tag, cid, b.level, b.max_hp, a.level, a.max_hp])
		if JSON.stringify(a.class_levels) != JSON.stringify(b.class_levels) or a.current_class != b.current_class:
			out.append("%s: %s classes %s (%s), were %s (%s)" % [tag, cid, b.class_levels, b.current_class, a.class_levels, a.current_class])
		for sk in a.learned_skills:
			if not sk in b.learned_skills:
				out.append("%s: %s lost class skill %s" % [tag, cid, sk])
	return out
