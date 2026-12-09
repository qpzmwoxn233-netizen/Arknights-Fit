class_name Game
extends RefCounted
## 《无际纷争·拟合》规则引擎（game.js 的 GDScript 移植）

signal changed
signal log_added(entry: Dictionary)
signal ability_activated(ch: Dictionary, ab: Dictionary)
signal presentation(event: Dictionary)
signal other_seat_draw(slot: int, cards: Array)
signal run_ended(orundum: int, won: bool)

const Economy := preload("res://Scripts/RunEconomy.gd")
var run_lmd := 0
var run_orundum := 0
var _rewarded_enemies := {}
var _run_end_notified := false

# 仅用于识别演出所属棋盘；不参与寻路、发牌或任何判定。
var presentation_board := 0
var presentation_event_seq := 0
var presentation_seats: Dictionary = {}
var presentation_run_id := ""
var _seen_s_activations := {}
var solo_nickname := "默认档案"
var _kill_group_seq := 0
# Local to the rules authority. Keys identify a concrete unit, including its co-op seat.
var _voice_action_seq := 0
var _voice_actions := {}
var _voice_groups := {}
## Explicit mode flag; solo remains the default and follows unchanged rules.
var play_mode := "solo"
var coop_seats := 1
var coop_slots: Array = []
var coop_team := 0
var _coop_teams: Dictionary = {}
var _coop_relic_serial := 0
const SquadRules := preload("res://Scripts/SquadRules.gd")
# Session owns the hands. Game switches the live action/reward state by reference.
const TEAM_FIELDS := [
	"roster", "cognition_unlocked", "setup_choices", "relics", "first_recruit_key", "turn_flags",
	"shared_upgrade_enabled", "shared_upgrade_cards", "makiri_first_paid",
	"_refreshing_shared", "_shared_dirty",
	"makiri_heal_round", "makiri_dispatches", "used_limited", "used_tactic_types",
	"hand_discards_this_round", "assist", "pending", "modal", "pending_upgrades",
	"thaw_waiting", "choice_queue", "a5_queue", "dispatch_queue", "dispatch_progress", "current_rank", "arc_bonus",
]
var thaw_waiting: Array = []
var _rules_rng: RandomNumberGenerator
var _coop_card_id := 0
const CoopRules := preload("res://Scripts/CoopRules.gd")
const Longspring := preload("res://Scripts/Longspring.gd")
const COOP_LEVELS := [1, 2, Longspring.ID]

var longspring: Dictionary = {}
var longspring_goal_slot := -1
var _longspring_rewards: Array = []
var _longspring_upgrades: Dictionary = {}
var _longspring_held_counts: Dictionary = {}
var _longspring_rng: RandomNumberGenerator

const SUITS := ["S", "H", "D", "C"]
## 弃牌阶段要弃到几张（调度区手牌上限）
const HAND_LIMIT := 8
const ROUND_DRAW := 4
const DIFFICULTIES := ["easy", "normal", "hard"]
const DIFFICULTY_NAMES := {"easy": "简单", "normal": "普通", "hard": "困难"}
const DISPATCH_PROGRESS_TARGET := 3
const UNREACHABLE := 2147483647
const RANK_NAME := {1: "A", 2: "2", 3: "3", 4: "4", 5: "5", 6: "6"}
## 装备类藏品给装备者追加的所属花色：◆4~◆7 四件桂花杯
const RELIC_SUIT := {"r4": "C", "r5": "D", "r6": "H", "r7": "S"}

static var _uid := 0

var DATA: Dictionary = GameData.DATA
var LEVELS: Dictionary = GameData.DATA["LEVELS"]
## 当前关卡（默认切尔诺伯格，保持老调用方 {"level": 1} 的行为不变）
var LEVEL: Dictionary = GameData.DATA["LEVEL"]
var level_id := 1
var difficulty := "easy"

var round := 0
var core_max := 20
var core_hp := 20
var draw_deck: Array = []
var upg_deck: Array = []
var discard: Array = []
var hand: Array = []
var logs: Array = []
var relics: Array = []
var assist: Dictionary = {}
var hand_discards_this_round: Dictionary = {}
var used_tactic_types: Dictionary = {}
var makiri_first_paid := false
var makiri_heal_round := -1
var makiri_dispatches := 0
## 攻击后需要玩家「操控」选择后续效果时的队列
var choice_queue: Array = []
## 蛇屠箱⑤「甲板棒球双人联合赛」：待玩家选择「另一名角色」的等量防护队列
var a5_queue: Array = []
var enemies: Array = []
var enemy_uid := 0
var arc_bonus := 0
var pending = null
var dispatch_queue: Array = []
var dispatch_progress := 0
var wheel_fired: Dictionary = {}
var phase := "setup"
var level_won := false
var game_over := false
var first_recruit_key = null
var turn_flags: Dictionary = {"fangWild": false, "fangWildUsed": false}
var pending_upgrades: Array = []
var modal = null
var rooms: Array = []
var room_index: Dictionary = {}
var _passages: Dictionary = {}
var _region_size := Vector2i.ZERO
var module_uses: Dictionary = {}
var chars: Array = []
var char_by_key: Dictionary = {}
var setup_choices: Array = []
var setup_pick := 2
## 本局携带的干员 key：非空时，开局候选与后续招募只在其中抽（空 = 全部非 token 角色）
var roster: Array = []
var cognition_unlocked: Variant = null
var current_rank := 0
var in_challenge := false
var parked = null
var used_limited: Dictionary = {}
var enemy_queue: Array = []
var enemy_plan: Array = []
var current_enemy = null
var active_enemy_turn: Array = []
## 地图种子只决定接驳口，和调度牌、招募的正常随机流分开。
var map_seed := -1
var landing_pos: Dictionary = {}
var arena_name := ""
var final_boss_uid := -1
var boss_targets: Dictionary = {}
var prepared_reward: Dictionary = {}
var prepared_receipts: Dictionary = {}
var _prepared_cards: Dictionary = {}
var _coop_round_draws: Dictionary = {}
var coop_hands: Dictionary = {}
var _coop_ended_slots: Dictionary = {}
var _coop_settling_turn := false
## Pending cooperative upgrade cards, privately assigned by each contributing seat.
var coop_rewards: Dictionary = {}
var coop_reward_receipts: Dictionary = {}
var _teleport_previous: Dictionary = {}
var shared_upgrade_enabled := false
var shared_upgrade_cards: Array = []
var _refreshing_shared := false
var _shared_dirty := false
var floating_engine_def: Dictionary = {}
var floating_engine_serial := 0
var _pulsing_floating_engines := false

# ---------------------------------------------------------------- 基础

static func rnd(n: int, rng: RandomNumberGenerator = null) -> int:
	return (rng.randi() if rng != null else randi()) % maxi(1, n)

static func pick(arr: Array, rng: RandomNumberGenerator = null):
	if arr.is_empty():
		return null
	return arr[rnd(arr.size(), rng)]

static func shuffled(a: Array, rng: RandomNumberGenerator = null) -> Array:
	var out := a.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rnd(i + 1, rng)
		var t = out[i]
		out[i] = out[j]
		out[j] = t
	return out

static func card_text(c: Dictionary) -> String:
	return CardDB.SUIT_SYM.get(c["suit"], "?") + RANK_NAME.get(int(c["rank"]), "?")

static func build_deck(rng: RandomNumberGenerator = null) -> Array:
	var d: Array = []
	for copy in 2:
		for s in SUITS.size():
			for r in range(1, 7):
				_uid += 1
				d.append({"id": _uid, "rank": r, "suit": SUITS[s]})
	return shuffled(d, rng)

static func make_card(spec: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	var rank := 1
	if spec.has("r"):
		rank = int(spec["r"])
	elif spec.get("cls", "") == "A":
		rank = 1 + rnd(3, rng)
	elif spec.get("cls", "") == "B":
		rank = 4 + rnd(2, rng)
	elif spec.get("cls", "") == "C":
		rank = 6
	else:
		rank = 1 + rnd(6, rng)
	var suit := ""
	if spec.get("color", "") == "red":
		suit = pick(["H", "D"], rng)
	elif spec.get("color", "") == "black":
		suit = pick(["S", "C"], rng)
	elif spec.has("suit"):
		suit = spec["suit"]
	else:
		suit = pick(SUITS, rng)
	_uid += 1
	return {"id": _uid, "rank": rank, "suit": suit}

# ---------------------------------------------------------------- 初始化

func _init() -> void:
	ability_activated.connect(_record_ability_banner)
	new_game()

func setup_coop(id: int, seed_value: int, mode: String, seats: int, keys: Array) -> void:
	play_mode = "coop"
	coop_seats = clampi(seats, 1, 4)
	if coop_slots.is_empty():
		coop_slots.assign(range(1, coop_seats + 1))
	coop_seats = coop_slots.size()
	_coop_card_id = 0
	_coop_relic_serial = 0
	_rules_rng = RandomNumberGenerator.new()
	_rules_rng.seed = seed_value
	level_id = id
	difficulty = normalize_difficulty(id, mode)
	LEVEL = LEVELS[str(id)]
	roster = keys.duplicate()
	new_game(seed_value)

func _deck() -> Array:
	var deck := build_deck(_rules_rng)
	if _rules_rng != null:
		var expanded: Array = []
		for copy_index in coop_seats:
			for source in deck:
				var card: Dictionary = source.duplicate(true)
				_coop_card_id += 1
				card["id"] = _coop_card_id
				expanded.append(card)
		deck = shuffled(expanded, _rules_rng)
	return deck

func _make(spec: Dictionary) -> Dictionary:
	var card := make_card(spec, _rules_rng)
	if _rules_rng != null:
		_coop_card_id += 1
		card["id"] = _coop_card_id
	return card

## 选关：切换到指定关卡并重开一局。必须是本局开始前的第一个调用。
## 未收录的关卡编号直接忽略（保持默认切尔诺伯格），老调用方 {"level": 1} 行为不变。
static func normalize_difficulty(id: int, mode: String) -> String:
	var level: Dictionary = GameData.DATA["LEVELS"].get(str(id), {})
	return mode if level.get("difficulty", {}).has(mode) else "easy"

static func difficulty_desc(id: int, mode: String) -> String:
	var level: Dictionary = GameData.DATA["LEVELS"].get(str(id), {})
	var desc: String = level.get("difficulty", {}).get(mode, {}).get("desc", "原版规则：敌人数值、任务与时间之轮保持不变。")
	return ("%d 格时之砂。" % int(level.startingSand)) + desc if id == Longspring.ID else desc

func set_level(id: int, landing_seed: int = -1, mode: String = "easy") -> void:
	var key := str(id)
	if not LEVELS.has(key):
		return
	var selected := normalize_difficulty(id, mode)
	if id == level_id and selected == difficulty and landing_seed < 0:
		return
	level_id = id
	difficulty = selected
	LEVEL = LEVELS[key]
	new_game(landing_seed)

func new_game(landing_seed: int = -1) -> void:
	# This id belongs to the whole run, including every challenge board and any AI takeover.
	presentation_run_id = Crypto.new().generate_random_bytes(16).hex_encode()
	_seen_s_activations.clear()
	presentation_event_seq = 0
	_voice_action_seq = 0
	_voice_actions.clear()
	_voice_groups.clear()
	shared_upgrade_enabled = false
	shared_upgrade_cards = []
	_refreshing_shared = false
	_shared_dirty = false
	floating_engine_serial = 0
	thaw_waiting = []
	_pulsing_floating_engines = false
	run_lmd = 0
	run_orundum = 0
	_rewarded_enemies.clear()
	_run_end_notified = false
	round = 0
	core_max = int(LEVEL.get("coreHp", 20)) * _region_count()
	core_hp = core_max
	draw_deck = _deck()
	upg_deck = _deck()
	discard = []
	hand = []
	logs = []
	relics = []
	assist.clear()
	hand_discards_this_round.clear()
	used_tactic_types.clear()
	makiri_first_paid = false
	makiri_heal_round = -1
	makiri_dispatches = 0
	enemies = []
	enemy_uid = 0
	arc_bonus = 0
	pending = null
	choice_queue = []
	a5_queue = []
	dispatch_queue = []
	dispatch_progress = 0
	wheel_fired = {}
	phase = "setup"
	level_won = false
	game_over = false
	first_recruit_key = null
	turn_flags = {"fangWild": false, "fangWildUsed": false}
	pending_upgrades = []
	modal = null
	used_limited = {}
	in_challenge = false
	parked = null
	arena_name = ""
	final_boss_uid = -1
	boss_targets.clear()
	prepared_reward = {}
	prepared_receipts.clear()
	_prepared_cards.clear()
	_coop_round_draws.clear()
	_coop_ended_slots.clear()
	_coop_settling_turn = false
	module_uses.clear()
	coop_rewards.clear()
	coop_reward_receipts.clear()
	_teleport_previous = {}
	map_seed = -1
	landing_pos = {}
	active_enemy_turn.clear()
	enemy_queue.clear()
	enemy_plan.clear()
	current_enemy = null
	longspring = {}
	longspring_goal_slot = -1
	_longspring_rewards.clear()
	_longspring_upgrades.clear()
	_longspring_held_counts.clear()
	if level_id == Longspring.ID:
		_longspring_rng = RandomNumberGenerator.new()
		_longspring_rng.seed = landing_seed if landing_seed >= 0 else randi()
		longspring = {"seed": _longspring_rng.seed, "mode": "setup", "balance": int(LEVEL.startingSand), "nodes": {}, "active": 0,
			"decision": 0, "weights": Longspring.initial_weights(), "entered": 0, "first_ordinary": false, "first_relic": {}, "last": {},
			"pressure_stage": 0, "pressure_base_cards": 0, "pressure_cards": 0, "pressure_relics": 0,
			"pressure_score": 0, "pressure_eligible": 0}

	var template: Array = LEVEL["rooms"].duplicate(true)
	var sites: Array = LEVEL.get("landingSites", [])
	if not sites.is_empty():
		map_seed = landing_seed if landing_seed >= 0 else int(randi())
		var rng := RandomNumberGenerator.new()
		rng.seed = map_seed
		landing_pos = sites[rng.randi_range(0, sites.size() - 1)].duplicate()
		for r in template:
			if _cell(r) == _cell(landing_pos):
				r["recruit"] = true
				r["tasks"].append(LEVEL["landingTask"].duplicate(true))
				break
	for region in _region_count():
		module_uses[region] = 0
	_build_board(template, "main", LEVEL.get("timeWheel", []))

	chars = []
	char_by_key = {}
	for def in DATA["CHARACTERS"]:
		if def.get("coopOnly", false) and play_mode != "coop":
			continue
		if def.get("dynamic", false):
			if def["key"] == "floating_engine":
				floating_engine_def = def
			continue
		var shared_upgrade: Array = []
		for i in int(def.get("maxInstances", 1)):
			var key := String(def["key"]) + ("_%d" % (i + 1) if i > 0 else "")
			var unit := {
				"key": key, "def_key": def["key"], "seat": 0, "def": def, "on_field": false, "pos": null, "facing": 1,
				"upgrade": shared_upgrade, "shield": 0, "str": 0, "str_round": 0,
				"dispatched": 0, "last_rank": 0, "equip": null, "alive": true,
				"flags": {}, "_active": {}, "_counts": {}, "stats": {"atk": 1, "range": 1},
			}
			chars.append(unit)
			char_by_key[key] = unit

	discard.append(draw_deck.pop_back())

	for r in rooms.duplicate():
		for spec in r.get("spawns", []):
			var k: String = spec["key"] if spec is Dictionary else String(spec)
			var tag: String = spec.get("tag", "") if spec is Dictionary else ""
			spawn_enemy(k, r, not LEVEL.get("dormantStart", false), tag)

	# 未指定携带干员时，默认带全部非 token 角色（CLI 调试 / 引擎自测走这条路）
	if roster.is_empty():
		for c in chars:
			if not c["def"].get("token", false) and _cognition_can_recruit(c.def_key):
				roster.append(c["key"])
	var pool: Array = []
	for c in chars:
		if not c["def"].get("token", false) and (roster.is_empty() or roster.has(c["key"])):
			pool.append(c)
	setup_choices = shuffled(pool, _rules_rng).slice(0, 4)
	setup_pick = 2
	if play_mode == "coop":
		_init_coop_teams()
	phase = "setup"
	log_line("【准备阶段】核心 HP %d。从随机四名角色中选择两名招募。" % core_hp, "sys")
	if not landing_pos.is_empty():
		log_line("【接驳点】" + pos_name(landing_pos) + " · 地图种子 " + str(map_seed) + "。", "sys")
	emit_changed()

## 携带干员：本局只能使用这些角色。开局阶段设定后会重抽初始候选。
func set_roster(keys: Array) -> void:
	if play_mode == "coop" and (phase != "setup" or not SquadRules.valid(keys) or not frontline_roles().is_empty()):
		return
	if play_mode == "coop" and keys == roster and not setup_choices.is_empty():
		return
	roster = keys.duplicate()
	if phase != "setup":
		return
	var pool: Array = []
	for c in team_chars():
		if not c["def"].get("token", false) and (roster.is_empty() or roster.has(c["def_key"])):
			pool.append(c)
	setup_choices = shuffled(pool, _rules_rng).slice(0, 4)
	emit_changed()

func _init_coop_teams() -> void:
	var templates := chars
	var initial_roster := roster.duplicate()
	var initial_choices := setup_choices.map(func(c): return c.key)
	setup_choices = []
	current_rank = 0
	chars = []
	char_by_key.clear()
	_coop_teams.clear()
	coop_team = 0
	for slot in coop_slots:
		var team := {}
		for field in TEAM_FIELDS:
			var value = get(field)
			team[field] = value.duplicate(true) if value is Array or value is Dictionary else value
		var upgrade_zones: Dictionary = {}
		var pool: Array = []
		for template in templates:
			var unit: Dictionary = template.duplicate()
			for field in ["stats", "flags", "_active", "_counts"]:
				unit[field] = template[field].duplicate()
			unit.seat = slot
			unit.key = _instance_key(template.key, slot)
			if not upgrade_zones.has(unit.def_key):
				upgrade_zones[unit.def_key] = []
			unit.upgrade = upgrade_zones[unit.def_key]
			chars.append(unit)
			char_by_key[unit.key] = unit
			if not is_summon(unit) and initial_roster.has(unit.def_key):
				pool.append(unit)
		if slot == coop_slots.front():
			team.setup_choices = initial_choices.map(func(k): return char_by_key[_instance_key(k, slot)])
		else:
			team.setup_choices = shuffled(pool, _rules_rng).slice(0, 4)
		_coop_teams[slot] = team
	set_coop_team(coop_slots.front())

func _instance_key(local_key: String, slot: int) -> String:
	return "%d/%s" % [slot, local_key] if slot > 0 else local_key

func coop_spawn(slot: int) -> Dictionary:
	var region := coop_slots.find(slot)
	if region < 0:
		return {}
	for cell in rooms:
		if int(cell.get("region", 0)) == region and cell.get("recruit", false) and not cell.get("locked", false):
			return {"y": int(cell.y), "x": int(cell.x)}
	return {}

## Definition-based lookup within one seat. Network actions always use char_by_key.
func team_char(local_key: String, slot: int = -1):
	return char_by_key.get(_instance_key(local_key, coop_team if slot < 0 else slot))

func team_chars(slot: int = -1) -> Array:
	var owner := coop_team if slot < 0 else slot
	return chars if owner == 0 else chars.filter(func(c): return int(c.seat) == owner)

func _own_char(key: String):
	var c = char_by_key.get(key)
	return c if c != null and int(c.seat) == coop_team else null

func _team_field(slot: int, field: String, fallback):
	return get(field) if slot == coop_team else _coop_teams.get(slot, {}).get(field, fallback)

## Host-side read view. The active seat may have replaced fields since its last switch.
## Copy the selected fields before sending them over the network.
func coop_team_state(slot: int) -> Dictionary:
	if slot != coop_team:
		return _coop_teams.get(slot, {}).duplicate()
	var state := {}
	for field in TEAM_FIELDS:
		state[field] = get(field)
	return state

func set_coop_team(slot: int) -> void:
	if slot == coop_team or not _coop_teams.has(slot):
		return
	if _coop_teams.has(coop_team):
		for field in TEAM_FIELDS:
			_coop_teams[coop_team][field] = get(field)
	coop_team = slot
	for field in TEAM_FIELDS:
		set(field, _coop_teams[slot][field])

func deploy_coop_team(slot: int, keys: Array, picks: Array) -> bool:
	if phase != "setup" or not _coop_teams.has(slot) or not SquadRules.valid(keys) or picks.size() != 2:
		return false
	var previous := coop_team
	set_coop_team(slot)
	var chosen: Array = []
	for key in picks:
		if not key is String:
			break
		var c = team_char(key) if keys.has(key) else _own_char(key)
		if c == null or not keys.has(c.def_key) or chosen.has(c):
			break
		chosen.append(c)
	var spawn := coop_spawn(slot)
	if chosen.size() != 2 or not frontline_roles().is_empty() or spawn.is_empty():
		set_coop_team(previous)
		return false
	roster = keys.duplicate()
	setup_choices = []
	for c in chosen:
		recruit(c.key, spawn)
	set_coop_team(previous)
	return true

func emit_changed() -> void:
	var awaiting_solo_rewards: bool = play_mode == "solo" and not longspring.is_empty() and (
		not pending_upgrades.is_empty() or _has_allocatable_longspring_upgrades())
	if (game_over or level_won) and not _run_end_notified and not awaiting_solo_rewards:
		_run_end_notified = true
		if play_mode == "coop":
			for slot in coop_slots:
				var outstanding: Array = _team_field(slot, "pending_upgrades", [])
				if outstanding.is_empty() or is_same(outstanding, coop_rewards.get(slot)):
					continue
				_queue_coop_upgrades(slot, outstanding)
				outstanding.clear()
		run_ended.emit(run_orundum, level_won)
	# A controlled occupation may have opened a reward modal. Resume only after it closes.
	if not game_over and not level_won and assist.get("waiting", false) and modal == null and pending == null:
		assist["waiting"] = false
		_advance_assist()
		return
	if not thaw_waiting.is_empty() and modal == null and pending_upgrades.is_empty() and not game_over and not level_won:
		_open_thaw_transfer()
	changed.emit()
	if play_mode == "solo" and not longspring.is_empty():
		_update_longspring_solo_rewards.call_deferred()

func log_line(text: String, cls: String = "", key: String = "", event_id: String = "") -> void:
	var entry := {"text": text, "cls": cls, "key": key}
	if not event_id.is_empty():
		entry["event_id"] = event_id
	logs.append(entry)
	if logs.size() > 400:
		logs.pop_front()
	log_added.emit(entry)
	if play_mode == "coop":
		var deploy := cls == "good" and not key.is_empty() and text.begins_with("【招募】")
		var turn := cls == "round" and text.begins_with("—— 第 ")
		if deploy or turn or cls in ["attack", "draw", "wheel", "win", "lose"]:
			_fx("battle_log_audio", null, null, {"audio_class": cls, "operator_key": char_by_key.get(key, {}).get("def_key", key)})

func _fx_unit(unit) -> Dictionary:
	if unit == null or unit.is_empty():
		return {}
	var def: Dictionary = unit["def"]
	return {"key": String(unit["key"]), "skin": String(def["key"]), "name": String(def["name"]),
		"cell": _cell(unit["pos"]) if unit.get("pos") != null else Vector2i.ZERO,
		"uid": int(unit.get("uid", -1)), "facing": int(unit.get("facing", 1))}

func _record_ability_banner(actor: Dictionary, ability: Dictionary) -> void:
	if RuleText.is_s_ability(ability):
		return
	_fx("ability_banner", actor, null, {"ability": ability.key, "ability_data": ability.duplicate(true)})

func _presentation_credit(actor, source: Dictionary) -> Dictionary:
	if actor == null:
		return {}
	var slot := int(actor.seat)
	var seat: Dictionary = presentation_seats.get(slot, {})
	var instance := String(source.get("key", actor.key))
	var owner := String(actor.key)
	if actor.def_key == "camera":
		owner = _instance_key("folivo", slot)
	var nickname := String(seat.get("name", solo_nickname))
	return {"seat": slot, "instance": instance, "owner": owner, "nickname": nickname,
		"ai": bool(seat.get("ai", false)), "takeover": bool(seat.get("takeover", false))}

static func credit_text(credit: Dictionary) -> String:
	if credit.is_empty():
		return ""
	if credit.seat == 0:
		return credit.nickname
	return "%d号席 · %s%s" % [credit.seat, credit.nickname, "（AI接管）" if credit.takeover else ""]

func _next_kill_group() -> int:
	_kill_group_seq += 1
	return _kill_group_seq

func _begin_voice_action(c: Dictionary) -> void:
	_voice_action_seq += 1
	_voice_actions[c.key] = {"id": _voice_action_seq, "heard": false}

func _damage_voice(c, group: int, counter: bool) -> Dictionary:
	if c == null or c.get("def", {}).get("token", false) or c.get("def_key") == "yanyou":
		return {}
	var action: Dictionary = {} if counter else _voice_actions.get(c.key, {})
	if action.is_empty() and group > 0:
		action = _voice_groups.get(c.key, {})
		if action.get("group", -1) != group:
			action = {"group": group}
			_voice_groups[c.key] = action
	if not action.has("id"):
		_voice_action_seq += 1
		action["id"] = _voice_action_seq
	var first := not bool(action.get("heard", false))
	action["heard"] = true
	return {"damage_voice": first, "voice_action": action.id, "voice_seat": c.get("seat", 0)}

func _fx(kind: String, actor = null, target = null, extra: Dictionary = {}) -> void:
	if presentation.get_connections().is_empty():
		return
	var director = assist.get("owner") if actor != null and assist.get("actor", "") == actor["key"] else null
	presentation_event_seq += 1
	var event := {"kind": kind, "actor": _fx_unit(actor), "target": _fx_unit(target), "director": _fx_unit(director),
		"board": presentation_board, "level": level_id, "round": round, "challenge": in_challenge,
		"event_id": "%d:%d" % [presentation_board, presentation_event_seq], "number": presentation_event_seq}
	event.merge(extra, true)
	if kind in ["ability_banner", "s_activation", "kill"]:
		event["credit"] = _presentation_credit(actor, extra.get("source", {}))
	presentation.emit(event)

func _fx_tactic(c: Dictionary, key: String, target = null, extra: Dictionary = {}) -> void:
	if presentation.get_connections().is_empty():
		return
	var chain = c["flags"].get("chenA5")
	if chain != null and not chain.get("fxCommitted", false):
		chain["fxCommitted"] = true
		_fx("command", c, null, {"ability": "a5"})
	var data := {"ability": key, "variant": "equipment" if key.begins_with("eq_") else ("shared" if key == "makiri_shared_heal" else ("chain" if chain != null else "native"))}
	data.merge(extra, true)
	_fx("tactic", c, target, data)

func _fx_basic_commit(c: Dictionary, kind: String) -> void:
	if presentation.get_connections().is_empty():
		return
	var seq = c["flags"].get("cmd_seq")
	if seq != null and not seq.get("fxCommitted", false):
		seq["fxCommitted"] = true
		_fx("command", c, null, {"ability": "a5"})
	var leaps = c["flags"].get("melanA5")
	if leaps != null and kind in ["move", "attack"] and not leaps.get("fxCommitted", false):
		leaps["fxCommitted"] = true
		_fx_tactic(c, "a5")
	var multi = c["flags"].get("multi")
	if multi != null and not multi.get("fxCommitted", false) and c["def_key"] == "fang":
		if multi["tag"] == "指挥统领" and kind == "occupy":
			multi["fxCommitted"] = true
			_fx_tactic(c, "a3")
		elif multi["tag"] == "藏锋":
			multi["fxCommitted"] = true
			_fx_tactic(c, "a5")
	if kind == "occupy" and assist.get("actor", "") == c["key"] and assist.get("fxAbility", "") != "":
		var key: String = assist["fxAbility"]
		assist.erase("fxAbility")
		_fx_tactic(assist["owner"], key, c)

func _region_count() -> int:
	return coop_slots.size() if play_mode == "coop" else 1

func _build_board(template: Array, board: String, wheel: Array = []) -> void:
	rooms = CoopRules.build_rooms(template, _region_count(), play_mode == "coop", board, wheel)
	_index_rooms()
	if play_mode != "coop":
		return
	for region in _region_count():
		var start := coop_spawn(coop_slots[region])
		var r: Dictionary = room_of(start)
		r.tasks.append(CoopRules.module_task(region, board, int(module_uses[region])))
		if board == "main" and _region_count() > 1 and longspring.is_empty():
			# 接驳口／石棺旁选本区可走的同层房间，避免外层冻结或锁门隔断。
			var target := r
			for cell in _neighbors(_cell(start)):
				var neighbor: Dictionary = room_index[cell]
				if neighbor.region == region and neighbor.y == r.y:
					target = neighbor
					break
			target.tasks.append(CoopRules.contribution_task(region, _region_count(), _rules_rng))

func _index_rooms() -> void:
	presentation_board += 1
	room_index.clear()
	_passages.clear()
	_region_size = Vector2i.ZERO
	for r in rooms:
		var xy := _cell(r)
		room_index[xy] = r
		_region_size.x = maxi(_region_size.x, int(r.get("local_x", xy.x)))
		_region_size.y = maxi(_region_size.y, int(r.get("local_y", xy.y)))
	for cell: Vector2i in room_index:
		var sides := [Vector2i.LEFT, Vector2i.RIGHT]
		var local_x := int(room_index[cell].get("local_x", cell.x))
		if local_x == 1 or local_x == _region_size.x:
			sides.append_array([Vector2i.UP, Vector2i.DOWN])
		var adjacent: Array[Vector2i] = []
		for side: Vector2i in sides:
			if room_index.has(cell + side):
				adjacent.append(cell + side)
		_passages[cell] = adjacent

func _cell(pos: Dictionary) -> Vector2i:
	return Vector2i(int(pos["x"]), int(pos["y"]))

func room(y: int, x: int):
	return room_index.get(Vector2i(x, y), null)

func room_of(pos):
	if pos == null:
		return null
	return room(int(pos["y"]), int(pos["x"]))

func pos_name(p) -> String:
	return str(int(p["y"])) + "-" + str(int(p["x"]))

## 移动和射程共用当前棋盘的通行图：水平相邻、两端相邻层，不能穿过锁定房间。
func _walkable(cell: Vector2i) -> bool:
	var r = room_index.get(cell, null)
	return r != null and not r.get("locked", false)

func _neighbors(cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not _walkable(cell):
		return out
	for next: Vector2i in _passages[cell]:
		if _walkable(next):
			out.append(next)
	return out

func has_floor_passage(pos: Dictionary) -> bool:
	var cell := _cell(pos)
	if _walkable(cell):
		for next in _neighbors(cell):
			if next.y != cell.y:
				return true
	return false

## 广度优先得到所有可达格的最短步数。可按特殊移行动作的步数上限截断。
func _distances_from(start: Vector2i, max_steps: int = UNREACHABLE) -> Dictionary:
	if not _walkable(start):
		return {}
	var distances := {start: 0}
	var queue: Array[Vector2i] = [start]
	var i := 0
	while i < queue.size():
		var cell := queue[i]
		i += 1
		var steps: int = distances[cell]
		if steps >= max_steps:
			continue
		for next in _neighbors(cell):
			if not distances.has(next):
				distances[next] = steps + 1
				queue.append(next)
	return distances

func distance(a, b) -> int:
	if a == null or b == null:
		return UNREACHABLE
	return _distances_from(_cell(a)).get(_cell(b), UNREACHABLE)

## 世界棋盘据此画连线，不自行推断楼层或门禁规则。
func map_links() -> Array:
	var links: Array = []
	for cell in room_index:
		if not _walkable(cell):
			continue
		for next in _neighbors(cell):
			if next.y > cell.y or (next.y == cell.y and next.x > cell.x):
				links.append([cell, next])
	return links

func final_battle_round() -> int:
	for w in LEVEL.get("timeWheel", []):
		if w.has("domain"):
			return int(w["round"])
	return 0

# ---------------------------------------------------------------- 长泉镇

func open_longspring_map() -> void:
	if longspring.mode == "setup":
		var assets := _longspring_assets()
		longspring.pressure_base_cards = assets.x
		longspring.pressure_cards = assets.x
		longspring.pressure_relics = assets.y
	longspring.mode = "map"
	longspring.active = 0
	phase = "map"
	emit_changed()

func resolve_longspring_option(option: int, picked_seat := 0) -> bool:
	if game_over or not Longspring.valid_option(longspring, option):
		return false
	longspring.decision += 1
	longspring.last = {"option": option, "seat": picked_seat}
	if picked_seat > 0:
		var decision := "探索" if option == 0 else "进入节点 #%d" % option
		log_line("【合作探索】采纳席位 %d 的意见：%s。" % [picked_seat, decision], "wheel")
	if option == 0:
		_spend_longspring_sand()
		var template := Longspring.roll_template(longspring.weights, _longspring_rng)
		var id: int = longspring.nodes.size() + 1
		longspring.nodes[id] = Longspring.encounter(template, id, longspring.seed, longspring.pressure_stage)
		Longspring.reduce_weight(longspring.weights, template)
		longspring.last["node"] = id
		log_line("【探索】发现「%s」 #%d · 时之砂 %d。" % [Longspring.TEMPLATES[template].name, id, longspring.balance], "wheel")
		emit_changed()
	else:
		longspring.last["node"] = option
		_enter_longspring_node(option)
	return true

func _enter_longspring_node(id: int) -> void:
	var node: Dictionary = longspring.nodes[id]
	var data: Dictionary = Longspring.TEMPLATES[node.template]
	var reward: Dictionary = node.get("reward", data.reward)
	longspring.active = id
	longspring.entered += 1
	longspring.mode = "node"
	var template: Array = node.rooms.duplicate(true)
	for r in template:
		for task in r.get("tasks", []):
			if task.get("nodeGoal", false):
				task["reward"] = reward
	_build_board(template, "longspring_%d" % id)
	_place_longspring_frontline()
	for r in rooms:
		for spec in r.get("spawns", []):
			if spec is Dictionary:
				spawn_enemy(spec.key, r, true, spec.tag)
			else:
				spawn_enemy(spec, r, true)
	log_line("【进入】%s · %s" % [data.name, data.goal], "wheel")
	start_round(true)

func _spend_longspring_sand() -> void:
	longspring.balance -= 1

func _longspring_assets() -> Vector2i:
	var zones: Array = []
	var card_count := 0
	for c in chars:
		if not c.on_field or is_floating_engine(c):
			continue
		var zone: Array = c.upgrade
		if zones.any(func(other): return is_same(other, zone)):
			continue
		zones.append(zone)
		card_count += zone.size()
	var relic_count := relics.size()
	if play_mode == "coop":
		relic_count = 0
		for slot in coop_slots:
			relic_count += _team_field(slot, "relics", []).size()
	return Vector2i(card_count, relic_count)

func _settle_longspring_pressure() -> void:
	var assets := _longspring_assets()
	var score := Longspring.growth_score(assets.x, longspring.pressure_base_cards, assets.y, coop_slots.size())
	var old: int = longspring.pressure_stage
	longspring.pressure_cards = assets.x
	longspring.pressure_relics = assets.y
	longspring.pressure_score = score
	# Apply the settled tier after rewards, before the next exploration.
	longspring.pressure_stage = Longspring.next_stage(old, score)
	longspring.pressure_eligible = Longspring.target_stage(score)
	if longspring.pressure_stage != old:
		log_line("【敌情变化】下场作战进入%s档。" % Longspring.PRESSURE[longspring.pressure_stage].name, "wheel")

func _scale_longspring(e: Dictionary) -> void:
	var stats := Longspring.enemy_stats(DATA.ENEMIES[e.key], e.key, longspring.pressure_stage, difficulty)
	var max_hp: int = stats.hp
	e.hp += max_hp - int(e.maxHp)
	e.maxHp = max_hp
	e.def.hp = max_hp
	e.def.atk = stats.atk
	e.atk = e.def.atk
	e.def.upgrade = stats.upgrade
	refresh_enemy(e)

func _split_longspring(e: Dictionary, count: int) -> void:
	var present := enemies.filter(func(unit): return unit.region == e.region and unit.def.get("role") == "mite").size()
	for i in mini(count, maxi(0, Longspring.SPLIT_LIMIT - present)):
		spawn_enemy(e.def.child, e.pos)

func _withdraw_longspring(e: Dictionary) -> void:
	enemies.erase(e)
	e.warning = {}
	log_line("【撤离】" + e.def.name + "离场。", "dim")

func _longspring_hit(e: Dictionary, dealt_damage: bool) -> void:
	if e.hp <= 0: return
	if e.def.has("image") and dealt_damage and not e.get("used_image", false):
		e["used_image"] = true
		var decoy = spawn_enemy(e.def.image, e.pos)
		decoy["owner_uid"] = e.uid
		e["image_uid"] = decoy.uid
	if e.def.has("half") and e.hp * 2 < e.maxHp and not e.get("called_half", false):
		e["called_half"] = true
		spawn_enemy(e.def.half, e.pos)

func _anvil_covers(e: Dictionary) -> bool:
	if not e.def.has("role") or e.def.role in ["anvil","frag"]: return false
	return enemies.any(func(drone): return drone.def.get("role") == "anvil" and drone.region == e.region and distance(drone.pos, e.pos) <= 1)

func _repair_longspring(e: Dictionary) -> void:
	var ghost = null
	for ally in enemies:
		if ally.region == e.region and ally.def.get("role") == "ghost":
			ghost = ally
			break
	if ghost != null and distance(e.pos, ghost.pos) > 0:
		for cell in _neighbors(_cell(e.pos)):
			var next := {"x":cell.x,"y":cell.y}
			if room_index[cell].region == e.region and distance(next, ghost.pos) < distance(e.pos, ghost.pos):
				e.pos = next
				break
	for ally in enemies:
		if ally.region == e.region and ally.def.get("role") not in ["anvil","frag"] and distance(e.pos, ally.pos) <= 1:
			var recovery := (2 if e.key == "PS4" else 1) + _enemy_e1_effect(e, "heal")
			ally.hp = mini(ally.maxHp, ally.hp + recovery)
			_fx("heal", e, ally, {"amount":recovery})
	log_line("【维修】%s 修复距离 1 内的地面友军。" % e.def.name, "bad")

func _sand_target(e: Dictionary):
	var best = null
	var best_dist := 4
	for c in _enemy_targets():
		var d := distance(e.pos, c.pos)
		if room_of(c.pos).local_y == 1 and d < best_dist:
			best_dist = d
			best = c
	return best

func _mark_longspring_air(e: Dictionary) -> void:
	var target = _enemy_target(e)
	if target == null: return
	var base := (1 if e.def.role == "frag" else 2) + _enemy_e1_effect(e, "barrage")
	e.warning = {"boss_uid":e.uid,"region":e.region,"cells":[target.pos.duplicate()],"origin":e.pos.duplicate(),
		"base":base,"maxTargets":1,"air":true,"hits":2 if e.def.role == "frag" else 1}
	_fx("warning", e, null, {"cells":[_cell(target.pos)]})
	log_line("【空袭预告】%s · 下次行动轰击格内全员，%d × %d。可换位避开。" % [pos_name(target.pos),base,e.warning.hits], "bad")

func _fire_longspring_air(e: Dictionary) -> void:
	var mark: Dictionary = e.warning
	e.warning = {}
	_fx("barrage", e, null, {"cells":mark.cells.map(_cell)})
	for target in _enemy_targets():
		if not mark.cells.has(target.pos): continue
		if e.def.role == "frag": target.shield = maxi(0, target.shield - 1)
		for i in int(mark.hits):
			damage_char(target, enemy_damage_with_strength(e, mark.base), e)
			if game_over or not enemies.has(e): return
	log_line("【空袭】%s 炮击结束。" % pos_name(mark.cells[0]), "enemyAttack")

func _place_longspring_frontline() -> void:
	for c in chars:
		if c.on_field:
			var start := coop_spawn(int(c.seat)) if play_mode == "coop" else recruit_room()
			c.pos = {"y": int(start.y), "x": int(start.x)}
			c.facing = 1

func _longspring_seat_for_region(region: int) -> int:
	return int(coop_slots[region]) if play_mode == "coop" else 0

func _mark_longspring_goal(slot: int, recipient: int = -1) -> void:
	if longspring.get("mode") != "node" or (play_mode == "coop" and not coop_slots.has(slot)):
		return
	var node: Dictionary = longspring.nodes[longspring.active]
	if not node.has("goals"):
		node["goals"] = {}
	if node.goals.has(slot):
		return
	node.goals[slot] = true
	if longspring_goal_slot < 0:
		longspring_goal_slot = recipient if recipient >= 0 else slot
	if play_mode == "coop":
		log_line("【节点目标】席位 %d 达标（%d/%d）。" % [slot, node.goals.size(), coop_slots.size()], "good")

func longspring_all_goals_met() -> bool:
	if longspring.get("mode") != "node":
		return false
	var goals: Dictionary = longspring.nodes[longspring.active].get("goals", {})
	return goals.size() == (coop_slots.size() if play_mode == "coop" else 1)

func longspring_can_settle() -> bool:
	return (longspring_all_goals_met() or longspring.get("mode") == "reward") and phase != "enemy" \
		and not game_over and pending == null and modal == null and pending_upgrades.is_empty() \
		and (play_mode == "coop" or not _has_allocatable_longspring_upgrades())

func longspring_reward_slot() -> int:
	if not _longspring_rewards.is_empty():
		return int(_longspring_rewards.front().slot)
	return longspring_goal_slot if longspring.get("mode") == "node" else coop_team

func _update_longspring_solo_rewards() -> void:
	if pending == null and (modal == null or modal.type == "upgrade"):
		var before := pending_upgrades.size()
		_defer_longspring_upgrades_without_target()
		var cards := take_longspring_upgrades()
		if not cards.is_empty():
			pending_upgrades.append_array(cards)
			modal = {"type": "upgrade"}
			changed.emit()
		elif before != pending_upgrades.size():
			emit_changed()
	if longspring_can_settle():
		settle_longspring()

func _longspring_solo_waiting() -> bool:
	return play_mode == "solo" and (longspring_all_goals_met() or _has_allocatable_longspring_upgrades())

## Called after an action's full effects, or after an enemy round is charged.
## The original recipient takes the shared node rewards once. Recruit choices are per seat.
func settle_longspring() -> void:
	if not longspring_can_settle():
		return
	if longspring.mode == "node":
		var node: Dictionary = longspring.nodes[longspring.active]
		var data: Dictionary = Longspring.TEMPLATES[node.template]
		var node_reward: Dictionary = node.get("reward", data.reward)
		node["recipient"] = longspring_goal_slot
		longspring.mode = "reward"
		phase = "dispatch"
		if node_reward.t != "relic" and not longspring.first_ordinary:
			longspring.first_ordinary = true
			_longspring_rewards.append({"slot": longspring_goal_slot, "reward": {"t": "relic"}})
		if node_reward.t == "recruit" and play_mode == "coop":
			for slot in coop_slots:
				_longspring_rewards.append({"slot": slot, "reward": node_reward})
		else:
			_longspring_rewards.append({"slot": longspring_goal_slot, "reward": node_reward})
		var recipient := "席位 %d" % longspring_goal_slot if play_mode == "coop" else "你"
		var reward_recipient := "各达标席位均可招募" if node_reward.t == "recruit" and play_mode == "coop" else "节点奖励由%s领取" % recipient
		log_line("【节点达标】%s #%d · %s。" % [data.name, node.id, reward_recipient], "good")
	while not _longspring_rewards.is_empty():
		if play_mode == "coop" and coop_team != longspring_reward_slot():
			return
		var reward: Dictionary = _longspring_rewards.pop_front().reward
		if play_mode == "coop" and reward.t == "ammo":
			var cards := _draw_dispatch_cards(int(reward.draw))
			other_seat_draw.emit(coop_team, cards)
			log_line("【沙地补给】席位 %d 获得 %d 张调度牌。" % [coop_team, cards.size()], "draw")
			gain_upgrade_cards(int(reward.upgrade), "转运备用弹药")
		else:
			give_task_reward(reward)
		if modal != null or not pending_upgrades.is_empty():
			return
	longspring.nodes[longspring.active].done = true
	_clear_longspring_combat()
	_settle_longspring_pressure()
	longspring_goal_slot = -1
	longspring.active = 0
	if longspring.balance > 0:
		open_longspring_map()
	else:
		longspring.mode = "boss"
		enter_challenge_domain(Longspring.DOMAIN, {"spawn": Longspring.BOSS})
		log_line("【终局】" + Longspring.BOSS_RULE, "wheel")
		start_round(true)

func _clear_longspring_combat() -> void:
	_clear_floating_engines()
	enemies.clear()
	pending = null
	choice_queue.clear()
	a5_queue.clear()
	dispatch_queue.clear()
	assist.clear()
	active_enemy_turn.clear()
	enemy_queue.clear()
	enemy_plan.clear()
	current_enemy = null
	_teleport_previous.clear()
	for c in chars:
		for flag in ["multi", "cmd_seq", "dispatching", "greyy_field", "guofu", "guofu_running", "chenA5", "chenA5atk"]:
			c.flags.erase(flag)
	if play_mode == "coop":
		# Pending selections refer to the old board. Earned upgrades and inventory stay with their seats.
		for slot in coop_slots:
			if slot == coop_team:
				continue
			var team: Dictionary = _coop_teams[slot]
			for field in ["choice_queue", "a5_queue", "dispatch_queue", "assist"]:
				team[field].clear()
			team.pending = null

## An enemy action can complete a node via a counterattack. Only a finished
## enemy sequence (including its round-end effects) charges the shared clock.
func _settle_longspring_enemy_goal() -> bool:
	if not longspring_all_goals_met() or game_over:
		return false
	if not enemy_plan.is_empty() and enemies.has(current_enemy):
		phase = "play"
	elif enemy_queue.any(func(e): return enemies.has(e) and not build_enemy_plan(e).is_empty()):
		phase = "play"
	else:
		finish_enemy_turn()
		return true
	emit_changed()
	return true

# ---------------------------------------------------------------- 挑战领域

func battlefield_name() -> String:
	if longspring.get("active", 0) > 0:
		return Longspring.TEMPLATES[longspring.nodes[longspring.active].template].name
	return arena_name if in_challenge else String(LEVEL["name"])

func recruit_room() -> Dictionary:
	for r in rooms:
		if r.get("recruit", false):
			return r
	return rooms[0]

func enter_challenge_domain(domain: Dictionary, wheel) -> void:
	if in_challenge or game_over:
		return
	_clear_floating_engines()
	var depth := int(domain.get("depth", 1))
	var width := int(domain.get("width", 5))
	var carry: bool = bool(domain.get("carryEnemies", false))
	var final_battle: bool = domain.get("finalBattle", false)
	in_challenge = true
	arena_name = String(domain.get("name", "挑战领域"))
	var poses: Array = []
	for c in chars:
		if c["on_field"]:
			poses.append({"key": c["key"], "pos": {"y": int(c["pos"]["y"]), "x": int(c["pos"]["x"])}, "facing": c["facing"]})
	var enemy_poses: Array = []
	var previous_enemies := enemies
	if carry:
		for e in enemies:
			enemy_poses.append({"uid": int(e["uid"]), "pos": {"y": int(e["pos"]["y"]), "x": int(e["pos"]["x"])}})
	parked = null if final_battle else {"rooms": rooms, "enemies": enemies, "poses": poses,
		"carryEnemies": carry, "enemy_poses": enemy_poses}
	if final_battle:
		pending = null
		modal = null
		choice_queue.clear()
		a5_queue.clear()
		dispatch_queue.clear()
		assist.clear()
		active_enemy_turn.clear()
		enemy_queue.clear()
		enemy_plan.clear()
		current_enemy = null

	var template: Array = []
	for y in range(1, depth + 1):
		for x in range(1, width + 1):
			var r := {"y": y, "x": x, "name": "挑战领域", "tasks": [], "locked": false, "challenge": true}
			if play_mode == "coop" and x == 1 and y == 1:
				r["recruit"] = true
			template.append(r)
	_build_board(template, "domain")
	enemies = []
	for p in poses:
		var c = char_by_key[p["key"]]
		c["pos"] = coop_spawn(int(c.seat)) if play_mode == "coop" else {"y": 1, "x": 1}
		c["facing"] = 1
	log_line("【挑战领域】进入「%s」，每区 %d 层 × %d 格，共 %d 区。" % [arena_name, depth, width, _region_count()], "wheel")
	log_line("【挑战领域】各队从本区首格出发。", "dim")
	if carry:
		# 主地图所有存活敌人一起转移到挑战领域（规则：转移到挑战领域第 1 行最后一格）
		for e in previous_enemies:
			e["pos"] = CoopRules.pos_in_region({"y": 1, "x": width}, int(e.region), _region_size)
			enemies.append(e)
		if not enemies.is_empty():
			log_line("【挑战领域】%d 名敌人转移到各自区域首层末格。" % enemies.size(), "bad")
	if wheel != null:
		var key := String(wheel.get("spawn", "soldier"))
		for region in _region_count():
			var dest := CoopRules.pos_in_region({"y": 1, "x": width}, region, _region_size)
			spawn_enemy(key, dest, true, "", final_battle or (key == "soldier" and LEVEL.get("winOnSoldier", true)))
	if final_battle and play_mode == "coop":
		_redeem_prepared_receipts()
	elif final_battle and not prepared_reward.is_empty():
		var reward := prepared_reward.duplicate()
		prepared_reward.clear()
		log_line("【应急中继】结算临战整备。", "good")
		heal_core(int(reward["n"]))
		draw(int(reward["draw"]))
	_check_enemy_alerts()
	emit_changed()

func record_prepared_reward(task: Dictionary, slot: int) -> bool:
	var id := String(task.get("id", ""))
	var reward: Dictionary = task.get("reward", {})
	if in_challenge or not coop_slots.has(slot) or id.is_empty() or reward.get("t") != "prepare" or prepared_receipts.has(id):
		return false
	prepared_receipts[id] = {"slot": slot, "region": int(task.region), "heal": int(reward.n),
		"draw": int(reward.draw), "redeemed": false, "cards": []}
	log_line("【应急中继】席位 %d 完成整备，将在进入封港闸廊时结算。" % slot, "good")
	return true

func _redeem_prepared_receipts() -> void:
	for receipt in prepared_receipts.values():
		if receipt.redeemed:
			continue
		receipt.redeemed = true
		var slot := int(receipt.slot)
		if not _prepared_cards.has(slot):
			_prepared_cards[slot] = []
		heal_core(int(receipt.heal))
		for i in int(receipt.draw):
			var card = draw_card()
			if card == null:
				break
			_prepared_cards[slot].append(card)
			receipt.cards.append(card.id)
		log_line("【应急中继】席位 %d 结算临战整备，获得 %d 张调度牌。" % [slot, receipt.cards.size()], "draw")

func take_prepared_cards(slot: int) -> Array:
	var cards: Array = _prepared_cards.get(slot, [])
	_prepared_cards.erase(slot)
	return cards

## 轮初由房主整批生成，会话将每份实体牌移入对应私有手牌一次。
func take_coop_round_draw(slot: int) -> Array:
	var cards: Array = _coop_round_draws.get(slot, [])
	_coop_round_draws.erase(slot)
	return cards

func leave_challenge_domain(why: String = "离开") -> void:
	if not in_challenge or parked == null or (play_mode == "coop" and boss_targets.values().has(true)):
		return
	_clear_floating_engines()
	var carry: bool = bool(parked.get("carryEnemies", false))
	# 挑战领域里被打死的敌人不该在主地图复活：只保留当前仍存活的那些
	var alive_uids := {}
	for e in enemies:
		alive_uids[int(e["uid"])] = true
	var back: Array = []
	for e in parked["enemies"]:
		if not carry or alive_uids.has(int(e["uid"])):
			back.append(e)
	rooms = parked["rooms"]
	_index_rooms()
	for r in rooms:
		for t in r.get("tasks", []):
			if t.get("coop_kind") == "module":
				t.completed = int(module_uses[t.region])
				t.done = t.completed >= CoopRules.MODULE_LIMIT
				t.progress = int(t.done)
	enemies = back
	if carry:
		for ep in parked["enemy_poses"]:
			for e in enemies:
				if int(e["uid"]) == int(ep["uid"]):
					e["pos"] = {"y": int(ep["pos"]["y"]), "x": int(ep["pos"]["x"])}
					break
	# Summons first created in the challenge domain have no parked coordinate.
	var parked_keys := {}
	for p in parked["poses"]:
		parked_keys[p["key"]] = true
	for c in chars.filter(func(unit): return unit.on_field):
		if not parked_keys.has(c["key"]):
			var landing := coop_spawn(int(c.seat)) if play_mode == "coop" else recruit_room()
			c["pos"] = {"y": int(landing["y"]), "x": int(landing["x"])}
	for p in parked["poses"]:
		var c = char_by_key[p["key"]]
		if not c["on_field"]:
			continue
		c["pos"] = {"y": int(p["pos"]["y"]), "x": int(p["pos"]["x"])}
		c["facing"] = p["facing"]
	parked = null
	in_challenge = false
	arena_name = ""
	_check_enemy_alerts()
	log_line("【挑战领域】" + why + " —— 返回" + String(LEVEL.get("name", "主地图")) + "。", "wheel")
	emit_changed()

# ---------------------------------------------------------------- 抽牌

func draw_card():
	if draw_deck.is_empty():
		if discard.is_empty():
			return null
		var top = discard.pop_back()
		draw_deck = shuffled(discard, _rules_rng)
		discard = [top]
		log_line("调度牌堆耗尽：洗回弃牌堆（保留堆顶）。", "sys")
	if draw_deck.is_empty():
		return null
	return draw_deck.pop_back()

func _draw_dispatch_cards(n: int) -> Array:
	var got: Array = []
	for i in n:
		var c = draw_card()
		if c == null:
			break
		got.append(c)
	return got

func draw(n: int) -> Array:
	var got := _draw_dispatch_cards(n)
	hand.append_array(got)
	if not got.is_empty() and play_mode == "coop":
		log_line("抽取 %d 张调度牌，加入当前席位的私有手牌。" % got.size(), "draw")
	elif not got.is_empty():
		var names: Array = []
		for c in got:
			names.append(card_text(c))
		log_line("抽到 " + "、".join(names) + " 进入调度区。", "draw")
	return got

func draw_upgrade(n: int) -> Array:
	var got: Array = []
	for i in n:
		if upg_deck.is_empty():
			upg_deck = _deck()
			log_line("升级牌堆耗尽：重洗。", "sys")
		got.append(upg_deck.pop_back())
	return got

# ---------------------------------------------------------------- 招募

func craft_cards(spec) -> Array:
	var out: Array = []
	if spec == null or (spec is Dictionary and (spec.is_empty() or spec.get("empty", false))):
		return out
	var s: Dictionary = spec
	if s.has("allOf"):
		for sub in s["allOf"]:
			out.append_array(craft_cards(sub))
		return out
	if s.has("anyOf"):
		return craft_cards(s["anyOf"][0])
	if s.has("distinctRanks"):
		for rank in shuffled([1, 2, 3, 4, 5, 6], _rules_rng).slice(0, int(s["distinctRanks"])):
			out.append(_make({"r": rank}))
		return out
	if s.has("count"):
		for i in int(s["count"]):
			out.append(_make(s))
		return out
	if s.has("tokens"):
		var vars := {}
		for tok in s["tokens"]:
			if not tok.has("v") or vars.has(tok["v"]):
				continue
			var candidates: Array[int] = []
			for base in range(1, 7):
				var legal := true
				for t in s["tokens"]:
					if t.get("v", "") == tok["v"]:
						var rank := base * int(t.get("mul", 1)) + int(t.get("add", 0))
						if rank < 1 or rank > 6:
							legal = false
				if legal:
					candidates.append(base)
			if candidates.is_empty():
				return []
			vars[tok["v"]] = pick(candidates, _rules_rng)
		for t in s["tokens"]:
			var token: Dictionary = t.duplicate()
			if t.has("v"):
				token["r"] = int(vars[t["v"]]) * int(t.get("mul", 1)) + int(t.get("add", 0))
			out.append(_make(token))

	return out

func recruit(char_key: String, pos = null) -> void:
	var c = _own_char(char_key)
	if c == null or is_floating_engine(c):
		return
	var target = pos if pos != null else (coop_spawn(coop_team) if coop_team > 0 else recruit_room())
	c["on_field"] = true
	c["pos"] = {"y": int(target["y"]), "x": int(target["x"])}
	c["facing"] = 1
	var using_shared := shared_upgrade_enabled and not is_summon(c)
	var grant_core: bool = not using_shared or not c.get("has_recruited", false)
	c["has_recruited"] = true
	if using_shared:
		_join_shared_upgrade(c)
	elif not is_camera(c):
		c["upgrade"] = []
	c["flags"] = {}
	c["shield"] = 0
	c["str"] = 0
	c["buffer"] = 0
	c["_active"] = {}
	c["_counts"] = {}
	var core = null
	for ab in c["def"]["abilities"]:
		if ab.get("core", false):
			core = ab
			break
	if core != null and not is_camera(c) and grant_core:
		c["upgrade"].append_array(craft_cards(core["cd"]))
	if first_recruit_key == null and not is_summon(c):
		first_recruit_key = c.key
	_refresh_upgrade_zone(c)
	log_line(("【召唤】" if is_summon(c) else "【招募】") + c["def"]["name"] + " 登场于 " + pos_name(c["pos"]) + "。", "good", String(c["key"]))
	_check_enemy_alerts()
	emit_changed()

# ---------------------------------------------------------------- 能力刷新

func upgrade_zone_label(c: Dictionary) -> String:
	return "共享升级区" if c.get("joined_shared", false) else "升级区"

func _join_shared_upgrade(c: Dictionary) -> void:
	if c.get("joined_shared", false):
		return
	shared_upgrade_cards.append_array(c["upgrade"])
	c["upgrade"] = shared_upgrade_cards
	c["joined_shared"] = true

func _enable_shared_upgrade() -> void:
	if shared_upgrade_enabled:
		return
	shared_upgrade_enabled = true
	for c in frontline_roles():
		_join_shared_upgrade(c)
	log_line("【无衣之袍，无胄之盟】前线角色的牌合并到共享升级区；能力和装备仍独立。", "upgrade")
	_refresh_shared_upgrade()

func _refresh_shared_upgrade() -> void:
	if _refreshing_shared:
		_shared_dirty = true
		return
	_refreshing_shared = true
	while true:
		_shared_dirty = false
		for c in frontline_roles():
			refresh_char(c)
		if not _shared_dirty:
			break
	_refreshing_shared = false

func refresh_char(c: Dictionary) -> void:
	if c.seat != coop_team and _coop_teams.has(c.seat):
		var previous := coop_team
		set_coop_team(c.seat)
		refresh_char(c)
		set_coop_team(previous)
		return
	if is_floating_engine(c):
		return
	# 装备和角色能力读同一批牌；先算装备，保证剑锤 CD 等本次即生效。
	if c.get("equip", null) != null:
		_update_relic_activation(c["equip"])
	var active_map := {}
	var counts := {}
	var newly_activated: Array = []
	for ab in c["def"]["abilities"]:
		var n := 0
		var cd_spec := ability_cd(c, ab)
		if ab.get("unlimited", false):
			# 白金可读全队共享区，不能在旧的 12 层保护上限截断。
			var cap := int(c["upgrade"].size()) if c["def_key"] == "platinum" else 12
			n = CardDB.count_matches(c["upgrade"], cd_spec, cap)
		else:
			n = 1 if CardDB.check(c["upgrade"], cd_spec)["ok"] else 0
		if ab.has("prereq") and not active_map.get(ab["prereq"], false):
			n = 0
		if ab.get("eternal", false):
			var history: Dictionary = c.get("eternal_counts", {})
			n = maxi(n, int(history.get(ab["key"], 0)))
			history[ab["key"]] = n
			c["eternal_counts"] = history
		active_map[ab["key"]] = n > 0
		counts[ab["key"]] = n
		if n > 0 and not c["_active"].get(ab["key"], false) and not (ab.get("eternal", false) and c.get("eternal_announced", {}).has(ab["key"])):
			newly_activated.append(ab)
	c["_active"] = active_map
	c["_counts"] = counts
	c["stats"] = compute_stats(c)
	# 首次激活效果可能改动升级区并重新结算（如芬④），不要覆盖内层计算。
	for ab in newly_activated:
		if ab.get("eternal", false):
			var announced: Dictionary = c.get("eternal_announced", {})
			announced[ab["key"]] = true
			c["eternal_announced"] = announced
		if RuleText.is_s_ability(ab):
			var activation_id := "%s/%d/%s" % [presentation_run_id, c.seat, c.def_key]
			if not _seen_s_activations.has(activation_id):
				_seen_s_activations[activation_id] = true
				_fx("s_activation", c, null, {"ability": ab.key, "ability_name": ab.name, "activation_id": activation_id})
		on_ability_activated(c, ab)
	if c["def_key"] == "platinum" and c["on_field"] and active(c, "a5"):
		_enable_shared_upgrade()

func ability_cd(c: Dictionary, ab: Dictionary) -> Dictionary:
	var spec: Dictionary = ab["cd"]
	if String(equip_relic(c).get("key", "")) == "r17":
		return CardDB.add_pair(spec)
	return spec

func active(c, key: String) -> bool:
	if c == null:
		return false
	return bool(c["_active"].get(key, false))

func count_of(c, key: String) -> int:
	if c == null:
		return 0
	return int(c["_counts"].get(key, 0))

func compute_stats(c: Dictionary) -> Dictionary:
	var atk := 1
	var rng := 1
	var k: String = c["def_key"]
	var has: Dictionary = c["_active"]
	if k == "melan":
		if has.get("a1", false):
			atk += 1
		atk += count_of(c, "a2")
	if k in ["istina", "yunji", "kroos"] and has.get("a1", false):
		rng += 1
	if k == "platinum":
		atk += count_of(c, "a1")
		rng += count_of(c, "a2")
	if k == "rope" and has.get("a1", false):
		rng += 1
	if k == "glaze":
		if has.get("a1", false):
			rng += 2
			atk += 3
		if has.get("a2", false):
			rng -= 1
		if has.get("a3", false):
			atk += 4
		if has.get("a4", false):
			rng += 1
		if has.get("a5", false):
			atk += 4
	if is_camera(c) and has.get("a3", false):
		atk += 3
	if k == "snakek" and has.get("a2", false):
		atk += 2
	if k == "yanyou" and has.get("a2", false):
		rng += 2
	if k == "chen" and has.get("a1", false):
		atk -= 1
	var eq := equip_relic(c)
	if eq.has("key"):
		if eq["key"] == "r19":
			rng += 2
		if eq["key"] == "r18":
			rng = 0
	# 泛用升级：升级区内每有一张点数为 6 的牌，攻击力 +1（不算激活能力）
	for card in c.get("upgrade", []):
		if int(card["rank"]) == 6:
			atk += 1
	return {"atk": atk, "range": rng}

func pct_bonus(c: Dictionary) -> int:
	var pct := 0
	if String(equip_relic(c).get("key", "")) == "r17":
		pct += 100
	if c["key"] == _team_field(c.seat, "first_recruit_key", null) and has_relic("r9", c.seat):
		pct += 100
	if c["flags"].get("r11turn", -1) == round:
		pct += 100
	return pct

func damage_pct(c: Dictionary) -> int:
	if is_summon(c):
		return 0
	var pct := 100 * relic_count("r20", c.seat)
	var roomv = room_of(c["pos"])
	if roomv != null and roomv.get("recruit", false) and has_relic("r8", c.seat):
		pct += 100
	return pct

func atk_of(c: Dictionary) -> int:
	if c.has("snapshot_atk"):
		return int(c.snapshot_atk)
	var base := int(c["stats"]["atk"])
	var pct := pct_bonus(c)
	return int(round(float(base) * (1.0 + float(pct) / 100.0)))

func str_of(c: Dictionary) -> int:
	return int(c["str"]) if int(c["str_round"]) == round else 0

## 先读取本轮有效值，而不是把上轮缓存重新标为本轮。
func add_round_strength(c: Dictionary, amount: int) -> void:
	c["str"] = str_of(c) + amount
	c["str_round"] = round

func hit_count(c: Dictionary) -> int:
	var n := 1
	if c["def_key"] == "kroos":
		if active(c, "a4"):
			n += 1
		if active(c, "a5"):
			n += 1
	# 陈①天赐之刃：本角色的攻击会额外造成一次伤害
	if c["def_key"] == "chen" and active(c, "a1"):
		n += 1
	return n

# ---------------------------------------------------------------- 藏品升级区
# 只有非装备藏品拥有独立的 upgrade 数组。
# 非装备独立收牌；装备由持有者升级区判定，不复制、不消耗角色的牌。

## 找到这件装备的持有者（没装备出去 / 持有者已退役则返回空字典）
func relic_holder(r: Dictionary) -> Dictionary:
	if r.has("instance_id"):
		var holder = char_by_key.get(r.get("holder_key", ""))
		if holder != null and holder.on_field and holder.equip != null and holder.equip.get("instance_id") == r.instance_id:
			return holder
	for c in chars:
		if c["on_field"] and is_same(c.get("equip", null), r):
			return c
	return {}

## 装备只读持有者的实际升级区；未装备时不拥有任何牌。
func relic_zone(r: Dictionary) -> Array:
	if r.get("equip", false):
		return relic_holder(r).get("upgrade", [])
	return r["upgrade"]

## 是否已激活（至少有一份）
func relic_active(r: Dictionary) -> bool:
	return int(r.get("activations", 0)) > 0

## 最多能激活几次：-1 = 无限升级
func relic_max_activations(r: Dictionary) -> int:
	return -1 if bool(r.get("unlimited", false)) else 1

## 把 DATA 里的藏品定义做成运行时实例（升级区为空、未激活）
func make_relic(def: Dictionary) -> Dictionary:
	var r: Dictionary = def.duplicate(true)
	if coop_team > 0:
		_coop_relic_serial += 1
		r["seat"] = coop_team
		r["instance_id"] = _instance_key("relic_%d" % _coop_relic_serial, coop_team)
	if not r.get("equip", false):
		r["upgrade"] = []
	r["activations"] = 0
	return r

func _relic_def(key: String) -> Dictionary:
	for x in DATA["RELICS"]:
		if String(x["key"]) == key:
			return x
	return {}

## 重新判定一件藏品的激活份数；0 → 正数 时结算「首次激活」效果
func refresh_relic(r: Dictionary) -> void:
	if _update_relic_activation(r):
		_refresh_all_chars()

func _update_relic_activation(r: Dictionary) -> bool:
	var before := int(r.get("activations", 0))
	var n := 0
	if not r.get("equip", false) or not relic_holder(r).is_empty():
		var zone := relic_zone(r)
		if r.get("unlimited", false):
			n = CardDB.count_matches(zone, r.get("cd", null))
		else:
			n = 1 if CardDB.check(zone, r.get("cd", null))["ok"] else 0
	r["activations"] = n
	if n > 0 and before <= 0:
		log_line("藏品【" + String(r.get("name", r["key"])) + "】凑齐〖" + CardDB.text(r.get("cd", null)) + "〗，已激活。", "good")
		if not r.get("activated_once", false):
			r["activated_once"] = true
			_on_relic_activated(r)
	return n != before

## 激活瞬间的效果（只在 0 → 正数 时结算一次）

func _open_thaw_transfer() -> void:
	while not thaw_waiting.is_empty():
		var actor = char_by_key.get(thaw_waiting.pop_front())
		if actor == null or not actor.on_field:
			continue
		var choices := frontline_roles().filter(func(unit): return unit.def_key != "istina" and not unit.get("has_thaw", false))
		if not choices.is_empty():
			modal = {"type": "thawTransfer", "choices": choices.map(func(unit): return unit.key), "owner": actor.key}
			return

func choose_thaw(key: String) -> bool:
	if modal == null or modal.get("type") != "thawTransfer" or not modal.choices.has(key):
		return false
	var target = _own_char(key)
	if target == null or not target.on_field or target.get("has_thaw", false):
		return false
	var ab: Dictionary = team_char("istina").def.abilities[1].duplicate(true)
	ab.key = "istina_thaw"
	target.has_thaw = true
	target.def = target.def.duplicate()
	target.def.abilities = target.def.abilities.duplicate()
	target.def.abilities.append(ab)
	modal = null
	log_line("【解冻】" + String(target.def.name) + " 获得此能力。", "upgrade")
	_refresh_upgrade_zone(target)
	emit_changed()
	return true

func _yunji_cells(c: Dictionary) -> Array:
	var cells := []
	for r in rooms:
		if not r.get("locked", false) and distance(c.pos, r) <= effective_range(c, r):
			cells.append({"x": int(r.x), "y": int(r.y)})
	return cells

func _yunji_splash(c: Dictionary, center: Dictionary, group: int) -> void:
	var board := rooms
	for enemy in enemies.duplicate():
		if game_over or not is_same(rooms, board):
			break
		var offset := (_cell(enemy.pos) - _cell(center)).abs()
		if offset.x <= 1 and offset.y <= 1 and enemy.hp > 0:
			damage_enemy(enemy, 3 if active(c, "a5") else 1, {"source": c, "kill_group": group})

func choose_yunji_cell(y: int, x: int) -> bool:
	if modal != null or pending == null or pending.type not in ["yunjiCells", "yunjiStep"]:
		return false
	var selected := {"x": x, "y": y}
	if not pending.targets.has(selected):
		return false
	var c: Dictionary = pending.char
	if pending.type == "yunjiStep":
		pending = null
		move_char(c, selected)
		after_action(c)
		return true
	if pending.picked.has(selected) or not _yunji_cells(c).has(selected):
		return false
	pending.picked.append(selected)
	pending.targets.erase(selected)
	if pending.picked.size() < 2:
		emit_changed()
		return true
	var centers: Array = pending.picked
	pending = null
	var group := _next_kill_group()
	var board := rooms
	for center in centers:
		if game_over or not is_same(rooms, board):
			break
		for enemy in enemies.duplicate():
			if _cell(enemy.pos) == _cell(center) and enemy.hp > 0 and is_same(rooms, board):
				perform_attack(c, enemy, {"kill_group": group, "defer_splash": true})
		if is_same(rooms, board) and active(c, "a1"):
			_yunji_splash(c, center, group)
	after_action(c)
	return true

func _on_role_move(c: Dictionary, origin: Vector2i) -> void:
	var dest := _cell(c.pos)
	if dest == origin:
		return
	if c.def_key == "fengxu" and active(c, "a3"):
		var count := chars.filter(func(unit):
			if not unit.on_field or is_summon(unit):
				return false
			var off := (_cell(unit.pos) - dest).abs()
			return off.x <= 1 and off.y <= 1).size()
		heal_core(count, c)
	if c.def_key != "yunji":
		return
	var extras: Array = c.flags.get("flight_choices", [])
	if origin.y != dest.y and active(c, "a2"):
		extras.append({"kind": "attack"})
	var next := dest + (dest - origin).sign()
	if active(c, "a4") and _walkable(next) and enemies.any(func(e): return e.hp > 0 and _cell(e.pos) == dest):
		extras.append({"kind": "step", "origin": dest, "dest": next})
	c.flags.flight_choices = extras

func _next_role_action(c: Dictionary) -> bool:
	var queue: Array = c.flags.get("flight_choices", [])
	while not queue.is_empty():
		var item: Dictionary = queue.pop_front()
		if item.kind == "attack":
			var choice := _basic_attack_choice(c, "forced_basic")
			if choice.is_empty():
				continue
			pending = choice
		else:
			if _cell(c.pos) != item.origin or not _walkable(item.dest):
				continue
			pending = {"type":"yunjiStep", "char":c, "targets":[{"x":item.dest.x, "y":item.dest.y}]}
		emit_changed()
		return true
	var basics: Array = c.flags.get("random_basics", [])
	while not basics.is_empty():
		var kind: String = basics.pop_front()
		match kind:
			"attack":
				var choice := _basic_attack_choice(c, "forced_basic")
				if choice.is_empty():
					continue
				pending = choice
			"move":
				var moves := move_targets(c)
				if moves.is_empty():
					continue
				pending = {"type":"moveTarget", "char":c, "targets":moves, "after":"forced_basic"}
			"occupy":
				var tasks := tasks_in_room(c)
				if tasks.is_empty():
					continue
				pending = {"type":"occupyTarget", "char":c, "tasks":tasks, "after":"forced_basic"}
		emit_changed()
		return true
	c.flags.erase("random_basics")
	return false

func _on_relic_activated(r: Dictionary) -> void:
	if String(r["key"]) == "r2":
		_recruit_yanyou()

## ◆2 天师锦囊：首次激活时生成实体召唤物【炎佑】（场上最多一名）
func _recruit_yanyou() -> void:
	var y = team_char("yanyou")
	if y == null or y["on_field"]:
		return
	recruit(y.key)

func _refresh_all_chars() -> void:
	for c in team_chars():
		if c["on_field"]:
			refresh_char(c)

## 该角色当前生效的装备类藏品（未激活的藏品一律不生效）
func equip_relic(c) -> Dictionary:
	if c == null:
		return {}
	var eq = c.get("equip", null)
	if eq == null or not relic_active(eq):
		return {}
	return eq

## 把当前待分配的升级牌放进某件藏品的升级区（UI 调这个）
## 无限升级藏品（unlimited）可以一直放牌；已激活的普通藏品不再收牌，免得白扔。
func assign_upgrade_to_relic(relic_key: String) -> void:
	if pending_upgrades.is_empty():
		return
	var r = null
	for x in relics:
		if String(x["key"]) == relic_key:
			r = x
			break
	if r == null:
		log_line("没有藏品【" + relic_key + "】，无法分配。", "dim")
		return
	if r.get("equip", false):
		log_line("装备不单独收牌，请把升级牌分给持有者。", "dim")
		return
	if relic_max_activations(r) != -1 and relic_active(r):
		log_line("藏品【" + String(r.get("name", r["key"])) + "】已激活，不再收牌。", "dim")
		return
	var item: Dictionary = pending_upgrades.pop_front()
	relic_zone(r).append(item["card"])
	log_line("「" + card_text(item["card"]) + "」→ 【" + String(r.get("name", r["key"])) + "】的升级区。", "upgrade")
	# refresh_relic 在「凑齐〖CD〗」时会写一条 good 级别的激活日志
	refresh_relic(r)
	if pending_upgrades.is_empty():
		modal = null
	emit_changed()

## 至少有一份该藏品已激活
func has_relic(key: String, slot: int = -1) -> bool:
	return relic_count(key, slot) > 0

## 已激活份数（无限升级算多次）
func relic_count(key: String, slot: int = -1) -> int:
	var n := 0
	for r in _team_field(coop_team if slot < 0 else slot, "relics", []):
		if r["key"] == key:
			n += int(r.get("activations", 0))
	return n

func on_ability_activated(c: Dictionary, ab: Dictionary) -> void:
	if has_relic("r11") and not is_summon(c):
		c["flags"]["r11turn"] = round
	if c["def_key"] == "makiri" and ab["key"] == "a1" and not makiri_first_paid:
		makiri_first_paid = true
		gain_upgrade_cards(2, "入场安排")
	if ab.get("high", false):
		return
	if c["def_key"] == "fang" and ab["key"] == "a4" and not c["flags"].get("a4done", false):
		c["flags"]["a4done"] = true
		var names: Array = []
		for i in 2:
			var card = draw_card()
			if card == null:
				break
			c["upgrade"].append(card)
			names.append(card_text(card))
		if not names.is_empty():
			log_line("【轻量化行军】" + c["def"]["name"] + " 的升级区获得 " + "、".join(names) + "。", "good")
			_refresh_upgrade_zone(c)
	if (c.def_key == "istina" and ab.key == "a2") or ab.key == "istina_thaw":
		if not c.get("thaw_used", false):
			c.thaw_used = true
			for i in 2:
				var top = draw_card()
				if top != null:
					c.upgrade.append(top)
			log_line("【解冻】" + String(c.def.name) + " 首次激活，将堆顶牌加入升级区。", "upgrade")
			thaw_waiting.append(c.key)
			_refresh_upgrade_zone(c)
	# S 级真正激活用独立演出；统领实际发动仍保留原有反馈。
	if not RuleText.is_s_ability(ab):
		ability_activated.emit(c, ab)

# ---------------------------------------------------------------- 回合

func begin_setup(keys) -> void:
	if phase != "setup":
		return
	var arr: Array = keys if keys is Array else [keys]
	var picked: Array = []
	for k in arr:
		if char_by_key.has(k):
			picked.append(k)
	picked = picked.slice(0, 2)
	if picked.is_empty():
		return
	setup_choices = []
	var start := recruit_room()
	phase = "play"
	for k in picked:
		recruit(k, start)
	if longspring.is_empty():
		start_round()
	else:
		open_longspring_map()

func _round_draw_count(slot: int, entering: bool) -> int:
	if not entering: return ROUND_DRAW
	var held: Array = coop_hands.get(slot, hand) if play_mode == "coop" else hand
	return clampi(HAND_LIMIT - held.size(), 0, ROUND_DRAW)

func start_round(entering_longspring := false) -> void:
	if game_over or level_won:
		return
	round += 1
	_coop_ended_slots.clear()
	var slots: Array = coop_slots if play_mode == "coop" else [0]
	for slot in slots:
		var discards: Dictionary = _team_field(slot, "hand_discards_this_round", {})
		discards.clear()
		var flags: Dictionary = _team_field(slot, "turn_flags", {})
		flags["fangWild"] = false
		flags["fangWildUsed"] = false
	phase = "draw"
	# 陈④在清空防护以前判断；发牌等时间之轮（包括新地图整备）结算完。
	var chen_seats: Array = []
	for c in chars:
		if c["on_field"] and c["def_key"] == "chen" and int(c["flags"].get("chenA4", -1)) >= 0:
			var a4round := int(c["flags"]["chenA4"])
			c["flags"]["chenA4"] = -1
			if a4round < round and int(c["shield"]) < 4:
				chen_seats.append(c.seat)
	for c in chars:
		c["str"] = 0
		c["str_round"] = round
		if c["on_field"]:
			c["shield"] = 0
	# 敌人身上的「力量」只在本轮内有效（如格雷伊②电解性触碰）
	for e in enemies:
		e["str"] = 0
		e["vulnerable"] = 0
	if not wheel_fired.has(round):
		for w in LEVEL.get("timeWheel", []):
			if int(w.round) == round:
				wheel_fired[round] = true
				_fire_wheel(w)
	for slot in chen_seats:
		var dcard = draw_card()
		if dcard != null:
			dcard["suit"] = "D"
			if play_mode == "coop":
				if not _prepared_cards.has(slot):
					_prepared_cards[slot] = []
				_prepared_cards[slot].append(dcard)
			else:
				hand.append(dcard)
			log_line("【持刀格斗术】陈 防护不足 4 层，获得 " + ("1 张方块调度牌。" if play_mode == "coop" else card_text(dcard) + "。"), "good")
	var previous := coop_team
	for slot in slots:
		set_coop_team(slot)
		_apply_round_shields()
	set_coop_team(previous)
	if play_mode == "coop":
		for slot in slots:
			var cards := _draw_dispatch_cards(_round_draw_count(slot, entering_longspring))
			_coop_round_draws[slot] = cards
			log_line("【轮初发牌】席位 %d 获得 %d 张基础调度牌。" % [slot, cards.size()], "draw")
	else:
		draw(_round_draw_count(0, entering_longspring))
	phase = "play"
	if play_mode != "coop":
		var snake = team_char("snakek")
		if not a5_queue.is_empty() and snake != null and snake.on_field:
			_open_a5_pick(snake)
	log_line("—— 第 " + str(round) + " 轮 · 我方回合 ——", "round")
	emit_changed()

func _apply_round_shields() -> void:
	var snake = team_char("snakek")
	if snake != null and snake.on_field and active(snake, "a3"):
		give_shield(snake, 4, snake)
		log_line("【壳状防御】" + snake.def.name + " 获得 4 层防护。", "good")
	for car in _active_cameras():
		if active(car, "a2"):
			give_shield(car, 2, car)
			log_line("【反侦查设备】摄影小车获得 2 层防护。", "good")

func _fire_wheel(w: Dictionary) -> void:
	log_line("【时间之轮 T" + str(int(w["round"])) + "】" + w["name"] + " —— " + w["desc"], "wheel")
	if w.has("domain"):
		enter_challenge_domain(w["domain"], w)
	elif w.has("spawn"):
		for region in _region_count():
			var spot := CoopRules.pos_in_region(w.get("at", {"y": 1, "x": 5}), region, _region_size)
			if _walkable(_cell(spot)):
				spawn_enemy(w.spawn, spot)
	if w.has("reinforcement"):
		for region in _region_count():
			_spawn_reinforcement(w["reinforcement"], region)
	if w.has("freezeFloors"):
		for r in rooms:
			if int(r.get("local_y", r.y)) in w["freezeFloors"]:
				for task in r["tasks"]:
					if not task["done"]:
						task["frozen"] = true

func _spawn_reinforcement(spec: Dictionary, region: int) -> void:
	var best: Dictionary = {}
	var best_dist := -1
	var units := chars.filter(func(c): return c.on_field)
	for local_spot in spec["spots"]:
		var spot := CoopRules.pos_in_region(local_spot, region, _region_size)
		if not _walkable(_cell(spot)) or enemies.any(func(e): return e["pos"] == spot):
			continue
		var near := UNREACHABLE
		for c in units:
			near = mini(near, distance(spot, c["pos"]))
		if near >= int(spec["minDistance"]) and near > best_dist:
			best = spot
			best_dist = near
	if best.is_empty():
		log_line("【警报试鸣】无合格落点，本次未投放巡查增援。", "dim")
		return
	spawn_enemy(spec["key"], best)
	log_line("【警报试鸣】巡查增援已处于警戒。", "bad")

# ---------------------------------------------------------------- 出牌

func can_play(card: Dictionary, as_suit = null) -> bool:
	if discard.is_empty():
		return true
	var top = discard[discard.size() - 1]
	var suit: String = as_suit if as_suit != null else card["suit"]
	return int(card["rank"]) == int(top["rank"]) or suit == top["suit"]

func has_legal_play() -> bool:
	if discard.is_empty():
		return true
	var top = discard[discard.size() - 1]
	var fang = team_char("fang")
	var can_wild = fang != null and fang["on_field"] and active(fang, "a1") and turn_flags["fangWild"] and not turn_flags["fangWildUsed"]
	for c in hand:
		if int(c["rank"]) == int(top["rank"]) or c["suit"] == top["suit"] or (can_wild and top["suit"] == "C"):
			return true
	return false

func stuck_pass(index: int) -> bool:
	if _longspring_solo_waiting():
		return false
	if phase != "play" or pending != null:
		return false
	if has_legal_play():
		return false
	if index < 0 or index >= hand.size():
		return false
	var card := _discard_from_hand(index)
	log_line("调度区没有牌能响应 " + card_text(discard[discard.size() - 2]) + "，弃置 " + card_text(card) + " 并结束出牌阶段。", "dim")
	end_play_phase()
	return true

func play_card(index: int, use_as_club: bool = false) -> bool:
	if phase != "play" or pending != null or modal != null or _longspring_solo_waiting():
		return false
	if index < 0 or index >= hand.size():
		return false
	var card = hand[index]
	var as_suit = null
	if use_as_club:
		var fang = team_char("fang")
		if fang == null or not fang["on_field"] or not active(fang, "a1") or not turn_flags["fangWild"] or turn_flags["fangWildUsed"]:
			return false
		as_suit = "C"
	if not can_play(card, as_suit):
		return false
	if use_as_club:
		turn_flags["fangWildUsed"] = true
		turn_flags["fangWild"] = false
	hand.remove_at(index)
	_resolve_dispatch_card(card, as_suit)
	return true

## The cooperative queue removes and validates the physical card at acceptance.
func resolve_coop_card(card: Dictionary) -> bool:
	if play_mode != "coop" or phase != "play" or pending != null or modal != null:
		return false
	var as_suit = card.get("usedAs")
	_resolve_dispatch_card(card, as_suit)
	return true

func _resolve_dispatch_card(card: Dictionary, as_suit) -> void:
	discard.append({"id": card["id"], "rank": card["rank"], "suit": card["suit"], "usedAs": as_suit})
	if as_suit == "C":
		_fx("command", team_char("fang"), null, {"ability": "a1"})
	var label := card_text(card)
	if as_suit != null and as_suit != card["suit"]:
		label += "（视为♣）"
	log_line("打出 " + label + "，响应花色 " + CardDB.SUIT_SYM.get(as_suit if as_suit != null else card["suit"], ""), "play")

	var play_suit: String = as_suit if as_suit != null else card["suit"]
	current_rank = int(card["rank"])
	var q: Array = []
	for c in team_chars():
		if not c["on_field"]:
			continue
		if char_suits(c).has(play_suit):
			q.append(c)
	if q.is_empty():
		dispatch_progress += 1
		log_line("没有单位被调度 · 调度进度 %d/%d。" % [dispatch_progress, DISPATCH_PROGRESS_TARGET], "dim")
		if dispatch_progress == DISPATCH_PROGRESS_TARGET:
			dispatch_progress = 0
			log_line("【调度进度】已满并清零，抽 1 张调度牌。", "good")
			if draw(1).is_empty():
				log_line("没有可抽取的调度牌。", "dim")
		emit_changed()
		return
	dispatch_queue = q
	phase = "dispatch"
	next_dispatch()

func char_suits(c: Dictionary) -> Array:
	if is_floating_engine(c):
		return []
	var suits: Array = [c["def"]["suit"]]
	var istina = team_char("istina", c.seat)
	if istina != null and istina.on_field and active(istina, "a5") and not is_summon(c):
		for suit in ["D", "H"]:
			if not suits.has(suit):
				suits.append(suit)
	# 镜匠⑤「多面镜」：所有花色都是本角色的所属花色
	if String(c["def_key"]) == "kaleido" and active(c, "a5"):
		suits = ["S", "H", "C", "D"]
	# ◆4~◆7 桂花杯：装备者的所属花色添加对应花色（未激活的藏品不生效）
	var eq := equip_relic(c)
	if RELIC_SUIT.has(String(eq.get("key", ""))):
		var add := String(RELIC_SUIT[String(eq["key"])])
		if not suits.has(add):
			suits.append(add)
	return suits

func next_dispatch() -> void:
	var c = null
	while not dispatch_queue.is_empty():
		var x = dispatch_queue.pop_front()
		if x["on_field"]:
			c = x
			break
	if c == null:
		pending = null
		phase = "play"
		emit_changed()
		return
	if c.def_key == "fengxu" and active(c, "a1") and c.flags.get("wind_draw_round", -1) != round:
		c.flags.wind_draw_round = round
		for slot in coop_slots:
			if slot != c.seat:
				var cards := _draw_dispatch_cards(1)
				other_seat_draw.emit(slot, cards)
				log_line("【行崖客】席位 %d 抽 %d 张调度牌。" % [slot, cards.size()], "good")
	c["dispatched"] = int(c["dispatched"]) + 1
	c["last_rank"] = current_rank
	c["flags"]["dispatching"] = true
	var dispatch_note := "（无牌调度）" if current_rank == 0 else "（点数 " + str(RANK_NAME.get(current_rank, "?")) + "）"
	log_line("【调度】" + c["def"]["name"] + dispatch_note, "dispatch")

	# 镜匠①内心投影：可以完成两次不同行动，也可以待机提前结束。
	if c["def_key"] == "kaleido" and active(c, "a1"):
		log_line("【内心投影】" + c["def"]["name"] + " 本次调度可执行两个不同的行动；只完成一次后待机不扣血。", "good")
		start_multi(c, 2, ["attack", "move", "occupy", "tactic"], "内心投影", true)
		return
	pending = {"type": "action", "char": c}
	emit_changed()

func end_dispatch_char() -> void:
	if game_over:
		return
	var fang_finished = null
	for c in team_chars():
		if c["def_key"] == "fang" and c["flags"].get("dispatching", false):
			fang_finished = c
		if c.flags.get("dispatching", false):
			_voice_actions.erase(c.key)
		c["flags"]["dispatching"] = false
	pending = null
	if fang_finished != null and _open_fang_support(fang_finished):
		return
	next_dispatch()

func _open_fang_support(c: Dictionary) -> bool:
	if int(c["flags"].get("a2last", -1)) == round:
		return false
	c["flags"]["a2last"] = round
	if not active(c, "a2"):
		return false
	var targets := front_chars().filter(func(t): return t != c and not is_floating_engine(t))
	if targets.is_empty():
		return false
	var card = draw_card()
	if card == null:
		return false
	pending = {"type": "fangSupport", "char": c, "card": card, "targets": targets}
	log_line("【支援号令】选择另一名角色，令其升级区获得 " + card_text(card) + "。", "good")
	emit_changed()
	return true

func choose_fang_support(char_key: String) -> void:
	if pending == null or pending.get("type", "") != "fangSupport":
		return
	var target = _own_char(char_key)
	if target == null or not target["on_field"] or is_floating_engine(target) or not pending["targets"].has(target):
		return
	var card: Dictionary = pending["card"]
	pending = null
	target["upgrade"].append(card)
	log_line("【支援号令】" + card_text(card) + " → " + target["def"]["name"] + " 的升级区。", "upgrade")
	_refresh_upgrade_zone(target)
	next_dispatch()

## 保留空壳：BattleScreen 仍会调用（旧◆7 墨黑追加调度弹窗已删除）
func choose_dispatch_pick(char_key: String) -> void:
	pass

func skip_dispatch_pick() -> void:
	pass

# ---------------------------------------------------------------- 行动

func available_actions(c) -> Array:
	var acts: Array = []
	if c == null or is_floating_engine(c):
		return acts
	var has_target := false
	for e in enemies:
		if can_attack(c, e):
			has_target = true
			break
	if c.def_key == "yunji" and active(c, "a5"):
		has_target = _yunji_cells(c).size() >= 2
	acts.append({"key": "attack", "kind": "attack", "name": "攻击", "ok": has_target})
	acts.append({"key": "move", "kind": "move", "name": "移行", "ok": move_targets(c).size() > 0})
	acts.append({"key": "occupy", "kind": "occupy", "name": "占领", "ok": _can_take_action(c, "occupy") and not tasks_in_room(c).is_empty()})
	var tac := available_tactics(c)
	if not tac.is_empty():
		acts.append({"key": "tactic", "kind": "tactic", "name": "战术", "ok": true, "tactics": tac})
	acts.append({"key": "skip", "kind": "skip", "name": "待机", "ok": true})
	if c["flags"].get("guofu_running", false):
		return acts.filter(func(a): return _can_take_action(c, a["kind"]))
	# 多段基础行动（如芬⑤藏锋）：只保留本段允许的行动
	if c["flags"].get("multi", null) != null:
		var filtered: Array = []
		for a in acts:
			if _multi_allows(c, String(a["kind"])):
				filtered.append(a)
		acts = filtered
	if _is_assisted(c):
		return acts.filter(func(a): return _can_take_action(c, a["kind"]))
	return acts

func available_tactics(c: Dictionary) -> Array:
	var out: Array = []
	if _is_assisted(c):
		return out
	for ab in c["def"]["abilities"]:
		if not ab.get("tactic", false) or ab.get("command", false):
			continue
		if not active(c, ab["key"]) or tactic_used(c, ab):
			continue
		if ab.get("high", false) and not enough_for_high(c, ab):
			continue
		var id := String(c["def_key"]) + ":" + String(ab["key"])
		if id == "fengxu:a2" and not chars.any(func(target): return target.on_field and target.seat != c.seat and not is_summon(target)):
			continue
		if id == "greyy:a4" and not enemies.any(func(e): return e.hp > 0 and e.pos.y == c.pos.y):
			continue
		if id == "greyy:a5" and enemies.is_empty():
			continue
		if id == "wayfarer:a1" and floating_engine_targets(c).is_empty():
			continue
		if id == "folivo:a1" and _active_cameras().size() >= (3 if active(c, "a4") else 2):
			continue
		if id == "folivo:a2" and _assist_choices(c, "camera").is_empty():
			continue
		if id == "makiri:a2" and _assist_choices(c, "ally").is_empty():
			continue
		if id == "makiri:a3" and makiri_heal_round == round:
			continue
		if id == "makiri:a4" and not frontline_roles().any(func(x): return not tasks_in_room(x).is_empty()):
			continue
		out.append(ab)
	var makiri = team_char("makiri")
	if c["def_key"] != "makiri" and not is_summon(c) and makiri != null and makiri["on_field"] and active(makiri, "a3") and makiri_heal_round != round:
		var shared: Dictionary = makiri["def"]["abilities"][2].duplicate()
		shared["key"] = "makiri_shared_heal"
		out.append(shared)
	# 装备类藏品提供的战术（◆1 打乱CD / ◆10 留春 / ◆16 药枚）
	var et := equip_tactic(c)
	if not et.is_empty() and not tactic_used(c, et):
		out.append(et)
	return out

## 装备类藏品挂在这名角色身上的战术；未激活的藏品不提供战术（规则 §54）
func equip_tactic(c) -> Dictionary:
	if c == null:
		return {}
	var eq := equip_relic(c)
	if not eq.has("key"):
		return {}
	var k := String(eq["key"])
	if k == "r1":
		return {"key": "eq_r1", "name": "一串钱伥", "tactic": true, "equip": true,
			"desc": ["战术：将牌堆顶两张升级牌加入装备者的升级区"]}
	if k == "r10":
		return {"key": "eq_r10", "name": "留春", "tactic": true, "equip": true, "limited": true,
			"desc": ["限定战术：复制本角色升级区内的所有牌到调度区"]}
	if k == "r16":
		return {"key": "eq_r16", "name": "药枚", "tactic": true, "equip": true, "limited": true,
			"desc": ["限定战术：所有角色获得 1 层缓冲"]}
	return {}

func enough_for_high(c: Dictionary, ab: Dictionary) -> bool:
	return CardDB.check(c["upgrade"], ability_cd(c, ab))["ok"]

func tactic_used(c: Dictionary, ab: Dictionary) -> bool:
	if ab.get("limited", false) or ab.get("oncePerGame", false):
		return used_limited.get(c["key"] + ":" + ab["key"], false)
	return c["flags"].get("usedTactics", {}).get(str(round) + ":" + ab["key"], false)

func mark_tactic(c: Dictionary, ab: Dictionary) -> void:
	if ab.get("limited", false) or ab.get("oncePerGame", false):
		used_limited[c["key"] + ":" + ab["key"]] = true
		log_line("【限定】" + c["def"]["name"] + " 的「" + ab["name"] + "」本局已使用。", "dim")
		return
	if not c["flags"].has("usedTactics"):
		c["flags"]["usedTactics"] = {}
	c["flags"]["usedTactics"][str(round) + ":" + ab["key"]] = true

## 该角色对「某个位置」的有效攻击距离（跨层加成统一在这里算）
## stats.range 已经包含 ◆19 +2 / ◆18 置 0 这类装备加成；
## 安比尔④「攻击上一层或下一层的敌人时攻击距离再 +1」是额外加成，
## 与 ◆18 叠加时按「基础射程 0 + 跨层 1 = 1」处理（「变为 0」只压基础射程）。
func effective_range(c: Dictionary, target_pos) -> int:
	var rng := int(c.get("stats", {}).get("range", 1))
	if target_pos == null or c.get("pos", null) == null:
		return rng
	if String(c["def_key"]) == "glaze" and active(c, "a4") and int(c["pos"]["y"]) != int(target_pos["y"]):
		rng += 1
	return rng

func can_attack(c, e) -> bool:
	if c != null and is_floating_engine(c):
		return false
	if c == null or c.get("pos", null) == null or e == null:
		return false
	var d := distance(c["pos"], e["pos"])
	if d > 1 and (e.get("def", {}).get("role") == "sniper" or e.get("image_uid", -1) >= 0):
		return false
	if d > effective_range(c, e["pos"]):
		return false
	if c["def_key"] == "glaze":
		var ok_rank := 5
		if active(c, "a2"):
			ok_rank = 4
		if int(c["last_rank"]) > 0 and int(c["last_rank"]) < ok_rank:
			return false
	# 「每回合只能攻击一次」只有安比尔⑤有，不能套在其他角色的⑤上
	if c["def_key"] == "glaze" and active(c, "a5") and c["flags"].get("attackedRound", -1) == round:
		return false
	return true

func move_targets(c: Dictionary, max_step: int = 1) -> Array:
	if c.get("pos", null) == null or is_floating_engine(c):
		return []
	var start := _cell(c["pos"])
	var out: Array = []
	if c.def_key == "yunji" and active(c, "a2"):
		for off in [Vector2i.UP, Vector2i.DOWN]:
			var vert: Vector2i = start + off
			if _walkable(vert):
				out.append({"y": vert.y, "x": vert.x})
	for cell in _distances_from(start, max_step):
		if cell != start and not out.has({"y": cell.y, "x": cell.x}):
			out.append({"y": cell.y, "x": cell.x})
	return out

func task_available(t: Dictionary, slot: int = -1) -> bool:
	if t.get("coop_kind") == "module" and int(module_uses.get(t.region, t.completed)) >= CoopRules.MODULE_LIMIT:
		return false
	if t.get("coop_kind") == "contribution" and t.contributors.has(coop_team if slot < 0 else slot):
		return false
	return not t["done"] and not t.get("frozen", false) and not t.get("guardLocked", false) and int(t["progress"]) < int(t["need"])

func tasks_in_room(c: Dictionary) -> Array:
	var r = room_of(c["pos"])
	if r == null or r.get("locked", false):
		return []
	var tasks: Array = r.get("tasks", [])
	return tasks.filter(task_available.bind(int(c.get("seat", coop_team))))

func do_action(kind: String, extra = null) -> void:
	if pending == null or modal != null or pending.get("type", "") != "action":
		return
	var c = pending["char"]
	var guofu: bool = c["flags"].get("guofu_running", false)
	if kind == "skip":
		if guofu or _is_assisted(c):
			after_action(c)
			return
		if c["flags"].get("multi", null) != null:
			var mm = c["flags"]["multi"]
			log_line("【" + String(mm["tag"]) + "】提前结束。", "dim")
			c["flags"].erase("multi")
		end_dispatch_char()
		return
	if (not guofu and not _multi_allows(c, kind)) or not _can_take_action(c, kind):
		return
	var pick: Dictionary
	if kind == "attack":
		pick = _basic_attack_choice(c)
		if pick.is_empty():
			return
	elif kind == "move":
		var dests := move_targets(c)
		if dests.is_empty():
			return
		pick = {"type": "moveTarget", "targets": dests}
	elif kind == "occupy":
		var tasks := tasks_in_room(c)
		if tasks.is_empty():
			return
		pick = {"type": "occupyTarget", "tasks": tasks}
	elif kind == "tactic":
		var tac := available_tactics(c)
		if tac.is_empty():
			return
		pick = {"type": "tacticPick", "tactics": tac}
	else:
		return
	var mrec = c["flags"].get("multi", null)
	if mrec != null and not guofu:
		mrec["used"].append(kind)
	# Additional actions within a multi-step tactic keep its first damage across UI callbacks.
	var keep_sequence: bool = bool(pending.get("multi", false)) and c.flags.get("multi", {}).get("tag", "") not in ["内心投影", "盈满活力"]
	if not keep_sequence or not _voice_actions.has(c.key):
		_begin_voice_action(c)
	pick["base_kind"] = kind
	pick["char"] = c
	pending = pick
	emit_changed()

# ---------------------------------------------------------------- 攻击

func _basic_attack_choice(c: Dictionary, after := "") -> Dictionary:
	var targets := enemies.filter(func(e): return can_attack(c, e))
	var choice := _attack_choice(c, targets, after)
	var needed := 2 if choice.type == "yunjiCells" else 1
	return choice if choice.targets.size() >= needed else {}

func _attack_choice(c: Dictionary, targets: Array, after := "") -> Dictionary:
	if c.def_key == "yunji" and active(c, "a5"):
		return {"type": "yunjiCells", "char": c, "targets": _yunji_cells(c), "picked": [], "after": after}
	var choice := {"type": "attackTarget", "char": c, "targets": targets, "after": after}
	if (c["def_key"] == "platinum" and active(c, "a4")) or (c["def_key"] == "yanyou" and active(c, "a2")):
		choice["type"] = "attackMulti"
		choice["picked"] = []
	return choice

func can_choose_attack_enemy(e: Dictionary) -> bool:
	if not enemies.has(e) or e.hp <= 0:
		return false
	if pending.get("after", "") == "greyy_a4":
		var field: Dictionary = pending.char.flags.greyy_field
		return field.board == presentation_board and e.pos.y == field.floor and field.remaining.has(e.uid)
	return can_attack(pending.char, e)

func choose_attack_target(enemy_uid_: int) -> void:
	if pending == null or pending.get("type", "") not in ["attackTarget", "attackMulti"]:
		return
	var e = null
	for x in pending["targets"]:
		if int(x["uid"]) == enemy_uid_ and can_choose_attack_enemy(x):
			e = x
			break
	if e == null:
		return
	if pending["type"] == "attackMulti":
		var picked: Array = pending["picked"]
		if picked.has(enemy_uid_):
			picked.erase(enemy_uid_)
		else:
			picked.append(enemy_uid_)
		emit_changed()
		return
	if pending["char"]["def_key"] == "snakek" and active(pending["char"], "a2"):
		pending = {"type": "snakekMode", "char": pending["char"], "enemy": e,
			"base_kind": pending.get("base_kind", "")}
		emit_changed()
		return
	var ch = pending["char"]
	var tag := String(pending.get("after", ""))
	if tag == "greyy_a4":
		ch.flags.greyy_field.remaining.erase(enemy_uid_)
	pending = null
	perform_attack(ch, e)
	if tag == "melan_a5":
		_melan_a5_step(ch)
		return
	if tag == "chen_a5":
		_chen_a5_after_attack(ch)
		return
	after_action(ch)

func confirm_multi_attack() -> void:
	if pending == null or pending.get("type", "") != "attackMulti":
		return
	var ch: Dictionary = pending["char"]
	var picked: Array = pending["picked"]
	var targets: Array = pending["targets"].filter(func(e):
		return picked.has(int(e["uid"])) and enemies.has(e) and can_attack(ch, e))
	if targets.is_empty():
		return
	var attack_rooms := rooms
	var discard_half: bool = ch["def_key"] == "platinum" and active(ch, "a1")
	pending = null
	var group := _next_kill_group()
	for e in targets:
		if game_over or not is_same(rooms, attack_rooms):
			break
		perform_attack(ch, e, {"defer_attack_end": true, "kill_group": group})
	if discard_half:
		_platinum_attack_end(ch)
	after_action(ch)

## 玫兰莎③前突斩：落点确定后，对所在的前后共三个房间造成等同攻击力的伤害
func _melan_a3_blast(c: Dictionary) -> void:
	_fx_tactic(c, "a3")
	var dmg := atk_of(c) + str_of(c)
	var around: Array = []
	for e in enemies:
		if distance(c["pos"], e["pos"]) <= 1:
			around.append(e)
	var group := _next_kill_group()
	for e in around:
		_fx("impact", c, e)
		damage_enemy(e, dmg, {"source": c, "kill_group": group})
	log_line("【前突斩】" + c["def"]["name"] + " 突进至 " + pos_name(c["pos"]) + "，波及 " + str(around.size()) + " 名敌人。", "attack")
	after_action(c)

## 玫兰莎⑤跃步连环斩：操控触发三次「移行，攻击」，每一步都等玩家选
func _melan_a5_step(c: Dictionary) -> void:
	var seq = c["flags"].get("melanA5", null)
	if seq == null:
		after_action(c)
		return
	seq["left"] = int(seq["left"]) - 1
	seq["stage"] = "move"
	_melan_a5_open(c)

func _melan_a5_open(c: Dictionary) -> void:
	if game_over:
		return
	var seq: Dictionary = c["flags"]["melanA5"]
	if int(seq["left"]) <= 0:
		c["flags"].erase("melanA5")
		log_line("【跃步连环斩】三段突进结束。", "attack")
		after_action(c)
		return
	if String(seq["stage"]) == "move":
		var dests := move_targets(c, 1)
		if dests.is_empty():
			seq["stage"] = "attack"
			_melan_a5_open(c)
			return
		pending = {"type": "moveTarget", "char": c, "targets": dests, "free": true, "after": "melan_a5"}
		emit_changed()
		return
	# stage == attack
	var targets: Array = []
	for e in enemies:
		if can_attack(c, e):
			targets.append(e)
	if targets.is_empty():
		_melan_a5_step(c)
		return
	pending = _attack_choice(c, targets, "melan_a5")
	emit_changed()

func choose_snakek_mode(mode: String) -> void:
	if pending == null or pending.get("type", "") != "snakekMode":
		return
	var ch = pending["char"]
	var e = pending["enemy"]
	pending = null
	perform_attack(ch, e, {"shieldMode": mode == "shield"})
	after_action(ch)

func after_action(c: Dictionary) -> void:
	if game_over:
		pending = null
		choice_queue.clear()
		emit_changed()
		return
	if _next_role_action(c):
		return
	# 陈⑤赤霄·绝影：执行完一个战术后，操控攻击一次
	if c["flags"].get("chenA5", null) != null and not bool(c["flags"].get("chenA5atk", false)):
		_chen_a5_after_tactic(c)
		return
	# 操控追加效果：一个没有合法目标时，跳过它再处理下一项。
	while not choice_queue.is_empty() and c["flags"].get("cmd_seq", null) == null:
		if _open_choice(choice_queue.pop_front()):
			return
	if c.flags.has("greyy_field"):
		var field: Dictionary = c.flags.greyy_field
		if field.board == presentation_board and c.on_field:
			var targets := enemies.filter(func(e): return e.hp > 0 and e.pos.y == field.floor and field.remaining.has(e.uid))
			if not targets.is_empty():
				pending = _attack_choice(c, targets, "greyy_a4")
				emit_changed()
				return
		c.flags.erase("greyy_field")
	# Resolve the bonus without replacing the original multi/command sequence.
	if c["flags"].get("guofu", false):
		c["flags"].erase("guofu")
		c["flags"]["guofu_running"] = true
		pending = {"type": "action", "char": c, "assist_title": "果腹"}
		emit_changed()
		return
	c["flags"].erase("guofu_running")
	var m = c["flags"].get("multi", null)
	if m != null:
		m["left"] = int(m["left"]) - 1
		if int(m["left"]) > 0:
			_multi_open(c)
			return
		c["flags"].erase("multi")
		log_line("【" + String(m["tag"]) + "】行动结束。", "dim")
		# 镜匠①：两个不同的行动做完后失去 1 点 HP
		if String(m["tag"]) == "内心投影":
			lose_hp(c, 1)
			if game_over:
				return
	if c["flags"].get("cmd_seq", null) != null:
		_seq_advance()
		return
	# 蛇屠箱⑤：行动链收尾前，先让玩家选择「另一名角色」获得等量防护
	if _open_a5_pick(c):
		return
	if _is_assisted(c):
		assist["actor"] = ""
		if modal != null:
			assist["waiting"] = true
			emit_changed()
		else:
			_advance_assist()
		return
	if c["flags"].get("dispatching", false):
		end_dispatch_char()
	else:
		_voice_actions.erase(c.key)
		pending = null
		emit_changed()

## 打开一个「操控」选择
func _open_choice(q: Dictionary) -> bool:
	var kind := String(q.get("kind", ""))
	var c: Dictionary = q["char"]
	if kind == "remoteOccupy":
		if not is_same(q["rooms"], rooms):
			return false
		var targets := _remote_occupy_targets(q["origin"])
		if targets.is_empty():
			return false
		pending = {"type": "remoteOccupy", "char": c, "origin": q["origin"], "rooms": rooms, "targets": targets}
		log_line("【电流互感】选择距离 " + pos_name(q["origin"]) + " 1 以内的一个任务。", "good")
		emit_changed()
		return true
	if kind == "chain":
		if not is_same(q["rooms"], rooms):
			return false
		var targets: Array = q["enemies"].filter(func(e): return enemies.has(e))
		if targets.is_empty():
			return false
		pending = {"type": "chainPick", "char": c, "enemies": targets, "dmg": int(q["dmg"])}
		log_line("【电流源石权杖】选择电弧传导的目标（点击敌人，或跳过）。", "good")
		emit_changed()
		return true
	if kind == "shield":
		var tag := String(q.get("tag", "棒球接力"))
		pending = {"type": "shieldPick", "char": c, "amount": int(q["amount"]), "tag": tag}
		log_line("【" + tag + "】选择获得 " + str(int(q["amount"])) + " 层防护的角色。", "good")
		emit_changed()
		return true
	if kind == "bonus":
		log_line("【盈满活力】可再执行一次基础行动（由你选择）。", "good")
		start_multi(c, 1, ["attack", "move", "occupy"], "盈满活力")
		return true
	return false


func choose_chain_enemy(uid_: int) -> void:
	if pending == null or String(pending.get("type", "")) != "chainPick":
		return
	var c = pending["char"]
	var dmg := int(pending["dmg"])
	var e = null
	for x in pending["enemies"]:
		if int(x["uid"]) == uid_ and enemies.has(x):
			e = x
			break
	if e == null:
		return
	pending = null
	_fx("attack", c, e, {"variant": "chain"})
	log_line("【电流源石权杖】电弧传导至 " + e["def"]["name"] + "。", "good")
	damage_enemy(e, dmg, {"source": c})
	after_action(c)

func choose_shield_char(char_key: String) -> void:
	if pending == null or String(pending.get("type", "")) != "shieldPick":
		return
	var c = pending["char"]
	var amount := int(pending["amount"])
	var is_a5 := bool(pending.get("a5", false))
	var exclude := String(pending.get("exclude", ""))
	var tag := String(pending.get("tag", "棒球接力"))
	var t = _own_char(char_key)
	if t == null or not t["on_field"]:
		return
	# ⑤ 要求「另一名」角色：不能选刚刚获得防护的那名
	if is_a5 and String(t["key"]) == exclude:
		log_line("【" + tag + "】必须是另一名角色。", "dim")
		return
	pending = null
	give_shield(t, amount, c, not is_a5)
	log_line("【" + tag + "】" + t["def"]["name"] + " 获得 " + str(amount) + " 层防护。", "good")
	after_action(c)

func skip_choice() -> void:
	if pending == null or modal != null:
		return
	var t := String(pending.get("type", ""))
	if t not in ["chainPick", "shieldPick", "remoteOccupy"]:
		return
	var choice: Dictionary = pending
	pending = null
	if choice.has("remainingRooms"):
		log_line("【半璀璨加工】跳过 " + pos_name(choice["origin"]) + " 的占领。", "dim")
		_continue_occupy_sequence(choice["char"], choice["remainingRooms"], choice["rooms"])
		return
	log_line("放弃这次追加效果。", "dim")
	after_action(choice["char"])

func cancel() -> void:
	if pending == null:
		return
	var ptc := String(pending.get("type", ""))
	if pending.get("after", "") in ["greyy_a4", "forced_basic"]:
		return
	if ptc == "yunjiStep":
		var actor: Dictionary = pending.char
		pending = null
		after_action(actor)
		return
	if ptc == "coopTeleport":
		pending = _teleport_previous if not _teleport_previous.is_empty() else null
		_teleport_previous = {}
		log_line("【传送模块】已取消，启动次数保留。", "dim")
		emit_changed()
		return
	if ptc == "assistPick":
		if pending.has("previous"):
			pending = pending.previous
			emit_changed()
			return
		var owner: Dictionary = pending["char"]
		pending = null
		after_action(owner)
		return
	if ptc == "platinumPay" or (ptc == "tacticDir" and pending.char.def_key == "fengxu"):
		pending = null
		emit_changed()
		return
	if ptc == "enginePlace":
		pending["type"] = "tacticPick"
		pending.erase("targets")
		emit_changed()
		return
	if ptc == "cameraDiscard":
		pending = null
		emit_changed()
		return
	if ptc in ["action", "fangSupport"]:
		return
	if ptc in ["chainPick", "shieldPick", "remoteOccupy"]:
		skip_choice()
		return
	if pending.get("after", "") == "kroos_a3":
		var kroos: Dictionary = pending["char"]
		pending = null
		after_action(kroos)
		return
	if String(pending.get("type", "")) == "wildPick":
		var cw: Dictionary = pending["char"]
		cw["flags"].erase("cmd_a1")
		pending = null
		log_line("取消统领发动。", "dim")
		emit_changed()
		return
	if pending.get("free", false):
		var cfree = pending.get("char", null)
		var tagf := String(pending.get("after", ""))
		pending = null
		log_line("取消行动。", "dim")
		if tagf == "melan_a3" and cfree != null:
			# 不移动也要吃这次范围伤害：原地结算
			_melan_a3_blast(cfree)
			return
		if tagf == "melan_a5" and cfree != null:
			# 本轮不移动，直接进入攻击段
			var seqf: Dictionary = cfree["flags"]["melanA5"]
			seqf["stage"] = "attack"
			_melan_a5_open(cfree)
			return
		# 其余「可跳过」的选择取消后必须把流程往下推，否则角色停在 dispatching、
		# phase 留在 dispatch 且 pending 为空，界面没有任何可用按钮 → 卡死。
		_resume_after_cancel(cfree)
		return
	if ptc == "chenKick":
		var ck: Dictionary = pending["char"]
		pending = null
		log_line("【鞘击】放弃击退。", "dim")
		after_action(ck)
		return
	if ptc == "chenA5":
		var ca: Dictionary = pending["char"]
		pending = null
		ca["flags"].erase("chenA5")
		log_line("【赤霄·绝影】结束。", "dim")
		emit_changed()
		return
	if ptc == "chenA5Attack":
		skip_chen_a5_attack()
		return
	var cdef = pending.get("char", null)
	var tagd := String(pending.get("after", ""))
	var base_kind := String(pending.get("base_kind", ""))
	if cdef != null and not cdef["flags"].get("guofu_running", false) and not base_kind.is_empty():
		var m = cdef["flags"].get("multi", null)
		if m != null and not m["used"].is_empty() and m["used"].back() == base_kind:
			m["used"].pop_back()
	pending = null
	log_line("取消行动。", "dim")
	if tagd == "melan_a5" and cdef != null and cdef["flags"].get("melanA5", null) != null:
		# 攻击段被取消：本轮不攻击，直接进入下一段「移行，攻击」
		cdef["flags"]["melanA5"]["stage"] = "attack"
		_melan_a5_step(cdef)
		return
	if cdef != null and cdef["flags"].get("guofu_running", false):
		pending = {"type": "action", "char": cdef, "assist_title": "果腹"}
		emit_changed()
		return
	if cdef != null and cdef["flags"].get("cmd_seq", null) != null:
		# 多段指令序列里取消某一环：跳过它继续下一环，不能留 cmd_seq 卡住下一次调度
		_seq_advance()
		return
	# 默认：回到行动选择，让玩家改选别的行动（多段标记保留在 flags 里）
	pending = {"type": "action", "char": cdef}
	emit_changed()

## cancel() 收尾：取消一个「可跳过」的效果后，把流程推进一步。
func _resume_after_cancel(c) -> void:
	if c == null:
		emit_changed()
		return
	if c["flags"].get("cmd_seq", null) != null:
		_seq_advance()
		return
	if c["flags"].get("multi", null) != null:
		_multi_open(c)
		return
	if bool(c["flags"].get("dispatching", false)) or c["flags"].get("chenA5", null) != null:
		after_action(c)
		return
	emit_changed()

func can_kroos_roll() -> bool:
	var k = team_char("kroos")
	if k == null or not k["on_field"] or k.get("pos", null) == null:
		return false
	if phase != "play" or pending != null:
		return false
	if not active(k, "a2"):
		return false
	if k["flags"].get("kroosRollUsed", -1) == round:
		return false
	return move_targets(k).size() > 0

func start_kroos_roll() -> bool:
	if not can_kroos_roll():
		return false
	var k = team_char("kroos")
	k["flags"]["kroosRollUsed"] = round
	log_line("【战术翻滚】" + k["def"]["name"] + " 在出牌阶段发动移行。", "tactic")
	pending = {"type": "moveTarget", "char": k, "targets": move_targets(k), "free": true}
	emit_changed()
	return true

## ===== 统领能力 =====
## 统领：出牌阶段主动发动、不由调度触发的能力；同一种统领每个出牌阶段只能发动一次（无限统领除外）
func command_abilities(c) -> Array:
	var out: Array = []
	if c == null:
		return out
	for ab in c["def"]["abilities"]:
		if ab.get("command", false):
			out.append(ab)
	return out

func can_use_command(c, ab) -> bool:
	if c == null or int(c.get("seat", 0)) != coop_team or ab == null or not ab.get("command", false):
		return false
	if not c["on_field"] or c.get("pos", null) == null:
		return false
	if phase != "play" or pending != null or modal != null:
		return false
	if not active(c, String(ab["key"])):
		return false
	if c["def_key"] == "folivo" and ab["key"] == "a5":
		return hand.any(can_camera_discard) and _active_cameras().any(func(car): return enemies.any(func(e): return can_attack(car, e)))
	if c["def_key"] == "makiri" and ab["key"] == "a5":
		return makiri_dispatches < used_tactic_types.size()
	if c["def_key"] == "platinum" and ab["key"] == "a3":
		return _platinum_payment_cards(c).size() > 0 and _drawable_cards() >= 2
	if int(c["flags"].get("cmd_" + String(ab["key"]), -1)) == round:
		return false
	if String(c["def_key"]) == "kroos" and String(ab["key"]) == "a2":
		return move_targets(c).size() > 0
	return true

func use_command(c, ab) -> bool:
	if not can_use_command(c, ab) or _longspring_solo_waiting():
		return false
	_begin_voice_action(c)
	var k := String(ab["key"])
	var key := String(c["def_key"])
	if key == "fengxu" and k == "a5":
		pending = {"type": "tacticDir", "char": c, "ability": ab}
		emit_changed()
		return true
	if key == "platinum" and k == "a3":
		pending = {"type": "platinumPay", "char": c, "ability": ab, "cards": _platinum_payment_cards(c)}
		emit_changed()
		return true
	if key == "folivo" and k == "a5":
		pending = {"type": "cameraDiscard", "char": c, "ability": ab}
		emit_changed()
		return true
	if key == "makiri" and k == "a5":
		makiri_dispatches += 1
		_fx("command", c, null, {"ability": "a5"})
		phase = "dispatch"
		current_rank = 0 # This dispatch did not play a card.
		dispatch_queue = [c]
		ability_activated.emit(c, ab)
		next_dispatch()
		return true
	if key == "kroos" and k == "a2":
		c["flags"]["cmd_a2"] = round
		log_line("【统领·战术翻滚】" + String(c["def"]["name"]) + " 移行一次。", "tactic")
		ability_activated.emit(c, ab)
		pending = {"type": "moveTarget", "char": c, "targets": move_targets(c), "free": true, "rollFx": true}
		emit_changed()
		return true
	if key == "fang" and k == "a1":
		if hand.is_empty():
			log_line("【统领·前进者长枪】调度区没有牌。", "dim")
			return false
		c["flags"]["cmd_a1"] = round
		log_line("【统领·前进者长枪】选择调度区的一张牌，将其当作♣牌打出。", "tactic")
		ability_activated.emit(c, ab)
		pending = {"type": "wildPick", "char": c}
		emit_changed()
		return true
	if key == "chen" and k == "a5":
		var left: Array = []
		for a in c["def"]["abilities"]:
			if String(a["key"]) == "a5" or not a.get("tactic", false):
				continue
			if active(c, String(a["key"])) and not tactic_used(c, a):
				left.append(String(a["key"]))
		c["flags"]["cmd_a5"] = round
		c["flags"]["chenA5"] = {"left": left}
		ability_activated.emit(c, ab)
		log_line("【赤霄·绝影】按任意顺序执行已激活的其他战术（剩余 " + str(left.size()) + " 个）。", "tactic")
		_chen_a5_open(c)
		return true
	if key == "rope" and k == "a5":
		c["flags"]["cmd_a5"] = round
		c["flags"]["cmd_seq"] = {"step": 0, "picked": "", "last": String(c["flags"].get("cmd_last_task", ""))}
		log_line("【统领·狼蛛复式套索工具】依次执行：攻击 → 移行 → 占领。", "tactic")
		ability_activated.emit(c, ab)
		_seq_next()
		return true
	return false

## 芬①统领：把选中的牌当作♣打出；若当♣也打不出去，撤销这次统领发动
func pick_wild_card(index: int) -> bool:
	if pending == null or String(pending.get("type", "")) != "wildPick":
		return false
	if index < 0 or index >= hand.size():
		return false
	var c: Dictionary = pending["char"]
	var card: Dictionary = hand[index]
	pending = null
	if not can_play(card, "C"):
		c["flags"].erase("cmd_a1")
		log_line("所选调度牌当作♣也无法打出，撤销本次统领。" if play_mode == "coop" else "「" + card_text(card) + "」当作♣也无法打出，撤销本次统领。", "bad")
		emit_changed()
		return false
	turn_flags["fangWild"] = true
	turn_flags["fangWildUsed"] = false
	return play_card(index, true)

## 多段基础行动：每一段都由玩家自己选择（攻击 / 移行 / 占领），可随时待机结束
func start_multi(c: Dictionary, times: int, allow: Array, tag: String, distinct: bool = false) -> void:
	c["flags"]["multi"] = {"left": times, "allow": allow, "tag": tag, "distinct": distinct, "used": []}
	_multi_open(c)

func _multi_open(c: Dictionary) -> void:
	var m = c["flags"].get("multi", null)
	if m == null:
		return
	if int(m["left"]) <= 0:
		c["flags"].erase("multi")
		end_dispatch_char()
		return
	var action_label := "行动" if m["allow"].has("tactic") else "基础行动"
	log_line("【%s】剩余 %d 次%s，请选择。" % [m["tag"], m["left"], action_label], "tactic")
	pending = {"type": "action", "char": c, "multi": true}
	emit_changed()

func _multi_allows(c: Dictionary, kind: String) -> bool:
	if kind == "skip":
		return true
	var m = c["flags"].get("multi", null)
	if m == null:
		return true
	if not m["allow"].has(kind):
		return false
	# 若要求行动类型不同，已经完成的类型不能再选。
	if bool(m.get("distinct", false)) and m["used"].has(kind):
		return false
	return true

func _seq_char() -> Dictionary:
	var c = team_char("rope")
	if c == null:
		return {}
	if c["flags"].get("cmd_seq", null) == null:
		return {}
	return c

func _seq_next() -> void:
	var c: Dictionary = _seq_char()
	if c.is_empty():
		return
	var seq: Dictionary = c["flags"]["cmd_seq"]
	if int(seq["step"]) == 0:
		var targets: Array = []
		for e in enemies:
			if can_attack(c, e):
				targets.append(e)
		if targets.size() > 0:
			pending = _attack_choice(c, targets)
			emit_changed()
			return
		seq["step"] = 1
	if int(seq["step"]) == 1:
		var mv := move_targets(c)
		if mv.size() > 0:
			pending = {"type": "moveTarget", "char": c, "targets": mv, "free": true}
			emit_changed()
			return
		seq["step"] = 2
	if int(seq["step"]) == 2:
		var tk := tasks_in_room(c)
		if tk.size() > 0:
			pending = {"type": "occupyTarget", "char": c, "tasks": tk}
			emit_changed()
			return
	_finish_seq()

func _seq_advance() -> void:
	var c: Dictionary = _seq_char()
	if c.is_empty():
		return
	var seq: Dictionary = c["flags"]["cmd_seq"]
	seq["step"] = int(seq["step"]) + 1
	pending = null
	emit_changed()
	_seq_next()

func _finish_seq() -> void:
	var c: Dictionary = _seq_char()
	if c.is_empty():
		return
	var seq: Dictionary = c["flags"]["cmd_seq"]
	var picked := String(seq.get("picked", ""))
	var last := String(seq.get("last", ""))
	c["flags"].erase("cmd_seq")
	pending = null
	if picked != "" and picked != last:
		c["flags"]["cmd_last_task"] = picked
		c["flags"].erase("cmd_a5")
		log_line("【统领·狼蛛复式套索工具】占领了新的任务，能力已刷新。", "tactic")
	else:
		log_line("【统领·狼蛛复式套索工具】执行完毕。", "dim")
	emit_changed()

func _discard_upgrade(card: Dictionary) -> void:
	# 同一个弃牌堆，保留最后打出的调度牌为响应牌。
	discard.insert(maxi(0, discard.size() - 1), card)

func _platinum_payment_cards(c: Dictionary) -> Array:
	return c["upgrade"].filter(func(card): return int(card["rank"]) == 5)

func _drawable_cards() -> int:
	return draw_deck.size() + maxi(0, discard.size() - 1)

func choose_platinum_payment(card_id) -> bool:
	if phase != "play" or game_over or modal != null or pending == null or pending.get("type", "") != "platinumPay":
		return false
	var c: Dictionary = pending["char"]
	if not c["on_field"] or not active(c, "a3") or not CardDB.check(c["upgrade"], ability_cd(c, pending["ability"]))["ok"] or _drawable_cards() < 2:
		return false
	var index: int = c["upgrade"].find_custom(func(card): return card["id"] == card_id and int(card["rank"]) == 5)
	if index < 0 or not pending["cards"].any(func(card): return card["id"] == card_id):
		return false
	var ab: Dictionary = pending["ability"]
	pending = null
	var payment: Dictionary = c["upgrade"].pop_at(index)
	# 驳回不足两张的提交；即使洗牌也不把本次刚支付的牌立即抽回。
	var got: Array = [draw_card(), draw_card()]
	_discard_upgrade(payment)
	c["upgrade"].append_array(got)
	log_line("【掷棋在局】弃置 %s；%s 获得 %s。" % [card_text(payment), upgrade_zone_label(c), "、".join(got.map(card_text))], "upgrade", c["key"])
	_fx("command", c, null, {"ability": "a3"})
	ability_activated.emit(c, ab)
	_refresh_upgrade_zone(c)
	emit_changed()
	return true

func _platinum_attack_end(c: Dictionary) -> void:
	var count: int = int(c["upgrade"].size()) / 2
	if count <= 0:
		return
	var names: Array = []
	for i in count:
		var lost: Dictionary = c["upgrade"].pop_at(rnd(c["upgrade"].size(), _rules_rng))
		_discard_upgrade(lost)
		names.append(card_text(lost))
	log_line("【箭在弦上】%s 随机弃置 %s（%d 张）。" % [upgrade_zone_label(c), "、".join(names), count], "upgrade", c["key"])
	if not game_over:
		_refresh_upgrade_zone(c)

func perform_attack(c: Dictionary, e: Dictionary, opt: Dictionary = {}) -> void:
	var standalone := not _voice_actions.has(c.key) and int(opt.get("kill_group", 0)) == 0
	if standalone:
		_begin_voice_action(c)
	_perform_attack(c, e, opt)
	if standalone:
		_voice_actions.erase(c.key)

func _perform_attack(c: Dictionary, e: Dictionary, opt: Dictionary) -> void:
	var discard_half: bool = c["def_key"] == "platinum" and active(c, "a1") and not opt.get("defer_attack_end", false)
	_fx_basic_commit(c, "attack")
	c["flags"]["attackedRound"] = round
	var d := distance(c["pos"], e["pos"])
	var dmg := atk_of(c) + str_of(c)
	if c["def_key"] == "rope" and active(c, "a1") and d >= 2:
		dmg += 1
	var ignore_shield: bool = active(c, "a5") and c["def_key"] == "glaze"
	var attack_rooms := rooms
	var hits := hit_count(c)
	var no_damage: bool = bool(opt.get("shieldMode", false))
	_fx("attack", c, e if not no_damage else c, {"hits": hits, "variant": "shield" if no_damage else ""})
	log_line("【攻击】" + c["def"]["name"] + " → " + e["def"]["name"] + "，" + str(hits) + " 次伤害，每次 " + str(dmg) + "。", "attack", String(c["key"]))

	if no_damage:
		_fx("no_damage", c, e, {"amount": 0})
		var shield_gain := 2 + dmg
		choice_queue.append({"kind": "shield", "char": c, "amount": shield_gain, "tag": "合金升级"})
		log_line("【合金升级】" + c["def"]["name"] + " 未造成伤害，选择一名我方角色获得 " + str(shield_gain) + " 层防护。", "good")
	else:
		for i in hits:
			damage_enemy(e, dmg, {"ignoreShield": ignore_shield, "source": c, "kill_group": opt.get("kill_group", 0)})

	if discard_half:
		_platinum_attack_end(c)
	if game_over or not is_same(rooms, attack_rooms):
		return
	if c.def_key == "yunji" and active(c, "a1") and not no_damage and not opt.get("defer_splash", false):
		_yunji_splash(c, e.pos, int(opt.get("kill_group", 0)))
	if c["def_key"] == "hibisc" and active(c, "a1") and not no_damage:
		heal_core(4 if active(c, "a2") else 2, c)
	if c["def_key"] == "snakek" and active(c, "a1"):
		var fronts := front_chars()
		if not fronts.is_empty():
			choice_queue.append({"kind": "shield", "char": c, "amount": 2})
	if c["def_key"] == "greyy" and active(c, "a1") and not no_damage:
		var others: Array = []
		for x in enemies:
			if x != e and distance(e["pos"], x["pos"]) <= 3:
				others.append(x)
		if not others.is_empty():
			choice_queue.append({"kind": "chain", "char": c, "dmg": dmg, "enemies": others, "rooms": rooms})
	if c["def_key"] == "rope" and active(c, "a2") and int(e["hp"]) > 0:
		var dirx := 1 if int(e["pos"]["x"]) >= int(c["pos"]["x"]) else -1
		var behind := {"y": int(e["pos"]["y"]), "x": int(e["pos"]["x"]) + dirx}
		var r = room(int(behind["y"]), int(behind["x"]))
		if r != null and not r.get("locked", false):
			move_char(c, behind, true)
			log_line("【链式抓取】" + c["def"]["name"] + " 跳到 " + pos_name(behind) + "。", "good")
	if c["def_key"] == "hibisc" and active(c, "a3") and not no_damage:
		var key := "a3_" + str(int(e["uid"]))
		if not c["flags"].get(key, false):
			c["flags"][key] = true
			choice_queue.append({"kind": "bonus", "char": c})
	emit_changed()

func damage_enemy(e: Dictionary, amount: int, opt: Dictionary = {}) -> void:
	if game_over or e == null or int(e["hp"]) <= 0:
		return
	if amount <= 0:
		_fx("no_damage", opt.get("source"), e, {"amount": 0})
		return
	var src = opt.get("source", null)
	var credit = opt.get("credit", src)
	var cause := "arc" if opt.get("arcDamage", false) else "damage"
	var dmg := amount
	if src != null:
		dmg = int(round(float(dmg) * (1.0 + float(damage_pct(src)) / 100.0)))
	var ignore_shield := bool(opt.get("ignoreShield", false))
	if src != null and src["def_key"] == "yanyou":
		e["burn"] = int(e.get("burn", 0)) + amount
		dmg = int(e["burn"])
		log_line("【炎息】" + e["def"]["name"] + " 被施加 " + str(amount) + " 层点燃，结算 " + str(dmg) + " 点无来源伤害（可格挡）。", "burn")
		src = null
		cause = "burn"
		ignore_shield = false
	dmg += int(e.get("vulnerable", 0))
	if int(e.get("buffer", 0)) > 0:
		e["buffer"] = int(e["buffer"]) - 1
		_fx("blocked", src, e, {"attempted": dmg, "blocked": "缓冲", "amount": dmg})
		log_line(e["def"]["name"] + " 的缓冲抵消了本次伤害。", "dim")
		return
	var absorbed := 0
	if not ignore_shield and _anvil_covers(e):
		dmg = maxi(0, dmg - 1)
		log_line("【铁砧防护】抵消 1 点伤害。", "dim")
	if not ignore_shield and int(e["shield"]) > 0:
		absorbed = mini(int(e["shield"]), dmg)
		e["shield"] = int(e["shield"]) - absorbed
		dmg -= absorbed
		log_line(e["def"]["name"] + " 的防护抵挡了 " + str(absorbed) + " 点。", "dim")
	if dmg <= 0:
		_fx("blocked" if absorbed > 0 else "no_damage", src, e, {"attempted": amount, "amount": absorbed, "blocked": "防护", "remaining": int(e["hp"])})
		return
	var health_damage: int = mini(dmg, int(e["hp"]))
	e["hp"] = int(e["hp"]) - dmg
	_longspring_hit(e, true)
	var hit := {"amount": dmg, "hp_lost": health_damage, "shield_absorbed": absorbed, "remaining": maxi(0, int(e.hp)), "cause": cause}
	hit.merge(_damage_voice(src, int(opt.get("kill_group", 0)), opt.get("counter", false)))
	_fx("hit", src, e, hit)
	_alert_enemy(e, "受到伤害")
	log_line(e["def"]["name"] + " 受到 " + str(dmg) + " 点伤害（剩余 " + str(maxi(0, int(e["hp"]))) + "）。", "dmg")
	if src != null and src.def_key == "istina" and active(src, "a1"):
		var count := mini(2 if active(src, "a4") else 1, e.upgrade.size())
		for i in count:
			_discard_upgrade(e.upgrade.pop_at(rnd(e.upgrade.size(), _rules_rng)))
		if count > 0:
			refresh_enemy(e)
			log_line("【青年近卫军】%s 弃置 %d 张升级牌。" % [e.def.name, count], "upgrade")
	var folivo = team_char("folivo", src.seat) if src != null and is_camera(src) else null
	var marks: Dictionary = e.get("folivo_marks", {})
	if folivo != null and folivo["on_field"] and active(folivo, "a3") and int(marks.get(folivo.key, -1)) != round:
		marks[folivo.key] = round
		e["folivo_marks"] = marks
		e["vulnerable"] = int(e.get("vulnerable", 0)) + 1
		log_line("【全息摄像】" + e["def"]["name"] + " 本轮获得 1 层易伤。", "good")
	# 统一从实际造成伤害触发，覆盖普攻、连锁和范围战术；保留死亡时的位置。
	if src != null and src["def_key"] == "greyy":
		if active(src, "a2"):
			e["str"] = int(e.get("str", 0)) - 1
			_fx("debuff", src, e, {"label": "力量 −1"})
			log_line("【电解性触碰】" + e["def"]["name"] + " 本轮失去 1 点力量（当前 " + str(int(e["str"])) + "）。", "good")
		if active(src, "a3"):
			choice_queue.append({"kind": "remoteOccupy", "char": src, "origin": e["pos"].duplicate(), "rooms": rooms})
	if src != null and src["def_key"] == "rope" and active(src, "a4") and distance(src["pos"], e["pos"]) >= 2:
		e["str"] = int(e.get("str", 0)) - 1
		_fx("debuff", src, e, {"label": "力量 −1"})
		add_round_strength(src, 1)
		log_line("【饭卡保管】" + e["def"]["name"] + " 失去 1 层力量，" + src["def"]["name"] + " 本轮获得 1 层力量。", "good")
	if not opt.get("arcDamage", false):
		_transfer_arc(e)
	if int(e["hp"]) <= 0:
		if String(equip_relic(src).get("key", "")) == "r19":
			add_round_strength(src, 3)
			log_line("【厄运火杆】" + src["def"]["name"] + " 本轮获得 3 层力量。", "good")
		kill_enemy(e, src, credit, cause, int(opt.get("kill_group", 0)))

func true_damage_enemy(e: Dictionary, amount: int, is_damage: bool = true, credit = null, cause := "") -> void:
	if game_over or e == null or int(e["hp"]) <= 0 or amount <= 0:
		return
	if is_damage:
		amount += int(e.get("vulnerable", 0))
	var health_damage: int = mini(amount, int(e["hp"])) if is_damage else 0
	if is_damage:
		_fx("hit", credit, e, {"amount": amount, "hp_lost": health_damage, "shield_absorbed": 0, "remaining": maxi(0, int(e["hp"]) - amount), "cause": cause})
	if not is_damage:
		_fx("hp_loss", credit, e, {"amount": amount, "remaining": maxi(0, int(e["hp"]) - amount)})
	e["hp"] = int(e["hp"]) - amount
	_longspring_hit(e, is_damage)
	if is_damage:
		_alert_enemy(e, "受到伤害")
		_transfer_arc(e)
	var outcome := "受到 %d 点无来源伤害" % amount if is_damage else "失去 %d 点 HP" % amount
	log_line(e["def"]["name"] + " " + outcome + "（剩余 " + str(maxi(0, int(e["hp"]))) + "）。", "dmg")
	if int(e["hp"]) <= 0:
		kill_enemy(e, null, credit, cause if cause != "" else ("unattributed" if is_damage else "hp_loss"))

func _transfer_arc(e: Dictionary) -> void:
	if e.get("arc") == null:
		return
	var others := enemies.filter(func(x): return x != e and int(x["hp"]) > 0)
	if others.is_empty():
		return
	var previous := coop_team
	var mark: Dictionary = e.arc
	set_coop_team(int(mark.get("seat", previous)))
	var other: Dictionary = pick(others, _rules_rng)
	e.arc = null
	other.arc = mark
	arc_bonus = maxi(arc_bonus, int(mark.get("bonus", 0))) + 1
	mark.bonus = arc_bonus
	log_line("【弧光单元】转移到 " + other["def"]["name"] + "，此后弧光伤害 +1。", "good")
	set_coop_team(previous)

func kill_enemy(e: Dictionary, source = null, credit = null, cause := "unattributed", group := 0) -> void:
	var idx := enemies.find(e)
	if idx < 0:
		return
	enemies.remove_at(idx)
	var owner = credit if credit != null else source
	if longspring.get("mode") in ["node", "boss"]:
		_record_longspring_defeat(e, owner)
	if e.def.has("child"):
		_split_longspring(e, e.def.count)
	if e.has("image_uid") or e.has("owner_uid"):
		for other in enemies.duplicate():
			if other.uid == e.get("image_uid", -1):
				_withdraw_longspring(other)
			if other.uid == e.get("owner_uid", -1):
				other.erase("image_uid")
	var uid := int(e["uid"])
	if not game_over and not level_won and not _rewarded_enemies.has(uid):
		_rewarded_enemies[uid] = true
		var reward: Vector2i = Economy.PER_KILL[difficulty]
		run_lmd += reward.x
		run_orundum += reward.y
	var target := is_boss_target(uid)
	var solo_soldier: bool = play_mode != "coop" and e.key == "soldier" and bool(LEVEL.get("winOnSoldier", true))
	_fx("kill", credit if credit != null else source, e, {"source": _fx_unit(source), "cause": cause,
		"boss": target or solo_soldier, "kill_group": group})
	e["warning"] = {}
	log_line("☠ " + e["def"]["name"] + " 被击败。", "kill")
	var origin_rooms := rooms
	if in_challenge and parked != null and parked.carryEnemies and parked.enemies.has(e):
		origin_rooms = parked.rooms
	var spawn_tag := String(e.get("spawnTag", ""))
	if spawn_tag == "node_target" or spawn_tag.ends_with("_node_target"):
		_mark_longspring_goal(_longspring_seat_for_region(int(e.region)), _longspring_kill_seat(e, owner))
	if not spawn_tag.is_empty():
		for r in origin_rooms:
			for t in r.get("tasks", []):
				if t.get("guard", "") == spawn_tag:
					t["guardLocked"] = false
					if not t["frozen"]:
						log_line("【警戒解除】「" + t["name"] + "」已开放。", "good")
	if target:
		boss_targets[uid] = false
		if uid == final_boss_uid:
			var remaining = boss_targets.find_key(true)
			final_boss_uid = -1 if remaining == null else int(remaining)
	if not game_over and ((target and check_win()) or solo_soldier):
		level_won = true
		game_over = true
		phase = "over"
		pending = null
		choice_queue.clear()
		a5_queue.clear()
		dispatch_queue.clear()
		assist.clear()
		active_enemy_turn.clear()
		enemy_queue.clear()
		enemy_plan.clear()
		current_enemy = null
		if e.key == "soldier" and in_challenge:
			leave_challenge_domain("击败全部目标士兵")
		log_line("★ %s的全部作战目标已击败，关卡完成！" % LEVEL.name, "win")
		emit_changed()
		return
	if e["key"] == "slug" and bool(LEVEL.get("slugDrop", true)):
		for r in origin_rooms:
			if r.get("region", 0) == e.region and r.get("local_y", r.y) == 1 and r.get("local_x", r.x) == 4:
				r["locked"] = false
				log_line("【关卡】解锁 %s 灰色公园，获得两张升级牌。" % pos_name(r), "sys")
				break
		gain_upgrade_cards(2, "击败源石虫")
	emit_changed()

func spawn_enemy(key: String, pos: Dictionary, alerted: bool = true, spawn_tag: String = "", encounter_target := false):
	var def = DATA["ENEMIES"].get(key, null)
	var spawn_room = room_of(pos)
	if def == null or (play_mode == "coop" and (spawn_room == null or spawn_room.get("locked", false))):
		return null
	var tuning: Dictionary = LEVEL.get("difficulty", {}).get(difficulty, {}).get("enemies", {}).get(key, {})
	if not tuning.is_empty():
		def = def.duplicate(true)
		for stat in ["hp", "atk", "upgrade"]:
			def[stat] = int(def[stat]) + int(tuning.get(stat, 0))
		if tuning.has("barrage"):
			var barrage: Dictionary = def["barrage"]
			var forecast: Dictionary = def["actions"][1]
			for field in ["base", "criticalBase"]:
				barrage[field] = int(barrage[field]) + int(tuning["barrage"])
			forecast["desc"] = "锁定当前位置及朝目标方向最多两格，基础伤害 %d。预告时若 HP 不超过一半，射线多标一格、基础伤害提高至 %d，并追加一个可打击房间。" % [barrage["base"], barrage["criticalBase"]]
	enemy_uid += 1
	if encounter_target:
		boss_targets[enemy_uid] = true
		if final_boss_uid < 0:
			final_boss_uid = enemy_uid
	var e := {
		"uid": enemy_uid, "key": key, "def": def, "hp": int(def["hp"]), "maxHp": int(def["hp"]),
		"atk": int(def["atk"]), "shield": 0, "str": 0, "burn": 0, "poison": 0,
		"pos": {"y": int(pos["y"]), "x": int(pos["x"])}, "upgrade": [], "actIdx": 0, "arc": null,
		"_active": {}, "_counts": {}, "atkEff": int(def["atk"]), "alerted": alerted,
		"spawnTag": spawn_tag, "facing": -1, "warning": {},
		"region": int(spawn_room.get("region", 0)) if spawn_room != null else 0,
		"spawn_room_id": String(spawn_room.get("id", "")) if spawn_room != null else "",
	}
	if level_id == Longspring.ID and def.has("role"):
		e.def = def.duplicate(true)
		_scale_longspring(e)
	enemies.append(e)
	log_line("【登场】" + def["name"] + " 出现在 " + pos_name(pos) + "。", "bad")
	_check_enemy_alerts()
	emit_changed()
	return e

func _alert_enemy(e: Dictionary, cause: String) -> void:
	if e.get("alerted", true) or int(e["hp"]) <= 0:
		return
	e["alerted"] = true
	log_line("【警戒】" + e["def"]["name"] + "（" + pos_name(e["pos"]) + "）· " + cause + "。", "bad")

func _check_enemy_alerts() -> void:
	if not LEVEL.get("dormantStart", false):
		return
	var allies := _enemy_targets()
	for e in enemies:
		if e.get("alerted", true):
			continue
		for c in allies:
			if distance(e["pos"], c["pos"]) <= 1:
				_alert_enemy(e, "我方单位进入距离 1")
				break

func enemy_warnings() -> Array:
	var warnings: Array = []
	for e in enemies:
		if not e.get("warning", {}).is_empty():
			warnings.append(e["warning"])
	return warnings

# ---------------------------------------------------------------- 移动 / 占领

func choose_move_target(y: int, x: int) -> void:
	if pending == null or pending.get("type", "") != "moveTarget":
		return
	var dest := {"y": y, "x": x}
	if not pending.get("targets", []).has(dest):
		return
	var ch = pending["char"]
	var tag := String(pending.get("after", ""))
	var roll_fx: bool = pending.get("rollFx", false)
	var kick_fx: bool = pending.get("kickFx", false)
	pending = null
	if _cell(ch["pos"]) != _cell(dest):
		if roll_fx:
			_fx("command", ch, null, {"ability": "a2", "cell": _cell(dest)})
		if tag == "chen_a3" and not kick_fx:
			_fx_tactic(ch, "a3", null, {"cell": _cell(dest)})
	move_char(ch, dest, false)
	if tag == "melan_a3":
		_melan_a3_blast(ch)
		return
	if tag == "melan_a5":
		var seq: Dictionary = ch["flags"]["melanA5"]
		seq["stage"] = "attack"
		_melan_a5_open(ch)
		return
	if tag == "chen_a3":
		_record_tactic(ch, "a3")
		after_action(ch)
		return
	# ◆12 果腹：一名角色移行后，若手牌没有该角色所属花色的牌，可再执行一次其他基础行动
	if has_relic("r12") and not is_summon(ch) and not ch["flags"].get("guofu", false):
		var has_suit := false
		var suits := char_suits(ch)
		for card in hand:
			if suits.has(card["suit"]):
				has_suit = true
				break
		if not has_suit:
			ch["flags"]["guofu"] = true
			log_line("【果腹】手牌中没有该角色花色的牌，可再执行一次其他基础行动。", "good")
	# 矫捷身手：普通移行和统领翻滚均可触发；放弃追加攻击也算完成移行。
	if ch["def_key"] == "kroos" and active(ch, "a3"):
		var targets := enemies.filter(func(e): return can_attack(ch, e))
		if not targets.is_empty():
			log_line("【矫捷身手】移动后可攻击一次，请选择目标。", "good")
			pending = _attack_choice(ch, targets, "kroos_a3")
			emit_changed()
			return
	after_action(ch)

func move_char(c: Dictionary, dest: Dictionary, silent: bool = false) -> void:
	var origin := _cell(c["pos"])
	_place_moving_char(c, _cell(dest))
	_finish_char_move(c, origin, silent)

func _place_moving_char(c: Dictionary, dest: Vector2i) -> void:
	var dx := dest.x - int(c.pos.x)
	if dx < 0:
		c["facing"] = -1
	elif dx > 0:
		c["facing"] = 1
	c.pos = {"x":dest.x, "y":dest.y}

func _finish_char_move(c: Dictionary, origin: Vector2i, silent: bool) -> void:
	var dest: Dictionary = c.pos
	if origin != _cell(dest):
		_on_role_move(c, origin)
		_fx_basic_commit(c, "move")
		_fx("move", c, null, {"from": origin, "cell": _cell(dest)})
	_check_enemy_alerts()
	if not silent:
		log_line("【移行】" + c["def"]["name"] + " → " + pos_name(dest) + "。", "move")
	if c["def_key"] == "rope" and active(c, "a3"):
		var card = draw_card()
		if card != null:
			if play_mode == "coop" and c.seat != coop_team:
				other_seat_draw.emit(c.seat, [card])
			else:
				hand.append(card)
			log_line("【动能加速】席位 %d 抽取 1 张调度牌。" % c.seat if play_mode == "coop" else "【动能加速】抽到 " + card_text(card) + "。", "good")
	emit_changed()

func choose_occupy_task(task_id: String) -> void:
	if pending == null or pending.get("type", "") != "occupyTarget":
		return
	var ch = pending["char"]
	if not can_choose_occupy(ch["pos"], task_id):
		return
	if ch["flags"].get("cmd_seq", null) != null:
		ch["flags"]["cmd_seq"]["picked"] = task_id
	var previous: Dictionary = pending
	pending = null
	if ch["def_key"] == "fang" and ch["flags"].get("multi", {}).get("tag", "") == "指挥统领":
		_record_tactic(ch, "a3")
	occupy_task(ch, task_id)
	if pending != null and pending.get("type") == "coopTeleport":
		_teleport_previous = previous
		return
	after_action(ch)

func _remote_occupy_targets(origin: Dictionary) -> Array:
	var targets: Array = []
	for r in rooms:
		if r.get("locked", false) or distance(origin, r) > 1:
			continue
		for t in r.get("tasks", []):
			if task_available(t):
				targets.append({"pos": {"y": int(r["y"]), "x": int(r["x"])}, "task": t})
	return targets

func can_choose_occupy(pos: Dictionary, task_id: String) -> bool:
	if pending == null or modal != null:
		return false
	if pending["type"] == "occupyTarget" and _cell(pending["char"]["pos"]) == _cell(pos):
		return pending["tasks"].any(func(t): return String(t["id"]) == task_id and task_available(t))
	if pending["type"] == "remoteOccupy" and is_same(pending["rooms"], rooms):
		return pending["targets"].any(func(t):
			return _cell(t["pos"]) == _cell(pos) and String(t["task"]["id"]) == task_id and task_available(t["task"]))
	return false

func choose_remote_occupy(pos: Dictionary, task_id: String) -> void:
	if pending == null or pending["type"] != "remoteOccupy" or not can_choose_occupy(pos, task_id):
		return
	var choice: Dictionary = pending
	var c: Dictionary = choice["char"]
	var r = room(int(pos["y"]), int(pos["x"]))
	if r == null or r.get("locked", false):
		return
	for t in r.get("tasks", []):
		if String(t["id"]) != task_id or not task_available(t):
			continue
		pending = null
		if choice.has("remainingRooms"):
			_record_tactic(c, "a3")
		_advance_task(c, t, pos)
		if pending != null and pending.get("type") == "coopTeleport":
			_teleport_previous = choice
			return
		if choice.has("remainingRooms"):
			_continue_occupy_sequence(c, choice["remainingRooms"], choice["rooms"])
		else:
			after_action(c)
		return

func occupy_task(c: Dictionary, task_id: String) -> void:
	for t in tasks_in_room(c):
		if t["id"] == task_id:
			_advance_task(c, t)
			return

## 任务奖励。src 为完成任务的角色的位置，供「生成到本格」这类需要落点的奖励使用。
func give_task_reward(r, src = null) -> void:
	if r == null:
		return
	var t := String(r.get("t", ""))
	if t == "upgrade":
		gain_upgrade_cards(int(r["n"]), "任务奖励")
	elif t == "recruit":
		if longspring.get("mode") == "reward":
			open_longspring_recruitment()
		else:
			open_recruit(2)
	elif t == "relic":
		open_relic_choice(2)
	elif t == "draw":
		draw(int(r["n"]))
	elif t == "ammo":
		draw(int(r["draw"]))
		gain_upgrade_cards(int(r["upgrade"]), "转运备用弹药")
	elif t == "heal":
		heal_core(int(r["n"]))
	elif t == "prepare":
		prepared_reward = r.duplicate()
		log_line("【应急中继】已记录临战整备，将在进入封港闸廊时结算。", "good")
	# ---------------- 关卡 0 罗德岛训练室：无限任务 ----------------
	elif t == "recruitAll":
		# 从所有（可选）角色中选择一名招募——玩家全权选择
		open_recruit_all()
	elif t == "relicAll":
		# 从所有（未拥有）藏品中选择一个获得——玩家全权选择
		open_relic_all()
	elif t == "logistics":
		# 抽十张调度牌，抽十张升级牌
		log_line("【后勤】抽十张调度牌，抽十张升级牌。", "draw")
		draw(10)
		gain_upgrade_cards(10, "后勤")
	elif t == "spawnAll":
		# 从所有敌人中选择一名生成到本格
		open_spawn_pick(src)
	elif t == "healAll":
		# 恢复所有 HP（核心 HP 回满）
		log_line("【训练室】恢复所有 HP。", "heal")
		heal_core(core_max, null)
	elif t == "challenge":
		# 进入挑战领域 2-5，并把主地图所有存活敌人转移到挑战领域
		if in_challenge:
			log_line("【挑战领域】已在挑战领域中，转移被取消。", "sys")
			return
		enter_challenge_domain(r.get("domain", {"depth": 2, "width": 5, "carryEnemies": true}), null)

# ---------------------------------------------------------------- 升级牌

func gain_upgrade_cards(n: int, why: String = "") -> void:
	var cards := draw_upgrade(n)
	# 回合末击杀源石虫也会给牌，可能在同批脉冲稍后击败最后目标。
	if _coop_settling_turn:
		_queue_coop_upgrades(coop_team, cards.map(func(card): return {"card": card, "assigned": null}))
		log_line("席位 %d 获得 %d 张升级牌，请分配。" % [coop_team, cards.size()], "upgrade")
		emit_changed()
		return
	for c in cards:
		pending_upgrades.append({"card": c, "assigned": null})
	var names: Array = []
	for c in cards:
		names.append(card_text(c))
	if play_mode == "coop":
		log_line("席位 %d 获得 %d 张升级牌，请分配。" % [coop_team, cards.size()], "upgrade")
	else:
		log_line("获得 " + str(n) + " 张升级牌" + (("（" + why + "）") if why != "" else "") + "：" + "、".join(names) + "。请分配。", "upgrade")
	modal = {"type": "upgrade"}
	emit_changed()

func _longspring_kill_seat(enemy: Dictionary, owner) -> int:
	if play_mode == "solo":
		return 0
	var seat := int(owner.get("seat", 0)) if owner is Dictionary else 0
	return seat if coop_slots.has(seat) else _longspring_seat_for_region(int(enemy.region))

func _record_longspring_defeat(enemy: Dictionary, owner) -> void:
	var slot := _longspring_kill_seat(enemy, owner)
	var cards := draw_upgrade(1)
	var source := "击败 %s" % enemy.def.name
	if not _longspring_upgrades.has(slot):
		_longspring_upgrades[slot] = []
	_longspring_upgrades[slot].append({"card": cards.front(), "assigned": null, "source": source, "enemy_uid": int(enemy.uid)})
	var recipient := "席位 %d" % slot if play_mode == "coop" else "你"
	log_line("【击败掉落】%s获得 1 张升级牌（%s）。" % [recipient, source], "upgrade")

## A seat that loses its last legal zone keeps its cards for the next available target.
func _defer_longspring_upgrades_without_target() -> void:
	if longspring.is_empty() or not upgrade_targets().is_empty():
		return
	if not pending_upgrades.is_empty() and modal != null and modal.type == "upgrade":
		if not _longspring_upgrades.has(coop_team):
			_longspring_upgrades[coop_team] = []
		_longspring_upgrades[coop_team].append_array(pending_upgrades)
		pending_upgrades.clear()
		modal = null
	var count: int = _longspring_upgrades.get(coop_team, []).size()
	if count > 0 and _longspring_held_counts.get(coop_team, 0) != count:
		_longspring_held_counts[coop_team] = count
		var recipient := "席位 %d" % coop_team if play_mode == "coop" else "你"
		log_line("【升级牌暂存】%s暂无可分配的升级区，暂存 %d 张。" % [recipient, count], "upgrade")

func _has_allocatable_longspring_upgrades() -> bool:
	return not _longspring_upgrades.get(coop_team, []).is_empty() and not upgrade_targets().is_empty()

func take_longspring_upgrades() -> Array:
	if not _has_allocatable_longspring_upgrades():
		return []
	var queued: Array = _longspring_upgrades[coop_team]
	_longspring_upgrades.erase(coop_team)
	_longspring_held_counts.erase(coop_team)
	return queued

## 当前待分配的升级牌可以放进哪些地方（角色升级区 / 藏品升级区），给 UI 渲染用。
## 元素形如 {"kind": "char", "key": "melan", "name": "玫兰莎", "done": false} 或
## {"kind": "relic", "key": "r18", "name": "古堡的子嗣", "done": false}。先角色后藏品。
func upgrade_targets() -> Array:
	var out: Array = []
	var seen_camera := false
	var seen_shared := false
	for c in front_chars():
		if is_floating_engine(c):
			continue
		if c.get("joined_shared", false):
			if seen_shared:
				continue
			seen_shared = true
		if is_camera(c):
			if seen_camera:
				continue
			seen_camera = true
		out.append({"kind": "char", "key": String(c["key"]),
			"name": "共享升级区" if c.get("joined_shared", false) else String(c["def"]["name"]), "done": false})
	for r in relics:
		# 装备共用角色升级区，不作为独立目标出现。
		if r.get("equip", false) or (relic_max_activations(r) != -1 and relic_active(r)):
			continue
		out.append({"kind": "relic", "key": String(r["key"]),
			"name": String(r.get("name", r["key"])), "done": false})
	return out

func assign_upgrade(char_key: String) -> void:
	if pending_upgrades.is_empty():
		return
	var item: Dictionary = pending_upgrades.pop_front()
	var c = _own_char(char_key)
	if c == null or not c["on_field"] or is_floating_engine(c):
		pending_upgrades.push_front(item)
		return
	c["upgrade"].append(item["card"])
	log_line("「" + card_text(item["card"]) + "」→ " + (upgrade_zone_label(c) if c.get("joined_shared", false) else c["def"]["name"] + " 的升级区") + "。", "upgrade")
	_refresh_upgrade_zone(c)
	if pending_upgrades.is_empty():
		modal = null
		_offer_recovered_equip()
	emit_changed()

func _refresh_upgrade_zone(c: Dictionary) -> void:
	if c.get("joined_shared", false):
		_refresh_shared_upgrade()
	elif is_camera(c):
		for car in _active_cameras():
			refresh_char(car)
	else:
		refresh_char(c)

func auto_assign_upgrades() -> void:
	while not pending_upgrades.is_empty():
		var fronts := upgrade_targets().filter(func(x): return x["kind"] == "char")
		if fronts.is_empty():
			break
		var c: Dictionary = char_by_key[fronts[rnd(fronts.size(), _rules_rng)]["key"]]
		var item: Dictionary = pending_upgrades.pop_front()
		c["upgrade"].append(item["card"])
		_refresh_upgrade_zone(c)
	modal = null
	_offer_recovered_equip()
	log_line("自动分配完成。", "dim")
	emit_changed()

func front_chars() -> Array:
	var out: Array = []
	for c in team_chars():
		if c["on_field"]:
			out.append(c)
	return out

func is_summon(c: Dictionary) -> bool:
	return bool(c["def"].get("token", false))

static func summon_label(def: Dictionary) -> String:
	if not def.get("token", false):
		return ""
	return "实体召唤物" if def.get("summonType") == "physical" else "虚构召唤物"

func _enemy_targets() -> Array:
	return chars.filter(func(c): return c.on_field and (not is_summon(c) or c["def"].get("summonType") == "physical"))

func is_camera(c: Dictionary) -> bool:
	return c["def"]["key"] == "camera"

func _active_cameras() -> Array:
	return front_chars().filter(is_camera)

## 旅骨 · 引擎实例只属于生成它的棋盘，不参与升级、调度或招募。
func is_floating_engine(c: Dictionary) -> bool:
	return c["def"]["key"] == "floating_engine"

func _floating_engines() -> Array:
	return front_chars().filter(is_floating_engine)

func floating_engine_profile(slot: int = -1) -> Dictionary:
	var owner = team_char("wayfarer", slot)
	var count := team_chars(slot).filter(func(c): return c.on_field and is_floating_engine(c)).size()
	if owner == null or not owner["on_field"]:
		return {"count": count, "cap": 1, "damage": 1, "range": 1}
	var s_level := int(active(owner, "a5"))
	return {"count": count, "cap": 1 + int(active(owner, "a4")) + s_level,
		"damage": 1 + int(active(owner, "a2")) + s_level,
		"range": 3 if s_level else 1 + int(active(owner, "a3"))}

func floating_engine_targets(c: Dictionary) -> Array:
	var profile := floating_engine_profile(c.seat)
	if c.get("pos") == null or not c["on_field"] or profile["count"] >= profile["cap"]:
		return []
	var targets: Array = []
	for cell in _distances_from(_cell(c["pos"]), 3):
		if _walkable(cell):
			targets.append({"y": cell.y, "x": cell.x})
	return targets

func choose_engine_cell(y: int, x: int) -> bool:
	if pending == null or pending.get("type", "") != "enginePlace" or modal != null or game_over:
		return false
	var c: Dictionary = pending["char"]
	var pos := {"y": y, "x": x}
	var ab: Dictionary = c["def"]["abilities"][0]
	if c["def_key"] != "wayfarer" or not pending["targets"].has(pos) or not floating_engine_targets(c).has(pos) or not available_tactics(c).has(ab):
		return false
	pending = null
	floating_engine_serial += 1
	var key := _instance_key("floating_engine_%d" % floating_engine_serial, coop_team)
	var unit := {"def": floating_engine_def, "def_key": "floating_engine", "key": key, "seat": coop_team, "serial": floating_engine_serial,
		"on_field": true, "pos": pos, "facing": c["facing"], "shield": 0, "str": 0, "str_round": round, "buffer": 0,
		"flags": {}, "_active": {}, "_counts": {}, "stats": {"atk": 0, "range": 0}, "engine_age": 0, "engine_last_round": -1}
	chars.append(unit)
	char_by_key[key] = unit
	mark_tactic(c, ab)
	_record_tactic(c, "a1")
	_fx_tactic(c, "a1", unit)
	log_line("【拍岸】在 %s 生成浮游引擎 #%d。" % [pos_name(pos), floating_engine_serial], "good", c["key"])
	after_action(c)
	return true

func _remove_floating_engine(unit: Dictionary) -> void:
	unit["on_field"] = false
	char_by_key.erase(unit["key"])
	chars.erase(unit)

func _clear_floating_engines() -> void:
	for unit in chars.filter(is_floating_engine):
		_remove_floating_engine(unit)

func _pulse_floating_engines() -> void:
	if _pulsing_floating_engines:
		return
	_pulsing_floating_engines = true
	var start_board := rooms
	for unit in _floating_engines():
		if not _turn_board_live(start_board):
			break
		if int(unit["engine_last_round"]) == round:
			continue
		var profile := floating_engine_profile(unit.seat)
		unit["engine_last_round"] = round
		unit["engine_age"] = int(unit["engine_age"]) + 1
		_fx("pulse", unit)
		var group := _next_kill_group()
		log_line("【浮游引擎 #%d】第 %d 次脉冲 · 基础伤害 %d · 距离 %d。" % [unit["serial"], unit["engine_age"], profile["damage"], profile["range"]], "attack", "wayfarer")
		for e in enemies.duplicate():
			if not _turn_board_live(start_board):
				break
			if distance(unit["pos"], e["pos"]) <= int(profile["range"]):
				_fx("impact", unit, e)
				damage_enemy(e, profile["damage"], {"source": unit, "credit": team_char("wayfarer", unit.seat), "kill_group": group})
		if not _turn_board_live(start_board):
			break
		if int(unit["engine_age"]) >= 3 and unit["on_field"]:
			_fx("engine_out", unit)
			log_line("【浮游引擎 #%d】第三次脉冲完成，已摧毁。" % unit["serial"], "dim", "wayfarer")
			_remove_floating_engine(unit)
	_pulsing_floating_engines = false

func frontline_limit() -> int:
	return 4 + int(has_relic("r15"))

func frontline_roles() -> Array:
	return front_chars().filter(func(c): return not is_summon(c))

# ---------------------------------------------------------------- 招募 / 藏品

func _extra_recruit(choices: Array) -> void:
	if not has_relic("r3"):
		return
	var pool := team_chars().filter(func(c):
		return not c["on_field"] and not is_summon(c) and not choices.has(c["key"]) and _cognition_can_recruit(c.def_key))
	if not pool.is_empty():
		choices.append(pick(pool, _rules_rng)["key"])
		log_line("【襁褓白泽】额外出现一名随机角色选项（不限携带名单）。", "good")

func _cognition_can_recruit(key: String) -> bool:
	return cognition_unlocked == null or not SquadRules.Cognition.is_locked(key, cognition_unlocked)

func open_longspring_recruitment() -> void:
	if open_recruit(2, "驻点招募"):
		return
	var node: Dictionary = longspring.get("nodes", {}).get(longspring.get("active", 0), {})
	if not node.is_empty():
		if not node.has("recruit_skipped"):
			node["recruit_skipped"] = []
		if not node.recruit_skipped.has(coop_team):
			node.recruit_skipped.append(coop_team)

func open_recruit(n: int, title := "") -> bool:
	var pool := team_chars().filter(func(c): return not c["on_field"] and not is_summon(c) and (roster.is_empty() or roster.has(c["def_key"])))
	var keys: Array = []
	for c in shuffled(pool, _rules_rng).slice(0, n):
		keys.append(c["key"])
	_extra_recruit(keys)
	if keys.is_empty():
		var source := "【%s】" % title if not title.is_empty() else ""
		var seat := "席位 %d " % coop_team if not title.is_empty() and play_mode == "coop" else ""
		log_line(source + seat + "没有可招募的后备角色。", "dim")
		return false
	modal = {"type": "recruit", "choices": keys}
	if not title.is_empty():
		modal["title"] = title
	emit_changed()
	return true

func choose_recruit(char_key: String) -> bool:
	var recruitable = _own_char(char_key)
	if recruitable == null or is_summon(recruitable) or recruitable["on_field"] or modal == null or not modal.get("choices", []).has(char_key):
		return false
	var fronts := frontline_roles()
	if fronts.size() >= frontline_limit():
		var keys: Array = []
		for c in fronts:
			keys.append(c["key"])
		modal = {"type": "retire", "pending": char_key, "fronts": keys}
		emit_changed()
		return true
	finish_recruit(char_key)
	return true

func finish_recruit(char_key: String) -> void:
	modal = null
	recruit(char_key)
	_offer_recovered_equip()
	emit_changed()

func retire_front(char_key: String) -> bool:
	var c = _own_char(char_key)
	if c == null or not c.on_field or is_summon(c) or modal == null or modal.get("type", "") != "retire" or not modal["fronts"].has(char_key):
		return false
	var new_key: String = modal["pending"]
	var new_char = _own_char(new_key)
	if new_char == null or new_char.on_field or is_summon(new_char):
		return false
	var eq = c.get("equip", null)
	if eq != null:
		c["equip"] = null
		_relic_removed(eq)
	c["on_field"] = false
	c["pos"] = null
	c["shield"] = 0
	c["str"] = 0
	modal = null
	finish_recruit(new_key)
	return true

# ------------------------------------------------ 关卡 0：全量选择（招募 / 藏品 / 敌人）
# 规则书写「从所有 X 中选择」= 玩家全权选择：候选全部摊开由玩家点选，任何时候都不自动挑。

func open_recruit_all() -> void:
	var keys: Array = []
	for c in team_chars():
		if not c["on_field"] and not c["def"].get("token", false) and (roster.is_empty() or roster.has(c["def_key"])):
			keys.append(c["key"])
	_extra_recruit(keys)
	if keys.is_empty():
		log_line("没有可招募的后备角色。", "dim")
		return
	log_line("【训练室】从 " + str(keys.size()) + " 名可招募角色中选择一名招募。", "good")
	modal = {"type": "pickAll", "kind": "char", "choices": keys}
	emit_changed()

func open_relic_all() -> void:
	var owned: Array = []
	for r in relics:
		owned.append(r["key"])
	var keys: Array = []
	for r in DATA["RELICS"]:
		if not owned.has(r["key"]):
			keys.append(r["key"])
	if keys.is_empty():
		log_line("已拥有全部藏品。", "dim")
		return
	var location := "长泉镇" if longspring.get("mode") == "reward" else "训练室"
	log_line("【%s】从 %d 件藏品中选择一个获得。" % [location, keys.size()], "good")
	modal = {"type": "pickAll", "kind": "relic", "choices": keys}
	emit_changed()

func open_spawn_pick(src = null) -> void:
	var at := {"y": 1, "x": 1}
	if src != null and src.get("pos", null) != null:
		at = {"y": int(src["pos"]["y"]), "x": int(src["pos"]["x"])}
	var keys: Array = []
	for k in DATA["ENEMIES"].keys():
		keys.append(k)
	log_line("【训练室】从 " + str(keys.size()) + " 种敌人中选择一名生成到 " + pos_name(at) + "。", "good")
	modal = {"type": "pickAll", "kind": "enemy", "choices": keys, "at": at}
	emit_changed()

func choose_pick_all(key: String) -> void:
	if modal == null or String(modal.get("type", "")) != "pickAll":
		return
	var choices: Array = modal.get("choices", [])
	if not choices.has(key):
		return
	var kind := String(modal.get("kind", ""))
	var at: Dictionary = modal.get("at", {"y": 1, "x": 1})
	match kind:
		"char":
			choose_recruit(key)
		"relic":
			choose_relic(key)
		"enemy":
			modal = null
			spawn_enemy(key, at)
			emit_changed()

## 放弃可放弃的 modal。目前只有关卡 0 的全量选择：放弃后奖励作废，
## 但任务进度已在 give_task_reward 之前结算完毕，不会留下卡死状态。
func cancel_modal() -> void:
	if modal == null:
		return
	if String(modal.get("type", "")) == "pickAll" and longspring.get("mode") != "reward":
		log_line("【训练室】放弃这次选择，任务奖励作废。", "dim")
		modal = null
		emit_changed()

func open_relic_choice(n: int) -> void:
	var owned: Array = []
	for r in relics:
		owned.append(r["key"])
	var pool: Array = []
	for r in DATA["RELICS"]:
		if not owned.has(r["key"]):
			pool.append(r)
	var choices := shuffled(pool, _rules_rng).slice(0, n)
	var keys: Array = []
	for r in choices:
		keys.append(r["key"])
	if keys.is_empty():
		log_line("没有可领取的新藏品。", "dim")
		return
	modal = {"type": "relic", "choices": keys}
	emit_changed()

func choose_relic(key: String) -> void:
	if not longspring.is_empty():
		if modal == null or modal.get("type") != "relic" or not modal.choices.has(key):
			return
		if relics.any(func(item): return item.key == key):
			return
	var found := _relic_def(key)
	if found.is_empty():
		return
	var r := make_relic(found)
	relics.append(r)
	if longspring.get("mode") == "reward" and longspring.first_relic.is_empty():
		longspring.first_relic = {"key": key, "seat": coop_team, "nodes": longspring.entered,
			"sand_spent": int(LEVEL.startingSand) - int(longspring.balance)}
	var is_equip: bool = r.get("equip", false)
	var zone_name := "装备角色的升级区" if is_equip else "藏品的升级区"
	log_line("获得藏品【" + r["name"] + "】（在" + zone_name + "凑齐〖" + CardDB.text(r.get("cd", null)) + "〗后生效）。", "good")
	refresh_relic(r)
	after_relic(r)
	if is_equip:
		var keys: Array = []
		for c in frontline_roles():
			keys.append(c["key"])
		if not keys.is_empty():
			# 绑定本次获得的实例，同编号的复得副本互不影响。
			modal = {"type": "equip", "relic": r, "fronts": keys}
			emit_changed()
			return
	modal = null
	emit_changed()

func choose_equip_target(char_key: String) -> void:
	if modal == null or modal.get("type", "") != "equip" or not modal["fronts"].has(char_key):
		return
	var c = _own_char(char_key)
	var r: Dictionary = modal["relic"]
	if c == null or not c["on_field"] or is_summon(c) or not relic_holder(r).is_empty():
		return
	var old = c.get("equip", null)
	c["equip"] = r
	if r.has("instance_id"):
		r["holder_key"] = c.key
	modal = null
	log_line("【" + r["name"] + "】装备给 " + c["def"]["name"] + "。", "good")
	if old != null:
		_relic_removed(old)
	# 桂花杯也会影响角色的所属花色。
	_refresh_all_chars()
	_offer_recovered_equip()
	emit_changed()

## 装备卸下后立即失活；◆13 复得之轮 → 再获得一件相同藏品。
func _relic_removed(old: Dictionary) -> void:
	_update_relic_activation(old)
	var i := relics.find_custom(func(item): return is_same(item, old))
	if i >= 0:
		relics.remove_at(i)
	if not has_relic("r13"):
		return
	var def := _relic_def(String(old["key"]))
	if def.is_empty():
		return
	var nr := make_relic(def)
	nr["recovered"] = true
	relics.append(nr)
	log_line("【复得之轮】" + String(old.get("name", old["key"])) + " 被移除，重新获得一份（未激活）。", "good")
	refresh_relic(nr)
	after_relic(nr)

func _offer_recovered_equip() -> void:
	if modal != null:
		return
	var keys: Array = []
	for c in frontline_roles():
		if c["equip"] == null:
			keys.append(c["key"])
	if keys.is_empty():
		return
	for r in relics:
		if r.get("recovered", false) and relic_holder(r).is_empty():
			modal = {"type": "equip", "relic": r, "fronts": keys}
			return

func after_relic(r: Dictionary) -> void:
	# ◆14 悲伤的红（已激活）：你获得一件藏品后，所有角色获得 1 层力量
	if has_relic("r14"):
		for c in frontline_roles():
			add_round_strength(c, 1)

# ---------------------------------------------------------------- 治疗 / 防护

func heal_core(n: int, src = null) -> void:
	var healed := clampi(n, 0, core_max - core_hp)
	if healed == 0:
		return
	core_hp += healed
	if src != null:
		_fx("heal_result", src, src, {"amount": healed})
	log_line("恢复 " + str(healed) + " 点核心 HP（" + str(core_hp) + "/" + str(core_max) + "）。", "heal")
	if src != null and src["def_key"] == "hibisc" and active(src, "a4"):
		add_round_strength(src, healed)
		log_line("【芙蓉营养餐】" + src["def"]["name"] + " 本轮获得 " + str(healed) + " 层力量。", "good")

func give_shield(c: Dictionary, n: int, src = null, a5_ok: bool = true) -> void:
	var bonus := 0
	if String(equip_relic(c).get("key", "")) == "r17":
		bonus = n
	c["shield"] = int(c["shield"]) + n + bonus
	if n + bonus > 0:
		_fx("shield_gain", src, c, {"amount": n + bonus})
	# ⑤「一名角色不因此能力获得防护时，你选择令另一名角色获得等量防护」：
	# 由玩家选择另一名角色（排队后由 after_action 打开选择）；⑤ 自己发出的这份防护不再触发
	if not a5_ok:
		return
	var snake = team_char("snakek", c.seat)
	if snake == null or not snake["on_field"] or not active(snake, "a5"):
		return
	var queue: Array = _team_field(c.seat, "a5_queue", [])
	queue.append({"amount": n + bonus, "exclude": String(c["key"])})

## 蛇屠箱⑤：打开「令另一名角色获得等量防护」的玩家选择
func _open_a5_pick(c: Dictionary) -> bool:
	if pending != null:
		return false
	while not a5_queue.is_empty():
		var q: Dictionary = a5_queue.pop_front()
		var ex := String(q.get("exclude", ""))
		var has_target := false
		for x in front_chars():
			if String(x["key"]) != ex:
				has_target = true
				break
		if not has_target:
			continue
		pending = {"type": "shieldPick", "char": c, "amount": int(q["amount"]), "a5": true, "exclude": ex, "tag": "甲板棒球双人联合赛"}
		log_line("【甲板棒球双人联合赛】选择另一名角色获得 " + str(int(q["amount"])) + " 层防护。", "good")
		emit_changed()
		return true
	return false

# ---------------------------------------------------------------- 战术

func choose_tactic(ab_key: String) -> void:
	if pending == null or pending.get("type", "") != "tacticPick" or modal != null:
		return
	var c: Dictionary = pending["char"]
	var ab = null
	# CD、次数、装备及高能支付统一通过实际可用列表校验。
	for a in available_tactics(c):
		if a["key"] == ab_key:
			ab = a
			break
	if ab == null:
		return
	if c.def_key == "fengxu" and ab_key in ["a2", "a4"]:
		var targets := chars.filter(func(unit): return unit.on_field and not is_summon(unit) and (ab_key == "a4" or unit.seat != c.seat))
		pending = {"type":"assistPick", "char":c, "ability":ab, "targets":targets, "previous":pending}
		emit_changed()
		return
	if c["def_key"] == "wayfarer" and ab_key == "a1":
		pending["type"] = "enginePlace"
		pending["targets"] = floating_engine_targets(c)
		emit_changed()
		return
	pending = null
	mark_tactic(c, ab)
	if ab.get("high", false):
		var res := CardDB.check(c["upgrade"], ability_cd(c, ab))
		if res["ok"]:
			var names: Array = []
			for p2 in res["picks"]:
				var i: int = c["upgrade"].find(p2)
				if i >= 0:
					c["upgrade"].remove_at(i)
				names.append(card_text(p2))
			log_line("【高能战术】弃置 " + "、".join(names) + "。", "upgrade")
			_refresh_upgrade_zone(c)
	run_tactic(c, ab)

func run_tactic(c: Dictionary, ab: Dictionary) -> void:
	var k: String = c["def_key"] + ":" + ab["key"]
	# Abilities whose only effect requires a target count on commitment, not on selection.
	if k not in ["folivo:a2", "makiri:a2", "melan:a4", "hibisc:a5", "greyy:a5", "chen:a3", "fang:a3", "kaleido:a3"]:
		_record_tactic(c, ab["key"])
	if k == "istina:a3":
		_fx_tactic(c, "a3")
		give_shield(c, 4, c)
		after_action(c)
		return
	if k == "yunji:a3":
		_fx_tactic(c, "a3")
		c.flags.random_basics = []
		for i in 4:
			c.flags.random_basics.append(pick(["attack", "move", "occupy"], _rules_rng))
		log_line("【紧急升空】" + " → ".join(c.flags.random_basics.map(func(v): return {"attack":"攻击","move":"移行","occupy":"占领"}[v])) + "。", "tactic")
		after_action(c)
		return
	if k == "folivo:a1":
		for car in team_chars():
			if is_camera(car) and not car["on_field"]:
				_fx_tactic(c, "a1")
				recruit(car["key"], c["pos"])
				break
		after_action(c)
		return
	if k == "folivo:a2" or k == "makiri:a2":
		var targets := _assist_choices(c, "camera" if k == "folivo:a2" else "ally")
		if targets.is_empty():
			after_action(c)
			return
		pending = {"type": "assistPick", "char": c, "targets": targets, "ability": ab}
		emit_changed()
		return
	if k == "makiri:a3" or ab["key"] == "makiri_shared_heal":
		_fx_tactic(c, ab["key"])
		makiri_heal_round = round
		heal_core(2, c)
		after_action(c)
		return
	if k == "makiri:a4":
		_start_assist(c, frontline_roles(), "occupy", String(ab["name"]), "a4")
		return
	if String(ab["key"]).begins_with("eq_"):
		_run_equip_tactic(c, ab)
		return

	if k == "melan:a3":
		# 「移动 1~2 格」由玩家操控：先选落点，落地后再结算前后三格
		var dests := move_targets(c, 2)
		if dests.is_empty():
			_melan_a3_blast(c)
			return
		pending = {"type": "moveTarget", "char": c, "targets": dests, "free": true, "after": "melan_a3"}
		emit_changed()
		return
	if k == "melan:a4" or k == "hibisc:a5":
		pending = {"type": "tacticDir", "char": c, "ability": ab}
		emit_changed()
		return
	if k == "melan:a5":
		c["flags"]["melanA5"] = {"left": 3, "stage": "move"}
		log_line("【跃步连环斩】三段突进：每次先移行、再攻击，由你选择。", "good")
		_melan_a5_open(c)
		return
	if k == "fang:a3":
		var tasks := tasks_in_room(c)
		if tasks.is_empty():
			log_line("【指挥统领】本房间没有可占领的任务。", "dim")
			after_action(c)
			return
		log_line("【指挥统领】可占领两次，请选择任务。", "good")
		start_multi(c, 2, ["occupy"], "指挥统领")
		return
	if k == "fang:a5":
		var times := int(ceil(float(int(c["dispatched"])) / 3.0))
		if times <= 0:
			times = 1
		log_line("【藏锋】本角色此前已调度 " + str(int(c["dispatched"])) + " 次，可执行 " + str(times) + " 次基础行动（每次由你选择）。", "good")
		start_multi(c, times, ["attack", "move", "occupy"], "藏锋")
		return
	if k == "greyy:a4":
		_fx_tactic(c, "a4")
		var targets := enemies.filter(func(e): return e.hp > 0 and e.pos.y == c.pos.y)
		c.flags.greyy_field = {"board": presentation_board, "floor": c.pos.y,
			"remaining": targets.map(func(e): return e.uid)}
		log_line("【静电场】依次选择本层敌人进行攻击。", "attack")
		after_action(c)
		return
	if k == "greyy:a5":
		if enemies.is_empty():
			after_action(c)
			return
		pending = {"type": "tacticEnemy", "char": c, "ability": ab}
		emit_changed()
		return
	if k == "snakek:a4":
		_fx_tactic(c, "a4")
		draw(4)
		give_shield(c, 8, c)
		log_line("【全垒打】抽 4 张调度牌，" + c["def"]["name"] + " 获得 8 层防护。", "good")
		after_action(c)
		return
	if k == "chen:a2":
		_fx_tactic(c, "a2")
		add_round_strength(c, 3)
		log_line("【赤霄·拔刀】" + c["def"]["name"] + " 本轮获得 3 层力量。", "good")
		after_action(c)
		return
	if k == "chen:a3":
		var kicks: Array = []
		for e in enemies:
			if distance(c["pos"], e["pos"]) <= 1:
				kicks.append(e)
		if kicks.is_empty():
			log_line("【鞘击】距离 1 以内没有敌人，直接进入移行。", "dim")
			var d0 := move_targets(c, 1)
			if d0.is_empty():
				after_action(c)
				return
			pending = {"type": "moveTarget", "char": c, "targets": d0, "free": true, "after": "chen_a3"}
			emit_changed()
			return
		pending = {"type": "chenKick", "char": c, "targets": kicks}
		emit_changed()
		return
	if k == "chen:a4":
		_fx_tactic(c, "a4")
		give_shield(c, 4, c)
		c["flags"]["chenA4"] = round
		log_line("【持刀格斗术】" + c["def"]["name"] + " 获得 4 层防护；下个回合开始前若防护 < 4，随机获得一张 ♦ 调度牌。", "good")
		after_action(c)
		return
	if k == "kaleido:a3":
		_kaleido_a3(c)
		return
	after_action(c)

## 装备类藏品战术的结算
func _run_equip_tactic(c: Dictionary, ab: Dictionary) -> void:
	var key := String(ab["key"])
	if key == "eq_r1":
		_fx_tactic(c, key)
		var cards := draw_upgrade(2)
		c["upgrade"].append_array(cards)
		log_line("【一串钱伥】" + c["def"]["name"] + " 的升级区获得了两张升级牌。", "good")
		_refresh_upgrade_zone(c)
		after_action(c)
		return
	if key == "eq_r10":
		_fx_tactic(c, key)
		var n := 0
		for card in c["upgrade"].duplicate():
			var cp: Dictionary = card.duplicate(true)
			if play_mode == "coop":
				_coop_card_id += 1
				cp["id"] = _coop_card_id
			else:
				cp["id"] = "copy_" + str(n) + "_" + str(cp.get("id", ""))
			hand.append(cp)
			n += 1
		log_line("【留春】复制 " + str(n) + " 张升级牌到调度区。", "good")
		after_action(c)
		return
	if key == "eq_r16":
		_fx_tactic(c, key)
		for x in frontline_roles():
			x["buffer"] = int(x.get("buffer", 0)) + 1
		log_line("【药枚】所有角色获得 1 层缓冲。", "good")
		after_action(c)
		return
	after_action(c)

func choose_tactic_dir(dir: String) -> void:
	if pending == null or pending.get("type", "") != "tacticDir" or dir not in ["front", "back"]:
		return
	if pending.char.def_key == "fengxu":
		var owner: Dictionary = pending.char
		var horizontal := -1 if dir == "back" else 1
		pending = null
		owner.flags.cmd_a5 = round
		_fx("command", owner, null, {"ability": "a5", "direction": horizontal})
		ability_activated.emit(owner, owner.def.abilities[4])
		var moved := []
		for unit in chars:
			if not unit.on_field or is_summon(unit):
				continue
			var cell := _cell(unit.pos) + Vector2i(horizontal, 0)
			if _walkable(cell):
				moved.append({"unit":unit, "from":_cell(unit.pos)})
				_place_moving_char(unit, cell)
		var followups := []
		for movement in moved:
			_finish_char_move(movement.unit, movement.from, true)
			if not movement.unit.flags.get("flight_choices", []).is_empty():
				followups.append(movement.unit)
		if followups.is_empty():
			after_action(owner)
		else:
			_start_assist(owner, followups, "flight", owner.def.abilities[4].name)
		return
	_record_tactic(pending["char"], pending["ability"]["key"])
	var c = pending["char"]
	pending = null
	var sign := int(c["facing"]) if dir == "front" else -int(c["facing"])
	_fx_tactic(c, "a4" if c["def_key"] == "melan" else "a5", null, {"direction": sign})
	var dmg := atk_of(c) + str_of(c)
	if c["def_key"] == "melan":
		var hits: Array = []
		for e in enemies:
			if int(e["pos"]["y"]) == int(c["pos"]["y"]) and (int(e["pos"]["x"]) - int(c["pos"]["x"])) * sign > 0:
				hits.append(e)
		var group := _next_kill_group()
		for e in hits:
			_fx("impact", c, e)
			damage_enemy(e, dmg, {"source": c, "kill_group": group})
		log_line("【拔刀斩】向" + ("前" if dir == "front" else "后") + "斩击，命中 " + str(hits.size()) + " 名敌人。", "attack")
	if c["def_key"] == "hibisc":
		var count := 0
		for i in range(1, 4):
			var roomv = room(int(c["pos"]["y"]), int(c["pos"]["x"]) + sign * i)
			if roomv == null:
				break
			for ch in front_chars():
				if ch.get("pos", null) != null and int(ch["pos"]["y"]) == int(roomv["y"]) and int(ch["pos"]["x"]) == int(roomv["x"]):
					count += 1
		var heal := count * (atk_of(c) + str_of(c))
		log_line("【广域治疗】" + ("前三格" if dir == "front" else "后三格") + "，" + str(count) + " 名角色。", "good")
		heal_core(heal, c)
	after_action(c)

func choose_tactic_enemy(uid_: int) -> void:
	if pending == null or pending.get("type", "") != "tacticEnemy":
		return
	var e = null
	for x in enemies:
		if int(x["uid"]) == uid_:
			e = x
			break
	if e == null:
		return
	var ch = pending["char"]
	_record_tactic(ch, "a5")
	pending = null
	for x in enemies:
		x.arc = null
	if parked != null:
		for x in parked.enemies:
			x.arc = null
	e.arc = {"seat": coop_team, "bonus": arc_bonus}
	_fx_tactic(ch, "a5", e)
	log_line("【弧光单元】" + e["def"]["name"] + " 被标记。", "good")
	after_action(ch)

# ---------------------------------------------------------------- 结束回合

func _turn_board_live(board: Array) -> bool:
	return not game_over and not level_won and is_same(rooms, board)

## 会话已绑定当前席及私有手牌。轮初防护即时生效，选人才延后到这里。
func begin_coop_personal_turn(slot: int) -> void:
	if play_mode != "coop" or coop_team != slot or phase != "play" or game_over or level_won or longspring_all_goals_met():
		return
	if _coop_ended_slots.has(slot) or pending != null or modal != null or a5_queue.is_empty():
		return
	var snake = team_char("snakek", slot)
	if snake != null and snake.on_field:
		_open_a5_pick(snake)

## 弃牌由会话在本席手牌上处理。每席每轮至多一次，先登记以防信号重入。
func end_coop_personal_turn(slot: int) -> bool:
	if play_mode != "coop" or coop_team != slot or not coop_slots.has(slot) or phase != "play":
		return false
	if game_over or level_won or _coop_settling_turn or _coop_ended_slots.has(slot):
		return false
	if hand.size() > HAND_LIMIT or pending != null or modal != null or not a5_queue.is_empty() or not coop_rewards.get(slot, []).is_empty():
		return false
	var board := rooms
	_coop_ended_slots[slot] = true
	_coop_settling_turn = true
	turn_flags["fangWild"] = false
	_pulse_floating_engines()
	if _turn_board_live(board):
		_resolve_personal_arc(slot)
	_coop_settling_turn = false
	return true

func _resolve_personal_arc(slot: int) -> void:
	for e in enemies:
		if e.get("arc") == null or int(e.arc.get("seat", 0)) != slot:
			continue
		var damage := 1 + int(e.arc.get("bonus", 0))
		log_line("【弧光单元】" + e["def"]["name"] + " · 结算 " + str(damage) + " 点伤害。", "dmg")
		damage_enemy(e, damage, {"arcDamage": true, "credit": team_char("greyy", slot)})
		return

func end_play_phase() -> void:
	if phase != "play" or pending != null or (not longspring.is_empty() and (modal != null or _longspring_solo_waiting())):
		return
	turn_flags["fangWild"] = false
	if not pending_upgrades.is_empty():
		auto_assign_upgrades()
	if hand.size() > HAND_LIMIT:
		phase = "discard"
		log_line("弃牌阶段：调度区有 " + str(hand.size()) + " 张牌，需弃至 " + str(HAND_LIMIT) + " 张。", "sys")
		emit_changed()
		return
	begin_enemy_turn()

func discard_card(index: int) -> void:
	if phase != "discard":
		return
	if index < 0 or index >= hand.size():
		return
	var card := _discard_from_hand(index)
	log_line("弃置 " + card_text(card) + "。", "dim")
	if hand.size() <= HAND_LIMIT:
		begin_enemy_turn()
	else:
		emit_changed()

func _record_tactic(c: Dictionary, key: String) -> void:
	if is_summon(c):
		return
	if key == "makiri_shared_heal":
		used_tactic_types["makiri:a3"] = true
	else:
		used_tactic_types[key if key.begins_with("eq_") else String(c["def_key"]) + ":" + key] = true

func _assist_choices(owner: Dictionary, target_group: String) -> Array:
	var pool := _active_cameras() if target_group == "camera" else frontline_roles()
	return pool.filter(func(c): return not is_same(c, owner) and (
		not move_targets(c).is_empty() or not tasks_in_room(c).is_empty() or enemies.any(func(e): return can_attack(c, e))))

func choose_assist_target(key: String) -> void:
	if pending == null or modal != null or pending.get("type", "") != "assistPick":
		return
	var c = char_by_key.get(key) if pending.char.def_key == "fengxu" else _own_char(key)
	if c == null or not c["on_field"] or not pending["targets"].has(c):
		return
	var owner: Dictionary = pending["char"]
	var ab: Dictionary = pending["ability"]
	if owner.def_key == "fengxu":
		mark_tactic(owner, ab)
	_record_tactic(owner, ab["key"])
	_fx_tactic(owner, ab["key"], c)
	if owner.def_key == "fengxu":
		if ab.key == "a2":
			pending = null
			move_char(owner, c.pos)
			var tasks := tasks_in_room(owner)
			if not tasks.is_empty():
				pending = {"type": "occupyTarget", "char": owner, "tasks": tasks, "after": "forced_basic"}
				emit_changed()
			else:
				after_action(owner)
		else:
			_start_assist(owner, [c, c], "move", ab.name)
		return
	_start_assist(owner, [c], "basic", String(ab["name"]))

func can_camera_discard(card: Dictionary) -> bool:
	return not hand_discards_this_round.has(card["suit"])

func pick_camera_discard(index: int) -> bool:
	if pending == null or modal != null or pending.get("type", "") != "cameraDiscard" or index < 0 or index >= hand.size() or not can_camera_discard(hand[index]):
		return false
	var owner: Dictionary = pending["char"]
	var card := _discard_from_hand(index)
	_fx("command", owner, null, {"ability": "a5"})
	log_line("【改良镜头】弃置 " + card_text(card) + "，指挥摄影小车攻击。", "tactic")
	ability_activated.emit(owner, pending["ability"])
	_start_assist(owner, _active_cameras(), "attack", "改良镜头")
	return true

func _is_assisted(c: Dictionary) -> bool:
	return assist.get("actor", "") == c["key"]

func _can_take_action(c: Dictionary, kind: String) -> bool:
	if is_floating_engine(c):
		return false
	if c["flags"].get("guofu_running", false):
		return kind in ["attack", "occupy", "skip"]
	if _is_assisted(c):
		if kind == "skip":
			return true
		var mode: String = assist["mode"]
		return kind == mode or (mode == "basic" and kind in ["attack", "move", "occupy"])
	return kind != "occupy" or not is_camera(c)

func _start_assist(owner: Dictionary, units: Array, mode: String, title: String, fx_ability := "") -> void:
	assist = {"owner": owner, "actors": units.duplicate(), "mode": mode, "board": rooms, "title": title, "actor": "", "waiting": false, "fxAbility": fx_ability}
	pending = null
	_advance_assist()

func _advance_assist() -> void:
	if assist.is_empty():
		return
	var actors: Array = assist["actors"]
	var mode: String = assist["mode"]
	while not game_over and is_same(rooms, assist["board"]) and not actors.is_empty():
		var c: Dictionary = actors.pop_front()
		if not c["on_field"]:
			continue
		if mode == "occupy" and tasks_in_room(c).is_empty():
			continue
		if mode == "attack" and not enemies.any(func(e): return can_attack(c, e)):
			continue
		assist["actor"] = c["key"]
		if mode == "flight":
			if _next_role_action(c):
				return
			continue
		if mode == "move":
			var cells := move_targets(c)
			if cells.is_empty():
				continue
			pending = {"type": "moveTarget", "char": c, "targets": cells, "after": "forced_basic"}
			emit_changed()
			return
		pending = {"type": "action", "char": c, "assist_title": assist["title"]}
		emit_changed()
		return
	var owner: Dictionary = assist["owner"]
	assist.clear()
	after_action(owner)

func _discard_from_hand(index: int) -> Dictionary:
	var card: Dictionary = hand.pop_at(index)
	hand_discards_this_round[card["suit"]] = true
	discard.append(card)
	return card

func begin_enemy_turn() -> void:
	if game_over or level_won or _pulsing_floating_engines or _coop_settling_turn:
		return
	if play_mode == "coop" and (phase == "enemy" or _coop_ended_slots.size() != coop_slots.size()):
		return
	_check_enemy_alerts()
	phase = "enemy"
	var old_board := rooms
	if play_mode != "coop":
		_pulse_floating_engines()
		if not _turn_board_live(old_board):
			return
	active_enemy_turn = enemies.filter(func(e): return e.get("alerted", true))
	enemy_queue = active_enemy_turn.duplicate()
	enemy_plan = []
	if play_mode != "coop":
		_resolve_personal_arc(0)
		if not _turn_board_live(old_board):
			return
	for e in enemies:
		e["shield"] = 0
	log_line("—— 敌方回合 ——", "round")
	emit_changed()

func _enemy_e1_effect(e: Dictionary, effect: String) -> int:
	var effects: Dictionary = e["def"].get("e1Effects", {})
	return int(effects[effect]) if effects.has(effect) and enemy_active(e, "e1") else 0

## Per hit of a standard enemy attack, shared with both battle readouts.
func enemy_attack_value(e: Dictionary) -> int:
	return enemy_damage_with_strength(e, int(e.get("atkEff", e["atk"])))

## Special attacks can share Strength handling without using the normal attack base.
func enemy_damage_with_strength(e: Dictionary, base: int) -> int:
	return maxi(0, base + int(e.get("str", 0)))

func enemy_range(e: Dictionary) -> int:
	return int(e["def"].get("range", 1)) + _enemy_e1_effect(e, "range")

func _enemy_target(e: Dictionary, max_dist: int = UNREACHABLE):
	var target = null
	var best := UNREACHABLE
	var distances := _distances_from(_cell(e["pos"]), max_dist)
	for c in _enemy_targets():
		if c["pos"] == null:
			continue
		var d: int = distances.get(_cell(c["pos"]), UNREACHABLE)
		if d <= max_dist and d < best:
			best = d
			target = c
	return target

func build_enemy_plan(e: Dictionary) -> Array:
	if not e.get("alerted", true) or not chars.any(func(c): return c.on_field):
		return []
	var ai := String(e["def"].get("ai", ""))
	var role: String = e.def.get("role", "")
	match role:
		"anvil": return [{"t":"repair"}]
		"frag": return [{"t":"air_mark" if e.warning.is_empty() else "air_fire"}]
		"grenadier":
			if e.actIdx == 0: return [{"t":"air_mark"}]
			if not e.warning.is_empty(): return [{"t":"air_fire"}]
		"image": return [{"t":"attack"}]
		"brood":
			if e.actIdx % 2 == 1: return [{"t":"split"},{"t":"approach"},{"t":"attack"}]
		"sniper":
			if _sand_target(e) != null: return [{"t":"attack"}]
	if e["key"] == "soldier":
		return [{"t": "approach"}, {"t": "attack"}]
	if ai == "pursuit":
		var plan := [{"t": "approach"}]
		if _enemy_e1_effect(e, "extraApproach") > 0:
			plan.append({"t": "approach", "outOfRangeOnly": true})
		plan.append({"t": "attack"})
		return plan
	if ai == "ranged" or ai == "guard":
		if _enemy_target(e, enemy_range(e)) != null:
			return [{"t": "attack"}]
		if ai == "ranged":
			return [{"t": "approach"}, {"t": "attack"}]
		return [{"t": "approach"}, {"t": "shield", "n": int(e["def"].get("advanceShield", 0)) + _enemy_e1_effect(e, "advanceShield")}]
	if ai == "gray_gate":
		match int(e["actIdx"]) % 3:
			0: return [{"t": "approach"}, {"t": "attack"}]
			1: return [{"t": "boss_warn"}]
			_: return [{"t": "boss_fire"}, {"t": "approach"}]
	return [{"t": "attack", "terminate": true}, {"t": "approach"}]

func _boss_warn(e: Dictionary) -> void:
	var target = _enemy_target(e)
	var origin: Dictionary = e["pos"].duplicate()
	var yaw := int(origin["y"])
	var x := int(origin["x"])
	if target != null and int(target["pos"]["x"]) != x:
		e["facing"] = 1 if int(target["pos"]["x"]) > x else -1
	var barrage: Dictionary = e["def"]["barrage"]
	var critical := int(e["hp"]) * 2 <= int(e["maxHp"])
	var cells: Array = []
	var length := int(barrage["criticalLength"] if critical else barrage["length"])
	var warning_region := int(room_index[_cell(origin)].region)
	for i in length:
		var next := x + int(e["facing"]) * i
		var cell := Vector2i(next, yaw)
		if not _walkable(cell) or (e.key == Longspring.BOSS and room_index[cell].region != warning_region):
			break
		cells.append({"y": yaw, "x": next})
	var base := int(barrage["criticalBase"] if critical else barrage["base"])
	# 清场强度与格子一并锁定：预告后的升级不修改已显示的伤害。
	base += _enemy_e1_effect(e, "barrage")
	var max_targets := int(barrage["criticalTargets"]) if critical else 1
	var blast := int(barrage.get("aftermath", 0)) if enemy_active(e, "e2") else 0
	e["warning"] = {"boss_uid": e.uid, "region": warning_region if e.key == Longspring.BOSS else e.region, "cells": cells, "origin": origin,
		"base": base, "maxTargets": max_targets, "aftermath": blast}
	_fx("warning", e, null, {"cells": cells.map(_cell)})
	var extra := "；余震将对标记格内所有我方单位各造成 %d 点伤害" % blast if blast > 0 else ""
	log_line("【封线预告】" + "、".join(cells.map(func(pos): return pos_name(pos))) + " · 下一敌方回合清场，基础 %d，至多 %d 个房间%s。" % [base, max_targets, extra], "bad")

func _boss_fire(e: Dictionary) -> void:
	var warning: Dictionary = e["warning"]
	e["warning"] = {}
	if warning.is_empty():
		return
	_fx("barrage", e, null, {"cells": warning["cells"].map(_cell)})
	var rooms_hit := {}
	for i in int(warning["maxTargets"]):
		var target = null
		var best := UNREACHABLE
		for c in _enemy_targets():
			if warning["cells"].has(c["pos"]) and not rooms_hit.has(_cell(c["pos"])):
				var d := distance(warning["origin"], c["pos"])
				if d < best:
					target = c
					best = d
		if target == null:
			if i == 0:
				log_line("【清场】标记区无我方单位，炮击落空。", "dim")
			break
		rooms_hit[_cell(target["pos"])] = true
		var dmg := enemy_damage_with_strength(e, int(warning["base"]))
		log_line("【清场】" + e["def"]["name"] + " → " + target["def"]["name"] + "，%d 点伤害。" % dmg, "enemyAttack")
		if dmg > 0:
			damage_char(target, dmg, e)
		if game_over:
			return
	var blast := int(warning.get("aftermath", 0))
	if blast > 0:
		for c in chars.filter(func(unit): return unit.on_field):
			if warning["cells"].has(c["pos"]):
				log_line("【重炮余震】" + c["def"]["name"] + "受到 %d 点伤害。" % blast, "enemyAttack")
				damage_char(c, blast, e)
				if game_over:
					return

func enemy_step() -> bool:
	if phase != "enemy":
		return false
	if play_mode == "solo" and not longspring.is_empty() and not pending_upgrades.is_empty():
		return true
	if _settle_longspring_enemy_goal():
		return false
	if enemy_plan.is_empty():
		while not enemy_queue.is_empty():
			var e = enemy_queue.pop_front()
			if int(e["hp"]) <= 0 or not enemies.has(e):
				continue
			current_enemy = e
			enemy_plan = build_enemy_plan(e)
			if not enemy_plan.is_empty():
				break
		if enemy_plan.is_empty():
			return finish_enemy_turn()

	var step: Dictionary = enemy_plan.pop_front()
	var e = current_enemy
	if e == null:
		return finish_enemy_turn()

	match step["t"]:
		"approach":
			var start := _cell(e["pos"])
			var closest = _enemy_target(e)
			if closest != null and (not step.get("outOfRangeOnly", false) or distance(e["pos"], closest["pos"]) > enemy_range(e)):
				var to_target := _distances_from(_cell(closest["pos"]))
				var best: int = to_target.get(start, UNREACHABLE)
				if best > 0 and best < UNREACHABLE:
					for next in _neighbors(start):
						if to_target.get(next, UNREACHABLE) == best - 1:
							if next.x != start.x:
								e["facing"] = 1 if next.x > start.x else -1
							e["pos"] = {"y": next.y, "x": next.x}
							_fx("move", e, null, {"from": start, "cell": next})
							_check_enemy_alerts()
							log_line(e["def"]["name"] + " 移动到 " + pos_name(e["pos"]) + "。", "enemyMove")
							break
		"attack":
			var t = _sand_target(e) if e.def.get("role") == "sniper" else null
			if t == null:
				t = _enemy_target(e, enemy_range(e))
			if t != null:
				if e.def.has("first") and not e.get("called_first", false):
					e["called_first"] = true
					spawn_enemy(e.def.first, e.pos)
				var contact: bool = e.def.get("role") == "mite" and _cell(e.pos) == _cell(t.pos)
				if contact and e.key == "R15":
					t.shield = maxi(0, t.shield - 1)
				var hits := 3 if e["key"] == "soldier" and enemy_active(e, "e2") else 1
				_fx("attack", e, t, {"hits": hits})
				var dmg := enemy_attack_value(e)
				for i in hits:
					damage_char(t, dmg, e)
					if game_over:
						break
				log_line(e["def"]["name"] + " 攻击 " + t["def"]["name"] + "（" + str(hits) + " 次 × " + str(dmg) + "）。", "enemyAttack")
				var shield_gain := int(e["def"].get("attackShield", 0)) + _enemy_e1_effect(e, "attackShield")
				if e["key"] == "slug" and enemy_active(e, "e1"):
					shield_gain += 2
				if shield_gain > 0:
					_enemy_gain_shield(e, shield_gain)
				if contact and enemies.has(e):
					_withdraw_longspring(e)
				if step.get("terminate", false):
					enemy_plan = []
					log_line("【终止】" + e["def"]["name"] + " 结束本回合行动。", "dim")
		"shield": _enemy_gain_shield(e, int(step["n"]))
		"repair": _repair_longspring(e)
		"air_mark": _mark_longspring_air(e)
		"air_fire": _fire_longspring_air(e)
		"split": _split_longspring(e, 1)
		"boss_warn": _boss_warn(e)
		"boss_fire": _boss_fire(e)
	if not enemies.has(e):
		enemy_plan.clear()
	if _settle_longspring_enemy_goal():
		return false
	emit_changed()
	return true

func _enemy_gain_shield(e: Dictionary, n: int) -> void:
	e["shield"] = int(e["shield"]) + n
	if n > 0:
		_fx("shield", e)
	log_line(e["def"]["name"] + " 获得 %d 层防护。" % n, "bad")

func enemy_active(e: Dictionary, key: String) -> bool:
	if not e.has("_active") or e["_active"].is_empty():
		refresh_enemy(e)
	return bool(e["_active"].get(key, false))

func refresh_enemy(e: Dictionary) -> void:
	var active_map := {}
	var counts := {}
	for ab in e["def"]["abilities"]:
		var n := 0
		if ab.get("unlimited", false):
			n = CardDB.count_matches(e["upgrade"], ab["cd"])
		else:
			n = 1 if CardDB.check(e["upgrade"], ab["cd"])["ok"] else 0
		active_map[ab["key"]] = n > 0
		counts[ab["key"]] = n
	e["_active"] = active_map
	e["_counts"] = counts
	var atk_eff := int(e["def"]["atk"])
	if active_map.get("e1", false) and e["key"] == "soldier":
		atk_eff += 3
	if e["key"] == "slug":
		atk_eff += int(counts.get("e2", 0))
	if active_map.get("e1", false):
		atk_eff += int(e["def"].get("e1Effects", {}).get("atk", 0))
	e["atkEff"] = atk_eff

## 「失去 HP」：不吃防护、不吃缓冲、不是「受到伤害」
func lose_hp(c: Dictionary, n: int) -> void:
	if c == null or n <= 0:
		return
	_fx("hp_loss", null, c, {"amount": n, "remaining": maxi(0, core_hp - n)})
	core_hp -= n
	log_line("【失去 HP】" + c["def"]["name"] + " 失去 " + str(n) + " 点 HP，核心 HP " + str(maxi(0, core_hp)) + "/" + str(core_max) + "。", "bad")
	if core_hp <= 0:
		core_hp = 0
		game_over = true
		phase = "over"
		log_line("✖ 核心 HP 归零，关卡失败。", "lose")
		emit_changed()
		return
	if String(c["def_key"]) == "kaleido":
		# ④无公差切割：失去 HP（非受到伤害）后，距离 3 以内随机一名敌人失去 3 点 HP
		if active(c, "a4"):
			_kaleido_cut(c)
		# ②思维漫射：失去 HP 后获得 4 层防护
		if active(c, "a2"):
			give_shield(c, 4, c)
			log_line("【思维漫射】" + c["def"]["name"] + " 获得 4 层防护。", "good")
	emit_changed()

## 镜匠④：距离 3 以内的随机一名敌人失去 3 点 HP
func _kaleido_cut(c: Dictionary) -> void:
	var cands: Array = []
	for e in enemies:
		if distance(c["pos"], e["pos"]) <= 3:
			cands.append(e)
	if cands.is_empty():
		return
	var e2: Dictionary = cands[rnd(cands.size(), _rules_rng)]
	_fx("impact", c, e2)
	true_damage_enemy(e2, 3, false, c, "hp_loss")
	log_line("【无公差切割】" + e2["def"]["name"] + " 失去 3 点 HP。", "attack")

## 镜匠③：失去 1 点 HP，然后对前后共三格依次占领一次
func _kaleido_a3(c: Dictionary) -> void:
	_fx_tactic(c, "a3")
	lose_hp(c, 1)
	if game_over:
		return
	var py := int(c["pos"]["y"])
	var px := int(c["pos"]["x"])
	var cells: Array = []
	for dx in [-1, 0, 1]:
		cells.append({"y": py, "x": px + dx})
	_continue_occupy_sequence(c, cells, rooms)

func _continue_occupy_sequence(c: Dictionary, cells: Array, board: Array) -> void:
	# 按房间顺序选择；之前房间打开的奖励弹窗未结算时，不能提交下一格。
	while is_same(board, rooms) and not cells.is_empty():
		var pos: Dictionary = cells.pop_front()
		var r = room(int(pos["y"]), int(pos["x"]))
		if r == null or r.get("locked", false):
			continue
		var targets: Array = []
		for t in r.get("tasks", []):
			if task_available(t):
				targets.append({"pos": pos, "task": t})
		if targets.is_empty():
			continue
		pending = {"type": "remoteOccupy", "char": c, "origin": pos, "rooms": board,
			"targets": targets, "remainingRooms": cells}
		log_line("【半璀璨加工】选择 " + pos_name(pos) + " 的一个任务。", "tactic")
		emit_changed()
		return
	after_action(c)

## 推进一个任务（occupy_task 与镜匠③共用）
func _advance_task(c: Dictionary, t: Dictionary, task_pos = null) -> void:
	if not task_available(t):
		return
	var kind := String(t.get("coop_kind", ""))
	if kind == "module":
		var targets := _coop_module_targets(int(t.region))
		if targets.is_empty():
			log_line("【传送模块】当前地图没有其他可用落点，启动次数保留。", "dim")
			return
		pending = {"type":"coopTeleport", "char":c, "task_id":t.id, "region":int(t.region), "targets":targets}
		emit_changed()
		return
	if kind == "contribution":
		var seat := int(c.seat)
		if t.contributors.has(seat):
			return
		t.contributors.append(seat)
	t["progress"] = int(t["progress"]) + 1
	_fx_basic_commit(c, "occupy")
	var cell := _cell(c["pos"] if task_pos == null else task_pos)
	_fx("task_complete" if int(t["progress"]) >= int(t["need"]) else "occupy", c, null,
		{"cell": cell, "task": String(t.get("id", "")), "remote": _cell(c["pos"]) != cell})
	log_line("【占领】" + c["def"]["name"] + " 推进「" + t["name"] + "」 " + str(int(t["progress"])) + "/" + str(int(t["need"])) + "。", "occupy")
	if int(t["progress"]) >= int(t["need"]):
		log_line("「" + t["name"] + "」完成！", "good")
		t["completed"] = int(t.get("completed", 0)) + 1
		t["done"] = not t.get("infinite", false) and int(t["completed"]) >= int(t.get("limit", 1))
		if not t["done"]:
			t["progress"] = 0
		if t.get("nodeGoal", false) and longspring.get("mode") == "node":
			var target_room: Dictionary = room_of(c.pos if task_pos == null else task_pos)
			_mark_longspring_goal(_longspring_seat_for_region(int(target_room.region)), int(c.seat))
		elif kind == "contribution":
			_award_contributors(t)
		elif play_mode == "coop" and t.get("reward", {}).get("t", "") == "prepare":
			record_prepared_reward(t, int(c.seat))
		else:
			give_task_reward(t.get("reward", null), c if task_pos == null else {"pos": task_pos, "seat":c.get("seat", 0)})
	emit_changed()

func _award_contributors(task: Dictionary) -> void:
	var count := int(task.need) + 2
	for seat in task.contributors:
		var receipt := "%s/%d/%d" % [task.id, task.completed, seat]
		if coop_reward_receipts.has(receipt):
			continue
		var cards := draw_upgrade(count)
		coop_reward_receipts[receipt] = cards.map(func(card): return card.id)
		_queue_coop_upgrades(seat, cards.map(func(card): return {"card": card, "assigned": null}))
		log_line("【协作奖励】席位 %d 获得 %d 张升级牌。" % [seat, cards.size()], "upgrade")

func _queue_coop_upgrades(slot: int, upgrades: Array) -> void:
	if upgrades.is_empty():
		return
	if not coop_rewards.has(slot):
		coop_rewards[slot] = []
	coop_rewards[slot].append_array(upgrades)

func _coop_module_targets(origin_region: int) -> Array:
	var result := []
	for r in rooms:
		if int(r.get("region", -1)) == origin_region or r.get("locked", false):
			continue
		if r.tasks.any(func(t): return t.get("coop_kind", "") == "module"):
			result.append({"x":int(r.x), "y":int(r.y)})
	return result

func choose_coop_teleport(y: int, x: int) -> bool:
	if pending == null or pending.get("type") != "coopTeleport" or modal != null:
		return false
	var dest := {"x":x, "y":y}
	var origin := int(pending.region)
	if not pending.targets.has(dest) or not _coop_module_targets(origin).has(dest):
		return false
	var used := int(module_uses.get(origin, 0))
	if used >= 2:
		return false
	var source: Dictionary = {}
	for r in rooms:
		if int(r.get("region", -1)) == origin:
			for task in r.tasks:
				if task.id == pending.task_id and task_available(task):
					source = task
	if source.is_empty():
		return false
	var actor: Dictionary = pending.char
	var previous := _teleport_previous
	_teleport_previous = {}
	pending = null
	module_uses[origin] = used + 1
	source.completed = used + 1
	source.done = used + 1 >= 2
	source.progress = 1 if source.done else 0
	var from_cell := _cell(actor.pos)
	actor.pos = dest
	_on_role_move(actor, from_cell)
	_fx_basic_commit(actor, "occupy")
	_fx("move", actor, null, {"from":from_cell, "cell":_cell(dest)})
	_check_enemy_alerts()
	log_line("【传送模块】%s 从 %s 区传送至 %s 区 %s，出发模块剩余 %d 次。" % [
		actor.def.name, String.chr(65 + origin), String.chr(65 + int(room(y, x).region)),
		pos_name(dest), 1 - used], "move")
	if previous.has("remainingRooms"):
		_continue_occupy_sequence(actor, previous.remainingRooms, previous.rooms)
	else:
		after_action(actor)
	return true

## 陈③鞘击：选中敌人后击退 1 格，然后操控移动 0~1 格
func choose_chen_kick(uid_: int) -> void:
	if pending == null or String(pending.get("type", "")) != "chenKick":
		return
	var c: Dictionary = pending["char"]
	var e = null
	for x in pending["targets"]:
		if int(x["uid"]) == uid_:
			e = x
			break
	pending = null
	var kicked := false
	if e != null:
		_record_tactic(c, "a3")
		var ey := int(e["pos"]["y"])
		var ex := int(e["pos"]["x"])
		var dirx := 1
		if ex < int(c["pos"]["x"]):
			dirx = -1
		elif ex == int(c["pos"]["x"]):
			dirx = int(c.get("facing", 1))
		var nx := ex + dirx
		var blocked := false
		for other in enemies:
			if other != e and int(other["pos"]["y"]) == ey and int(other["pos"]["x"]) == nx:
				blocked = true
		if room(ey, nx) != null and not blocked:
			_fx_tactic(c, "a3", e, {"cell": Vector2i(nx, ey)})
			kicked = true
			e["pos"] = {"y": ey, "x": nx}
			_check_enemy_alerts()
			log_line("【鞘击】" + e["def"]["name"] + " 被击退至 " + pos_name(e["pos"]) + "。", "tactic")
		else:
			log_line("【鞘击】" + e["def"]["name"] + " 身后没有空格，未被击退。", "dim")
	var dests := move_targets(c, 1)
	if dests.is_empty():
		after_action(c)
		return
	pending = {"type": "moveTarget", "char": c, "targets": dests, "free": true, "after": "chen_a3", "kickFx": kicked}
	emit_changed()

## 陈⑤赤霄·绝影：打开「选择一个战术执行」
func _chen_a5_open(c: Dictionary) -> void:
	if game_over:
		return
	var st = c["flags"].get("chenA5", null)
	if st == null:
		after_action(c)
		return
	var left: Array = st["left"]
	if left.is_empty():
		c["flags"].erase("chenA5")
		log_line("【赤霄·绝影】战术已全部执行完毕。", "tactic")
		after_action(c)
		return
	pending = {"type": "chenA5", "char": c, "left": left}
	emit_changed()

func choose_chen_a5_run(ab_key: String) -> void:
	if pending == null or String(pending.get("type", "")) != "chenA5":
		return
	var c: Dictionary = pending["char"]
	var st = c["flags"].get("chenA5", null)
	if st == null:
		return
	var left: Array = st["left"]
	if not left.has(ab_key):
		return
	left.erase(ab_key)
	var ab = null
	for a in c["def"]["abilities"]:
		if String(a["key"]) == ab_key:
			ab = a
			break
	if ab == null:
		return
	pending = null
	mark_tactic(c, ab)
	run_tactic(c, ab)

## 攻击完成后回到「选择战术」
func _chen_a5_after_attack(c: Dictionary) -> void:
	c["flags"]["chenA5atk"] = false
	_chen_a5_open(c)

## 一个战术后：操控攻击一次
func _chen_a5_after_tactic(c: Dictionary) -> void:
	c["flags"]["chenA5atk"] = true
	var targets: Array = []
	for e in enemies:
		if can_attack(c, e):
			targets.append(e)
	if targets.is_empty():
		c["flags"]["chenA5atk"] = false
		_chen_a5_open(c)
		return
	log_line("【赤霄·绝影】操控攻击一次（点击敌人，或结束）。", "tactic")
	pending = {"type": "chenA5Attack", "char": c, "targets": targets}
	emit_changed()

func choose_chen_a5_attack(uid_: int) -> void:
	if pending == null or String(pending.get("type", "")) != "chenA5Attack":
		return
	var c: Dictionary = pending["char"]
	var e = null
	for x in pending["targets"]:
		if int(x["uid"]) == uid_:
			e = x
			break
	pending = null
	c["flags"]["chenA5atk"] = false
	if e != null:
		perform_attack(c, e)
	_chen_a5_open(c)

func skip_chen_a5_attack() -> void:
	if pending == null or String(pending.get("type", "")) != "chenA5Attack":
		return
	var c: Dictionary = pending["char"]
	pending = null
	c["flags"]["chenA5atk"] = false
	log_line("【赤霄·绝影】不攻击，继续。", "dim")
	_chen_a5_open(c)

func end_chen_a5() -> void:
	if pending == null or String(pending.get("type", "")) != "chenA5":
		return
	var c: Dictionary = pending["char"]
	pending = null
	c["flags"].erase("chenA5")
	log_line("【赤霄·绝影】结束。", "dim")
	emit_changed()

func damage_char(c: Dictionary, amount: int, src = null) -> void:
	var dmg := amount
	var absorbed := 0
	var buffered := false
	# ◆18 古堡的子嗣（已激活）：受到自身攻击距离以外的敌人伤害变为 1
	if src != null and src.get("def", null) != null and String(equip_relic(c).get("key", "")) == "r18":
		var rng := int(c.get("stats", {}).get("range", 1))
		if c.get("pos", null) != null and src.get("pos", null) != null and distance(c["pos"], src["pos"]) > rng:
			dmg = 1
			log_line("【古堡的子嗣】距离外的伤害被压至 1 点。", "dim")
	# 缓冲：受伤害时优先消耗一层抵消一次伤害
	while dmg > 0 and int(c.get("buffer", 0)) > 0:
		c["buffer"] = int(c["buffer"]) - 1
		buffered = true
		dmg = 0
		log_line(c["def"]["name"] + " 的缓冲抵消了本次伤害。", "dim")
	if int(c["shield"]) > 0:
		absorbed = mini(int(c["shield"]), dmg)
		c["shield"] = int(c["shield"]) - absorbed
		dmg -= absorbed
		if absorbed > 0:
			log_line(c["def"]["name"] + " 的防护抵挡 " + str(absorbed) + " 点。", "dim")
	if dmg > 0:
		var core_damage: int = mini(dmg, core_hp)
		_fx("hit", src, c, {"amount": dmg, "hp_lost": core_damage, "shield_absorbed": absorbed, "remaining": maxi(0, core_hp - dmg), "cause": "enemy_attack"})
		core_hp -= dmg
		log_line(c["def"]["name"] + " 受到 " + str(dmg) + " 点伤害，核心 HP " + str(maxi(0, core_hp)) + "/" + str(core_max) + "。", "dmg", String(c["key"]))
		if c.def_key == "istina" and active(c, "a3") and absorbed > 0 and src != null and enemies.has(src):
			log_line("【十二把椅子】失去防护并受伤，反击 " + String(src.def.name) + "。", "attack")
			_fx("attack", c, src, {"variant": "counter"})
			damage_enemy(src, maxi(0, atk_of(c) + str_of(c)), {"source": c, "counter": true})
		# 镜匠②思维漫射：受到伤害后获得 4 层防护
		if String(c["def_key"]) == "kaleido" and active(c, "a2"):
			give_shield(c, 4, c)
			log_line("【思维漫射】" + c["def"]["name"] + " 获得 4 层防护。", "good")
	elif buffered or absorbed > 0:
		_fx("blocked", src, c, {"attempted": amount, "amount": absorbed, "blocked": "缓冲" if buffered else "防护", "remaining": core_hp})
	elif src != null:
		_fx("no_damage", src, c, {"amount": 0})
	if core_hp <= 0:
		core_hp = 0
		game_over = true
		phase = "over"
		log_line("✖ 核心 HP 归零，关卡失败。", "lose")
		emit_changed()
		return
	emit_changed()

func finish_enemy_turn() -> bool:
	if not longspring.is_empty() and phase != "enemy":
		return false
	if game_over or level_won:
		phase = "over"
		emit_changed()
		return false
	for e in active_enemy_turn:
		if not enemies.has(e) or int(e["hp"]) <= 0:
			continue
		if e.def.get("role") in ["anvil", "frag"] and e.actIdx >= 3:
			_withdraw_longspring(e)
			continue
		var n := int(e["def"].get("upgrade", 0))
		e["upgrade"] = e["upgrade"] + draw_upgrade(n)
		refresh_enemy(e)
		e["actIdx"] = int(e["actIdx"]) + 1
	if not active_enemy_turn.is_empty():
		log_line("行动中的敌人按升级值抽取升级牌，能力刷新。", "dim")
	active_enemy_turn.clear()
	for e in enemies.duplicate():
		if int(e.get("poison", 0)) > 0:
			true_damage_enemy(e, int(e["poison"]), true, null, "poison")
	if game_over:
		return false
	phase = "play"
	if longspring.get("mode") == "node":
		_spend_longspring_sand()
		log_line("【时之砂】节点完整轮次结算 · 余 %d 格。" % longspring.balance, "wheel")
		if longspring_all_goals_met():
			emit_changed()
			return false
	start_round()
	return false

func is_boss_target(uid: int) -> bool:
	return bool(boss_targets.get(uid, false))

func check_win() -> bool:
	return level_won or (not game_over and not boss_targets.is_empty() and not boss_targets.values().has(true))

