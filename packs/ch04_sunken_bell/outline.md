# 第四章 沉钟岛

pack_id: ch04_sunken_bell
continues: ../ch03_saltmist_harbor
version: 0.1.0
chapter: 4
level: 2
party_size: 3
language: zh-CN
pc_name: 旅人
tone: 阴冷, 暧昧, 道德灰色, 名字与契约
themes: 第三章的后果, 被铸进钟里的名字, 侍奉与自由, 和魔鬼同行

## [intro] 出海

承接第三章六种结局。英雄线：维萨可能进了地牢、逃进了雾里，或者黑潮号已经走远。恶徒线：你可能是潮主的继承人、新潮主，或者背着一身债。葳恩可能还在你身边，也可能早已北上。
你和伙伴出海三天，抵达一座形状像倒扣的钟的黑色小岛：@loc(沉钟岛:sunken_bell_isle, exterior)。岛上没有钟楼，风里却有钟声。
@flag(ch04_arrived)
@check(insight easy, label=看懂渔民耳朵里那团蜡在防什么)
@note(读取第三章旗标：道德线、第三章结局、伙伴、葳恩的去留、布洛姆是否拿钱离队、妮克丝的契约)

## [hook] 钟母

@loc(崖顶的庙:cliff_temple, interior, in=sunken_bell_isle) 林中古神教团的主祭 @npc(「钟母」玛尔塔:marta, human, antagonist, age=58) 摇着手铃请你坐下。她要你把今年的钟税——补网女伊尔莎——领上来，再把你一路带来的结界石献给钟。她叫妮克丝「小七」。
@faction(网角村:net_village, favours=heroic)
@faction(林中古神教团:old_god_cult, favours=evil)
@check(persuasion DC13, label=问她三十年来是怎么挑人的)
@branch(title=钟税; heroic: 踢开蒲团; evil/lawful: 在蒲团上跪直)
@moral(d6, good=2, grey=2, evil=2)
@flag(met_marta)

## [side] 第七个名字

@companion(妮克丝:nyx, ancestry=tiefling, class=sorcerer, role=dps, leaning=evil, age=30) 的真名铸在沉钟的钟壁上，排第七。大潮那天钟会露出水面，她想拿回名字。恶徒线：帮她（钟里要换一个名字进去：钟母的、伊尔莎的，或者干脆砸钟），把她卖给钟母，或者让她一个人去。英雄线：她在码头上开价——签约就跟她同路（转入恶徒线），不签约也帮她（道德骰），或者拒绝她（她会去告密）。
@loc(崖边:cliff_edge, exterior, in=sunken_bell_isle)
@check(deception DC14, path=evil, label=假意答应，转身卖给钟母)
@moral(d6, good=2, grey=2, evil=2)
@flag(nyx_arc_done)

## [side] 钟税

@loc(网角村晒网场:net_village, exterior, in=sunken_bell_isle) 村长 @npc(「老网」赫达:hedda, human, elder, age=61) 挑了二十年钟税，第一年报的是她自己的丈夫。今年点的是 @npc(伊尔莎:ilsa, human, net_mender, age=24)，左耳听不见，船票钱还差两个银币。英雄线：鼓动全村（道德骰）、把她藏进岩洞、补上船票钱。恶徒线：抢钟税钱箱、拿赫达的秘密要挟她交出全村、烧光渔船、亲手决定伊尔莎的下场（道德骰）。
@check(persuasion DC13, path=heroic, label=二十年了还要交多少人)
@check(intimidation DC13, path=evil, label=要挟赫达)
@moral(d6, good=2, grey=2, evil=2)

## [side] 潮线上的誓

@loc(潮线:tide_line, exterior, in=sunken_bell_isle) 夜里葳恩梦游到海里，钟在梦里问她「你侍奉谁」。她想用自己的方式重新签一次侍从约；停止词是「钱袋」。不想要她，就把斗篷给她，算收下了她的誓；也可以解除侍从约，还她自由。
@nsfw(devotion, service; with=葳恩; mechanic=check; intensity=3)

## [side] 合同

@path(evil)
@loc(妮克丝的屋子:nyx_room, interior, in=sunken_bell_isle) 妮克丝用紫火写了一份合同：今晚她领，停止词是「灰烬」。不想签这份，就赌牌赌秘密。
@nsfw(power_play, contract; with=妮克丝; mechanic=choice; intensity=3; framing=dark)

## [side] 窗台上的紫火

@path(heroic)
@loc(住处:inn_room, interior, in=sunken_bell_isle) 你拒绝过妮克丝的契约。她坐在你的窗台上，最后一次开价：今晚陪她，明早签约。你也可以开口只要她、不要契约，只陪她喝一杯，或者关上窗——她会去告密。
@nsfw(seduction, bargain; with=妮克丝; mechanic=choice; intensity=3; framing=dark)

## [climax] 大潮

@loc(沉钟殿:drowned_nave, dungeon, in=sunken_bell_isle) 大潮退尽，沉在崖下的庙露出海面，钟在殿里响。
@variant(heroic: 你冲进殿里砸钟，钟守欧伦拦路; evil: 你和妮克丝从殿顶翻进去夺钟，或者替钟母守住石阶、挡住网角村的民兵)
@fight(medium: thug; bandit x2)
@check(deception hard, path=evil, label=胜后抢下手铃，或在最后一刻背叛妮克丝)

## [resolution] 涨潮

@loc(沉钟岛:sunken_bell_isle) 第二天清晨，渔民掏出了耳朵里的蜡。妮克丝的名字有了归宿，葳恩的誓有了答案；伙伴们各自表态。
@check(persuasion medium, label=说服伙伴跟你往南)
@moral(d8, good=3, grey=2, evil=3)
@flag(chapter4_complete)
