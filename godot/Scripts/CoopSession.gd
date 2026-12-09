extends RefCounted
## Transport-independent, single-writer cooperative round controller.
const Rules := preload("res://Scripts/CoopRules.gd")
const BattleView := preload("res://Scripts/CoopBattleView.gd")
const Squad := preload("res://Scripts/SquadRules.gd")
const VERSION := 10
const Names := preload("res://Scripts/ProfileStore.gd")
const TURN_MS := 20000
const MAX_REQUESTS_PER_ROUND := 512

var game: Game
var seats: Dictionary = {}
var capacity := 4
var stage := "lobby"
var blocked_reason := ""
var current_slot := 0
var turn_id := 0
var remaining_ms := 0
var round_draws := {}
var _last_tick := -1
var _presentation_blocked := false
var _end_effects_done := false

var used_ids: Dictionary = {}
var events: Array = []
var enemy_rounds := 0
var scaled_seats := 1
var hands: Dictionary = {}
var _active_actor_key := ""
var _distributed_round := 0
var _enemy_round_id := -1
var _active_plan: Dictionary = {}
var _active_step: Dictionary = {}
var choice_revision := 0
var _rosters := {}
var _cognition_unlocked := {}
var _candidates := {}
var _picks := {}
var _reward_modals := {}
var _longspring_votes := {}
var _longspring_suspended := {}
var _longspring_upgrade_seats: Array = []
var _longspring_vote_rng := RandomNumberGenerator.new()
var danmaku := preload("res://Scripts/CoopDanmakuProtocol.gd").new()

func add_seat(slot: int, label: String, ai := false) -> bool:
	if stage != "lobby" or seats.size() >= capacity or seats.has(slot) or slot < 1 or slot > capacity:
		return false
	var nick := Names.player_name(label)
	if nick.is_empty():
		return false
	danmaku.new_occupant(slot)
	seats[slot] = {"name": nick, "ai": ai, "takeover": false, "auto_id": 0, "online": true, "ended": false, "until": 0, "roster_ready": ai, "deployed": false}
	if ai:
		_rosters[slot] = Rules.DEFAULT_ROSTER.duplicate()
		_cognition_unlocked[slot] = []
	hands[slot] = []
	return true

func active_count() -> int:
	return seats.values().filter(func(s): return s.online).size()

func set_roster(slot: int, keys: Array, unlocked: Variant = null) -> bool:
	if stage != "lobby" or not seats.has(slot) or not seats[slot].online or not Squad.valid(keys, unlocked):
		return false
	_rosters[slot] = keys.duplicate()
	_cognition_unlocked[slot] = unlocked.duplicate() if unlocked is Array else null
	seats[slot].roster_ready = true
	return true

func start(level: int, difficulty: String, seed_value: int, roster: Array = [], unlocked: Variant = null) -> bool:
	if stage != "lobby" or active_count() < 1 or level not in Game.COOP_LEVELS or difficulty not in Game.DIFFICULTIES:
		return false
	if not roster.is_empty() and not set_roster(1, roster, unlocked):
		return false
	for slot in seats:
		if not seats[slot].roster_ready or not Squad.valid(_rosters.get(slot, [])):
			return false
	scaled_seats = seats.size()
	game = Game.new()
	game.coop_hands = hands
	game.presentation_seats = seats
	game.coop_slots = seats.keys()
	game.coop_slots.sort()
	game.setup_coop(level, seed_value, difficulty, scaled_seats, _rosters[game.coop_slots.front()])
	_longspring_vote_rng.seed = seed_value ^ 0x4c535052
	game.presentation.connect(_record_event)
	game.other_seat_draw.connect(_receive_seat_draw)
	stage = "setup"
	for slot in game.coop_slots:
		game.set_coop_team(slot)
		game.cognition_unlocked = _cognition_unlocked.get(slot)
		game.set_roster(_rosters[slot])
		_candidates[slot] = game.setup_choices.map(func(c): return {"key":c.def_key, "name":c.def.name})
	game.set_coop_team(game.coop_slots.front())
	for slot in game.coop_slots:
		if seats[slot].ai:
			_ai_deploy(slot)
	return true

func _receive_seat_draw(slot: int, cards: Array) -> void:
	hands[slot].append_array(cards)

func _record_event(event: Dictionary) -> void:
	if event.kind in ["ability_banner", "s_activation"]:
		var title: String = event.ability_name if event.kind == "s_activation" else event.ability_data.name
		var label := "S 级激活" if event.kind == "s_activation" else "能力激活"
		game.log_line("【%s】%s · %s · %s" % [label, Game.credit_text(event.credit), event.actor.name, title],
			"good", event.actor.key, event.event_id)
	events.append(event)

func deploy(slot: int, keys: Array) -> bool:
	if not seats.has(slot) or (not seats[slot].online and not _automatic(slot)):
		return false
	if _picks.has(slot):
		return _picks[slot] == keys
	if stage != "setup" or keys.size() != 2 or keys[0] == keys[1]:
		return false
	var offered: Array = _candidates[slot].map(func(c): return c.key)
	if not keys.all(func(k): return offered.has(k)) or not game.deploy_coop_team(slot, _rosters[slot], keys):
		return false
	_picks[slot] = keys.duplicate()
	seats[slot].deployed = true
	if _picks.size() == scaled_seats:
		game.set_coop_team(game.coop_slots.front())
		if game.longspring.is_empty():
			game.start_round()
			_new_planning()
		else:
			game.open_longspring_map()
			_open_longspring_vote()
	return true

func _ai_deploy(slot: int) -> void:
	deploy(slot, _candidates[slot].slice(0, 2).map(func(c): return c.key))

func _automatic(slot: int) -> bool:
	return seats[slot].ai or seats[slot].takeover

func _timer_running() -> bool:
	if current_slot == 0 or _automatic(current_slot) or _presentation_blocked:
		return false
	if stage == "settlement":
		return _has_reward(current_slot)
	if stage != "planning" or game.game_over or game.level_won:
		return false
	if _has_reward(current_slot) or game.modal != null or game.pending != null:
		return true
	return game.phase == "play" and (not seats[current_slot].ended or hands[current_slot].size() > Game.HAND_LIMIT)

func offline(slot: int, now_ms: int) -> void:
	if not seats.has(slot) or seats[slot].ai or not seats[slot].online:
		return
	tick_offline(now_ms)
	if stage == "lobby":
		_rosters.erase(slot)
		_cognition_unlocked.erase(slot)
		seats.erase(slot)
		hands.erase(slot)
		return
	seats[slot].online = false
	if stage == "setup":
		seats[slot].until = now_ms + TURN_MS
	if current_slot == slot:
		_presentation_blocked = false

func reconnect(slot: int, now_ms: int) -> bool:
	if not seats.has(slot) or seats[slot].ai or seats[slot].online:
		return false
	tick_offline(now_ms)
	seats[slot].online = true
	seats[slot].until = 0
	return true

func tick_offline(now_ms: int) -> bool:
	var elapsed := 0 if _last_tick < 0 else maxi(0, now_ms - _last_tick)
	_last_tick = maxi(now_ms, _last_tick)
	if stage == "longspring_map":
		var previous := remaining_ms
		remaining_ms = maxi(0, remaining_ms - elapsed)
		if remaining_ms == 0 and previous > 0:
			for slot in game.coop_slots:
				if not _automatic(slot) and not _longspring_votes.has(slot):
					_take_over(slot)
			_advance_longspring_vote()
			return true
		return false
	if _timer_running():
		remaining_ms = maxi(0, remaining_ms - elapsed)
		if remaining_ms == 0:
			_take_over(current_slot)
			return true
	if stage != "setup":
		return false
	var changed := false
	for slot in game.coop_slots:
		var seat: Dictionary = seats[slot]
		if not seat.online and not seat.deployed and not seat.takeover and now_ms >= seat.until:
			_take_over(slot)
			_ai_deploy(slot)
			changed = true
	return changed

func _take_over(slot: int) -> void:
	seats[slot].takeover = true
	seats[slot].auto_id += 1
	if slot == current_slot:
		choice_revision += 1
	game.log_line("【合作】席位 %d 超时，由 AI 托管。" % slot, "dim")

func set_presentation_blocked(slot: int, reported_turn: int, blocked: bool, now_ms: int) -> bool:
	if slot == 0 or current_slot != slot or turn_id != reported_turn or not seats[slot].online:
		return false
	tick_offline(now_ms)
	if _presentation_blocked == blocked:
		return false
	_presentation_blocked = blocked
	return true

func _new_planning() -> void:
	for ticket in used_ids.keys():
		if int(used_ids[ticket].received_round) < game.round - 1:
			used_ids.erase(ticket)
	for seat in seats.values():
		seat.ended = false
	stage = "planning"
	_distribute_round_draws()
	_begin_slot(game.coop_slots.front())

func _open_longspring_vote() -> void:
	stage = "longspring_map"
	current_slot = 0
	remaining_ms = TURN_MS
	_presentation_blocked = false
	_longspring_votes.clear()

func _advance_longspring_vote() -> void:
	for slot in game.coop_slots:
		if _automatic(slot) and not _longspring_votes.has(slot):
			_longspring_votes[slot] = Game.Longspring.automatic_option(game.longspring)
	if _longspring_votes.size() != scaled_seats:
		return
	var first: int = _longspring_votes[game.coop_slots.front()]
	var differs := _longspring_votes.values().any(func(option): return option != first)
	var selected := int(Game.pick(game.coop_slots, _longspring_vote_rng)) if differs else 0
	var option: int = _longspring_votes[selected] if differs else first
	_longspring_votes.clear()
	if game.resolve_longspring_option(option, selected):
		# The decision revision rejects older packets even after their receipts expire.
		for ticket in used_ids.keys():
			var request: Dictionary = used_ids[ticket].request
			var previous = request.get("decision")
			if request.get("op") == "longspring_vote" and (not previous is int or previous < game.longspring.decision - 1):
				used_ids.erase(ticket)
		if option == 0:
			remaining_ms = TURN_MS
		else:
			_new_planning()

func _submit_longspring_vote(slot: int, message: Dictionary) -> String:
	if stage != "longspring_map" or _automatic(slot):
		return "当前席位不能提交探索决策"
	if not message.get("decision") is int or message.decision != game.longspring.decision:
		return "探索决策已更新"
	if not message.get("option") is int or not Game.Longspring.valid_option(game.longspring, message.option):
		return "该探索或节点当前不可用"
	if _longspring_votes.has(slot):
		return "" if _longspring_votes[slot] == message.option else "本席已提交本次决策"
	_longspring_votes[slot] = message.option
	_advance_longspring_vote()
	return ""

func _sync_longspring_transition() -> bool:
	if game.longspring.is_empty() or not _longspring_suspended.is_empty():
		return false
	if game.longspring.get("mode") == "reward":
		game._defer_longspring_upgrades_without_target()
	if game.pending == null and game.modal == null:
		if _open_longspring_upgrades():
			return true
	if not game.longspring_can_settle():
		return false
	var owner := game.longspring_reward_slot()
	if current_slot != owner or stage != "planning":
		stage = "planning"
		_begin_slot(owner)
	game.settle_longspring()
	match game.longspring.mode:
		"map": _open_longspring_vote()
		"boss": _new_planning()
	return true

## Immediate rewards can interrupt a different seat or the enemy sequence.
## The suspended seat's hand, remaining time and action flow are restored afterward.
func _open_longspring_upgrades() -> bool:
	if game._longspring_upgrades.is_empty():
		return false
	var bound := game.coop_team
	for slot in game.coop_slots:
		game.set_coop_team(slot)
		game._defer_longspring_upgrades_without_target()
		var upgrades := game.take_longspring_upgrades()
		if not upgrades.is_empty():
			game._queue_coop_upgrades(slot, upgrades)
			_longspring_upgrade_seats.append(slot)
	game.set_coop_team(bound)
	if _longspring_upgrade_seats.is_empty():
		return false
	_longspring_suspended = {
		"stage": stage, "slot": current_slot, "turn_id": turn_id, "team": bound, "hand": game.hand,
		"time": remaining_ms, "end_effects": _end_effects_done, "actor": _active_actor_key,
		"plan": _active_plan.duplicate(true), "step": _active_step.duplicate(true),
	}
	stage = "planning"
	_begin_slot(int(_longspring_upgrade_seats.front()))
	return true

func _continue_longspring_upgrades() -> void:
	if _has_reward(current_slot):
		return
	_longspring_upgrade_seats.pop_front()
	if not _longspring_upgrade_seats.is_empty():
		_begin_slot(int(_longspring_upgrade_seats.front()))
		return
	var suspended := _longspring_suspended
	_longspring_suspended = {}
	stage = suspended.stage
	current_slot = suspended.slot
	turn_id += 1
	choice_revision += 1
	remaining_ms = suspended.time
	_end_effects_done = suspended.end_effects
	_active_actor_key = suspended.actor
	_active_plan = suspended.plan
	_active_step = suspended.step
	_presentation_blocked = false
	game.set_coop_team(suspended.team)
	game.hand = suspended.hand
	if _sync_longspring_transition():
		return
	if stage == "enemy" and game.phase != "enemy":
		_new_planning()
	elif stage == "planning":
		game.begin_coop_personal_turn(current_slot)
		_finish_personal_turn()

func _distribute_round_draws() -> void:
	if _distributed_round == game.round:
		return
	round_draws.clear()
	for slot in game.coop_slots:
		var base: Array = game.take_coop_round_draw(slot)
		var extra: Array = game.take_prepared_cards(slot)
		hands[slot].append_array(base)
		hands[slot].append_array(extra)
		_clear_played_suits(hands[slot])
		round_draws[slot] = {"base":base.size(), "extra":extra.size()}
	_distributed_round = game.round

func _begin_slot(slot: int) -> void:
	current_slot = slot
	turn_id += 1
	choice_revision += 1
	remaining_ms = 0 if _automatic(slot) else TURN_MS
	_presentation_blocked = false
	_end_effects_done = false
	_active_actor_key = ""
	_active_plan.clear()
	_active_step.clear()
	game.set_coop_team(slot)
	game.hand = hands[slot]
	if stage == "planning" and _longspring_suspended.is_empty():
		game.begin_coop_personal_turn(slot)

func _finish_personal_turn() -> void:
	var slot := current_slot
	if not seats[slot].ended or not _idle_play() or hands[slot].size() > Game.HAND_LIMIT:
		return
	if not _end_effects_done:
		var board := game.rooms
		_end_effects_done = game.end_coop_personal_turn(slot)
		if game.game_over or game.level_won:
			_finish_game()
			return
		if _sync_longspring_transition():
			return
		if not is_same(board, game.rooms) or not _idle_play() or not _end_effects_done:
			return
	var next := game.coop_slots.find(slot) + 1
	if next < game.coop_slots.size():
		_begin_slot(game.coop_slots[next])
		return
	current_slot = 0
	remaining_ms = 0
	_presentation_blocked = false
	game.hand = []
	game.set_coop_team(game.coop_slots.front())
	stage = "enemy"
	_enemy_round_id = game.round
	enemy_rounds += 1
	game.begin_enemy_turn()
	if game.game_over or game.level_won:
		_finish_game()

func handle(slot: int, message: Dictionary) -> String:
	if game == null or not seats.has(slot) or not seats[slot].online or seats[slot].ai:
		return "当前席位不可操作"
	if not message.get("round_id") is int:
		return "回合编号无效"
	var id: String = message.get("action_id", "") if message.get("action_id") is String else ""
	if id.is_empty() or id.length() > 48:
		return "行动编号无效"
	var ticket := "%d/%d/%s" % [slot, message.round_id, id]
	if used_ids.has(ticket):
		var prior: Dictionary = used_ids[ticket]
		return String(prior.result) if prior.request == message else "行动编号已用于不同请求"
	var stop_for_prior_round: bool = message.get("op") == "stop_auto" and message.round_id >= 0 and message.round_id < game.round
	if message.round_id != game.round and not stop_for_prior_round:
		return "轮次已变更"
	var request_count := 0
	for cached in used_ids.values():
		if cached.received_round == game.round and cached.slot == slot:
			request_count += 1
	if request_count >= MAX_REQUESTS_PER_ROUND:
		return "本轮请求上限"
	var receipt := {"request":message.duplicate(true), "result":"", "slot":slot, "received_round":game.round}
	used_ids[ticket] = receipt
	var result := _handle_request(slot, message)
	receipt.result = result
	return result

func _handle_request(slot: int, message: Dictionary) -> String:
	if message.get("op") == "stop_auto":
		if not message.get("auto_id") is int or message.auto_id <= 0 or message.auto_id != seats[slot].auto_id:
			return "托管状态已更新"
		if not seats[slot].takeover:
			return ""
		seats[slot].takeover = false
		if slot == current_slot:
			choice_revision += 1
			remaining_ms = TURN_MS
			_active_plan.clear()
			_active_step.clear()
		if _longspring_suspended.get("slot") == slot:
			_longspring_suspended.time = TURN_MS
			_longspring_suspended.plan.clear()
			_longspring_suspended.step.clear()
		game.log_line("【合作】席位 %d 停止托管。" % slot, "dim")
		return ""
	if message.get("op") == "longspring_vote":
		return _submit_longspring_vote(slot, message)
	if message.get("op") != "battle_input":
		return "不支持的合作操作"
	if not message.get("turn_id") is int or message.turn_id != turn_id:
		return "个人回合已变更"
	if current_slot != slot or stage not in ["planning", "settlement"] or seats[slot].takeover:
		return "当前没有本席操作权"
	if _presentation_blocked:
		return "请等待本席演出完成"
	if not message.get("choice_revision") is int or message.choice_revision != choice_revision:
		return "选择已更新，请按当前界面重新选择"
	var result := _battle_input(slot, message)
	if result.is_empty():
		_after_decision()
		if not _automatic(slot):
			if slot == current_slot and message.turn_id == turn_id:
				remaining_ms = TURN_MS
			elif _longspring_suspended.get("slot") == slot and _longspring_suspended.get("turn_id") == message.turn_id:
				_longspring_suspended.time = TURN_MS
	return result

func _battle_input(slot: int, message: Dictionary) -> String:
	var method = message.get("method")
	var args = message.get("args")
	if not method is String or not args is Dictionary:
		return "操作参数无效"
	if _has_reward(slot):
		return _reward_input(slot, method, args)
	if stage != "planning" or game.game_over or game.level_won:
		return "作战已结束"
	if game.modal != null or game.pending != null:
		return _dispatch_choice(slot, method, args)
	if game.longspring_all_goals_met() or game.longspring.get("mode") == "reward":
		return "节点已达标，正在结算奖励"
	match method:
		"play_card":
			if seats[slot].ended or not args.get("use_as_club", false) is bool or args.get("use_as_club", false):
				return "本席已结束回合或需要先发动统领"
			return _accept_card(args.get("card_id"))
		"end_play_phase":
			if seats[slot].ended or not _idle_play():
				return "当前不能结束个人回合"
			_end_play(slot)
			return ""
		"stuck_pass", "discard_card":
			return _discard_for_seat(slot, args.get("card_id"), method == "stuck_pass")
		"use_command":
			return _use_command(slot, args)
		"leave_challenge_domain":
			if seats[slot].ended or not _idle_play() or not game.in_challenge or not game.LEVEL.get("allowLeaveChallenge", false) or game.boss_targets.values().has(true):
				return "当前不能离开挑战领域"
			game.leave_challenge_domain("主动返回")
			return ""
	return "当前没有对应的行动或选择"

func _end_play(slot: int) -> void:
	seats[slot].ended = true
	game.log_line("【合作】%s 结束个人回合。" % seats[slot].name, "round")

func _after_decision() -> void:
	choice_revision += 1
	if not _longspring_suspended.is_empty():
		_continue_longspring_upgrades()
	elif stage == "settlement":
		if not _has_reward(current_slot):
			_next_settlement_seat()
	elif game.game_over or game.level_won:
		_finish_game()
	elif stage == "planning" and not _sync_longspring_transition():
		game.begin_coop_personal_turn(current_slot)
		if game.pending != null and game.pending.get("char") is Dictionary:
			_active_actor_key = game.pending.char.key
		elif _idle_play():
			_active_actor_key = ""
			_active_plan.clear()
			_active_step.clear()
		_finish_personal_turn()

func _has_reward(slot: int) -> bool:
	return _reward_modals.has(slot) or not game.coop_rewards.get(slot, []).is_empty()

# Apply the owner's reward beside its suspended dispatch or round-start choice.
func _reward_input(slot: int, method: String, args: Dictionary) -> String:
	var saved_pending = game.pending
	var saved_modal = game.modal
	var saved_upgrades := game.pending_upgrades
	var saved_assist := game.assist
	game.pending = null
	game.assist = {}
	game.modal = _reward_modals.get(slot, {"type":"upgrade"})
	game.pending_upgrades = game.coop_rewards.get(slot, [])
	var error := "当前奖励选项无效"
	var kind: String = game.modal.type
	var target: Variant = null
	match method:
		"choose_thaw":
			if kind == "thawTransfer":
				target = args.get("char_key")
		"assign_upgrade":
			if kind == "upgrade" and args.get("char_key") is String and game.char_by_key.has(args.char_key):
				target = args.char_key
		"assign_upgrade_to_relic":
			if kind == "upgrade" and args.get("relic_key") is String:
				target = "relic:" + args.relic_key
		"auto_assign_upgrades":
			if kind == "upgrade" and game.upgrade_targets().any(func(t): return t.kind == "char"):
				game.auto_assign_upgrades()
				error = ""
		"choose_equip_target":
			if kind == "equip":
				target = args.get("char_key")
		"retire_front":
			if kind == "retire":
				target = args.get("char_key")
	if target != null and _choice_is_valid(kind, target) and _apply_player_choice(kind, target):
		error = ""
	if error.is_empty():
		game._defer_longspring_upgrades_without_target()
		if game.pending_upgrades.is_empty():
			game.coop_rewards.erase(slot)
		if game.modal == null:
			_reward_modals.erase(slot)
		else:
			_reward_modals[slot] = game.modal

	game.modal = saved_modal
	game.pending_upgrades = saved_upgrades
	game.pending = saved_pending
	game.assist = saved_assist
	return error

func _ai_reward(slot: int) -> void:
	var box: Dictionary = _reward_modals.get(slot, {"type":"upgrade"})
	if box.type == "upgrade":
		var target := _ai_upgrade_target()
		if not target.is_empty():
			_reward_input(slot, "assign_upgrade", {"char_key": target})
		else:
			var targets := game.upgrade_targets()
			if not targets.is_empty():
				_reward_input(slot, "assign_upgrade_to_relic", {"relic_key": targets.front().key})
	elif box.type == "thawTransfer" and not box.choices.is_empty():
		_reward_input(slot, "choose_thaw", {"char_key":box.choices[0]})
	elif box.type in ["equip", "retire"] and not box.fronts.is_empty():
		_reward_input(slot, "choose_equip_target" if box.type == "equip" else "retire_front", {"char_key":box.fronts[0]})

func _idle_play() -> bool:
	return stage == "planning" and current_slot > 0 and not _has_reward(current_slot) and game.phase == "play" and game.modal == null and game.pending == null

func _discard_for_seat(slot: int, id: Variant, stuck: bool) -> String:
	if not _idle_play():
		return "请先完成当前选择"
	var top := projected_top()
	if stuck and (seats[slot].ended or hands[slot].any(func(card): return _can_respond(card, top, card.suit))):
		return "当前仍有牌可以响应，或本席已经结束"
	if not stuck and (not seats[slot].ended or hands[slot].size() <= Game.HAND_LIMIT):
		return "当前不需要从手牌弃牌"
	var index := _hand_index(hands[slot], id)
	if index < 0:
		return "手牌已不在调度区"
	var discarded := game._discard_from_hand(index)
	game.log_line("【合作】%s 弃置 %s。" % [seats[slot].name, Game.card_text(discarded)], "dim")
	if stuck:
		_end_play(slot)
	return ""

func _hand_index(hand: Array, id: Variant) -> int:
	return hand.find_custom(func(card): return card.id == id) if id is int else -1

func _use_command(slot: int, args: Dictionary) -> String:
	if seats[slot].ended or not _idle_play():
		return "请先完成当前选择再发动统领"
	var c = game.char_by_key.get(args.get("char_key"))
	var key = args.get("ability_key")
	if c == null or c.seat != slot or not key is String:
		return "统领参数无效"
	game.set_coop_team(slot)
	var abilities := game.command_abilities(c).filter(func(ab): return ab.key == key)
	if abilities.is_empty():
		return "统领不可用"
	if not game.use_command(c, abilities[0]):
		return "统领不可用"
	_active_actor_key = String(c.key)
	return ""

func _dispatch_choice(slot: int, method: String, args: Dictionary) -> String:
	var choice = game.modal if game.modal != null else game.pending
	if choice == null:
		return "当前没有待完成的选择"
	var kind: String = choice.type
	var expected: Array = []
	var value: Variant
	match method:
		"do_action":
			if not args.get("kind") is String:
				return "行动参数无效"
			return _choose_action(slot, args.kind)
		"choose_attack_target":
			expected = ["attackTarget", "attackMulti"]
			value = args.get("enemy_uid")
		"confirm_multi_attack":
			expected = ["attackMulti"]
			value = "confirm"
		"choose_coop_teleport":
			if kind != "coopTeleport" or not args.get("x") is int or not args.get("y") is int:
				return "传送坐标无效"
			return "" if game.choose_coop_teleport(args.y, args.x) else "传送目标无效"
		"choose_yunji_cell":
			expected = ["yunjiCells", "yunjiStep"]
			if not args.get("x") is int or not args.get("y") is int:
				return "坐标无效"
			value = Vector2i(args.x, args.y)
		"choose_thaw":
			expected = ["thawTransfer"]
			value = args.get("char_key")
		"choose_move_target", "choose_engine_cell":
			expected = ["moveTarget"] if method == "choose_move_target" else ["enginePlace"]
			if not args.get("x") is int or not args.get("y") is int:
				return "坐标无效"
			value = Vector2i(args.x, args.y)
		"choose_occupy_task":
			expected = ["occupyTarget"]
			value = args.get("task_id")
		"choose_remote_occupy":
			if kind != "remoteOccupy" or not args.get("x") is int or not args.get("y") is int or not args.get("task_id") is String:
				return "任务坐标无效"
			var pos := {"x":args.x, "y":args.y}
			if not game.can_choose_occupy(pos, args.task_id):
				return "任务已失效"
			game.choose_remote_occupy(pos, args.task_id)
			return ""
		"choose_tactic", "choose_chen_a5_run":
			expected = ["tacticPick"] if method == "choose_tactic" else ["chenA5"]
			value = args.get("ability_key")
		"choose_tactic_dir":
			expected = ["tacticDir"]
			value = args.get("direction")
		"choose_tactic_enemy", "choose_chain_enemy", "choose_chen_kick", "choose_chen_a5_attack":
			var kinds := {"choose_tactic_enemy":"tacticEnemy", "choose_chain_enemy":"chainPick", "choose_chen_kick":"chenKick", "choose_chen_a5_attack":"chenA5Attack"}
			expected = [kinds[method]]
			value = args.get("enemy_uid")
		"choose_fang_support", "choose_shield_char", "choose_assist_target":
			var kinds := {"choose_fang_support":"fangSupport", "choose_shield_char":"shieldPick", "choose_assist_target":"assistPick"}
			expected = [kinds[method]]
			value = args.get("char_key")
		"choose_snakek_mode":
			expected = ["snakekMode"]
			value = args.get("mode")
		"choose_platinum_payment":
			expected = ["platinumPay"]
			value = args.get("card_id")
		"pick_camera_discard":
			expected = ["cameraDiscard"]
			value = _hand_index(game.hand, args.get("card_id"))
		"pick_wild_card":
			if kind != "wildPick":
				return "当前没有待完成的梅花统领"
			return _accept_card(args.get("card_id"), true)
		"choose_recruit", "retire_front", "choose_equip_target", "assign_upgrade":
			var kinds := {"choose_recruit":"recruit","retire_front":"retire","choose_equip_target":"equip","assign_upgrade":"upgrade"}
			expected = [kinds[method]]
			value = args.get("char_key")
		"choose_relic":
			expected = ["relic"]
			value = args.get("relic_key")
		"assign_upgrade_to_relic":
			expected = ["upgrade"]
			if not args.get("relic_key") is String:
				return "藏品参数无效"
			value = "relic:" + args.relic_key
		"choose_pick_all":
			expected = ["pickAll"]
			value = args.get("key")
		"end_chen_a5":
			expected = ["chenA5"]
			value = "end"
		"skip_chen_a5_attack":
			expected = ["chenA5Attack"]
			value = "skip"
		"auto_assign_upgrades":
			if kind != "upgrade":
				return "当前没有待分配的升级牌"
			game.auto_assign_upgrades()
			return ""
		"cancel_modal":
			if kind != "pickAll" or game.longspring.get("mode") == "reward":
				return "当前奖励不能取消"
			game.cancel_modal()
			return ""
		"cancel":
			if game.modal != null or kind in ["action", "fangSupport"] or choice.get("after") in ["greyy_a4", "forced_basic"]:
				return "当前选择不能取消"
			game.cancel()
			return ""
		"skip_choice":
			if game.modal != null or kind not in ["chainPick", "shieldPick", "remoteOccupy"]:
				return "当前选择不能跳过"
			game.skip_choice()
			return ""
		_:
			return "不支持的战斗操作"
	if kind not in expected:
		return "目标已失效或选择无效"
	return _choose_choice(slot, value)

func _accept_card(id: Variant, as_club := false) -> String:
	if game.phase != "play" or game.modal != null or (not as_club and game.pending != null):
		return "请先完成当前选择"
	var index := _hand_index(game.hand, id)
	if index < 0:
		return "手牌已不在调度区"
	var card: Dictionary = game.hand[index]
	if not _can_respond(card, projected_top(), "C" if as_club else String(card.suit)):
		if as_club:
			game.cancel()
			choice_revision += 1
		return "不能响应公共弃牌顶"
	if as_club:
		game.pending = null
		card["usedAs"] = "C"
		game.turn_flags.fangWildUsed = true
	else:
		card.erase("usedAs")
	game.hand.remove_at(index)
	if not game.resolve_coop_card(card):
		game.hand.insert(index, card)
		return "当前不能打出调度牌"
	return ""

func _can_respond(card: Dictionary, top: Dictionary, suit: String) -> bool:
	if top.is_empty():
		return true
	var use_as = top.get("usedAs")
	var top_suit: String = use_as if use_as is String else top.suit
	return card.rank == top.rank or suit == top_suit

func _clear_played_suits(hand: Array) -> void:
	for card in hand:
		card.erase("usedAs")

func _choose_action(slot: int, kind: String) -> String:
	if current_slot != slot or game.modal != null or game.pending == null or game.pending.get("type") != "action":
		return "当前没有等待该席的行动选择"
	var c: Dictionary = game.pending.char
	var legal: Array = game.available_actions(c).filter(func(option): return option.kind == kind and option.ok)
	if legal.is_empty():
		return "该行动当前不可用"
	game.do_action(kind)
	return ""

func _choose_choice(slot: int, value: Variant) -> String:
	if current_slot != slot or (game.pending == null and game.modal == null):
		return "当前没有等待该席的目标选择"
	var kind: String = String(game.modal.type) if game.modal != null else String(game.pending.type)
	if not _choice_is_valid(kind, value):
		return "目标已失效或选择无效"
	if not _apply_player_choice(kind, value):
		return "选择未能应用"
	return ""

func _choice_is_valid(kind: String, value: Variant) -> bool:
	if game.modal != null:
		var modal: Dictionary = game.modal
		match kind:
			"upgrade":
				if not value is String:
					return false
				if value is String and value.begins_with("relic:"):
					return game.upgrade_targets().any(func(target): return target.kind == "relic" and target.key == value.trim_prefix("relic:"))
				return game.upgrade_targets().any(func(target): return target.kind == "char" and target.key == value)
			"recruit", "relic", "pickAll", "thawTransfer": return value is String and modal.get("choices", []).has(value)
			"equip":
				var c = game.char_by_key.get(value)
				return c != null and c.seat == current_slot and c.on_field and not game.is_summon(c) and modal.fronts.has(value) and game.relic_holder(modal.relic).is_empty()
			"retire": return value is String and modal.get("fronts", []).has(value)
		return false
	var p: Dictionary = game.pending
	match kind:
		"attackTarget": return value is int and p.targets.any(func(e): return e.uid == value and game.can_choose_attack_enemy(e))
		"attackMulti":
			if value is String and value == "confirm": return p.targets.any(func(e): return e.uid in p.picked and game.enemies.has(e) and e.hp > 0 and game.can_attack(p.char, e))
			return value is int and p.targets.any(func(e): return e.uid == value and game.enemies.has(e) and e.hp > 0 and game.can_attack(p.char, e))
		"moveTarget", "enginePlace", "yunjiCells", "yunjiStep": return value is Vector2i and p.targets.has(_pos(value))
		"occupyTarget": return value is String and game.can_choose_occupy(p.char.pos, value)
		"tacticPick": return value is String and game.available_tactics(p.char).any(func(ab): return ab.key == value)
		"tacticDir": return value in ["front", "back"]
		"tacticEnemy", "chenKick", "chenA5Attack":
			var targets: Array = p.get("targets", game.enemies)
			return (kind == "chenA5Attack" and value is String and value == "skip") or (value is int and targets.any(func(e): return e.uid == value and game.enemies.has(e) and e.hp > 0))
		"snakekMode": return value in ["damage", "shield"]
		"fangSupport", "assistPick": return value is String and p.targets.any(func(c): return c.key == value and c.on_field and (c.seat == current_slot or (kind == "assistPick" and p.char.def_key == "fengxu")) and not game.is_floating_engine(c))
		"chainPick": return value is int and p.enemies.any(func(e): return e.uid == value and game.enemies.has(e) and e.hp > 0)
		"shieldPick": return value is String and game.char_by_key.has(value) and game.char_by_key[value].seat == game.coop_team and game.char_by_key[value].on_field and (not p.get("a5", false) or value != p.exclude)
		"remoteOccupy": return value is String and p.targets.any(func(t): return t.task.id == value and game.task_available(t.task))
		"chenA5": return value is String and (value == "end" or p.left.has(value))
		"platinumPay": return value is int and p.cards.any(func(c): return c.id == value)
		"cameraDiscard": return value is int and value >= 0 and value < game.hand.size() and game.can_camera_discard(game.hand[value])
		"wildPick": return value is int and value >= 0 and value < game.hand.size()
	return false

func _apply_player_choice(kind: String, value: Variant) -> bool:
	if game.modal != null:
		match kind:
			"upgrade":
				if value.begins_with("relic:"):
					game.assign_upgrade_to_relic(value.trim_prefix("relic:"))
				else:
					game.assign_upgrade(value)
			"thawTransfer": return game.choose_thaw(value)
			"recruit":
				return game.choose_recruit(value)
			"relic":
				game.choose_relic(value)
			"pickAll":
				game.choose_pick_all(value)
			"retire":
				return game.retire_front(value)
			"equip":
				game.choose_equip_target(value)
		return true
	match kind:
		"attackTarget": game.choose_attack_target(value)
		"attackMulti":
			if value is String: game.confirm_multi_attack()
			else: game.choose_attack_target(value)
		"yunjiCells", "yunjiStep": return game.choose_yunji_cell(value.y, value.x)
		"moveTarget": game.choose_move_target(value.y, value.x)
		"enginePlace":
			if not game.choose_engine_cell(value.y, value.x): return false
		"occupyTarget": game.choose_occupy_task(value)
		"tacticPick": game.choose_tactic(value)
		"tacticDir": game.choose_tactic_dir(value)
		"tacticEnemy":
			game.choose_tactic_enemy(value)
		"chenKick":
			game.choose_chen_kick(value)
		"chenA5Attack":
			if value is String: game.skip_chen_a5_attack()
			else: game.choose_chen_a5_attack(value)
		"snakekMode": game.choose_snakek_mode(value)
		"fangSupport": game.choose_fang_support(value)
		"assistPick": game.choose_assist_target(value)
		"chainPick": game.choose_chain_enemy(value)
		"shieldPick": game.choose_shield_char(value)
		"remoteOccupy": _resolve_remote_occupy(game.pending, {"kind":"occupy", "target":value})
		"chenA5":
			if value == "end": game.end_chen_a5()
			else: game.choose_chen_a5_run(value)
		"platinumPay":
			if not game.choose_platinum_payment(value): return false
		"cameraDiscard":
			if not game.pick_camera_discard(value): return false
		"wildPick":
			if not game.pick_wild_card(value): return false
		_: return false
	return true

func _eligible(suit: String) -> Array:
	return game.team_chars().filter(func(c): return c.on_field and game.char_suits(c).has(suit))

func _enemy(uid: int):
	for enemy in game.enemies:
		if enemy.uid == uid and enemy.hp > 0:
			return enemy
	return null

func projected_top() -> Dictionary:

	return game.discard.back() if not game.discard.is_empty() else {}

static func _pos(c: Vector2i) -> Dictionary:
	return {"x": c.x, "y": c.y}

func options(card: Dictionary, actor: String) -> Array:
	var result := [{"kind": "skip", "target": "", "label": "待机"}]
	var c = game.char_by_key.get(actor)
	if c == null or c not in _eligible(card.suit):
		return result
	if game._can_take_action(c, "occupy"):
		for t in game.tasks_in_room(c):
			result.append({"kind":"occupy", "target":t.id, "label":"占领 · " + t.name})
	var old_rank: int = c.last_rank
	c.last_rank = card.rank
	for e in game.enemies:
		if game.can_attack(c,e):
			result.append({"kind":"attack", "target":e.uid, "label":"攻击 · %s #%d (%s)" % [e.def.name,e.uid,game.pos_name(e.pos)]})
	c.last_rank = old_rank
	for dest in game.move_targets(c):
		result.append({"kind":"move", "target":Vector2i(dest.x,dest.y), "label":"移行 · " + game.pos_name(dest)})
	if c.def_key == "wayfarer" and game.available_tactics(c).has(c.def.abilities[0]):
		for r in game.floating_engine_targets(c):
			result.append({"kind":"engine", "target":Vector2i(r.x,r.y), "label":"拍岸 · " + game.pos_name(r)})
	if game._can_take_action(c,"tactic"):
		for ability in game.available_tactics(c):
			if ability.key != "a1" or c.def_key != "wayfarer":
				result.append({"kind":"tactic","target":ability.key,"label":"战术 · " + ability.name})
	return result

func _ai_play(slot: int) -> void:
	var best := _best_ai_plan()
	if best.is_empty():
		_end_play(slot)
		return
	_active_plan.clear()
	_active_step.clear()
	for step in best.steps:
		_active_plan[step.actor] = step
	_accept_card(best.card)

func _best_ai_plan() -> Dictionary:
	var top := projected_top()

	var best := {}
	var best_score := 0
	for card in game.hand:
		if not _can_respond(card, top, card.suit):
			continue
		var steps := []
		var total := 0
		var seen_suits := {}
		var card_tasks := {}
		for c in _eligible(card.suit):
			var picked := {}
			var weight := 0
			for action in options(card, c.key):

				var candidate_weight := _ai_weight(c, action, card_tasks)
				if candidate_weight > weight:
					weight = candidate_weight
					picked = action
			if weight > 0:
				var step := {"actor": c.key, "kind": picked.kind, "target": picked.target}
				if picked.kind == "attack" and ((c.def_key == "platinum" and game.active(c,"a4")) or (c.def_key == "yanyou" and game.active(c,"a2"))):
					var old_rank: int = c.last_rank
					c.last_rank = card.rank
					var targets: Array = game.enemies.filter(func(enemy): return game.can_attack(c,enemy)).map(func(enemy): return enemy.uid)
					c.last_rank = old_rank
					if targets.size() > 1:
						step["targets"] = targets
				steps.append(step)
				total += weight
				if picked.kind == "occupy":
					card_tasks[picked.target] = int(card_tasks.get(picked.target,0)) + 1
		# A bridge card can change the discard top even when no operative can act.
		for next in game.hand:
			if next.id == card.id or (next.rank != card.rank and next.suit != card.suit):
				continue
			if not seen_suits.has(next.suit) and not _eligible(next.suit).is_empty():
				seen_suits[next.suit] = true
				total += 4
		if total > best_score:
			best_score = total
			best = {"card": card.id, "steps": steps}
	return best

func _ai_weight(c: Dictionary, action: Dictionary, projected_tasks: Dictionary = {}) -> int:
	match action.kind:
		"attack":
			var target = _enemy(action.target)
			if target == null:
				return 0
			var hit := maxi(0, game.atk_of(c) + game.str_of(c))
			if not game.longspring.is_empty() and game._anvil_covers(target):
				hit = maxi(0, hit - 1)
			if hit == 0 and not game.longspring.is_empty():
				return 0
			var damage := hit * game.hit_count(c)
			var score := 40 + 10 * mini(damage,8)
			if game.is_boss_target(target.uid):
				score += 25
			if not game.longspring.is_empty():
				if target.spawnTag.ends_with("node_target"):
					score += 25
				if target.def.get("role") == "anvil" and _ai_covers_longspring_goal(target):
					score += 70
			if target.hp + target.shield <= damage:
				score += 60
			if c.def_key == "hibisc" and game.active(c,"a1"):
				score += 18 * mini(2,game.core_max - game.core_hp)
			return score
		"occupy":
			for task in game.tasks_in_room(c):
				if task.id == action.target:
					var progress: int = task.progress + int(projected_tasks.get(task.id,0))
					if progress >= task.need:
						return 0
					var reward: Dictionary = task.get("reward",{})
					var remaining: int = int(task.need) - progress
					var weight := 50
					if task.get("coop_kind") == "contribution":
						weight += 35
					elif task.get("coop_kind") == "module":
						return 0
					if task.get("nodeGoal", false):
						weight += 90
					if reward.get("t","") in ["recruit","relic","upgrade"]:
						weight += 24
					if reward.get("t","") == "recruit":
						weight += 10
					if remaining <= 1:
						weight += 22
					return weight
			return 0
		"move":
			var destination := _pos(action.target)
			for warning in game.enemy_warnings():
				if warning.cells.has(c.pos) and not warning.cells.has(destination):
					return 240
				if warning.cells.has(destination):
					return 0
			var before_enemy: int = Game.UNREACHABLE
			var after_enemy: int = Game.UNREACHABLE
			for e in game.enemies:
				before_enemy = mini(before_enemy, game.distance(c.pos,e.pos))
				after_enemy = mini(after_enemy, game.distance(destination,e.pos))
			var before_task := _ai_task_cost(c.pos)
			var after_task := _ai_task_cost(_pos(action.target))
			var score := 0
			if before_task < Game.UNREACHABLE and after_task < before_task:
				var task_priority := 88 if game.longspring.get("mode") == "node" else 48
				score = task_priority + mini(15,before_task - after_task)
			if before_enemy < Game.UNREACHABLE and after_enemy < before_enemy:
				if game.in_challenge or game.enemies.any(func(enemy): return enemy.get("alerted",true)):
					score = maxi(score,55 + mini(8,before_enemy - after_enemy))
			return score
		"engine":
			var profile := game.floating_engine_profile()
			var hits := 0
			for enemy in game.enemies:
				if game.distance(_pos(action.target),enemy.pos) <= int(profile.range):
					hits += 1
			return hits * 21 * int(profile.damage)
		"tactic": return _ai_tactic_weight(c,String(action.target))
	return 0

func _ai_covers_longspring_goal(anvil: Dictionary) -> bool:
	return game.enemies.any(func(enemy):
		return (enemy.region == anvil.region and game.distance(anvil.pos, enemy.pos) <= 1
			and (game.is_boss_target(enemy.uid) or enemy.spawnTag.ends_with("node_target"))))

func _ai_tactic_weight(c: Dictionary, ability_key: String) -> int:
	var id: String = c.def_key + ":" + ability_key
	match id:
		"greyy:a4": return 58 if game.enemies.size() >= 2 else 24
		"greyy:a5": return 58 if not game.enemies.is_empty() else 0
		"melan:a3": return 82 if game.enemies.any(func(enemy): return game.distance(c.pos,enemy.pos) <= 2) else 0
		"melan:a4": return 78 if game.enemies.any(func(enemy): return enemy.pos.y == c.pos.y and enemy.pos.x != c.pos.x) else 0
		"fang:a3": return 85 if not game.tasks_in_room(c).is_empty() else 0
		"fang:a5": return 92
		"snakek:a4": return 70 if game.hand.size() <= Game.HAND_LIMIT else 35
		"chen:a2": return 55 if game.str_of(c) < 3 else 0
		"kaleido:a3": return 90 if c.pos != null else 0
	return 25

func _ai_task_cost(pos: Dictionary) -> int:
	var best := Game.UNREACHABLE
	for room in game.rooms:
		if room.get("locked",false):
			continue
		for task in room.tasks:
			if game.task_available(task):
				var distance: int = game.distance(pos,{"y":room.y,"x":room.x})
				var reward: Dictionary = task.get("reward",{})
				var priority := 0
				if task.get("nodeGoal", false):
					priority += 30
				match reward.get("t",""):
					"recruit": priority = 18
					"relic", "upgrade": priority = 8
					"prepare", "heal": priority = 4
				if task.get("coop_kind") == "contribution":
					priority = 20
				elif task.get("coop_kind") == "module":
					continue
				var completion_bonus := 2 * int(task.get("progress",0))
				best = mini(best,distance * 10 - priority - completion_bonus)
	return best

func advance() -> void:
	if stage == "longspring_map":
		_advance_longspring_vote()
		return
	if game == null or stage not in ["planning", "enemy", "settlement"]:
		return
	if stage != "settlement" and (game.game_over or game.level_won):
		_finish_game()
		return
	if stage == "enemy":
		game.enemy_step()
		if game.game_over or game.level_won:
			_finish_game()
		elif not _sync_longspring_transition() and game.phase != "enemy":
			_new_planning()
		return
	var slot := current_slot
	if stage == "planning" and _sync_longspring_transition():
		return
	if not _automatic(slot):
		if stage == "planning" and seats[slot].ended:
			_finish_personal_turn()
		return
	# Each branch submits exactly one decision. The resulting choice belongs to
	# the next advance (or to the returning human).
	if _has_reward(slot):
		_ai_reward(slot)
	elif game.modal != null:
		_resolve_modal()
	elif game.pending != null:
		if game.pending.type == "action":
			_resolve_action()
		else:
			_resolve_pending()
	elif seats[slot].ended:
		if game.hand.size() > Game.HAND_LIMIT:
			_discard_for_seat(slot, game.hand[_discard_index()].id, false)
		else:
			_finish_personal_turn()
			return
	elif _idle_play():
		_ai_play(slot)
	else:
		return
	_after_decision()

func _finish_game() -> void:
	# A multi-target action can award ordinary upgrade cards and then kill the
	# final enemy before the recipient ever sees the regular upgrade modal.
	for slot in game.coop_slots:
		game.set_coop_team(slot)
		game._defer_longspring_upgrades_without_target()
		game._queue_coop_upgrades(slot, game.take_longspring_upgrades())
		if not game.pending_upgrades.is_empty():
			game._queue_coop_upgrades(slot, game.pending_upgrades)
			game.pending_upgrades = []
			if game.modal != null and game.modal.type == "upgrade":
				game.modal = null
	stage = "settlement"
	_next_settlement_seat()

func _next_settlement_seat() -> void:
	for slot in game.coop_slots:
		if _has_reward(slot):
			_begin_slot(slot)
			return
	stage = "over"
	current_slot = 0
	remaining_ms = 0
	_presentation_blocked = false
	choice_revision += 1
	game.hand = []

func _discard_index() -> int:
	var least := INF
	var index := game.hand.size() - 1
	for i in game.hand.size():
		var card: Dictionary = game.hand[i]
		var value := 3.0 * _eligible(card.suit).size()
		for other in game.hand:
			if other.id != card.id and (other.rank == card.rank or other.suit == card.suit):
				value += 0.15
		if value <= least:
			least = value
			index = i
	return index

func _ai_upgrade_target() -> String:
	var targets := game.upgrade_targets().filter(func(target): return target.kind == "char")
	if targets.is_empty():
		return ""
	return targets[Game.rnd(targets.size(), game._rules_rng)].key

func _resolve_modal() -> void:
	var box: Dictionary = game.modal
	var choices: Array = box.get("choices",[])
	match box.get("type",""):
		"thawTransfer": game.choose_thaw(choices[0])
		"upgrade":
			var target := _ai_upgrade_target()
			if not target.is_empty():
				game.assign_upgrade(target)
			elif not game.upgrade_targets().is_empty():
				game.assign_upgrade_to_relic(game.upgrade_targets().front().key)
		"recruit", "relic":
			if not choices.is_empty():
				game.choose_recruit(choices[0]) if box.type == "recruit" else game.choose_relic(choices[0])
			else:
				game.cancel_modal()
		"retire":
			var fronts: Array = box.get("fronts",[])
			if not fronts.is_empty():
				game.retire_front(fronts.back())
			else:
				game.cancel_modal()
		"equip":
			var eligible: Array = box.get("fronts",[]).filter(func(key):
				var c = game.char_by_key.get(key)
				return c != null and c.on_field and not game.is_summon(c) and game.relic_holder(box.relic).is_empty())
			if not eligible.is_empty():
				game.choose_equip_target(eligible[0])
			else:
				game.cancel_modal()
		"pickAll":
			if not choices.is_empty():
				game.choose_pick_all(choices[0])
			else:
				game.cancel_modal()
		_: game.cancel_modal()

func _resolve_action() -> void:
	var c: Dictionary = game.pending.char
	var step: Dictionary = _active_plan.get(c.key,{})
	if not _active_plan.has(c.key):
		var card := projected_top()
		var current := {"suit":card.usedAs if card.get("usedAs") != null else card.get("suit", c.def.suit), "rank":c.last_rank}
		var best_weight := 0
		for candidate in options(current, c.key):
			var weight := _ai_weight(c, candidate)
			if weight > best_weight:
				step = candidate
				best_weight = weight
		if step.is_empty():
			_active_step = {}
			game.do_action("skip")
			return
	_active_plan.erase(c.key)
	_active_step = step
	var kind: String = step.kind
	var top := projected_top()
	var card := {"suit":top.usedAs if top.get("usedAs") != null else top.get("suit", c.def.suit), "rank":c.last_rank}
	var legal := options(card,c.key).any(func(action): return action.kind == kind and action.target == step.target)
	if kind == "attack" and legal:
		for uid in step.get("targets",[step.target]):
			var enemy = _enemy(uid)
			if enemy == null or not game.can_attack(c,enemy):
				legal = false
				break
	if not legal:
		game.do_action("skip")
		return
	var action := "tactic" if kind == "engine" else kind
	var available := game.available_actions(c).any(func(option): return option.kind == action and option.ok)
	game.do_action(action if available else "skip")

func _resolve_pending() -> void:
	var p: Dictionary = game.pending
	var step := _active_step
	match p.type:
		"yunjiCells", "yunjiStep": game.choose_yunji_cell(p.targets[0].y, p.targets[0].x)
		"attackTarget":
			var target = _plan_attack_target(p.targets,step)
			if target == null:
				game.cancel()
				return
			game.choose_attack_target(target.uid)
		"attackMulti":
			var requested: Array = step.get("targets", [step.get("target", -1)])
			for enemy in p.targets:
				if enemy.uid not in p.picked and (step.is_empty() or enemy.uid in requested) and game.can_attack(p.char, enemy):
					game.choose_attack_target(enemy.uid)
					return
			if p.picked.is_empty():
				game.cancel()
			else:
				game.confirm_multi_attack()
		"coopTeleport":
			if not p.targets.is_empty():
				game.choose_coop_teleport(p.targets[0].y, p.targets[0].x)
			else:
				game.cancel()
		"snakekMode": game.choose_snakek_mode("damage")
		"moveTarget":
			var target = step.get("target")
			if step.get("kind") == "move" and p.targets.has(_pos(target)):
				var dest: Vector2i = target
				game.choose_move_target(dest.y,dest.x)
			elif (step.is_empty() or p.get("after") == "forced_basic") and not p.targets.is_empty():
				game.choose_move_target(p.targets[0].y,p.targets[0].x)
			else:
				game.cancel()
				return
		"occupyTarget":
			var task_id: String = String(step.get("target",""))
			var legal: Array = p.tasks.filter(func(task): return game.can_choose_occupy(p.char.pos, task.id))
			var match_index := legal.find_custom(func(t): return t.id == task_id)
			if match_index >= 0:
				game.choose_occupy_task(legal[match_index].id)
			elif not legal.is_empty():
				var contributor := legal.find_custom(func(t): return t.get("coop_kind") == "contribution")
				game.choose_occupy_task(legal[maxi(0, contributor)].id)
			else:
				game.cancel()
				return
		"enginePlace":
			var target = step.get("target")
			if step.is_empty() and not p.targets.is_empty():
				game.choose_engine_cell(p.targets[0].y, p.targets[0].x)
			elif step.get("kind") == "engine" and p.targets.has(_pos(target)):
				var dest: Vector2i = target
				if not game.choose_engine_cell(dest.y,dest.x):
					game.cancel()
					return
			else:
				game.cancel()
				return
		"tacticPick":
			var tactic: String = "a1" if step.get("kind") == "engine" else (step.target if step.get("kind") == "tactic" else "")
			if step.is_empty() and not p.tactics.is_empty():
				tactic = p.tactics[0].key
			if not p.tactics.any(func(ability): return ability.key == tactic):
				game.cancel()
				return
			game.choose_tactic(tactic)
		"tacticDir": game.choose_tactic_dir("front")
		"tacticEnemy", "chenKick", "chenA5Attack":
			var enemies: Array = p.get("targets",game.enemies)
			var target = enemies.front() if not enemies.is_empty() else null
			if target == null:
				game.cancel()
				return
			if p.type == "tacticEnemy": game.choose_tactic_enemy(target.uid)
			elif p.type == "chenKick": game.choose_chen_kick(target.uid)
			else: game.choose_chen_a5_attack(target.uid)
		"chainPick":
			var targets: Array = p.enemies.filter(func(enemy): return game.enemies.has(enemy) and enemy.hp > 0)
			targets.sort_custom(func(a,b): return a.uid < b.uid)
			if not targets.is_empty(): game.choose_chain_enemy(targets[0].uid)
			else: game.skip_choice()
		"shieldPick":
			var allies: Array = game.front_chars().filter(func(ally): return not p.get("a5",false) or ally.key != p.get("exclude",""))
			if not allies.is_empty(): game.choose_shield_char(allies[0].key)
			else: game.skip_choice()
		"remoteOccupy": _resolve_remote_occupy(p,step)
		"fangSupport":
			var allies: Array = p.targets.filter(func(ally): return ally.on_field and not game.is_floating_engine(ally))
			if not allies.is_empty(): game.choose_fang_support(allies[0].key)
			else: game.cancel()
		"assistPick":
			if not p.targets.is_empty(): game.choose_assist_target(p.targets[0].key)
			else: game.cancel()
		"platinumPay":
			var cards: Array = p.get("cards",[])
			if cards.is_empty() or not game.choose_platinum_payment(cards[0].id): game.cancel()
		"cameraDiscard":
			var index := game.hand.find_custom(func(card): return game.can_camera_discard(card))
			if index >= 0:
				if not game.pick_camera_discard(index): game.cancel()
			else: game.cancel()
		"wildPick":
			var index := game.hand.find_custom(func(card): return _can_respond(card, projected_top(), "C"))
			if index >= 0 and not seats[current_slot].ended:
				_accept_card(game.hand[index].id, true)
			else:
				game.cancel()
		"chenA5": game.end_chen_a5()
		_:
			if p.has("char"):
				game.cancel()
			else:
				game.pending = null
				game.emit_changed()
			return
	return

func recover_blocked() -> bool:
	# Protocol compatibility for a legacy host command; no queue to recover.
	return false

func _plan_attack_target(targets: Array, step: Dictionary):
	if step.get("kind") == "attack":
		var uid: int = int(step.get("target",-1))
		for enemy in targets:
			if int(enemy.uid) == uid and game.can_choose_attack_enemy(enemy):
				return enemy
	var ordered: Array = targets.duplicate()
	ordered.sort_custom(func(a,b): return a.uid < b.uid)
	for enemy in ordered:
		if game.can_choose_attack_enemy(enemy):
			return enemy
	return null

func _resolve_remote_occupy(pending: Dictionary, step: Dictionary) -> void:
	var targets: Array = pending.targets.filter(func(target): return game.task_available(target.task))
	if targets.is_empty():
		game.skip_choice()
		return
	var selected: Dictionary = targets[0]
	if step.get("kind") == "occupy":
		for candidate in targets:
			if candidate.task.id == step.get("target"):
				selected = candidate
				break
	game.choose_remote_occupy(selected.pos,selected.task.id)

func view(viewer_slot := 1) -> Dictionary:
	var private_hand: Array = hands.get(viewer_slot, [])
	var mine: Dictionary = seats.get(viewer_slot, {})
	var ended := bool(mine.get("ended", false))
	var own_turn := current_slot > 0 and current_slot == viewer_slot
	var controls_choice := own_turn and stage == "planning" and not _has_reward(viewer_slot)
	var reward_open := own_turn and _has_reward(viewer_slot)
	var result := {"stage":stage, "seats":seats.duplicate(true), "capacity":capacity,
		"current_slot":current_slot, "turn_id":turn_id, "remaining_ms":remaining_ms, "auto_id":mine.get("auto_id", 0),
		"timer_running":_timer_running() or stage == "longspring_map", "can_stop_auto":mine.get("online", false) and mine.get("takeover", false),
		"round_draws":round_draws.duplicate(true), "blocked_reason":blocked_reason,
		"roster":_rosters.get(viewer_slot, []).duplicate(), "your_slot":viewer_slot,
		"choice_revision":choice_revision, "your_turn_ended":ended}

	if game == null:
		return result
	result.merge({"level":game.level_id,"level_name":game.battlefield_name(),"difficulty":game.difficulty,
		"round":game.round,"core_hp":game.core_hp,"core_max":game.core_max,"board":game.presentation_board,
		"hand":private_hand.duplicate(true),"top":game.discard.back().duplicate(true) if not game.discard.is_empty() else {},
		"projected":projected_top().duplicate(true),"active_slot":current_slot if controls_choice else 0,
		"setup":_candidates.get(viewer_slot, []).duplicate(true) if stage == "setup" and not _picks.has(viewer_slot) else [],
		"won":game.level_won,"lmd":game.run_lmd,"orundum":game.run_orundum,
		"logs":game.logs.slice(-18).map(func(l): return l.text), "scaled_seats":scaled_seats,
		"enemy_round_id":_enemy_round_id})
	result["battle"] = BattleView.capture(game, private_hand, projected_top(), controls_choice, ended, viewer_slot)
	if stage == "longspring_map":
		result["longspring_vote"] = {"submitted": _longspring_votes.keys(), "total": scaled_seats,
			"mine": _longspring_votes.get(viewer_slot, -1), "may_vote": mine.get("online", false) and not _automatic(viewer_slot)}
	result.battle["upgrade_allocators"] = [current_slot] if current_slot > 0 and (_has_reward(current_slot) or (stage == "planning" and game.modal != null and game.modal.type == "upgrade")) else []
	result.battle["may_stuck_pass"] = own_turn and _idle_play() and not ended
	if reward_open:
		result.battle.phase = "dispatch"
		result.battle.pending = null
		result.battle.modal = _reward_modals.get(viewer_slot, {"type":"upgrade"}).duplicate(true)
		result.battle.pending_upgrades = game.coop_rewards.get(viewer_slot, []).duplicate(true)
	elif not controls_choice:
		# Capture also supports older clients that opened contributed rewards eagerly.
		result.battle.modal = null
		result.battle.pending_upgrades = []

	var teammate_actor := ""
	var teammate_name := ""
	if stage == "planning" and current_slot > 0 and not own_turn:
		var actor = game.pending.get("char") if game.pending != null else null
		if actor == null:
			actor = game.char_by_key.get(_active_actor_key)
		if actor is Dictionary and actor.get("on_field", false) and actor.get("pos") != null:
			teammate_actor = String(actor.key)
			teammate_name = String(seats[current_slot].name)
	result.battle["teammate_actor"] = teammate_actor
	result.battle["teammate_name"] = teammate_name
	if ended and own_turn and _idle_play() and private_hand.size() > Game.HAND_LIMIT:
		result.battle.phase = "discard"

	return result
