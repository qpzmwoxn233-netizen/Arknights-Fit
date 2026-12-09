extends SceneTree

const Rules := preload("res://Scripts/Longspring.gd")
const Session := preload("res://Scripts/CoopSession.gd")
const BattleView := preload("res://Scripts/CoopBattleView.gd")

var failures := 0
var checks := 0
var serial := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func _solo(seed_value := 18) -> Game:
	var game := Game.new()
	game.set_level(Rules.ID, seed_value)
	game.begin_setup(game.setup_choices.slice(0, 2).map(func(c): return c.key))
	return game

func _coop(count: int, seed_value := 18) -> Session:
	var session := Session.new()
	for seat in range(1, count + 1):
		session.add_seat(seat, "席位%d" % seat)
		session.set_roster(seat, Session.Rules.DEFAULT_ROSTER)
	session.start(Rules.ID, "easy", seed_value)
	for seat in session.seats:
		var choices: Array = session.view(seat).setup
		session.deploy(seat, choices.slice(0, 2).map(func(c): return c.key))
	return session

func _vote(game: Game, option: int) -> Dictionary:
	serial += 1
	return {"op": "longspring_vote", "option": option, "round_id": game.round,
		"decision": game.longspring.decision, "action_id": str(serial)}

func _input(session: Session, method: String, args := {}) -> String:
	serial += 1
	return session.handle(session.current_slot, {"op": "battle_input", "method": method, "args": args,
		"round_id": session.game.round, "turn_id": session.turn_id,
		"choice_revision": session.choice_revision, "action_id": str(serial)})

func _id_of(game: Game, template: String) -> int:
	for node in game.longspring.nodes.values():
		if node.template == template and not node.done:
			return int(node.id)
	return 0

func _target(game: Game, region := 0) -> Dictionary:
	return game.enemies.filter(func(e): return e.region == region and e.spawnTag.ends_with("node_target"))[0]

func _task_room(game: Game, region := 0) -> Dictionary:
	return game.rooms.filter(func(r): return r.region == region and r.tasks.any(func(t): return t.get("nodeGoal", false)))[0]

func _occupy(game: Game, actor: Dictionary, region := 0) -> void:
	var r := _task_room(game, region)
	var task: Dictionary = r.tasks.filter(func(t): return t.get("nodeGoal", false))[0]
	actor.pos = {"x": r.x, "y": r.y}
	game.occupy_task(actor, task.id)

func _finish_reward(game: Game) -> void:
	for step in 8:
		if game.play_mode == "solo":
			game._update_longspring_solo_rewards()
		game.settle_longspring()
		if game.modal == null:
			return
		match game.modal.type:
			"relic": game.choose_relic("r4" if game.modal.choices.has("r4") else game.modal.choices[0])
			"equip":
				var free: Array = game.modal.fronts.filter(func(key): return game.char_by_key[key].equip == null)
				game.choose_equip_target(game.modal.fronts[0] if free.is_empty() else free[0])
			"upgrade": game.auto_assign_upgrades()
			_: return

func _weighted_discoveries() -> void:
	var hits := {}
	var initial := Rules.initial_weights()
	var after_one := initial.duplicate()
	Rules.reduce_weight(after_one, "recruit")
	var observed_after := 0
	for seed_value in 4000:
		var replay := RandomNumberGenerator.new()
		replay.seed = seed_value
		var first := Rules.roll_template(initial, replay)
		replay.seed = seed_value
		if Rules.roll_template(after_one, replay) == "recruit":
			observed_after += 1
		hits[first] = 1 + hits.get(first, 0)
	print("Weighted first discovery across 4000 seeds ", hits, " previously found recruit=", observed_after)
	_check(int(hits.get("recruit", 0)) in range(140, 265), "recruit starts near a 5% chance")
	_check(observed_after > 0 and observed_after < int(hits.get("recruit", 0)) * 0.8,
		"after a success recruit gets a lower positive chance")
	for template: String in Rules.TEMPLATES:
		if template != "recruit":
			_check(initial[template] == after_one[template], "only a hit changes weight")
	_check(initial["recruit"] == 5 and after_one["recruit"] == 3, "integer 65 percent retention")
	for i in 30:
		Rules.reduce_weight(after_one, "recruit")
	_check(after_one.recruit == 1, "many repeats stop at the positive floor")

func _pool_and_solo() -> void:
	var game := _solo()
	var replay := _solo()
	_check(game.phase == "map" and game.round == 0 and game.longspring.balance == Rules.LEVEL.startingSand, "opening map via setup")
	_check(not game.resolve_longspring_option(999) and game.longspring.balance == Rules.LEVEL.startingSand, "invalid entry costs nothing")
	for i in 8:
		_check(game.resolve_longspring_option(0), "continuous explore")
		_check(replay.resolve_longspring_option(0), "fixed seed replay")
	var nodes: Array = game.longspring.nodes.values()
	_check(nodes.map(func(n): return n.template) == ["gate", "cache", "cache", "market", "gate", "well", "cache", "market"],
		"weighted exploration allows repeats and absence of a node type")
	_check(game.longspring.nodes == replay.longspring.nodes and game.longspring.weights == replay.longspring.weights,
		"seed replays all stored encounters and weights")
	_check(nodes[1].id != nodes[2].id and not is_same(nodes[1].reward, nodes[2].reward),
		"consecutive caches have independent instances and frozen rewards")
	var discovered: Dictionary = nodes[1].duplicate(true)
	var weights: Dictionary = game.longspring.weights.duplicate()
	var first := _id_of(game, "cache")
	_check(game.resolve_longspring_option(first), "enter an earlier discovery")
	_check(game.longspring.balance == Rules.LEVEL.startingSand - 8 and game.hand.size() == Game.ROUND_DRAW, "entry is free and deals normal cards")
	_check(game.longspring.nodes[first] == discovered and game.longspring.weights == weights, "entry retains revealed encounter and weights")
	_check(game.longspring.pressure_stage == 0 and nodes.all(func(n): return n.reveal_tier == 0)
		and game.enemies[0].def.upgrade == int(GameData.DATA.ENEMIES[game.enemies[0].key].upgrade),
		"eight exploration deductions do not strengthen formations or enemy stats")
	_occupy(game, game.frontline_roles()[0])
	_finish_reward(game)
	_check(game.phase == "map" and game.longspring.nodes[first].done and game.longspring.nodes.size() == 8, "complete only the chosen discovery")
	_check(game.longspring.first_relic.nodes == 1 and game.longspring.first_relic.sand_spent == 8, "first equipped relic measurement")
	_check(not game.resolve_longspring_option(first), "reject repeat entry and reward")
	var second := _id_of(game, "cache")
	_check(second != first and game.resolve_longspring_option(second), "same template gets an independent instance")
	_occupy(game, game.frontline_roles()[0])
	_finish_reward(game)
	_check(game.relics.size() == 2 and game.longspring.nodes[second].done, "second instance awards its own reward")
	while game.longspring.balance > 0:
		game.resolve_longspring_option(0)
	var last_id: int = game.longspring.nodes.size()
	_check(game.phase == "map" and game.longspring.nodes.has(last_id) and not game.resolve_longspring_option(0), "last exploration still reveals a node at zero sand")
	_check(game.resolve_longspring_option(_id_of(game, "market")), "enter any discovery at zero")
	game.true_damage_enemy(_target(game), 100)
	_finish_reward(game)
	_check(game.in_challenge and game.arena_name == "枯泉闸" and game.longspring.mode == "boss", "final arena starts immediately after node award")
	var boss: Dictionary = game.enemies[0]
	var end_count := [0]
	game.run_ended.connect(func(_earned, _won): end_count[0] += 1)
	game.true_damage_enemy(boss, 100)
	game.kill_enemy(boss)
	_finish_reward(game)
	_check(game.level_won and game.phase == "over" and end_count[0] == 1, "boss victory and one settlement")

func _round_boundary() -> void:
	var game := _solo()
	for i in 4:
		game.resolve_longspring_option(0)
	game.longspring.balance = 1
	game.resolve_longspring_option(_id_of(game, "market"))
	var target := _target(game)
	var original_upgrade: int = target.def.upgrade
	while game.round < 3:
		game.end_play_phase()
		while game.phase == "discard":
			game.discard_card(0)
		while game.phase == "enemy":
			game.enemy_step()
	_check(game.longspring.balance == -1 and game.longspring.mode == "node", "each full round charges once and exhaustion leaves the node active")
	_check(game.longspring.pressure_stage == 0 and target.def.upgrade == original_upgrade,
		"normal and negative sand deductions do not rescale surviving enemies")
	# Poison resolves after all enemy actions, so it completes the goal in the same step that charges the round.
	target.poison = target.hp
	game.end_play_phase()
	while game.phase == "discard":
		game.discard_card(0)
	while game.phase == "enemy":
		game.enemy_step()
	_check(game.longspring.balance == -2 and game.longspring_goal_slot == 0 and game.longspring.mode == "node", "round charge precedes poison kill transition")
	game._update_longspring_solo_rewards()
	if game.modal != null and game.modal.type == "upgrade":
		game.auto_assign_upgrades()
	game.settle_longspring()
	var log_text: Array = game.logs.map(func(l): return l.text)
	_check(game.longspring.mode == "reward" and game.modal.type == "relic" and log_text.any(func(line): return line.begins_with("【时之砂】")), "first ordinary node opens guaranteed choice after round deduction")
	_finish_reward(game)
	var boss: Dictionary = game.enemies[0]
	_check(game.longspring.pressure_stage == 0 and boss.maxHp == 25 and boss.def.upgrade == 2,
		"sand exhaustion alone leaves the boss at opening stats")
	_check(game.is_boss_target(int(boss.uid)) and game.build_enemy_plan(boss)[0].t == "approach", "boss starts with pursuit")
	game.true_damage_enemy(boss, int(boss.hp / 2) + 1)
	_check(game.enemies.any(func(e): return e.key == "PS4"), "boss calls defensive air support")
	var victim: Dictionary = game.frontline_roles()[0]
	game.core_hp = 1
	game.damage_char(victim, 10, boss)
	_check(game.game_over and not game.level_won and game.phase == "over", "core failure follows standard settlement")

func _weighted_and_scaling() -> void:
	var minority := 0
	var majority := 0
	for seed_value in 300:
		var session := _coop(3, seed_value)
		var game := session.game
		var unanimous := _vote(game, 0)
		for seat in [1, 2, 3]:
			_check(session.handle(seat, unanimous) == "", "unanimous vote from seat %d" % seat)
		_check(game.longspring.balance == Rules.LEVEL.startingSand - 1 and game.longspring.decision == 1, "one deduction for unanimous vote")
		var weights: Dictionary = game.longspring.weights.duplicate()
		var rng_state := game._longspring_rng.state
		_check(session.handle(3, unanimous) == "" and game.longspring.balance == Rules.LEVEL.startingSand - 1
			and game.longspring.weights == weights and game._longspring_rng.state == rng_state,
			"retry of last vote preserves deduction, weights and map RNG")
		var explore := _vote(game, 0)
		var enter := _vote(game, 1)
		_check(session.handle(1, explore) == "" and session.handle(2, explore) == "", "two different seats can select the same opinion")
		_check(session.handle(3, enter) == "", "minority submits a complete option")
		if game.longspring.last.option == 0:
			majority += 1
			_check(game.longspring.last.seat in [1, 2] and game.longspring.balance == Rules.LEVEL.startingSand - 2, "selected majority seat explores")
		else:
			minority += 1
			var template: Dictionary = game.longspring.nodes[1]
			var solo_enemies := 0
			for room in template.rooms:
				solo_enemies += room.get("spawns", []).size()
			_check(game.longspring.last.seat == 3 and game.rooms.size() == 3 * template.rooms.size()
				and game.enemies.size() == 3 * solo_enemies and game.longspring.balance == Rules.LEVEL.startingSand - 1, "selected minority seat enters a 3x board and 3x enemies")
	print("Split vote 2:1 across 300 seeds: explore=", majority, " enter=", minority)
	_check(majority > 165 and majority < 235, "weighted by seats rather than unique choices")

func _coop_round_and_transition() -> void:
	var session := _coop(3)
	var game := session.game
	for i in 4:
		var explore := _vote(game, 0)
		for seat in [1, 2, 3]:
			session.handle(seat, explore)
	var id := _id_of(game, "cache")
	var enter := _vote(game, id)
	for seat in [1, 2, 3]:
		session.handle(seat, enter)
	_check(game.rooms.size() == game.longspring.nodes[id].rooms.size() * 3 and game.enemies.size() == 3 and game.longspring.balance == Rules.LEVEL.startingSand - 4, "cache copies all rooms and enemies")
	for slot in [1, 2, 3]:
		_check(_input(session, "end_play_phase") == "", "seat %d ends turn" % slot)
	while session.stage == "enemy":
		session.advance()
	_check(game.longspring.balance == Rules.LEVEL.startingSand - 5 and session.enemy_rounds == 1, "one shared round charge")
	_input(session, "end_play_phase")
	_check(session.current_slot == 2, "seat beyond host gets a turn to finish")
	_occupy(game, game.frontline_roles()[0], 1)
	session.advance()
	_check(game.longspring.mode == "node" and game.longspring.nodes[id].goals == {2: true} and game.modal == null, "first finisher stays in the node")
	session.offline(3, 100)
	_check(session.reconnect(3, 101) and session.view(3).battle.longspring.nodes[id].goals == {2: true}, "reconnect restores waiting progress")
	game.set_coop_team(3)
	_occupy(game, game.frontline_roles()[0], 2)
	_occupy(game, game.frontline_roles()[0], 0)
	game.set_coop_team(2)
	session.advance()
	_check(game.longspring.nodes[id].recipient == 2 and session.current_slot == 2 and game.modal.type == "relic", "all goals award the original recipient exclusively")
	_check(game.longspring.nodes[id].goals == {2: true, 3: true, 1: true} and not game.longspring.nodes[id].done, "cross-region occupation counts for the region and waits for its rewards")
	_check(session.view(1).battle.modal == null and session.view(3).battle.modal == null, "other seats receive no relic modal")
	_check(_input(session, "choose_relic", {"relic_key":"outside"}) != "", "reject out-of-set wire request")
	_check(_input(session, "choose_relic", {"relic_key": game.modal.choices[0]}) == "", "recipient uses normal relic choice")
	if game.modal != null and game.modal.type == "equip":
		_check(_input(session, "choose_equip_target", {"char_key": game.modal.fronts[0]}) == "", "recipient uses normal equipment")
	var replica := Game.new()
	BattleView.apply(replica, session.view(3).battle)
	_check(session.stage == "longspring_map" and replica.longspring.nodes[id].done and replica.longspring.balance == Rules.LEVEL.startingSand - 5, "full state snapshot shows one transition")
	_check(game.coop_team_state(2).relics.size() == 1 and game.coop_team_state(3).relics.is_empty(), "exactly one co-op reward")
	_check(replica.longspring.pressure_relics == 1 and replica.relics.is_empty(),
		"co-op forecast uses the authoritative team total even when this seat has no relic")
	# Missing live seat times out into the same takeover policy as a battle turn.
	session.offline(3, 1000)
	var vote := _vote(game, 0)
	session.handle(1, vote)
	session.handle(2, vote)
	session.tick_offline(22000)
	_check(session.seats[3].takeover and game.longspring.decision == 6, "offline seat timeout advances the decision")
	_check(session.reconnect(3, 22001) and session.view(3).battle.longspring == game.longspring, "returning seat sees the authoritative balance and completion")

func _other_region_counts() -> void:
	for count in [1, 2, 4]:
		var session := _coop(count)
		var game := session.game
		for i in 1:
			var explore := _vote(game, 0)
			for slot in session.seats:
				session.handle(slot, explore)
		var id := _id_of(game, "gate")
		var enter := _vote(game, id)
		for slot in session.seats:
			session.handle(slot, enter)
		_check(game.rooms.size() == game.longspring.nodes[id].rooms.size() * count and game.enemies.size() == 2 * count, "sand supply scales both board and enemies for %d seats" % count)
		game.longspring.balance = 0
		for i in count:
			_occupy(game, game.frontline_roles()[0], i)
			if i < count - 1:
				session.advance()
				_check(game.longspring.mode == "node", "%d-seat node waits for its last area" % count)
		session.advance()
		_input(session, "choose_relic", {"relic_key": game.modal.choices[0]})
		if game.modal != null and game.modal.type == "equip":
			_input(session, "choose_equip_target", {"char_key": game.modal.fronts[0]})
		_input(session, "auto_assign_upgrades")
		_check(game.in_challenge and game.enemies.size() == count, "boss challenge has one target per seat")
		var bosses := game.enemies.duplicate()
		for i in bosses.size():
			game.true_damage_enemy(bosses[i], 100)
			_check(game.level_won == (i == bosses.size() - 1), "win only after last challenge target")
		session.advance()
		for i in count:
			_check(session.stage == "settlement" and session.current_slot == i + 1 and game.coop_rewards.get(i + 1, []).size() == 1, "final boss drops are allocated by target region")
			_check(_input(session, "auto_assign_upgrades") == "", "final boss upgrade accepted")
		_check(session.stage == "over", "co-op reaches ordinary settlement")

func _kill_drop_distribution() -> void:
	var session := _coop(2)
	var game := session.game
	for option in [0, 0, 0, 0, 4]:
		var vote := _vote(game, option)
		for slot in [1, 2]:
			_check(session.handle(slot, vote) == "", "market seed vote")
	var actor: Dictionary = game.team_chars(2).filter(func(c): return c.on_field)[0]
	var leader := _target(game, 0)
	var enemy: Dictionary = game.spawn_enemy("R7", leader.pos)
	var withdrawn: Dictionary = game.spawn_enemy("PS1", leader.pos)
	game._withdraw_longspring(withdrawn)
	game.true_damage_enemy(leader, 999, true, actor, "counter")
	game.kill_enemy(leader, actor)
	game.true_damage_enemy(enemy, 999, true, actor, "counter")
	_check(game.longspring.nodes[4].goals == {1: true}, "cross-region kill completes the target area")
	_check(game._longspring_upgrades[2].size() == 2 and not game._longspring_upgrades.has(1), "cross-region multi-kill draws once per actual defeat")
	var suspended_hand: Array = session.hands[1].duplicate(true)
	session.remaining_ms = 7130
	session.advance()
	_check(session.current_slot == 2 and session.view(2).battle.pending_upgrades.size() == 2 and session.view(1).battle.pending_upgrades.is_empty(), "inactive seat receives private upgrades before normal operations")
	_check(_input(session, "end_play_phase") != "", "allocation blocks ordinary operations")
	session.offline(2, 100)
	_check(session.reconnect(2, 101) and session.view(2).battle.pending_upgrades.size() == 2, "upgrade cards survive reconnect")
	_check(_input(session, "auto_assign_upgrades") == "", "multikill allocates in one batch")
	_check(session.current_slot == 1 and session.hands[1] == suspended_hand and session.remaining_ms == 7130
		and game.longspring.mode == "node", "recipient does not consume the suspended seat's hand or time")

	var reserve: Array = game.team_chars(1).filter(func(c): return c.on_field)
	for c in reserve:
		c.on_field = false
	var uncredited: Dictionary = game.spawn_enemy("R7", leader.pos)
	game.true_damage_enemy(uncredited, 999, true, null, "poison")
	session.advance()
	_check(game._longspring_upgrades[1].size() == 1 and game.coop_rewards.is_empty(), "missing upgrade zone keeps the card in reserve")
	for c in reserve:
		c.on_field = true
	session.advance()
	_check(session.current_slot == 1 and session.view(1).battle.pending_upgrades.size() == 1, "reserved card reappears when a zone is available")
	_check(_input(session, "auto_assign_upgrades") == "" and game.coop_rewards.is_empty(), "reserved card allocated once")

	for e in game.enemies.duplicate():
		if e.def.role == "mite":
			game._withdraw_longspring(e)
	for wave in 3:
		var parent: Dictionary = game.spawn_enemy("R1", leader.pos)
		game.true_damage_enemy(parent, 999, true, actor)
		var children := game.enemies.filter(func(e): return e.region == 0 and e.def.role == "mite")
		_check(children.size() == 2, "defeated puppet leaves two separate targets")
		for e in children:
			game.true_damage_enemy(e, 999, true, actor)
	_check(game._longspring_upgrades[2].size() == 9, "three two-mite waves award nine cards for nine defeats")
	for defeat_image in [false, true]:
		var infiltrator: Dictionary = game.spawn_enemy("R13", leader.pos)
		game.true_damage_enemy(infiltrator, 1, true, actor)
		if defeat_image:
			var image: Dictionary = game.enemies.filter(func(e): return e.uid == infiltrator.image_uid).front()
			game.true_damage_enemy(image, 999, true, actor)
		game.true_damage_enemy(infiltrator, 999, true, actor)
	_check(game._longspring_upgrades[2].size() == 12, "destroyed image awards one card; the image withdrawn with its owner awards zero")
	var support: Dictionary = game.spawn_enemy("PS1", leader.pos)
	game.true_damage_enemy(support, 999, true, actor)
	_check(game._longspring_upgrades[2].size() == 13, "shooting down a support unit awards one card")
	print("Drop fixture: 3 puppet waves = 9 cards, 2 infiltrators and 1 defeated image = 3 cards, 1 shot down support = 1 card")

func _pressure_boundaries() -> void:
	var intervals := [[0, 7], [8, 15], [16, 29], [30, 100]]
	for stage in intervals.size():
		for score: int in intervals[stage]:
			_check(Rules.target_stage(score) == stage, "pressure %d at growth score %d" % [stage, score])
	_check(Rules.growth_score(7, 7, 0, 1) == 0 and Rules.growth_score(1, 7, 2, 1) == 0,
		"opening cards are excluded and spending below the baseline floors growth at zero")
	_check(Rules.growth_score(11, 7, 2, 1) == 8 and Rules.growth_score(55, 21, 7, 3) == 16
		and Rules.growth_score(54, 21, 7, 3) == 15,
		"each relic adds two points before whole-seat flooring")
	_check(Rules.next_stage(0, 7) == 0, "growth below the first threshold stays at patrol")
	_check(Rules.next_stage(0, 8) == 1 and Rules.next_stage(0, 100) == 1,
		"a single qualifying settlement is enough to raise one stage")
	_check(Rules.next_stage(1, 100) == 2 and Rules.next_stage(2, 100) == 3 and Rules.next_stage(3, 100) == 3,
		"pressure rises by at most one stage per settlement and caps at siege")
	_check(Rules.next_stage(3, 7) == 0 and Rules.next_stage(3, 15) == 1,
		"pressure can fall immediately after assets are lost")
	var patrol := Rules.encounter("market", 4, 18, 0)
	var alert := Rules.encounter("market", 4, 18, 1)
	_check(patrol.formation == ["PD1"] and alert.formation == patrol.formation,
		"a failed elite check keeps the seeded patrol leader")
	for mode: String in Rules.DIFFICULTY_INDEX:
		var index: int = Rules.DIFFICULTY_INDEX[mode]
		var main: Dictionary = GameData.DATA.ENEMIES.PD2
		var boss: Dictionary = GameData.DATA.ENEMIES.PD6
		var decoy: Dictionary = GameData.DATA.ENEMIES.R16
		var drone: Dictionary = GameData.DATA.ENEMIES.PS4
		_check(Rules.enemy_stats(main, "PD2", 0, mode) == {"hp": 5 + index, "atk":2, "upgrade":1}, "opening %s" % mode)
		_check(Rules.enemy_stats(main, "PD2", 1, mode) == {"hp": 5 + index, "atk":2, "upgrade":2}, "alert %s" % mode)
		_check(Rules.enemy_stats(main, "PD2", 2, mode) == {"hp": 5 + index + [1, 1, 2][index], "atk":3, "upgrade":2}, "pursuit %s" % mode)
		_check(Rules.enemy_stats(main, "PD2", 3, mode) == {"hp": 7 + index * 2, "atk":3, "upgrade":3}, "siege %s" % mode)
		_check(Rules.enemy_stats(boss, "PD6", 0, mode) == {"hp": 25 + index * 6, "atk":2, "upgrade":2}, "opening boss %s" % mode)
		_check(Rules.enemy_stats(boss, "PD6", 3, mode) == {"hp": 27 + index * 7, "atk":3, "upgrade":4}, "siege boss %s" % mode)
		_check(Rules.enemy_stats(decoy, "R16", 1, mode) == {"hp":2, "atk":1, "upgrade":1}, "alert decoy %s" % mode)
		_check(Rules.enemy_stats(decoy, "R16", 3, mode) == {"hp":2, "atk":1, "upgrade":2}, "siege decoy %s" % mode)
		_check(Rules.enemy_stats(drone, "PS4", 3, mode) == {"hp":[4,5,5][index], "atk":0, "upgrade":3}, "support %s" % mode)
	for template: String in Rules.TEMPLATES:
		for id in 30:
			_check(Rules.encounter(template, id, 18, 3).formation.size() == 2,
				"siege %s initially has exactly two enemies per region" % template)

func _pressure_through_settlement() -> void:
	var game := Game.new()
	game.set_level(Rules.ID, 18)
	game.set_roster(["kroos", "platinum"])
	game.begin_setup(["kroos", "platinum"])
	var before := game._longspring_assets()
	_check(game.longspring.pressure_base_cards == before.x and game.longspring.pressure_score == 0,
		"deployment snapshots the opening upgrade cards")
	for i in 4:
		game.resolve_longspring_option(0)
	var revealed: Dictionary = game.longspring.nodes[4].duplicate(true)
	var first := _id_of(game, "cache")
	game.resolve_longspring_option(first)
	game.gain_upgrade_cards(8, "pressure fixture")
	var actor: Dictionary = game.frontline_roles()[0]
	while not game.pending_upgrades.is_empty():
		game.assign_upgrade(actor.key)
	_check(game._longspring_assets() == Vector2i(before.x + 8, 0) and game.longspring.pressure_score == 0,
		"allocated cards benefit the player immediately without changing the active pressure")
	_occupy(game, actor)
	game._update_longspring_solo_rewards()
	_check(game.longspring.mode == "reward" and game.longspring.pressure_score == 0,
		"opening a node reward does not sample unfinished settlement")
	_finish_reward(game)
	_check(game.longspring.pressure_cards == before.x + 8 and game.longspring.pressure_relics == 1
		and game.longspring.pressure_score == 10 and game.longspring.pressure_eligible == 1
		and game.longspring.pressure_stage == 1,
		"one qualifying settlement raises pressure without waiting for a second node")
	var next := _id_of(game, "cache")
	game.resolve_longspring_option(next)
	var alert: Dictionary = game.spawn_enemy("PD2", actor.pos)
	_check(alert.def.upgrade == 2, "the very next node spawns at the raised pressure")
	_occupy(game, actor)
	_finish_reward(game)
	_check(game.longspring.pressure_relics == 2 and game.longspring.pressure_score == 12
		and game.longspring.pressure_eligible == 1 and game.longspring.pressure_stage == 1,
		"growth below the next threshold holds the stage")
	game.resolve_longspring_option(0)
	_check(game.longspring.nodes[5].reveal_tier == 1 and game.longspring.nodes[4] == revealed,
		"new discoveries use current pressure and existing formations stay frozen")
	game.resolve_longspring_option(4)
	var frozen: Dictionary = game.spawn_enemy("PD2", actor.pos)
	_check(frozen.def.upgrade == 2 and frozen.maxHp == alert.maxHp,
		"entering an earlier discovery uses current stats without rewriting its stored formation")

func _pressure_asset_count() -> void:
	var session := _coop(2)
	var game := session.game
	var team1 := game.team_chars(1).filter(func(c): return c.on_field)
	var team2 := game.team_chars(2).filter(func(c): return c.on_field)
	var shared := game.draw_upgrade(2)
	for unit in team1:
		unit.upgrade = shared
	var independent_cards := game.draw_upgrade(3)
	team2[0].upgrade = independent_cards
	team2[1].upgrade = independent_cards.duplicate()
	var camera = game.team_char("camera", 1)
	var next_camera = game.team_char("camera_2", 1)
	camera.on_field = true
	next_camera.on_field = true
	camera.upgrade.append_array(game.draw_upgrade(2))
	game.team_chars(1).filter(func(c): return not c.on_field and not game.is_summon(c))[0].upgrade = game.draw_upgrade(1)
	game.chars.append({"on_field":true, "def":game.floating_engine_def, "upgrade":game.draw_upgrade(1), "seat":1})
	game.set_coop_team(1)
	var one := game.make_relic(game._relic_def("r8"))
	one.upgrade = game.draw_upgrade(5)
	game.relics.append(one)
	game.set_coop_team(2)
	game.relics.append(game.make_relic(game._relic_def("r8")))
	game.gain_upgrade_cards(2, "unallocated pressure fixture")
	_check(game._longspring_assets() == Vector2i(10, 2),
		"all seat inventories and usable in-play zones count once by physical identity")
	game.set_coop_team(1)
	_check(game._longspring_assets() == Vector2i(10, 2),
		"the aggregate does not depend on which co-op seat is currently acting")

func _brood_drop_rate() -> void:
	seed(7091)
	var game := Game.new()
	game.set_level(Rules.ID, 18)
	game.set_roster(["kroos", "platinum"])
	game.begin_setup(["kroos", "platinum"])
	for option in [0, 0, 2]:
		game.resolve_longspring_option(option)
	game.enemies.clear()
	game.spawn_enemy("R6", {"x":3, "y":1})
	var initial_sand := int(game.longspring.balance)
	var drops := []
	for i in 4:
		game.end_play_phase()
		while game.phase == "discard":
			game.discard_card(0)
		while game.phase == "enemy":
			game.enemy_step()
		var actor: Dictionary = game.frontline_roles()[0]
		for child in game.enemies.filter(func(e): return e.key == "R14"):
			game.true_damage_enemy(child, 99, true, actor)
		drops.append(game._longspring_upgrades.get(0, []).size())
		game._update_longspring_solo_rewards()
		if game.modal != null and game.modal.type == "upgrade":
			game.auto_assign_upgrades()
	_check(drops == [0, 1, 0, 1] and game.longspring.balance == initial_sand - 4,
		"live brood produces at most one extra dropped card per two completed rounds")
	print("Live brood drops over four rounds ", drops, " sand=", game.longspring.balance, " core=", game.core_hp)

func _encounters_and_combat() -> void:
	var game := _solo()
	for i in 6: game.resolve_longspring_option(0)
	game.resolve_longspring_option(_id_of(game, "well"))
	game.enemies.clear()
	var pos := {"x":2,"y":1}
	var population := {}
	for id in range(1,401):
		var sample := Rules.encounter("market", id, 18, 2)
		_check(sample == Rules.encounter("market", id, 18, 2), "seed replay")
		population[sample.formation[0]] = true
	for key in Rules.PATROLS + Rules.ELITES:
		_check(population.has(key), "encounter can deploy " + key)
	var source: Dictionary = game.spawn_enemy("R1",pos)
	game.true_damage_enemy(source,99)
	_check(game.enemies.size() == 2 and game.enemies.all(func(e): return e.key == "R14"), "puppet splits twice")
	var brood: Dictionary = game.spawn_enemy("R7",pos)
	game._split_longspring(brood,4)
	game.true_damage_enemy(brood,99)
	_check(game.enemies.size() == 6, "regional split cap")
	game.enemies.clear()
	var infiltrator: Dictionary = game.spawn_enemy("R13",pos)
	game.damage_enemy(infiltrator,1)
	game.damage_enemy(infiltrator,1)
	_check(game.enemies.size() == 2 and game.enemies.back().key == "R17", "one real hologram after damage")
	game.true_damage_enemy(game.enemies.back(),99)
	_check(not infiltrator.has("image_uid"), "killing hologram restores targeting")
	var anvil: Dictionary = game.spawn_enemy("PS4",pos)
	var hp: int = infiltrator.hp
	game.damage_enemy(infiltrator,2)
	_check(infiltrator.hp == hp-1, "anvil intercepts one ordinary damage")
	game._repair_longspring(anvil)
	_check(infiltrator.hp == mini(hp+1,infiltrator.maxHp), "anvil restores damaged ally")
	game.true_damage_enemy(anvil,99)
	_check(not game._anvil_covers(infiltrator), "anvil aura ends on death")
	game.longspring.pressure_stage = 3
	var e: Dictionary = game.spawn_enemy("PD2",pos)
	_check(e.atkEff == 3 and e.maxHp == 7 and e.def.upgrade == 3, "siege spawn takes its pressure stats")
	e.str = -2
	_check(game.enemy_attack_value(e) == 1, "strength updates current standard damage once")
	e.str = -4
	_check(game.enemy_attack_value(e) == 0, "current attack is clamped to zero")
	e.str = 0
	_check(game.enemy_attack_value(e) == 3, "clearing strength restores current attack")
	e.upgrade = [{"suit":"S","rank":3},{"suit":"D","rank":4}]
	game.refresh_enemy(e)
	_check(not game.enemy_active(e,"e1"), "different ranks cannot match X X")
	e.upgrade[1].rank = 3
	game.refresh_enemy(e)
	_check(game.enemy_active(e,"e1") and game.enemy_range(e) == 3, "two distinct equal ranks activate bow")
	var actor: Dictionary = game.frontline_roles()[0]
	var drone: Dictionary = game.spawn_enemy("PS2",actor.pos)
	game._mark_longspring_air(drone)
	drone.str = 1
	drone.atkEff = 50
	for other in game.frontline_roles(): other.pos = pos.duplicate()
	hp = game.core_hp
	game._fire_longspring_air(drone)
	_check(game.core_hp == hp, "vacating the forecast cell avoids both fragments")
	game._mark_longspring_air(drone)
	for other in game.frontline_roles(): other.shield = 0
	game._fire_longspring_air(drone)
	_check(game.core_hp == hp - game.frontline_roles().size()*4, "special base adds strength once")
	game.relics.clear()
	game.open_relic_choice(2)
	var offered: Array = game.modal.choices.duplicate()
	_check(offered.size() == 2 and offered[0] != offered[1], "two unique choices")
	game.choose_relic("outside")
	_check(game.relics.is_empty() and game.modal.choices == offered, "out-of-set selection rejected")
	game.choose_relic(offered[0])
	game.choose_relic(offered[0])
	_check(game.relics.size() == 1, "repeat submission grants once")
	game.modal = null
	game.relics.clear()
	for item in GameData.DATA.RELICS.slice(0,-1): game.relics.append(game.make_relic(item))
	game.open_relic_choice(2)
	_check(game.modal.choices.size() == 1, "one eligible option")
	game.choose_relic(game.modal.choices[0])
	game.modal = null
	game.open_relic_choice(2)
	_check(game.modal == null, "empty pool continues")

func _coop_playthrough() -> void:
	var session := Session.new()
	for seat in [1,2]:
		session.add_seat(seat, "演练%d" % seat, true)
	session.start(Rules.ID,"normal",18)
	for i in 12000:
		session.advance()
		if session.stage == "over": break
	_check(session.stage == "over", "two automatic seats reach settlement using legal inputs")
	print("TWO SEATS round=", session.game.round, " boss=",session.game.in_challenge," win=", session.game.level_won, " nodes=",session.game.longspring.entered)

func _run() -> void:
	_weighted_discoveries()
	_pressure_boundaries()
	_pressure_through_settlement()
	_pressure_asset_count()
	_brood_drop_rate()
	_encounters_and_combat()
	_coop_playthrough()
	_pool_and_solo()
	_round_boundary()
	_weighted_and_scaling()
	_coop_round_and_transition()
	_other_region_counts()
	_kill_drop_distribution()
	print("Longspring: %d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)
