extends SceneTree
## Run with --headless for the session scenarios, or with a display and -- --shots for the UI.

const Session := preload("res://Scripts/CoopSession.gd")
const Lan := preload("res://Scripts/CoopLan.gd")
const EVIDENCE := "res://docs/evidence/coop-regions/ownership-v6"
const SEED := 402
const LOST_AT := 1000
const DEADLINE := LOST_AT + 20000

var checks := 0
var failures := 0
var request_serial := 0
var scenario := ""
var completed_cases := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL [%s] %s" % [scenario, label])
	return condition

func note(data: Dictionary) -> void:
	print("CASE ", scenario, " ", JSON.stringify(data))

func packet(s: Session, method: String, args := {}) -> Dictionary:
	request_serial += 1
	return {"op":"battle_input", "method":method, "args":args, "action_id":"ownership-%d" % request_serial,
		"turn_id":s.turn_id, "choice_revision":s.choice_revision, "round_id":s.game.round}

func submit(s: Session, slot: int, method: String, args := {}) -> bool:
	var msg := packet(s, method, args)
	msg.choice_revision = s.view(slot).choice_revision
	var error := s.handle(slot, msg)
	return check(error.is_empty(), "seat %d %s %s: %s" % [slot, method, args, error])

func front(s: Session, slot: int) -> Array:
	return s.game.team_chars(slot).filter(func(c): return c.on_field and not s.game.is_summon(c))

func new_session(count: int, level := 1, seed_value := SEED) -> Session:
	var s := Session.new()
	for slot in range(1, count + 1):
		s.add_seat(slot, "席位 %d" % slot)
	return start_session(s, level, seed_value)

func start_session(s: Session, level: int, seed_value: int) -> Session:
	for slot in s.seats:
		if not check(s.set_roster(slot, Session.Rules.DEFAULT_ROSTER), "confirm seat %d roster" % slot):
			return null
	if not check(s.start(level, "easy", seed_value), "start seeded session"):
		return null
	for slot in s.seats:
		var choices: Array = s.view(slot).setup
		if not check(choices.size() == 4, "four candidates for seat %d" % slot):
			return null
		var first: Dictionary = choices[0]
		var second: Dictionary = choices[1]
		for entry in choices.slice(1):
			if s.game.team_char(entry.key, slot).def.suit != s.game.team_char(first.key, slot).def.suit:
				second = entry
				break
		if not check(s.deploy(slot, [first.key, second.key]), "deploy seat %d" % slot):
			return null
	if not check(s.stage == "planning" and s.game.round == 1, "all rosters deployed"):
		return null
	return s

func find_task(s: Session, need: int) -> Dictionary:
	for room in s.game.rooms:
		for task in room.tasks:
			if task.get("coop_kind", "") == "contribution" and task.need == need:
				return {"task":task, "pos":{"x":room.x, "y":room.y}}
	check(false, "seed must naturally generate K=%d" % need)
	return {}

func card_ids(cards: Array) -> Array:
	return cards.map(func(c): return c.id)

func pending_ids(s: Session, slot: int) -> Array:
	return s.view(slot).battle.pending_upgrades.map(func(entry): return entry.card.id)

func owned_upgrades(s: Session, slot: int) -> Array:
	var result := []
	for c in front(s, slot):
		result.append_array(card_ids(c.upgrade))
	return result

func prepare_cards(s: Session) -> void:
	# Replace the contents in place to preserve the active hand binding.
	s.game.discard = [{"id":1000000, "rank":4, "suit":"H"}]
	for slot in s.seats:
		s.hands[slot].clear()
		for index in 4:
			var units := front(s, slot)
			var unit: Dictionary = units[1 if index == 1 else 0]
			s.hands[slot].append({"id":1000000 + slot * 10 + index, "rank":4, "suit":unit.def.suit})

func play_card(s: Session, slot: int, index := 0) -> bool:
	return submit(s, slot, "play_card", {"card_id":1000000 + slot * 10 + index})

func skip_remaining(s: Session, slot: int) -> void:
	for step in 8:
		if s.current_slot != slot or not pending_ids(s, slot).is_empty() or s.game.pending == null or s.game.pending.type != "action":
			return
		if not submit(s, slot, "do_action", {"kind":"skip"}):
			return

func begin_occupation(s: Session, slot: int, site: Dictionary, index := 0) -> bool:
	for c in front(s, slot):
		c.pos = site.pos.duplicate()
	if not play_card(s, slot, index):
		return false
	return submit(s, slot, "do_action", {"kind":"occupy"})

func choose_task(s: Session, slot: int, task: Dictionary) -> Dictionary:
	var msg := packet(s, "choose_occupy_task", {"task_id":task.id})
	msg.choice_revision = s.view(slot).choice_revision
	if not check(s.handle(slot, msg).is_empty(), "seat %d occupies %s" % [slot, task.id]):
		return {}
	return msg

func contribute(s: Session, slot: int, site: Dictionary, index := 0) -> Dictionary:
	if not begin_occupation(s, slot, site, index):
		return {}
	var msg := choose_task(s, slot, site.task)
	skip_remaining(s, slot)
	return msg

func duplicate_contribution(s: Session, slot: int, site: Dictionary) -> void:
	var before: Dictionary = site.task.duplicate(true)
	if not play_card(s, slot, 1):
		return
	s.advance()
	var action := packet(s, "do_action", {"kind":"occupy"})
	if s.handle(slot, action).is_empty():
		var retry := packet(s, "choose_occupy_task", {"task_id":site.task.id})
		check(not s.handle(slot, retry).is_empty(), "same seat cannot contribute with another dispatch")
		submit(s, slot, "cancel")
	check(site.task == before, "duplicate contribution preserves entire task")
	skip_remaining(s, slot)

func reward_cards(s: Session, recipients: Array, n: int) -> Dictionary:
	var result := {}
	var unique := {}
	check(s.game.coop_reward_receipts.size() == recipients.size(), "one frozen receipt per actual contributor")
	for slot in s.seats:
		var entries: Array = s.game.coop_rewards.get(slot, [])
		var ids := entries.map(func(entry): return entry.card.id)
		var receipt_ids := []
		for receipt in s.game.coop_reward_receipts:
			if String(receipt).get_slice("/", 2) == str(slot):
				receipt_ids.append_array(s.game.coop_reward_receipts[receipt])
		check(pending_ids(s, slot) == (ids if slot == s.current_slot else []), "only acting recipient opens own award")
		var expected := n if recipients.has(slot) else 0
		check(ids.size() == expected, "seat %d private pending upgrades %d, expected %d" % [slot, ids.size(), expected])
		check(ids == receipt_ids, "seat %d matches its own award receipt" % slot)
		for id in ids:
			check(not unique.has(id), "private upgrade card %s appears once" % id)
			unique[id] = true
		result[slot] = ids
	note({"reward_ids_by_seat":result, "hp":s.game.core_hp, "receipts":s.game.coop_reward_receipts})
	return result

func assign_one(s: Session, slot: int) -> Dictionary:
	var msg := packet(s, "assign_upgrade", {"char_key":front(s, slot)[0].key})
	msg.choice_revision = s.view(slot).choice_revision
	var error := s.handle(slot, msg)
	if not check(error.is_empty(), "seat %d assign own reward: %s" % [slot, error]):
		return {}
	return msg

func assign_all(s: Session, slot: int) -> void:
	for i in pending_ids(s, slot).size():
		if assign_one(s, slot).is_empty():
			break

func verify_allocations(s: Session, rewards: Dictionary) -> void:
	for slot in rewards:
		check(pending_ids(s, slot).is_empty(), "seat %d has no pending reward" % slot)
		for id in rewards[slot]:
			for other in s.seats:
				check(owned_upgrades(s, other).count(id) == int(slot == other),
					"reward %s belongs exactly once to %d, checked %d" % [id, slot, other])

func end_turn(s: Session, slot: int) -> bool:
	if not submit(s, slot, "end_play_phase"):
		return false
	while s.current_slot == slot and s.seats[slot].ended and s.hands[slot].size() > Game.HAND_LIMIT:
		if not submit(s, slot, "discard_card", {"card_id":s.hands[slot].back().id}):
			return false
	return true

func next_round(s: Session, expected: int) -> bool:
	for step in 256:
		if s.stage != "enemy":
			break
		s.advance()
	return check(s.stage == "planning" and s.game.round == expected and s.current_slot == 1
		and s.enemy_rounds == expected - 1, "exactly one enemy phase per completed round")

func recover(s: Session, slot: int, timeout: bool) -> void:
	var old_turn := s.turn_id
	var before := s.view(slot)
	s.tick_offline(LOST_AT)
	s.offline(slot, LOST_AT)
	check(not s.tick_offline(DEADLINE - 1) and s.remaining_ms == 1, "19,999 ms preserves current seat")
	if timeout:
		check(s.tick_offline(DEADLINE) and s.seats[slot].takeover and not s.seats[slot].ai
			and not s.tick_offline(DEADLINE), "20,000 ms transfers control once")
	check(s.reconnect(slot, DEADLINE if timeout else DEADLINE - 1), "original human can always reconnect")
	var resumed := s.view(slot)
	check(resumed.turn_id == old_turn and resumed.hand == before.hand and resumed.battle.pending == before.battle.pending
		and resumed.battle.pending_upgrades == before.battle.pending_upgrades, "resume exact private choice and cards")
	check(resumed.can_stop_auto == timeout and resumed.timer_running != timeout
		and resumed.remaining_ms == (0 if timeout else 1), "reconnect preserves time and control")

func stop_auto(s: Session, slot: int) -> void:
	var owner := s.view(slot)
	var stop := packet(s, "")
	stop.op = "stop_auto"
	stop.auto_id = owner.auto_id
	if not check(owner.can_stop_auto and stop.auto_id > 0 and owner.current_slot == slot, "owner sees reclaimable takeover"):
		return
	var obsolete := stop.duplicate()
	obsolete.action_id += "-obsolete"
	obsolete.auto_id -= 1
	check(not s.handle(slot, obsolete).is_empty() and s.view(slot) == owner, "wrong takeover id preserves current choice")
	var error := s.handle(slot, stop)
	if not check(error.is_empty(), "current takeover stop accepted: " + error):
		return
	var resumed := s.view(slot)
	check(not resumed.can_stop_auto and not resumed.seats[slot].takeover and resumed.turn_id == owner.turn_id
		and resumed.auto_id == owner.auto_id and resumed.timer_running and resumed.remaining_ms == 20000
		and resumed.hand == owner.hand and resumed.battle.pending_upgrades == owner.battle.pending_upgrades,
		"stop returns the same seat and remaining cards")
	s.tick_offline(DEADLINE + 400)
	var before_retry := s.view(slot)
	check(before_retry.remaining_ms == 19600 and s.handle(slot, stop).is_empty() and s.view(slot) == before_retry,
		"stop retry cannot renew timer or consume a choice")

func ordinary_upgrade_wait() -> void:
	scenario = "ordinary/wake"
	var s := new_session(2)
	if s == null:
		return
	prepare_cards(s)
	var pos := s.game.coop_spawn(2)
	var wake: Dictionary = s.game.room_of(pos).tasks.filter(func(t): return t.get("template_id") == "wake")[0]
	var site := {"pos":pos, "task":wake}
	contribute(s, 1, site)
	if not check(wake.progress == 1 and s.view(1).battle.upgrade_allocators.is_empty(), "first occupation has no reward"):
		return
	end_turn(s, 1)
	contribute(s, 2, site)
	if not check(pending_ids(s, 2).size() == 3, "second occupant receives three ordinary upgrades"):
		return
	for left in [3, 2, 1]:
		var observer: Dictionary = s.view(1).battle
		check(observer.upgrade_allocators == [2] and observer.modal == null and observer.pending_upgrades.is_empty()
			and not observer.may_stuck_pass, "observer sees recipient only while %d upgrades remain" % left)
		assign_one(s, 2)
	check(s.view(1).battle.upgrade_allocators.is_empty() and wake.completed == 1 and wake.progress == 0 and not wake.done,
		"ordinary allocation finishes and the next cycle starts")
	completed_cases += 1

func four_seats(need: int, after := false, timeout := false) -> void:
	scenario = "four/K%d/%s/%s" % [need, "after" if after else "before", "takeover" if timeout else "human"]
	var s := new_session(4)
	if s == null:
		return
	var site := find_task(s, need)
	if site.is_empty():
		return
	prepare_cards(s)
	for other in s.game.room_of(site.pos).tasks:
		if other.id != site.task.id:
			other.frozen = true
	var order := []
	var first := {}
	# For K3, seat 3 starts in R1 so that seat 2 finishes in R2 with both
	# an earlier and a later recipient. For K4-after, seat 4 is contributor #3.
	var turns := [3,1,2] if need == 3 else ([1,2,4,3] if after else [1,2,3,4].slice(0, need))
	for slot in turns:
		while s.current_slot != slot:
			if s.stage == "enemy":
				if not next_round(s, 2):
					return
			elif not end_turn(s, s.current_slot):
				return
		var msg := {}
		if need == 4 and slot == 4 and not after:
			if not begin_occupation(s, slot, site):
				return
			var late := packet(s, "choose_occupy_task", {"task_id":site.task.id})
			recover(s, slot, timeout)
			if timeout:
				check(not s.handle(slot, late).is_empty(), "human cannot confirm during takeover")
				s.advance()
				stop_auto(s, slot)
			else:
				msg = choose_task(s, slot, site.task)
		else:
			msg = contribute(s, slot, site)
			if msg.is_empty():
				return
		order.append(slot)
		check(site.task.contributors == order and site.task.progress == order.size(), "distinct contributor order")
		if order.size() == 1:
			first = msg
			duplicate_contribution(s, slot, site)
		if need == 4 and slot == 4 and after:
			recover(s, 4, timeout)
			if timeout:
				stop_auto(s, 4)
			duplicate_contribution(s, 4, site)
			check(site.task.progress == 3 and s.game.coop_reward_receipts.is_empty(), "recovered contributor still at 3/4")
		if order.size() < turns.size() and not end_turn(s, slot):
			return
	if not check(site.task.done and site.task.completed == 1 and s.game.core_max == 80, "one completion in four-seat game"):
		return
	var rewards := reward_cards(s, order, need + 2)
	var receipts := s.game.coop_reward_receipts.duplicate(true)
	var award_round := s.game.round
	var paid := []
	for step in 8:
		if s.stage == "enemy":
			if not next_round(s, s.game.round + 1):
				return
		var actor := s.current_slot
		if order.has(actor):
			if not check(pending_ids(s, actor) == rewards[actor], "allocation opens on seat %d's turn" % actor):
				return
			check(s.game.round == award_round + int(actor < turns.back()), "recipient first eligible personal turn")
			assign_all(s, actor)
			paid.append(actor)
		skip_remaining(s, actor)
		if paid.size() == need or not end_turn(s, actor):
			break
	verify_allocations(s, rewards)
	var deck := card_ids(s.game.upg_deck)
	var replay := s.handle(turns.front(), first)
	check((replay.is_empty() or first.round_id < s.game.round - 1) and s.game.coop_reward_receipts == receipts
		and card_ids(s.game.upg_deck) == deck and site.task.completed == 1, "retry cannot mint a second award")
	note({"contributors":order, "paid_in_order":paid, "round":s.game.round, "enemy_rounds":s.enemy_rounds})
	completed_cases += 1

func preparation(owners: Array) -> void:
	scenario = "Longmen/T14/%s" % str(owners)
	var s := new_session(2, 2)
	if s == null:
		return
	prepare_cards(s)
	var sites := []
	for room in s.game.rooms:
		for task in room.tasks:
			if task.get("template_id", "") == "longmen_relay":
				sites.append({"pos":{"x":room.x, "y":room.y}, "task":task})
	if not check(sites.size() == 2, "one relay per region"):
		return
	# Place the fixture immediately before both final occupations and before the T13 -> T14 turn.
	# Removing enemies keeps the HP delta attributable solely to the two relay receipts.
	s.game.enemies.clear()
	s.game.round = 13
	s.game.core_hp = s.game.core_max - 9
	var hp := s.game.core_hp
	var last_occupation := {}
	for index in sites.size():
		var site: Dictionary = sites[index]
		if owners[index] != s.current_slot and not end_turn(s, s.current_slot):
			return
		site.task.guardLocked = false
		site.task.progress = site.task.need - 1
		last_occupation = contribute(s, owners[index], site, 2 if index == 1 and owners[0] == owners[1] else 0)
		if last_occupation.is_empty():
			return
		skip_remaining(s, owners[index])
		var receipt: Dictionary = s.game.prepared_receipts.get(site.task.id, {})
		if not check(receipt.get("slot") == owners[index] and not receipt.redeemed, "relay stores actual finisher"):
			return
	check(s.game.core_hp == hp and s.game.prepared_receipts.size() == 2, "two distinct unredeemed receipts")
	var hands_before := [card_ids(s.hands[1]), card_ids(s.hands[2])]
	var deck_before := card_ids(s.game.draw_deck)
	if s.current_slot == 1:
		end_turn(s, 1)
	var transition := packet(s, "end_play_phase")
	check(s.handle(2, transition).is_empty(), "enemy phase permitted")
	for step in 100:
		s.advance()
		if s.game.round == 14 and s.stage == "planning":
			break
	if not check(s.game.round == 14 and s.game.in_challenge and s.game.core_hp == hp + 4, "T14 +4 shared HP"):
		return
	var extra := [[], []]
	for site in sites:
		var receipt: Dictionary = s.game.prepared_receipts[site.task.id]
		check(receipt.redeemed and receipt.cards.size() == 1, "each relay redeemed once for one dispatch card")
		extra[receipt.slot-1].append_array(receipt.cards)
	var hands_after := [card_ids(s.hands[1]), card_ids(s.hands[2])]
	for slot in [1,2]:
		var received: Array = hands_after[slot-1].filter(func(id): return not hands_before[slot-1].has(id))
		check(s.round_draws[slot] == {"base":4, "extra":owners.count(slot)} and received.size() == 4 + owners.count(slot), "normal plus exactly owned bonus draws")
		check(received.all(func(id): return deck_before.has(id)), "every physical card came from common draw pile")
		for id in extra[slot-1]:
			check(received.count(id) == 1 and not hands_after[2-slot].has(id), "redeemed physical card belongs to finisher")
	var receipt_copy := s.game.prepared_receipts.duplicate(true)
	var bosses: Dictionary = s.game.boss_targets.duplicate()
	check(bosses.values().count(true) == 2, "two live T14 boss instances")
	s.offline(2, LOST_AT)
	check(s.reconnect(2, DEADLINE-1), "reconnect after transition")
	check(s.handle(owners[1], last_occupation).is_empty() and s.handle(2, transition).is_empty(), "late T13 requests return previous result")
	var wheel: Array = s.game.LEVEL.timeWheel.filter(func(w): return int(w.round) == 14)
	s.game.enter_challenge_domain(wheel[0].domain, wheel[0])
	s.advance()
	check(s.game.prepared_receipts == receipt_copy and s.game.core_hp == hp+4 and s.game.boss_targets == bosses
		and [card_ids(s.hands[1]), card_ids(s.hands[2])] == hands_after and s.enemy_rounds == 1,
		"repeat domain entry and reconnect preserve HP, receipts, hands, boss IDs and round count")
	note({"owners":owners,"hp_before":hp,"hp_after":s.game.core_hp,"normal_draw":Game.ROUND_DRAW,
		"hands_before":hands_before,"hands_after":hands_after,"receipts":receipt_copy,"enemy_rounds":s.enemy_rounds,
		"live_bosses":bosses.values().count(true)})
	completed_cases += 1

func deferred_shield() -> void:
	scenario = "R2/deferred shield and discard"
	var s := new_session(2)
	if s == null:
		return
	s.game.enemies.clear()
	s.game.set_coop_team(2)
	var snake: Dictionary = s.game.team_char("snakek", 2)
	s.game.recruit(snake.key)
	snake._active.merge({"a3":true, "a5":true}, true)
	s.game.set_coop_team(1)
	if not end_turn(s, 1) or not end_turn(s, 2) or not next_round(s, 2):
		return
	check(snake.shield == 4 and s.view(2).battle.pending == null and s.view(1).battle.pending == null,
		"later seat gains shields immediately, choice deferred")
	prepare_cards(s)
	for index in [0, 1]:
		if not play_card(s, 1, index):
			return
		skip_remaining(s, 1)
	var hand2: Array = s.hands[2].duplicate(true)
	while s.hands[1].size() <= Game.HAND_LIMIT + 1:
		s.hands[1].append(s.game._make({"r":4,"suit":"H"}))
	var stale := packet(s, "end_play_phase")
	if not submit(s, 1, "end_play_phase"):
		return
	for left in [10, 9]:
		check(s.current_slot == 1 and s.view(1).battle.phase == "discard" and s.hands[1].size() == left
			and s.view(2).battle.pending == null, "discard to eight before opening seat 2 choice")
		if not submit(s, 1, "discard_card", {"card_id":s.hands[1].back().id}):
			return
	if not check(s.current_slot == 2 and s.hands[2] == hand2 and s.view(2).battle.pending.type == "shieldPick"
		and s.view(2).timer_running and s.remaining_ms == 20000, "open deferred choice with full clock and untouched hand"):
		return
	var receiver: Dictionary = front(s, 2)[0]
	var before: int = receiver.shield
	check(not s.handle(2, stale).is_empty(), "old personal turn cannot end new seat")
	if not submit(s, 2, "choose_shield_char", {"char_key":receiver.key}):
		return
	check(receiver.shield == before + 4, "exact deferred shield amount")
	if play_card(s, 2):
		skip_remaining(s, 2)
	completed_cases += 1

func victory_fixture(pulse: bool) -> Dictionary:
	var s := new_session(2)
	if s == null:
		return {}
	prepare_cards(s)
	s.game.enemies.clear()
	var site := find_task(s, 2)
	if site.is_empty() or contribute(s, 1, site).is_empty() or not end_turn(s, 1):
		return {}
	if contribute(s, 2, site).is_empty():
		return {}
	var rewards := reward_cards(s, [1, 2], 4)
	assign_all(s, 2)
	skip_remaining(s, 2)
	var pos: Dictionary = site.pos
	var boss: Dictionary = s.game.spawn_enemy("soldier", pos, true, "", true)
	boss.hp = 1
	if pulse:
		var owner: Dictionary = s.game.team_char("wayfarer", 2)
		if not owner.on_field:
			s.game.recruit(owner.key, pos)
		owner.pos = pos.duplicate()
		s.game.pending = {"type":"enginePlace", "char":owner, "targets":s.game.floating_engine_targets(owner)}
		if not check(s.game.choose_engine_cell(pos.y, pos.x), "fixture installs an owner's real engine"):
			return {}
		if not end_turn(s, 2):
			return {}
	else:
		var decoy: Dictionary = s.game.spawn_enemy("soldier", pos)
		decoy.hp = 1
		for target in [decoy, boss]:
			var index := 2 if target == decoy else 3
			if not play_card(s, 2, index) or not submit(s, 2, "do_action", {"kind":"attack"}):
				return {}
			if not submit(s, 2, "choose_attack_target", {"enemy_uid":target.uid}):
				return {}
			if target == decoy:
				check(not s.game.enemies.has(decoy) and s.stage == "planning" and not s.game.level_won
					and s.game.coop_rewards.has(1), "same-definition non-target kill keeps award deferred")
				skip_remaining(s, 2)
	if not check(s.game.level_won and not s.game.enemies.has(boss) and s.stage == "settlement" and s.current_slot == 1
		and s.enemy_rounds == 0 and pending_ids(s, 1) == rewards[1], "last target opens original owner's settlement"):
		return {}
	return {"session":s, "rewards":rewards}

func settlement(pulse: bool) -> void:
	scenario = "victory/" + ("pulse/takeover" if pulse else "attack/reconnect")
	var fixture := victory_fixture(pulse)
	if fixture.is_empty():
		return
	var s: Session = fixture.session
	var rewards: Dictionary = fixture.rewards
	var deck := card_ids(s.game.upg_deck)
	var receipts := s.game.coop_reward_receipts.duplicate(true)
	var observer := s.view(2)
	check(observer.battle.modal == null and observer.battle.pending_upgrades.is_empty(), "observer has no settlement choice")
	var cross := packet(s, "assign_upgrade", {"char_key":front(s, 2)[0].key})
	check(not s.handle(1, cross).is_empty() and not s.handle(2, cross).is_empty()
		and pending_ids(s, 1) == rewards[1], "both foreign-target and foreign-seat requests rejected")
	assign_one(s, 1)
	var second := assign_one(s, 1)
	var stale := packet(s, "assign_upgrade", {"char_key":front(s, 1)[0].key})
	recover(s, 1, pulse)
	var suffix: Array = rewards[1].slice(2)
	check(s.handle(1, second).is_empty() and pending_ids(s, 1) == suffix, "retry cannot consume next card")
	if pulse:
		for i in suffix.size():
			s.advance()
			check(pending_ids(s, 1) == suffix.slice(i + 1) and owned_upgrades(s, 1).count(suffix[i]) == 1,
				"one AI decision assigns exactly reward %s" % suffix[i])
			if i + 1 < suffix.size():
				check(s.stage == "settlement" and s.current_slot == 1, "keep settlement open for final reward")
	else:
		assign_one(s, 1)
		check(not s.handle(1, stale).is_empty() and pending_ids(s, 1) == suffix.slice(1), "stale revision rejected")
		assign_one(s, 1)
	check(s.stage == "over" and s.current_slot == 0 and not s.view(1).timer_running and s.remaining_ms == 0,
		"settlement closes after last reward")
	verify_allocations(s, rewards)
	s.advance()
	check(s.game.coop_reward_receipts == receipts and card_ids(s.game.upg_deck) == deck
		and s.enemy_rounds == 0 and s.game.round == 1, "finished board has no further steps or duplicate awards")
	note({"round":s.game.round, "enemy_rounds":s.enemy_rounds, "stage":s.stage, "suffix":suffix})
	completed_cases += 1

func wait_until(condition: Callable, label: String, timeout_ms := 5000) -> bool:
	var until := Time.get_ticks_msec() + timeout_ms
	while not condition.call() and Time.get_ticks_msec() < until:
		await create_timer(0.02).timeout
	return check(condition.call(), label)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func screenshots() -> void:
	if not check(DisplayServer.get_name() != "headless", "window required for GPU capture"):
		return
	var main: Control = load("res://Scenes/Main.tscn").instantiate()
	root.add_child(main)
	root.size = Vector2i(1920, 1080)
	await frames(4)
	for n in [3, 4]:
		scenario = "battle viewport/%d" % n
		var s := new_session(n)
		if s == null:
			continue
		main.show_screen("coop", {"official_run":false})
		var screen: Control = main.current_screen
		if not end_turn(s, 1):
			continue
		var viewer := 1 if n == 3 else 2
		screen._render(s.view(viewer))
		await frames(8)
		var battle: Control = screen.battle
		var bar: Control = screen._turn_bar
		check(bar.is_visible_in_tree() and bar.caption.text.contains(s.seats[2].name)
			and bar.caption.text.contains("行动中" if viewer == 1 else "你的回合") and bar.progress.is_visible_in_tree()
			and not bar.stop_button.is_visible_in_tree(), "current seat and countdown rendered for viewer %d" % viewer)
		check(battle.accepts_coop_action("end_play_phase") == (viewer == 2), "only actor UI enables end")
		var fit: Button = battle.find_child("FitTacticalMap", true, false)
		if not check(fit != null and fit.is_visible_in_tree(), "production full-map control visible"):
			continue
		fit.pressed.emit()
		await frames(6)
		await RenderingServer.frame_post_draw
		var g: Game = battle.game
		var base: Array = g.LEVEL.rooms
		var width := 0
		var depth := 0
		for room in base:
			width = maxi(width, room.x)
			depth = maxi(depth, room.y)
		var map_rect: Rect2 = battle.map_view.get_global_rect().grow(1)
		var complete := true
		var seams := []
		for link in g.map_links():
			if link[0].y == depth and link[1].y == depth + 1 and link[0].x == link[1].x:
				seams.append(int(link[0].x))
		seams.sort()
		check(seams == ([1,width] if n == 3 else [1,width,width+1,2*width]), "vertical seam columns agree with the shape")
		for y in range(1, 2 * depth + 1):
			for x in range(1, 2 * width + 1):
				var tile: Control = battle.find_child("Room_%d_%d" % [y,x], true, false)
				var region := int(x > width) + 2 * int(y > depth)
				complete = complete and ((tile == null) if region >= n else
					(tile != null and tile.is_visible_in_tree() and map_rect.encloses(tile.get_global_rect())))
		if not check(complete and g.rooms.size() == base.size() * n, "every room visible, missing quadrant has no control"):
			continue
		var img := root.get_texture().get_image()
		var path := EVIDENCE.path_join("chernobog-%d-seats-seed-%d.png" % [n, SEED])
		check(img != null and img.save_png(path) == OK, "save real game viewport")
		note({"path":path, "seed":SEED,"region_count":n,"rooms":g.rooms.size(),"hp":g.core_hp,"vertical_seams":seams,
			"dimensions":str(img.get_size()),"display":DisplayServer.get_name()})
		completed_cases += 1
	scenario = "settlement viewport"
	var fixture := victory_fixture(false)
	if not fixture.is_empty():
		var s: Session = fixture.session
		main.show_screen("coop", {"official_run":false})
		var screen: Control = main.current_screen
		var adapter: Lan = screen.lan
		adapter.is_host = true
		adapter.slot = 1
		adapter.session = s
		adapter._publish(true)
		await frames(8)
		var battle: Control = screen.battle
		check(battle.modal_layer.is_visible_in_tree() and battle.modal_layer.get_meta("kind", "") == "upgrade"
			and battle.accepts_coop_action("assign_upgrade") and not battle.accepts_coop_action("end_play_phase"),
			"settled owner can choose upgrades while gameplay is closed")
		await RenderingServer.frame_post_draw
		var path := EVIDENCE.path_join("settlement-owner.png")
		check(root.get_texture().get_image().save_png(path) == OK, "capture actual settlement")
		var buttons: Array = battle.modal_layer.find_children("*", "Button", true, false)
		for btn in buttons:
			if btn.is_visible_in_tree() and btn.text == "全部分配给随机角色":
				btn.pressed.emit()
				break
		check(s.stage == "over", "visible settlement control sends accepted reward decision")
		verify_allocations(s, fixture.rewards)
		note({"path":path, "stage_after_click":s.stage})
		completed_cases += 1
	main.queue_free()
	var music := root.get_node("Music")
	music.player.stop()
	music.player.stream = null
	await create_timer(0.3).timeout

func _run() -> void:
	print("START ", Time.get_datetime_string_from_system(), " engine=", Engine.get_version_info().string, " seed=", SEED)
	if OS.get_cmdline_user_args().has("--shots"):
		await screenshots()
		check(completed_cases == 3, "three verified viewport captures")
	else:
		ordinary_upgrade_wait()
		four_seats(2)
		four_seats(3)
		for after in [false, true]:
			for timeout in [false, true]:
				four_seats(4, after, timeout)
		preparation([1,2])
		preparation([1,1])
		deferred_shield()
		settlement(false)
		settlement(true)
		check(completed_cases == 12, "all twelve logic scenarios reached final assertions; finished %d" % completed_cases)
	print("CoopOwnershipIntegration: %d checks, %d failed" % [checks,failures])
	quit(int(failures > 0))
