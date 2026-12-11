class_name Morality
extends RefCounted
## High-freedom morality (ero-game house rules; alignment names follow SRD 5.1).
##
## - Two alignment axes in [-100, 100]: good_evil (+good / -evil), law_chaos (+lawful / -chaotic).
## - Per-faction reputation in [-100, 100], factions declared by the pack.
## - Mutually exclusive branches: choices sharing an `exclusive` group; picking one closes the rest.
## - Social checks (CHA) against an NPC gain a bonus from the NPC's faction reputation and from how
##   the PC's alignment matches the NPC's declared `values`.

const AXES := ["good_evil", "law_chaos"]
const LIMIT := 100
const ALIGN_THRESHOLD := 25
const REP_PER_BONUS := 20
const REP_BONUS_CAP := 3
const VALUES_BONUS_CAP := 2

const REP_TIERS := [
	[-60, "Hated"], [-20, "Distrusted"], [20, "Neutral"], [60, "Trusted"], [101, "Revered"],
]


static func clamp_axis(v: int) -> int:
	return clampi(v, -LIMIT, LIMIT)


static func alignment_name(ge: int, lc: int) -> String:
	var law := "Lawful" if lc >= ALIGN_THRESHOLD else ("Chaotic" if lc <= -ALIGN_THRESHOLD else "Neutral")
	var good := "Good" if ge >= ALIGN_THRESHOLD else ("Evil" if ge <= -ALIGN_THRESHOLD else "Neutral")
	if law == "Neutral" and good == "Neutral":
		return "True Neutral"
	return "%s %s" % [law, good]


static func path_name(ge: int) -> String:
	if ge >= 50:
		return "heroic"
	if ge <= -50:
		return "villainous"
	if ge >= ALIGN_THRESHOLD:
		return "decent"
	if ge <= -ALIGN_THRESHOLD:
		return "ruthless"
	return "pragmatic"


static func rep_tier(rep: int) -> String:
	for t in REP_TIERS:
		if rep < int(t[0]):
			return str(t[1])
	return "Revered"


static func rep_bonus(rep: int) -> int:
	return clampi(int(rep / float(REP_PER_BONUS)), -REP_BONUS_CAP, REP_BONUS_CAP)


## `values` example: {"good_evil": 1} likes good PCs, {"good_evil": -1, "law_chaos": -1} likes evil chaos.
static func values_bonus(alignment: Dictionary, values: Dictionary) -> int:
	var total := 0.0
	for axis in values:
		total += float(alignment.get(axis, 0)) * float(values[axis]) / 50.0
	return clampi(int(total), -VALUES_BONUS_CAP, VALUES_BONUS_CAP)


## Returns [{label, value}] social bonus parts for a CHA check against `npc`.
static func social_parts(state: GameState, npc: Dictionary) -> Array:
	var out: Array = []
	if npc.is_empty():
		return out
	var fac := str(npc.get("faction", ""))
	if fac != "":
		var b := rep_bonus(int(state.reputation.get(fac, 0)))
		if b != 0:
			var fname := str(state.pack.faction(fac).get("name", fac))
			out.append({"label": "Reputation (%s)" % fname, "value": b})
	var vals: Dictionary = npc.get("values", {})
	if not vals.is_empty():
		var vb := values_bonus(state.alignment, vals)
		if vb != 0:
			out.append({"label": "%s's view of you" % npc.get("name", npc.id), "value": vb})
	return out
