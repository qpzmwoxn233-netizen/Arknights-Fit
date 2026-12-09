extends RefCounted
## 词条来自当前展示的文案、能力标签、以及实际状态；不依赖阵营或具体角色 ID。

const TERMS := {
	"召唤物": "不占前线上限，不能装备藏品，也不享受以角色为对象的藏品加成。可按花色调度，同名召唤物共享升级区。两类召唤物实际受伤或失去 HP，都扣除核心 HP。",
	"实体召唤物": "可以被敌人追击和选为攻击目标。实际受到的伤害由共享核心 HP 承担。",
	"虚构召唤物": "不会被敌人选为攻击目标，但仍可被无指定目标的范围伤害波及。实际受到的伤害由共享核心 HP 承担。",
	"易伤": "受到的每次伤害增加易伤层数，随后结算缓冲与防护。全息摄像施加的易伤持续本轮。",
	"警戒": "龙门外环的初始敌人未警戒时不行动、不升级。实际受到伤害，或有干员、实体召唤物进入距离 1 格内时，敌人永久进入警戒；本轮敌方行动队列已建立时，要等下轮才行动。",
	"清场": "灰闸在预告时固定房间和基础伤害，下次结算时打击标记区内最靠近预告起点的可选单位（干员或实体召唤物）。半血预告最多打两个不同房间，每个房间至多一名。离开标记区可以躲避；伤害受缓冲和防护减免。",
	"高能战术": "发动时弃置升级区中满足 CD 的一组牌，再结算战术。",
	"限定战术": "这一战术每局只能发动一次。",
	"永恒": "该能力已激活的效果本局保留；白金的无限升级保留曾达到的最高层数。",
	"无限统领": "出牌阶段可以重复发动，每次独立核对 CD、支付与其他发动条件。",
	"浮游引擎": "虚构召唤物。每次我方回合结束伤害范围内的敌人并增加一次受损进度；第三次触发后摧毁。",
	"共享升级区": "共同使用同一批升级牌；角色仍独立判定能力，装备不共享。",
	"无限升级": "升级区每多凑齐一组互不共用牌的 CD，就再激活一份效果。",
	"前置能力": "即使本能力已经凑齐 CD，也要等指定的前置能力激活后才生效。",
	"所属花色": "打出该花色的调度牌可调度此单位；某些能力或装备会追加所属花色。",
	"基础行动": "攻击、移行与占领。待机可放弃此次行动；战术不是基础行动。",
	"攻击距离": "单位可以攻击的最大距离。部分能力会对特定目标改变这个上限。",
	"距离": "两个格子间的最短通行距离。同格为 0；跨层要经过楼层通道。",
	"攻击力": "单位攻击的基础数值，还会受力量、能力和藏品影响。",
	"前线上限": "能同时招募到战场的常规我方角色数量；明确写着不计入的单位不占名额。",
	"弧光单元": "格雷伊施加的标记，场上最多一个。我方回合结束时造成伤害；受到非弧光伤害后转移给另一名随机敌人，每次成功转移永久增加 1 点弧光伤害。",
	"核心能力": "招募干员时会给它对应的一组升级牌，以满足核心能力的 CD。",
	"升级值": "敌方行动完成后，每个敌人按自身升级值抽取升级牌。",
	"升级区": "存放单位的升级牌，供判定能力 CD；装备类藏品共用持有者的升级区。",
	"调度区": "存放我方手牌的区域。",
	"调度牌": "调度区中的手牌。通常需与弃牌堆顶同点数或同花色才可打出。",
	"升级牌": "放入角色或非装备藏品的升级区，用来凑齐 CD。",
	"战术": "已激活的战术可在该角色调度时选择发动，按自身文案结算。",
	"统领": "已激活的统领可在出牌阶段主动发动；每个统领在当前出牌阶段有次数限制。",
	"专属": "效果适用于这项专属能力所指定的角色。",
	"被动": "能力激活后持续生效，或在指定时机自动触发，不必作为战术发动。",
	"核心 HP": "我方角色共享的生命值；降为 0 时战斗失败。",
	"失去 HP": "直接扣除生命值，不经过防护或缓冲，也不算受到伤害。",
	"HP": "生命值。敌人各自拥有 HP；我方多名角色共享核心 HP。",
	"操控": "这一步由玩家主动选择，即使只有一个合法选项也不会自动替选。",
	"移行": "基础行动之一，通常移动一格；向后移行会转向，跨层不改变朝向。",
	"移动": "单位位置发生改变的统称；能力造成的位移不一定算作基础行动「移行」。",
	"击退": "按能力指定的方向把敌人推离当前位置；不能穿过封锁或越出地图。",
	"占领": "在单位所在房间选择任务并推进进度，达到需求后结算奖励。",
	"调度": "打出的牌触发符合花色的角色行动，由这些角色依次执行。",
	"力量": "每层为伤害增加 1；负力量会降低伤害。本轮的力量会在下轮重置。",
	"防护": "每层抵挡 1 点伤害，随后消耗；在所属阵营回合开始时清空。",
	"缓冲": "有缓冲时先消耗 1 层抵消整次伤害，再考虑防护。",
	"点燃": "施加时立即结算等于当前点燃层数的无来源伤害，缓冲与防护可抵消。",
	"中毒": "中毒单位在所属回合结束时，受到等于中毒层数的伤害。",
	"终止": "该单位停止执行本回合尚未执行的后续行动。",
	"招募位域": "用于招募角色登场的房间，某些能力或藏品会引用该房间。",
	"CD": "能力的升级条件。升级区的牌满足指定的点数、花色或数量等条件时，能力激活。",
}

const ALIASES := {"高能": "高能战术", "限定": "限定战术", "失去HP": "失去 HP",
	"攻击范围": "攻击距离", "防护层数": "防护"}
const FLAGS := {"core": "核心能力", "passive": "被动", "command": "统领", "exclusive": "专属",
	"high": "高能战术", "limited": "限定战术", "unlimited": "无限升级", "prereq": "前置能力", "eternal": "永恒", "repeatCommand": "无限统领"}
const STATUS := {"str": "力量", "shield": "防护", "buffer": "缓冲", "burn": "点燃", "poison": "中毒", "vulnerable": "易伤"}

static func _read_text(value, seen: Dictionary) -> void:
	if value is Array:
		for line in value:
			_read_text(line, seen)
		return
	if not value is String:
		return
	# 同一个词位取最长匹配，例如「调度区」不额外命中「调度」。其他句子里的词仍可独立命中。
	var i := 0
	while i < value.length():
		var match_word := ""
		var term := ""
		for group in [TERMS, ALIASES]:
			for word: String in group:
				if word.length() > match_word.length() and value.substr(i, word.length()) == word:
					match_word = word
					term = word if group == TERMS else String(ALIASES[word])
		if term == "":
			i += 1
		else:
			seen[term] = true
			i += match_word.length()

static func collect(unit: Dictionary, extra_text: Array = []) -> PackedStringArray:
	var def: Dictionary = unit.get("def", unit)
	var seen := {}
	var summon := Game.summon_label(def)
	if not summon.is_empty():
		seen[summon] = true
		seen["召唤物"] = true
	_read_text(def.get("desc", def.get("description", "")), seen)
	_read_text(extra_text, seen)
	for section in ["actions", "abilities"]:
		for ab in def.get(section, []):
			_read_text(ab.get("desc", ""), seen)
			for flag in FLAGS:
				if ab.get(flag, false):
					seen[FLAGS[flag]] = true
			if ab.get("tactic", false) and not (ab.get("command", false) or ab.get("high", false) or ab.get("limited", false)):
				seen["战术"] = true
			if section == "abilities" and ab.has("cd"):
				seen["CD"] = true
	for stat in STATUS:
		if int(unit.get(stat, 0)) != 0:
			seen[STATUS[stat]] = true
	if unit.get("arc") != null:
		seen["弧光单元"] = true
	return PackedStringArray(seen.keys())
