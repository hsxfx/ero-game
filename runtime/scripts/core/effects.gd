class_name Effects
extends RefCounted
## Applies pack-declared effects and evaluates pack-declared requirements.
## The effect/requirement vocabulary is defined in packs/schema/content-pack.schema.json.

const STATS := ["charm", "stamina", "stamina_max", "hp", "max_hp", "temp_hp"]


static func targets(state: GameState, target: String) -> Array:
	match target:
		"", "pc":
			return [state.pc()]
		"party":
			return state.party()
		"companions":
			return state.companions()
	var c := state.creature(target)
	return [c] if c != null else []


static func get_stat(c: Creature, stat: String) -> int:
	match stat:
		"charm": return c.charm
		"stamina": return c.stamina
		"stamina_max": return c.stamina_max
		"hp": return c.hp
		"max_hp": return c.max_hp
		"temp_hp": return c.temp_hp
		"level": return c.level
		"charm_bonus": return c.charm_bonus()
	if stat in Srd.ABILITIES:
		return int(c.abilities[stat])
	return 0


static func _set_stat(c: Creature, stat: String, v: int) -> void:
	match stat:
		"charm": c.charm = maxi(v, 0)
		"stamina": c.stamina = clampi(v, 0, c.stamina_max)
		"stamina_max":
			c.stamina_max = maxi(v, 1)
			c.stamina = mini(c.stamina, c.stamina_max)
		"hp":
			if v > c.hp:
				c.heal(v - c.hp)
			else:
				c.hp = maxi(v, 0)
		"max_hp":
			c.max_hp = maxi(v, 1)
			c.hp = mini(c.hp, c.max_hp)
		"temp_hp": c.temp_hp = maxi(v, c.temp_hp)


## Applies a list of effects; returns human-readable lines for the UI log.
static func apply_all(state: GameState, effects: Array, dice: Dice) -> Array[String]:
	var out: Array[String] = []
	for e in effects:
		var line := apply(state, e, dice)
		if line != "":
			out.append(line)
	state.changed.emit()
	return out


static func apply(state: GameState, e: Dictionary, dice: Dice) -> String:
	var kind := str(e.get("kind", ""))
	var tgt := str(e.get("target", "pc"))
	match kind:
		"stat":
			var stat := str(e.stat)
			var lines: Array = []
			for c in targets(state, tgt):
				var before := get_stat(c, stat)
				if e.has("set"):
					_set_stat(c, stat, int(e.set))
				else:
					var delta := int(e.get("delta", 0))
					if e.has("dice"):
						delta += dice.roll(str(e.dice)).total * (-1 if e.get("negative", false) else 1)
					_set_stat(c, stat, before + delta)
				var after := get_stat(c, stat)
				lines.append("%s %s %s（%d → %d）" % [c.name, Zh.stat(stat), Srd.fmt_mod(after - before), before, after])
			return "；".join(lines)
		"ability":
			var lines2: Array = []
			for c in targets(state, tgt):
				var ab := str(e.ability)
				c.abilities[ab] = clampi(int(c.abilities[ab]) + int(e.get("delta", 0)), 1, 30)
				lines2.append("%s %s %s" % [c.name, Zh.ability(ab), Srd.fmt_mod(int(e.get("delta", 0)))])
			return "；".join(lines2)
		"modifier":
			var m: Dictionary = e.get("modifier", {}).duplicate(true)
			if m.is_empty():
				for k in ["id", "key", "value", "mode", "duration", "label", "uses", "source"]:
					if e.has(k):
						m[k] = e[k]
			if not m.has("duration"):
				m.duration = "long_rest"
			var names: Array = []
			for c in targets(state, tgt):
				c.add_modifier(m)
				names.append(c.name)
			var amount := Zh.mod_amount(m)
			return "%s 获得「%s」（%s%s，持续至%s）" % ["、".join(names), m.get("label", Zh.mod_key(str(m.get("key", "")))), Zh.mod_key(str(m.get("key", ""))), amount, Zh.duration(str(m.duration))]
		"remove_modifier":
			for c in targets(state, tgt):
				c.remove_modifier(str(e.id))
			return ""
		"condition":
			for c in targets(state, tgt):
				if e.get("remove", false):
					c.remove_condition(str(e.condition))
				else:
					c.add_condition(str(e.condition))
			state.mark_rules(["conditions"])
			return "%s%s状态：%s" % ["、".join(targets(state, tgt).map(func(c): return c.name)), "解除" if e.get("remove", false) else "陷入", Zh.condition(str(e.condition))]
		"heal":
			var lines3: Array = []
			for c in targets(state, tgt):
				var amt: int = c.heal(dice.roll(str(e.get("dice", "1d4"))).total)
				lines3.append("%s 恢复 %d 点生命值" % [c.name, amt])
			return "；".join(lines3)
		"damage":
			var lines4: Array = []
			for c in targets(state, tgt):
				var amt: int = c.take_damage(dice.roll(str(e.get("dice", "1d4"))).total)
				lines4.append("%s 受到 %d 点伤害" % [c.name, amt])
				# Story damage is never lethal: only death in combat ends the game.
				if c.dead or c.hp <= 0:
					c.dead = false
					c.remove_condition("unconscious")
					c.hp = 1
					c.death_failures = 0
					c.death_successes = 0
					lines4.append("%s 倒下了，随后醒转（生命值 1）" % c.name)
			return "；".join(lines4)
		"injury":
			var label := str(e.get("label", "负伤"))
			var pen := -absi(int(e.get("value", 1)))
			var who: Array = []
			for c in targets(state, tgt):
				for key in ["check.all", "attack"]:
					c.add_modifier({"id": "injury_" + key, "key": key, "value": pen, "duration": str(e.get("duration", "long_rest")), "label": label, "source": "injury"})
				who.append(c.name)
			state.mark_rules(["house_defeat"])
			return "%s：%s（检定与攻击 %s，持续至%s）" % ["、".join(who), label, Srd.fmt_mod(pen), Zh.duration(str(e.get("duration", "long_rest")))]
		"flag":
			if e.has("add"):
				state.flags[str(e.flag)] = flag_number(state, str(e.flag)) + int(e.add)
				if e.has("label"):
					return "%s %s（现为 %d）" % [str(e.label), Srd.fmt_mod(int(e.add)), flag_number(state, str(e.flag))]
			else:
				state.flags[str(e.flag)] = e.get("value", true)
			return ""
		"relationship":
			var npc := str(e.npc)
			var r := state.change_relationship(npc, int(e.get("delta", 0)))
			var nm = state.pack.character(npc).get("name", npc)
			if r.floored:
				return "%s 心里起了波澜，好感 %s（当前 %d，%s：爱意不会再低）" % [nm, Srd.fmt_mod(int(e.get("delta", 0))), r.after, Journal.DEVOTED_TIER]
			return "%s 好感 %s（当前 %d）" % [nm, Srd.fmt_mod(int(e.get("delta", 0))), r.after]
		"item":
			var item := str(e.item)
			var n := int(e.get("count", 1))
			state.inventory[item] = maxi(int(state.inventory.get(item, 0)) + n, 0)
			var iname = state.pack.item(item).get("name", item)
			return ("获得 %s ×%d" if n >= 0 else "失去 %s ×%d") % [iname, absi(n)]
		"gold":
			var g := reward_total(state, int(e.get("delta", 0)), "gold", e.get("bonuses", []))
			state.gold = maxi(state.gold + int(g.total), 0)
			return "金币 %s%s" % [Srd.fmt_mod(int(g.total)), g.note]
		"xp":
			var x := reward_total(state, int(e.get("amount", 0)), "xp", e.get("bonuses", []))
			return "；".join(["经验值 %s%s" % [Srd.fmt_mod(int(x.total)), x.note]] + grant_xp(state, int(x.total)))
		"reward":
			return reward(state, e, dice)
		"loot":
			return Gear.roll_loot(state, e, dice)
		"recruit":
			state.recruit(str(e.companion))
			return "%s 加入了队伍。" % state.pack.character(str(e.companion)).get("name", e.companion)
		"dismiss":
			var dname = state.pack.character(str(e.companion)).get("name", e.companion)
			if not state.dismiss(str(e.companion)):
				return "%s 没有走：无论如何，都会留在你身边。" % dname
			return "%s 离开了队伍。" % dname
		"rest":
			if str(e.get("type", "long")) == "short":
				state.short_rest()
				return "进行了短休。"
			state.long_rest()
			return "进行了长休：生命值与体力已恢复。"
		"alignment":
			var axis := str(e.get("axis", "good_evil"))
			var before_name := state.alignment_name()
			var before_track := state.tendency()
			var learned := state.change_alignment(axis, int(e.get("delta", 0)))
			state.mark_rules(["house_morality"])
			var label := Zh.axis(axis)
			var after_name := state.alignment_name()
			var line := "%s %s（%s%s）" % [label, Srd.fmt_mod(int(e.get("delta", 0))), after_name, "" if before_name == after_name else "，原为" + before_name]
			if state.tendency() != before_track:
				line += "；倾向转为%s" % Zh.track(state.tendency())
				state.mark_rules(["house_classes"])
			for x in learned:
				line += "；%s 习得「%s」" % [x.who, x.skill.get("name", x.skill.id)]
			return line
		"reputation":
			var fac := str(e.faction)
			var tier_before := Morality.rep_tier(int(state.reputation.get(fac, 0)))
			state.change_reputation(fac, int(e.get("delta", 0)))
			state.mark_rules(["house_reputation"])
			var rep := int(state.reputation[fac])
			var fname = state.pack.faction(fac).get("name", fac)
			var tier := Morality.rep_tier(rep)
			return "%s 声望 %s（%d，%s%s）" % [fname, Srd.fmt_mod(int(e.get("delta", 0))), rep, tier, "" if tier == tier_before else "，原为" + tier_before]
		"exclusive":
			state.exclusive[str(e.group)] = str(e.get("choice", "locked"))
			return ""
		"journal":
			var note := str(e.text)
			state.add_journal(note)
			if note.strip_edges() != "":
				state.add_dialogue({"kind": "note", "text": note})
			return ""
		"learn_skill":
			var sk := state.pack.class_skill(str(e.get("skill", "")))
			var who: Array = []
			for c in targets(state, tgt):
				if ClassSystem.learn(state, c, str(e.skill), true):
					who.append(c.name)
			state.mark_rules(["house_classes"])
			return "%s 习得「%s」（永久保留）" % ["、".join(who), sk.get("name", e.skill)] if not who.is_empty() else ""
		"if":
			var branch: Array = e.get("then", []) if check_all(state, e.get("requires", [])) else e.get("else", [])
			var sub: Array = []
			for x in branch:
				var l := apply(state, x, dice)
				if l != "":
					sub.append(l)
			return "; ".join(sub)
	push_warning("Unknown effect kind: %s" % kind)
	return ""


## Reward hooks for gold / XP gains (losses are never scaled):
##   - effect `bonuses: [{requires, delta, label}]`: flat extra when the requirements pass
##     (class / track / learned_skill gates included);
##   - PC modifiers `reward.gold` / `reward.xp` (percent; class skills grant them).
## Returns {total, note} where note explains the bonus, e.g. "（掠夺凶威 +2）".
static func reward_total(state: GameState, base: int, kind: String, bonuses: Array) -> Dictionary:
	if base <= 0:
		return {"total": base, "note": ""}
	var total := base
	var parts: Array = []
	for b in bonuses:
		if check_all(state, b.get("requires", [])):
			var d := int(b.get("delta", 0))
			total += d
			parts.append("%s %s" % [b.get("label", "加成"), Srd.fmt_mod(d)])
	var pc := state.pc()
	if pc != null:
		for m in pc.modifier_breakdown(["reward." + kind]):
			if m.has("value"):
				var d2 := floori(base * int(m.value) / 100.0)
				if d2 != 0:
					total += d2
					parts.append("%s %s" % [m.label, Srd.fmt_mod(d2)])
	if kind == "gold":
		var scaled := Difficulty.gold(total, state.difficulty)
		if scaled != total:
			parts.append("%s难度 %s" % [Difficulty.NAMES[Difficulty.valid(state.difficulty)], Srd.fmt_mod(scaled - total)])
			total = scaled
	return {"total": maxi(total, 0), "note": ("（%s）" % "，".join(parts)) if not parts.is_empty() else ""}


## Gives party XP and returns one line per member who levelled up.
static func grant_xp(state: GameState, amount: int) -> Array:
	var before := {}
	for c in state.party():
		before[c.id] = [c.level, c.max_hp, c.learned_skills.duplicate()]
	state.gain_xp(amount)
	var out: Array = []
	for c in state.party():
		var b: Array = before.get(c.id, [c.level, c.max_hp, c.learned_skills])
		if c.level > int(b[0]):
			out.append("%s 升到 %d 级！（生命上限 %d → %d）" % [c.name, c.level, b[1], c.max_hp])
		for sid in c.learned_skills:
			if not b[2].has(sid):
				out.append("%s 习得「%s」" % [c.name, str(state.pack.class_skill(sid).get("name", sid))])
	return out


## Reward bundle {gold, xp, items: {id: count}, loot: {tier, rolls, chance, items}, tier: normal|major,
## label}: one log line; major rewards are headlined 【重赏】 so the payout of a hard beat stands out.
static func reward(state: GameState, e: Dictionary, dice: Dice = null) -> String:
	var parts: Array = []
	var gt := reward_total(state, maxi(int(e.get("gold", 0)), 0), "gold", [])
	if int(gt.total) > 0:
		state.gold += int(gt.total)
		parts.append("金币 +%d%s" % [int(gt.total), gt.note])
	var items: Dictionary = e.get("items", {})
	for iid in items:
		var n := maxi(int(items[iid]), 0)
		if n > 0:
			state.inventory[iid] = int(state.inventory.get(iid, 0)) + n
			parts.append("获得 %s ×%d" % [state.pack.item(iid).get("name", iid), n])
	if e.has("loot"):
		var loot := Gear.roll_loot(state, e.loot, dice if dice != null else Dice.new(state.rng_seed))
		if loot != "":
			parts.append(loot)
	var xt := reward_total(state, maxi(int(e.get("xp", 0)), 0), "xp", [])
	var ups: Array = []
	if int(xt.total) > 0:
		parts.append("经验值 +%d%s" % [int(xt.total), xt.note])
		ups = grant_xp(state, int(xt.total))
	if parts.is_empty():
		return ""
	var major := str(e.get("tier", "normal")) == "major"
	var head := "【重赏】" if major else "【奖励】"
	var label := str(e.get("label", ""))
	if major:
		state.flags["_major_rewards"] = flag_number(state, "_major_rewards") + 1
	return head + (label + "：" if label != "" else "") + "，".join(parts) + ("；" + "；".join(ups) if not ups.is_empty() else "")


## Flags double as counters: unset / false read as 0, true as 1.
static func flag_number(state: GameState, flag: String) -> int:
	var v = state.flags.get(flag, 0)
	if typeof(v) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]:
		return int(v)
	return 0


static func _cmp(op: String, a, b) -> bool:
	match op:
		">": return a > b
		"<=": return a <= b
		"<": return a < b
		"==": return a == b
		"!=": return a != b
	return a >= b


static func check_all(state: GameState, reqs: Array) -> bool:
	for r in reqs:
		if not check(state, r):
			return false
	return true


static func check(state: GameState, r: Dictionary) -> bool:
	match str(r.get("kind", "")):
		"flag":
			if r.has("op"):
				var v = state.flags.get(str(r.flag), 0)
				if not typeof(v) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]:
					return false
				return _cmp(str(r.op), int(v), int(r.get("value", 0)))
			# Godot 4 errors on bool == String (ending flags are strings; unset defaults to false).
			var have = state.flags.get(str(r.flag), false)
			var want = r.get("value", true)
			if typeof(have) != typeof(want):
				return str(have) == str(want)
			return have == want
		"not_flag":
			return not state.flags.get(str(r.flag), false)
		"stat":
			var cs := targets(state, str(r.get("target", "pc")))
			if cs.is_empty():
				return false
			return _cmp(str(r.get("op", ">=")), get_stat(cs[0], str(r.stat)), int(r.value))
		"relationship":
			return _cmp(str(r.get("op", ">=")), int(state.relationships.get(str(r.npc), 0)), int(r.value))
		"item":
			return Gear.owned(state, str(r.item)) >= int(r.get("count", 1))
		"gold":
			return state.gold >= int(r.get("value", 0))
		"in_party":
			return str(r.companion) in state.party_ids
		"not_in_party":
			return not (str(r.companion) in state.party_ids)
		"seen":
			return state.seen_nodes.has(str(r.node))
		"alignment":
			return _cmp(str(r.get("op", ">=")), int(state.alignment.get(str(r.get("axis", "good_evil")), 0)), int(r.value))
		"reputation":
			return _cmp(str(r.get("op", ">=")), int(state.reputation.get(str(r.faction), 0)), int(r.value))
		"exclusive_open":
			return not state.exclusive.has(str(r.group))
		"exclusive_is":
			return str(state.exclusive.get(str(r.group), "")) == str(r.choice)
		"any":
			for sub in r.get("of", []):
				if check(state, sub):
					return true
			return false
		"not":
			return not check(state, r.get("of", {}))
		"class":
			var cc := targets(state, str(r.get("target", "pc")))
			if cc.is_empty():
				return false
			if r.get("current", false) and cc[0].current_class != str(r["class"]):
				return false
			return int(cc[0].class_levels.get(str(r["class"]), 0)) >= int(r.get("level", 1))
		"track":
			var ct := targets(state, str(r.get("target", "pc")))
			return not ct.is_empty() and ClassSystem.tendency(state, ct[0]) == str(r.track)
		"learned_skill":
			var cl := targets(state, str(r.get("target", "pc")))
			return not cl.is_empty() and str(r.skill) in cl[0].learned_skills
	push_warning("Unknown requirement kind: %s" % r.get("kind", ""))
	return false


## Player-facing reason for the first unmet class / tendency / learned-skill requirement ("" if none).
static func class_lock_reason(state: GameState, reqs: Array) -> String:
	for r in reqs:
		if check(state, r):
			continue
		match str(r.get("kind", "")):
			"class":
				var lv := int(r.get("level", 1))
				return "需要职业：%s%s" % [ClassSystem.class_label(state, str(r["class"])), (" %d 级" % lv) if lv > 1 else ""]
			"track":
				return "需要%s倾向（善恶%s）" % [Zh.track(str(r.track)), {"good": " ≥ %d" % ClassSystem.TRACK_THRESHOLD, "evil": " ≤ -%d" % ClassSystem.TRACK_THRESHOLD}.get(str(r.track), "居中")]
			"learned_skill":
				return "需要技能：%s" % state.pack.class_skill(str(r.skill)).get("name", r.skill)
	return ""
