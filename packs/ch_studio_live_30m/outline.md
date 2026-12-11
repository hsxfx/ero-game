# 雾钟支线：沉船上的账簿（实时生成）
pack_id: ch_studio_live_30m
language: zh-CN
chapter: 4
level: 3
party_size: 2
tone: 港口黑色, 暧昧, 苦中带笑
themes: 旧账, 抉择
continues: ../ch03_saltmist_harbor
carry_party: wren
时长: 30分钟

## [hook] 码头上的旧账
@loc(雾钟码头:bell_docks, exterior) @npc(「秤砣」哈尔:hal, human, broker, age=46)
@companion(葳恩)
@faction(港务署:harbor_office, favours=heroic) @faction(黑潮帮:black_tide, favours=evil)
哈尔说沉船「白鸥号」里藏着一本账簿，上面记着半个港口的把柄。他要你替他捞上来，价钱好商量。
@check(insight medium, label=看看哈尔到底在怕什么)
@branch(title=账簿归谁; heroic/lawful: 答应交给港务署; evil/chaotic: 答应卖给黑潮帮)

## [side] 潜入白鸥号
@loc(白鸥号残骸:wreck, dungeon, in=bell_docks)
潮水退了一半，残骸里还有人先到一步。
@check(athletics medium, label=顶着暗流游进船舱)
@fight(medium, 黑潮帮打手 x2)

## [twist] 账簿上的名字
@loc(雾钟码头:bell_docks)
@npc(「秤砣」哈尔:hal)
账簿最后一页写着哈尔自己的名字——他欠的债比谁都多。
@nsfw(temptation; with=葳恩; mechanic=choice; intensity=2; framing=warm)
@moral(d6, good=2, grey=2, evil=2)

## [resolution] 雾散之前
@loc(雾钟码头:bell_docks)
@variant(heroic: 港务署的人接过账簿，哈尔低下了头。; evil: 黑潮帮的钱袋落在你手里，沉甸甸的。)
