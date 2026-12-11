# 第五章 白隼城

pack_id: ch05_falcon_city
continues: ../ch04_sunken_bell
version: 0.1.0
chapter: 5
level: 2
party_size: 3
language: zh-CN
pc_name: 旅人
tone: 明亮的城、暗处的账, 慢热的告白, 道德灰色
themes: 第四章的后果, 被偷走的圣物, 誓言与原谅, 回到长大的巷子

## [intro] 往南

承接第四章六种结局。往南第七天，船拐进芦苇荡，苇丛深处有一座白得刺眼的城：@loc(白隼城:falcon_city, exterior)。塔顶那架巨弩盖着油布。
@note(读取第四章旗标：道德线、伙伴、葳恩的去留、阿尔蒂娜的第四拍)

## [hook] 白隼夫人

@loc(白隼厅:falcon_hall, interior, in=falcon_city) 摄政 @npc(「白隼夫人」罗薇娜:rowena, human, antagonist, age=44) 开价：替她守弩，换河湾封地。
@faction(白隼城:falcon_city, favours=heroic)
@faction(黑布帮:black_cloth, favours=evil)
@flag(met_regent)

## [side] 银枝使节

莉瑞娅从前的队长 @npc(「银枝使节」薇洛:willow, elf, envoy, age=140) 来城里谈和。和解、停战、决裂，或者拉莉瑞娅倒戈。
@moral(d6, good=2, grey=2, evil=2)

## [side] 档案馆

@npc(「老学士」黑瑟:hesse, human, hidden_villain, age=66) 是织主。大火里救米拉，还是救账本。
@moral(d6, good=2, grey=2, evil=2)

## [side] 晨曦堂

阿尔蒂娜的心结：十一年前守夜那晚，@npc(「堂主」塞巴德:sebald, human, fallen_priest, age=62) 在她的茶里放了两倍的缬草根。告白之夜或堕落之夜，均可拒绝、换成守夜或陪她跪着。
@nsfw(romance, slow_burn_payoff; with=阿尔蒂娜; mechanic=choice; intensity=2)
@moral(d6, good=2, grey=2, evil=2)

## [side] 混血巷

葳恩长大的地方：洗衣盆、铁钩、门框上的刻痕；哥哥柯林。

## [side] 假面舞会

可选：察觉布防、与阿尔蒂娜跳舞、卡西安阳台上的一个吻、罗薇娜书房的权力游戏。
@nsfw(tease, kiss; with=卡西安; mechanic=check; intensity=1)

## [climax] 隼塔

英雄线砍断弩弦、撬下圣盘；恶徒线挡下精灵夜袭，开弦或篡位。输了不结束游戏。

## [resolution] 天亮

伙伴收尾（道德骰）；六种结局。
