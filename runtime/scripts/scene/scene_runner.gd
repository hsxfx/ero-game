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
## Emitted by start() before the first node is entered.
signal started(node_id: String)
## A shop node's 交易 choice: the UI opens the shop and the runner stays on the node.
signal shop_requested(shop_id: String)
## Rest-gate 歇一歇: the UI opens 幕间; the runner stays on this node until leave_intermission().
signal intermission_requested(resume_node: String)

## House rule: affinity at or above this gives advantage on checks inside intimate scenes.
const INTIMACY_AFFINITY_ADV := 10
## Run flag for the evil-track 死战令 order (companions never retreat or yield); honoured only
## while the PC's class tendency is evil (good/evil <= -ClassSystem.TRACK_THRESHOLD).
const LAST_STAND_FLAG := "_order_last_stand"
## Suffixes that tell apart copies of the same monster (强盗甲、强盗乙…).
const ORDINALS := "甲乙丙丁戊己庚辛壬癸"

var last_plan := {}
var state: GameState
var dice: Dice
var node := {}
var last_check := {}
var active := false
## Node ids read in any earlier run (global read log, set by the UI layer); with seen_nodes
## this decides view().read for the skip-read-text setting.
var read_log := {}
var _read := false


func _init(p_state: GameState, p_dice: Dice) -> void:
	state = p_state
	dice = p_dice


const MAX_SWITCH_CHAIN := 32
const MAX_STAGE_SKIP := 16
var _switch_depth := 0
## Speech glued from importer hard-cuts / leftover paren pages sitting after this node.
var _reading := {"text": "", "last_id": "", "skip": []}


func start(node_id: String) -> void:
	active = true
	started.emit(node_id)
	_enter(node_id)


## Re-shows the node a save was taken on. Its effects are already in the saved state, so they are
## not applied again. Returns false (scene not resumed) for unknown or switch nodes.
func resume(node_id: String) -> bool:
	node_id = _absorb_reading(node_id)
	var n := state.pack.node(node_id)
	if n.is_empty() or str(n.get("type", "dialogue")) == "switch":
		state.node_id = ""
		return false
	active = true
	node = n
	state.node_id = node_id
	_read = true
	_reading = AdvReading.bundle(state.pack, node_id, Callable(self, "fmt"))
	_mark_reading_seen()
	node_changed.emit(view())
	if str(n.get("type", "")) == "combat":
		combat_requested.emit(str(n.encounter), n)
	return true


## Nodes where a roll or a fight can go badly: checks, the moral die, combat, and dialogue
## with a check on any choice.
static func is_risky(n: Dictionary) -> bool:
	if str(n.get("type", "")) in ["check", "moral", "combat"]:
		return true
	for c in n.get("choices", []):
		if c is Dictionary and c.has("check"):
			return true
	return false


func _enter(node_id: String) -> void:
	if node_id == "" or state.pack.node(node_id).get("type", "") != "switch":
		_switch_depth = 0
	if node_id == "":
		_finish("map")
		return
	node_id = _absorb_reading(node_id)
	node = state.pack.node(node_id)
	if node.is_empty():
		push_warning("Missing node %s" % node_id)
		_finish("map")
		return
	state.node_id = node_id
	_read = state.seen_nodes.has(node_id) or read_log.has(node_id)
	state.seen_nodes[node_id] = true
	_reading = AdvReading.bundle(state.pack, node_id, Callable(self, "fmt"))
	_mark_reading_seen()
	state.mark_rules(node.get("rules_refs", []))
	var lines := Effects.apply_all(state, node.get("effects", []), dice)
	if not lines.is_empty():
		lines_emitted.emit(lines)
		for l in lines:
			state.add_journal(l)
	match str(node.get("type", "dialogue")):
		"switch":
			_switch_depth += 1
			if _switch_depth > MAX_SWITCH_CHAIN:
				push_warning("Switch chain too long at %s" % node_id)
				_switch_depth = 0
				_finish("map")
				return
			var target := str(node.get("next", ""))
			for cs in node.get("cases", []):
				if Effects.check_all(state, cs.get("requires", [])):
					target = str(cs.get("next", ""))
					break
			_enter(target)
			return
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
	_log_enter()
	node_changed.emit(view())


func _finish(reason: String) -> void:
	active = false
	state.node_id = ""
	for c in state.party():
		c.expire("scene")
	if reason == "map" and state.pack != null and state.pack.is_adv():
		reason = "adv_break"
	ended.emit(reason)


func fmt(text: String) -> String:
	var out := text
	var pc := state.pc()
	if pc != null:
		out = out.replace("{pc}", pc.name)
	for cid in state.pack.characters:
		if out.contains("{" + cid + "}"):
			out = out.replace("{" + cid + "}", str(state.pack.character(cid).get("name", cid)))
	return out


func _choices_raw() -> Array:
	var t := str(node.get("type", "dialogue"))
	if t == "check":
		var c: Dictionary = node.check
		var roll := {"id": "_roll", "text": "掷骰：%s" % check_label(c), "check": c,
			"on_success": node.get("on_success", {}), "on_failure": node.get("on_failure", {})}
		for k in ["on_crit_success", "on_crit_failure"]:
			if node.has(k):
				roll[k] = node[k]
		return [roll]
	if t == "shop":
		var own: Array = node.get("choices", [])
		var trade := {"id": "_shop", "text": "交易", "kind": "shop"}
		return [trade] + (own if not own.is_empty() else [{"id": "_continue", "text": "离开", "next": node.get("next", "")}])
	if t == "moral":
		return [{"id": "_moral", "text": str(node.get("roll_text", "听从良心")) + "  [道德骰]",
			"moral": node.get("moral", {}), "moral_branches": node.get("moral_branches", {})}]
	var list: Array = node.get("choices", []).duplicate()
	if list.is_empty() and t != "combat":
		list = [{"id": "_continue", "text": "结束" if t == "end" else "继续", "next": node.get("next", "")}]
	if t != "combat" and _should_offer_intermission(list):
		list.append({"id": "_intermission", "text": Intermission.ENTER_LABEL, "kind": "intermission"})
	return list


## ADV rest gates (node.rest_gate) and rest nodes on flow=adv packs. Hub 银枝 is unchanged
## unless a chapter actually declares an intermission catalog.
func _should_offer_intermission(list: Array) -> bool:
	if not Intermission.available(state):
		return false
	var gated := bool(node.get("rest_gate", false)) or str(node.get("type", "")) == "rest"
	if not gated:
		return false
	for ch in list:
		if str(ch.get("id", "")) in ["_intermission", "enter_intermission"] or str(ch.get("kind", "")) == "intermission":
			return false
	return true


func _intermission_resume_target() -> String:
	for ch in node.get("choices", []):
		if str(ch.get("id", "")) in ["_intermission", "enter_intermission"] or str(ch.get("kind", "")) == "intermission":
			continue
		if Effects.check_all(state, ch.get("requires", [])):
			return str(ch.get("next", node.get("next", "")))
	return str(node.get("next", ""))


## Close 幕间 and continue the ADV line at the node saved when the gate opened.
func leave_intermission() -> void:
	var nxt := Intermission.resume_of(state)
	Intermission.mark_closed(state)
	_enter(nxt)


## Purchase price of a choice: `price` minus every `discounts: [{requires, delta}]` entry whose
## requirements pass (class / track / reputation gates), never below 0.
func effective_price(ch: Dictionary) -> int:
	var p := int(ch.get("price", 0))
	for d in ch.get("discounts", []):
		if Effects.check_all(state, d.get("requires", [])):
			p -= int(d.get("delta", 0))
	return maxi(p, 0)


func check_label(c: Dictionary) -> String:
	var dc := Difficulty.dc(Srd.resolve_dc(c.get("dc", 10)), state.difficulty)
	var what := ""
	if c.has("save"):
		what = Zh.check_name(str(c.save), "", true)
	elif str(c.get("skill", "")) != "":
		what = Zh.skill(str(c.skill))
	else:
		what = Zh.check_name(str(c.get("ability", "")), "")
	if c.get("passive", false):
		what = "被动" + what
	if c.has("contest"):
		var ct: Dictionary = c.contest
		var opp := str(state.pack.character(str(ct.get("opponent", ""))).get("name", ct.get("opponent", "")))
		var their: String = Zh.skill(str(ct.skill)) if str(ct.get("skill", "")) != "" else Zh.ability(str(ct.get("ability", "")))
		return "%s 对抗 %s的%s" % [what, opp, their] + ("＋道德骰" if c.has("moral") else "")
	if c.has("moral"):
		return "%s 难度 %d＋道德骰" % [what, dc]
	return "%s 难度 %d" % [what, dc]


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
			var class_reason := Effects.class_lock_reason(state, ch.get("requires", []))
			reason = str(ch.get("locked_text", class_reason if class_reason != "" else "条件未满足"))
		var group := str(ch.get("exclusive", ""))
		if group != "" and state.exclusive.has(group) and str(state.exclusive[group]) != str(ch.get("id", "")):
			if ch.get("hidden_if_locked", true):
				i += 1
				continue
			enabled = false
			reason = "先前的选择已关闭此路"
		var cost := int(ch.get("stamina_cost", 0))
		if cost > 0 and state.pc().stamina < cost:
			enabled = false
			reason = "需要 %d 点体力" % cost
		var price := effective_price(ch)
		if price > 0 and state.gold < price and enabled:
			enabled = false
			reason = "需要 %d 金币（现有 %d）" % [price, state.gold]
		var label := fmt(str(ch.get("text", "...")))
		var check_info := {}
		if ch.has("check"):
			check_info = check_breakdown(ch.check)
		if ch.has("check"):
			label = ("掷骰：%s  [%s]" % [check_label(ch.check), check_bonus_text(check_info)]) if ch.get("id", "") == "_roll" \
				else label + "  [%s  %s]" % [check_label(ch.check), check_bonus_text(check_info)]
		elif ch.has("moral") and ch.get("id", "") != "_moral":
			label += "  [道德骰]"
		if cost > 0:
			label += "  [体力 -%d]" % cost
		if ch.has("price"):
			var full := int(ch.price)
			label += ("  [%d 金]" % price) if price == full else ("  [%d 金，原价 %d]" % [price, full])
		var kind := "check" if ch.has("check") else ("moral" if ch.has("moral") or ch.has("moral_branches") else str(ch.get("kind", "")))
		if kind == "check" and (ch.check.has("moral") or ch.get("on_success", {}).has("moral_branches") or ch.get("on_failure", {}).has("moral_branches")):
			kind = "check_moral"
		choices.append({"index": i, "text": label, "enabled": enabled, "reason": reason, "kind": kind,
			"check": ch.get("check", {}), "check_info": check_info, "role": str(ch.get("role", "")),
			"blurb": _choice_blurb(ch, kind)})
		i += 1
	var speaker := str(node.get("speaker", ""))
	var presentation := str(node.get("presentation", "spoken" if speaker != "" else "narration"))
	if presentation not in ["spoken", "narration"]:
		presentation = "spoken" if speaker != "" else "narration"
	if presentation == "narration":
		speaker = ""
	var stages := {"before": [], "after": []}
	if presentation == "spoken" and state.pack != null:
		stages = StageDirections.collect(state.pack.nodes, str(node.get("id", "")))
	return {
		"id": node.get("id", ""), "type": node.get("type", "dialogue"),
		"speaker": speaker, "speaker_name": state.pack.character(speaker).get("name", "") if speaker != "" else "",
		"presentation": presentation,
		"portrait": node.get("portrait", (state.pack.character_art_id(speaker, "portrait", "blush" if str(node.get("type", "")) == "intimate" else "")) if speaker != "" else ""),
		"bust": state.pack.character_art_id(speaker, "bust") if speaker != "" else "",
		"background": node.get("background", ""),
		"text": _reading_text() + wrap_suffix(node.get("wrap", {})), "choices": choices,
		"stage_before": stages.before, "stage_after": stages.after,
		"tags": node.get("tags", []), "participants": node.get("participants", []),
		"last_check": last_check,
		"alignment": state.alignment_name(),
		"read": _read,
		"needs_confirm": choices.size() > 1,
	}


## Jump past short 动作/旁白 that will render inside an adjacent spoken box,
## and leftover pages that are only a parenthesis or a dangling punct after a hard cut.
func _absorb_reading(node_id: String) -> String:
	if state.pack == null:
		return node_id
	var id := node_id
	for _i in MAX_STAGE_SKIP:
		var n := state.pack.node(id)
		if n.is_empty():
			return id
		var skip := StageDirections.should_skip(state.pack, n) or AdvReading.is_orphan_node(n)
		if not skip:
			return id
		var nxt := str(n.get("next", ""))
		if nxt == "" or nxt == id:
			return id
		state.seen_nodes[id] = true
		id = nxt
	return id


func _mark_reading_seen() -> void:
	for sid in _reading.get("skip", []):
		state.seen_nodes[str(sid)] = true


func _reading_text() -> String:
	if str(_reading.get("last_id", "")) != "":
		return str(_reading.get("text", ""))
	return AdvReading.clean(fmt(str(node.get("text", ""))))


## Continue choices point at node.next, which may be a glued tail. Jump to after the bundle.
func _after_reading(nxt: String) -> String:
	var last := str(_reading.get("last_id", ""))
	var here := str(node.get("id", ""))
	if last == "" or last == here:
		return nxt
	if nxt != str(node.get("next", "")):
		return nxt
	return str(state.pack.node(last).get("next", nxt))


## Formats the chapter-end wrap contract for the dialogue box: recap, closed/continuing beats, handoff.
## `chapters[].wrap_node` names this end node; wrap is the structured recap on it.
static func wrap_suffix(w: Dictionary) -> String:
	if w.is_empty():
		return ""
	var parts: PackedStringArray = []
	var recap := str(w.get("recap", "")).strip_edges()
	if recap != "":
		parts.append("【本章收束】\n" + recap)
	var closed: Array = w.get("closed", [])
	if not closed.is_empty():
		var lines: PackedStringArray = ["已了结："]
		for b in closed:
			if b is Dictionary:
				lines.append("· %s" % str(b.get("summary", b.get("id", ""))))
		parts.append("\n".join(lines))
	var cont: Array = w.get("continuing", [])
	if not cont.is_empty():
		var lines: PackedStringArray = ["未完待续："]
		for b in cont:
			if b is Dictionary:
				lines.append("· %s" % str(b.get("summary", b.get("id", ""))))
		parts.append("\n".join(lines))
	var handoff := str(w.get("handoff", "")).strip_edges()
	if handoff != "":
		parts.append("下一程：%s" % handoff)
	return "" if parts.is_empty() else "\n\n" + "\n\n".join(parts)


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


## Roll options for a check on the current node: situational advantage, social bonuses on CHA
## checks, stat bonuses, and the story-check floor. `mutate` = false builds the same options
## without spending effect uses or recording rules, so the dialogue can show what roll_check()
## will add.
func _check_opts(c: Dictionary, ability: String, mutate: bool) -> Dictionary:
	var opts := {"advantage": c.get("advantage", false), "disadvantage": c.get("disadvantage", false), "story": true}
	if not c.get("advantage_if", []).is_empty() and Effects.check_all(state, c.advantage_if):
		opts.advantage = true
		opts.advantage_source = str(c.get("advantage_label", "情境"))
	if not c.get("disadvantage_if", []).is_empty() and Effects.check_all(state, c.disadvantage_if):
		opts.disadvantage = true
		opts.disadvantage_source = str(c.get("disadvantage_label", "情境"))
	if str(node.get("type", "")) == "intimate":
		for p in node.get("participants", []):
			if p != "pc" and p != state.pc_id() and int(state.relationships.get(p, 0)) >= INTIMACY_AFFINITY_ADV:
				opts.advantage = true
				opts.advantage_source = "好感"
	if ability == "cha":
		var target := str(c.get("target", node.get("speaker", "")))
		if target != "" and target != state.pc_id():
			opts.bonus_parts = Morality.social_parts(state, state.pack.character(target))
			if mutate and not opts.bonus_parts.is_empty():
				state.mark_rules(["house_reputation", "house_morality"])
	var actor := _check_actor(c)
	for st in c.get("stat_bonus", []):
		var sb := stat_bonus(actor, str(st), ability if not c.has("save") else "", mutate)
		if sb != 0:
			if not opts.has("bonus_parts"):
				opts.bonus_parts = []
			opts.bonus_parts.append({"label": str(st).replace("_", " ").capitalize(), "value": sb})
	if not opts.has("bonus_parts"):
		opts.bonus_parts = []
	if RulesChecks.ensure_story_floor(opts.bonus_parts) != 0 and mutate:
		state.mark_rules(["house_story_checks"])
	return opts


## "补正 +5（魅力 +2、熟练 +2、魅惑 +1）" plus advantage / disadvantage sources; passive checks
## show the passive total instead.
func check_bonus_text(info: Dictionary) -> String:
	if info.has("members"):
		var ms: Array = []
		for m in info.members:
			ms.append("%s %s" % [m.name, Srd.fmt_mod(int(m.bonus))])
		return "各人补正：" + "，".join(ms)
	var bits: Array = []
	for p in info.parts:
		if p.has("die"):
			bits.append("%s %s" % [p.label.rstrip(" " + str(p.die)), p.die])
		elif int(p.value) != 0:
			bits.append("%s %s" % [p.label, Srd.fmt_mod(int(p.value))])
	var s := ("被动值 %d" % (10 + int(info.bonus))) if info.passive else ("补正 %s" % Srd.fmt_mod(int(info.bonus)))
	if not bits.is_empty():
		s += "（%s）" % "、".join(bits)
	var adv: Array = info.advantage
	var dis: Array = info.disadvantage
	if not adv.is_empty() and not dis.is_empty():
		s += "  优势与劣势抵消"
	elif not adv.is_empty():
		s += "  优势（%s）" % "、".join(adv)
	elif not dis.is_empty():
		s += "  劣势（%s）" % "、".join(dis)
	return s


## Everything added to the d20 for check `c` before it is rolled, as {actor, bonus, parts
## [{label, value}], advantage: [sources], disadvantage: [sources], passive: bool}; a group
## check adds "members". Reads the same bonus functions the roll uses, without side effects.
func check_breakdown(c: Dictionary) -> Dictionary:
	var skill := str(c.get("skill", ""))
	var ability := str(c.get("ability", Srd.skill_ability(skill)))
	if c.has("save"):
		ability = str(c.save)
	var actor := _check_actor(c)
	var opts := _check_opts(c, ability, false)
	var parts: Array = []
	var adv: Array = []
	var dis: Array = []
	if c.get("passive", false):
		var pk := RulesChecks.check_keys(ability, skill)
		parts = RulesChecks.check_bonus(actor, ability, skill).parts
		if actor.has_mode(pk, "adv"):
			adv.append("效果")
		if actor.has_mode(pk, "dis") or actor.has_condition("poisoned"):
			dis.append("中毒" if actor.has_condition("poisoned") else "效果")
	elif c.has("save"):
		parts = RulesChecks.save_bonus(actor, ability).parts.duplicate()
		var sk := ["save.all", "save." + ability]
		for md in actor.modifier_dice(sk):
			parts.append({"label": "%s %s" % [md.label, md.die], "value": 0, "die": str(md.die)})
		if opts.get("advantage", false):
			adv.append(str(opts.get("advantage_source", "情境")))
		if opts.get("disadvantage", false):
			dis.append(str(opts.get("disadvantage_source", "情境")))
		if actor.has_mode(sk, "adv"):
			adv.append("效果")
		if actor.has_mode(sk, "dis"):
			dis.append("效果")
		if actor.has_condition("dodging") and ability == "dex":
			adv.append("闪避")
		if actor.has_condition("restrained") and ability == "dex":
			dis.append("束缚")
	else:
		parts = RulesChecks.check_bonus(actor, ability, skill).parts.duplicate()
		var a := RulesChecks._check_adv(actor, ability, RulesChecks.check_keys(ability, skill), opts)
		adv = a.advantage_sources
		dis = a.disadvantage_sources
	parts.append_array(opts.get("bonus_parts", []))
	var bonus := 0
	for p in parts:
		bonus += int(p.get("value", 0))
	var out := {"actor": actor.name, "bonus": bonus, "parts": parts, "advantage": adv, "disadvantage": dis,
		"passive": c.get("passive", false)}
	if c.get("group", false) and not c.has("save"):
		var ms: Array = []
		for m in state.party():
			if m.is_conscious():
				var mv := RulesChecks.check_bonus(m, ability, skill)
				var mp: Array = mv.parts.duplicate()
				RulesChecks.ensure_story_floor(mp)
				ms.append({"name": m.name, "bonus": mv.total + RulesChecks.STORY_FLOOR, "parts": mp})
		out.members = ms
	return out


func roll_check(c: Dictionary) -> Dictionary:
	var dc := Difficulty.dc(Srd.resolve_dc(c.get("dc", 10)), state.difficulty)
	var skill := str(c.get("skill", ""))
	var ability := str(c.get("ability", Srd.skill_ability(skill)))
	var opts := _check_opts(c, ability, true)
	var actor := _check_actor(c)
	var r: Dictionary
	if c.has("contest"):
		var ct: Dictionary = c.contest
		var opp := _contest_opponent(str(ct.get("opponent", "")))
		var b_skill := str(ct.get("skill", ""))
		var b_ability := str(ct.get("ability", Srd.skill_ability(b_skill)))
		var cr := RulesChecks.contest(actor, ability, skill, opp, b_ability, b_skill, dice, opts)
		r = cr.attacker.duplicate()
		r.type = "contest"
		r.opponent = {"id": opp.id, "name": opp.name, "ability": b_ability, "skill": b_skill, "natural": cr.defender.natural, "total": cr.defender.total}
		r.dc = int(cr.defender.total)
		r.success = cr.attacker_wins
		r.margin = int(r.total) - int(r.dc)
		r.rule_refs = r.rule_refs + ["contests"]
	elif c.has("save"):
		r = RulesChecks.saving_throw(actor, str(c.save), dc, dice, opts)
	elif c.get("group", false):
		r = RulesChecks.group_check(state.party().filter(func(m): return m.is_conscious()), ability, skill, dc, dice, opts)
		r.total = r.successes
		r.dc = dc
	elif c.get("passive", false):
		var ps := RulesChecks.passive_score(actor, ability, skill, true)
		r = {"type": "passive", "actor": actor.id, "ability": ability, "skill": skill, "total": ps, "dc": dc,
			"success": ps >= dc, "story": true, "rule_refs": ["passive_checks", "house_story_checks"]}
	else:
		r = RulesChecks.ability_check(actor, ability, skill, dc, dice, opts)
	if str(r.get("type", "")) in ["check", "save", "contest"]:
		if int(r.get("natural", 0)) == 20:
			r.crit = "success"
		elif int(r.get("natural", 0)) == 1:
			r.crit = "failure"
	state.mark_rules(r.get("rule_refs", []))
	last_check = r
	return r


## Bonus a pack stat adds to a check via check.stat_bonus. Charm is already part of every
## CHA check (check_bonus), so it isn't counted twice there.
static func stat_bonus(c: Creature, stat: String, ability: String, _mutate: bool = true) -> int:
	if stat in Srd.ABILITIES:
		return c.ability_mod(stat)
	if stat == "charm":
		return 0 if ability == "cha" else c.charm_bonus()
	return clampi(int(Effects.get_stat(c, stat) / 20.0), -3, 3)


func _contest_opponent(id: String) -> Creature:
	var cr := state.creature(id)
	if cr != null:
		return cr
	var d := state.pack.character(id)
	return Creature.from_dict(d) if not d.is_empty() else Creature.from_dict({"id": id, "name": id})


func describe_check(r: Dictionary) -> String:
	match str(r.get("type", "")):
		"group":
			return "群体检定：%d/%d 人成功 → %s" % [r.successes, r.results.size(), Zh.ok(r.success)]
		"contest":
			var who_c := state.creature(str(r.actor))
			var o: Dictionary = r.opponent
			var o_what: String = Zh.skill(str(o.skill)) if str(o.skill) != "" else Zh.ability(str(o.ability))
			var mine := RulesChecks.describe(r).split(" 对难度")[0]
			return "%s —— %s 对抗 %s的%s：d20=%d = %d → %s" % [who_c.name if who_c else "", mine, o.name, o_what, o.natural, o.total, Zh.ok(r.success)]
		"passive":
			return "被动%s：%d 对难度 %d → %s" % [Zh.skill(str(r.skill)) if str(r.skill) != "" else Zh.ability(str(r.ability)), r.total, r.dc, Zh.ok(r.success)]
	var who := state.creature(str(r.actor))
	return "%s —— %s" % [who.name if who else "", RulesChecks.describe(r)]


## Resolves the choice at view index. Returns {"lines": [...], "check": {...}}.
func choose(view_index: int) -> Dictionary:
	var v := view()
	if view_index < 0 or view_index >= v.choices.size() or not v.choices[view_index].enabled:
		return {"lines": [], "error": "invalid choice"}  # zh-ok: caller bug, never shown
	var ch: Dictionary = _choices_raw()[v.choices[view_index].index]
	if str(ch.get("id", "")) == "_shop":
		shop_requested.emit(str(node.get("shop", "")))
		return {"lines": [], "shop": str(node.get("shop", ""))}
	if str(ch.get("id", "")) in ["_intermission", "enter_intermission"] or str(ch.get("kind", "")) == "intermission":
		var resume := _intermission_resume_target()
		Intermission.mark_open(state, str(node.get("id", "")), resume)
		intermission_requested.emit(resume)
		return {"lines": [], "intermission": true, "resume": resume}
	if not _is_filler_choice(ch):
		state.add_dialogue({
			"kind": "choice",
			"choice_id": str(ch.get("id", "")),
			"text": deed_text(fmt(str(ch.get("text", "")))),
		})
	var lines: Array[String] = []
	var good_before := int(state.alignment.get("good_evil", 0))
	var is_intimate := str(node.get("type", "")) == "intimate"
	var cost := int(ch.get("stamina_cost", 0))
	if cost != 0:
		lines.append_array(Effects.apply_all(state, [{"kind": "stat", "target": "pc", "stat": "stamina", "delta": -cost}], dice))
		for p in node.get("participants", []) if is_intimate else []:
			if p != "pc" and p in state.party_ids:
				Effects.apply(state, {"kind": "stat", "target": p, "stat": "stamina", "delta": -cost}, dice)
	var price := effective_price(ch)
	if price > 0:
		state.gold = maxi(state.gold - price, 0)
		lines.append("花费 %d 金币（余 %d）" % [price, state.gold])
	if str(ch.get("exclusive", "")) != "":
		state.exclusive[str(ch.exclusive)] = str(ch.id)
	lines.append_array(Effects.apply_all(state, ch.get("effects", []), dice))
	var nxt := str(ch.get("next", ""))
	var result := {}
	if ch.has("check"):
		result = roll_check(ch.check)
		lines.append(describe_check(result))
		var o: Dictionary = ch.get("on_success", {}) if result.success else ch.get("on_failure", {})
		var crit_key := "on_crit_" + str(result.get("crit", ""))
		if ch.has(crit_key) and result.success == (result.crit == "success"):
			o = ch[crit_key]
			state.mark_rules(["house_check_crits"])
			lines.append("大成功！" if result.crit == "success" else "大失败！")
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
	state.add_deed(deed_text(str(ch.get("text", ""))), int(state.alignment.get("good_evil", 0)) - good_before)
	if not lines.is_empty():
		lines_emitted.emit(lines)
	for l in lines:
		state.add_journal(l)
	if str(node.get("type", "")) == "end" and nxt == "":
		_finish("chapter_end")
	else:
		_enter(_after_reading(nxt))
	return {"lines": lines, "check": result}


## Choice text as a deed, without check / die tags such as 「[察觉·难度10] 」 or 「  [道德骰]」.
static func deed_text(t: String) -> String:
	var s := t.strip_edges()
	if s.begins_with("[") or s.begins_with("【"):
		var close := s.find("]" if s.begins_with("[") else "】")
		if close > 0:
			s = s.substr(close + 1).strip_edges()
	if s.ends_with("]") or s.ends_with("】"):
		var open := s.rfind("[" if s.ends_with("]") else "【")
		if open >= 0:
			s = s.substr(0, open).strip_edges()
	return s


## Applies an outcome, then the moral branch inside it (if a moral roll happened). Returns next node id.
## Branch fallback order: exact branch -> "grey" -> nothing.
func _apply_outcome(o: Dictionary, moral: Dictionary, lines: Array[String], nxt: String) -> String:
	if o.has("text"):
		var reply := fmt(str(o.text))
		lines.append(reply)
		_log_reply(reply)
	lines.append_array(Effects.apply_all(state, o.get("effects", []), dice))
	nxt = str(o.get("next", nxt))
	var branches: Dictionary = o.get("moral_branches", {})
	if not moral.is_empty() and not branches.is_empty():
		var b: Dictionary = branches.get(moral.branch, branches.get("grey", {}))
		if b.has("text"):
			var reply := fmt(str(b.text))
			lines.append(reply)
			_log_reply(reply)
		lines.append_array(Effects.apply_all(state, b.get("effects", []), dice))
		nxt = str(b.get("next", nxt))
	return nxt


func _is_filler_choice(ch: Dictionary) -> bool:
	var cid := str(ch.get("id", ""))
	if cid in ["_continue", "_roll", "_moral", "_shop", "_intermission", "enter_intermission"]:
		return true
	return deed_text(fmt(str(ch.get("text", "")))) in ["继续", "结束", "进入幕间", Intermission.ENTER_LABEL]


## Short outcome intro: authored `hint`/`blurb`/`preview`/`outcome`, else derived.
func _choice_blurb(ch: Dictionary, kind: String) -> String:
	for k in ["hint", "blurb", "preview", "outcome"]:
		var s := fmt(str(ch.get(k, ""))).strip_edges()
		if s != "":
			return _clip_blurb(s, 48)
	if kind == "intermission" or str(ch.get("id", "")) in ["_intermission", "enter_intermission"]:
		return "先歇一歇。整理行装、跟人说话，再上路。"
	if kind == "shop" or str(ch.get("id", "")) == "_shop":
		return "打开柜台，看看有什么能用的。"
	if _is_filler_choice(ch):
		var t := deed_text(fmt(str(ch.get("text", ""))))
		if t == "继续":
			return "沿眼前这条路接着走。"
		if t == "结束":
			return "这一章到此为止。"
		return ""
	var bits: PackedStringArray = []
	var tag := _paren_tag(str(ch.get("text", "")))
	if tag != "":
		bits.append(tag)
	match str(ch.get("role", "")):
		"accept":
			bits.append("答应她。")
		"refuse":
			bits.append("这一回先推开。")
		"alternate":
			bits.append("换个不碰人的走法。")
	if ch.has("check"):
		bits.append("先做一次%s。" % check_label(ch.check))
	elif ch.has("moral") or ch.has("moral_branches"):
		bits.append("掷道德骰，善恶灰三路。")
	var cost := int(ch.get("stamina_cost", 0))
	if cost > 0:
		bits.append("要花 %d 点体力。" % cost)
	var fx := _effect_blurb(ch.get("effects", []))
	if fx != "":
		bits.append(fx)
	var dest := _dest_blurb(str(ch.get("next", "")))
	if dest != "":
		bits.append(dest)
	return _clip_blurb(" ".join(bits), 48)


func _paren_tag(text: String) -> String:
	var colon := text.find("：")
	var head := text if colon < 0 else text.substr(0, colon)
	if not head.contains("选项"):
		return ""
	var a := head.find("（")
	var b := head.find("）")
	if a >= 0 and b > a:
		return head.substr(a + 1, b - a - 1).strip_edges()
	return ""


func _dest_blurb(nid: String) -> String:
	if nid == "" or state == null or state.pack == null:
		return ""
	var n := state.pack.node(nid)
	if n.is_empty():
		return ""
	match str(n.get("type", "dialogue")):
		"check":
			var c: Dictionary = n.get("check", {})
			var skill := str(c.get("skill", ""))
			if skill != "":
				return "接着要过一次%s检定。" % Zh.skill(skill)
			if c.has("save"):
				return "接着要过一次%s豁免。" % Zh.ability(str(c.save))
			var ab := str(c.get("ability", ""))
			if ab != "":
				return "接着要过一次%s检定。" % Zh.ability(ab)
			return "接着要过一次检定。"
		"combat":
			return "这一步会打起来。"
		"intimate":
			return "这一步会贴上去。"
		"end":
			return "这一章收束。"
		"moral":
			return "接着要掷道德骰。"
	return ""


func _effect_blurb(effects: Array) -> String:
	var bits: PackedStringArray = []
	for e in effects:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		match str(e.get("kind", "")):
			"relationship":
				var nm := str(state.pack.character(str(e.get("npc", ""))).get("name", ""))
				var d := int(e.get("delta", 0))
				if nm != "" and d != 0:
					bits.append("%s好感%s" % [nm, "会升温" if d > 0 else "会冷下来"])
			"stat":
				var st := str(e.get("stat", ""))
				var d2 := int(e.get("delta", 0))
				if st == "stamina" and d2 != 0:
					bits.append("体力%s" % ("会回一点" if d2 > 0 else "会耗一些"))
				elif st == "charm" and d2 != 0:
					bits.append("魅惑%s" % ("会升" if d2 > 0 else "会降"))
			"gold":
				bits.append("会花金币" if int(e.get("delta", 0)) < 0 else "会进账")
			"recruit":
				var who := str(state.pack.character(str(e.get("companion", ""))).get("name", ""))
				if who != "":
					bits.append("%s会入队" % who)
			"alignment":
				bits.append("善恶会偏一偏")
			"reputation":
				bits.append("名声会动")
	return "，".join(bits)


func _clip_blurb(s: String, n: int) -> String:
	s = s.strip_edges()
	if s.length() <= n:
		return s
	return s.substr(0, n).rstrip("，。；、 ") + "……"


func _speaker_name() -> String:
	var speaker := str(node.get("speaker", ""))
	return str(state.pack.character(speaker).get("name", "")) if speaker != "" else ""


func _log_enter() -> void:
	var text := _reading_text().strip_edges()
	if state.pack != null and str(node.get("presentation", "spoken" if str(node.get("speaker", "")) != "" else "narration")) == "spoken":
		var stages: Dictionary = StageDirections.collect(state.pack.nodes, str(node.get("id", "")))
		var bits: PackedStringArray = []
		for s in stages.before:
			bits.append(str(s))
		if text != "":
			bits.append(text)
		for s in stages.after:
			bits.append(str(s))
		text = "\n".join(bits)
	var offered: Array = []
	for ch in _choices_raw():
		if _is_filler_choice(ch):
			continue
		if not Effects.check_all(state, ch.get("requires", [])):
			continue
		var group := str(ch.get("exclusive", ""))
		if group != "" and state.exclusive.has(group) and str(state.exclusive[group]) != str(ch.get("id", "")):
			continue
		offered.append({"id": str(ch.get("id", "")), "text": deed_text(fmt(str(ch.get("text", ""))))})
	if text == "" and offered.is_empty():
		return
	state.add_dialogue({
		"kind": "line",
		"type": str(node.get("type", "dialogue")),
		"speaker": str(node.get("speaker", "")),
		"name": _speaker_name(),
		"text": text,
		"offered": offered,
	})


func _log_reply(text: String) -> void:
	if text.strip_edges() == "":
		return
	state.add_dialogue({
		"kind": "line",
		"type": "reply",
		"speaker": str(node.get("speaker", "")),
		"name": _speaker_name(),
		"text": text,
	})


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
				c.name = "%s%s" % [base.get("name", ref), ORDINALS[k] if k < ORDINALS.length() else str(k + 1)]
			c.faction = "hostile"
			c.data["_arrives_round"] = maxi(int(m.get("arrives_round", 1)), 1)
			out.append(c)
	return out


## Roster plan for an encounter. `staged` (waves, surrender, companion variants) wins
## over the flat `monsters` list; the first variant whose requires pass replaces it.
static func encounter_plan(state: GameState, enc: Dictionary) -> Dictionary:
	var plan := {"monsters": enc.get("monsters", []), "surrender": {}, "variant": "",
		"boss": enc.get("boss", {}), "terrain": enc.get("terrain", [])}
	var st: Dictionary = enc.get("staged", {})
	if st.is_empty():
		return plan
	plan.monsters = st.get("monsters", plan.monsters)
	plan.surrender = st.get("surrender", {})
	for v in st.get("variants", []):
		if state != null and Effects.check_all(state, v.get("requires", [])):
			plan.monsters = v.get("monsters", plan.monsters)
			plan.surrender = v.get("surrender", plan.surrender)
			plan.boss = v.get("boss", plan.boss)
			plan.terrain = v.get("terrain", plan.terrain)
			plan.variant = str(v.get("id", ""))
			break
	return plan


## Character data for every creature a boss phase may summon.
static func bestiary_for(pack: ContentPack, boss: Dictionary) -> Dictionary:
	var out := {}
	for ph in boss.get("phases", []):
		for e in ph.get("effects", []):
			if str(e.get("kind", "")) == "summon":
				var d := pack.character(str(e.get("ref", "")))
				if not d.is_empty():
					out[str(e.ref)] = d
	return out


func make_combat() -> Combat:
	var enc := state.pack.encounter(str(node.get("encounter", "")))
	last_plan = encounter_plan(state, enc)
	var cb := Combat.new(dice)
	var roster := build_roster(state.pack, last_plan.monsters)
	Difficulty.scale_roster(roster, state.difficulty)
	var fight := enc.duplicate()
	fight.boss = last_plan.boss
	fight.terrain = last_plan.terrain
	cb.bestiary = bestiary_for(state.pack, last_plan.boss)
	cb.profile = Combat.resolve_profile(state.pack.combat_profile(), fight)
	cb.setup(state.fight_party(), roster.filter(func(c): return int(c.data._arrives_round) <= 1), fight)
	for c in roster:
		if int(c.data._arrives_round) > 1:
			cb.add_reinforcement(c, int(c.data._arrives_round))
	cb.surrender_rule = last_plan.surrender
	cb.companion_modes = state.companion_modes
	cb.evil_track = state.pc() != null and ClassSystem.tendency(state, state.pc()) == "evil"
	cb.last_stand = bool(state.flags.get(LAST_STAND_FLAG, false))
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
		if enc.has("loot"):
			var loot := Gear.roll_loot(state, enc.loot, dice)
			if loot != "":
				lines.append(loot)
		var xp := int(enc.get("xp", 0))
		if xp > 0:
			lines.append_array(Effects.apply_all(state, [{"kind": "xp", "amount": xp}], dice))
	elif outcome == "death":
		var hero := state.pc()
		lines.append("%s 死去了。游戏结束。" % (hero.name if hero else "你"))
		state.flags["_game_over"] = true
		state.mark_rules(["house_defeat"])
		lines_emitted.emit(lines)
		for l in lines:
			state.add_journal(l)
		_finish("game_over")
		return lines
	else:
		# Only PC death ends the game. Defeat and yielding are soft outcomes: the party
		# comes to, the scene takes on_yield / on_defeat, and a flag records the loss so
		# later content can lock or open branches.
		var yielded := outcome == "yield"
		o = node.get("on_yield", node.get("on_defeat", {})) if yielded else node.get("on_defeat", {})
		var eid := str(node.get("encounter", ""))
		state.flags[("yielded:" if yielded else "defeated:") + eid] = true
		var downed: Array = []
		for c in state.party():
			if c.hp <= 0 or c.dead:
				c.dead = false
				c.remove_condition("unconscious")
				c.death_failures = 0
				c.death_successes = 0
				c.heal(1)
				downed.append(c.id)
		lines.append("你放下了武器，战斗结束。" if yielded else "队伍苏醒过来，伤痕累累，但还活着。")
		state.mark_rules(["house_defeat"])
		if not yielded and o.get("injury", true):
			var hurt: Array = downed if not downed.is_empty() else [state.pc_id()]
			if not state.pc_id() in hurt:
				hurt.append(state.pc_id())
			for cid in hurt:
				lines.append(Effects.apply(state, {"kind": "injury", "target": cid}, dice))
	if o.has("text"):
		lines.append(fmt(str(o.text)))
	lines.append_array(Effects.apply_all(state, o.get("effects", []), dice))
	if not lines.is_empty():
		lines_emitted.emit(lines)
	_enter(str(o.get("next", "")))
	return lines
