extends "res://tests/test_base.gd"


func _min_manifest() -> Dictionary:
	return {"schema_version": "0.1.0", "id": "t", "version": "1", "title": "T", "adult_only": true, "entry": {"chapter": "c"}}


func _min_docs() -> Array:
	return [{
		"characters": [{"id": "p", "kind": "pc", "name": "P", "age": 20, "ancestry": "human", "appearance": "human",
			"abilities": {"str": 10, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 10}, "hp": 8}],
		"chapters": [{"id": "c", "title": "C", "entry_node": "n", "wrap_node": "n"}],
		"nodes": [{"id": "n", "type": "end", "text": "x",
			"wrap": {"recap": "本章收束。", "closed": [{"id": "q", "status": "resolved", "summary": "正事了结。"}],
				"continuing": [{"id": "road", "summary": "下一程还在前头。"}], "handoff": "接下章。"}}],
	}]


func test_placeholder_pack_loads_clean() -> void:
	var r := PackLoader.load_pack(PLACEHOLDER)
	ok(r.pack != null, "loads: %s" % str(r.errors))
	if r.pack == null:
		return
	var p: ContentPack = r.pack
	eq(p.id, "placeholder-chapter", "id")
	eq(p.default_pc_id(), "pc_rowan", "pc")
	ok(p.nodes.size() > 10, "has nodes")
	ok(r.warnings.is_empty(), "no warnings: %s" % str(r.warnings))


func test_minimal_pack_ok() -> void:
	var r := PackLoader.from_documents(_min_manifest(), _min_docs())
	ok(r.pack != null, "minimal pack valid: %s" % str(r.errors))


func test_end_needs_wrap() -> void:
	var docs := _min_docs()
	docs[0].nodes[0].erase("wrap")
	var r := PackLoader.from_documents(_min_manifest(), docs)
	ok(r.pack == null, "end without wrap rejected")
	ok(" ".join(r.errors).contains("wrap"), "wrap error: %s" % str(r.errors))


func test_rejects_minor_characters() -> void:
	var docs := _min_docs()
	docs[0].characters.append({"id": "kid", "kind": "npc", "age": 16, "abilities": docs[0].characters[0].abilities, "hp": 4})
	var r := PackLoader.from_documents(_min_manifest(), docs)
	ok(r.pack == null, "minor rejected")
	docs = _min_docs()
	docs[0].characters.append({"id": "noage", "kind": "companion", "abilities": docs[0].characters[0].abilities, "hp": 4})
	r = PackLoader.from_documents(_min_manifest(), docs)
	ok(r.pack == null, "missing age rejected")


func test_rejects_non_human_pc() -> void:
	var docs := _min_docs()
	docs[0].characters[0].ancestry = "elf"
	ok(PackLoader.from_documents(_min_manifest(), docs).pack == null, "elf PC rejected")
	docs = _min_docs()
	docs[0].characters[0].ancestry = "tiefling_bloodline"
	ok(PackLoader.from_documents(_min_manifest(), docs).pack != null, "tiefling bloodline w/ human appearance ok")
	docs[0].characters[0].appearance = "horns"
	ok(PackLoader.from_documents(_min_manifest(), docs).pack == null, "non-human appearance rejected")


func test_intimate_requires_consent_and_numbers() -> void:
	var docs := _min_docs()
	docs[0].characters.append({"id": "q", "kind": "npc", "age": 30, "abilities": docs[0].characters[0].abilities, "hp": 4})
	docs[0].nodes.append({"id": "x", "type": "intimate", "participants": ["pc", "q"], "tags": ["playful"],
		"choices": [{"text": "a", "effects": [{"kind": "flag", "flag": "f"}]}]})
	var r := PackLoader.from_documents(_min_manifest(), docs)
	ok(r.pack == null, "rejected")
	var joined := " ".join(r.errors)
	ok(joined.contains("consent"), "consent error")
	ok(joined.contains("numeric"), "numeric error")
	ok(joined.contains("more than one path"), "single path rejected")
	docs[0].nodes[1].consent = true
	docs[0].nodes[1].choices[0].effects.append({"kind": "stat", "stat": "charm", "delta": 1})
	docs[0].nodes[1].choices[0].role = "accept"
	docs[0].nodes[1].choices.append({"role": "refuse", "text": "no"})
	docs[0].nodes[1].choices.append({"role": "alternate", "text": "talk"})
	r = PackLoader.from_documents(_min_manifest(), docs)
	ok(r.pack != null, "valid intimate node: %s" % str(r.errors))


func _intimate_docs(choices: Array) -> Array:
	var docs := _min_docs()
	docs[0].characters.append({"id": "q", "kind": "npc", "age": 30, "abilities": docs[0].characters[0].abilities, "hp": 4})
	docs[0].nodes.append({"id": "x", "type": "intimate", "consent": true, "participants": ["pc", "q"], "tags": ["playful"],
		"choices": choices})
	docs[0].nodes.append({"id": "y", "type": "intimate", "consent": true, "participants": ["pc", "q"], "tags": ["playful"],
		"choices": [{"role": "accept", "text": "a", "stamina_cost": 1}, {"role": "refuse", "text": "r"}, {"role": "alternate", "text": "t"}]})
	docs[0].nodes.append({"id": "bridge", "type": "dialogue", "text": "...", "next": "y"})
	return docs


func test_intimate_choice_roles_and_refusal_paths() -> void:
	var accept := {"role": "accept", "text": "a", "stamina_cost": 2}
	var r := PackLoader.from_documents(_min_manifest(), _intimate_docs([accept, {"role": "alternate", "text": "t"}]))
	ok(" ".join(r.errors).contains("need a refuse choice"), "refuse required: %s" % str(r.errors))
	r = PackLoader.from_documents(_min_manifest(), _intimate_docs([accept, {"text": "r"}]))
	ok(" ".join(r.errors).contains("need role"), "role required")
	r = PackLoader.from_documents(_min_manifest(), _intimate_docs([accept, {"role": "refuse", "text": "r", "requires": [{"kind": "flag", "flag": "z"}]}]))
	ok(" ".join(r.errors).contains("always be available"), "gated refusal rejected")
	r = PackLoader.from_documents(_min_manifest(), _intimate_docs([accept, {"role": "refuse", "text": "r", "check": {"skill": "insight", "dc": 10}}]))
	ok(" ".join(r.errors).contains("roll"), "rolled refusal rejected")
	r = PackLoader.from_documents(_min_manifest(), _intimate_docs([accept, {"role": "refuse", "text": "r", "next": "y"}]))
	ok(" ".join(r.errors).contains("must not lead into intimate node y"), "refusal into sex scene rejected")
	r = PackLoader.from_documents(_min_manifest(), _intimate_docs([accept, {"role": "refuse", "text": "r", "next": "bridge"}]))
	ok(" ".join(r.errors).contains("must not lead into intimate node y"), "refusal through a forced bridge rejected")
	r = PackLoader.from_documents(_min_manifest(), _intimate_docs([accept, {"role": "refuse", "text": "r"}]))
	ok(r.pack == null and " ".join(r.errors).contains("need an alternate"), "missing alternate is an error: %s" % str(r.errors))
	r = PackLoader.from_documents(_min_manifest(), _intimate_docs([accept, {"role": "refuse", "text": "r"}, {"role": "alternate", "text": "t"}]))
	ok(r.pack != null, "accept + refuse + alternate is valid: %s" % str(r.errors))
	var docs := _intimate_docs([accept, {"role": "refuse", "text": "r", "next": "sw"}, {"role": "alternate", "text": "t"}])
	docs[0].nodes.append({"id": "sw", "type": "switch", "cases": [{"requires": [{"kind": "flag", "flag": "q"}], "next": "y"}], "next": ""})
	r = PackLoader.from_documents(_min_manifest(), docs)
	ok(" ".join(r.errors).contains("must not lead into intimate node y"), "refusal through a switch branch rejected")


func test_staged_encounter_validation() -> void:
	var docs := _min_docs()
	var ab: Dictionary = docs[0].characters[0].abilities
	docs[0].characters.append({"id": "m", "kind": "monster", "abilities": ab, "hp": 5, "attacks": [{"id": "a", "damage": "1d4"}]})
	docs[0]["encounters"] = [{"id": "e", "monsters": [{"ref": "m"}], "staged": {
		"monsters": [{"ref": "m", "arrives_round": 2}],
		"surrender": {"ref": "boss", "hp_fraction": 1.5, "next": "nowhere"},
		"variants": [{"id": "v", "requires": [{"kind": "in_party", "companion": "m"}], "monsters": [{"ref": "ghost"}]}]}}]
	var errs := " ".join(PackLoader.from_documents(_min_manifest(), docs).errors)
	ok(errs.contains("present in round 1"), "a wave must start the fight")
	ok(errs.contains("surrender ref boss"), "surrender ref in roster")
	ok(errs.contains("hp_fraction"), "fraction range")
	ok(errs.contains("surrender next nowhere"), "surrender next node")
	ok(errs.contains("monster ghost missing"), "variant roster refs")


func test_dangling_refs_reported() -> void:
	var docs := _min_docs()
	docs[0].nodes.append({"id": "y", "type": "dialogue", "next": "nope", "choices": [{"text": "z", "effects": [{"kind": "item", "item": "ghost"}]}]})
	var r := PackLoader.from_documents(_min_manifest(), docs)
	ok(r.pack == null, "rejected")
	var joined := " ".join(r.errors)
	ok(joined.contains("nope") and joined.contains("ghost"), "both refs reported: %s" % joined)


func test_schema_version_gate() -> void:
	var m := _min_manifest()
	m.schema_version = "1.0.0"
	ok(PackLoader.from_documents(m, _min_docs()).pack == null, "future major rejected")


func test_single_file_pack() -> void:
	var m := _min_manifest()
	m.merge(_min_docs()[0])
	var path := "user://test_single_pack.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(m))
	f.close()
	var r := PackLoader.load_pack(path)
	ok(r.pack != null, "single-file pack loads: %s" % str(r.errors))
	DirAccess.remove_absolute(path)


func test_wiki_has_attribution_and_refs() -> void:
	var p := load_placeholder()
	var w := RulesWiki.load_default(p)
	ok(w.attribution.contains("Creative Commons Attribution 4.0"), "CC-BY attribution text")
	ok(w.entries.size() >= 25, "entries")
	for nid in p.nodes:
		for ref in p.nodes[nid].get("rules_refs", []):
			ok(w.entries.has(ref), "node %s refs unknown wiki entry %s" % [nid, ref])
	for ref in ["ability_checks", "skills", "advantage_disadvantage", "saving_throws", "initiative", "attack_rolls",
			"critical_hits", "death_saving_throws", "dodge", "reactions", "spellcasting", "passive_checks", "group_checks",
			"resting", "house_intimacy", "conditions", "contests", "combat_turns", "actions_in_combat", "armor_class",
			"damage_rolls", "dropping_to_0_hp", "proficiency_bonus", "house_story_checks"]:
		ok(w.entries.has(ref), "engine emits rule ref %s which must exist" % ref)


func test_combat_fields_validated() -> void:
	var docs := _min_docs()
	var base: Dictionary = docs[0].characters[0]
	docs[0].characters.append({"id": "bad_caster", "kind": "monster", "abilities": base.abilities, "hp": 5,
		"spells": ["wish_upon_a_star", "bless"],
		"attacks": [{"id": "bite", "damage": "1d4", "on_hit": {"condition": "sparkly"}}],
		"features": [{"id": "multiattack", "type": "multiattack", "attacks": ["bite", "claw"]}]})
	var r := PackLoader.from_documents(_min_manifest(), docs)
	var errs := " ".join(r.errors)
	ok(errs.contains("unknown spell wish_upon_a_star"), "unknown spell: %s" % errs)
	ok(errs.contains("on_hit condition sparkly"), "unknown on_hit condition")
	ok(errs.contains("multiattack references unknown attack claw"), "multiattack ref")
	ok(" ".join(r.warnings).contains("no spell_slots"), "leveled spells without slots warns")
