class_name CharacterBuilder
extends RefCounted
## New-game character creation: origin (human / hidden tiefling bloodline), class from the class
## catalog, 5e SRD point buy, name and portrait. `build()` turns the player's choices into an
## override for the pack's PC definition; GameState.apply_build() installs and saves it.
##
## Choices: {name, origin, extra_skill, class, abilities: {str..cha base scores}, portrait}.

const DATA_PATH := "res://data/creation.json"
const ABILITY_ORDER := ["str", "dex", "con", "int", "wis", "cha"]

static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		_data = JSON.parse_string(f.get_as_text()) if f != null else {}
	return _data


static func origins() -> Array:
	return data().get("origins", [])


static func origin(oid: String) -> Dictionary:
	for o in origins():
		if str(o.id) == oid:
			return o
	return {}


static func cost(score: int) -> int:
	return int(data().point_buy.costs.get(str(score), 999))


static func points_spent(base: Dictionary) -> int:
	var t := 0
	for a in ABILITY_ORDER:
		t += cost(int(base.get(a, 8)))
	return t


static func points_left(base: Dictionary) -> int:
	return int(data().point_buy.budget) - points_spent(base)


static func can_raise(base: Dictionary, a: String) -> bool:
	var s := int(base.get(a, 8))
	return s < int(data().point_buy.max) and cost(s + 1) - cost(s) <= points_left(base)


static func can_lower(base: Dictionary, a: String) -> bool:
	return int(base.get(a, 8)) > int(data().point_buy.min)


static func final_abilities(base: Dictionary, oid: String) -> Dictionary:
	var bonus: Dictionary = origin(oid).get("bonuses", {})
	var out := {}
	for a in ABILITY_ORDER:
		out[a] = int(base.get(a, 8)) + int(bonus.get(a, 0))
	return out


## Portrait slots the PC can pick: the pack's portrait for the PC plus its expression variants.
static func portrait_options(pack: ContentPack, pc_id: String) -> Array:
	var out: Array = []
	var paths := {}
	var base := str(pack.characters.get(pc_id, {}).get("art", {}).get("portrait", ArtResolver.slot_id(pc_id, "portrait")))
	for v in ["", "smile", "surprised"]:
		var sid := base if v == "" else ArtResolver.slot_id(ArtResolver.parse_id(base).get("subject", pc_id), "portrait", v)
		var path := str(pack.art_slot(sid).get("path", ""))
		if path != "" and not paths.has(path):
			paths[path] = true
			out.append(sid)
	if out.is_empty():
		out.append(base)
	return out


static func default_choices(pack: ContentPack, pc_id: String) -> Dictionary:
	var d: Dictionary = pack.characters.get(pc_id, {})
	var cid := str(d.get("class", "fighter"))
	if pack.class_def(cid).get("start", {}).is_empty():
		cid = "fighter"
	return {
		"name": str(d.get("name", "旅人")),
		"origin": "human",
		"extra_skill": str(data().get("extra_skill_options", ["insight"])[0]),
		"class": cid,
		"abilities": suggested(pack, cid),
		"portrait": portrait_options(pack, pc_id)[0],
	}


## The class's suggested spread (always exactly the 27-point standard array).
static func suggested(pack: ContentPack, cid: String) -> Dictionary:
	var s: Dictionary = pack.class_def(cid).get("start", {}).get("suggested", {})
	var out := {}
	for a in ABILITY_ORDER:
		out[a] = int(s.get(a, 8))
	return out


## Player-facing problems with the choices (empty when they can be built).
static func problems(pack: ContentPack, ch: Dictionary) -> Array:
	var out: Array = []
	var nm := str(ch.get("name", "")).strip_edges()
	if nm == "":
		out.append("请给角色起个名字")
	elif nm.length() > int(data().get("name_max", 12)):
		out.append("名字最多 %d 个字" % int(data().get("name_max", 12)))
	if origin(str(ch.get("origin", ""))).is_empty():
		out.append("请选择出身")
	if pack.class_def(str(ch.get("class", ""))).get("start", {}).is_empty():
		out.append("请选择职业")
	var base: Dictionary = ch.get("abilities", {})
	for a in ABILITY_ORDER:
		var s := int(base.get(a, 0))
		if s < int(data().point_buy.min) or s > int(data().point_buy.max):
			out.append("%s 必须在 %d～%d 之间" % [Zh.ability(a), int(data().point_buy.min), int(data().point_buy.max)])
	var left := points_left(base)
	if left < 0:
		out.append("购点超支 %d 点" % -left)
	elif left > 0:
		out.append("还有 %d 点没有分配" % left)
	return out


static func armor_class(start: Dictionary, abilities: Dictionary) -> int:
	var arm: Dictionary = start.get("armor", {})
	var dex := Srd.ability_mod(int(abilities.get("dex", 10)))
	return int(arm.get("base", 10)) + mini(dex, int(arm.get("dex_cap", 99))) + int(arm.get("shield", 0))


## Override for the pack PC's character dict. Pack fields not listed (bio, resources, bloodline
## metadata...) stay as the pack wrote them.
static func build(pack: ContentPack, pc_id: String, ch: Dictionary) -> Dictionary:
	var cid := str(ch["class"])
	var start: Dictionary = pack.class_def(cid).get("start", {})
	var o := origin(str(ch.origin))
	var ab := final_abilities(ch.abilities, str(ch.origin))
	var skills: Array = start.get("skills", []).duplicate()
	if o.get("extra_skill", false) and str(ch.get("extra_skill", "")) != "" and not (str(ch.extra_skill) in skills):
		skills.append(str(ch.extra_skill))
	var hd := int(start.get("hit_die", 8))
	var attacks: Array = []
	for i in start.get("attacks", []).size():
		var atk: Dictionary = start.attacks[i].duplicate(true)
		atk["id"] = "%s_%s_%d" % [pc_id, cid, i + 1]
		attacks.append(atk)
	return {
		"name": str(ch.name).strip_edges(),
		"ancestry": str(ch.origin),
		"appearance": "human",
		"class": cid,
		"level": 1,
		"class_levels": {cid: 1},
		"current_class": cid,
		"learned_skills": [],
		"abilities": ab,
		"proficiencies": {"skills": skills, "saves": start.get("saves", []).duplicate()},
		"ac": armor_class(start, ab),
		"hp": maxi(hd + Srd.ability_mod(int(ab.con)), 1),
		"hp_per_level": hd / 2 + 1,
		"attacks": attacks,
		"features": [],
		"resistances": o.get("resistances", []).duplicate(),
		"combat_role": str(start.get("role", "damage")),
		"art": {"portrait": str(ch.get("portrait", ""))} if str(ch.get("portrait", "")) != "" else {},
	}


## Start flags the choices set: the pack's bloodline flag follows the origin.
static func flags_for(pack: ContentPack, pc_id: String, ch: Dictionary) -> Dictionary:
	var bl: Dictionary = pack.characters.get(pc_id, {}).get("bloodline", {})
	if bl.is_empty():
		return {}
	return {str(bl.get("flag", "bloodline_" + str(bl.get("id", "")))): bool(origin(str(ch.origin)).get("bloodline", false))}


static func tendency_hint(pack: ContentPack, cid: String) -> String:
	var c := pack.class_def(cid)
	var parts: Array = []
	for t in ["good", "evil"]:
		var tr: Dictionary = c.get("tracks", {}).get(t, {})
		if not tr.is_empty():
			parts.append("%s「%s」：%s" % [Zh.track(t), tr.get("name", ""), tr.get("description", "")])
	var allowed: Array = c.get("allowed_tracks", ClassSystem.TRACKS)
	var closed: Array = []
	for t in ClassSystem.TRACKS:
		if not (t in allowed):
			closed.append(Zh.track(t))
	var s := "\n".join(parts)
	if not closed.is_empty():
		s += "\n%s不接纳%s倾向：走上那条路后不再获得新的%s技能（已学会的保留）。" % [c.get("name", cid), "、".join(closed), c.get("name", cid)]
	return s


## Level-1 skills the class teaches a neutral character (shown before confirming).
static func starting_skills(pack: ContentPack, cid: String) -> Array:
	var out: Array = []
	for s in pack.class_def(cid).get("skills", []):
		if int(s.get("level", 1)) <= 1 and str(s.get("track", "common")) == "common":
			out.append(s)
	return out
