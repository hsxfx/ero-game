extends RefCounted
## Shared assertions for tests. Test files `extends "res://tests/test_base.gd"`.

const PLACEHOLDER := "res://packs/placeholder"


func fail(msg: String) -> void:
	var errs: Array = get_meta("errors", [])
	errs.append(msg)
	set_meta("errors", errs)


func ok(cond: bool, msg: String) -> void:
	if not cond:
		fail(msg)


func eq(a, b, msg: String = "") -> void:
	if a != b:
		fail("%s: expected %s, got %s" % [msg, str(b), str(a)])


func load_placeholder() -> ContentPack:
	var r := PackLoader.load_pack(PLACEHOLDER)
	if r.pack == null:
		fail("placeholder pack failed: %s" % str(r.errors))
	return r.pack


func new_state(seed_value: int = 1) -> Array:
	var p := load_placeholder()
	var s := GameState.new(p)
	s.new_game()
	var d := Dice.new(seed_value)
	return [s, d, SceneRunner.new(s, d)]


func creature(over: Dictionary = {}) -> Creature:
	var d := {"id": "t", "name": "T", "kind": "pc", "age": 30, "level": 1,
		"abilities": {"str": 14, "dex": 12, "con": 12, "int": 10, "wis": 10, "cha": 16},
		"proficiencies": {"skills": ["persuasion"], "saves": ["str"]}, "ac": 15, "hp": 10}
	d.merge(over, true)
	return Creature.from_dict(d)
