# 第二章 灰烬渡口

pack_id: ch02_ashen_ford
continues: ../ch01_elven_border_tavern
version: 0.1.0
chapter: 2
level: 2
party_size: 3
language: zh-CN
pc_name: 旅人
tone: 紧张, 暧昧, 道德灰色
themes: 第一章的后果, 忠诚的代价, 河上的秩序与黑布会

## [intro] 顺流而下

承接第一章四种结局。英雄线（hero_lantern_restored / hero_pyrrhic）：荆幕镇给了你一封推荐信，也给了你一个「信得过的人类」的名声；结局惨胜时，戈里克逃了，黑布会记得你的脸。恶徒线（villain_stone_sold / villain_caught）：你口袋里有雷德里克的金币和黑布会的门路；结局被捕时，你是被保释出来的，欠着人情。
你与侍从葳恩、第一章的伙伴（莉瑞娅 / 布洛姆，英雄线可能还有阿尔蒂娜，恶徒线可能还有妮克丝）乘货船顺银枝河而下，抵达 @loc(灰烬渡口:ashen_ford, exterior)。渡口一半是精灵关税站，一半是人类和半身人的河港，黑布会的灰色旗子挂在每一根缆桩上。
@flag(ch02_arrived)
@check(insight easy, label=看出码头上谁在为黑布会望风)
@note(读取第一章旗标：path, chapter1_ending, lyria_romance, brom_recruited, aldina_sworn, nyx_pact, wren_oath, robbed_oswin, ward_bonded)

## [hook] 灰执事的账

在 @loc(渡口税馆:toll_house, interior, in=ashen_ford) ，黑布会的地区执事 @npc(「灰执事」莫德雷:mordrey, human, antagonist, age=54) 请你喝茶。他知道你在荆幕镇做了什么——英雄线他要你「补偿」被你搅黄的买卖，恶徒线他要你为黑布会再跑一趟更脏的活。他顺口提到：葳恩的哥哥欠黑布会一笔赌债，借据在他手里。
@faction(银枝河关税站:river_wardens, favours=heroic)
@faction(黑布会:black_cloth, favours=evil)
@check(persuasion DC13, label=当面拒绝莫德雷而不撕破脸)
@branch(title=莫德雷的条件; heroic: 拒绝并把他的提议告诉关税站; evil/chaotic: 接下这趟活换葳恩哥哥的借据)
@moral(d6, good=2, grey=2, evil=2)
@flag(met_mordrey)

## [recruit] 渡船船长伊薇特

@loc(渡口码头:ford_docks, exterior, in=ashen_ford) 唯一敢在夜里跑急流的渡船属于 @companion(伊薇特·罗安:ivette, ancestry=human, class=ranger, role=striker, leaning=heroic, age=31)。她是人类，晒得黝黑，嘴硬心软，和黑布会有旧账。她要先看你会不会撑篙，才肯让你上她的船。
@check(athletics medium, label=在急流里撑稳渡船)
@nsfw(flirt, wager; with=伊薇特·罗安; mechanic=contest; intensity=2)
@flag(ivette_met)

## [side] 葳恩的借据

@companion(葳恩:wren, ancestry=human, class=rogue, role=striker, leaning=neutral, age=23) 第一次主动找你谈：她哥哥的债不是她的债，侍从约也随时可以由她解除——但她想听你的打算。你可以替她还钱、陪她去找她哥哥当面说清，或者把借据当作留住她的筹码（恶徒线，会伤她的心，好感与道德下降）。
@loc(货船舱房:barge_cabin, interior, in=ford_docks)
@check(insight DC12, label=听出葳恩没说出口的话)
@moral(d6, good=2, grey=2, evil=2)
@nsfw(tender, devotion; with=葳恩; mechanic=choice; intensity=2)
@flag(wren_debt_known)

## [side] 船舱夜话

@path(heroic)
@loc(伊薇特的渡船:ivette_ferry, interior, in=ford_docks) 急流跑完，伊薇特在船尾温了一壶酒。她问你留不留下过夜，也说「不留也行，酒照喝」。
@nsfw(romance, river_night; with=伊薇特·罗安; mechanic=check; intensity=3)

## [side] 执事的筹码

@path(evil)
@loc(渡口税馆:toll_house) 莫德雷的副手、精于算计的 @npc(娜塔莉亚:natalia, human, fixer, age=36) 提出：一起做空关税站的账，再用一夜把合伙关系「签字画押」。她要钱，也要你；双方都清楚这不是爱。
@nsfw(leverage, power_play; with=娜塔莉亚; mechanic=choice; intensity=3; framing=dark)

## [climax] 黑旗之夜

@loc(关税站仓库:toll_warehouse, dungeon, in=ashen_ford) 午夜，黑布会要把一船走私的结界石从仓库运走。
@variant(heroic: 你与关税站一起堵仓库，莫德雷的打手守着货; evil: 你替黑布会押货，关税站的巡逻队撞了进来)
@fight(medium: thug; bandit x2)
@check(stealth medium, path=evil, label=趁乱把借据从莫德雷的箱子里偷出来)

## [resolution] 渡口的清晨

@loc(灰烬渡口:ashen_ford) 天亮了。莫德雷要么被关税站收押，要么升了你的级；葳恩的侍从约要么更紧，要么被她亲手解开。伙伴们各自表态。
@check(persuasion medium, label=说服伙伴继续跟你走)
@moral(d8, good=3, grey=2, evil=3)
@flag(chapter2_complete)
