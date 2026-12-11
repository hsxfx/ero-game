# 月光杯

pack_id: zh_moonlit_cup
version: 0.1.0
chapter: 1
level: 1
party_size: 2
pc_name: 林远
tone: 温暖, 暧昧, 道德灰色
themes: 边境政治, 诱惑, 同伴

## [intro] 抵达月光杯

黄昏时分，你来到@loc(月光杯门外:tavern_exterior, exterior)，身后是本季最后一支商队。@loc(月光杯大堂:tavern_interior, interior)里，老板娘@npc(玛瑞丝:maerith, human, tavern_keeper, age=41)打量着你。
@check(insight easy, label=察言观色)

## [hook] 过路费账本

@loc(月光杯大堂:tavern_interior) 玛瑞丝拿出一本账本：有人在克扣商队的过路费。@faction(边境守卫:wardens, favours=heroic)想查个水落石出，@faction(荆棘市集:ring, favours=evil)却想压下此事。市集的掮客@npc(瓦罗斯:varos, half_orc, smuggler, age=38)堵住你开出条件。
@check(persuasion DC12, label=说服瓦罗斯收手)
@branch(title=瓦罗斯的提议; heroic: 拒绝并提醒玛瑞丝; evil/chaotic: 收下钱并做假账)
@moral(d6, good=2, grey=2, evil=2)

## [recruit] 台上的莉瑞亚

@loc(月光杯大堂:tavern_interior) 吟游诗人@companion(莉瑞亚:lyria, ancestry=human, class=bard, role=support/striker, leaning=heroic, age=27)挑战你在舞池里和她比一场，赢了她才肯同行。
@check(performance medium)
@nsfw(dance, wager; with=莉瑞亚; mechanic=contest; intensity=2)

## [side] 玛瑞丝的债

@path(evil)
@loc(月光杯大堂:tavern_interior) 揣着市集的钱，玛瑞丝也开出了自己的条件：分她一份，她就用自己的方式把这桩合作定下来。两人都心知肚明，这不是爱情。
@nsfw(leverage, power_play; with=玛瑞丝; mechanic=choice; intensity=3)

## [climax] 地窖里的麻烦

@loc(地窖:tavern_cellar, dungeon, in=tavern_interior) 今夜有人在地窖里搬运货箱。
@fight(easy: cellar rats x2; tutorial)
@fight(medium: thug; bandit)
