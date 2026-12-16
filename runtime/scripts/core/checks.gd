class_name RulesChecks
extends RefCounted
## SRD 5.1 "Using Ability Scores": ability checks, skill checks, saving throws,
## contests, group checks and passive checks. Every result carries a breakdown
## and `rule_refs` so the UI can explain the roll and the wiki can highlight it.
##
## Scene / ADV rolls pass `opts.story`: they add STORY_FLOOR, treat a natural 1 as
## a critical failure and a natural 20 as a critical success. Combat still calls
## these without `story` (and attacks use Combat.resolve_attack), so d20 vs AC is
## unchanged. See house_story_checks.

const STORY_FLOOR := 10
const STORY_FLOOR_LABEL := "剧情加值"


## Story checks: nat 1 always fails, nat 20 always succeeds, else total vs DC.
static func story_succeeds(natural: int, total: int, dc: int) -> bool:
	if natural <= 1:
		return false
	if natural >= 20:
		return true
	return total >= dc


static func _has_story_floor(parts: Array) -> bool:
	for p in parts:
		if str(p.get("label", "")) == STORY_FLOOR_LABEL:
			return true
	return false


## Appends the story floor once. Returns the amount added (0 or STORY_FLOOR).
static func ensure_story_floor(parts: Array) -> int:
	if _has_story_floor(parts):
		return 0
	parts.append({"label": STORY_FLOOR_LABEL, "value": STORY_FLOOR})
	return STORY_FLOOR


static func check_keys(ability: String, skill: String) -> Array:
	var keys := ["check.all", "check." + ability]
	if skill != "":
		keys.append("skill." + skill)
	return keys


static func check_bonus(c: Creature, ability: String, skill: String = "") -> Dictionary:
	var parts: Array = []
	var total := c.ability_mod(ability)
	parts.append({"label": Srd.ABILITY_NAMES.get(ability, ability), "value": total})
	if skill != "":
		if skill in c.expertise:
			parts.append({"label": "专精", "value": c.prof_bonus() * 2})
			total += c.prof_bonus() * 2
		elif skill in c.skill_profs:
			parts.append({"label": "熟练", "value": c.prof_bonus()})
			total += c.prof_bonus()
	if ability == "cha" and c.charm_bonus() > 0:
		parts.append({"label": "魅惑", "value": c.charm_bonus()})
		total += c.charm_bonus()
	var keys := check_keys(ability, skill)
	for b in c.modifier_breakdown(keys):
		if b.has("value"):
			parts.append(b)
	total += c.modifier_total(keys)
	return {"total": total, "parts": parts}


static func _check_adv(c: Creature, ability: String, keys: Array, opts: Dictionary) -> Dictionary:
	var adv_src: Array = []
	var dis_src: Array = []
	if opts.get("advantage", false):
		adv_src.append(str(opts.get("advantage_source", "情境")))
	if opts.get("disadvantage", false):
		dis_src.append(str(opts.get("disadvantage_source", "情境")))
	if c.has_mode(keys, "adv"):
		adv_src.append("效果")
	if c.has_mode(keys, "dis"):
		dis_src.append("效果")
	if c.has_condition("poisoned"):
		dis_src.append("中毒")
	if c.has_condition("frightened"):
		dis_src.append("恐慌")
	if c.is_spent() and ability in ["str", "dex", "con"]:
		dis_src.append("精疲力竭（体力为 0）")
	return {
		"mode": Dice.combine_adv(not adv_src.is_empty(), not dis_src.is_empty()),
		"advantage_sources": adv_src, "disadvantage_sources": dis_src,
	}


## Ability (or skill) check. Natural 20/1 have no special effect on SRD checks.
## Story checks (`opts.story`) add STORY_FLOOR and use story_succeeds().
static func ability_check(c: Creature, ability: String, skill: String, dc, dice: Dice, opts: Dictionary = {}) -> Dictionary:
	if skill != "" and ability == "":
		ability = Srd.skill_ability(skill)
	var keys := check_keys(ability, skill)
	var bonus := check_bonus(c, ability, skill)
	var advinfo := _check_adv(c, ability, keys, opts)
	var r := dice.d20(advinfo.mode)
	var extra := int(opts.get("bonus", 0))
	for p in opts.get("bonus_parts", []):
		bonus.parts.append(p)
		extra += int(p.value)
	var story := bool(opts.get("story", false))
	if story:
		extra += ensure_story_floor(bonus.parts)
	var total: int = r.natural + bonus.total + extra
	c.modifier_total(keys, true)
	var dc_i := Srd.resolve_dc(dc)
	var refs := ["ability_checks", "advantage_disadvantage"] if advinfo.mode != Dice.Adv.NORMAL else ["ability_checks"]
	if skill != "":
		refs.append("skills")
		refs.append("proficiency_bonus")
	if story:
		refs.append("house_story_checks")
	var ok := story_succeeds(r.natural, total, dc_i) if story else total >= dc_i
	return {
		"type": "check", "actor": c.id, "ability": ability, "skill": skill,
		"natural": r.natural, "rolls": r.rolls, "adv": advinfo.mode,
		"advantage_sources": advinfo.advantage_sources, "disadvantage_sources": advinfo.disadvantage_sources,
		"bonus": bonus.total + extra, "parts": bonus.parts, "total": total,
		"dc": dc_i, "success": ok, "margin": total - dc_i, "story": story, "rule_refs": refs,
	}


static func save_bonus(c: Creature, ability: String) -> Dictionary:
	var parts: Array = [{"label": Srd.ABILITY_NAMES.get(ability, ability), "value": c.ability_mod(ability)}]
	var total := c.ability_mod(ability)
	if ability in c.save_profs:
		parts.append({"label": "熟练", "value": c.prof_bonus()})
		total += c.prof_bonus()
	var keys := ["save.all", "save." + ability]
	for b in c.modifier_breakdown(keys):
		if b.has("value"):
			parts.append(b)
	total += c.modifier_total(keys)
	return {"total": total, "parts": parts}


static func saving_throw(c: Creature, ability: String, dc, dice: Dice, opts: Dictionary = {}) -> Dictionary:
	var keys := ["save.all", "save." + ability]
	var adv_src: Array = []
	var dis_src: Array = []
	if opts.get("advantage", false):
		adv_src.append(str(opts.get("advantage_source", "情境")))
	if opts.get("disadvantage", false):
		dis_src.append(str(opts.get("disadvantage_source", "情境")))
	if c.has_mode(keys, "adv"):
		adv_src.append("效果")
	if c.has_mode(keys, "dis"):
		dis_src.append("效果")
	if c.has_condition("dodging") and ability == "dex":
		adv_src.append("闪避")
	if c.has_condition("restrained") and ability == "dex":
		dis_src.append("束缚")
	var mode := Dice.combine_adv(not adv_src.is_empty(), not dis_src.is_empty())
	var b := save_bonus(c, ability)
	var r := dice.d20(mode)
	c.modifier_total(keys, true)
	var total: int = r.natural + b.total
	var parts: Array = b.parts.duplicate()
	for md in c.modifier_dice(keys):
		var extra: int = dice.roll(str(md.die)).total
		total += extra
		parts.append({"label": "%s %s" % [md.label, md.die], "value": extra})
	var bonus_extra := 0
	for p in opts.get("bonus_parts", []):
		parts.append(p)
		bonus_extra += int(p.value)
	total += bonus_extra
	var story := bool(opts.get("story", false))
	if story:
		var floor_add := ensure_story_floor(parts)
		bonus_extra += floor_add
		total += floor_add
	var dc_i := Srd.resolve_dc(dc)
	# Paralyzed/stunned/unconscious/petrified creatures automatically fail STR and DEX saves.
	var auto_fail := false
	if ability in ["str", "dex"]:
		for cond in ["unconscious", "paralyzed", "stunned", "petrified"]:
			if c.has_condition(cond):
				auto_fail = true
	var ok := (story_succeeds(r.natural, total, dc_i) if story else total >= dc_i) and not auto_fail
	var refs: Array = ["saving_throws"]
	if story:
		refs.append("house_story_checks")
	return {
		"type": "save", "actor": c.id, "ability": ability, "natural": r.natural, "rolls": r.rolls,
		"adv": mode, "bonus": b.total + bonus_extra, "parts": parts, "advantage_sources": adv_src, "disadvantage_sources": dis_src, "total": total, "dc": dc_i,
		"success": ok, "auto_fail": auto_fail, "story": story,
		"rule_refs": refs,
	}


## Contest: higher total wins; ties keep the status quo (defender wins).
## Story contests (`a_opts.story`) give the actor the story floor; the defender rolls SRD.
## A story natural 20 always wins; a story natural 1 always loses.
static func contest(a: Creature, a_ability: String, a_skill: String, b: Creature, b_ability: String, b_skill: String, dice: Dice, a_opts: Dictionary = {}) -> Dictionary:
	var ra := ability_check(a, a_ability, a_skill, 0, dice, a_opts)
	var rb := ability_check(b, b_ability, b_skill, 0, dice)
	var wins: bool = ra.total > rb.total
	if bool(a_opts.get("story", false)):
		if int(ra.natural) <= 1:
			wins = false
		elif int(ra.natural) >= 20:
			wins = true
	var refs: Array = ["contests"]
	if bool(a_opts.get("story", false)):
		refs.append("house_story_checks")
	return {"type": "contest", "attacker": ra, "defender": rb, "attacker_wins": wins, "rule_refs": refs}


## Group check: succeeds if at least half the group succeeds.
static func group_check(members: Array, ability: String, skill: String, dc, dice: Dice, opts: Dictionary = {}) -> Dictionary:
	var results: Array = []
	var ok := 0
	for m in members:
		var r := ability_check(m, ability, skill, dc, dice, opts)
		results.append(r)
		if r.success:
			ok += 1
	var refs: Array = ["group_checks"]
	if bool(opts.get("story", false)):
		refs.append("house_story_checks")
	return {"type": "group", "results": results, "successes": ok, "success": ok * 2 >= members.size(), "rule_refs": refs}


static func passive_score(c: Creature, ability: String, skill: String = "", story: bool = false) -> int:
	var keys := check_keys(ability, skill)
	var v: int = 10 + check_bonus(c, ability, skill).total
	if story:
		v += STORY_FLOOR
	var has_adv := c.has_mode(keys, "adv")
	var has_dis := c.has_mode(keys, "dis") or c.has_condition("poisoned")
	var mode := Dice.combine_adv(has_adv, has_dis)
	if mode == Dice.Adv.ADVANTAGE:
		v += 5
	elif mode == Dice.Adv.DISADVANTAGE:
		v -= 5
	return v


static func describe(r: Dictionary) -> String:
	var what := Zh.check_name(str(r.get("ability", "")), str(r.get("skill", "")), r.get("type") == "save")
	var adv := ""
	if r.adv == Dice.Adv.ADVANTAGE:
		adv = " 优势%s" % str(r.rolls)
	elif r.adv == Dice.Adv.DISADVANTAGE:
		adv = " 劣势%s" % str(r.rolls)
	return "%s：d20=%d%s %s = %d 对难度 %d → %s" % [
		what, r.natural, adv, Srd.fmt_mod(r.bonus), r.total, r.dc, Zh.ok(r.success)]
