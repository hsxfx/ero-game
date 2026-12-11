# 边境长夜

pack_id: zh_border_night
version: 0.1.0
level: 1
party_size: 2
pc_name: 林远
tone: 温暖, 暧昧, 道德灰色
themes: 边境政治, 宿怨, 同伴

## [intro] 雨夜抵达月光杯

黄昏的雨把@loc(月光杯门外:tavern_exterior, exterior)的石板路冲得发亮。@loc(月光杯大堂:tavern_interior, interior)里，老板娘@npc(玛瑞丝:maerith, human, tavern_keeper, age=41)擦着杯子打量你，货郎@npc(老葛:old_ge, human, merchant, age=56)在角落摆开了药瓶。
@check(insight easy, label=察言观色)

## [hook] 宿敌的条件

@loc(月光杯大堂:tavern_interior) 走私头子@npc(卡塞尔:kassel, half_orc, rival, age=39, tags=宿敌)把一袋银币推到你面前，要你替他压下商队的账。@faction(边境守卫:wardens, favours=heroic)在查账，@faction(荆棘市集:ring, favours=evil)想让账本消失。
@check(persuasion DC12, label=让卡塞尔先开价)

## [recruit] 台上的莉瑞亚

@loc(月光杯大堂:tavern_interior) 吟游诗人@companion(莉瑞亚:lyria, ancestry=human, class=bard, role=support/striker, leaning=heroic, age=27)挑战你在舞池里比一场，赢了她才肯同行。
@check(performance medium)
@nsfw(dance, wager; with=莉瑞亚; mechanic=contest; intensity=2)

## [climax] 地窖里的货箱

@loc(地窖:tavern_cellar, dungeon, in=tavern_interior) 今夜有人在地窖里搬运卡塞尔的货箱。
@fight(easy: cellar rats x2; tutorial)

## [hook] 山道上的车辙

@loc(北山道:north_road, wilderness) 商队的车辙在山道上断了。卡塞尔的人留下了一串新脚印。
@check(survival medium, label=顺着车辙找)

## [side] 篝火边的莉瑞亚

@loc(北山道:north_road) 夜里只剩篝火和莉瑞亚的琴声，她把披风分给你一半，问你想不想留下来守夜。
@nsfw(warm, slow; with=莉瑞亚; mechanic=choice; intensity=2)

## [twist] 哨塔里的账本

@loc(废弃哨塔:watchtower, dungeon) 哨塔里藏着另一本账：守卫队长也收了卡塞尔的钱。
@fight(medium: bandit x2)
@check(investigation medium, label=翻出夹层)

## [hook] 回到月光杯

@loc(月光杯大堂:tavern_interior) 玛瑞丝听完你的讲述，把账本锁进了柜台。老葛说这几天药材涨价了。
@check(insight medium, label=看玛瑞丝信不信你)

## [side] 莉瑞亚的房间

@loc(月光杯客房:tavern_room, interior, in=tavern_interior) 莉瑞亚敲开你的门，手里拿着一瓶酒，说今晚不想一个人睡。
@nsfw(warm, tease; with=莉瑞亚; mechanic=check; intensity=3)

## [climax] 渡口对决

@loc(黑水渡口:black_ferry, exterior) 卡塞尔带着人守在渡口，要把账本和你一起沉进河里。
@fight(medium: bandit x2)

## [resolution] 天亮之后

@loc(月光杯门外:tavern_exterior) 雨停了。守卫来取账本，莉瑞亚靠在门框上等你决定下一站。
