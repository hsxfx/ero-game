# The Moonlit Cup

pack_id: studio_sample_moonlit_cup
language: en
version: 0.1.0
chapter: 1
level: 1
party_size: 2
tone: warm, teasing, morally grey
themes: border politics, temptation, found family

## [intro] Arrival at the Moonlit Cup

You reach @loc(Moonlit Cup Exterior:tavern_exterior, exterior) at dusk, the last caravan of the season behind you. Inside @loc(Moonlit Cup Common Room:tavern_interior, interior) the elven keeper @npc(Maerith:maerith, elf, tavern_keeper, age=240) sizes you up.
@check(insight easy, label=Read the room)

## [hook] The toll ledger

@loc(Moonlit Cup Common Room:tavern_interior) Maerith shows you a ledger: someone is skimming the caravan tolls. @faction(Border Wardens:wardens, favours=heroic) want it stopped; the @faction(Thornmarket Ring:ring, favours=evil) wants it kept quiet. The ring's fixer @npc(Varos:varos, half_orc, smuggler, age=38) corners you with an offer.
@check(persuasion DC12, label=Talk Varos down)
@branch(title=Varos's offer; heroic: Refuse and warn Maerith; evil/chaotic: Take the coin and cook the ledger)
@moral(d6, good=2, grey=2, evil=2)

## [recruit] Lyria on stage

@loc(Moonlit Cup Common Room:tavern_interior) The bard @companion(Lyria:lyria, ancestry=elf, class=bard, role=support/striker, leaning=heroic, age=134) dares you to match her on the dance floor before she'll travel with anyone.
@check(performance medium)
@nsfw(dance, wager; with=Lyria; mechanic=contest; intensity=2)
@flag(lyria_impressed)

## [side] Root-bath with Lyria

@path(heroic)
@loc(Root Baths:root_baths, interior, in=tavern_interior) With the wardens owing you, Lyria invites you to the steaming root-baths below the inn.
@nsfw(bath, massage; with=Lyria; mechanic=check; intensity=3)

## [side] Maerith's debt

@path(evil)
@loc(Moonlit Cup Common Room:tavern_interior) With the ring's coin in your purse, Maerith makes an offer of her own: cut her in, and she will seal the partnership her way. She wants the coin, and she wants you; neither of you pretends this is love.
@nsfw(leverage, power_play; with=Maerith; mechanic=choice; intensity=3)

## [climax] Trouble in the cellar

@loc(Cellar:tavern_cellar, dungeon, in=tavern_interior) Someone is moving crates through the cellar tonight.
@variant(heroic: Warden scouts slip in behind you ready to make arrests; evil: The ring's rivals have come to take their cut by force)
@fight(easy: cellar rats x2; tutorial)
@fight(medium: thug; bandit)

## [resolution] Dawn at the border

@loc(Moonlit Cup Exterior:tavern_exterior) Dawn breaks over the border. Lyria shoulders her lute; the road east is open.
@check(survival medium, path=heroic, label=Track the fleeing smugglers)
@moral(d8, good=3, grey=2, evil=3)
