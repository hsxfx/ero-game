extends "res://tests/test_base.gd"
## Only PC death is game over; defeat, yielding and failed checks are soft outcomes.


func test_pc_death_in_combat_is_game_over() -> void:
	var ctx := new_state(4)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	var reasons := []
	r.ended.connect(func(why): reasons.append(why))
	r.start("brawl")
	var cb := r.make_combat()
	cb.start()
	cb.deal_damage(null, cb.pc(), cb.pc().max_hp * 3, "slashing")
	cb._check_outcome()
	eq(cb.outcome, "death", "massive damage kills the PC and ends the fight")
	r.resolve_combat(cb.outcome)
	eq(reasons, ["game_over"], "scene ends with game_over")
	ok(s.flags.get("_game_over", false), "game over recorded")
	ok(not r.active, "runner stops")


func test_downed_pc_with_allies_standing_is_not_death() -> void:
	var ctx := new_state(4)
	var r: SceneRunner = ctx[2]
	r.start("lyra_intro")
	r.choose(0)
	r.start("brawl")
	var cb := r.make_combat()
	cb.start()
	cb.deal_damage(null, cb.pc(), cb.pc().hp, "slashing")
	ok(not cb.pc().dead and cb.pc().has_condition("unconscious"), "PC is down, not dead")
	ok(cb.outcome != "death", "fight goes on")


func test_defeat_is_soft_and_injures() -> void:
	var ctx := new_state(4)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	var reasons := []
	r.ended.connect(func(why): reasons.append(why))
	r.start("brawl")
	s.pc().take_damage(s.pc().hp)
	var lines := r.resolve_combat("defeat")
	ok(s.pc().hp == 1 and not s.pc().dead and not s.pc().has_condition("unconscious"), "PC comes to at 1 HP")
	ok(s.flags.get("defeated:tavern_brawl", false), "defeat flag for later branches")
	ok(not reasons.has("game_over"), "no game over")
	eq(s.pc().modifier_total(["check.all"]), -1, "injured: -1 to checks")
	eq(s.pc().modifier_total(["attack"]), -1, "injured: -1 to attacks")
	ok(" ".join(lines).contains("Injured"), "injury reported")
	Effects.apply(s, {"kind": "rest", "type": "long"}, ctx[1])
	eq(s.pc().modifier_total(["check.all"]), 0, "injury heals on a long rest")


func test_yield_uses_on_yield_without_injury() -> void:
	var ctx := new_state(4)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	s.pack.nodes["captured"] = {"id": "captured", "type": "dialogue", "text": "Bound in the cellar."}
	s.pack.nodes["brawl"]["on_yield"] = {"text": "They drag you off.", "next": "captured",
		"effects": [{"kind": "reputation", "faction": s.pack.factions.keys()[0], "delta": -5}]}
	r.start("brawl")
	var cb := r.make_combat()
	cb.start()
	ok(cb.act_yield(), "yield accepted")
	eq(cb.outcome, "yield", "outcome yield")
	r.resolve_combat(cb.outcome)
	eq(r.node.id, "captured", "capture branch")
	ok(s.flags.get("yielded:tavern_brawl", false), "yield flag")
	eq(s.pc().modifier_total(["check.all"]), 0, "no injury for yielding")


func test_on_defeat_can_opt_out_of_injury() -> void:
	var ctx := new_state(4)
	var s: GameState = ctx[0]
	var r: SceneRunner = ctx[2]
	s.pack.nodes["brawl"]["on_defeat"] = {"injury": false, "effects": [{"kind": "gold", "delta": -5}]}
	r.start("brawl")
	r.resolve_combat("defeat")
	eq(s.pc().modifier_total(["check.all"]), 0, "injury: false")


func test_story_damage_is_never_lethal() -> void:
	var ctx := new_state(4)
	var s: GameState = ctx[0]
	var line := Effects.apply(s, {"kind": "damage", "target": "pc", "dice": "100d6"}, ctx[1])
	ok(not s.pc().dead and s.pc().hp == 1, "PC survives a trap at 1 HP")
	ok(line.contains("comes to"), "reported")


func test_game_over_blocks_saves() -> void:
	var ctx := new_state(4)
	var s: GameState = ctx[0]
	s.flags["_game_over"] = true
	var game: Node = load("res://scripts/autoload/game.gd").new()
	game.state = s
	SaveManager.save_dir = "user://test_saves"
	var res: Dictionary = game.save_game("t_go")
	ok(not res.ok, "no save after death")
	game.free()
