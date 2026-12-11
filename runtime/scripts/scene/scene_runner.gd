class_name SceneRunner
extends RefCounted
## Walks the pack's node graph. UI-agnostic: UI reads view() and calls choose()/resolve_combat().
##
## Intimate nodes are part of the main flow (no toggle). Each option may cost stamina,
## may require a check, and always resolves into numeric effects (charm, stamina,
## modifiers, affinity...). See docs/runtime/rules-house.md.

signal node_changed(view: Dictionary)
signal combat_requested(encounter_id: String, node: Dictionary)
signal ended(reason: String)
signal lines_emitted(lines: Array)

## House rule: affinity at or above this gives advantage on checks inside intimate scenes.
const INTIMACY_AFFINITY_ADV := 10

var last_plan := {}
var state: GameState
var dice: Dice
var node := {}
var last_check := {}
var active := false


func _init(p_state: GameState, p_dice: Dice) -> void:
	state = p_state
	dice = p_dice


func start(node_id: String) -> void:
	active = true
	_enter(node_id)


func _enter(node_id: String) -> void:
	if node_id == "":
		_finish("map")
		return
	node = state.pack.node(node_id)
	if node.is_empty():
		push_warning("Missing node %s" % node_id)
		_finish("map")
		return
	state.node_id = node_id
	state.seen_nodes[node_id] = true
	state.mark_rules(node.get("rules_refs", []))
	var lines := Effects.apply_all(state, node.get("effects", []), dice)
	if not lines.is_empty():
		lines_emitted.emit(lines)
	match str(node.get("type", "dialogue")):
		"combat":
			state.mark_rules(["combat_turns"])
			node_changed.emit(view())
			combat_requested.emit(str(node.encounter), node)
			return
		"rest":
			var r := Effects.apply_all(state, [{"kind": "rest", "type": str(node.get("rest", "long"))}], dice)
			lines_emitted.emit(r)
		"intimate":
			state.mark_rules(["house_intimacy"])
		"end":
			state.flags["chapter_complete:" + state.chapter_id] = true
	node_changed.emit(view())


func _finish(reason: String) -> void:
	active = false
	state.node_id = ""
	for c in state.party():
		c.expire("scene")
	ended.emit(reason)


func fmt(text: String) -> String:
	var out := text
	var pc := state.pc()
	if pc != null:
		out = out.replace("{pc}", pc.name)
	for cid in state.pack.characters:
		if out.contains("{" + cid + "}"):
			out = out.replace("{" + cid + "}", str(state.pack.characters[cid].get("name", cid)))
	return out


func _choices_raw() -> Array:
	var t := str(node.get("type", "dialogue"))
	if t == "check":
		var c: Dictionary = node.check
		return [{"id": "_roll", "text": "Roll %s" % check_label(c), "check": c,
			"on_success": node.get("on_success", {}), "on_failure": node.get("on_failure", {})}]
	if t == "moral":
		return [{"id": "_moral", "text": str(node.get("roll_text", "Follow your conscience")) + "  [moral die]",
			"moral": node.get("moral", {}), "moral_branches": node.get("moral_branches", {})}]
	var list: Array = node.get("choices", [])
	if list.is_empty() and t != "combat":
		return [{"id": "_continue", "text": "End" if t == "end" else "Continue", "next": node.get("next", "")}]
	return list


func check_label(c: Dictionary) -> String:
	var dc := Srd.resolve_dc(c.get("dc", 10))
	var what := ""
	if c.has("save"):
		what = "%s save" % Srd.ABILITY_NAMES[str(c.save)]
	elif str(c.get("skill", "")) != "":
		what = str(c.skill).replace("_", " ").capitalize()
	else:
		what = Srd.ABILITY_NAMES.get(str(c.get("ability", "")), "Ability") + " check"
	if c.get("passive", false):
		what = "Passive " + what
	if c.has("moral"):
		return "%s DC %d + moral die" % [what, dc]
	return "%s DC %d" % [what, dc]


func view() -> Dictionary:
	var choices: Array = []
	var i := 0
	for ch in _choices_raw():
		var enabled := true
		var reason := ""
		if not Effects.check_all(state, ch.get("requires", [])):
			if ch.get("hidden_if_locked", false):
				i += 1
				continue
			enabled = false
			reason = str(ch.get("locked_text", "Requirements not met"))
		var group := str(ch.get("exclusive", ""))
		if group != "" and state.exclusive.has(group) and str(state.exclusive[group]) != str(ch.get("id", "")):
			if ch.get("hidden_if_locked", true):
				i += 1
				continue
			enabled = false
			reason = "Path closed by an earlier choice"
		var cost := int(ch.get("stamina_cost", 0))
		if cost > 0 and state.pc().stamina < cost:
			enabled = false
			reason = "Needs %d stamina" % cost
		var label := fmt(str(ch.get("text", "...")))
		if ch.has("check") and ch.get("id", "") != "_roll":
			label += "  [%s]" % check_label(ch.check)
		elif ch.has("moral") and ch.get("id", "") != "_moral":
			label += "  [moral die]"
		if cost > 0:
			label += "  [-%d stamina]" % cost
		choices.append({"index": i, "text": label, "enabled": enabled, "reason": reason})
		i += 1
	var speaker := str(node.get("speaker", ""))
	return {
		"id": node.get("id", ""), "type": node.get("type", "dialogue"),
		"speaker": speaker, "speaker_name": state.pack.character(speaker).get("name", "") if speaker != "" else "",
		"portrait": node.get("portrait", (state.pack.character_art_id(speaker, "portrait", "blush" if str(node.get("type", "")) == "intimate" else "")) if speaker != "" else ""),
		"background": node.get("background", ""),
		"text": fmt(str(node.get("text", ""))), "choices": choices,
		"tags": node.get("tags", []), "participants": node.get("participants", []),
		"last_check": last_check,
		"alignment": state.alignment_name(),
	}


func _check_actor(c: Dictionary) -> Creature:
	var who := str(c.get("actor", "pc"))
	if who == "party_best":
		var best: Creature = state.pc()
		var ab := str(c.get("ability", Srd.skill_ability(str(c.get("skill", "")))))
		var best_v := -99
		for m in state.party():
			if not m.is_conscious():
				continue
			var v: int = RulesChecks.check_bonus(m, ab, str(c.get("skill", ""))).total
			if v > best_v:
				best_v = v
				best = m
		return best
	var cr := state.creature(who)
	return cr if cr != null else state.pc()


func roll_check(c: Dictionary) -> Dictionary:
	var dc := Srd.resolve_dc(c.get("dc", 10))
	var skill := str(c.get("skill", ""))
	var ability := str(c.get("ability", Srd.skill_ability(skill)))
	var opts := {"advantage": c.get("advantage", false), "disadvantage": c.get("disadvantage", false)}
	if str(node.get("type", "")) == "intimate":
		for p in node.get("participants", []):
			if p != "pc" and p != state.pc_id() and int(state.relationships.get(p, 0)) >= INTIMACY_AFFINITY_ADV:
				opts.advantage = true
				opts.advantage_source = "Affinity"
	if ability == "cha":
		var target := str(c.get("target", node.get("speaker", "")))
		if target != "" and target != state.pc_id():
			opts.bonus_parts = Morality.social_parts(state, state.pack.character(target))
			if not opts.bonus_parts.is_empty():
				state.mark_rules(["house_reputation", "house_morality"])
	var r: Dictionary
	if c.has("save"):
		r = RulesChecks.saving_throw(_check_actor(c), str(c.save), dc, dice, opts)
	elif c.get("group", false):
		r = RulesChecks.group_check(state.party().filter(func(m): return m.is_conscious()), ability, skill, dc, dice)
		r.total = r.successes
		r.dc = dc
	elif c.get("passive", false):
		var actor := _check_actor(c)
		var ps := RulesChecks.passive_score(actor, ability, skill)
		r = {"type": "passive", "actor": actor.id, "ability": ability, "skill": skill, "total": ps, "dc": dc,
			"success": ps >= dc, "rule_refs": ["passive_checks"]}
	else:
		r = RulesChecks.ability_check(_check_actor(c), ability, skill, dc, dice, opts)
	state.mark_rules(r.get("rule_refs", []))
	last_check = r
	return r


func describe_check(r: Dictionary) -> String:
	match str(r.get("type", "")):
		"group":
			return "Group check: %d/%d succeeded -> %s" % [r.successes, r.results.size(), "SUCCESS" if r.success else "FAILURE"]
		"passive":
			return "Passive %s: %d vs DC %d -> %s" % [str(r.skill if r.skill != "" else r.ability).capitalize(), r.total, r.dc, "SUCCESS" if r.success else "FAILURE"]
	var who := state.creature(str(r.actor))
	return "%s — %s" % [who.name if who else "", RulesChecks.describe(r)]


## Resolves the choice at view index. Returns {"lines": [...], "check": {...}}.
func choose(view_index: int) -> Dictionary:
	var v := view()
	if view_index < 0 or view_index >= v.choices.size() or not v.choices[view_index].enabled:
		return {"lines": [], "error": "invalid choice"}
	var ch: Dictionary = _choices_raw()[v.choices[view_index].index]
	var lines: Array[String] = []
	var is_intimate := str(node.get("type", "")) == "intimate"
	var cost := int(ch.get("stamina_cost", 0))
	if cost != 0:
		lines.append_array(Effects.apply_all(state, [{"kind": "stat", "target": "pc", "stat": "stamina", "delta": -cost}], dice))
		for p in node.get("participants", []) if is_intimate else []:
			if p != "pc" and p in state.party_ids:
				Effects.apply(state, {"kind": "stat", "target": p, "stat": "stamina", "delta": -cost}, dice)
	if str(ch.get("exclusive", "")) != "":
		state.exclusive[str(ch.exclusive)] = str(ch.id)
	lines.append_array(Effects.apply_all(state, ch.get("effects", []), dice))
	var nxt := str(ch.get("next", ""))
	var result := {}
	if ch.has("check"):
		result = roll_check(ch.check)
		lines.append(describe_check(result))
		var o: Dictionary = ch.get("on_success", {}) if result.success else ch.get("on_failure", {})
		if ch.check.has("moral") or o.has("moral_branches"):
			result.moral = MoralDie.roll(state, ch.check.get("moral", {}), dice, _check_actor(ch.check))
			lines.append(MoralDie.describe(result.moral))
		nxt = _apply_outcome(o, result.get("moral", {}), lines, nxt)
	elif ch.has("moral") or ch.has("moral_branches"):
		result = {"type": "moral", "moral": MoralDie.roll(state, ch.get("moral", {}), dice)}
		lines.append(MoralDie.describe(result.moral))
		nxt = _apply_outcome({"moral_branches": ch.get("moral_branches", {})}, result.moral, lines, nxt)
		last_check = result
	# A refusal means the scene didn't happen: no afterglow, no tag tally.
	if is_intimate and str(ch.get("role", "")) != "refuse":
		var tags: Dictionary = state.flags.get("_intimacy_tags", {})
		for t in node.get("tags", []):
			tags[t] = int(tags.get(t, 0)) + 1
		state.flags["_intimacy_tags"] = tags
		lines.append_array(Effects.apply_all(state, node.get("afterglow", []), dice))
	if not lines.is_empty():
		lines_emitted.emit(lines)
	for l in lines:
		state.add_journal(l)
	if str(node.get("type", "")) == "end" and nxt == "":
		_finish("chapter_end")
	else:
		_enter(nxt)
	return {"lines": lines, "check": result}


## Applies an outcome, then the moral branch inside it (if a moral roll happened). Returns next node id.
## Branch fallback order: exact branch -> "grey" -> nothing.
func _apply_outcome(o: Dictionary, moral: Dictionary, lines: Array[String], nxt: String) -> String:
	if o.has("text"):
		lines.append(fmt(str(o.text)))
	lines.append_array(Effects.apply_all(state, o.get("effects", []), dice))
	nxt = str(o.get("next", nxt))
	var branches: Dictionary = o.get("moral_branches", {})
	if not moral.is_empty() and not branches.is_empty():
		var b: Dictionary = branches.get(moral.branch, branches.get("grey", {}))
		if b.has("text"):
			lines.append(fmt(str(b.text)))
		lines.append_array(Effects.apply_all(state, b.get("effects", []), dice))
		nxt = str(b.get("next", nxt))
	return nxt


static func build_enemies(pack: ContentPack, enc: Dictionary) -> Array:
	return build_roster(pack, enc.get("monsters", []))


## Creatures for a roster entry list ({ref, count, arrives_round}). Ids get #n suffixes
## when a ref appears more than once across the whole roster; each creature remembers
## its arrival round in data._arrives_round.
static func build_roster(pack: ContentPack, monsters: Array) -> Array:
	var totals := {}
	for m in monsters:
		totals[str(m.ref)] = int(totals.get(str(m.ref), 0)) + int(m.get("count", 1))
	var seen := {}
	var out: Array = []
	for m in monsters:
		var ref := str(m.ref)
		var base := pack.character(ref)
		for _i in int(m.get("count", 1)):
			var c := Creature.from_dict(base)
			var k := int(seen.get(ref, 0))
			seen[ref] = k + 1
			if int(totals[ref]) > 1:
				c.id = "%s#%d" % [base.get("id", ref), k + 1]
				c.name = "%s %s" % [base.get("name", ref), char(65 + k)]
			c.faction = "hostile"
			c.data["_arrives_round"] = maxi(int(m.get("arrives_round", 1)), 1)
			out.append(c)
	return out


## Roster plan for an encounter. `staged` (waves, surrender, companion variants) wins
## over the flat `monsters` list; the first variant whose requires pass replaces it.
static func encounter_plan(state: GameState, enc: Dictionary) -> Dictionary:
	var plan := {"monsters": enc.get("monsters", []), "surrender": {}, "variant": ""}
	var st: Dictionary = enc.get("staged", {})
	if st.is_empty():
		return plan
	plan.monsters = st.get("monsters", plan.monsters)
	plan.surrender = st.get("surrender", {})
	for v in st.get("variants", []):
		if state != null and Effects.check_all(state, v.get("requires", [])):
			plan.monsters = v.get("monsters", plan.monsters)
			plan.surrender = v.get("surrender", plan.surrender)
			plan.variant = str(v.get("id", ""))
			break
	return plan


func make_combat() -> Combat:
	var enc := state.pack.encounter(str(node.get("encounter", "")))
	last_plan = encounter_plan(state, enc)
	var cb := Combat.new(dice)
	var roster := build_roster(state.pack, last_plan.monsters)
	cb.setup(state.party().filter(func(c): return not c.dead), roster.filter(func(c): return int(c.data._arrives_round) <= 1), enc)
	for c in roster:
		if int(c.data._arrives_round) > 1:
			cb.add_reinforcement(c, int(c.data._arrives_round))
	cb.surrender_rule = last_plan.surrender
	cb.companion_modes = state.companion_modes
	cb.inventory = state.inventory
	cb.item_defs = state.pack.items
	return cb


## Called by UI after a combat node's fight ends.
func resolve_combat(outcome: String) -> Array[String]:
	var lines: Array[String] = []
	var enc := state.pack.encounter(str(node.get("encounter", "")))
	var o: Dictionary
	if outcome == "victory" or outcome == "surrender":
		o = node.get("on_victory", {}).duplicate(true)
		if outcome == "surrender" and str(last_plan.get("surrender", {}).get("next", "")) != "":
			o.next = str(last_plan.surrender.next)
		lines.append_array(Effects.apply_all(state, enc.get("rewards", []), dice))
		var xp := int(enc.get("xp", 0))
		if xp > 0:
			lines.append_array(Effects.apply_all(state, [{"kind": "xp", "amount": xp}], dice))
	else:
		o = node.get("on_defeat", {})
		# Story continuity: a lost fight is never a game over; the party comes to at 1 HP.
		for c in state.party():
			if c.hp <= 0:
				c.dead = false
				c.heal(1)
		lines.append("The party comes to, battered but alive.")
	if o.has("text"):
		lines.append(fmt(str(o.text)))
	lines.append_array(Effects.apply_all(state, o.get("effects", []), dice))
	if not lines.is_empty():
		lines_emitted.emit(lines)
	_enter(str(o.get("next", "")))
	return lines
