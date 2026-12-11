class_name Difficulty
extends RefCounted
## Difficulty presets (house rule, docs/runtime/settings.md). The preset id lives in
## GameState.difficulty and is saved with the run; Settings holds the default for new games.
##   hp    enemy hit points multiplier (applied when a fight starts, minimum 1)
##   dc    added to story check DCs (skill checks, saves, group and passive checks; not contests)
##   gold  multiplier on gold gained (losses and prices are unchanged)

const DEFAULT := "standard"
const IDS := ["story", "standard", "hard"]
const PRESETS := {
	"story": {"hp": 0.6, "dc": -3, "gold": 1.5},
	"standard": {"hp": 1.0, "dc": 0, "gold": 1.0},
	"hard": {"hp": 1.35, "dc": 2, "gold": 0.75},
}
const NAMES := {"story": "剧情", "standard": "标准", "hard": "困难"}
const BLURBS := {
	"story": "专注剧情：敌人生命值 ×0.6，剧情检定难度 −3，获得金币 ×1.5。",
	"standard": "按规则书原样：敌人生命值、检定难度与金币均不调整。",
	"hard": "更具挑战：敌人生命值 ×1.35，剧情检定难度 +2，获得金币 ×0.75。",
}


static func valid(id: String) -> String:
	return id if id in IDS else DEFAULT


static func preset(id: String) -> Dictionary:
	return PRESETS[valid(id)]


static func scaled_hp(hp: int, id: String) -> int:
	return maxi(1, roundi(hp * float(preset(id).hp)))


static func scale_roster(roster: Array, id: String) -> void:
	if valid(id) == DEFAULT:
		return
	for c in roster:
		c.max_hp = scaled_hp(c.max_hp, id)
		c.hp = mini(scaled_hp(c.hp, id), c.max_hp)


static func dc(base: int, id: String) -> int:
	return maxi(1, base + int(preset(id).dc))


static func gold(delta: int, id: String) -> int:
	return roundi(delta * float(preset(id).gold)) if delta > 0 else delta
