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

const DEFAULTS_PATH := "res://data/classes.json"
const TRACK_THRESHOLD := 10
const TRACKS := ["good", "neutral", "evil"]
const SKILL_TRACKS := ["common", "good", "evil"]
const TRACK_MODES := ["auto", "pc", "good", "neutral", "evil"]
const MOD_SOURCE := "class_skill"

static var _defaults := []


static func default_classes() -> Array:
	if _defaults.is_empty():
		var f := FileAccess.open(DEFAULTS_PATH, FileAccess.READ)
		if f != null:
			var d = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_defaults = d.get("classes", [])
	return _defaults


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
	apply_grants(state, c, s, fresh and newly)
	return newly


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
	if int(c.class_levels.get(cid, 0)) < int(s.get("level", 1)):
		parts.append("%s %d 级" % [class_label(state, cid), int(s.get("level", 1))])
	if st != "common" and st != track:
		parts.append("%s倾向" % Zh.track(st))
	elif not class_allows(cdef, track):
		parts.append("回到%s接纳的倾向" % class_label(state, cid))
	return ("需要" + "、".join(parts)) if not parts.is_empty() else ""
