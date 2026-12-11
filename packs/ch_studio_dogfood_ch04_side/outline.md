# 沉钟岛支线：雾角灯塔
pack_id: ch_studio_dogfood_ch04_side
language: zh-CN
chapter: 5
level: 2
party_size: 3
tone: 阴冷, 暧昧, 苦中带笑
themes: 第四章的余波, 守约
continues: ../ch04_sunken_bell
carry_party: wren
时长: 30分钟

## [hook] 熄灭的灯塔
@loc(雾角灯塔:foghorn_light, exterior) @npc(「守灯人」欧丝:ose, human, lighthouse_keeper, age=38)
@companion(葳恩)
@faction(沉钟岛渔会:fishers, favours=heroic) @faction(潮主残党:tide_remnant, favours=evil)
灯塔三夜没亮，渔船不敢出海。欧丝说灯油被人换成了海水。
@check(investigation medium, label=闻一闻灯油里掺了什么)

## [side] 欧丝的骰子
@loc(雾角灯塔:foghorn_light)
@npc(「守灯人」欧丝:ose)
欧丝守了十年灯，闷得发慌，要和你掷一局骰子，输的人替对方守一夜灯。
@nsfw(tease; with=欧丝; mechanic=choice; intensity=2; framing=warm)

## [twist] 礁石下的货仓
@loc(黑礁货仓:reef_cache, dungeon, in=foghorn_light)
潮主的残党把灯油藏在礁石下，卖油的钱买通了渔会里的人。
@fight(medium, 潮主残党打手 x2)
@branch(title=货仓里的钱怎么办; heroic/lawful: 交给渔会，揭出内鬼; evil/chaotic: 把钱揣进自己口袋，让内鬼欠你一笔)

## [side] 妮克丝的条件
@loc(黑礁货仓:reef_cache)
@companion(妮克丝)
@requires(nyx_pact)
@path(evil)
妮克丝说她能让内鬼自己开口，只要你答应她一个条件。
@nsfw(bargain; with=妮克丝; mechanic=choice; intensity=3; framing=dark)

## [resolution] 灯又亮了
@loc(雾角灯塔:foghorn_light)
@companion(葳恩)
灯塔重新亮起的那一夜，葳恩在塔顶等你。
@nsfw(tender; with=葳恩; mechanic=choice; intensity=2; framing=warm)
@variant(heroic: 渔船一艘接一艘出了港。; evil: 内鬼每个月都会把一袋钱放在灯塔门口。)
