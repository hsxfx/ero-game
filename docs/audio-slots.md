# 音频槽位规范（音乐 / 音效 / 氛围）

本文说明内容包如何声明、命名、挂接和填充音频，供音频工作者、写手和程序共同遵守。定稿音乐不必等：每个槽位在拿到正式文件前，运行时都会按配方即时合成占位音，游戏从第一天起就“有声音”，后续只需替换文件。

- 数据结构：[`packs/schema/audio-slots.schema.json`](../packs/schema/audio-slots.schema.json)（`ero-game.audio_slots/1`）
- 运行时：`runtime/scripts/pack/audio_resolver.gd`（解析槽位与钩子）、`runtime/scripts/audio/audio_synth.gd`（占位音合成）、`runtime/scripts/autoload/audio_bus.gd`（混音器）、`runtime/scripts/ui/settings_panel.gd`（设置界面的「音频」一节）
- 工具：`tools/audio-pipeline/audio.mjs`（状态、检查、入库、署名）、`runtime/tools/render_audio.gd`（把占位音导出成 WAV 试听）

## 1. 红线：版权

1. **只收可再分发的音频。** 允许的许可只有：`CC0-1.0`、`CC-BY-4.0`、`CC-BY-3.0`、`OGA-BY-3.0`、`original`（本项目成员原创，随仓库发布）。工具和运行时都会拒绝其他许可。
2. **禁止**：商业歌曲、游戏/动画/影视原声（包括“翻弹”“改编”）、来源不明的下载、只许个人使用或禁止再分发的“免版税”素材、`CC-BY-NC` / `CC-BY-ND` 等非商用或禁止演绎的许可。
3. 每个文件都必须在 `license` 里写明作者；非原创还必须写来源网址 `source_url`，以便任何人复核。CC BY 系列会自动写进 `audio/CREDITS.md` 署名表。
4. 用 AI 工具生成的音频，只有在该工具条款允许再分发时才可以标 `original`，并在 `modified` 里写明工具名；拿不准就不要入库。
5. `brief` 里不要写“像某某曲子”。描述情绪、乐器和速度即可。

找素材时优先看明确标注 CC0 的来源（例如 OpenGameArt 按 CC0 筛选、Freesound 按 CC0 筛选、Kenney 音效包），下载页面的网址就是 `source_url`。

## 2. 文件位置

```
packs/<pack_id>/audio/
  audio_slots.json   # 槽位 + 钩子（本文 §3、§4）
  CREDITS.md         # 署名表，由工具生成，不要手改
  bgm/               # scene_bgm、combat_bgm 文件
  ambience/          # intimate_ambience 文件
  sfx/               # ui_sfx 文件
```

游戏数据（节点、遭遇、章节）**不写音频文件路径**，也不需要改剧本文件：哪一刻放哪首曲子，全部由 `audio_slots.json` 里的钩子决定。

## 3. 槽位

### 3.1 类型

| 类型 | 用途 | 播放方式 | 文件建议 |
| --- | --- | --- | --- |
| `scene_bgm` 场景音乐 | 标题、章节地图、各场景 | 音乐总线，循环，切换时淡入淡出约 1.2 秒 | 60–150 秒，可无缝循环；响度约 −16 LUFS |
| `combat_bgm` 战斗音乐 | 进入战斗时替换场景音乐，战斗后回到场景音乐 | 音乐总线，循环，0.4 秒快切 | 45–120 秒，可无缝循环；响度约 −15 LUFS |
| `intimate_ambience` 亲密氛围 | 成人亲密场景（`intimate` 节点）的氛围底 | 氛围总线，叠在场景音乐之上循环播放，场景音乐自动压低约 9 dB | 60–180 秒，可无缝循环；响度约 −20 LUFS；**不要人声呻吟**，以垫音、环境声为主 |
| `ui_sfx` 界面音效 | 按键、掷骰、胜利、败退 | 音效总线，单次播放 | 0.05–3 秒；峰值不超过 −3 dBFS；首尾不要有空白 |

文件格式：`.ogg`（Ogg Vorbis，首选）或 `.mp3`，44.1 kHz，立体声或单声道均可。Godot 运行时不能在运行中读取 WAV，所以不要提交 WAV。

### 3.2 槽位 id 与文件名

- 槽位 id：`<主体>.<类型>[.<变体>]`，例如 `silverbranch_tavern.scene_bgm.night`。全部小写、下划线。
- 文件名：`<目录>/<主体>__<类型>[__<变体>]__v<N>.<扩展名>`，例如 `bgm/silverbranch_tavern__scene_bgm__night__v1.ogg`。`audio.mjs pick` 会自动命名并递增版本号。
- 回退顺序：精确 id → 不带变体的 id → 同主体同类型的任一可用文件 → 该槽位的占位音。本包没有的槽位，会沿“接续的上一章”继续查找（见 §6）。

### 3.3 字段

| 字段 | 必填 | 说明 |
| --- | --- | --- |
| `id` / `subject` / `type` | 是 | 见上；`subject`、`type` 必须与 id 一致 |
| `status` | 是 | `needed`（还没有文件，播放占位音）→ `candidate`（文件待审）→ `selected`（定稿，必须有 `file`） |
| `label` | 是 | 玩家可见的中文曲名，显示在设置界面「音频」一节的“正在播放”里 |
| `file` | 定稿时 | `audio/` 下的相对路径 |
| `license` | 有文件时 | `{spdx, author, source_url, title, modified}`，规则见 §1 |
| `brief` | 建议 | 给音频工作者的需求：`mood` 情绪、`instruments` 乐器、`tempo_bpm` 速度、`length_s` 长度范围、`notes` 备注 |
| `placeholder` | 建议 | 占位音配方（§5）；不写则按类型用默认配方 |
| `volume_db` | 否 | 该曲目的音量修正（−40 到 +6），用来对齐不同来源的响度 |
| `loop` | 否 | 默认音乐与氛围循环、音效不循环 |

## 4. 钩子：什么时候放什么

`hooks` 是一个列表，每项 `{on, slot, ...}`。`slot` 必须指向本包或上游章节里声明过的槽位。

| `on` | 额外字段 | 触发时机 | 允许的槽位类型 |
| --- | --- | --- | --- |
| `title` | — | 标题画面 | `scene_bgm` |
| `map` | `chapter` | 回到章节地图（场景结束、读档、进入章节） | `scene_bgm` |
| `node` | `nodes`（精确 id 列表）或 `prefix`（id 前缀） | 进入剧情节点 | `scene_bgm`、`combat_bgm` |
| `background` | `background`（背景美术槽位 id 前缀） | 进入背景匹配的节点 | `scene_bgm` |
| `combat` | `encounter`（可省略） | 战斗开始；省略 `encounter` 的是本包默认战斗曲 | `combat_bgm` |
| `intimate` | `nodes`（可省略） | 进入亲密节点；省略 `nodes` 的对本包所有 `intimate` 节点生效 | `intimate_ambience` |
| `ui` | `event`：`click` / `dice` / `victory` / `defeat` / `advance` / `intermission` / `shop` / `coin` / `hit` / `miss` / `transition` | 按任意按钮 / 检定或道德骰 / 战斗胜利 / 战斗失败或认输 / 对话推进 / 打开幕间 / 打开商店 / 买卖成交 / 命中 / 未命中 / 场景切换 | `ui_sfx` |

节点音乐的优先级：精确 `nodes` → 最长的 `prefix` → 最长的 `background` 前缀。都不匹配时**继续播放当前曲目**（不会突然静音）。所以最省事的写法是按背景挂：`"background": "tavern_interior.scene_bg"` 同时覆盖白天和 `…scene_bg.night`，再单独给 `tavern_interior.scene_bg.night` 挂夜曲即可（最长前缀优先）。

战斗结束后，下一个剧情节点会自动回到战斗前的场景音乐。离开亲密节点时氛围音淡出，场景音乐恢复原音量。

## 5. 占位音配方

没有文件的槽位，运行时用 `placeholder` 即时合成一段短循环（确定性：同一槽位每次听起来一样；循环首尾相位连续，不会“咔哒”）。这些占位音是本项目原创代码生成，不涉及任何第三方素材。

| `preset` | 适合 | 主要参数 |
| --- | --- | --- |
| `silence` | 需要“静场”的槽位 | `seconds` |
| `pad` | 场景音乐（铺底和声） | `root_hz` 根音频率、`mode`（`major` 大调 / `minor` 小调）、`seconds`（1–30）；可选 `progression` 和弦进行 |
| `lute` | 酒馆、渔村、夜泊等有“人味”的场景 | 拨弦琶音：`root_hz`、`mode`、`bpm`、`progression`（默认 `[1, 4, 5, 1]`）、`seconds` |
| `drone` | 地窖、废墟、走私船、神殿等压抑或肃穆的场景 | 低音长音：`root_hz`、`tension`（`0` 纯五度 / `1` 小二度摩擦 / `2` 三全音）、`seconds` |
| `bells` | 灯塔、沉钟、神殿等空旷神秘的场景 | 稀疏钟声：`root_hz`、`mode`、`strikes` 每轮敲击次数、可选 `notes`（半音列表）、`seconds` |
| `pulse` | 战斗音乐 | `root_hz`、`mode`、`bpm`、`style`（`drive` 每拍底鼓 / `war` 战鼓与通鼓 / `tense` 压低和声与十六分滴答）、`seconds` |
| `noise_bed` | 风声、水声、人声嘈杂等环境底 | `color`（`dark` / `bright`）、`swells` 每轮起伏次数、`seconds` |
| `warm_bed` | 亲密氛围 | `root_hz`、`breaths` 每轮呼吸起伏次数、`heartbeat_bpm`（0 为关闭心跳）、`seconds` |
| `blip` | 按键音 | `root_hz`、`ms` |
| `dice` | 掷骰 | `clicks` 次数、`ms` |
| `chime` | 胜利 / 败退 | `root_hz`、`notes`（相对根音的半音列表，如 `[0, 4, 7, 12]` 上行、`[7, 3, 0]` 下行） |

所有配方都可加 `gain`（0–1，默认 0.5）。

**和弦进行** `progression`：用所选调式的级数（1–7）写，如大调 `[1, 4, 5, 1]`（I–IV–V–I）、`[1, 6, 4, 5]`；小调 `[1, 6, 7, 1]`。每个和弦平均分配循环时长，最后一个和弦会过渡回第一个，所以循环点正好落在换和弦处。

**环境层** `bed`：任何循环配方都可以叠一层环境声，`bed_level`（0–1，默认 0.35）控制音量。

| `bed` | 声音 | 常用于 |
| --- | --- | --- |
| `fire` | 柴火噼啪 | 酒馆夜晚、烛光场景 |
| `crowd` | 人声嘈杂 | 白天酒馆、收费站、水手酒馆 |
| `wind` | 起伏的风 | 城门、崖顶、灯塔 |
| `river` | 流水 | 渡口、河边 |
| `surf` | 海浪起落 | 港口、海岛、船上 |
| `drip` | 带回声的滴水 | 地窖、沉没的大殿 |
| `rain` | 雨声 | 雨夜场景 |

挑配方时先读槽位 `brief` 里的情绪和乐器：同一章里不同场景尽量用不同的 `preset` + `bed` 组合，玩家切换场景时能立刻听出变化（`runtime/tests/test_audio.gd` 会检查每章至少三种组合）。`bpm` 可以照抄 `brief.tempo_bpm`；`lute` 的 `seconds` 取能整除小节的长度（如 96 bpm、4 个和弦用 10 秒）听起来最自然。

试听占位音：

```bash
godot --headless --path runtime -s res://tools/render_audio.gd -- --pack=../packs/ch01_elven_border_tavern --out=/tmp/audio
```

## 6. 章节继承

接续上一章的内容包（`manifest.start.carry.from_pack`）会继承上一章的音频：本包没声明的槽位、没挂的钩子（例如界面音效、默认战斗曲）都沿链向上查找。银枝是第三章 → 第二章 → 第一章；暗红王座十八个分幕最多向上走二十四层，所以序章的场景 BGM 能被终局继承。界面音效只需在第一章声明一次；某章想换掉，只要在本章声明同名槽位或挂新的钩子。

上游章节里已有正式文件、而本章同名槽位还只是占位时，播放上游的正式文件。

## 7. 填槽流程（音频工作者）

1. 看需求：`node tools/audio-pipeline/audio.mjs status packs/<pack>`，列出每个槽位的状态、占位配方、被几个钩子使用。`brief` 是具体需求。
2. 制作或寻找素材，导出为 `.ogg`，按 §3.1 处理循环点和响度。
3. 入库：

   ```bash
   node tools/audio-pipeline/audio.mjs pick packs/<pack> <槽位id> <文件.ogg> \
     --license CC0-1.0 --author "作者名" --source "https://素材页面" --title "原曲名" \
     --modified "裁剪为 90 秒并做了循环点" --status candidate
   ```

   工具会把文件复制到 `audio/bgm|ambience|sfx/` 下并规范命名、写入 `license`、刷新 `CREDITS.md`。许可不合规会直接拒绝。原创作品用 `--license original`，可不填 `--source`。
4. 进游戏听：顶栏或标题画面的「设置」→「音频」里能看到“正在播放”的中文曲名；仍是占位音的会标“（占位音）”。
5. 定稿时把 `status` 改为 `selected`（或用 `--status selected` 重新 pick），检查：

   ```bash
   node tools/audio-pipeline/audio.mjs check packs/<pack>
   python3 packs/schema/validate_pack.py packs/<pack>
   ```

6. 提交 PR。CI 会跑音频检查、结构校验、运行时单元测试和每个内容包的冒烟测试（冒烟测试要求：有音频声明的包必须真的播放过音乐，打过仗的必须放过战斗曲）。

## 8. 给写手和程序

- **加新场景**：通常不用碰音频——用已有背景就自动套用该背景的音乐。新背景要配新曲子时，在 `audio_slots.json` 加一个 `needed` 槽位（写好 `label`、`brief`、`placeholder`）和一条 `background` 钩子。
- **某个节点要特别的曲子**：加 `{"on": "node", "nodes": ["节点id"], "slot": "..."}`；整段场景用 `prefix`，如 `"prefix": "s07_blacktide__"`。
- **新遭遇战**：不挂钩子时用本包（或上游）的默认战斗曲；要专属战斗曲就加 `{"on": "combat", "encounter": "enc_xxx", "slot": "..."}`。
- 新增玩家可见的曲名同样要满足中文与字体覆盖检查（`tools/runtime-check/font_coverage.py`）。

## 9. 运行时混音

- 总线：`Music`（场景/战斗音乐）、`Ambience`（亲密氛围，送到 `Music`，所以跟随音乐音量）、`SFX`（界面与战斗音效）。
- **运行时音效目录** `runtime/audio/sfx/`：Kenney CC0 精选（Interface Sounds + RPG Audio），许可见 `runtime/audio/LICENSE.md`。暗红王座等没有 `audio_slots.json` 的包也走这套。内容包 `ui` 钩子只有在槽位 `status` 为 `selected` 且文件可用时才会盖过目录。
- 设置界面（顶栏或标题画面的「设置」）的「音频」一节：**音乐**、**音效** 两个滑条（0–100%）和 **静音** 开关，保存在本机 `user://audio_settings.cfg`，与存档无关。
- 静音作用于主总线；滑条为 0 时对应总线完全静音。

## 10. 当前覆盖（2026-12-11）

场景/战斗/氛围槽位目前仍为 `needed`（程序占位音）。界面、战斗与《暗红王座》分幕音效由运行时目录提供（Kenney CC0 拟音 + `AudioSynth` 风雨钟鸣；关键词见 `runtime/audio/sfx/cues.json`）。`packs/crimson_00_prologue/audio/` 按七个场景背景挂了占位 BGM，后续分幕沿链继承。第一章声明的 `click` / `dice` / `victory` / `defeat` 槽位仍可被银枝章节继承，有正式文件时覆盖目录。

| 内容包 | 场景音乐 | 战斗音乐 | 亲密氛围 | 界面音效 |
| --- | --- | --- | --- | --- |
| 第一章 银枝酒馆 | 酒馆白天 / 夜晚（标题、地图、酒馆各房间、后院、客房）、荆幕镇街巷（城门、广场、监牢、酒馆外）、酒窖与旧地道 | 地窖伏击（两场引导战）、通用遭遇战（默认，供后续章节继承） | 烛光低语（全部亲密节点） | 按键、掷骰、胜利、败退 |
| 第二章 灰烬渡口 | 渡口河风（地图、渡口、码头、驳船）、夜泊（夜码头、船舱）、收费站（收费站、仓库） | 仓库突袭（两场） | 河夜微澜 | 继承第一章 |
| 第三章 盐雾港 | 海雾（地图、港口、河口、旧码头）、断桅酒馆、灯塔、黑潮号船舱（含第七场景前缀） | 黑潮号夜袭（两场） | 海夜潮声 | 继承第一章 |
| 第四章 沉钟岛 | 潮间（地图、岛上、外海）、夜潮、崖顶神殿（神殿、崖边）、网村渔歌、沉没的中殿（含第七场景前缀） | 沉钟殿之战；恶徒线「钟税之路」继承第一章的通用遭遇战 | 潮汐钟语 | 继承第一章 |

之后的新章节按 §8 增加槽位与钩子即可；不声明时会自动继承前几章的界面音效与默认战斗曲。
