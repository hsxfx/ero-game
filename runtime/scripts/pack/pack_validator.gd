class_name PackValidator
extends RefCounted
## Semantic validation of a merged pack. Mirrors packs/schema/content-pack.schema.json
## and adds cross-reference checks plus ero-game hard constraints:
##   - every pc / companion / npc is an adult (age >= 18)
##   - the PC is human, or tiefling-bloodline with fully human appearance
##   - intimate nodes are consensual, involve only adult characters, and apply numeric effects

const SUPPORTED_SCHEMA_MAJOR_MINOR := "0.1"
const KINDS := ["pc", "companion", "npc", "monster"]
const PC_ANCESTRIES := ["human", "tiefling_bloodline"]
const NODE_TYPES := ["dialogue", "check", "moral", "combat", "intimate", "rest", "end"]
const EFFECT_KINDS := ["stat", "ability", "modifier", "remove_modifier", "condition", "heal", "damage",
	"flag", "relationship", "item", "gold", "xp", "recruit", "dismiss", "rest", "journal",
	"alignment", "reputation", "exclusive", "if"]
const NUMERIC_EFFECTS := ["stat", "ability", "modifier", "relationship", "heal", "damage", "xp", "gold", "alignment", "reputation"]
const REQ_KINDS := ["flag", "not_flag", "stat", "relationship", "item", "gold", "in_party", "not_in_party", "seen", "any", "not",
	"alignment", "reputation", "exclusive_open", "exclusive_is"]
const DURATIONS := ["permanent", "long_rest", "short_rest", "encounter", "scene"]
const ROLES := ["", "tank", "damage", "control", "support"]


static func validate(manifest: Dictionary, m: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	for k in ["schema_version", "id", "version", "title", "entry"]:
		if not manifest.has(k):
			errors.append("manifest: missing '%s'" % k)
	var sv := str(manifest.get("schema_version", ""))
	if sv != "" and not sv.begins_with(SUPPORTED_SCHEMA_MAJOR_MINOR):
		errors.append("manifest: unsupported schema_version %s (runtime supports %s.x)" % [sv, SUPPORTED_SCHEMA_MAJOR_MINOR])
	if not manifest.get("adult_only", false):
		errors.append("manifest: adult_only must be true")

	var ids := {}
	for k in PackLoader.COLLECTIONS:
		ids[k] = {}
		for o in m.get(k, []):
			if typeof(o) != TYPE_DICTIONARY or not o.has("id"):
				errors.append("%s: entry without id" % k)
				continue
			if ids[k].has(o.id):
				errors.append("%s: duplicate id '%s'" % [k, o.id])
			ids[k][o.id] = o

	ids["_moral_tables"] = manifest.get("moral_tables", {})
	for tname in ids._moral_tables:
		_moral_table(ids._moral_tables[tname], "manifest.moral_tables.%s" % tname, errors)
	if manifest.has("moral_die") and Dice.parse(str(manifest.moral_die)).sides < 2:
		errors.append("manifest.moral_die: invalid die %s" % manifest.moral_die)
	var chars: Dictionary = ids.characters
	var has_pc := false
	for cid in chars:
		var c: Dictionary = chars[cid]
		var kind := str(c.get("kind", ""))
		var where := "characters.%s" % cid
		if not kind in KINDS:
			errors.append("%s: kind must be one of %s" % [where, KINDS])
		if kind != "monster":
			if not c.has("age") or int(c.age) < 18:
				errors.append("%s: all characters must be adults (age >= 18)" % where)
		if kind == "pc":
			has_pc = true
			if not str(c.get("ancestry", "")) in PC_ANCESTRIES:
				errors.append("%s: PC ancestry must be human or tiefling_bloodline" % where)
			if str(c.get("appearance", "")) != "human":
				errors.append("%s: PC appearance must be 'human'" % where)
		var ab: Dictionary = c.get("abilities", {})
		for a in Srd.ABILITIES:
			if not ab.has(a):
				errors.append("%s: missing ability %s" % [where, a])
			elif int(ab[a]) < 1 or int(ab[a]) > 30:
				errors.append("%s: ability %s out of range" % [where, a])
		if int(c.get("hp", 0)) <= 0:
			errors.append("%s: hp must be > 0" % where)
		for s in c.get("proficiencies", {}).get("skills", []):
			if not Srd.SKILLS.has(s):
				errors.append("%s: unknown skill %s" % [where, s])
		if c.has("faction") and kind != "monster" and not ids.factions.has(c.faction):
			errors.append("%s: unknown faction %s" % [where, c.faction])
		for ax in c.get("values", {}):
			if not ax in Morality.AXES:
				errors.append("%s: values axis %s unknown" % [where, ax])
		if not str(c.get("combat_role", "")) in ROLES:
			warnings.append("%s: unknown combat_role %s" % [where, c.combat_role])
		if kind == "companion" and not str(c.get("default_mode", "follow")) in Combat.MODES:
			errors.append("%s: default_mode must be follow/attack/defend" % where)
		var atk_ids: Array = []
		for atk in c.get("attacks", []):
			atk_ids.append(str(atk.get("id", "")))
			if not atk.has("damage"):
				errors.append("%s: attack %s missing damage" % [where, atk.get("id", "?")])
			var oh: Dictionary = atk.get("on_hit", {})
			if not oh.is_empty() and not str(oh.get("condition", "")) in Srd.CONDITIONS:
				errors.append("%s: attack %s on_hit condition %s unknown" % [where, atk.get("id", "?"), oh.get("condition", "")])
		for f in c.get("features", []):
			if str(f.get("id", "")) == "multiattack" or str(f.get("type", "")) == "multiattack":
				for aid in f.get("attacks", []):
					if not str(aid) in atk_ids:
						errors.append("%s: multiattack references unknown attack %s" % [where, aid])
		var ma_list = c.get("multiattack", null)
		if ma_list is Array:
			for aid in ma_list:
				if not str(aid) in atk_ids:
					errors.append("%s: multiattack references unknown attack %s" % [where, aid])
		var needs_slots := false
		for sid in c.get("spells", []):
			var sp := SpellBook.get_spell(str(sid))
			if sp.is_empty():
				errors.append("%s: unknown spell %s (see runtime/data/srd/spells.json)" % [where, sid])
			elif int(sp.level) > 0:
				needs_slots = true
		if needs_slots and c.get("spell_slots", {}).is_empty():
			warnings.append("%s: knows leveled spells but has no spell_slots" % where)
		for cond in c.get("condition_immunities", []):
			if not str(cond) in Srd.CONDITIONS:
				errors.append("%s: condition immunity %s unknown" % [where, cond])
	if not has_pc:
		errors.append("characters: pack needs at least one kind=pc")

	var nodes: Dictionary = ids.nodes
	var start_pc := str(manifest.get("start", {}).get("pc", ""))
	if start_pc != "" and not chars.has(start_pc):
		errors.append("manifest.start.pc: unknown character %s" % start_pc)
	for cid in manifest.get("start", {}).get("party", []):
		if not chars.has(cid) or chars[cid].get("kind") != "companion":
			errors.append("manifest.start.party: %s is not a companion" % cid)
	var entry_ch := str(manifest.get("entry", {}).get("chapter", ""))
	if entry_ch != "" and not ids.chapters.has(entry_ch):
		errors.append("manifest.entry.chapter: unknown chapter %s" % entry_ch)

	for chid in ids.chapters:
		var ch: Dictionary = ids.chapters[chid]
		var where := "chapters.%s" % chid
		if ch.has("entry_node") and not nodes.has(ch.entry_node):
			errors.append("%s: entry_node %s missing" % [where, ch.entry_node])
		var map: Dictionary = ch.get("map", {})
		for h in map.get("hotspots", []):
			if not h.has("id") or not h.has("node"):
				errors.append("%s: hotspot needs id and node" % where)
				continue
			if not nodes.has(h.node):
				errors.append("%s.hotspot.%s: node %s missing" % [where, h.id, h.node])
			if h.get("rect", []).size() != 4:
				errors.append("%s.hotspot.%s: rect must be [x,y,w,h]" % [where, h.id])
			_reqs(h.get("requires", []), "%s.hotspot.%s" % [where, h.id], ids, errors)

	for nid in nodes:
		var n: Dictionary = nodes[nid]
		var where := "nodes.%s" % nid
		var t := str(n.get("type", "dialogue"))
		if not t in NODE_TYPES:
			errors.append("%s: unknown type %s" % [where, t])
		if n.has("speaker") and not chars.has(n.speaker):
			warnings.append("%s: speaker %s is not a pack character" % [where, n.speaker])
		_effects(n.get("effects", []), where, ids, errors)
		_next(n.get("next", ""), where, nodes, errors)
		for ch in n.get("choices", []):
			_choice(ch, where, ids, errors)
		match t:
			"check":
				_check(n.get("check", {}), where, errors)
				_moral_cfg(n.get("check", {}).get("moral", {}), where, ids, errors)
				_outcome(n.get("on_success", {}), where + ".on_success", ids, errors)
				_outcome(n.get("on_failure", {}), where + ".on_failure", ids, errors)
			"combat":
				if not ids.encounters.has(n.get("encounter", "")):
					errors.append("%s: encounter %s missing" % [where, n.get("encounter", "")])
				_outcome(n.get("on_victory", {}), where + ".on_victory", ids, errors)
				_outcome(n.get("on_defeat", {}), where + ".on_defeat", ids, errors)
			"intimate":
				_intimate(n, where, ids, errors, warnings)
			"moral":
				if n.get("moral_branches", {}).is_empty():
					errors.append("%s: moral nodes need moral_branches" % where)
				_moral_cfg(n.get("moral", {}), where, ids, errors)
				_branches(n.get("moral_branches", {}), where, ids, errors)
			"rest":
				if not str(n.get("rest", "long")) in ["short", "long"]:
					errors.append("%s: rest must be short or long" % where)
		if t != "end" and t != "combat" and t != "check" and t != "moral" and not n.has("next") and n.get("choices", []).is_empty():
			warnings.append("%s: dead end (no next/choices) — returns to map" % where)

	for eid in ids.encounters:
		var e: Dictionary = ids.encounters[eid]
		for mon in e.get("monsters", []):
			if not chars.has(mon.get("ref", "")):
				errors.append("encounters.%s: monster %s missing" % [eid, mon.get("ref", "")])
		_effects(e.get("rewards", []), "encounters.%s.rewards" % eid, ids, errors)
		var st: Dictionary = e.get("staged", {})
		if not st.is_empty():
			var ew := "encounters.%s.staged" % eid
			_roster(st.get("monsters", []), st.get("surrender", {}), ew, chars, nodes, errors)
			for v in st.get("variants", []):
				var vw := "%s.variants.%s" % [ew, v.get("id", "?")]
				if str(v.get("id", "")) == "":
					errors.append("%s: variant needs an id" % vw)
				_reqs(v.get("requires", []), vw + ".requires", ids, errors)
				_roster(v.get("monsters", st.get("monsters", [])), v.get("surrender", st.get("surrender", {})), vw, chars, nodes, errors)

	return {"errors": errors, "warnings": warnings}


## Art references that no declared slot (or subject/type default) can satisfy. Warnings only:
## the runtime falls back to placeholders, and art often lands after the text.
static func art_warnings(m: Dictionary, art: ArtResolver) -> Array[String]:
	var out: Array[String] = []
	if not art.has_manifest():
		return out
	var refs: Array = []
	for c in m.get("characters", []):
		if c.get("kind", "") == "monster":
			continue
		var a: Dictionary = c.get("art", {})
		for t in a:
			refs.append(["characters.%s.art.%s" % [c.id, t], str(a[t])])
	for ch in m.get("chapters", []):
		var bg := str(ch.get("map", {}).get("background", ""))
		if bg != "":
			refs.append(["chapters.%s.map.background" % ch.id, bg])
	for n in m.get("nodes", []):
		for k in ["portrait", "background"]:
			if str(n.get(k, "")) != "":
				refs.append(["nodes.%s.%s" % [n.id, k], str(n[k])])
	for r in refs:
		var id := ArtResolver.parse_id(r[1])
		if id.is_empty() or not id.type in ArtResolver.TYPES:
			out.append("%s: '%s' is not a slot id (<subject>.<type>[.<variant>])" % r)
			continue
		var declared := art.slots.values().any(func(s): return str(s.get("subject", "")) == id.subject and str(s.get("type", "")) == id.type)
		if not art.slots.has(r[1]) and not declared:
			out.append("%s: art slot %s not declared in art_slots.json" % r)
	return out


static func _next(nx, where: String, nodes: Dictionary, errors: Array[String]) -> void:
	if str(nx) != "" and not nodes.has(str(nx)):
		errors.append("%s: next %s missing" % [where, nx])


static func _moral_table(t, where: String, errors: Array[String]) -> void:
	if typeof(t) != TYPE_ARRAY or t.is_empty():
		errors.append("%s: moral table must be a non-empty array of bands" % where)
		return
	for band in t:
		if not str(band.get("branch", "")) in MoralDie.BRANCHES:
			errors.append("%s: band branch must be one of %s" % [where, MoralDie.BRANCHES])
		if band.has("min") and band.has("max") and int(band.min) > int(band.max):
			errors.append("%s: band min > max" % where)


static func _moral_cfg(cfg: Dictionary, where: String, ids: Dictionary, errors: Array[String]) -> void:
	if cfg.is_empty():
		return
	if cfg.has("axis") and not str(cfg.axis) in Morality.AXES:
		errors.append("%s: moral axis %s unknown" % [where, cfg.axis])
	if cfg.has("die") and Dice.parse(str(cfg.die)).sides < 2:
		errors.append("%s: moral die %s invalid" % [where, cfg.die])
	var t = cfg.get("table", "default")
	if typeof(t) == TYPE_ARRAY:
		_moral_table(t, where + ".table", errors)
	elif str(t) != "default" and not ids.get("_moral_tables", {}).has(str(t)):
		errors.append("%s: unknown moral table %s" % [where, t])


static func _branches(b: Dictionary, where: String, ids: Dictionary, errors: Array[String]) -> void:
	for k in b:
		if not str(k) in MoralDie.BRANCHES:
			errors.append("%s: moral branch %s must be heroic/grey/evil" % [where, k])
			continue
		_outcome(b[k], "%s.%s" % [where, k], ids, errors)


static func _check(c: Dictionary, where: String, errors: Array[String]) -> void:
	if c.is_empty():
		errors.append("%s: check missing" % where)
		return
	var skill := str(c.get("skill", ""))
	var ability := str(c.get("ability", ""))
	if skill != "" and not Srd.SKILLS.has(skill):
		errors.append("%s: unknown skill %s" % [where, skill])
	if ability != "" and not ability in Srd.ABILITIES:
		errors.append("%s: unknown ability %s" % [where, ability])
	if skill == "" and ability == "":
		errors.append("%s: check needs ability or skill" % where)
	if not c.has("dc"):
		errors.append("%s: check needs dc" % where)
	if c.has("save") and not str(c.save) in Srd.ABILITIES:
		errors.append("%s: unknown save %s" % [where, c.save])


static func _choice(ch: Dictionary, where: String, ids: Dictionary, errors: Array[String]) -> void:
	var w := "%s.choice.%s" % [where, ch.get("id", ch.get("text", "?"))]
	if ch.has("exclusive") and not ch.has("id"):
		errors.append("%s: exclusive choices need an id" % w)
	if ch.has("check") and ch.check.has("target") and not ids.characters.has(ch.check.target):
		errors.append("%s: check target %s unknown" % [w, ch.check.target])
	if not ch.has("text"):
		errors.append("%s: choice needs text" % w)
	_reqs(ch.get("requires", []), w, ids, errors)
	_effects(ch.get("effects", []), w, ids, errors)
	_next(ch.get("next", ""), w, ids.nodes, errors)
	if ch.has("moral"):
		_moral_cfg(ch.moral, w, ids, errors)
	if ch.has("moral_branches"):
		_branches(ch.moral_branches, w, ids, errors)
	if ch.has("check"):
		_check(ch.check, w, errors)
		_moral_cfg(ch.check.get("moral", {}), w, ids, errors)
		_outcome(ch.get("on_success", {}), w + ".on_success", ids, errors)
		_outcome(ch.get("on_failure", {}), w + ".on_failure", ids, errors)


static func _outcome(o: Dictionary, where: String, ids: Dictionary, errors: Array[String]) -> void:
	_effects(o.get("effects", []), where, ids, errors)
	if o.has("moral_branches"):
		_branches(o.moral_branches, where, ids, errors)
	_next(o.get("next", ""), where, ids.nodes, errors)


static func _effects(list: Array, where: String, ids: Dictionary, errors: Array[String]) -> void:
	for e in list:
		var k := str(e.get("kind", ""))
		if not k in EFFECT_KINDS:
			errors.append("%s: unknown effect kind %s" % [where, k])
			continue
		match k:
			"stat":
				if not str(e.get("stat", "")) in Effects.STATS:
					errors.append("%s: unknown stat %s" % [where, e.get("stat", "")])
			"ability":
				if not str(e.get("ability", "")) in Srd.ABILITIES:
					errors.append("%s: unknown ability %s" % [where, e.get("ability", "")])
			"modifier":
				var mm: Dictionary = e.get("modifier", e)
				if not mm.has("key"):
					errors.append("%s: modifier needs key" % where)
				if mm.has("duration") and not str(mm.duration) in DURATIONS:
					errors.append("%s: bad modifier duration %s" % [where, mm.duration])
			"item":
				if not ids.items.has(e.get("item", "")):
					errors.append("%s: unknown item %s" % [where, e.get("item", "")])
			"recruit", "dismiss":
				var cc: Dictionary = ids.characters.get(e.get("companion", ""), {})
				if cc.get("kind", "") != "companion":
					errors.append("%s: %s is not a companion" % [where, e.get("companion", "")])
			"relationship":
				if not ids.characters.has(e.get("npc", "")):
					errors.append("%s: unknown npc %s" % [where, e.get("npc", "")])
			"alignment":
				if not str(e.get("axis", "")) in Morality.AXES:
					errors.append("%s: unknown alignment axis %s" % [where, e.get("axis", "")])
			"reputation":
				if not ids.factions.has(e.get("faction", "")):
					errors.append("%s: unknown faction %s" % [where, e.get("faction", "")])
			"if":
				_reqs(e.get("requires", []), where + ".if", ids, errors)
				_effects(e.get("then", []), where + ".then", ids, errors)
				_effects(e.get("else", []), where + ".else", ids, errors)
			"exclusive":
				if str(e.get("group", "")) == "":
					errors.append("%s: exclusive effect needs group" % where)
			"condition":
				if not str(e.get("condition", "")) in Srd.CONDITIONS:
					errors.append("%s: unknown condition %s" % [where, e.get("condition", "")])


static func _reqs(list: Array, where: String, ids: Dictionary, errors: Array[String]) -> void:
	for r in list:
		var k := str(r.get("kind", ""))
		if not k in REQ_KINDS:
			errors.append("%s: unknown requirement kind %s" % [where, k])
		if k == "alignment" and not str(r.get("axis", "")) in Morality.AXES:
			errors.append("%s: unknown alignment axis %s" % [where, r.get("axis", "")])
		if k == "reputation" and not ids.factions.has(r.get("faction", "")):
			errors.append("%s: unknown faction %s" % [where, r.get("faction", "")])
		if k in ["exclusive_open", "exclusive_is"] and str(r.get("group", "")) == "":
			errors.append("%s: %s needs group" % [where, k])
		if k == "any":
			_reqs(r.get("of", []), where, ids, errors)
		elif k == "not":
			_reqs([r.get("of", {})], where, ids, errors)


static func _outcome_numeric(o: Dictionary) -> bool:
	if _has_numeric(o.get("effects", [])):
		return true
	for k in o.get("moral_branches", {}):
		if _has_numeric(o.moral_branches[k].get("effects", [])):
			return true
	return false


static func _has_numeric(list: Array) -> bool:
	for e in list:
		if str(e.get("kind", "")) in NUMERIC_EFFECTS:
			return true
		if str(e.get("kind", "")) == "if" and (_has_numeric(e.get("then", [])) or _has_numeric(e.get("else", []))):
			return true
	return false


static func _intimate(n: Dictionary, where: String, ids: Dictionary, errors: Array[String], warnings: Array[String]) -> void:
	if not n.get("consent", false):
		errors.append("%s: intimate nodes must declare consent: true" % where)
	var parts: Array = n.get("participants", [])
	if parts.size() < 2:
		errors.append("%s: intimate nodes need >= 2 participants" % where)
	for p in parts:
		if p == "pc":
			continue
		var c: Dictionary = ids.characters.get(p, {})
		if c.is_empty():
			errors.append("%s: unknown participant %s" % [where, p])
		elif c.get("kind", "") == "monster" or int(c.get("age", 0)) < 18:
			errors.append("%s: participant %s must be an adult character" % [where, p])
	if n.get("tags", []).is_empty():
		errors.append("%s: intimate nodes need play-style tags" % where)
	var choices: Array = n.get("choices", [])
	if choices.is_empty():
		errors.append("%s: intimate nodes need choices" % where)
	_intimate_paths(n, choices, where, ids, errors, warnings)
	var numeric := _has_numeric(n.get("afterglow", []))
	for ch in choices:
		if _outcome_numeric(ch) or _outcome_numeric(ch.get("on_success", {})) or _outcome_numeric(ch.get("on_failure", {})) or int(ch.get("stamina_cost", 0)) != 0:
			numeric = true
	if not numeric:
		errors.append("%s: intimate nodes must apply numeric effects (charm/stamina/modifiers...)" % where)
	_effects(n.get("afterglow", []), where + ".afterglow", ids, errors)


const INTIMATE_ROLES := ["accept", "refuse", "alternate"]


## Intimate beats must offer real choice: an accept path, an always-available refuse
## path that never routes into another intimate node, and ideally a non-sexual alternate.
static func _intimate_paths(n: Dictionary, choices: Array, where: String, ids: Dictionary, errors: Array[String], warnings: Array[String]) -> void:
	if choices.size() < 2:
		errors.append("%s: intimate nodes need more than one path (accept / refuse / alternate)" % where)
	var roles := {}
	for i in choices.size():
		var ch: Dictionary = choices[i]
		var cw := "%s.choices[%d]" % [where, i]
		var role := str(ch.get("role", ""))
		if not role in INTIMATE_ROLES:
			errors.append("%s: intimate choices need role accept / refuse / alternate" % cw)
			continue
		roles[role] = true
		if role != "refuse":
			continue
		if not ch.get("requires", []).is_empty():
			errors.append("%s: refuse must always be available (no requires)" % cw)
		if ch.has("check") or ch.has("moral") or ch.has("moral_branches"):
			errors.append("%s: refuse must not depend on a roll" % cw)
		if int(ch.get("stamina_cost", 0)) > 0:
			errors.append("%s: refuse must not cost stamina" % cw)
		var bad := _refusal_reaches_intimate(str(ch.get("next", "")), ids.nodes)
		if bad != "":
			errors.append("%s: refusal must not lead into intimate node %s" % [cw, bad])
	for r in ["accept", "refuse"]:
		if not roles.has(r):
			errors.append("%s: intimate nodes need a %s choice" % [where, r])
	if not roles.has("alternate"):
		warnings.append("%s: intimate node has no alternate (non-sexual) choice" % where)


## Follows a refusal's `next` through forced single-path nodes; returns the first
## intimate node id reached, or "".
static func _refusal_reaches_intimate(start: String, nodes: Dictionary) -> String:
	var cur := start
	var seen := {}
	while cur != "" and not seen.has(cur) and nodes.has(cur):
		seen[cur] = true
		var nd: Dictionary = nodes[cur]
		if str(nd.get("type", "")) == "intimate":
			return cur
		var chs: Array = nd.get("choices", [])
		if chs.size() > 1 or str(nd.get("type", "")) in ["check", "moral", "combat"]:
			return ""
		cur = str(chs[0].get("next", "")) if chs.size() == 1 else str(nd.get("next", ""))
	return ""


static func _roster(monsters: Array, surrender: Dictionary, where: String, chars: Dictionary, nodes: Dictionary, errors: Array[String]) -> void:
	var refs := {}
	var at_start := 0
	for mon in monsters:
		var ref := str(mon.get("ref", ""))
		refs[ref] = true
		if not chars.has(ref):
			errors.append("%s: monster %s missing" % [where, ref])
		if int(mon.get("arrives_round", 1)) < 1:
			errors.append("%s: arrives_round must be >= 1" % where)
		if int(mon.get("arrives_round", 1)) <= 1:
			at_start += 1
	if not monsters.is_empty() and at_start == 0:
		errors.append("%s: at least one monster must be present in round 1" % where)
	if not surrender.is_empty():
		if not refs.has(str(surrender.get("ref", ""))):
			errors.append("%s: surrender ref %s is not in the roster" % [where, surrender.get("ref", "")])
		var f := float(surrender.get("hp_fraction", 0.0))
		if f <= 0.0 or f > 1.0:
			errors.append("%s: surrender hp_fraction must be in (0, 1]" % where)
		var nx := str(surrender.get("next", ""))
		if nx != "" and not nodes.has(nx):
			errors.append("%s: surrender next %s missing" % [where, nx])
