# 第三章 盐雾港

pack_id: ch03_saltmist_harbor
continues: ../ch02_ashen_ford
version: 0.1.0
chapter: 3
level: 2
party_size: 3
language: zh-CN
pc_name: 旅人
tone: 咸湿, 暧昧, 道德灰色, 旧账
themes: 第二章的后果, 被出卖的兄弟, 港口的潮水与黑布会

## [intro] 入海口

承接第二章五种结局。英雄线：莫德雷可能已经进了关税站的地牢，也可能顺急流跑了，或者你是被人从河里捞上来的。恶徒线：你可能是黑布会的新红人，也可能刚从地牢出来、背着一身债。葳恩可能重立了侍从约，也可能已经北上离开。
你和伙伴顺银枝河抵达入海口的 @loc(盐雾港:saltmist_harbor, exterior)。港外停着一条通体漆黑的三桅船，旗上一道白浪。
@flag(ch03_arrived)
@check(perception easy, label=数清黑潮号上有几双眼睛在看码头)
@note(读取第二章旗标：道德线、第一二章结局、伙伴、葳恩的去留、伊薇特、娜塔莉亚、欠莫德雷的债)

## [hook] 黑潮号的晚宴

@loc(黑潮号船长室:blacktide_cabin, interior, in=saltmist_harbor) 黑布会的港口头目 @npc(「潮主」维萨:vessa, human, antagonist, age=47) 请你吃一整条盐焗海鲈。她要一个人替她收第四成盐税，或者替她挡住想收第四成的人。她身后站着保镖 @npc(「灰獠」卡兰:karan, human, mercenary, age=52)——布洛姆认得他。
@faction(盐雾港巡夜队:harbor_watch, favours=heroic)
@faction(黑布会:black_cloth, favours=evil)
@check(persuasion DC13, label=先吃鱼再站队)
@branch(title=贝壳戒指; heroic: 把戒指推回去; evil/chaotic: 把戒指套上小指)
@moral(d6, good=2, grey=2, evil=2)
@flag(met_vessa)

## [side] 灰獠的账

@companion(布洛姆:brom, ancestry=human, class=fighter, role=tank, leaning=evil, age=38) 认出卡兰：当年就是这个团长把佣兵团二十七个人卖给了精灵巡林队。卡兰送来一封信：两百金，今晚离港，从此两清。你可以陪布洛姆去旧码头了结，袖手旁观，或者在恶徒线替他讹出四百金。布洛姆对你好感不足时，他会拿钱离队。
@loc(断桅酒馆:broken_mast, interior, in=saltmist_harbor)
@check(persuasion DC12, label=两百金买不走你)
@moral(d6, good=2, grey=2, evil=2)
@flag(brom_arc_done)

## [side] 一百三十七级台阶

@loc(盐雾港灯塔:lighthouse, interior, in=saltmist_harbor) 看塔的 @npc(赛琳:selin, human, keeper, age=29) 什么都数：船、海鸥、浪头。英雄线她给你潮汐和船上的人数，也许会等你回来问星星；恶徒线你可以逼她灭灯一刻。
@check(persuasion medium, path=heroic, label=问她有没有人陪她数过星星)
@check(intimidation medium, path=evil, label=逼她灭灯)

## [side] 屋顶上的两坛酒

@loc(断桅酒馆屋顶:broken_mast_roof, exterior, in=broken_mast) 和卡兰的事了结之后，布洛姆拎着两坛酒等你。他说他这辈子打赌都押输赢，今晚不想赌了。
@nsfw(rough_tender, grief; with=布洛姆; mechanic=check; intensity=3)

## [side] 灯室

@path(heroic)
@loc(盐雾港灯塔:lighthouse) 灯每转一圈是十二息。赛琳数了十一年。今晚她想数点别的——不愿意的话，帮她添满灯油也算陪过她。
@nsfw(romance, slow_burn; with=赛琳; mechanic=check; intensity=3)

## [side] 退潮

@path(evil)
@loc(黑潮号船长室:blacktide_cabin) 维萨说她喜欢替她做事的人，也喜欢在床上让她做事的人。今晚谁说了算你可以挑，停止词是「退潮」；不想上她的床，就摊开海图谈第五成。
@nsfw(power_play, seduction; with=「潮主」维萨; mechanic=choice; intensity=3; framing=dark)

## [climax] 三更起锚

@loc(黑潮号甲板:blacktide_deck, dungeon, in=saltmist_harbor) 潮头涨到第三根木桩，黑潮号起锚。
@variant(heroic: 你和巡夜队夜袭黑潮号，锚手或卡兰守着底舱; evil: 你替维萨守左舷，赛琳带巡夜队上船)
@fight(medium: thug; bandit x2)
@check(deception hard, path=evil, label=胜后夺船)

## [resolution] 退潮

@loc(盐雾港:saltmist_harbor) 天亮了，退潮后的滩涂上全是搁浅的海草。布洛姆的旧账收了尾；伙伴们各自表态。
@check(persuasion medium, label=说服伙伴跟你出海)
@moral(d8, good=3, grey=2, evil=3)
@flag(chapter3_complete)
