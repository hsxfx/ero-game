class_name GameState
extends RefCounted
## All mutable run state. Serializable via to_save()/load_save(); the pack itself is never saved.

signal changed

const SAVE_FORMAT := 1
const PREP_BUFF_SOURCE := "prep"

var pack: ContentPack
var creatures := {}
## Character-creation override for the PC ({} = the pack's PC as written).
var pc_build := {}
var party_ids: Array = []
var companion_modes := {}
## Companions who enter the next fight (幕间 战备). Empty = whole living party. PC is always included.
var fight_party_ids: Array = []
var flags := {}
var relationships := {}
## Character id -> the last affinity change (signed), i.e. their current mood toward the PC.
var moods := {}
var alignment := {"good_evil": 0, "law_chaos": 0}
var reputation := {}
## exclusive group -> chosen choice id (mutually exclusive branches)
var exclusive := {}
var inventory := {}
## creature id -> {slot: item id}; see Gear.
var equipment := {}
var gold := 0
var xp := 0
var chapter_id := ""
var node_id := ""
## Legacy save field from the retired walkable map; scene/hub play no longer writes it.
var map_position := Vector2.ZERO
var used_rules := {}
var seen_nodes := {}
var journal: Array = []
## Spoken lines, player choices and pack journal notes, oldest first. See Journal.dialogue_history.
var dialogue_log: Array = []
## Choices that moved good/evil, newest last: [{text, delta, chapter}] (journal moral track).
var deeds: Array = []
var playtime_s := 0.0
var rng_seed := 0
## Change class / multiclass is allowed once per long rest (ClassSystem).
var class_change_used := false
## Difficulty preset id (Difficulty.IDS); saved with the run.
var difficulty := Difficulty.DEFAULT


func _init(p_pack: ContentPack = null) -> void:
	pack = p_pack


func new_game(pc_id: String = "") -> void:
	creatures.clear()
	pc_build = {}
	pack.clear_character_overrides()
	party_ids.clear()
	fight_party_ids.clear()
	flags = pack.start.get("flags", {}).duplicate(true)
	relationships.clear()
	moods.clear()
	var al: Dictionary = pack.start.get("alignment", {})
	alignment = {"good_evil": int(al.get("good_evil", 0)), "law_chaos": int(al.get("law_chaos", 0))}
	reputation.clear()
	for f in pack.factions:
		reputation[f] = int(pack.factions[f].get("initial", 0))
	exclusive.clear()
	inventory = pack.start.get("inventory", {}).duplicate(true)
	equipment = pack.start.get("equipment", {}).duplicate(true)
	gold = int(pack.start.get("gold", 0))
	xp = 0
	var pid := pc_id if pc_id != "" else pack.default_pc_id()
	party_ids.append(pid)
	for cid in pack.start.get("party", []):
		recruit(cid)
	chapter_id = pack.entry_chapter_id()
	node_id = ""
	map_position = Vector2.ZERO
	used_rules.clear()
	seen_nodes.clear()
	journal.clear()
	dialogue_log.clear()
	deeds.clear()
	playtime_s = 0.0
	rng_seed = randi()
	class_change_used = false
	Gear.reapply_all(self)
	changed.emit()


## Starts this pack (after new_game()) from the end state of the chapter it continues, per the
## manifest's `start.carry`: the listed flags and characters (level, HP, classes, learned
## skills), the created PC (pc_build), the run's difficulty, plus party, gold, XP, inventory, relationships, alignment, reputation, journal, dialogue log, deeds and
## playtime. The party then takes a long rest. Sets `<previous chapter>_imported` so the recap is skipped. Returns
## {"dropped_items": [...], "dropped_party": [...]} for things this pack doesn't define.
func carry_from(prev: GameState) -> Dictionary:
	var carry: Dictionary = pack.start.get("carry", {})
	var out := {"dropped_items": [], "dropped_party": []}
	for f in carry.get("flags", []):
		if prev.flags.has(f):
			flags[f] = prev.flags[f]
	flags[prev.chapter_id + "_imported"] = true
	var carried: Array = carry.get("characters", [])
	var pid := prev.pc_id()
	party_ids.clear()
	creatures.clear()
	pack.clear_character_overrides()
	pc_build = prev.pc_build.duplicate(true)
	difficulty = prev.difficulty
	if not pc_build.is_empty():
		pack.set_character_override(pid, pc_build)
	for cid in prev.party_ids:
		if pack.character(cid).is_empty():
			out.dropped_party.append(cid)
		elif not cid in party_ids:
			party_ids.append(cid)
	if party_ids.is_empty() or party_ids[0] != pid:
		party_ids.push_front(pack.default_pc_id())
	for cid in prev.creatures:
		if (cid in carried or cid == pid) and not pack.character(cid).is_empty():
			var c := creature(cid)
			c.load_save(prev.creatures[cid].to_save())
			ClassSystem.reapply(self, c)
	for cid in party_ids.slice(1):
		creature(cid).faction = "party"
	companion_modes = prev.companion_modes.duplicate()
	fight_party_ids = []
	for cid in prev.fight_party_ids:
		if str(cid) in party_ids:
			fight_party_ids.append(str(cid))
	relationships = prev.relationships.duplicate()
	moods = prev.moods.duplicate()
	alignment = prev.alignment.duplicate()
	for f in prev.reputation:
		reputation[f] = int(prev.reputation[f])
	inventory = {}
	for iid in prev.inventory:
		if pack.item(iid).is_empty():
			out.dropped_items.append(iid)
		else:
			inventory[iid] = prev.inventory[iid]
	equipment = {}
	for cid in prev.equipment:
		var worn: Dictionary = prev.equipment[cid]
		for slot in worn:
			var iid := str(worn[slot])
			if pack.item(iid).is_empty():
				out.dropped_items.append(iid)
			elif cid in party_ids:
				if not equipment.has(cid):
					equipment[cid] = {}
				equipment[cid][slot] = iid
			else:
				inventory[iid] = int(inventory.get(iid, 0)) + 1
	gold = prev.gold
	xp = prev.xp
	used_rules = prev.used_rules.duplicate()
	journal = prev.journal.duplicate()
	dialogue_log = prev.dialogue_log.duplicate(true)
	deeds = prev.deeds.duplicate(true)
	playtime_s = prev.playtime_s
	rng_seed = prev.rng_seed
	keep_devoted()
	Gear.reapply_all(self)
	# Chapter packs have no rest nodes: without this, HP, spell slots, feature uses, stamina and
	# injuries would never recover across the campaign.
	long_rest()
	add_journal("章节之间，队伍得到了休整：生命值、法术位与体力已恢复。")
	changed.emit()
	return out


func creature(cid: String) -> Creature:
	if cid == "pc":
		cid = pc_id()
	if creatures.has(cid):
		return creatures[cid]
	var d := pack.character(cid)
	if d.is_empty():
		return null
	var c := Creature.from_dict(d)
	creatures[cid] = c
	var start_skills: Array = c.learned_skills.duplicate()
	c.learned_skills.clear()
	for sid in start_skills:
		ClassSystem.learn(self, c, str(sid), true)
	ClassSystem.sync(self, c)
	return c


## Installs a character-creation result (CharacterBuilder.build) for the PC and its start flags.
func apply_build(build: Dictionary, start_flags: Dictionary = {}) -> void:
	var pid := pc_id()
	pc_build = build.duplicate(true)
	pack.set_character_override(pid, pc_build)
	creatures.erase(pid)
	for f in start_flags:
		flags[f] = start_flags[f]
	pc()


func pc_id() -> String:
	return party_ids[0] if not party_ids.is_empty() else ""


func pc() -> Creature:
	return creature(pc_id())


func party() -> Array:
	return party_ids.map(func(i): return creature(i))


func companions() -> Array:
	return party_ids.slice(1).map(func(i): return creature(i))


## Living members who will stand in the next combat. Empty `fight_party_ids` means the whole party.
func fight_party() -> Array:
	var ids: Array = fight_party_ids.duplicate() if not fight_party_ids.is_empty() else party_ids.duplicate()
	var pid := pc_id()
	if pid != "" and not pid in ids:
		ids.push_front(pid)
	var out: Array = []
	var seen := {}
	for cid in ids:
		var id := str(cid)
		if seen.has(id) or not id in party_ids:
			continue
		seen[id] = true
		var c := creature(id)
		if c != null and not c.dead:
			out.append(c)
	return out


## 幕间 战备: who stands in the next fight. The PC is always included. Pass [] to use the whole party.
func set_fight_party(ids: Array) -> Array:
	if ids.is_empty():
		fight_party_ids.clear()
		changed.emit()
		return []
	var out: Array = []
	var pid := pc_id()
	if pid != "":
		out.append(pid)
	for cid in ids:
		var id := "pc" if str(cid) == "pc" else str(cid)
		if id == "pc":
			id = pid
		if id == pid or not id in party_ids or id in out:
			continue
		out.append(id)
	fight_party_ids = out
	changed.emit()
	return fight_party_ids


## 幕间 战备: apply a modifier that lasts the next fight (`duration: encounter` by default).
func apply_prep_buff(cid: String, mod: Dictionary) -> bool:
	if cid == "pc":
		cid = pc_id()
	if not cid in party_ids:
		return false
	var c := creature(cid)
	if c == null:
		return false
	var m: Dictionary = mod.duplicate(true)
	m.source = PREP_BUFF_SOURCE
	if not m.has("duration"):
		m.duration = "encounter"
	if not m.has("id"):
		m.id = "prep_%s_%s" % [cid, str(m.get("key", "buff"))]
	if not m.has("label"):
		m.label = "战备"
	c.add_modifier(m)
	changed.emit()
	return true


## Drops 战备 modifiers. Empty cid clears the whole party.
func clear_prep_buffs(cid: String = "") -> void:
	if cid == "pc":
		cid = pc_id()
	if cid != "":
		var c := creature(cid)
		if c != null:
			c.remove_modifiers_from(PREP_BUFF_SOURCE)
	else:
		for c in party():
			c.remove_modifiers_from(PREP_BUFF_SOURCE)
	changed.emit()


func recruit(cid: String) -> void:
	if cid in party_ids or pack.character(cid).is_empty():
		return
	party_ids.append(cid)
	var c := creature(cid)
	c.faction = "party"
	if not companion_modes.has(cid):
		companion_modes[cid] = str(pack.character(cid).get("default_mode", "follow"))
	if is_devoted(cid):
		relationships[cid] = maxi(int(relationships.get(cid, 0)), devotion_floor(cid))
	changed.emit()


## Returns false when the companion stays: devoted retainers never leave the PC.
func dismiss(cid: String) -> bool:
	if is_devoted(cid):
		return false
	if party_ids.find(cid) > 0:
		Gear.strip(self, cid)
		party_ids.erase(cid)
		changed.emit()
	return true


## A devoted retainer (character `devotion_floor`) loves the PC no matter what: their affinity
## still swings with every choice but never drops below the floor, and they never leave.
func is_devoted(cid: String) -> bool:
	return pack.character(cid).has("devotion_floor")


func devotion_floor(cid: String) -> int:
	return int(pack.character(cid).get("devotion_floor", 0))


## Applies an affinity change and records it as the character's mood.
## Returns {before, after, floored} (floored: a devoted retainer's dip stopped at the floor).
func change_relationship(cid: String, delta: int) -> Dictionary:
	var before := int(relationships.get(cid, 0))
	var after := before + delta
	var floored := false
	if is_devoted(cid) and after < devotion_floor(cid):
		after = devotion_floor(cid)
		floored = delta < 0
	relationships[cid] = after
	if delta != 0:
		moods[cid] = delta
	return {"before": before, "after": after, "floored": floored}


## Devoted retainers the pack starts in the party are always in it, at or above their floor
## (older saves and carried runs could have lost them).
func keep_devoted() -> void:
	for cid in pack.start.get("party", []):
		if is_devoted(str(cid)) and not str(cid) in party_ids:
			recruit(str(cid))
	for cid in party_ids:
		if is_devoted(cid):
			relationships[cid] = maxi(int(relationships.get(cid, 0)), devotion_floor(cid))


func set_mode(cid: String, mode: String) -> void:
	if mode in Combat.MODES and cid in party_ids:
		companion_modes[cid] = mode
		changed.emit()


## Returns the class skills party members learned because their tendency changed.
func change_alignment(axis: String, delta: int) -> Array:
	alignment[axis] = Morality.clamp_axis(int(alignment.get(axis, 0)) + delta)
	return sync_classes()


## Learns newly unlocked class skills across the party; journals and returns [{who, skill}].
func sync_classes() -> Array:
	var out: Array = []
	for c in party():
		for s in ClassSystem.sync(self, c):
			out.append({"who": c.name, "skill": s})
			add_journal("%s 习得「%s」。" % [c.name, s.get("name", s.id)])
	return out


func tendency() -> String:
	return ClassSystem.tendency(self, pc())


func change_reputation(faction: String, delta: int) -> void:
	reputation[faction] = Morality.clamp_axis(int(reputation.get(faction, 0)) + delta)


func alignment_name() -> String:
	return Morality.alignment_name(int(alignment.good_evil), int(alignment.law_chaos))


func mark_rules(ids) -> void:
	for r in ids:
		used_rules[str(r)] = true


func add_journal(text: String) -> void:
	journal.append(text)
	if journal.size() > 200:
		journal = journal.slice(journal.size() - 200)


const MAX_DIALOGUE := 300
const MAX_DEEDS := 40


## Appends a dialogue-history entry {kind, text, ...}. Caps at MAX_DIALOGUE, oldest dropped.
func add_dialogue(entry: Dictionary) -> void:
	var e := entry.duplicate(true)
	if str(e.get("chapter", "")) == "":
		e.chapter = chapter_id
	if str(e.get("node", "")) == "":
		e.node = node_id
	dialogue_log.append(e)
	if dialogue_log.size() > MAX_DIALOGUE:
		dialogue_log = dialogue_log.slice(dialogue_log.size() - MAX_DIALOGUE)


func add_deed(text: String, delta: int) -> void:
	if text.strip_edges() == "" or delta == 0:
		return
	deeds.append({"text": text.strip_edges(), "delta": delta, "chapter": chapter_id})
	if deeds.size() > MAX_DEEDS:
		deeds = deeds.slice(deeds.size() - MAX_DEEDS)


func long_rest() -> void:
	class_change_used = false
	for c in party():
		c.long_rest()
	mark_rules(["resting"])


func short_rest() -> void:
	for c in party():
		c.short_rest()
	mark_rules(["resting"])


func gain_xp(amount: int) -> void:
	xp += amount
	var lvl := Srd.level_for_xp(xp)
	for c in party():
		if lvl > c.level:
			var gained: int = lvl - c.level
			var base: Dictionary = pack.character(c.id)
			var per := int(base.get("hp_per_level", 6))
			if c.current_class != str(base.get("class", c.current_class)):
				per = int(pack.class_def(c.current_class).get("hp_per_level", per))
			c.level = lvl
			c.max_hp += gained * (maxi(per + c.ability_mod("con"), 1) + ClassSystem.hp_bonus_per_level(self, c))
			c.hp = c.max_hp
			add_journal("%s 升到了 %d 级。" % [c.name, lvl])
			for sk in ClassSystem.on_level_up(self, c, gained):
				add_journal("%s 习得「%s」。" % [c.name, sk.get("name", sk.id)])
			var n := ClassSystem.pending_count(self, c)
			if n > 0:
				add_journal("%s 有 %d 项升级选择待定（角色卡「升级」）。" % [c.name, n])


func to_save() -> Dictionary:
	var cs := {}
	for cid in creatures:
		cs[cid] = creatures[cid].to_save()
	return {
		"format": SAVE_FORMAT,
		"pack": {"id": pack.id, "version": pack.version, "schema_version": pack.schema_version},
		"party_ids": party_ids.duplicate(), "companion_modes": companion_modes.duplicate(),
		"fight_party_ids": fight_party_ids.duplicate(),
		"creatures": cs, "flags": flags.duplicate(true), "relationships": relationships.duplicate(), "moods": moods.duplicate(),
		"alignment": alignment.duplicate(), "reputation": reputation.duplicate(), "exclusive": exclusive.duplicate(),
		"inventory": inventory.duplicate(), "equipment": equipment.duplicate(true), "gold": gold, "xp": xp,
		"chapter_id": chapter_id, "node_id": node_id,
		"map_position": [map_position.x, map_position.y],
		"used_rules": used_rules.keys(), "seen_nodes": seen_nodes.keys(),
		"journal": journal.duplicate(), "dialogue_log": dialogue_log.duplicate(true),
		"deeds": deeds.duplicate(true), "playtime_s": playtime_s, "rng_seed": rng_seed,
		"class_change_used": class_change_used, "difficulty": difficulty,
		"pc_build": pc_build.duplicate(true),
	}


func load_save(s: Dictionary) -> void:
	creatures.clear()
	pack.clear_character_overrides()
	pc_build = s.get("pc_build", {}).duplicate(true)
	var saved_party: Array = s.get("party_ids", [])
	if not pc_build.is_empty() and not saved_party.is_empty():
		pack.set_character_override(str(saved_party[0]), pc_build)
	var al0: Dictionary = s.get("alignment", {})
	alignment = {"good_evil": int(al0.get("good_evil", 0)), "law_chaos": int(al0.get("law_chaos", 0))}
	party_ids = s.get("party_ids", []).duplicate()
	companion_modes = s.get("companion_modes", {}).duplicate()
	fight_party_ids = s.get("fight_party_ids", []).duplicate()
	var cs: Dictionary = s.get("creatures", {})
	for cid in cs:
		var c := creature(cid)
		if c != null:
			c.load_save(cs[cid])
			ClassSystem.reapply(self, c)
	for cid in party_ids.slice(1):
		var c := creature(cid)
		if c != null:
			c.faction = "party"
	flags = s.get("flags", {}).duplicate(true)
	relationships = s.get("relationships", {}).duplicate()
	moods = s.get("moods", {}).duplicate()
	var al: Dictionary = s.get("alignment", {})
	alignment = {"good_evil": int(al.get("good_evil", 0)), "law_chaos": int(al.get("law_chaos", 0))}
	reputation = {}
	var rep: Dictionary = s.get("reputation", {})
	for f in rep:
		reputation[f] = int(rep[f])
	exclusive = s.get("exclusive", {}).duplicate()
	inventory = s.get("inventory", {}).duplicate()
	equipment = s.get("equipment", {}).duplicate(true)
	Gear.reapply_all(self)
	gold = int(s.get("gold", 0))
	xp = int(s.get("xp", 0))
	chapter_id = str(s.get("chapter_id", pack.entry_chapter_id()))
	node_id = str(s.get("node_id", ""))
	var mp: Array = s.get("map_position", [0, 0])
	map_position = Vector2(float(mp[0]), float(mp[1]))
	used_rules.clear()
	for r in s.get("used_rules", []):
		used_rules[r] = true
	seen_nodes.clear()
	for n in s.get("seen_nodes", []):
		seen_nodes[n] = true
	journal = s.get("journal", []).duplicate()
	dialogue_log = s.get("dialogue_log", []).duplicate(true)
	deeds = s.get("deeds", []).duplicate(true)
	playtime_s = float(s.get("playtime_s", 0.0))
	rng_seed = int(s.get("rng_seed", 0))
	class_change_used = bool(s.get("class_change_used", false))
	difficulty = Difficulty.valid(str(s.get("difficulty", Difficulty.DEFAULT)))
	keep_devoted()
	changed.emit()
