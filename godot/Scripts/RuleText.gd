class_name RuleText extends RefCounted
## 自动生成：tools/gen_ruletext.js ← tools/notion_colors.json（来自 Notion 原文的颜色标注）
## 关键词 → 颜色，用于在描述文本里还原规则书的高亮
const KEYS := [
	["◆18【古堡的子嗣】", "6fb4ff"],
	["◆4【桂花杯：识梅】", "6fb4ff"],
	["◆5【桂花杯：方窥】", "6fb4ff"],
	["◆6【桂花杯：桃染】", "6fb4ff"],
	["◆7【桂花杯：墨黑】", "6fb4ff"],
	["②【高操控式短铳管】", "6fb4ff"],
	["③【高速尖头源石弹】", "6fb4ff"],
	["⑤-S【跃步连环斩】", "b98cff"],
	["【任务：救助伤员】", "e8c46a"],
	["【任务：摘取果实】", "e8c46a"],
	["【无限任务：唤醒】", "e8c46a"],
	["◆13【复得之轮】", "6fb4ff"],
	["◆14【悲伤的红】", "6fb4ff"],
	["◆19【厄运火杆】", "6fb4ff"],
	["◆20【璀璨悲泣】", "6fb4ff"],
	["1-2【尘烟小径】", "6fb4ff"],
	["1-3【废墟街道】", "6fb4ff"],
	["1-5【落红之树】", "6fb4ff"],
	["①【电流源石权杖】", "6fb4ff"],
	["①【医用源石器械】", "6fb4ff"],
	["防护层数+100%", "5fc7c0"],
	["能力①【刀刃磨砺】", "6fb4ff"],
	["能力①【外壳硬化】", "6fb4ff"],
	["能力②【尖刺升级】", "6fb4ff"],
	["T10【险路恶敌】", "f28aa8"],
	["◆1【一串钱伥】", "6fb4ff"],
	["◆15【薄行囊】", "6fb4ff"],
	["◆2【天师锦囊】", "6fb4ff"],
	["◆3【襁褓白泽】", "6fb4ff"],
	["◆9【长明灯引】", "6fb4ff"],
	["①【前进者长枪】", "6fb4ff"],
	["①【制式拔刀剑】", "6fb4ff"],
	["②【电解性触碰】", "6fb4ff"],
	["②【治疗力提升】", "6fb4ff"],
	["④【芙蓉营养餐】", "6fb4ff"],
	["④【轻量化行军】", "6fb4ff"],
	["⑤-S【三连发】", "b98cff"],
	["攻击力+100%", "e2606b"],
	["能力②【连环斩】", "6fb4ff"],
	["行动①【突袭斩】", "b98cff"],
	["【敌人：士兵】", "e2606b"],
	["◆12【果腹】", "6fb4ff"],
	["◆16【药枚】", "6fb4ff"],
	["◆17【剑锤】", "6fb4ff"],
	["◆8【封神榜】", "6fb4ff"],
	["1-1【石棺】", "6fb4ff"],
	["①【棒球接力】", "6fb4ff"],
	["①【抛线钩爪】", "6fb4ff"],
	["①【轻型弩箭】", "6fb4ff"],
	["10◆【留春】", "6fb4ff"],
	["②【合金升级】", "6fb4ff"],
	["②【刻苦训练】", "6fb4ff"],
	["②【链式抓取】", "6fb4ff"],
	["②【战术翻滚】", "6fb4ff"],
	["②【支援号令】", "6fb4ff"],
	["③【电流互感】", "6fb4ff"],
	["③【动能加速】", "6fb4ff"],
	["③【矫捷身手】", "6fb4ff"],
	["③【壳状防御】", "6fb4ff"],
	["③【盈满活力】", "6fb4ff"],
	["③【指挥统领】", "6fb4ff"],
	["④【饭卡保管】", "6fb4ff"],
	["伤害+100%", "e2606b"],
	["挑战领域1-5", "f28aa8"],
	["行动①【撞击】", "b98cff"],
	["行动②【调动】", "b98cff"],
	["【弧光单元】", "f0a95e"],
	["【招募位域】", "b98cff"],
	["〖生命〗15", "5fc7c0"],
	["③【前突斩】", "6fb4ff"],
	["④【拔刀斩】", "6fb4ff"],
	["④【二连发】", "6fb4ff"],
	["④【静电场】", "6fb4ff"],
	["④【全垒打】", "6fb4ff"],
	["攻击距离-1", "e2606b"],
	["攻击距离+1", "e2606b"],
	["攻击距离+2", "e2606b"],
	["前线上限+1", "e8c46a"],
	["前置能力：④", "f0a95e"],
	["移动1~2格", "6fb4ff"],
	["造成等量伤害", "e2606b"],
	["〖攻击〗2", "e2606b"],
	["〖攻击〗3", "e2606b"],
	["〖升级〗2", "e8c46a"],
	["〖升级〗3", "e8c46a"],
	["〖生命〗8", "5fc7c0"],
	["①【炎息】", "6fb4ff"],
	["②【照烛】", "6fb4ff"],
	["不造成伤害", "e2606b"],
	["高能战术：", "f28aa8"],
	["攻击力+1", "e2606b"],
	["攻击力+2", "e2606b"],
	["攻击力+3", "e2606b"],
	["攻击力+4", "e2606b"],
	["攻击力+5", "e2606b"],
	["解锁1-4", "6fb4ff"],
	["限定战术：", "f28aa8"],
	["攻击距离", "e2606b"],
	["核心能力", "e8c46a"],
	["后备角色", "e8c46a"],
	["恢复HP", "5fc7c0"],
	["获得防护", "5fc7c0"],
	["距离≤1", "6fb4ff"],
	["距离≥2", "6fb4ff"],
	["力量层数", "f28aa8"],
	["前线上限", "e8c46a"],
	["伤害+1", "e2606b"],
	["无限升级", "e8c46a"],
	["移动1格", "6fb4ff"],
	["造成伤害", "e2606b"],
	["攻击力", "e2606b"],
	["恢复值", "5fc7c0"],
	["击败：", "e2606b"],
	["奖励：", "e8c46a"],
	["距离1", "6fb4ff"],
	["距离3", "6fb4ff"],
	["能力①", "f0a95e"],
	["伤害值", "e2606b"],
	["统领：", "e8c46a"],
	["需求：", "e8c46a"],
	["战术：", "f28aa8"],
	["点燃", "b98cff"],
	["调度", "e8c46a"],
	["防护", "5fc7c0"],
	["攻击", "e2606b"],
	["缓冲", "f28aa8"],
	["恢复", "5fc7c0"],
	["获得", "5fc7c0"],
	["击败", "e2606b"],
	["力量", "f28aa8"],
	["任务", "e8c46a"],
	["伤害", "e2606b"],
	["受到", "e2606b"],
	["跳跃", "6fb4ff"],
	["位置", "6fb4ff"],
	["移动", "6fb4ff"],
	["移行", "6fb4ff"],
	["以外", "6fb4ff"],
	["造成", "e2606b"],
	["占领", "e8c46a"],
	["招募", "e8c46a"],
	["终止", "e8c46a"],
	["转移", "6fb4ff"],
	["装备", "e8c46a"],
	["HP", "5fc7c0"],
]

## 能力的开头标签 → 颜色（与规则书一致：战术粉、被动紫、统领黄）
const TAGS := [
	["高能战术：", "f28aa8"],
	["限定战术：", "f28aa8"],
	["战术：", "f28aa8"],
	["被动：", "b98cff"],
	["统领：", "f0a95e"],
]

## 能力序号
const MARKS := ["①", "②", "③", "④", "⑤", "⑥", "⑦", "⑧", "⑨", "⑩"]

## 下标 → 序号字符
static func no(i: int) -> String:
	if i >= 0 and i < MARKS.size():
		return MARKS[i]
	return str(i + 1)

## 角色能力 5 不依赖个别数据中是否仍有旧的 exclusive 标记。
const ABILITY_FIVE_COLOR := Color("c9a2ff")
const S_MARK := "⑤-S"

static func is_s_ability(ab: Dictionary) -> bool:
	return ab.get("key", "") == "a5"

static func ability_name(ab: Dictionary) -> String:
	var name := String(ab["name"])
	return ab_title(4, name, true) if is_s_ability(ab) else name

static func ability_color(ab: Dictionary, fallback: Color) -> Color:
	return ABILITY_FIVE_COLOR if is_s_ability(ab) else fallback

static func ab_title(i: int, name: String, _exclusive: bool) -> String:
	var prefix := S_MARK if i == 4 else no(i)
	var bracket := name.find("【")
	if bracket >= 0 and name.ends_with("】") and (bracket == 0 or name[0] in MARKS or name.begins_with("5-S")):
		name = name.substr(bracket + 1, name.length() - bracket - 2)
	return prefix + "【" + name + "】"

## 能力 key 对应的序号（用于「前置 ④」），找不到返回空串
static func key_no(abilities: Array, key: String) -> String:
	var i := 0
	for a in abilities:
		if String(a.get("key", "")) == key:
			return no(i)
		i += 1
	return ""

## 一整行描述：开头标签加粗染色 →「操控」染黄加粗 → 其余走 mark()
static func desc_line(s: String) -> String:
	if s == "":
		return ""
	var head := ""
	var rest := s
	for t in TAGS:
		var k: String = t[0]
		if rest.begins_with(k):
			head = "[b][color=#" + String(t[1]) + "]" + k + "[/color][/b]"
			rest = rest.substr(k.length())
			break
	return head + _ctrled(rest)

## 把「操控」单独切出来染成加粗黄色，剩下的交给 mark()
static func _ctrled(s: String) -> String:
	var out := ""
	var i := 0
	var p := s.find("操控", i)
	while p >= 0:
		out += mark(s.substr(i, p - i)) + "[b][color=#f0a95e]操控[/color][/b]"
		i = p + 2
		p = s.find("操控", i)
	return out + mark(s.substr(i))

## 给一段纯文本加上 Notion 配色（返回 BBCode）
static func mark(s: String) -> String:
	if s == "":
		return ""
	var out := ""
	var i := 0
	var n := s.length()
	while i < n:
		var hit := ""
		var hex := ""
		for e in KEYS:
			var k: String = e[0]
			if i + k.length() <= n and s.substr(i, k.length()) == k:
				hit = k
				hex = e[1]
				break
		if hit != "":
			out += "[color=#" + hex + "]" + hit + "[/color]"
			i += hit.length()
		else:
			out += s.substr(i, 1)
			i += 1
	return out
