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
const NODE_TYPES := ["dialogue", "check", "moral", "combat", "intimate", "rest", "end", "switch", "shop"]
const CMP_OPS := [">=", ">", "<=", "<", "==", "!="]
const EFFECT_KINDS := ["stat", "ability", "modifier", "remove_modifier", "condition", "heal", "damage",
	"flag", "relationship", "item", "gold", "xp", "recruit", "dismiss", "rest", "journal",
	"alignment", "reputation", "exclusive", "if", "injury", "learn_skill", "reward", "loot"]
const NUMERIC_EFFECTS := ["stat", "ability", "modifier", "relationship", "heal", "damage", "xp", "gold", "alignment", "reputation", "reward"]
const REQ_KINDS := ["flag", "not_flag", "stat", "relationship", "item", "gold", "in_party", "not_in_party", "seen", "any", "not",
	"alignment", "reputation", "exclusive_open", "exclusive_is", "class", "track", "learned_skill"]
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
	var pack_combat := str(manifest.get("combat", Combat.PROFILE_FULL))
	if manifest.has("combat") and not pack_combat in Combat.PROFILES:
		errors.append("manifest: combat must be \"lite\" or \"full\"")
	var flow := str(manifest.get("flow", "hub"))
	if not flow in ["adv", "hub"]:
		errors.append("manifest.flow: must be adv or hub (got %s)" % flow)
	var campaign = manifest.get("campaign", {})
	if typeof(campaign) == TYPE_DICTIONARY and not campaign.is_empty():
		if str(campaign.get("id", "")) == "":
			errors.append("manifest.campaign: id is required")
		if str(campaign.get("title", "")).strip_edges() == "":
			errors.append("manifest.campaign: title is required")
		if campaign.has("role") and not str(campaign.role) in ["main", "demo"]:
			errors.append("manifest.campaign.role: must be main or demo")
	elif manifest.has("campaign"):
		errors.append("manifest.campaign: must be an object")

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

	_build_info(manifest.get("build", null), errors)
	ids["_moral_tables"] = manifest.get("moral_tables", {})
	for tname in ids._moral_tables:
		_moral_table(ids._moral_tables[tname], "manifest.moral_tables.%s" % tname, errors)
	if manifest.has("moral_die") and Dice.parse(str(manifest.moral_die)).sides < 2:
		errors.append("manifest.moral_die: invalid die %s" % manifest.moral_die)
	_classes(m.get("classes", []), ids, errors)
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
		if kind == "companion" and str(c.get("sex", "female")) == "male":
			errors.append("%s: party companions must be beautiful girls (sex female)" % where)
		if c.has("devotion_floor") and (kind != "companion" or int(c.devotion_floor) < 1):
			errors.append("%s: devotion_floor is for companions only and must be >= 1" % where)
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
		_character_classes(c, where, ids, errors, warnings)
		for cond in c.get("condition_immunities", []):
			if not str(cond) in Srd.CONDITIONS:
				errors.append("%s: condition immunity %s unknown" % [where, cond])
		for i in c.get("storybook", []).size():
			var st: Dictionary = c.storybook[i]
			if str(st.get("text", st.get("pov", ""))).strip_edges() == "":
				errors.append("%s.storybook[%d]: intro needs text" % [where, i])
			var stage := str(st.get("stage", ""))
			if stage != "" and not stage in ["meet", "party", "climax", "wrap"]:
				errors.append("%s.storybook[%d]: stage must be meet/party/climax/wrap" % [where, i])
			_reqs(st.get("requires", []) if st.get("requires", []) is Array else [], "%s.storybook[%d]" % [where, i], ids, errors)
	if not has_pc:
		errors.append("characters: pack needs at least one kind=pc")

	var nodes: Dictionary = ids.nodes
	var start_pc := str(manifest.get("start", {}).get("pc", ""))
	if start_pc != "" and not chars.has(start_pc):
		errors.append("manifest.start.pc: unknown character %s" % start_pc)
	var start_eq: Dictionary = manifest.get("start", {}).get("equipment", {})
	for cid in start_eq:
		for slot in start_eq[cid]:
			var def: Dictionary = ids.items.get(str(start_eq[cid][slot]), {})
			if not slot in Gear.SLOTS or not slot in Gear.slots_for(def):
				errors.append("manifest.start.equipment.%s.%s: %s does not fit that slot" % [cid, slot, start_eq[cid][slot]])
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
		if str(ch.get("wrap_node", "")) != "":
			var wn := str(ch.wrap_node)
			if not nodes.has(wn):
				errors.append("%s: wrap_node %s missing" % [where, wn])
			elif str(nodes[wn].get("type", "")) != "end":
				errors.append("%s: wrap_node %s must be a type=end node" % [where, wn])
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
		_journal(ch.get("journal", {}), where + ".journal", ids, errors)

	for nid in nodes:
		var n: Dictionary = nodes[nid]
		var where := "nodes.%s" % nid
		var t := str(n.get("type", "dialogue"))
		if not t in NODE_TYPES:
			errors.append("%s: unknown type %s" % [where, t])
		if n.get("rest_gate", false) and t in ["check", "moral", "combat", "end", "switch"]:
			errors.append("%s: rest_gate is for dialogue/rest/intimate pauses, not %s" % [where, t])
		if n.has("speaker") and not chars.has(n.speaker):
			warnings.append("%s: speaker %s is not a pack character" % [where, n.speaker])
		_effects(n.get("effects", []), where, ids, errors)
		_next(n.get("next", ""), where, nodes, errors)
		for ch in n.get("choices", []):
			_choice(ch, where, ids, errors)
		match t:
			"check":
				_check(n.get("check", {}), where, ids, errors)
				_moral_cfg(n.get("check", {}).get("moral", {}), where, ids, errors)
				_outcome(n.get("on_success", {}), where + ".on_success", ids, errors)
				_outcome(n.get("on_failure", {}), where + ".on_failure", ids, errors)
				for k in ["on_crit_success", "on_crit_failure"]:
					if n.has(k):
						_outcome(n[k], "%s.%s" % [where, k], ids, errors)
			"switch":
				var cases = n.get("cases", [])
				if typeof(cases) != TYPE_ARRAY or cases.is_empty():
					errors.append("%s: switch nodes need a non-empty cases list" % where)
				else:
					for i in cases.size():
						var cw := "%s.cases[%d]" % [where, i]
						if typeof(cases[i]) != TYPE_DICTIONARY or not cases[i].has("next"):
							errors.append("%s: case needs next (\"\" returns to the chapter hub)" % cw)
							continue
						_reqs(cases[i].get("requires", []), cw, ids, errors)
						_next(cases[i].next, cw, nodes, errors)
				if not n.get("choices", []).is_empty():
					errors.append("%s: switch nodes pick their branch automatically; remove choices" % where)
			"combat":
				if not ids.encounters.has(n.get("encounter", "")):
					errors.append("%s: encounter %s missing" % [where, n.get("encounter", "")])
				_outcome(n.get("on_victory", {}), where + ".on_victory", ids, errors)
				_outcome(n.get("on_defeat", {}), where + ".on_defeat", ids, errors)
				if n.has("on_yield"):
					_outcome(n.on_yield, where + ".on_yield", ids, errors)
				if not n.has("on_defeat"):
					warnings.append("%s: combat node has no on_defeat; losing only injures the party and returns to the chapter hub" % where)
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
			"shop":
				if not ids.shops.has(n.get("shop", "")):
					errors.append("%s: shop %s missing" % [where, n.get("shop", "")])
			"end":
				_wrap(n.get("wrap", {}), where, errors)
		if not t in ["end", "combat", "check", "moral", "switch"] and not n.has("next") and n.get("choices", []).is_empty():
			if flow == "adv":
				errors.append("%s: ADV pack cannot return to a hub (set next until type=end)" % where)
			else:
				warnings.append("%s: dead end (no next/choices) — returns to chapter hub" % where)

	for eid in ids.encounters:
		var e: Dictionary = ids.encounters[eid]
		for mon in e.get("monsters", []):
			if not chars.has(mon.get("ref", "")):
				errors.append("encounters.%s: monster %s missing" % [eid, mon.get("ref", "")])
		if e.has("combat") and not str(e.combat) in Combat.PROFILES:
			errors.append("encounters.%s: combat must be \"lite\" or \"full\"" % eid)
		var enc_combat := Combat.resolve_profile(pack_combat, e)
		if enc_combat == Combat.PROFILE_LITE:
			_lite_encounter(e, eid, warnings)
		_effects(e.get("rewards", []), "encounters.%s.rewards" % eid, ids, errors)
		if e.has("loot"):
			_loot(e.loot, "encounters.%s.loot" % eid, ids, errors)
		var st: Dictionary = e.get("staged", {})
		var base_roster: Array = st.get("monsters", e.get("monsters", []))
		_battlefield(e.get("boss", {}), e.get("terrain", []), base_roster, st.get("surrender", {}), "encounters.%s" % eid, chars, errors)
		if not st.is_empty():
			var ew := "encounters.%s.staged" % eid
			_roster(st.get("monsters", []), st.get("surrender", {}), ew, chars, nodes, errors)
			for v in st.get("variants", []):
				var vw := "%s.variants.%s" % [ew, v.get("id", "?")]
				if str(v.get("id", "")) == "":
					errors.append("%s: variant needs an id" % vw)
				_reqs(v.get("requires", []), vw + ".requires", ids, errors)
				_roster(v.get("monsters", st.get("monsters", [])), v.get("surrender", st.get("surrender", {})), vw, chars, nodes, errors)
				if v.has("boss") or v.has("terrain"):
					_battlefield(v.get("boss", e.get("boss", {})), v.get("terrain", e.get("terrain", [])), v.get("monsters", base_roster), v.get("surrender", st.get("surrender", {})), vw, chars, errors)

	_shops(ids, errors)
	for chid in ids.chapters:
		_intermission(ids.chapters[chid], "chapters.%s" % chid, ids, errors, warnings)
	if not ids.nodes.is_empty() and not _has_major_reward(m):
		warnings.append("pack: no major reward (effect kind reward, tier major); each chapter needs at least one hard, high-payout node")
	return {"errors": errors, "warnings": warnings}


static func _shops(ids: Dictionary, errors: Array[String]) -> void:
	for sid in ids.shops:
		var s: Dictionary = ids.shops[sid]
		var where := "shops.%s" % sid
		if str(s.get("name", "")) == "":
			errors.append("%s: needs a name" % where)
		if s.has("keeper") and not ids.characters.has(s.keeper):
			errors.append("%s: keeper %s is not a pack character" % [where, s.keeper])
		if s.has("faction") and not ids.factions.has(s.faction):
			errors.append("%s: unknown faction %s" % [where, s.faction])
		if not str(s.get("prefers", "")) in ["", "good", "evil"]:
			errors.append("%s: prefers must be good or evil" % where)
		if float(s.get("markup", 1.0)) <= 0 or float(s.get("sell_rate", Shop.DEFAULT_SELL_RATE)) < 0:
			errors.append("%s: markup must be > 0 and sell_rate >= 0" % where)
		var seen := {}
		for e in s.get("stock", []):
			var iid := str(e.get("item", ""))
			if not ids.items.has(iid):
				errors.append("%s: stock item %s missing" % [where, iid])
			if seen.has(iid):
				errors.append("%s: stock lists %s twice" % [where, iid])
			seen[iid] = true
			if int(e.get("count", -1)) < -1 or int(e.get("count", -1)) == 0:
				errors.append("%s: stock %s count must be >= 1 (omit for unlimited)" % [where, iid])
			_reqs(e.get("requires", []), "%s.stock.%s" % [where, iid], ids, errors)
	for sid in ids.shops:
		var st = ids.shops[sid].get("tier", 1)
		if not (st is float or st is int) or int(st) < 1 or int(st) > Gear.MAX_TIER:
			errors.append("shops.%s: tier must be 1..%d" % [sid, Gear.MAX_TIER])
	for iid in ids.items:
		var it: Dictionary = ids.items[iid]
		_reqs(it.get("requires", []), "items.%s" % iid, ids, errors)
		_reqs(it.get("equip_requires", []), "items.%s.equip_requires" % iid, ids, errors)
		_gear_item(it, "items.%s" % iid, ids, errors)


static func _gear_item(it: Dictionary, where: String, ids: Dictionary, errors: Array[String]) -> void:
	if it.has("slot") and not str(it.slot) in Gear.SLOT_KINDS:
		errors.append("%s: slot must be one of %s" % [where, ", ".join(Gear.SLOT_KINDS)])
	if it.has("tier") and (int(it.tier) < 1 or int(it.tier) > Gear.MAX_TIER):
		errors.append("%s: tier must be 1..%d" % [where, Gear.MAX_TIER])
	if it.has("mods") and not it.has("slot"):
		errors.append("%s: mods only apply to equipment (needs slot)" % where)
	for m in it.get("mods", []):
		if str(m.get("key", "")) == "" or not (m.has("value") or str(m.get("mode", "")) in ["adv", "dis"]):
			errors.append("%s: mods need key plus value or mode adv/dis" % where)
	if not str(it.get("aligned", "")) in ["", "good", "evil"]:
		errors.append("%s: aligned must be good or evil" % where)
	if it.get("two_handed", false) and str(it.get("slot", "")) != "weapon":
		errors.append("%s: only weapons can be two_handed" % where)
	_effects(it.get("on_equip", []), where + ".on_equip", ids, errors)


static func _loot(l: Dictionary, where: String, ids: Dictionary, errors: Array[String]) -> void:
	if l.has("tier") and (int(l.tier) < 1 or int(l.tier) > Gear.MAX_TIER):
		errors.append("%s: loot tier must be 1..%d" % [where, Gear.MAX_TIER])
	if l.has("slot") and not str(l.slot) in Gear.SLOT_KINDS:
		errors.append("%s: loot slot must be one of %s" % [where, ", ".join(Gear.SLOT_KINDS)])
	for e in l.get("items", []):
		if not ids.items.has(str(e.get("item", ""))):
			errors.append("%s: loot item %s unknown" % [where, e.get("item", "")])
	if not l.has("tier") and l.get("items", []).is_empty():
		errors.append("%s: loot needs a tier or items" % where)


## True when any effect anywhere in the pack is a reward with tier "major".
static func _has_major_reward(m: Dictionary) -> bool:
	return JSON.stringify(m.get("nodes", [])).contains("\"tier\":\"major\"") or JSON.stringify(m.get("encounters", [])).contains("\"tier\":\"major\"")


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
		if not art.declares(r[1]):
			out.append("%s: art slot %s not declared in art_slots.json" % r)
	for sid in art.slots:
		var s: Dictionary = art.slots[sid]
		if str(s.get("status", "needed")) == "selected" and str(s.get("label", "")) == "":
			out.append("art_slots.json: %s is selected but has no zh-CN label" % sid)
	return out


## Slot types each audio hook may point at.
const AUDIO_HOOK_TYPES := {"title": ["scene_bgm"], "map": ["scene_bgm"], "node": ["scene_bgm", "combat_bgm"],
	"background": ["scene_bgm"], "combat": ["combat_bgm"], "intimate": ["intimate_ambience"], "ui": ["ui_sfx"]}


static func audio_warnings(m: Dictionary, audio: AudioResolver) -> Array[String]:
	var out: Array[String] = []
	if audio.manifest.is_empty():
		return out
	var ids := {}
	for k in ["nodes", "encounters", "chapters"]:
		ids[k] = {}
		for x in m.get(k, []):
			ids[k][str(x.get("id", ""))] = x
	for h in audio.hooks:
		var on := str(h.get("on", ""))
		var sid := str(h.get("slot", ""))
		var where := "audio_slots.json: %s hook -> %s" % [on, sid]
		if not audio.declares(sid):
			out.append("%s: slot not declared" % where)
		elif not str(AudioResolver.parse_id(sid).get("type", "")) in AUDIO_HOOK_TYPES.get(on, []):
			out.append("%s: %s hooks take %s slots" % [where, on, AUDIO_HOOK_TYPES.get(on, [])])
		for nid in h.get("nodes", []):
			if not ids.nodes.has(str(nid)):
				out.append("%s: node %s missing" % [where, nid])
		if h.has("encounter") and not ids.encounters.has(str(h.encounter)):
			out.append("%s: encounter %s missing" % [where, h.encounter])
		if h.has("chapter") and not ids.chapters.has(str(h.chapter)):
			out.append("%s: chapter %s missing" % [where, h.chapter])
		if h.has("prefix") and not ids.nodes.keys().any(func(n): return str(n).begins_with(str(h.prefix))):
			out.append("%s: no node id starts with %s" % [where, h.prefix])
	for sid in audio.slots:
		if str(audio.slots[sid].get("label", "")) == "":
			out.append("audio_slots.json: %s has no zh-CN label" % sid)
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
	if cfg.has("alignment_bias") and typeof(cfg.alignment_bias) != TYPE_BOOL:
		errors.append("%s: moral alignment_bias must be true/false" % where)
	var shifts = cfg.get("shifts", [])
	if typeof(shifts) != TYPE_ARRAY:
		errors.append("%s: moral shifts must be a list" % where)
		return
	for i in shifts.size():
		var sw := "%s.moral.shifts[%d]" % [where, i]
		if typeof(shifts[i]) != TYPE_DICTIONARY or typeof(shifts[i].get("shift")) not in [TYPE_INT, TYPE_FLOAT]:
			errors.append("%s: shift needs an integer shift" % sw)
			continue
		_reqs(shifts[i].get("requires", []), sw, ids, errors)


static func _branches(b: Dictionary, where: String, ids: Dictionary, errors: Array[String]) -> void:
	for k in b:
		if not str(k) in MoralDie.BRANCHES:
			errors.append("%s: moral branch %s must be heroic/grey/evil" % [where, k])
			continue
		_outcome(b[k], "%s.%s" % [where, k], ids, errors)


static func _check(c: Dictionary, where: String, ids: Dictionary, errors: Array[String]) -> void:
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
	if c.has("contest"):
		var ct = c.contest
		if typeof(ct) != TYPE_DICTIONARY:
			errors.append("%s: contest must be an object {opponent, skill|ability}" % where)
		else:
			if not ids.characters.has(str(ct.get("opponent", ""))):
				errors.append("%s: contest opponent %s unknown" % [where, ct.get("opponent", "")])
			var cs := str(ct.get("skill", ""))
			var ca := str(ct.get("ability", ""))
			if cs == "" and ca == "":
				errors.append("%s: contest needs the opponent's skill or ability" % where)
			if cs != "" and not Srd.SKILLS.has(cs):
				errors.append("%s: contest: unknown skill %s" % [where, cs])
			if ca != "" and not ca in Srd.ABILITIES:
				errors.append("%s: contest: unknown ability %s" % [where, ca])
		for k in ["save", "group", "passive"]:
			if c.get(k, false):
				errors.append("%s: contest checks can't also be %s" % [where, k])
	for k in ["advantage_if", "disadvantage_if"]:
		if c.has(k):
			if typeof(c[k]) != TYPE_ARRAY:
				errors.append("%s: %s must be a requirement list" % [where, k])
			else:
				_reqs(c[k], "%s.%s" % [where, k], ids, errors)
	if c.has("stat_bonus"):
		if typeof(c.stat_bonus) != TYPE_ARRAY:
			errors.append("%s: stat_bonus must be a list of stats" % where)
		else:
			for st in c.stat_bonus:
				if not (str(st) in Effects.STATS or str(st) in Srd.ABILITIES):
					errors.append("%s: stat_bonus: unknown stat %s" % [where, st])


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
	if ch.has("price") and (typeof(ch.price) not in [TYPE_INT, TYPE_FLOAT] or int(ch.price) < 0):
		errors.append("%s: price must be a number >= 0" % w)
	for d in ch.get("discounts", []):
		if not ch.has("price"):
			errors.append("%s: discounts need a price" % w)
		_reqs(d.get("requires", []), w + ".discount", ids, errors)
	_next(ch.get("next", ""), w, ids.nodes, errors)
	if ch.has("moral"):
		_moral_cfg(ch.moral, w, ids, errors)
	if ch.has("moral_branches"):
		_branches(ch.moral_branches, w, ids, errors)
	if ch.has("check"):
		_check(ch.check, w, ids, errors)
		_moral_cfg(ch.check.get("moral", {}), w, ids, errors)
		_outcome(ch.get("on_success", {}), w + ".on_success", ids, errors)
		_outcome(ch.get("on_failure", {}), w + ".on_failure", ids, errors)
	for k in ["on_crit_success", "on_crit_failure"]:
		if ch.has(k):
			if not ch.has("check"):
				errors.append("%s: %s needs a check" % [w, k])
			_outcome(ch[k], "%s.%s" % [w, k], ids, errors)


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
			"reward":
				for iid in e.get("items", {}):
					if not ids.items.has(iid):
						errors.append("%s: reward item %s unknown" % [where, iid])
				if int(e.get("gold", 0)) < 0 or int(e.get("xp", 0)) < 0:
					errors.append("%s: reward gold and xp must be >= 0" % where)
				if not str(e.get("tier", "normal")) in ["normal", "major"]:
					errors.append("%s: reward tier must be normal or major" % where)
				if e.has("loot"):
					_loot(e.loot, where + ".loot", ids, errors)
			"loot":
				_loot(e, where, ids, errors)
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
			"gold", "xp":
				for b in e.get("bonuses", []):
					_reqs(b.get("requires", []), where + ".bonus", ids, errors)
			"learn_skill":
				if not ids._skills.has(str(e.get("skill", ""))):
					errors.append("%s: unknown class skill %s" % [where, e.get("skill", "")])
			"if":
				_reqs(e.get("requires", []), where + ".if", ids, errors)
				_effects(e.get("then", []), where + ".then", ids, errors)
				_effects(e.get("else", []), where + ".else", ids, errors)
			"flag":
				if str(e.get("flag", "")) == "":
					errors.append("%s: flag effect needs flag" % where)
				if e.has("add") and typeof(e.add) not in [TYPE_INT, TYPE_FLOAT]:
					errors.append("%s: flag add must be a number" % where)
				if e.has("add") and e.has("value"):
					errors.append("%s: flag effect takes value or add, not both" % where)
			"exclusive":
				if str(e.get("group", "")) == "":
					errors.append("%s: exclusive effect needs group" % where)
			"condition":
				if not str(e.get("condition", "")) in Srd.CONDITIONS:
					errors.append("%s: unknown condition %s" % [where, e.get("condition", "")])


static func _journal(j: Dictionary, where: String, ids: Dictionary, errors: Array[String]) -> void:
	var seen := {}
	for q in j.get("quests", []):
		var qw := "%s.quest.%s" % [where, q.get("id", "?")]
		if str(q.get("id", "")) == "" or str(q.get("title", "")) == "":
			errors.append("%s: quest needs id and title" % where)
		elif seen.has(q.id):
			errors.append("%s: duplicate quest id" % qw)
		seen[q.get("id", "")] = true
		for key in ["show_if", "done_if", "failed_if"]:
			_reqs(q.get(key, []), "%s.%s" % [qw, key], ids, errors)
		for i in q.get("steps", []).size():
			var st: Dictionary = q.steps[i]
			if str(st.get("text", "")) == "":
				errors.append("%s.steps[%d]: step needs text" % [qw, i])
			_reqs(st.get("show_if", []), "%s.steps[%d].show_if" % [qw, i], ids, errors)
			_reqs(st.get("done_if", []), "%s.steps[%d].done_if" % [qw, i], ids, errors)
	var bonds: Dictionary = j.get("bonds", {})
	for cid in bonds:
		if not ids.characters.has(cid):
			errors.append("%s.bonds: unknown character %s" % [where, cid])
		for i in bonds[cid].size():
			var b: Dictionary = bonds[cid][i]
			if str(b.get("line", "")) == "":
				errors.append("%s.bonds.%s[%d]: bond needs a line" % [where, cid, i])
			_reqs(b.get("requires", []), "%s.bonds.%s[%d]" % [where, cid, i], ids, errors)
	for e in j.get("endings", []):
		if str(e.get("value", "")) == "" or str(e.get("title", "")) == "":
			errors.append("%s.endings: ending needs value and title" % where)
	var portraits: Dictionary = j.get("portraits", {})
	for cid in portraits:
		if not ids.characters.has(cid):
			errors.append("%s.portraits: unknown character %s" % [where, cid])
		for i in portraits[cid].size():
			var st: Dictionary = portraits[cid][i]
			if str(st.get("pov", st.get("text", ""))).strip_edges() == "":
				errors.append("%s.portraits.%s[%d]: stage needs pov" % [where, cid, i])
			_reqs(st.get("requires", []) if st.get("requires", []) is Array else [], "%s.portraits.%s[%d]" % [where, cid, i], ids, errors)


static func _reqs(list: Array, where: String, ids: Dictionary, errors: Array[String]) -> void:
	for r in list:
		var k := str(r.get("kind", ""))
		if not k in REQ_KINDS:
			errors.append("%s: unknown requirement kind %s" % [where, k])
		if k == "alignment" and not str(r.get("axis", "")) in Morality.AXES:
			errors.append("%s: unknown alignment axis %s" % [where, r.get("axis", "")])
		if k == "reputation" and not ids.factions.has(r.get("faction", "")):
			errors.append("%s: unknown faction %s" % [where, r.get("faction", "")])
		if k == "flag" and r.has("op"):
			if not str(r.op) in CMP_OPS:
				errors.append("%s: flag op %s must be one of %s" % [where, r.op, CMP_OPS])
			if typeof(r.get("value")) not in [TYPE_INT, TYPE_FLOAT]:
				errors.append("%s: numeric flag compare needs a number value" % where)
		if k == "seen" and not ids.nodes.has(str(r.get("node", ""))):
			errors.append("%s: seen node %s missing" % [where, r.get("node", "")])
		if k in ["exclusive_open", "exclusive_is"] and str(r.get("group", "")) == "":
			errors.append("%s: %s needs group" % [where, k])
		if k == "class" and not ids._classes.has(str(r.get("class", ""))) and not Zh.CLASS.has(str(r.get("class", ""))):
			errors.append("%s: unknown class %s" % [where, r.get("class", "")])
		if k == "track" and not str(r.get("track", "")) in ClassSystem.TRACKS:
			errors.append("%s: track must be one of %s" % [where, ClassSystem.TRACKS])
		if k == "learned_skill" and not ids._skills.has(str(r.get("skill", ""))):
			errors.append("%s: unknown class skill %s" % [where, r.get("skill", "")])
		if k == "any":
			_reqs(r.get("of", []), where, ids, errors)
		elif k == "not":
			_reqs([r.get("of", {})], where, ids, errors)


static func _classes(list: Array, ids: Dictionary, errors: Array[String]) -> void:
	for c in list:
		if typeof(c) != TYPE_DICTIONARY:
			continue
		var where := "classes.%s" % c.get("id", "?")
		if str(c.get("name", "")) == "":
			errors.append("%s: missing name" % where)
		for t in c.get("allowed_tracks", []):
			if not str(t) in ClassSystem.TRACKS:
				errors.append("%s: allowed track %s must be one of %s" % [where, t, ClassSystem.TRACKS])
		for s in c.get("skills", []):
			var sw := "%s.skills.%s" % [where, s.get("id", "?")]
			if str(s.get("id", "")) == "" or str(s.get("name", "")) == "":
				errors.append("%s: skill needs id and name" % sw)
			if not str(s.get("track", "common")) in ClassSystem.SKILL_TRACKS:
				errors.append("%s: track must be one of %s" % [sw, ClassSystem.SKILL_TRACKS])
			if int(s.get("level", 1)) < 1 or int(s.get("level", 1)) > 20:
				errors.append("%s: level must be 1..20" % sw)
			var g: Dictionary = s.get("grants", {})
			for sp in g.get("spells", []):
				if SpellBook.get_spell(str(sp)).is_empty():
					errors.append("%s: unknown spell %s" % [sw, sp])
			for sk in g.get("skill_profs", []) + g.get("expertise", []):
				if not Srd.SKILLS.has(str(sk)):
					errors.append("%s: unknown skill %s" % [sw, sk])
			for md in g.get("modifiers", []):
				if not md.has("key"):
					errors.append("%s: modifier needs key" % sw)
			if g.has("hp_per_level") and int(g.hp_per_level) < 1:
				errors.append("%s: hp_per_level must be >= 1" % sw)
		for why in ClassSystem.pick_set_problems(c):
			errors.append("%s: %s" % [where, why])
	var catalog := ClassSystem.merge_catalog(list)
	ids["_classes"] = catalog
	ids["_skills"] = ClassSystem.skill_index(catalog)


static func _character_classes(c: Dictionary, where: String, ids: Dictionary, errors: Array[String], warnings: Array[String]) -> void:
	var total := 0
	for k in c.get("class_levels", {}):
		var lv := int(c.class_levels[k])
		total += lv
		if lv < 0:
			errors.append("%s: class level for %s must be >= 0" % [where, k])
		if not ids._classes.has(str(k)):
			warnings.append("%s: class %s has no skill tree in the catalog" % [where, k])
	if total > 20:
		errors.append("%s: class levels add up to more than 20" % where)
	for sid in c.get("learned_skills", []):
		if not ids._skills.has(str(sid)):
			errors.append("%s: unknown learned skill %s" % [where, sid])
	if c.has("alignment_track") and not str(c.alignment_track) in ClassSystem.TRACK_MODES:
		errors.append("%s: alignment_track must be one of %s" % [where, ClassSystem.TRACK_MODES])
	for flag in c.get("track_flags", {}):
		if not str(c.track_flags[flag]) in ClassSystem.TRACKS:
			errors.append("%s: track_flags.%s must be one of %s" % [where, flag, ClassSystem.TRACKS])
	var cur := str(c.get("current_class", ""))
	if cur != "" and not ids._classes.has(cur):
		errors.append("%s: current_class %s is not in the class catalog" % [where, cur])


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
## path that never routes into another intimate node, and a non-sexual alternate.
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
		errors.append("%s: intimate nodes need an alternate (non-sexual) choice" % where)


## Follows a refusal's `next` through forced single-path nodes and every branch of
## switch nodes (the player has no say there); returns the first intimate node id
## reached, or "".
static func _refusal_reaches_intimate(start: String, nodes: Dictionary) -> String:
	var todo: Array = [start]
	var seen := {}
	while not todo.is_empty():
		var cur := str(todo.pop_back())
		if cur == "" or seen.has(cur) or not nodes.has(cur):
			continue
		seen[cur] = true
		var nd: Dictionary = nodes[cur]
		var t := str(nd.get("type", ""))
		if t == "intimate":
			return cur
		if t == "switch":
			todo.append(str(nd.get("next", "")))
			for cs in nd.get("cases", []):
				todo.append(str(cs.get("next", "")))
			continue
		var chs: Array = nd.get("choices", [])
		if chs.size() > 1 or t in ["check", "moral", "combat"]:
			continue
		todo.append(str(chs[0].get("next", "")) if chs.size() == 1 else str(nd.get("next", "")))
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


const TERRAIN_KINDS := ["fire", "deep_water", "cover"]
const PHASE_EFFECTS := ["modifier", "heal", "summon", "hazard", "legendary", "cleanse"]
const ABILITIES := ["str", "dex", "con", "int", "wis", "cha"]


## Lite (暗红王座) fights are short story beats: 1–3 enemies, no legendary/lair/terrain
## micro. Reinforcement waves are a warning unless the script already names them.
static func _lite_encounter(e: Dictionary, eid: String, warnings: Array[String]) -> void:
	var roster: Array = e.get("staged", {}).get("monsters", e.get("monsters", []))
	var n := 0
	var named_waves := false
	for mon in roster:
		n += int(mon.get("count", 1))
		if int(mon.get("arrives_round", 1)) > 1:
			named_waves = true
	if n > Combat.LITE_ENEMY_CAP:
		warnings.append("encounters.%s: lite fights should have 1–3 enemies (got %d)" % [eid, n])
	if named_waves:
		warnings.append("encounters.%s: lite combat keeps reinforcement waves only when the script names them" % eid)
	if not e.get("boss", {}).is_empty() or not e.get("terrain", []).is_empty():
		warnings.append("encounters.%s: lite combat ignores legendary, lair, boss phases and terrain tiles" % eid)


## Encounter `boss` and `terrain` blocks: refs resolve, every phase has a zh bark, phase HP
## thresholds sit above the surrender line, and actions name a real attack or a valid effect.
static func _battlefield(boss: Dictionary, terrain: Array, monsters: Array, surrender: Dictionary, where: String, chars: Dictionary, errors: Array[String]) -> void:
	var tids := {}
	for t in terrain:
		var tw := "%s.terrain.%s" % [where, t.get("id", "?")]
		var tid := str(t.get("id", ""))
		if tid == "" or tids.has(tid):
			errors.append("%s: terrain needs a unique id" % tw)
		tids[tid] = true
		if not str(t.get("kind", "")) in TERRAIN_KINDS:
			errors.append("%s: terrain kind must be one of %s" % [tw, ", ".join(TERRAIN_KINDS)])
		if str(t.get("name", "")) == "":
			errors.append("%s: terrain needs a name" % tw)
		if t.has("grade") and not str(t.grade) in ["half", "three_quarters"]:
			errors.append("%s: cover grade must be half or three_quarters" % tw)
		if t.has("side") and not str(t.side) in ["party", "hostile", "both"]:
			errors.append("%s: cover side must be party, hostile or both" % tw)
		if t.has("save") and not str(t.save) in ABILITIES:
			errors.append("%s: save must be an ability" % tw)
	if boss.is_empty():
		return
	var bw := where + ".boss"
	var ref := str(boss.get("ref", ""))
	if not monsters.any(func(m): return str(m.get("ref", "")) == ref):
		errors.append("%s: boss ref %s is not in the roster" % [bw, ref])
	var attacks := {}
	for atk in chars.get(ref, {}).get("attacks", []):
		attacks[str(atk.get("id", ""))] = true
	var floor_f := float(surrender.get("hp_fraction", 0.0)) if str(surrender.get("ref", "")) == ref else 0.0
	for ph in boss.get("phases", []):
		var pw := "%s.phases.%s" % [bw, ph.get("id", "?")]
		if str(ph.get("bark", "")) == "":
			errors.append("%s: every phase needs a bark" % pw)
		if ph.has("at_hp_fraction") == ph.has("at_round"):
			errors.append("%s: set exactly one of at_hp_fraction or at_round" % pw)
		var f := float(ph.get("at_hp_fraction", 1.0))
		if ph.has("at_hp_fraction") and (f <= floor_f or f >= 1.0):
			errors.append("%s: at_hp_fraction must be below 1 and above the surrender hp_fraction %.2f" % [pw, floor_f])
		for fx in ph.get("effects", []):
			var k := str(fx.get("kind", ""))
			if not k in PHASE_EFFECTS:
				errors.append("%s: effect kind %s unknown" % [pw, k])
			elif k == "summon" and not chars.has(str(fx.get("ref", ""))):
				errors.append("%s: summon ref %s missing" % [pw, fx.get("ref", "")])
			elif k == "hazard" and not tids.has(str(fx.get("hazard", ""))):
				errors.append("%s: hazard %s is not in terrain" % [pw, fx.get("hazard", "")])
			elif k == "modifier" and str(fx.get("key", "")) == "":
				errors.append("%s: modifier effect needs a key" % pw)
	for group in ["legendary", "lair"]:
		for act in boss.get(group, {}).get("actions", []):
			var aw := "%s.%s.%s" % [bw, group, act.get("id", "?")]
			if str(act.get("name", "")) == "":
				errors.append("%s: action needs a name" % aw)
			if act.has("attack"):
				if not attacks.has(str(act.attack)):
					errors.append("%s: attack %s is not in %s's stat block" % [aw, act.attack, ref])
			elif act.has("save"):
				if not str(act.save) in ABILITIES:
					errors.append("%s: save must be an ability" % aw)
			elif not str(act.get("kind", "")) in ["heal", "withdraw"] and not act.has("hazard"):
				errors.append("%s: action needs attack, save, kind (heal/withdraw) or hazard" % aw)
			if act.has("hazard") and not tids.has(str(act.hazard)):
				errors.append("%s: hazard %s is not in terrain" % [aw, act.hazard])


## Chapter-end wrap: recap what happened, close beats or mark them continuing, then hand off.
## Required on type=end. chapters[].wrap_node names the wrap beat's end node.
static func _wrap(w, where: String, errors: Array[String]) -> void:
	if typeof(w) != TYPE_DICTIONARY or w.is_empty():
		errors.append("%s: end nodes need a wrap (recap, closed/continuing beats, handoff)" % where)
		return
	if str(w.get("recap", "")).strip_edges() == "":
		errors.append("%s.wrap.recap is empty" % where)
	if str(w.get("handoff", "")).strip_edges() == "":
		errors.append("%s.wrap.handoff is empty" % where)
	var closed: Array = w.get("closed", [])
	var cont: Array = w.get("continuing", [])
	if closed.is_empty() and cont.is_empty():
		errors.append("%s.wrap needs at least one closed or continuing beat" % where)
	for b in closed:
		_wrap_beat(b, where + ".wrap.closed", true, errors)
	for b in cont:
		_wrap_beat(b, where + ".wrap.continuing", false, errors)


static func _wrap_beat(b, where: String, need_status: bool, errors: Array[String]) -> void:
	if typeof(b) != TYPE_DICTIONARY:
		errors.append("%s: beat must be an object" % where)
		return
	if str(b.get("id", "")) == "":
		errors.append("%s: beat needs id" % where)
	if str(b.get("summary", "")).strip_edges() == "":
		errors.append("%s: beat needs summary" % where)
	if need_status and not str(b.get("status", "")) in ["resolved", "failed", "abandoned"]:
		errors.append("%s: wrap.closed needs status (resolved | failed | abandoned)" % where)


## Optional Studio provenance (manifest.build). The runtime ignores it but rejects a
## malformed block so a broken exporter is caught at load time.
static func _build_info(b, errors: Array[String]) -> void:
	if b == null:
		return
	if typeof(b) != TYPE_DICTIONARY:
		errors.append("manifest.build: must be an object")
		return
	for k in b:
		if not k in ["tool", "tool_version", "seed", "generators", "source_sha256"]:
			errors.append("manifest.build: unknown field %s" % k)
	if typeof(b.get("tool")) != TYPE_STRING or str(b.tool) == "":
		errors.append("manifest.build: tool must be a non-empty string")
	for k in ["tool_version", "seed"]:
		if b.has(k) and typeof(b[k]) != TYPE_STRING:
			errors.append("manifest.build: %s must be a string" % k)
	if b.has("generators"):
		if typeof(b.generators) != TYPE_DICTIONARY:
			errors.append("manifest.build: generators must be an object of name -> version")
		else:
			for g in b.generators:
				if typeof(b.generators[g]) != TYPE_STRING:
					errors.append("manifest.build: generators.%s must be a string" % g)
	if b.has("source_sha256"):
		var h := str(b.source_sha256)
		var re := RegEx.create_from_string("^[0-9a-f]{64}$")
		if typeof(b.source_sha256) != TYPE_STRING or re.search(h) == null:
			errors.append("manifest.build: source_sha256 must be 64 lowercase hex chars")


const IM_FORBIDDEN_EFFECTS := ["recruit", "dismiss", "reward", "loot", "gold", "xp", "alignment", "reputation", "exclusive", "injury", "learn_skill"]
const IM_FORBIDDEN_TYPES := ["combat", "end", "shop"]


static func _intermission(ch: Dictionary, where: String, ids: Dictionary, errors: Array[String], warnings: Array[String]) -> void:
	var im = ch.get("intermission", null)
	if im == null:
		return
	if typeof(im) != TYPE_DICTIONARY:
		errors.append("%s.intermission: must be an object" % where)
		return
	var home := str(im.get("home", "inn"))
	if home != "" and not home in Intermission.HOMES:
		errors.append("%s.intermission.home: must be inn/carriage/shadow/camp" % where)
	if str(im.get("shop", "")) != "" and not ids.shops.has(im.shop):
		errors.append("%s.intermission.shop: %s missing" % [where, im.shop])
	var combos := {}
	_im_entries(im.get("talks", []), where + ".talks", "companion", ids, errors)
	_im_entries(im.get("erotic", []), where + ".erotic", "partner", ids, errors)
	_im_entries(im.get("skits", []), where + ".skits", "", ids, errors)
	for row in im.get("erotic", []):
		if typeof(row) != TYPE_DICTIONARY:
			continue
		var key := Intermission.combo_key(row)
		if combos.has(key):
			errors.append("%s.erotic.%s: repeats partner/kinds/setting of %s (幕间情事 must not repeat inside a chapter)" % [where, row.get("id", "?"), combos[key]])
		else:
			combos[key] = str(row.get("id", "?"))
		for k in row.get("kinds", []):
			if not str(k) in Intermission.KINDS:
				errors.append("%s.erotic.%s: unknown kind %s" % [where, row.get("id", "?"), k])
	var roots: Array = Intermission.catalog_node_ids(ch)
	var sub := _im_subgraph(roots, ids.nodes)
	for nid in sub:
		var n: Dictionary = ids.nodes[nid]
		var nw := "nodes.%s" % nid
		var t := str(n.get("type", "dialogue"))
		if t in IM_FORBIDDEN_TYPES:
			errors.append("%s: 幕间 subgraph cannot be type %s" % [nw, t])
		_im_effects(n.get("effects", []), nw, errors)
		for chs in n.get("choices", []):
			_im_effects(chs.get("effects", []), nw, errors)
			for ok in ["on_success", "on_failure", "on_crit_success", "on_crit_failure"]:
				if chs.has(ok):
					_im_effects(chs[ok].get("effects", []), nw + "." + ok, errors)
		if t == "intimate":
			for p in n.get("participants", []):
				if p == "pc":
					continue
				var c: Dictionary = ids.characters.get(p, {})
				if not c.is_empty() and str(c.get("sex", "female")) == "male":
					errors.append("%s: 幕间 erotic participant %s must be female" % [nw, p])
	if roots.is_empty() and str(im.get("shop", "")) == "":
		warnings.append("%s.intermission: empty catalog (shell only)" % where)


static func _im_entries(rows, where: String, who_key: String, ids: Dictionary, errors: Array[String]) -> void:
	if typeof(rows) != TYPE_ARRAY:
		errors.append("%s: must be an array" % where)
		return
	var seen := {}
	for i in rows.size():
		var row = rows[i]
		var rw := "%s[%d]" % [where, i]
		if typeof(row) != TYPE_DICTIONARY:
			errors.append("%s: must be an object" % rw)
			continue
		var eid := str(row.get("id", ""))
		if eid == "":
			errors.append("%s: needs an id" % rw)
		elif seen.has(eid):
			errors.append("%s: duplicate id %s" % [rw, eid])
		else:
			seen[eid] = true
		var nid := str(row.get("node", ""))
		if nid == "" or not ids.nodes.has(nid):
			errors.append("%s: node %s missing" % [rw, nid if nid != "" else "(empty)"])
		if who_key != "":
			var who := str(row.get(who_key, row.get("companion", row.get("partner", ""))))
			if who == "" or not ids.characters.has(who):
				errors.append("%s: %s %s missing" % [rw, who_key, who if who != "" else "(empty)"])
			elif str(ids.characters[who].get("sex", "female")) == "male":
				errors.append("%s: %s %s must be female" % [rw, who_key, who])
		_reqs(row.get("requires", []), rw, ids, errors)


static func _im_subgraph(roots: Array, nodes: Dictionary) -> Dictionary:
	var seen := {}
	var todo: Array = roots.duplicate()
	while not todo.is_empty():
		var id := str(todo.pop_back())
		if id == "" or seen.has(id) or not nodes.has(id):
			continue
		seen[id] = true
		todo.append_array(_im_nexts(nodes[id]))
	return seen


static func _im_nexts(n: Dictionary) -> Array:
	var out: Array = []
	if str(n.get("next", "")) != "":
		out.append(str(n.next))
	for ch in n.get("choices", []):
		if str(ch.get("next", "")) != "":
			out.append(str(ch.next))
		for k in ["on_success", "on_failure", "on_crit_success", "on_crit_failure"]:
			if str(ch.get(k, {}).get("next", "")) != "":
				out.append(str(ch[k].next))
	for cs in n.get("cases", []):
		if str(cs.get("next", "")) != "":
			out.append(str(cs.next))
	return out


static func _im_effects(list: Array, where: String, errors: Array[String]) -> void:
	for e in list:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var k := str(e.get("kind", ""))
		if k in IM_FORBIDDEN_EFFECTS:
			errors.append("%s: 幕间 cannot apply %s (skipping 幕间 must not lock plot)" % [where, k])
		if k == "flag":
			var f := str(e.get("flag", ""))
			if f != "" and not f.begins_with("_im"):
				errors.append("%s: 幕间 flags must be _im* (got %s)" % [where, f])
		if k == "if":
			_im_effects(e.get("then", []), where, errors)
			_im_effects(e.get("else", []), where, errors)
