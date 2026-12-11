class_name Dice
extends RefCounted
## Seeded dice roller. All rules code takes a Dice so tests and replays are deterministic.

enum Adv { NORMAL = 0, ADVANTAGE = 1, DISADVANTAGE = -1 }

var rng := RandomNumberGenerator.new()
## Optional queue of forced d20 results (tests / scripted beats). Consumed before RNG.
var forced_d20: Array[int] = []


func _init(seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()


func die(sides: int) -> int:
	if sides == 20 and not forced_d20.is_empty():
		return forced_d20.pop_front()
	return rng.randi_range(1, sides)


## Returns {"natural": int, "rolls": [a, b?], "adv": Adv}
func d20(adv: int = Adv.NORMAL) -> Dictionary:
	var a := die(20)
	if adv == Adv.NORMAL:
		return {"natural": a, "rolls": [a], "adv": adv}
	var b := die(20)
	var pick := maxi(a, b) if adv == Adv.ADVANTAGE else mini(a, b)
	return {"natural": pick, "rolls": [a, b], "adv": adv}


## Combine advantage sources per SRD: any advantage + any disadvantage = normal.
static func combine_adv(has_adv: bool, has_dis: bool) -> int:
	if has_adv and not has_dis:
		return Adv.ADVANTAGE
	if has_dis and not has_adv:
		return Adv.DISADVANTAGE
	return Adv.NORMAL


## Parses "2d6+3", "1d8", "d4", "5", "1d10+level" (with vars). Returns {count, sides, bonus}.
static func parse(expr: String, vars: Dictionary = {}) -> Dictionary:
	var s := expr.strip_edges().to_lower().replace(" ", "")
	for k in vars:
		s = s.replace(str(k), str(vars[k]))
	var count := 0
	var sides := 0
	var bonus := 0
	var terms := s.replace("-", "+-").split("+", false)
	for t in terms:
		if t.contains("d"):
			var parts := t.split("d")
			var c := 1 if parts[0] == "" else int(parts[0])
			count += c
			sides = int(parts[1])
		else:
			bonus += int(t)
	return {"count": count, "sides": sides, "bonus": bonus}


## Roll an expression. crit doubles the dice count (SRD critical hits).
func roll(expr: String, vars: Dictionary = {}, crit: bool = false) -> Dictionary:
	var p := parse(expr, vars)
	var n: int = p.count * (2 if crit else 1)
	var rolls: Array[int] = []
	var total: int = p.bonus
	for i in n:
		var r := die(p.sides)
		rolls.append(r)
		total += r
	return {"total": total, "rolls": rolls, "bonus": p.bonus, "expr": expr}


static func average(expr: String, vars: Dictionary = {}) -> float:
	var p := parse(expr, vars)
	return p.count * (p.sides + 1) / 2.0 + p.bonus
