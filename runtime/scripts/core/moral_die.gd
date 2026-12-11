class_name MoralDie
extends RefCounted
## Moral-modifier die (ero-game locked mechanic; house rule, not SRD).
##
## Rolled alongside the d20 of a check (or alone for pure temptation choices):
##   moral total = signed die + alignment axis mod + choice lean + "moral" modifiers + companion pull
## The total is looked up in a band table to pick a branch: "heroic", "grey" or "evil".
## The d20 still decides success/failure; the moral die decides *how* it plays out.
##
## Signed die: a dN mapped symmetrically around 0, e.g. d6 -> -2,-1,0,0,+1,+2.
## Alignment mod: axis value / 25, truncated (range -4..+4).
## Companion pull: each companion in the party with affinity >= 5 who holds `values` on the axis
## nudges the total by the sign of that value (cap +/-2) — your friends keep you honest, or not.

const BRANCHES := ["heroic", "grey", "evil"]
const DEFAULT_DIE := "1d6"
const ALIGN_DIVISOR := 25
const COMPANION_AFFINITY := 5
const COMPANION_CAP := 2
const DEFAULT_TABLE := [
	{"max": -3, "branch": "evil"},
	{"min": -2, "max": 2, "branch": "grey"},
	{"min": 3, "branch": "heroic"},
]


static func signed(roll_value: int, sides: int) -> int:
	return int((roll_value - (sides + 1) / 2.0))


static func die_sides(expr: String) -> int:
	var p := Dice.parse(expr)
	return maxi(int(p.sides), 2)


## Resolves the band table: inline array, named table from the pack manifest, or default.
static func table_for(pack: ContentPack, cfg: Dictionary) -> Array:
	var t = cfg.get("table", "default")
	if typeof(t) == TYPE_ARRAY:
		return t
	if pack != null:
		var named: Dictionary = pack.manifest.get("moral_tables", {})
		if named.has(str(t)):
			return named[str(t)]
	return DEFAULT_TABLE


static func pick_branch(table: Array, total: int) -> String:
	for band in table:
		var lo := int(band.get("min", -1000))
		var hi := int(band.get("max", 1000))
		if total >= lo and total <= hi:
			return str(band.branch)
	return "grey"


static func roll(state: GameState, cfg: Dictionary, dice: Dice, actor: Creature = null) -> Dictionary:
	var axis := str(cfg.get("axis", "good_evil"))
	var expr := str(cfg.get("die", state.pack.manifest.get("moral_die", DEFAULT_DIE)))
	var sides := die_sides(expr)
	var raw := dice.die(sides)
	var dv := signed(raw, sides)
	var parts: Array = [{"label": "Moral die (d%d=%d)" % [sides, raw], "value": dv}]
	var al := int(int(state.alignment.get(axis, 0)) / float(ALIGN_DIVISOR)) if cfg.get("alignment_bias", true) else 0
	if al != 0:
		parts.append({"label": "Alignment (%s)" % state.alignment_name(), "value": al})
	var lean := int(cfg.get("lean", 0))
	if lean != 0:
		parts.append({"label": str(cfg.get("lean_label", "Choice leaning")), "value": lean})
	for s in cfg.get("shifts", []):
		if int(s.get("shift", 0)) != 0 and Effects.check_all(state, s.get("requires", [])):
			parts.append({"label": str(s.get("label", "Circumstance")), "value": int(s.shift)})
	var who := actor if actor != null else state.pc()
	var mkeys := ["moral", "moral." + axis]
	var mods := who.modifier_total(mkeys)
	if mods != 0:
		for b in who.modifier_breakdown(mkeys):
			if b.has("value"):
				parts.append(b)
		who.modifier_total(mkeys, true)
	if cfg.get("companions", true):
		var pull := 0
		var names: Array = []
		for c in state.companions():
			var vals: Dictionary = state.pack.character(c.id).get("values", {})
			if not vals.has(axis) or int(state.relationships.get(c.id, 0)) < COMPANION_AFFINITY:
				continue
			var v := float(vals[axis])
			if v != 0.0:
				pull += 1 if v > 0 else -1
				names.append(c.name)
		pull = clampi(pull, -COMPANION_CAP, COMPANION_CAP)
		if pull != 0:
			parts.append({"label": "Companions (%s)" % ", ".join(names), "value": pull})
	var total := 0
	for p in parts:
		total += int(p.value)
	var table := table_for(state.pack, cfg)
	var branch := pick_branch(table, total)
	state.mark_rules(["house_moral_die"])
	return {"axis": axis, "die": raw, "sides": sides, "die_value": dv, "parts": parts, "total": total, "branch": branch}


static func describe(m: Dictionary) -> String:
	var bits: Array = []
	for p in m.parts:
		bits.append("%s %s" % [p.label, Srd.fmt_mod(int(p.value))])
	return "Moral: %s = %s -> %s" % [", ".join(bits), Srd.fmt_mod(int(m.total)), str(m.branch).to_upper()]
