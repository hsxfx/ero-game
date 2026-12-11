class_name SheetPanel
extends PanelContainer
## Character sheet: abilities, saves, skills with live bonuses (charm/modifiers included),
## house resources, morality (alignment, reputation, closed paths), affinity, journal.

var state: GameState
var _body: RichTextLabel


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = 60
	offset_top = 60
	offset_right = -60
	offset_bottom = -40
	var v := UiKit.vbox(8)
	add_child(v)
	var top := UiKit.hbox()
	var t := UiKit.label("Character", 24, UiKit.ACCENT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	top.add_child(UiKit.button("Close", func(): visible = false, 90))
	v.add_child(top)
	_body = UiKit.rich(400)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_body)


func open(p_state: GameState) -> void:
	state = p_state
	visible = true
	_body.text = build_text(state)


static func build_text(s: GameState) -> String:
	var pc := s.pc()
	var d := s.pack.character(pc.id)
	var out := "[b][font_size=22]%s[/font_size][/b]  Level %d %s %s · %s\n" % [pc.name, pc.level, str(d.get("ancestry", "")).replace("_", " "), d.get("class", ""), s.alignment_name()]
	out += "HP %d/%d · AC %d · Prof %s · XP %d · Gold %d\n" % [pc.hp, pc.max_hp, pc.ac(), Srd.fmt_mod(pc.prof_bonus()), s.xp, s.gold]
	out += "[color=#e86a92]Charm %d (CHA %s)[/color] · [color=#8fd3c7]Stamina %d/%d%s[/color]\n\n" % [pc.charm, Srd.fmt_mod(pc.charm_bonus()), pc.stamina, pc.stamina_max, " — SPENT" if pc.is_spent() else ""]
	out += "[b]Abilities[/b]\n"
	for a in Srd.ABILITIES:
		var sv: int = RulesChecks.save_bonus(pc, a).total
		out += "  %s %d (%s)   save %s%s\n" % [a.to_upper(), pc.abilities[a], Srd.fmt_mod(pc.ability_mod(a)), Srd.fmt_mod(sv), " ●" if a in pc.save_profs else ""]
	out += "\n[b]Skills[/b]  (● proficient)\n"
	var keys := Srd.SKILLS.keys()
	keys.sort()
	for sk in keys:
		var b: int = RulesChecks.check_bonus(pc, Srd.SKILLS[sk], sk).total
		out += "  %s%s %s" % ["● " if sk in pc.skill_profs else "   ", sk.replace("_", " ").capitalize(), Srd.fmt_mod(b)]
		out += "   passive %d\n" % RulesChecks.passive_score(pc, Srd.SKILLS[sk], sk) if sk == "perception" else "\n"
	out += "\n[b]Active effects[/b]\n"
	if pc.modifiers.is_empty():
		out += "  —\n"
	for m in pc.modifiers:
		var amt := str(m.get("mode", Srd.fmt_mod(int(m.get("value", 0)))))
		out += "  %s: %s %s (%s%s)\n" % [m.get("label", m.id), amt, m.key, str(m.get("duration", "permanent")).replace("_", " "), (", %d use" % int(m.uses)) if m.has("uses") else ""]
	out += "\n[b]Morality[/b]\n  %s — path: %s (Good/Evil %d, Law/Chaos %d)\n" % [s.alignment_name(), Morality.path_name(int(s.alignment.good_evil)), s.alignment.good_evil, s.alignment.law_chaos]
	for f in s.reputation:
		var rep := int(s.reputation[f])
		out += "  %s: %d (%s, CHA %s)\n" % [s.pack.faction(f).get("name", f), rep, Morality.rep_tier(rep), Srd.fmt_mod(Morality.rep_bonus(rep))]
	if not s.exclusive.is_empty():
		out += "  Paths taken: %s\n" % ", ".join(s.exclusive.keys().map(func(k): return "%s → %s" % [k, s.exclusive[k]]))
	out += "\n[b]Party[/b]\n"
	for c in s.companions():
		out += "  %s — HP %d/%d, mode %s, affinity %d\n" % [c.name, c.hp, c.max_hp, s.companion_modes.get(c.id, "follow"), int(s.relationships.get(c.id, 0))]
	var others := s.relationships.keys().filter(func(k): return not (k in s.party_ids))
	if not others.is_empty():
		out += "\n[b]Affinity[/b]\n"
		for k in others:
			out += "  %s: %d\n" % [s.pack.character(k).get("name", k), s.relationships[k]]
	out += "\n[b]Journal[/b]\n"
	for j in s.journal.slice(maxi(0, s.journal.size() - 12)):
		out += "  · %s\n" % j
	return out
