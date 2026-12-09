extends SceneTree

const Rules := preload("res://Scripts/Longspring.gd")
const Session := preload("res://Scripts/CoopSession.gd")
const ROSTER := ["melan", "fang", "kroos", "hibisc", "rope", "greyy", "platinum", "wayfarer"]

var checks := 0
var failures := 0
var serial := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)
	return ok

func _task_room(game: Game, region := 0) -> Dictionary:
	for room in game.rooms:
		if room.region == region and room.tasks.any(func(t): return t.get("nodeGoal", false)):
			return room
	return {}

func _solo(seed_value := 544) -> Game:
	seed(7091)
	var game := Game.new()
	game.set_level(Rules.ID, seed_value)
	game.set_roster(ROSTER)
	var picks := [game.setup_choices[0].key]
	for c in game.setup_choices.slice(1):
		if c.def.suit != game.setup_choices[0].def.suit:
			picks.append(c.key)
			break
	game.begin_setup(picks)
	return game

func _card_for(game: Game, preferred_suits: Array) -> int:
	for index in game.hand.size():
		if game.can_play(game.hand[index]) and preferred_suits.has(game.hand[index].suit):
			return index
	return -1

func _play_to_recruit(game: Game, preferred: Dictionary = {}) -> void:
	var room := _task_room(game)
	var target := {"x": room.x, "y": room.y}
	var task: Dictionary = room.tasks[0]
	for _step in 300:
		if game.longspring.mode != "node":
			return
		if game.pending != null:
			var p: Dictionary = game.pending
			match p.type:
				"action":
					if p.char.pos == target:
						game.do_action("occupy")
					elif game.move_targets(p.char).any(func(pos): return game.distance(pos, target) < game.distance(p.char.pos, target)):
						game.do_action("move")
					else:
						game.do_action("skip")
				"moveTarget":
					var move: Dictionary = p.targets.filter(func(pos): return game.distance(pos, target) < game.distance(p.char.pos, target))[0]
					game.choose_move_target(move.y, move.x)
				"occupyTarget": game.choose_occupy_task(task.id)
				"fangSupport": game.choose_fang_support(p.targets[0].key)
				_: game.cancel()
		elif game.phase == "play":
			var index := _card_for(game, game.char_suits(preferred)) if not preferred.is_empty() else -1
			if index < 0:
				index = _card_for(game, Game.SUITS)
			if index >= 0:
				game.play_card(index)
			elif game.hand.is_empty() or not game.stuck_pass(0):
				game.end_play_phase()
		elif game.phase == "enemy":
			game.enemy_step()
		elif game.phase == "discard":
			game.discard_card(0)
		else:
			return
		game.settle_longspring()

func _discover(game: Game, count: int) -> Array:
	var found := []
	while found.size() < count and game.longspring.balance > 0:
		if not game.resolve_longspring_option(0):
			break
		var node: Dictionary = game.longspring.nodes.values().back()
		if node.template == "recruit":
			found.append(node.id)
	return found

func _solo_run() -> void:
	var game := _solo()
	var recruits := _discover(game, 3)
	if not _check(recruits == [2, 7, 8], "fixed seed discovers three separate recruit nodes"):
		return
	var first: Dictionary = {}
	var first_dispatched := 0
	for id in recruits:
		var sand_before: int = game.longspring.balance
		_check(game.resolve_longspring_option(id), "enter discovered recruit node #%d" % id)
		_play_to_recruit(game, first)
		if not _check(game.longspring.mode == "reward", "played cards complete recruit occupation"):
			return
		if game.modal != null and game.modal.type == "relic":
			game.choose_relic(game.modal.choices[0])
		if game.modal != null and game.modal.type == "equip":
			game.choose_equip_target(game.modal.fronts[0])
		game.settle_longspring()
		if not _check(game.modal != null and game.modal.type == "recruit" and game.modal.choices.size() == 2, "offer two reserve characters"):
			return
		var keys: Array = game.modal.choices.duplicate()
		_check(keys.all(func(key): return ROSTER.has(key) and not game.char_by_key[key].on_field), "candidates come from legal carried reserve")
		game.cancel_modal()
		_check(game.modal != null and not game.longspring.nodes[id].done and not game.play_card(0), "reward blocks cancellation, ordinary play and premature cleanup")
		_check(not game.choose_recruit("fengxu"), "solo cannot substitute a co-op-only character")
		_check(game.choose_recruit(keys[0]), "pick a recruit by its offered instance key")
		var recruit: Dictionary = game.char_by_key[keys[0]]
		if id == recruits.back():
			if not _check(game.modal != null and game.modal.type == "retire", "third reward opens ordinary retirement at the frontline limit"):
				return
			var leaving: String = game.modal.fronts.filter(func(key): return key != first.key)[0]
			_check(not game.retire_front(recruit.key), "cannot retire the prospective recruit")
			_check(game.retire_front(leaving) and not game.char_by_key[leaving].on_field, "valid retirement swaps the full frontline")
			print("RECRUIT swap retired=", leaving, " recruited=", recruit.key)
		_check(recruit.on_field and game.pos_name(recruit.pos) == game.pos_name(game.recruit_room()), "recruit arrives in the deployment room")
		game.settle_longspring()
		_check(game.longspring.nodes[id].done and game.longspring.mode == "map", "each recruit instance completes once")
		print("RECRUIT solo seed=", game.longspring.seed, " #", id, " sand=", sand_before, "->", game.longspring.balance, " offered=", keys, " choice=", recruit.key)
		if first.is_empty():
			first = recruit
			first_dispatched = int(first.dispatched)
	_check(int(first.dispatched) > first_dispatched, "first recruit dispatches normally in the next encounter")
	_check(game.frontline_roles().size() == game.frontline_limit(), "retirement preserves the frontline limit")

func _reserve_rules() -> void:
	var game := _solo(4)
	game.roster = game.frontline_roles().map(func(c): return c.def_key)
	game.longspring.first_ordinary = true
	game.resolve_longspring_option(0)
	game.resolve_longspring_option(1)
	_play_to_recruit(game)
	_check(game.modal == null and game.longspring.mode == "map" and game.longspring.nodes[1].get("recruit_skipped", []) == [0],
		"empty reserve creates a visible receipt and clears the actual node")
	for key in ["r3", "r15"]:
		var relic := game.make_relic(game._relic_def(key))
		relic.upgrade = game.craft_cards(relic.cd)
		game.relics.append(relic)
		game.refresh_relic(relic)
	game.open_longspring_recruitment()
	if _check(game.modal != null and game.modal.choices.size() == 1, "active r3 adds a mode-legal option outside the carried roster"):
		var key: String = game.modal.choices[0]
		_check(not game.roster.has(key) and key != "fengxu" and game.choose_recruit(key), "solo r3 recruit is legal even with empty carried reserve")
	_check(game.frontline_limit() == 5, "active r15 still increases frontline limit")

func _restore_held_card() -> void:
	var game := _solo(4)
	game.longspring.first_ordinary = true
	game.resolve_longspring_option(0)
	game.resolve_longspring_option(1)
	# Reproduce settlement with a completed objective and no assignment target.
	for c in game.frontline_roles():
		c.on_field = false
	game.true_damage_enemy(game.enemies[0], 100)
	var held: Array = game._longspring_upgrades.get(0, [])
	if not _check(held.size() == 1 and game.take_longspring_upgrades().is_empty(), "a real defeat grants one card and holds it without a legal zone"):
		return
	var card_id: int = held[0].card.id
	game._mark_longspring_goal(0)
	game.settle_longspring()
	if not _check(game.modal != null and game.modal.type == "recruit", "pending card without a legal zone does not prevent recruitment"):
		return
	var candidate: String = game.modal.choices[0]
	game.choose_recruit(candidate)
	game._update_longspring_solo_rewards()
	if not _check(game.modal != null and game.modal.type == "upgrade" and game.pending_upgrades[0].card.id == card_id,
		"new recruit restores held card before node cleanup"):
		return
	game.assign_upgrade(candidate)
	game.settle_longspring()
	_check(game.longspring.mode == "map" and game.char_by_key[candidate].upgrade.any(func(card): return card.id == card_id),
		"same physical upgrade card remains assigned after leaving")

func _message(session: Session, op: String, fields: Dictionary) -> Dictionary:
	serial += 1
	var msg := {"op": op, "action_id": str(serial), "round_id": session.game.round,
		"turn_id": session.turn_id, "choice_revision": session.choice_revision}
	msg.merge(fields, true)
	return msg

func _submit(session: Session, method: String, args: Dictionary) -> bool:
	return _check(session.handle(session.current_slot, _message(session, "battle_input", {"method":method,"args":args})).is_empty(), method + " accepted")

func _coop_run() -> void:
	var session := Session.new()
	for slot in [1, 2]:
		session.add_seat(slot, "招募测试%d" % slot)
		session.set_roster(slot, ROSTER)
	if not _check(session.start(Rules.ID, "easy", 4), "start two-seat Longspring game"):
		return
	var game := session.game
	for slot in [1, 2]:
		var offer: Array = session.view(slot).setup
		session.deploy(slot, offer.slice(0, 2).map(func(c): return c.key))
	for option in [0, 1]:
		var vote := _message(session, "longspring_vote", {"option":option,"decision":game.longspring.decision})
		for slot in [1, 2]:
			_check(session.handle(slot, vote).is_empty(), "seat %d votes for option %d" % [slot, option])
	if not _check(game.longspring.mode == "node" and game.longspring.nodes[1].template == "recruit", "seed 4 enters recruit from first exploration"):
		return
	var now := 0
	var saw_one_goal := false
	for _step in 500:
		if game.longspring.mode != "node":
			break
		if game.longspring.nodes[1].get("goals", {}).size() == 1:
			saw_one_goal = true
		session.tick_offline(now)
		session.advance()
		now += Session.TURN_MS + 1
	_check(saw_one_goal, "one completed seat does not clear the recruit node")
	if not _check(game.longspring.mode == "reward", "both timed-out seats complete real moves and occupations"):
		return
	for slot in [1, 2]:
		var stop := _message(session, "stop_auto", {"auto_id":session.seats[slot].auto_id})
		_check(session.handle(slot, stop).is_empty(), "seat %d resumes manual play for reward" % slot)
	if game.modal != null and game.modal.type == "relic":
		_submit(session, "choose_relic", {"relic_key":game.modal.choices[0]})
	if game.modal != null and game.modal.type == "equip":
		_submit(session, "choose_equip_target", {"char_key":game.modal.fronts[0]})
	for slot in [1, 2]:
		var offer = session.view(slot).battle.modal
		if not _check(session.current_slot == slot and offer != null and offer.type == "recruit", "seat %d receives its recruitment" % slot):
			return
		var other := 3 - int(slot)
		_check(session.view(other).battle.modal == null and offer.choices.all(func(key): return key.begins_with("%d/" % slot)),
			"only the recipient sees seat-specific candidates")
		var msg := _message(session, "battle_input", {"method":"choose_recruit", "args":{"char_key":offer.choices[0]}})
		_check(not session.handle(other, msg).is_empty(), "other seat cannot claim a valid offer")
		var outside := game.team_chars(slot).filter(func(c): return not c.on_field and ROSTER.has(c.def_key) and not offer.choices.has(c.key))
		if _check(not outside.is_empty(), "fixture has a legal reserve outside the offer"):
			var invalid := _message(session, "battle_input", {"method":"choose_recruit", "args":{"char_key":outside[0].key}})
			_check(not session.handle(slot, invalid).is_empty(), "recipient cannot substitute an unoffered reserve")
		var cancel := _message(session, "battle_input", {"method":"cancel_modal", "args":{}})
		_check(not session.handle(slot, cancel).is_empty() and not game.longspring.nodes[1].done,
			"declining a mandatory reward cannot clear the node")
		if slot == 2:
			var offline_at := now - Session.TURN_MS
			session.offline(slot, offline_at)
			_check(session.reconnect(slot, offline_at + 1) and session.view(slot).battle.modal == offer, "reconnected seat recovers its exact private offer")
			# Exercise the zero-sand transition after the last seat takes its reward.
			game.longspring.balance = 0
		var result := session.handle(slot, msg)
		_check(result.is_empty(), "authoritative recruitment submission " + result)
		_check(session.handle(slot, msg).is_empty() and game.team_chars(slot).filter(func(c): return c.on_field).size() == 3,
			"duplicate request does not recruit again")
		_check(game.char_by_key[offer.choices[0]].pos == game.coop_spawn(slot), "recruit deploys in its own region")
		print("RECRUIT coop seat=", slot, " offered=", offer.choices, " choice=", offer.choices[0])
	_check(game.longspring.nodes[1].done and game.longspring.mode == "boss" and game.in_challenge,
		"last reward completes once and zero sand carries both recruits to the boss")

func _run() -> void:
	_solo_run()
	_reserve_rules()
	_restore_held_card()
	_coop_run()
	print("Longspring recruit: ", checks, " checks, ", failures, " failed")
	quit(1 if failures else 0)
