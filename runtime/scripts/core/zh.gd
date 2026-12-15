class_name Zh
extends RefCounted
## 简体中文术语表：所有玩家可见的规则名词都从这里取，保证全游戏用词一致。
## SRD 5.1 名词译名沿用常见中文 5e 译法。

const ABILITY := {
	"str": "力量", "dex": "敏捷", "con": "体质", "int": "智力", "wis": "感知", "cha": "魅力",
}

const SKILL := {
	"acrobatics": "杂技", "animal_handling": "驯兽", "arcana": "奥秘", "athletics": "运动",
	"deception": "欺瞒", "history": "历史", "insight": "洞悉", "intimidation": "威吓",
	"investigation": "调查", "medicine": "医药", "nature": "自然", "perception": "察觉",
	"performance": "表演", "persuasion": "游说", "religion": "宗教", "sleight_of_hand": "巧手",
	"stealth": "隐匿", "survival": "求生",
}

const CONDITION := {
	"blinded": "目盲", "charmed": "魅惑", "deafened": "耳聋", "frightened": "恐慌",
	"grappled": "受擒", "incapacitated": "失能", "invisible": "隐形", "paralyzed": "麻痹", "in_water": "落水",
	"petrified": "石化", "poisoned": "中毒", "prone": "倒地", "restrained": "束缚",
	"stunned": "震慑", "unconscious": "昏迷", "dodging": "闪避", "marked": "被标记",
	"exhaustion": "力竭",
}

const DAMAGE := {
	"acid": "强酸", "bludgeoning": "钝击", "cold": "寒冷", "fire": "火焰", "force": "力场",
	"lightning": "闪电", "necrotic": "黯蚀", "piercing": "穿刺", "poison": "毒素",
	"psychic": "心灵", "radiant": "光耀", "slashing": "挥砍", "thunder": "雷鸣",
}

const BRANCH := {"heroic": "英雄", "grey": "灰色", "evil": "邪恶"}

const PATH := {"heroic": "英雄", "decent": "正派", "pragmatic": "务实", "ruthless": "冷酷", "villainous": "恶徒"}

const ANCESTRY := {
	"human": "人类", "tiefling_bloodline": "魔裔血脉", "tiefling": "提夫林", "elf": "精灵", "wood_elf": "木精灵",
	"high_elf": "高等精灵", "half_elf": "半精灵", "dwarf": "矮人", "halfling": "半身人", "gnome": "侏儒",
	"half_orc": "半兽人", "dragonborn": "龙裔",
}

## Class-building tendency (ClassSystem): which skill track a character learns from.
const TRACK := {"good": "善途", "evil": "恶途", "neutral": "中立", "common": "通用"}

const CLASS := {
	"fighter": "战士", "ranger": "游侠", "barbarian": "野蛮人", "rogue": "游荡者", "cleric": "牧师", "bard": "吟游诗人",
	"wizard": "法师", "paladin": "圣武士", "sorcerer": "术士", "warlock": "邪术师", "druid": "德鲁伊", "monk": "武僧",
}

## Intimate-scene play-style tags shown on the dialogue plate. Unlisted tags (bookkeeping such as
## path_hero or afterglow_buff) stay hidden.
const TAG := {
	"consensual": "两情相悦", "playful": "嬉闹", "teasing": "挑逗", "flirt": "调情", "game": "游戏", "wager": "赌约",
	"competitive": "较劲", "dark": "黑暗", "conspiracy": "密谋", "power_play": "权力游戏", "corruption": "堕落",
	"criminal_lovers": "亡命鸳鸯", "rough": "粗野", "mutual_dominance": "互相征服", "exhibition": "展示", "dance": "舞蹈",
	"public": "公开", "ritual": "仪式", "overwhelm": "沉溺", "magic": "魔法", "tantric": "秘法", "endurance": "持久",
	"rivalry": "宿敌", "sparring": "切磋", "outdoors": "野外", "submission": "臣服", "praise": "赞美",
	"strength_contest": "角力", "strip_game": "脱衣赌局", "dominance": "支配",
	"mod_side": "附加", "mod_exhibition": "露出", "mod_discreet": "隐蔽", "mod_quest_tease": "办事撩拨",
	"mod_mid_task": "不停手", "mod_observed": "旁观", "mod_fondle": "爱抚", "mod_oral": "口",
	"mod_mark": "印记", "mod_clothes": "半褪", "mod_service": "侍奉",
	"fondle": "爱抚", "oral": "口", "mark": "印记", "clothes": "半褪", "service": "侍奉",
	"discreet": "隐蔽", "quest_tease": "办事撩拨", "mid_task": "不停手", "observed": "旁观",
}

const MODE := {"follow": "跟随", "attack": "进攻", "defend": "守护"}

const ROLE := {"tank": "坦克", "damage": "输出", "control": "控场", "support": "辅助", "healer": "治疗"}

const DURATION := {
	"permanent": "永久", "long_rest": "长休", "short_rest": "短休",
	"encounter": "本场战斗结束", "scene": "本场景结束",
}

const OUTCOME := {"victory": "胜利", "defeat": "战败", "surrender": "敌方投降", "yield": "认输", "death": "死亡"}

const STAT := {
	"charm": "魅惑", "stamina": "体力", "stamina_max": "体力上限", "hp": "生命值",
	"max_hp": "生命上限", "gold": "金币", "reputation": "声望", "moral_die": "道德骰", "d20": "检定骰", "temp_hp": "临时生命", "level": "等级", "charm_bonus": "魅惑加值",
}

const AXIS := {"good_evil": "善恶", "law_chaos": "秩序"}

const CREATURE_TYPE := {
	"humanoid": "类人生物", "beast": "野兽", "undead": "不死生物", "fiend": "邪魔",
	"fey": "精类", "monstrosity": "怪兽", "construct": "构装体", "elemental": "元素",
	"giant": "巨人", "dragon": "龙", "celestial": "天界生物", "aberration": "异怪",
	"ooze": "泥怪", "plant": "植物",
}

const MOD_KEY := {
	"check.all": "所有检定", "save.all": "所有豁免", "attack": "攻击检定", "damage": "伤害",
	"ac": "护甲等级", "initiative": "先攻", "moral": "道德骰", "spell_dc": "法术豁免难度",
	"reward.gold": "金币收入（%）", "reward.xp": "经验收入（%）",
}


static func ability(a: String) -> String:
	return str(ABILITY.get(a, a))


static func skill(s: String) -> String:
	return str(SKILL.get(s, s))


static func condition(c: String) -> String:
	return str(CONDITION.get(c, c))


static func damage(t: String) -> String:
	return str(DAMAGE.get(t, t))


static func branch(b: String) -> String:
	return str(BRANCH.get(b, b))


static func path(p: String) -> String:
	return str(PATH.get(p, p))


static func ancestry(a: String) -> String:
	return str(ANCESTRY.get(a, a.replace("_", " ")))


static func klass(c: String) -> String:
	return str(CLASS.get(c, c))


static func track(t: String) -> String:
	return str(TRACK.get(t, t))


static func mode(m: String) -> String:
	return str(MODE.get(m, m))


static func role(r: String) -> String:
	return str(ROLE.get(r, r))


static func duration(d: String) -> String:
	return str(DURATION.get(d, d))


static func outcome(o: String) -> String:
	return str(OUTCOME.get(o, o))


static func stat(s: String) -> String:
	if s in ABILITY:
		return ability(s)
	return str(STAT.get(s, s))


static func axis(a: String) -> String:
	return str(AXIS.get(a, a))


static func creature_type(t: String) -> String:
	return str(CREATURE_TYPE.get(t, t))


## Modifier keys like "skill.stealth", "save.dex", "check.cha", "moral.good_evil".
static func mod_key(k: String) -> String:
	if MOD_KEY.has(k):
		return str(MOD_KEY[k])
	var p := k.split(".")
	if p.size() == 2:
		match p[0]:
			"skill": return skill(p[1]) + "检定"
			"save": return ability(p[1]) + "豁免"
			"check": return ability(p[1]) + "检定"
			"moral": return "道德骰（%s）" % axis(p[1])
	return k


## "游说（魅力）" / "力量检定" / "敏捷豁免".
static func check_name(ability_id: String, skill_id: String, is_save: bool = false) -> String:
	if is_save:
		return ability(ability_id) + "豁免"
	if skill_id != "":
		return "%s（%s）" % [skill(skill_id), ability(ability_id if ability_id != "" else Srd.skill_ability(skill_id))]
	return ability(ability_id) + "检定"


## "+2" for a numeric modifier, "优势" / "劣势" for a mode modifier.
static func mod_amount(m: Dictionary) -> String:
	match str(m.get("mode", "")):
		"adv": return "优势"
		"dis": return "劣势"
		"": return Srd.fmt_mod(int(m.get("value", 0)))
	return str(m.mode)


## "自动存档" / "存档位 1".
static func slot(s: String) -> String:
	if s == "autosave":
		return "自动存档"
	if s == "autosave_risk":
		return "危险前自动存档"
	if s.begins_with("slot"):
		return "存档位 " + s.substr(4)
	return s


static func tags(list: Array) -> Array:
	return list.filter(func(t): return TAG.has(str(t))).map(func(t): return str(TAG[str(t)]))


static func ok(success: bool) -> String:
	return "成功" if success else "失败"
