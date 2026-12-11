class_name ClassSystem
extends RefCounted
## Simplified class building (ero-game house rules; see docs/runtime/class-system.md).
##
## - Class and tendency are coupled: every class has a common skill list plus a good-track and an
##   evil-track list. Tendency comes from the good/evil axis (>= TRACK_THRESHOLD good,
##   <= -TRACK_THRESHOLD evil, otherwise neutral). Classes may refuse a tendency (`allowed_tracks`);
##   such a class grants nothing new while the character is on a refused tendency.
## - Learned skills are permanent: changing class, multiclassing or swinging alignment never removes
##   them. Their grants (modifiers, features, spells, slots, proficiencies) stay on the creature.
## - Change class (转职): all class levels move to the new class. Multiclass (兼修): levels stay where
##   they are and future level-ups go to the new class. Either is allowed once per long rest.
## - Level-up choices: skills with `pick: true` at the same class level form a choose-one set (options
##   filtered by tendency, like everything else). Character levels in `asi_levels` give an ability bump
##   (+2 to one score or +1 to two, max 20) or a feat instead. Pending choices are derived from levels;
##   only the answers are stored (`picks_done`, `asi_done`), so saves and class changes stay consistent.

const DEFAULTS_PATH := "res://data/classes.json"
const TRACK_THRESHOLD := 10
const TRACKS := ["good", "neutral", "evil"]
const SKILL_TRACKS := ["common", "good", "evil"]
const TRACK_MODES := ["auto", "pc", "good", "neutral", "evil"]
const MOD_SOURCE := "class_skill"

const ABILITY_MAX := 20
const ASI_POINTS := 2

static var _catalog := {}


static func _data() -> Dictionary:
	if _catalog.is_empty():
		var f := FileAccess.open(DEFAULTS_PATH, FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_catalog = d
	return _catalog


static func default_classes() -> Array:
	return _data().get("classes", [])


## Feats offered instead of an ability bump; skill-shaped, `track` gates them like class skills.
static func feats() -> Array:
	return _data().get("feats", [])


static func asi_levels() -> Array:
	return _data().get("asi_levels", [4, 8, 12, 16, 19])


## Default catalog with pack classes merged over it by id: {class_id: class_def}.
static func merge_catalog(pack_classes: Array) -> Dictionary:
	var out := {}
	for c in default_classes():
		out[str(c.id)] = c
	for c in pack_classes:
		if typeof(c) == TYPE_DICTIONARY and c.has("id"):
			out[str(c.id)] = c
	return out


static func skill_index(catalog: Dictionary) -> Dictionary:
	var out := {}
	for cid in catalog:
		for s in catalog[cid].get("skills", []):
			var sd: Dictionary = s.duplicate(true)
			sd["class"] = cid
			out[str(s.id)] = sd
	for ft in feats():
		var fd: Dictionary = ft.duplicate(true)
		fd["class"] = ""
		fd["feat"] = true
		out[str(ft.id)] = fd
	return out


static func tendency_for(good_evil: int) -> String:
	if good_evil >= TRACK_THRESHOLD:
		return "good"
	if good_evil <= -TRACK_THRESHOLD:
		return "evil"
	return "neutral"


## Current tendency of a creature: the PC follows the alignment axis; others follow their
## `alignment_track` (pc = mirror the PC) or, when unset, the sign of their `values.good_evil`.
static func tendency(state: GameState, c: Creature) -> String:
	for flag in c.track_flags:
		if state.flags.get(flag, false):
			return str(c.track_flags[flag])
	var mode := c.track_mode
	if mode == "auto":
		if c.id == state.pc_id():
			return tendency_for(int(state.alignment.get("good_evil", 0)))
		var v := float(c.data.get("values", {}).get("good_evil", 0))
		return "good" if v > 0 else ("evil" if v < 0 else "neutral")
	if mode == "pc":
		var pc := state.pc()
		return "neutral" if pc == null or pc == c else tendency(state, pc)
	return mode


static func class_allows(cdef: Dictionary, track: String) -> bool:
	return track in cdef.get("allowed_tracks", TRACKS)


static func total_levels(c: Creature) -> int:
	var n := 0
	for k in c.class_levels:
		n += int(c.class_levels[k])
	return n


## Learns every skill the creature now qualifies for; returns the newly learned skill dicts.
static func sync(state: GameState, c: Creature) -> Array:
	var out: Array = []
	if c == null or state == null or state.pack == null:
		return out
	var track := tendency(state, c)
	for cid in c.class_levels:
		var cdef: Dictionary = state.pack.classes.get(cid, {})
		if cdef.is_empty() or not class_allows(cdef, track):
			continue
		var lv := int(c.class_levels[cid])
		for s in cdef.get("skills", []):
			var st := str(s.get("track", "common"))
			if s.get("pick", false):
				continue
			if int(s.get("level", 1)) <= lv and (st == "common" or st == track) and not (str(s.id) in c.learned_skills):
				learn(state, c, str(s.id), true)
				out.append(state.pack.class_skill(str(s.id)))
	return out


## Learns one skill regardless of class or tendency (story grants use this). Idempotent.
static func learn(state: GameState, c: Creature, sid: String, fresh: bool = true) -> bool:
	var s: Dictionary = state.pack.class_skill(sid)
	if s.is_empty():
		return false
	var newly := not (sid in c.learned_skills)
	if newly:
		c.learned_skills.append(sid)
		var per := int(s.get("grants", {}).get("hp_per_level", 0))
		if per > 0:
			c.max_hp += per * c.level
			c.hp += per * c.level
	apply_grants(state, c, s, fresh and newly)
	return newly


## Extra hit points per level from learned skills and feats (`grants.hp_per_level`).
static func hp_bonus_per_level(state: GameState, c: Creature) -> int:
	var n := 0
	for sid in c.learned_skills:
		n += int(state.pack.class_skill(str(sid)).get("grants", {}).get("hp_per_level", 0))
	return n


## Applies a skill's grants. Safe to repeat (save load re-applies every learned skill).
## `refill` also tops up current spell slots to the new maximum.
static func apply_grants(state: GameState, c: Creature, s: Dictionary, refill: bool) -> void:
	var g: Dictionary = s.get("grants", {})
	var cdef: Dictionary = state.pack.classes.get(str(s.get("class", "")), {})
	var i := 0
	for m in g.get("modifiers", []):
		var mod: Dictionary = m.duplicate(true)
		mod.id = "skill_%s_%d" % [s.id, i]
		mod.duration = "permanent"
		mod.source = MOD_SOURCE
		if not mod.has("label"):
			mod.label = str(s.get("name", s.id))
		c.add_modifier(mod)
		i += 1
	for f in g.get("features", []):
		if c.feature(str(f.id)).is_empty():
			c.features.append(f.duplicate(true))
		if f.has("uses") and not c.feature_uses.has(f.id):
			c.feature_uses[f.id] = int(f.uses)
	var ability := str(cdef.get("spellcasting_ability", c.spellcasting_ability))
	for sp in g.get("spells", []):
		if not (str(sp) in c.spells):
			c.spells.append(str(sp))
		if c.feature(str(sp)).is_empty():
			var sf := SpellBook.feature_for(str(sp), ability)
			if not sf.is_empty():
				c.features.append(sf)
	var slots: Dictionary = g.get("spell_slots", {})
	for k in slots:
		var mx := maxi(int(c.spell_slots_max.get(str(k), 0)), int(slots[k]))
		c.spell_slots_max[str(k)] = mx
		if refill or not c.spell_slots.has(str(k)):
			c.spell_slots[str(k)] = mx
	for sk in g.get("skill_profs", []):
		if not (sk in c.skill_profs):
			c.skill_profs.append(sk)
	for sk in g.get("expertise", []):
		if not (sk in c.skill_profs):
			c.skill_profs.append(sk)
		if not (sk in c.expertise):
			c.expertise.append(sk)


static func reapply(state: GameState, c: Creature) -> void:
	for sid in c.learned_skills:
		var s: Dictionary = state.pack.class_skill(str(sid))
		if not s.is_empty():
			apply_grants(state, c, s, false)


## Why `c` can't change into `target` right now ("" when it can). mode: "change" | "multiclass".
static func change_block_reason(state: GameState, c: Creature, target: String, mode: String) -> String:
	var cdef: Dictionary = state.pack.classes.get(target, {})
	if cdef.is_empty():
		return "未知职业"
	if state.class_change_used:
		return "本次长休前已经转换过职业"
	var track := tendency(state, c)
	if not class_allows(cdef, track):
		return "%s不接纳%s倾向" % [cdef.get("name", target), Zh.track(track)]
	if mode == "change" and c.class_levels.size() == 1 and c.class_levels.has(target):
		return "已经是%s" % cdef.get("name", target)
	if mode == "multiclass" and c.current_class == target:
		return "升级已经投入%s" % cdef.get("name", target)
	return ""


## Change class or multiclass. Never removes learned skills. Returns {ok, reason, learned: [skill dicts]}.
static func change_class(state: GameState, c: Creature, target: String, mode: String = "change") -> Dictionary:
	var why := change_block_reason(state, c, target, mode)
	if why != "":
		return {"ok": false, "reason": why, "learned": []}
	if mode == "change":
		var lv := maxi(total_levels(c), c.level)
		c.class_levels = {target: lv}
	elif not c.class_levels.has(target):
		c.class_levels[target] = 0
	c.current_class = target
	state.class_change_used = true
	var learned := sync(state, c)
	var cname := str(state.pack.classes[target].get("name", target))
	state.add_journal(("%s 转职为%s，已习得的技能全部保留。" if mode == "change" else "%s 开始兼修%s，之后的升级将投入该职业。") % [c.name, cname])
	for s in learned:
		state.add_journal("%s 习得「%s」。" % [c.name, s.get("name", s.id)])
	state.changed.emit()
	return {"ok": true, "reason": "", "learned": learned}


## Adds gained character levels to the creature's current class and learns what unlocks.
static func on_level_up(state: GameState, c: Creature, gained: int) -> Array:
	if c.current_class == "" or gained <= 0:
		return []
	c.class_levels[c.current_class] = int(c.class_levels.get(c.current_class, 0)) + gained
	return sync(state, c)


## "战士 2 / 游荡者 1"
static func levels_text(state: GameState, c: Creature) -> String:
	var parts: Array = []
	for cid in c.class_levels:
		if int(c.class_levels[cid]) > 0:
			parts.append("%s %d" % [class_label(state, cid), int(c.class_levels[cid])])
	return " / ".join(parts) if not parts.is_empty() else "无职业"


static func class_label(state: GameState, cid: String) -> String:
	return str(state.pack.classes.get(cid, {}).get("name", Zh.klass(cid)))


static func track_name(state: GameState, cid: String, track: String) -> String:
	return str(state.pack.classes.get(cid, {}).get("tracks", {}).get(track, {}).get("name", Zh.track(track)))


## Where a skill comes from, e.g. "战士·守誓者 1 级".
static func skill_source(state: GameState, s: Dictionary) -> String:
	if s.get("feat", false):
		return "专长"
	var cid := str(s.get("class", ""))
	var st := str(s.get("track", "common"))
	var tname := "通用" if st == "common" else track_name(state, cid, st)
	return "%s·%s %d 级" % [class_label(state, cid), tname, int(s.get("level", 1))]


## Why an unlearned skill of class `cid` isn't learned yet ("" when it would be learned on sync).
static func skill_lock_reason(state: GameState, c: Creature, s: Dictionary) -> String:
	var cid := str(s.get("class", ""))
	var cdef: Dictionary = state.pack.classes.get(cid, {})
	var track := tendency(state, c)
	var st := str(s.get("track", "common"))
	var parts: Array = []
	if s.get("feat", false):
		return "" if track_ok(track, s) else "需要%s倾向" % Zh.track(str(s.get("track", "common")))
	if int(c.class_levels.get(cid, 0)) < int(s.get("level", 1)):
		parts.append("%s %d 级" % [class_label(state, cid), int(s.get("level", 1))])
	if s.get("pick", false):
		var done := str(c.picks_done.get("%s:%d" % [cid, int(s.get("level", 1))], ""))
		if done != "":
			return "同级进阶已选「%s」" % state.pack.class_skill(done).get("name", done)
	if st != "common" and st != track:
		parts.append("%s倾向" % Zh.track(st))
	elif not class_allows(cdef, track):
		parts.append("回到%s接纳的倾向" % class_label(state, cid))
	if parts.is_empty() and s.get("pick", false):
		return "进阶可选：到「升级」页选择"
	return ("需要" + "、".join(parts)) if not parts.is_empty() else ""


static func track_ok(track: String, s: Dictionary) -> bool:
	var st := str(s.get("track", "common"))
	return st == "common" or st == track


# --- level-up choices --------------------------------------------------------

## A choose-one set must offer 2-3 options on every tendency the class accepts (one option is not a
## choice; more than three crowds a phone screen).
static func pick_set_problems(cdef: Dictionary) -> Array:
	var out: Array = []
	var by_level := {}
	for s in cdef.get("skills", []):
		if s.get("pick", false):
			var lv := int(s.get("level", 1))
			if not by_level.has(lv):
				by_level[lv] = []
			by_level[lv].append(str(s.get("track", "common")))
	for lv in by_level:
		for t in cdef.get("allowed_tracks", TRACKS):
			var n: int = by_level[lv].filter(func(x): return x == "common" or x == t).size()
			if n < 2 or n > 3:
				out.append("%d 级进阶在「%s」倾向下有 %d 个选项（需要 2–3 个）" % [lv, Zh.track(t), n])
	return out

## Unanswered choose-one sets: [{key, class, level, options: [skill], available: [skill]}].
## A set is offered while the class accepts the creature's tendency and at least one option fits it.
static func pending_picks(state: GameState, c: Creature) -> Array:
	var out: Array = []
	if c == null or state == null or state.pack == null:
		return out
	var track := tendency(state, c)
	for cid in c.class_levels:
		var cdef: Dictionary = state.pack.classes.get(cid, {})
		if cdef.is_empty() or not class_allows(cdef, track):
			continue
		for lv in range(1, int(c.class_levels[cid]) + 1):
			var key := "%s:%d" % [cid, lv]
			if c.picks_done.has(key):
				continue
			var opts := pick_options(state, str(cid), lv)
			var avail := opts.filter(func(x): return track_ok(track, x))
			if not avail.is_empty():
				out.append({"key": key, "class": str(cid), "level": lv, "options": opts, "available": avail})
	return out


## Every option of a class level's choose-one set, whatever the tendency (skill dicts with "class").
static func pick_options(state: GameState, cid: String, lv: int) -> Array:
	var out: Array = []
	for s in state.pack.classes.get(cid, {}).get("skills", []):
		if s.get("pick", false) and int(s.get("level", 1)) == lv:
			out.append(state.pack.class_skill(str(s.id)))
	return out


## Learns the chosen option; returns "" or why it was refused.
static func choose_pick(state: GameState, c: Creature, key: String, sid: String) -> String:
	for p in pending_picks(state, c):
		if p.key != key:
			continue
		for s in p.available:
			if str(s.id) == sid:
				c.picks_done[key] = sid
				learn(state, c, sid, true)
				state.add_journal("%s 在%s %d 级选择了「%s」。" % [c.name, class_label(state, p["class"]), p.level, s.get("name", sid)])
				state.changed.emit()
				return ""
		return "这个选项不适合当前倾向"
	return "没有待选的进阶"


## The option a companion would take: its tendency's track skill first, else the first common one.
static func recommended_pick(state: GameState, c: Creature, p: Dictionary) -> String:
	var track := tendency(state, c)
	for s in p.available:
		if str(s.get("track", "common")) == track:
			return str(s.id)
	return str(p.available[0].id) if not p.available.is_empty() else ""


## Character levels with an unanswered ability bump / feat choice.
static func pending_asi(c: Creature) -> Array:
	var out: Array = []
	for lv in asi_levels():
		if int(lv) <= c.level and not c.asi_done.has(str(int(lv))):
			out.append(int(lv))
	return out


static func pending_count(state: GameState, c: Creature) -> int:
	return pending_picks(state, c).size() + pending_asi(c).size()


## "" when `bumps` ({ability: points}) is a legal ability bump for this creature.
static func asi_problem(c: Creature, bumps: Dictionary) -> String:
	var total := 0
	for ab in bumps:
		var n := int(bumps[ab])
		if not ab in Srd.ABILITIES or n < 0 or n > ASI_POINTS:
			return "无效的属性加值"
		if int(c.abilities.get(ab, 10)) + n > ABILITY_MAX:
			return "%s不能超过 %d" % [Zh.ability(ab), ABILITY_MAX]
		total += n
	if total != ASI_POINTS:
		return "需要分配 %d 点（还剩 %d 点）" % [ASI_POINTS, ASI_POINTS - total]
	return ""


## Applies an ability bump at character level `lv`. A higher Constitution modifier raises max HP for
## every level already gained (SRD rule).
static func apply_asi(state: GameState, c: Creature, lv: int, bumps: Dictionary) -> String:
	if not lv in pending_asi(c):
		return "这一级没有待选的属性提升"
	var why := asi_problem(c, bumps)
	if why != "":
		return why
	var con_before := c.ability_mod("con")
	var parts: Array = []
	for ab in bumps:
		if int(bumps[ab]) > 0:
			c.abilities[ab] = int(c.abilities.get(ab, 10)) + int(bumps[ab])
			parts.append("%s +%d" % [Zh.ability(ab), int(bumps[ab])])
	var hp_gain := (c.ability_mod("con") - con_before) * c.level
	if hp_gain > 0:
		c.max_hp += hp_gain
		c.hp += hp_gain
	c.asi_done[str(lv)] = {"kind": "asi", "abilities": bumps.duplicate()}
	state.add_journal("%s 在 %d 级提升了属性：%s。" % [c.name, lv, "、".join(parts)])
	state.changed.emit()
	return ""


## Feats this creature may take now: not yet learned and fitting its tendency.
static func feat_options(state: GameState, c: Creature) -> Array:
	var track := tendency(state, c)
	var out: Array = []
	for ft in feats():
		if not (str(ft.id) in c.learned_skills) and track_ok(track, ft):
			out.append(state.pack.class_skill(str(ft.id)))
	return out


static func take_feat(state: GameState, c: Creature, lv: int, fid: String) -> String:
	if not lv in pending_asi(c):
		return "这一级没有待选的属性提升"
	for ft in feat_options(state, c):
		if str(ft.id) == fid:
			c.asi_done[str(lv)] = {"kind": "feat", "skill": fid}
			learn(state, c, fid, true)
			state.add_journal("%s 在 %d 级获得专长「%s」。" % [c.name, lv, ft.get("name", fid)])
			state.changed.emit()
			return ""
	return "这个专长现在不能选"


## What a class level unlocks on each tendency, for previews: {common|good|evil: [skill]} where each
## skill carries "pick" when it is one option of a choose-one set.
static func level_preview(state: GameState, cid: String, lv: int) -> Dictionary:
	var out := {"common": [], "good": [], "evil": []}
	for s in state.pack.classes.get(cid, {}).get("skills", []):
		if int(s.get("level", 1)) == lv:
			out[str(s.get("track", "common"))].append(state.pack.class_skill(str(s.id)))
	return out


## Skills a change / multiclass into `target` would learn right away on the current tendency.
static func change_preview(state: GameState, c: Creature, target: String, mode: String) -> Array:
	var cdef: Dictionary = state.pack.classes.get(target, {})
	var track := tendency(state, c)
	if cdef.is_empty() or not class_allows(cdef, track):
		return []
	var lv := maxi(total_levels(c), c.level) if mode == "change" else int(c.class_levels.get(target, 0))
	var out: Array = []
	for s in cdef.get("skills", []):
		if not s.get("pick", false) and int(s.get("level", 1)) <= lv and track_ok(track, s) and not (str(s.id) in c.learned_skills):
			out.append(state.pack.class_skill(str(s.id)))
	return out


## Choose-one sets a change / multiclass into `target` would open for picking.
static func change_pick_count(state: GameState, c: Creature, target: String, mode: String) -> int:
	var cdef: Dictionary = state.pack.classes.get(target, {})
	var track := tendency(state, c)
	if cdef.is_empty() or not class_allows(cdef, track):
		return 0
	var lv := maxi(total_levels(c), c.level) if mode == "change" else int(c.class_levels.get(target, 0))
	var n := 0
	for l in range(1, lv + 1):
		if not c.picks_done.has("%s:%d" % [target, l]) and pick_options(state, target, l).any(func(x): return track_ok(track, x)):
			n += 1
	return n


## Why an option of a choose-one set (or a feat) can't be taken on the current tendency ("" if it can).
static func option_lock_reason(state: GameState, c: Creature, s: Dictionary) -> String:
	var st := str(s.get("track", "common"))
	if track_ok(tendency(state, c), s):
		return ""
	return "需要%s倾向（善恶 %s %+d）" % [Zh.track(st), "≥" if st == "good" else "≤", TRACK_THRESHOLD if st == "good" else -TRACK_THRESHOLD]


## Answers every pending choice the way a companion would: recommended picks, and an ability bump
## on the class's primary ability (+2, or +1/+1 when that would pass the cap). Returns how many.
static func auto_resolve(state: GameState, c: Creature) -> int:
	var n := 0
	var guard := 0
	while guard < 40:
		guard += 1
		var picks := pending_picks(state, c)
		if picks.is_empty():
			break
		if choose_pick(state, c, picks[0].key, recommended_pick(state, c, picks[0])) != "":
			break
		n += 1
	for lv in pending_asi(c):
		if apply_asi(state, c, lv, recommended_asi(state, c)) == "":
			n += 1
	return n


static func recommended_asi(state: GameState, c: Creature) -> Dictionary:
	var prim: Array = state.pack.class_def(c.current_class).get("start", {}).get("primary", [])
	var order: Array = prim.duplicate()
	var rest: Array = Srd.ABILITIES.duplicate()
	rest.sort_custom(func(a, b): return int(c.abilities.get(a, 10)) > int(c.abilities.get(b, 10)))
	for a in rest:
		if not a in order:
			order.append(a)
	for a in order:
		if int(c.abilities.get(a, 10)) + ASI_POINTS <= ABILITY_MAX:
			return {a: ASI_POINTS}
	var out := {}
	for a in order:
		if int(c.abilities.get(a, 10)) < ABILITY_MAX:
			out[a] = 1
			if out.size() == ASI_POINTS:
				return out
	return out
