extends RefCounted
## 每次探索在主机上固定地形和编成，后续预览和进入只读实例。

const ID := 3
const BACKDROP := "res://Assets/Backgrounds/Avg_bg_bg_deserttownD.png"
const BOSS := "PD6"
const DOMAIN := {"name": "枯泉闸", "depth": 2, "width": 3, "finalBattle": true}
const BOSS_RULE := "击败各区传奇战争幽灵。首次攻击呼叫破片U型，轰击前会标出房间；首次降至半血以下呼叫铁砧B型。铁砧在距离 1 内保护并修复友军。击毁、拉开距离或集中攻击本体均可。"
const LEVEL := {
	"id": ID, "name": "萨尔贡·长泉镇", "startingSand": 24, "coreHp": 24,
	"winOnSoldier": false, "slugDrop": false, "continuousMap": true,
	"rooms": [{"x": 1, "y": 1, "name": "镇外营地", "recruit": true, "tasks": []}],
	"difficulty": {
		"easy": {"desc": "传奇战争幽灵基础生命 25。"},
		"normal": {"desc": "地面主力生命 +1；幽灵基础生命 31。"},
		"hard": {"desc": "地面主力生命 +2；幽灵基础生命 37。"},
	},
}

const TEMPLATES := {
	"market": {"name":"集市伏击","kind":"战斗","color":Color("f4917d"),"pin":Vector2(0.25,0.30),
		"goal":"击败本区被标为目标的领队。","reward":{"t":"upgrade","n":3}},
	"well": {"name":"守住井口","kind":"占领","color":Color("7cdaca"),"pin":Vector2(0.755,0.283),
		"goal":"到井台占领「恢复汲水」一次。","task":"恢复汲水","reward":{"t":"heal","n":5}},
	"cache": {"name":"驿站储藏","kind":"藏品","color":Color("f3cd7d"),"pin":Vector2(0.28,0.73),
		"goal":"到行囊所在房间占领「开封行囊」一次。","task":"开封行囊","reward":{"t":"relic"}},
	"gate": {"name":"沙地补给","kind":"补给","color":Color("d2aeef"),"pin":Vector2(0.76,0.76),
		"goal":"到栈台占领「转运备用弹药」一次。","task":"转运备用弹药","reward":{"t":"ammo","draw":2,"upgrade":2}},
	"recruit": {"name":"驻点招募","kind":"招募","color":Color("a8d489"),"pin":Vector2(0.51,0.54),
		"goal":"到招募点占领「登记招募」一次。","task":"登记招募","reward":{"t":"recruit"}},
}
const EXPLORATION := {
	"keep_percent": 65,
	"types": {
		"market": {"initial":24, "minimum":7},
		"well": {"initial":24, "minimum":7},
		"cache": {"initial":24, "minimum":7},
		"gate": {"initial":24, "minimum":7},
		"recruit": {"initial":5, "minimum":1},
	},
}

const PATROLS := ["R1","R2","R4","PG3","PD1","PD3","R12"]
const ELITES := ["R3","R5","R6","R7","R8","R9","R10","R11","R13","PG4","PD2","PD4","PG5","PG6","PD5"]
const SMALL := ["mite","image","frag","anvil"]
const SPLIT_LIMIT := 6

# 各数组横向对应简单、普通、困难。生命值为难度基础之上的增量。
const DIFFICULTY_INDEX := {"easy":0, "normal":1, "hard":2}
const RELIC_POINTS := 2
const PRESSURE := [
	{"name":"巡逻", "score":0, "major_hp":[0,0,0], "boss_hp":[0,0,0], "air_hp":[0,0,0],
		"major_atk":0, "major_upgrade":0, "small_upgrade":0, "elite_chance":0},
	{"name":"戒备", "score":8, "major_hp":[0,0,0], "boss_hp":[0,0,0], "air_hp":[0,0,0],
		"major_atk":0, "major_upgrade":1, "small_upgrade":0, "elite_chance":35},
	{"name":"追猎", "score":16, "major_hp":[1,1,2], "boss_hp":[0,0,0], "air_hp":[0,0,0],
		"major_atk":1, "major_upgrade":1, "small_upgrade":1, "elite_chance":65},
	{"name":"围城", "score":30, "major_hp":[2,3,4], "boss_hp":[2,3,4], "air_hp":[0,1,1],
		"major_atk":1, "major_upgrade":2, "small_upgrade":1, "elite_chance":90},
]

static func initial_weights() -> Dictionary:
	var weights := {}
	for template: String in EXPLORATION.types:
		weights[template] = EXPLORATION.types[template].initial
	return weights

static func roll_template(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0
	for weight: int in weights.values():
		total += weight
	var ticket := rng.randi_range(0, total - 1)
	for template: String in EXPLORATION.types:
		ticket -= int(weights[template])
		if ticket < 0:
			return template
	return ""

static func reduce_weight(weights: Dictionary, template: String) -> void:
	var retained := floori(int(weights[template]) * int(EXPLORATION.keep_percent) / 100.0)
	weights[template] = maxi(retained, int(EXPLORATION.types[template].minimum))

static func growth_score(cards: int, base_cards: int, relics: int, seats: int) -> int:
	@warning_ignore("integer_division")
	return maxi(0, cards - base_cards + RELIC_POINTS * relics) / maxi(1, seats)

static func target_stage(score: int) -> int:
	for stage in range(PRESSURE.size() - 1, 0, -1):
		if score >= int(PRESSURE[stage].score):
			return stage
	return 0

## 当次结清达标即升一档，成长分下降时可直接回落。
static func next_stage(stage: int, score: int) -> int:
	return mini(stage + 1, target_stage(score))


static func enemy_stats(base: Dictionary, key: String, stage_index: int, difficulty: String) -> Dictionary:
	var stage: Dictionary = PRESSURE[stage_index]
	var mode: int = DIFFICULTY_INDEX.get(difficulty, 0)
	var major := not SMALL.has(base.role)
	var hp_bonus := 0
	if key == BOSS:
		hp_bonus = mode * 6 + int(stage.boss_hp[mode])
	elif major:
		hp_bonus = mode + int(stage.major_hp[mode])
	elif base.role in ["frag", "anvil"]:
		hp_bonus = int(stage.air_hp[mode])
	var attack := int(base.atk)
	if attack > 0 and major:
		attack += int(stage.major_atk)
	return {"hp": int(base.hp) + hp_bonus, "atk": attack,
		"upgrade": int(base.upgrade) + int(stage.major_upgrade if major else stage.small_upgrade)}

static func _stage_description(stage: int, mode: int) -> String:
	var data: Dictionary = PRESSURE[stage]
	match stage:
		1:
			return "主力升级值 +%d，新揭示节点 %d%% 精英领队" % [data.major_upgrade, data.elite_chance]
		2:
			return "地面主力生命 +%d，主力普攻 +%d，升级值 +%d，新揭示节点 %d%% 精英领队、集市增护卫" % [
				data.major_hp[mode], data.major_atk, data.major_upgrade, data.elite_chance]
		3:
			var air := "、援机 +%d" % data.air_hp[mode] if data.air_hp[mode] > 0 else ""
			return "生命地面主力 +%d、幽灵 +%d%s，主力普攻 +%d，升级值主力 +%d、其余 +%d，新揭示节点 %d%% 精英领队、每区两敌" % [
				data.major_hp[mode], data.boss_hp[mode], air, data.major_atk,
				data.major_upgrade, data.small_upgrade, data.elite_chance]
	return "初始数值，普通巡逻"

static func forecast(state: Dictionary, difficulty := "normal") -> String:
	var stage: int = state.pressure_stage
	var mode: int = DIFFICULTY_INDEX.get(difficulty, 0)
	var current := "%s · %s。\n上次结算：升级区 %d 张，开局 %d 张，藏品 %d 件，席均成长 %d。" % [
		PRESSURE[stage].name, _stage_description(stage, mode), state.pressure_cards, state.pressure_base_cards,
		state.pressure_relics, state.pressure_score]
	current += "\n每多一张角色升级牌计 1 点，每件藏品计 %d 点。扣除开局牌量后按参战席数均分，向下取整，最低 0。节点内锁定敌档。" % RELIC_POINTS
	if state.mode == "boss":
		return current + "\n枯泉闸沿用入场档位。"
	if stage >= PRESSURE.size() - 1:
		return current + "\n围城为最高档。后续普通节点结清时可随队伍成长回落。"
	var next: Dictionary = PRESSURE[stage + 1]
	return "%s\n本次节点结清时成长达到 %d 即升至%s · %s，结算后立刻作用于下一个节点，每次最多升一档。" % [
		current, next.score, next.name, _stage_description(stage + 1, mode)]

static func encounter(template: String, id: int, run_seed: int, stage: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d/%d/%s" % [run_seed, id, template]).hash()
	var flank := rng.randi_range(0, 1) == 1
	var rooms := [{"x":1,"y":1,"name":"入口","recruit":true},{"x":2,"y":1,"name":"露天沙道"},{"x":3,"y":1,"name":"岗哨"}]
	if flank:
		rooms.append_array([{"x":1,"y":2,"name":"侧巷"},{"x":2,"y":2,"name":"仓廊"}])
	var target := (4 if flank else 1)
	var guard := 2 if flank else 1
	var patrol_state := rng.state
	var elite := stage > 0 and rng.randf() < float(PRESSURE[stage].elite_chance) / 100.0
	if not elite:
		# A failed elite roll leaves the seeded patrol leader unchanged.
		rng.state = patrol_state
	var pool := ELITES if elite else PATROLS
	var lead: String = pool[rng.randi_range(0, pool.size() - 1)]
	var companion := ""
	if template == "well":
		if flank:
			companion = "PS4"
		elif stage == 0:
			lead = "R1"
	if template == "gate":
		companion = "PS2"
	if template == "market" and stage == 2:
		companion = "PG3"
	if template == "cache":
		target = 3 if flank else 0
	if stage >= 3 and companion == "":
		companion = "PG4"
	var landmark: Dictionary = TEMPLATES[template]
	var formation := [lead]
	rooms[guard]["spawns"] = [{"key":lead,"tag":"node_target" if template == "market" else ""}]
	if companion != "":
		var rear := 1 if guard == 2 else 2
		rooms[rear]["spawns"] = [companion]
		formation.append(companion)
	if template != "market":
		rooms[target].name = {"well":"井台","cache":"驿站行囊","gate":"栈台","recruit":"招募点"}[template]
		rooms[target]["tasks"] = [{"id":template,"name":landmark.task,"need":1,"nodeGoal":true}]
	return {"id":id,"template":template,"done":false,"rooms":rooms,"formation":formation,"reward":landmark.reward.duplicate(true),
		"reveal_tier":stage,"route":"侧巷" if flank else "直街",
		"danger":"高" if pool == ELITES or stage >= 3 else ("中" if companion != "" else "低")}

static func valid_option(state: Dictionary, option: int) -> bool:
	if state.get("mode") != "map":
		return false
	if option == 0:
		return int(state.balance) > 0
	return state.nodes.has(option) and not state.nodes[option].done

static func automatic_option(state: Dictionary) -> int:
	for id in state.nodes:
		if valid_option(state, id):
			return id
	return 0
