# Warden's Gate

pack_id: branching_minimal
language: en
level: 3
party_size: 2

## [intro] At the gate

@loc(Gatehouse:gatehouse, exterior) The warden @npc(Ilsa:ilsa, human, guard_captain, age=34) holds a smuggler @npc(Kerr:kerr, half_elf, smuggler, age=29) in irons. @companion(Brann:brann, ancestry=dwarf, class=fighter, role=tank, leaning=evil, age=96) shrugs.
@faction(Gate Wardens:gate_wardens, favours=heroic)
@branch(title=Kerr's fate; heroic: Plead for a fair trial; evil/chaotic: Free him for a cut of his cargo; neutral: Walk away)
@check(intimidation hard, good=1, grey=1, evil=4)

## [side] The smuggler's price

@path(evil)
@loc(Gatehouse Cells:gate_cells, dungeon, in=gatehouse) The irons are off and Ilsa's keys are in your belt. Kerr, free and grinning, names what he owes you; you name what you want on top.
@nsfw(bargain, power_play; with=Kerr; intensity=4)

## [side] Ilsa's thanks

@path(heroic)
@loc(Gatehouse:gatehouse) Ilsa finds you off duty.
@nsfw(seduction, drinking; with=Ilsa; mechanic=resource)

## [resolution] Through the gate

@loc(Gatehouse:gatehouse) The gate opens either way.
@fight(hard: guard x2; path=evil)
@moral(d4, good=0, grey=1, evil=3)
