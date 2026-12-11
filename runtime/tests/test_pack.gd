extends "res://tests/test_base.gd"


func _min_manifest() -> Dictionary:
	return {"schema_version": "0.1.0", "id": "t", "version": "1", "title": "T", "adult_only": true, "entry": {"chapter": "c"}}


func _min_docs() -> Array:
	return [{
		"characters": [{"id": "p", "kind": "pc", "name": "P", "age": 20, "ancestry": "human", "appearance": "human",
			"abilities": {"str": 10, "dex": 10, "con": 10, "int": 10, "wis": 10, "cha": 10}, "hp": 8}],
		"chapters": [{"id": "c", "title": "C", "entry_node": "n"}],
		"nodes": [{"id": "n", "type": "end", "text": "x"}],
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
	docs[0].nodes[1].consent = true
	docs[0].nodes[1].choices[0].effects.append({"kind": "stat", "stat": "charm", "delta": 1})
	ok(PackLoader.from_documents(_min_manifest(), docs).pack != null, "valid intimate node")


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
			"damage_rolls", "dropping_to_0_hp", "proficiency_bonus"]:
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
