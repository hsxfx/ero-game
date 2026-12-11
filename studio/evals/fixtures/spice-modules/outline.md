# 灰烬渡口

pack_id: zh_spice_modules
version: 0.1.0
chapter: 1
level: 2
party_size: 2
pc_name: 林远
tone: 温暖, 暧昧
themes: 走私, 同伴

## [intro] 渡口码头

@loc(灰烬渡口:ashen_ford, exterior) 船夫@npc(老岑:cen, human, ferryman, age=58)说对岸的走私船今夜靠岸，码头上全是眼线。游侠@companion(葳恩:wren, ancestry=elf, class=ranger, role=striker, leaning=heroic, age=96)陪你一起来。
@check(insight easy, label=数清眼线)
@spice(隐蔽+撩拨; with=葳恩; carries=spotted_lookouts; intensity=2)

## [hook] 船长的晚宴

@loc(船长舱:captain_cabin, interior, in=ashen_ford) 船长@npc(维萨:vessa, human, captain, age=44)请你们吃饭，饭桌上要谈出货舱的位置。
@check(persuasion medium, label=套出货舱位置)
@faction(渡口守卫:wardens, favours=heroic)
@branch(title=维萨的报价; heroic: 回绝报价并通知守卫; evil/chaotic: 收下分成替她放行)
@spice(不停手+旁观; with=葳恩; observers=维萨; carries=knows_ship_hold)

## [climax] 货舱

@loc(货舱:ship_hold, dungeon, in=captain_cabin) 货舱里守着两个打手。
@fight(easy: thug x2)
