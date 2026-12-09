extends SceneTree
## Default runs all cases. --core-only runs the focused regressions.
## --sim-seed=<seed> runs that seed across the full campaign matrix.

const Session := preload("res://Scripts/CoopSession.gd")
const Rules := preload("res://Scripts/CoopRules.gd")
const SIM_SEEDS := [11, 23, 41, 59, 83, 101, 120, 211]
var checks := 0
var failures := 0
var _id := 0

func _initialize() -> void:
	call_deferred("_run")

func ok(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", message)

func make(level: int, difficulty: String, seats: int, n: int, ai_slots := [], preferred := "") -> Session:
	var s := Session.new()
	for i in seats:
		var slot := i + 1
		ok(s.add_seat(slot, "席位%d" % slot, slot in ai_slots), "add seat")
		if slot not in ai_slots:
			ok(s.set_roster(slot, Rules.DEFAULT_ROSTER), "confirm eight operators for seat %d" % slot)
	ok(s.start(level, difficulty, n), "start")
	for slot in s.seats:
		if slot in ai_slots:
			ok(s.seats[slot].deployed, "AI deployed its own candidates")
			continue
		var offered: Array = s.view(slot).setup.map(func(c): return c.key)
		ok(offered.size() == 4, "four private candidates")
		var picks := offered.slice(0, 2)
		if not preferred.is_empty():
			var suit: String = s.game.team_char(preferred, slot).def.suit
			var others := offered.filter(func(k): return s.game.team_char(k, slot).def.suit != suit)
			ok(preferred in offered and not others.is_empty(), "seed offers requested pair for seat %d" % slot)
			picks = [preferred, others[0]]
		ok(s.deploy(slot, picks), "deploy two offered operators for seat %d" % slot)
	ok(s.stage == "planning" and s.game.round == 1, "all seats deployed before round one")
	return s

func packet(s: Session, slot: int, method: String, args := {}) -> Dictionary:
	_id += 1
	return {"op":"battle_input", "method":method, "args":args, "round_id":s.game.round,
		"turn_id":s.turn_id, "choice_revision":s.choice_revision, "action_id":str(_id)}

func input(s: Session, slot: int, method: String, args := {}) -> String:
	return s.handle(slot, packet(s, slot, method, args))

func card(r: int, suit: String) -> Dictionary:
	return Game.make_card({"r":r,"suit":suit})

func play(s: Session, slot: int, c: Dictionary) -> String:
	return input(s, slot, "play_card", {"card_id":c.id})

func act(s: Session, slot: int, kind: String) -> String:
	return input(s, slot, "do_action", {"kind":kind})

func drain_round(s: Session) -> void:
	var round_id := s.game.round
	for _i in 350:
		if s.stage == "over" or s.game.round != round_id:
			return
		s.advance()
	ok(false, "round did not finish (%s, %s)" % [s.stage, s.blocked_reason])

func physical_ids(s: Session) -> Array:
	var cards := s.game.draw_deck + s.game.discard
	for hand in s.hands.values():
		cards.append_array(hand)
	var ids := cards.map(func(c): return c.id)
	ids.sort()
	return ids

func skip_dispatch(s: Session, slot: int) -> void:
	for i in 12:
		if s.game.pending == null or s.game.pending.type != "action":
			return
		if act(s, slot, "skip") != "":
			ok(false, "legal dispatch skip")
			return
	ok(false, "dispatch chain exceeded expected length")

func ordered_actions() -> bool:
	var s := make(1, "easy", 3, 5, [], "melan")
	var g := s.game
	var actor: Dictionary = g.team_char("melan", 1)
	var target: Dictionary = g.spawn_enemy("slug", actor.pos)
	target.hp = 1
	target.shield = 0
	var first: Dictionary = s.hands[1][0]
	var second: Dictionary = s.hands[1][1]
	first.suit = actor.def.suit
	second.suit = actor.def.suit
	g.discard.back().suit = first.suit
	var ids := physical_ids(s)
	ok(ids.size() == Game.build_deck().size() * 3 and ids.size() == ids.reduce(func(seen, id): seen[id] = true; return seen, {}).size(), "unique physical cards across the three scaled decks")
	var early := packet(s, 2, "end_play_phase")
	ok(s.handle(2, early) != "" and not s.seats[2].ended, "non-current end rejected")
	var missing := packet(s, 1, "play_card", {"card_id":first.id})
	missing.erase("turn_id")
	ok(s.handle(1, missing) != "" and s.hands[1].has(first), "every battle input needs the personal turn")
	ok(play(s, 1, s.hands[2][0]) != "", "foreign card rejected")
	var request := packet(s, 1, "play_card", {"card_id":first.id})
	ok(s.handle(1, request) == "" and s.handle(1, request) == "" and g.discard.back().id == first.id and g.discard.count(g.discard.back()) == 1, "play commits immediately and retries once")
	var conflict := request.duplicate(true)
	conflict.args.card_id = second.id
	ok(s.handle(1, conflict) != "" and s.hands[1].has(second), "same request identity cannot be rebound")
	var prior := s.choice_revision
	ok(act(s, 1, "attack") == "" and g.pending.type == "attackTarget", "attacker waits for target")
	ok(s.view(1).battle.pending.type == "attackTarget" and s.view(2).battle.pending == null and s.view(2).battle.teammate_actor == actor.key, "owner input and teammate locator")
	ok(play(s, 1, second) != "" and input(s, 1, "end_play_phase") != "" and act(s, 2, "skip") != "", "pending choice prevents another play, end and foreign choice")
	var stale := packet(s, 1, "choose_attack_target", {"enemy_uid":target.uid})
	stale.choice_revision = prior
	ok(s.handle(1, stale) != "" and target.hp == 1, "stale target rejected")
	var kill := packet(s, 1, "choose_attack_target", {"enemy_uid":target.uid})
	ok(s.handle(1, kill) == "" and s.handle(1, kill) == "" and not g.enemies.has(target), "single attack settlement")
	if s.view(1).battle.modal != null:
		ok(input(s, 1, "auto_assign_upgrades") == "", "killer allocates park reward")
	skip_dispatch(s, 1)
	ok(play(s, 1, second) == "", "same seat can play again")
	skip_dispatch(s, 1)
	var end := packet(s, 1, "end_play_phase")
	ok(s.handle(1, end) == "" and s.handle(1, end) == "" and s.current_slot == 2, "end retry after handoff")
	early.action_id += "-late"
	ok(s.handle(2, early) != "" and not s.seats[2].ended, "a queued network packet cannot act after handoff")
	ok(physical_ids(s) == ids, "two settled cards and handoff conserve physical IDs")
	return true

func pause_and_reconnect() -> bool:
	var s := make(1, "easy", 2, 41)
	s.tick_offline(1000)
	s.offline(2, 3000)
	ok(s.view().remaining_ms == 18000 and s.reconnect(2, 4000) and s.view().remaining_ms == 17000, "other seat's connection does not reset current clock")
	ok(input(s, 1, "end_play_phase") == "", "hand off to guest")
	var turn := s.turn_id
	var actor: Dictionary = s.game.frontline_roles()[0]
	var c: Dictionary = s.hands[2][0]
	c.suit = actor.def.suit
	s.game.discard.back().suit = c.suit
	var target: Dictionary = s.game.spawn_enemy("longmen_patrol", actor.pos)
	target.shield = 0
	ok(play(s, 2, c) == "" and act(s, 2, "attack") == "", "guest has accepted card and attack")
	ok(not s.set_presentation_blocked(1, turn, true, 5000) and not s.set_presentation_blocked(2, turn-1, true, 5000), "ignore viewer and stale presentation reports")
	ok(s.set_presentation_blocked(2, turn, true, 17000) and s.remaining_ms == 7000 and not s.view().timer_running, "guest blocked at seven seconds")
	s.tick_offline(37000)
	ok(not s.set_presentation_blocked(1, turn, false, 37000) and s.remaining_ms == 7000 and input(s, 2, "choose_attack_target", {"enemy_uid":target.uid}) != "", "host animation cannot resume guest")
	ok(s.set_presentation_blocked(2, turn, false, 38000) and s.remaining_ms == 7000 and s.view().timer_running, "resume seven seconds")
	var invalid := packet(s, 2, "choose_attack_target", {"enemy_uid":-999})
	s.tick_offline(39000)
	ok(s.handle(2, invalid) != "" and s.remaining_ms == 6000, "invalid target does not refill")
	var hit := packet(s, 2, "choose_attack_target", {"enemy_uid":target.uid})
	ok(s.handle(2, hit) == "" and s.remaining_ms == 20000, "accepted target refills")
	var hp: int = target.hp
	s.tick_offline(43000)
	ok(s.handle(2, hit) == "" and s.remaining_ms == 16000 and target.hp == hp, "accepted retry does not hit or refill")
	s.offline(2, 47000)
	s.offline(2, 53000)
	ok(s.reconnect(2, 55000) and s.remaining_ms == 4000, "connection churn consumes original remainder")
	s.offline(2, 56000)
	ok(not s.tick_offline(58999) and s.remaining_ms == 1 and s.tick_offline(59000), "timeout exactly at zero")
	ok(not s.seats[2].ai and s.seats[2].takeover and not s.seats[2].online and not s.view(2).timer_running, "offline owner retained under takeover")
	ok(s.reconnect(2, 61000) and s.view(2).can_stop_auto and not s.view(1).can_stop_auto, "returning owner can stop auto")
	var stop := packet(s, 2, "")
	stop.op = "stop_auto"
	stop.auto_id = s.view(2).auto_id
	ok(s.handle(2, stop) == "" and s.remaining_ms == 20000 and not s.seats[2].takeover, "stop restores current clock")
	s.tick_offline(63000)
	ok(s.handle(2, stop) == "" and s.remaining_ms == 18000, "stop retry cannot refill")
	var late_stop := stop.duplicate(true)
	late_stop.action_id += "-late"
	var expired := packet(s, 2, "end_play_phase")
	var unpaid := s.hands[2].duplicate(true) as Array
	ok(s.tick_offline(81000) and s.seats[2].takeover and s.seats[2].auto_id == stop.auto_id + 1, "second takeover in the same personal turn")
	ok(s.handle(2, stop) == "" and s.handle(2, late_stop) != "" and s.seats[2].takeover and s.remaining_ms == 0, "receipt replay and delayed first-generation stop cannot undo second takeover")
	var fresh := {"op":"stop_auto", "round_id":s.game.round, "auto_id":s.view(2).auto_id, "action_id":"second-stop"}
	ok(s.handle(2, fresh) == "" and s.remaining_ms == 20000, "owner can reclaim second takeover")
	s.tick_offline(83000)
	ok(s.handle(2, expired) != "" and s.remaining_ms == 18000 and s.current_slot == 2 and s.hands[2] == unpaid, "input created before expiry cannot revive after reclaim")
	return true

func ai_decision_boundaries() -> bool:
	for stop_at in ["play", "target", "hit", "ended", "permanent"]:
		var s := make(2, "easy", 2, 2, [2] if stop_at == "permanent" else [])
		var slot := 2 if stop_at == "permanent" else 1
		if slot == 2:
			ok(input(s, 1, "end_play_phase") == "", "give permanent AI its turn")
		else:
			s.tick_offline(1000)
			s.tick_offline(21000)
		var g := s.game
		var actor: Dictionary = g.frontline_roles()[0]
		g.enemies.clear()
		var target: Dictionary = g.spawn_enemy("longmen_patrol", actor.pos)
		target.hp = 1
		target.shield = 0
		s.hands[slot].clear()
		var c := card(6, actor.def.suit)
		s.hands[slot].append(c)
		g.discard.back().suit = c.suit
		var stop := packet(s, slot, "")
		stop.op = "stop_auto"
		stop.auto_id = s.view(slot).auto_id
		s.advance()
		ok(g.pending != null and g.pending.type == "action" and s.hands[slot].is_empty() and g.enemies.has(target), "one AI play per advance: " + stop_at)
		if stop_at == "play":
			ok(s.handle(slot, stop) == "" and act(s, slot, "attack") == "", "human chooses action after AI play")
		else:
			s.advance()
		ok(g.pending != null and g.pending.type == "attackTarget" and g.enemies.has(target), "attack choice precedes targeting: " + stop_at)
		if stop_at == "target":
			ok(s.handle(slot, stop) == "", "stop before target")
		if stop_at in ["play", "target"]:
			var hit := packet(s, slot, "choose_attack_target", {"enemy_uid":target.uid})
			ok(s.handle(slot, hit) == "" and s.handle(slot, hit) == "", "human completes pending target once")
		else:
			s.advance()
			if stop_at == "hit":
				ok(s.handle(slot, stop) == "", "stop after target")
		ok(not g.enemies.has(target) and g.discard.filter(func(x): return x.id == c.id).size() == 1 and s.events.filter(func(e): return e.kind == "kill").size() == 1, "single card and kill across controller change")
		if stop_at == "permanent":
			ok(not s.view(slot).can_stop_auto and s.handle(slot, stop) != "", "permanent AI cannot be reclaimed")
		if stop_at == "ended":
			for i in 12:
				if s.current_slot != slot:
					break
				s.advance()
			ok(s.current_slot == 2 and s.seats[1].ended and s.handle(1, stop) == "" and s.current_slot == 2, "stop after handoff preserves next seat")
	return true

func cross_round_reclaim() -> bool:
	var s := make(1, "easy", 2, 41)
	s.tick_offline(1000)
	s.offline(2, 1000)
	s.tick_offline(16000)
	ok(input(s, 1, "end_play_phase") == "" and s.current_slot == 2 and s.remaining_ms == Session.TURN_MS, "absent seat gets full twenty seconds only when its turn opens")
	s.tick_offline(35999)
	ok(s.remaining_ms == 1 and not s.seats[2].takeover and s.tick_offline(36000), "waiting before own turn did not consume time")
	ok(s.reconnect(2, 36000), "returning human owns the offline seat")
	var stop := {"op":"stop_auto", "action_id":"reclaim-prior-round", "round_id":s.game.round, "auto_id":s.view(2).auto_id}
	s.hands[2].clear()
	s.advance()
	drain_round(s)
	ok(s.current_slot == 1 and s.game.round == 2 and s.seats[2].takeover and s.view(2).can_stop_auto, "automation persists across enemy turn and batch deal")
	s.tick_offline(39000)
	var hand := s.view(2).hand as Array
	ok(s.handle(2, stop) == "" and s.handle(2, stop) == "" and not s.seats[2].takeover, "stop for same generation can arrive after next round starts")
	ok(s.current_slot == 1 and s.remaining_ms == 17000 and s.hands[2] == hand, "off-turn reclaim neither refills current clock nor redraws")
	ok(input(s, 1, "end_play_phase") == "" and s.current_slot == 2 and s.remaining_ms == 20000 and s.view(2).timer_running, "fresh personal turn returns to owner")
	return true

func ai_multi_target_boundary() -> bool:
	var s := make(2, "easy", 2, 5)
	var g := s.game
	var platinum: Dictionary = g.team_char("platinum")
	if not platinum.on_field:
		g.recruit(platinum.key)
	platinum._active.a4 = true
	g.enemies.clear()
	var a: Dictionary = g.spawn_enemy("longmen_patrol", platinum.pos)
	var b: Dictionary = g.spawn_enemy("longmen_patrol", platinum.pos)
	a.hp = 30
	b.hp = 30
	g.pending = g._attack_choice(platinum, [a,b])
	s.tick_offline(0)
	s.tick_offline(20000)
	s.advance()
	ok(g.pending.type == "attackMulti" and g.pending.picked == [a.uid] and a.hp == 30 and b.hp == 30, "AI selects one target without confirming")
	s.advance()
	ok(g.pending.picked == [a.uid,b.uid] and a.hp == 30 and b.hp == 30, "AI selects second target on another advance")
	var stop := {"op":"stop_auto", "action_id":"multi-stop", "round_id":g.round, "auto_id":s.view(1).auto_id}
	ok(s.handle(1, stop) == "" and input(s, 1, "confirm_multi_attack") == "" and a.hp < 30 and b.hp < 30, "human can confirm already selected targets after reclaim")
	return true

func discard_limits_and_banner() -> bool:
	var s := make(1, "easy", 2, 32)
	var g := s.game
	var actor: Dictionary = g.frontline_roles()[0]
	var prior_number := g.presentation_event_seq
	var ability: Dictionary = actor.def.abilities[0]
	g.ability_activated.emit(actor, ability)
	g._fx("move", actor)
	ok(Session.VERSION == 10 and s.events[-2].kind == "ability_banner" and s.events[-2].ability_data == ability and s.events[-2].number == prior_number + 1 and s.events[-1].number == prior_number + 2, "protocol 10 retains ordered presentations")
	while s.hands[1].size() < Game.HAND_LIMIT + 2:
		s.hands[1].append(g.draw_card())
	var ids := physical_ids(s)
	ok(input(s, 1, "end_play_phase") == "" and s.current_slot == 1 and s.view(1).battle.phase == "discard" and s.view(2).battle.phase != "discard", "only ending seat discards before handoff")
	s.tick_offline(1000)
	s.tick_offline(16000)
	ok(s.view(1).timer_running and s.remaining_ms == 5000, "human overflow discard consumes active time")
	var request := packet(s, 1, "discard_card", {"card_id":s.hands[1][0].id})
	ok(s.handle(2, request) != "" and s.handle(1, request) == "" and s.handle(1, request) == "" and s.hands[1].size() == Game.HAND_LIMIT+1, "owner's manual discard is idempotent")
	ok(s.remaining_ms == 20000, "valid discard refills")
	s.tick_offline(20000)
	ok(s.handle(1, request) == "" and s.remaining_ms == 16000, "duplicate discard keeps original countdown")
	ok(input(s, 1, "discard_card", {"card_id":s.hands[1][0].id}) == "" and s.current_slot == 2 and physical_ids(s) == ids, "eighth card retained, handoff and physical conservation")
	return true

func wild_and_reshuffle() -> bool:
	var s := make(1, "easy", 2, 2, [], "fang")
	var g := s.game
	var fang: Dictionary = g.team_char("fang", 1)
	fang._active["a1"] = true
	var wild := card(5, "D")
	s.hands[1].assign([wild])
	g.discard = [card(1, "C")]
	ok(input(s, 1, "use_command", {"char_key":fang.key,"ability_key":"a1"}) == "" and g.pending.type == "wildPick", "private Fang command choice")
	ok(input(s, 1, "pick_wild_card", {"card_id":wild.id}) == "" and g.discard.back().usedAs == "C" and g.discard.back().suit == "D", "physical wild card and effective suit")
	skip_dispatch(s, 1)
	var other := card(3, "C")
	s.hands[1].append(other)
	ok(play(s, 1, other) == "", "club can respond to the physical diamond played as club")
	skip_dispatch(s, 1)
	var second: Array = s.hands[2].duplicate(true)
	var ids := physical_ids(s)
	g.discard.append_array(g.draw_deck)
	g.draw_deck.clear()
	var top_id: int = g.discard.back().id
	g.draw(2)
	ok(s.hands[1].size() == 2 and s.hands[2] == second and g.discard.back().id == top_id and physical_ids(s) == ids, "reward draw reshuffles actual shared cards and preserves top")
	return true

func round_start_choice() -> bool:
	var s := make(1, "easy", 2, 41)
	var g := s.game
	var snake: Dictionary = g.team_char("snakek", 2)
	if not snake.on_field:
		g.set_coop_team(2)
		g.recruit(snake.key, g.coop_spawn(2))
		g.set_coop_team(1)
	snake._active.a3 = true
	snake._active.a5 = true
	var chen: Dictionary = g.team_char("chen", 2)
	if not chen.on_field:
		g.set_coop_team(2)
		g.recruit(chen.key, g.coop_spawn(2))
		g.set_coop_team(1)
	chen.flags.chenA4 = g.round
	ok(input(s, 1, "end_play_phase") == "" and input(s, 2, "end_play_phase") == "", "complete round one")
	drain_round(s)
	ok(s.current_slot == 1 and s.view(2).battle.pending == null and snake.shield >= 4 and g.pending == null, "shield gained immediately, later seat cannot see its pending input")
	ok(s.round_draws[1] == {"base":4, "extra":0} and s.round_draws[2] == {"base":4, "extra":1}, "round draw counts distinguish Chen's bonus")
	for i in 2:
		var c: Dictionary = s.hands[1][0]
		c.rank = g.discard.back().rank
		ok(play(s, 1, c) == "", "first seat plays while later seat has round-start choice")
		skip_dispatch(s, 1)
	ok(input(s, 1, "end_play_phase") == "" and s.current_slot == 2 and g.pending != null and g.pending.type == "shieldPick", "deferred round-start input appears on handoff")
	ok(input(s, 2, "choose_shield_char", {"char_key":chen.key}) == "" and chen.shield >= 4 and s.current_slot == 2, "owner resolves and continues")
	return true

func contribution_timing() -> bool:
	for finish_early in [false, true]:
		var s := make(2, "easy", 3, 5)
		var g := s.game
		ok(input(s, 1, "end_play_phase") == "", "first player ends before another player completes cooperation")
		var task := {"id":"cooperative-timing", "need":3, "completed":1, "contributors":[1,2,3]}
		g._award_contributors(task)
		var receipts := g.coop_reward_receipts.duplicate(true)
		g._award_contributors(task)
		ok(g.coop_reward_receipts == receipts and receipts.size() == 3 and g.coop_rewards.values().all(func(cards): return cards.size() == 5), "original receipts prevent duplicate awards")
		ok(s.view(2).battle.pending_upgrades.size() == 5 and s.view(1).battle.modal == null and s.view(3).battle.modal == null, "only completing current seat can allocate")
		var receipt := packet(s, 2, "auto_assign_upgrades")
		ok(s.handle(2, receipt) == "" and s.handle(2, receipt) == "" and not g.coop_rewards.has(2), "allocated once")
		if finish_early:
			var actor: Dictionary = g.frontline_roles()[0]
			var boss: Dictionary = g.spawn_enemy("longmen_patrol", actor.pos, true, "", true)
			boss.hp = 1
			boss.shield = 0
			var c: Dictionary = s.hands[2][0]
			c.suit = actor.def.suit
			g.discard.back().suit = c.suit
			ok(play(s, 2, c) == "" and act(s, 2, "attack") == "" and input(s, 2, "choose_attack_target", {"enemy_uid":boss.uid}) == "" and g.level_won, "regular attack ends match while receipts remain")
			ok(s.stage == "settlement" and s.current_slot == 1 and s.view(1).battle.pending_upgrades.size() == 5 and s.view(3).battle.modal == null, "next owner can collect after victory")
			s.offline(1, 1000)
			ok(s.tick_offline(21000), "settlement owner timed out")
			s.advance()
			ok(s.current_slot == 1 and g.coop_rewards[1].size() == 4, "one settlement card per AI advance")
			ok(s.reconnect(1, 22000) and s.view(1).can_stop_auto, "settlement owner reconnects after one AI allocation")
			var stop := {"op":"stop_auto", "action_id":"settle-stop", "auto_id":s.view(1).auto_id, "round_id":g.round}
			ok(s.handle(1, stop) == "" and input(s, 1, "auto_assign_upgrades") == "" and s.current_slot == 3, "remaining four cards allocated by owner in settlement")
		else:
			ok(input(s, 2, "end_play_phase") == "" and s.current_slot == 3 and s.view(3).battle.pending_upgrades.size() == 5, "later seat allocates this round")
		var request := packet(s, 3, "auto_assign_upgrades")
		ok(s.handle(3, request) == "" and s.handle(3, request) == "", "seat three claims once")
		if finish_early:
			ok(s.stage == "over" and g.coop_rewards.is_empty() and g.coop_reward_receipts == receipts, "settlement closes after all outstanding awards")
		else:
			ok(input(s, 3, "end_play_phase") == "", "enemy phase proceeds despite first seat's unallocated award")
			drain_round(s)
			ok(g.round == 2 and s.view(1).battle.pending_upgrades.size() == 5 and input(s, 1, "auto_assign_upgrades") == "" and g.coop_rewards.is_empty(), "first seat allocates at next personal turn")
	return true

func end_pulse_reward() -> bool:
	var s := make(1, "easy", 2, 41)
	var g := s.game
	var way: Dictionary = g.team_char("wayfarer", 1)
	g.recruit(way.key)
	way.upgrade.assign([g._make({"r":1})])
	g.refresh_char(way)
	g.pending = {"type":"action", "char":way}
	g.do_action("tactic")
	g.choose_tactic("a1")
	ok(g.choose_engine_cell(way.pos.y, way.pos.x), "owner places engine")
	g.enemies.clear()
	var enemy: Dictionary = g.spawn_enemy("slug", way.pos)
	enemy.hp = 1
	var end := packet(s, 1, "end_play_phase")
	ok(s.handle(1, end) == "" and s.handle(1, end) == "" and s.current_slot == 1 and s.seats[1].ended, "new drop holds handoff after personal end")
	var engine: Dictionary = g._floating_engines().front()
	ok(engine.engine_age == 1 and s.view(1).battle.pending_upgrades.size() == 2 and s.view(2).battle.modal == null, "pulse produces private reward once")
	var ids: Array = g.coop_rewards[1].map(func(item): return item.card.id)
	for id in ids:
		ok(input(s, 1, "assign_upgrade", {"char_key":way.key}) == "" and way.upgrade.filter(func(c): return c.id == id).size() == 1, "owner receives exact drop card")
	ok(engine.engine_age == 1 and s.current_slot == 2 and s.enemy_rounds == 0, "last drop hands off without another pulse")
	return true

func settlement_ai_and_offline() -> bool:
	var s := make(2, "easy", 3, 2, [3])
	var g := s.game
	g._award_contributors({"id":"final-awards", "need":2, "completed":1, "contributors":[2,3]})
	# A single attack chain can give an ordinary upgrade and win before a
	# regular upgrade modal can be answered.
	g.gain_upgrade_cards(1, "extra in winning action")
	var normal_id: int = g.pending_upgrades[0].card.id
	var boss: Dictionary = g.spawn_enemy("longmen_patrol", g.coop_spawn(1), true, "", true)
	g.kill_enemy(boss, g.frontline_roles()[0])
	s.advance()
	ok(s.stage == "settlement" and s.current_slot == 1 and g.coop_rewards[1][0].card.id == normal_id, "carry regular upgrade together with outstanding contributions")
	ok(input(s, 1, "auto_assign_upgrades") == "" and s.current_slot == 2, "first recipient hands off settlement")
	s.offline(2, 1000)
	ok(s.tick_offline(21000) and not s.seats[2].online, "offline recipient stays offline while AI claims")
	for slot in [2, 3]:
		var pending: Array = g.coop_rewards[slot].map(func(item): return item.card.id)
		for index in pending.size():
			ok(s.current_slot == slot and g.coop_rewards[slot].size() == pending.size()-index, "allocate one upgrade per advance")
			s.advance()
		var ids := []
		for c in g.team_chars(slot):
			ids.append_array(c.upgrade.map(func(card): return card.id))
		ok(pending.all(func(id): return ids.count(id) == 1), "all physical reward cards received exactly once by this seat")
	ok(s.stage == "over" and s.current_slot == 0 and s.remaining_ms == 0 and not s.view(1).timer_running and s.enemy_rounds == 0, "offline and permanent AI complete terminal settlement")
	return true

func longmen_landing_task_sites() -> bool:
	var visited := []
	for run_seed in [0, 1, 2, 3]:
		for count in range(1, 5):
			var s := make(2, "easy", count, run_seed, range(1, count + 1))
			var g := s.game
			if count == 1:
				visited.append(g.landing_pos)
			var ids := {}
			for slot in g.coop_slots:
				var spawn := g.coop_spawn(slot)
				var start: Dictionary = g.room_of(spawn)
				ok(start.recruit and not start.get("locked", false) and start.region == slot - 1, "legal regional landing")
				var contributions := 0
				var modules := 0
				for room in g.rooms:
					if room.region != start.region:
						continue
					for task in room.tasks:
						match task.get("coop_kind", ""):
							"contribution": contributions += 1
							"module": modules += 1
							_: continue
						ok(not ids.has(task.id) and g.distance(spawn, room) < Game.UNREACHABLE,
							"regional task unique and reachable from seeded landing")
						ids[task.id] = true
				ok(modules == 1 and contributions == int(count > 1), "regional task counts")
	var sites: Array = GameData.DATA.LEVELS["2"].landingSites
	ok(visited.size() == sites.size() and sites.all(func(site): return site in visited), "all Longmen landing sites exercised")
	return true

func regional_contributions() -> bool:
	var requirements := {}
	for level in [1, 2]:
		for region in 4:
			var s := make(level, "easy", 4, 402)
			var g := s.game
			var hands_before := s.hands.duplicate(true)
			g.core_hp -= 5
			var hp_before := g.core_hp
			var found := 0
			for room in g.rooms:
				if room.region != region:
					continue
				for task in room.tasks:
					if task.get("coop_kind") != "contribution":
						continue
					found += 1
					var need: int = task.need
					requirements[need] = true
					var contributors := range(1, need + 1)
					for slot in contributors:
						g.set_coop_team(slot)
						var actor: Dictionary = g.frontline_roles()[0]
						var partner: Dictionary = g.frontline_roles()[1]
						actor.pos = {"x":room.x, "y":room.y}
						partner.pos = actor.pos.duplicate()
						g.occupy_task(actor, task.id)
						g.occupy_task(partner, task.id)
						ok(task.progress == slot and task.contributors == contributors.slice(0, slot), "one contribution per seat per task")
						if slot < need:
							ok(not task.done and g.coop_reward_receipts.is_empty(), "no payout before K")
					ok(task.done and task.completed == 1 and g.coop_reward_receipts.size() == need, "one completion and one receipt per contributor")
					for slot in s.seats:
						var awards: Array = s.view(slot).battle.pending_upgrades
						ok(awards.size() == (need + 2 if slot == s.current_slot and slot in contributors else 0) and g.coop_rewards.get(slot, []).size() == (need + 2 if slot in contributors else 0), "only contributors see their own K+2 upgrades")
					ok(s.hands == hands_before and g.core_hp == hp_before, "regional reward preserves dispatch hands and core")
			ok(found == 1, "one contribution task in each region")
	ok([2, 3, 4].all(func(k): return requirements.has(k)), "seed exercises K=2, 3 and 4")
	return true

func independent_setup() -> bool:
	var s := Session.new()
	var guest_roster := Rules.DEFAULT_ROSTER.duplicate()
	guest_roster[0] = "chen"
	ok(s.add_seat(1, "主机") and s.add_seat(2, "来宾") and s.set_roster(1, Rules.DEFAULT_ROSTER), "host confirms own roster")
	ok(not s.start(1, "easy", 3) and s.stage == "lobby", "guest confirmation is required")
	ok(s.set_roster(2, guest_roster) and not s.start(0, "easy", 3) and s.start(2, "easy", 3), "two ready seats enter Longmen and training stays solo")
	var host_offer: Array = s.view(1).setup.map(func(c): return c.key)
	var guest_offer: Array = s.view(2).setup.map(func(c): return c.key)
	ok(host_offer.size() == 4 and guest_offer.size() == 4 and host_offer != guest_offer, "seed supplies distinct private offers")
	var picks := host_offer.slice(0, 2)
	ok(s.deploy(1, picks) and s.deploy(1, picks) and s.stage == "setup" and s.hands[1].is_empty(), "host retry cannot start the guest turn or deal early")
	ok(s.view(1).setup.is_empty() and s.view(2).setup.map(func(c): return c.key) == guest_offer, "guest keeps original offer after host picks")
	ok(s.deploy(2, guest_offer.slice(0, 2)) and s.stage == "planning", "last seat starts round one")
	var dealt := s.hands.duplicate(true)
	ok(s.deploy(2, guest_offer.slice(0, 2)) and s.game.round == 1 and s.hands == dealt, "repeat last deployment cannot deal twice")
	return true

func scale_and_simulate(seeds := SIM_SEEDS) -> bool:
	for level in [1, 2]:
		for count in range(1, 5):
			for difficulty in Game.DIFFICULTIES:
				var rows := []
				for run_seed in seeds:
					var s := make(level, difficulty, count, run_seed, range(1, count + 1))
					var g := s.game
					var solo := Game.new()
					solo.set_level(level, run_seed, difficulty)
					ok(g.core_hp == solo.core_hp * count and g.core_max == solo.core_max * count, "one scaled core")
					ok(g.enemies.size() == solo.enemies.size() * count, "template encounter copied per region")
					for region in count:
						for i in solo.enemies.size():
							var e: Dictionary = g.enemies[region * solo.enemies.size() + i]
							var base: Dictionary = solo.enemies[i]
							ok(e.region == region and e.def == base.def and e.hp == base.hp and e.atkEff == base.atkEff, "single-player enemy stats in each copy")
					for _round in 30:
						if s.stage == "over":
							break
						drain_round(s)
					ok(s.stage == "over" and (g.level_won or g.game_over), "campaign reaches win/loss with stock engine")
					ok(g.core_hp >= 0 and not (s.stage == "planning" and g.core_hp == 0), "no dead core/planning state")
					rows.append({"seed":run_seed, "round":g.round, "result":"win" if g.level_won else "loss",
						"core":g.core_hp, "kills":g._rewarded_enemies.size(), "enemies_left":g.enemies.size(),
						"tasks_done":g.logs.filter(func(entry): return String(entry.text).ends_with("完成！")).size()})
				print("SIM ", JSON.stringify({"level":level, "seats":count, "difficulty":difficulty, "runs":rows}))
	return true

func replay() -> bool:
	var a := make(2,"normal",3,594,[1, 2, 3])
	var b := make(2,"normal",3,594,[1, 2, 3])
	# These two authorities replay the same logical match.
	b.game.presentation_run_id = a.game.presentation_run_id
	for _i in 7:
		ok(a.view() == b.view(), "identical seeded authority snapshot")
		if a.stage == "over":
			break
		drain_round(a)
		drain_round(b)
		ok(a.events == b.events, "identical authoritative event stream")
	return true

func consecutive_human_rounds() -> bool:
	for count in [2, 4]:
		var s := make(1, "easy", count, 3, [2, 4] if count == 4 else [])
		var expected_turn := 0
		for round_id in range(1, 3):
			var batch := s.round_draws.duplicate(true)
			for slot in s.game.coop_slots:
				expected_turn += 1
				ok(s.current_slot == slot and s.turn_id == expected_turn and s.game.round == round_id, "sequential personal turn")
				ok(batch[slot].base == 4 and s.view(slot).round_draws == batch, "public count for all seats")
				if slot == 1:
					for other in s.game.coop_slots:
						ok(s.view(other).battle.hand == s.hands[other], "private received hand")
						for hidden in s.hands[other]:
							if other != slot:
								ok(not var_to_str(s.view(slot)).contains(var_to_str(hidden)), "dealt physical card only in its owner's snapshot")
				if s.seats[slot].ai:
					for i in 90:
						if s.current_slot != slot:
							break
						s.advance()
				else:
					if s.game.pending != null and s.game.pending.type == "shieldPick":
						input(s, slot, "skip_choice")
					ok(input(s, slot, "end_play_phase") == "", "human end")
					while s.current_slot == slot and s.hands[slot].size() > Game.HAND_LIMIT:
						ok(input(s, slot, "discard_card", {"card_id":s.hands[slot][0].id}) == "", "human discard")
			ok(s.stage == "enemy" and s.enemy_rounds == round_id, "one enemy phase after last slot")
			drain_round(s)
	return true

func _run() -> void:
	var cases := [independent_setup, ordered_actions, pause_and_reconnect, ai_decision_boundaries, cross_round_reclaim, ai_multi_target_boundary, discard_limits_and_banner,
		wild_and_reshuffle, round_start_choice, contribution_timing, end_pulse_reward, settlement_ai_and_offline, longmen_landing_task_sites, regional_contributions, consecutive_human_rounds, replay]
	var args := OS.get_cmdline_user_args()
	if args.size() == 1 and args[0].begins_with("--sim-seed="):
		var raw_seed := args[0].trim_prefix("--sim-seed=")
		if not raw_seed.is_valid_int() or int(raw_seed) not in SIM_SEEDS:
			printerr("Expected a simulation seed from ", SIM_SEEDS)
			quit(1)
			return
		cases = [scale_and_simulate.bind([int(raw_seed)])]
	elif not args.has("--core-only"):
		cases.append(scale_and_simulate)
	for test in cases:
		var before := checks
		ok(test.call() == true, "%s completed" % test.get_method())
		print("CASE ", test.get_method(), " checks=", checks - before)
	print("CoopSession: %d checks, %d failed" % [checks, failures])
	quit(int(failures > 0))
