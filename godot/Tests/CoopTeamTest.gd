extends SceneTree
## Independent teams at the authoritative Game boundary, including sparse seat IDs.

const ROSTER := ["platinum", "wayfarer", "hibisc", "folivo", "fang", "snakek", "chen", "greyy"]
const View := preload("res://Scripts/CoopBattleView.gd")
const Session := preload("res://Scripts/CoopSession.gd")
var checks := 0
var failures := 0

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", label)

func match_game(slots: Array, level := 1, roster: Array = ROSTER) -> Game:
	var g := Game.new()
	g.coop_slots = slots.duplicate()
	g.setup_coop(level, 9641, "normal", slots.size(), roster)
	return g

func recruit(g: Game, key: String) -> Dictionary:
	var c: Dictionary = g.team_char(key)
	g.recruit(c.key)
	return c

func upgrade(g: Game, c: Dictionary, ranks: Array) -> void:
	c.upgrade.clear()
	for i in ranks.size():
		c.upgrade.append(g._make({"r": ranks[i], "suit": Game.SUITS[i % 4]}))
	g.refresh_char(c)

func test_deployment() -> void:
	for level in [1, 2]:
		for slots in [[4], [1, 3], [2, 3, 4], [1, 2, 3, 4]]:
			var g := match_game(slots, level)
			var spawns: Array = []
			check(g.char_by_key.size() == g.chars.size(), "unique unit index %s" % str(slots))
			for slot in slots:
				g.set_coop_team(slot)
				var keys := ROSTER.duplicate()
				if slot == 3:
					keys[0] = "rope"
				g.set_roster(keys)
				var candidates := g.setup_choices.map(func(c): return c.key)
				check(candidates.size() == 4 and g.setup_choices.all(func(c): return c.seat == slot and keys.has(c.def_key)), "four private candidates")
				g.set_roster(keys)
				check(candidates == g.setup_choices.map(func(c): return c.key), "repeat roster preserves candidates")
				var picks := candidates.slice(0, 2)
				check(not g.deploy_coop_team(slot, keys, [picks[0], picks[0]]) and g.front_chars().is_empty(), "duplicate pick is atomic")
				check(g.deploy_coop_team(slot, keys, picks), "legal deployment")
				check(not g.deploy_coop_team(slot, keys, picks), "deployment cannot be replayed")
				var spawn := g.coop_spawn(slot)
				check(not spawns.has(spawn) and g.room_of(spawn).recruit, "distinct legal regional spawn")
				spawns.append(spawn)
				check(g.frontline_roles().size() == 2 and g.front_chars().all(func(c): return c.pos == spawn), "two units on own spawn")
			check(g.chars.filter(func(c): return c.on_field).size() == 2 * slots.size(), "all teams remain on board")
			g.start_round()
			check(g.round == 1 and g.phase == "play", "single round start")

func test_session_deployment() -> void:
	var session := Session.new()
	session.add_seat(1, "甲")
	session.add_seat(3, "乙")
	session.add_seat(4, "AI", true)
	check(session.set_roster(1, ROSTER) and session.set_roster(3, ROSTER), "two human seats submit valid rosters")
	check(session.start(2, "normal", 9641), "session starts with two humans and AI")
	var g := session.game
	check(g.coop_slots == [1, 3, 4] and g.team_chars(4).filter(func(c): return c.on_field).size() == 2, "AI deploys into its assigned seat")
	for slot in [1, 3]:
		var choices: Array = g.coop_team_state(slot).setup_choices
		var view := session.view(slot)
		var offered: Array = view.setup.map(func(c): return c.key)
		check(offered == choices.map(func(c): return c.def_key) and view.battle.setup_keys == choices.map(func(c): return c.key), "session sends this seat's definition keys and matching battle instances")
		var invalid_pick: Array = ROSTER.filter(func(k): return not offered.has(k)).slice(0, 2)
		check(not session.deploy(slot, invalid_pick), "session rejects roster members outside the offer")
		check(session.deploy(slot, offered.slice(0, 2)), "session deploys validated definition keys")
	check(g.round == 1 and session.stage == "planning" and session.current_slot == 1 and g.chars.filter(func(c): return c.on_field).size() == 6, "first seat opens after every deployment")
	check(session.hands.values().all(func(cards): return cards.size() == Game.ROUND_DRAW), "session hands receive one common-deck draw per seat")

func test_duplicate_operators() -> void:
	var g := match_game([1, 3])
	var p := recruit(g, "platinum")
	var h := recruit(g, "hibisc")
	g.set_coop_team(3)
	var other := recruit(g, "platinum")
	var other_h := recruit(g, "hibisc")
	g.move_char(other, p.pos, true)
	g.move_char(other_h, h.pos, true)
	var before: Array = other.upgrade.duplicate(true)
	g.set_coop_team(1)
	upgrade(g, p, [3, 3, 3, 3, 4])
	check(p.def_key == other.def_key and p.key != other.key and p.pos == other.pos, "co-located duplicate operators")
	check(g.shared_upgrade_enabled and is_same(p.upgrade, h.upgrade), "four threes plus a four share own team's zone")
	check(other.upgrade == before and not is_same(other.upgrade, other_h.upgrade), "other platinum keeps its upgrades")
	g.choose_relic("r17")
	g.choose_equip_target(other.key)
	check(g.modal != null and other.equip == null, "foreign equipment target rejected")
	g.choose_equip_target(h.key)
	var equip: Dictionary = h.equip
	check(g.relic_holder(equip).key == h.key and is_same(g.relic_zone(equip), p.upgrade), "equipment attached to owner's instance")
	g.gain_upgrade_cards(2)
	var cards := g.pending_upgrades.duplicate(true)
	g.assign_upgrade(other.key)
	check(g.pending_upgrades == cards, "foreign upgrade assignment preserves reward")
	g.set_coop_team(3)
	check(not g.shared_upgrade_enabled and g.relics.is_empty() and g.modal == null and g.pending_upgrades.is_empty(), "private fields isolated")
	g.choose_relic("r17")
	g.choose_equip_target(other_h.key)
	check(other_h.equip.instance_id != equip.instance_id and other_h.equip.seat == 3, "same equipment definition has separate instance IDs")
	g.phase = "play"
	check(g.resolve_coop_card(g._make({"r": 1, "suit": other.def.suit})), "dispatch from second team")
	check(g.pending.char.key == other.key and g.dispatch_queue.all(func(c): return c.seat == 3) and p.dispatched == 0, "dispatch scoped even on same cell")
	var action = g.pending
	g.set_coop_team(1)
	check(g.modal.type == "upgrade" and g.pending_upgrades == cards and g.pending == null, "resume pending allocation")
	g.auto_assign_upgrades()
	var lamp := g.make_relic(g._relic_def("r9"))
	lamp.activations = 1
	g.relics.append(lamp)
	var expected_atk := g.atk_of(p)
	check(expected_atk > int(p.stats.atk), "first recruit uses its own relic bonus")
	g.set_coop_team(3)
	check(is_same(g.pending, action), "active choice identity survives context switch")
	var remote := View.capture(g, [], {}, false, false, 1)
	var local := View.capture(g, [], {}, true, false, 3)
	var replica := Game.new()
	View.apply(replica, remote)
	check(replica.coop_team == 1 and replica.front_chars().size() == 2 and replica.char_by_key.has(other.key), "snapshot rebuilds private team and public units")
	check(replica.relic_holder(replica.relics.front()).key == h.key, "copied equipment resolves its exact holder")
	check(local.pending.char.key == other.key and remote.pending == null and g.coop_team == 3, "viewer snapshots preserve authority's action")
	check(replica.atk_of(replica.char_by_key[p.key]) == expected_atk, "owner snapshot keeps first-recruit modifier")
	View.apply(replica, local)
	check(replica.atk_of(replica.char_by_key[p.key]) == expected_atk and not replica.has_relic("r9"), "teammate sees final attack value without the owner's relic")

func test_summons_and_capacity() -> void:
	var g := match_game([1, 2, 3], 2)
	var engines: Array = []
	var owners: Array = []
	for slot in [1, 3]:
		g.set_coop_team(slot)
		var w := recruit(g, "wayfarer")
		owners.append(w)
		upgrade(g, w, [6, 6, 6] if slot == 1 else [1])
		g.phase = "dispatch"
		g.pending = {"type": "action", "char": w}
		g.do_action("tactic")
		g.choose_tactic("a1")
		check(g.choose_engine_cell(w.pos.y, w.pos.x), "deploy own engine")
		var engine: Dictionary = g._floating_engines().front()
		check(engine.seat == slot and engine.def_key == "floating_engine" and g.char_by_key.has(engine.key), "dynamic instance identity")
		engines.append(engine)
		var f := recruit(g, "folivo")
		g.run_tactic(f, f.def.abilities[0])
		g.run_tactic(f, f.def.abilities[0])
		var cameras := g._active_cameras()
		check(cameras.size() == 2 and is_same(cameras[0].upgrade, cameras[1].upgrade), "two local cameras share one zone")
		g._recruit_yanyou()
		check(g.team_char("yanyou").on_field and g.frontline_roles().size() == 2, "summons preserve frontline capacity")
	g.set_coop_team(1)
	check(not is_same(g.team_char("camera", 3).upgrade, g.team_char("camera", 1).upgrade), "camera zones isolated across seats")
	var camera: Dictionary = g.team_char("camera")
	g.phase = "play"
	check(g.resolve_coop_card(g._make({"r": 2, "suit": camera.def.suit})), "dispatch physical card matching cameras")
	var dispatched: Array = [g.pending.char] + g.dispatch_queue
	check(dispatched.has(camera) and dispatched.has(g.team_char("camera_2")) and dispatched.all(func(c): return c.seat == 1 and not g.is_floating_engine(c)), "only own matching operators and dispatchable summons")
	while g.pending != null and g.pending.type == "action":
		g.do_action("skip")
	check(engines[0].key != engines[1].key and not g._enemy_targets().has(engines[0]), "engine keys unique and untargetable")
	check(g.floating_engine_profile(3).damage == 1 and g.floating_engine_profile(1).damage == 3, "inspect both engine owners from one seat")
	g.enemies.clear()
	var victims: Array = []
	for w in owners:
		var e: Dictionary = g.spawn_enemy("longmen_patrol", w.pos)
		e.hp = 50
		victims.append(e)
	var kills := []
	g.presentation.connect(func(event):
		if event.kind == "kill":
			kills.append(event))
	var fragile := []
	for owner in owners:
		var target: Dictionary = g.spawn_enemy("longmen_patrol", owner.pos)
		target.hp = 1
		fragile.append(target.uid)
	g.round = 1
	g.phase = "play"
	for slot in g.coop_slots:
		g.set_coop_team(slot)
		check(g.end_coop_personal_turn(slot), "settle seat %d" % slot)
		check(not g.end_coop_personal_turn(slot), "duplicate end rejected for seat %d" % slot)
		var third := int(slot == 3)
		check([engines[0].engine_age, engines[1].engine_age] == [1, third], "pulse count after seat %d" % slot)
		check([victims[0].hp, victims[1].hp] == [47, 50 - third], "pulse damage after seat %d" % slot)
		check(kills.size() == 1 + third, "only current engine can kill after seat %d" % slot)
	g.begin_enemy_turn()
	check(g.phase == "enemy" and [victims[0].hp, victims[1].hp] == [47, 49]
		and [engines[0].engine_age, engines[1].engine_age] == [1, 1], "enemy entry has no second pulse")
	for i in kills.size():
		var credit: Dictionary = kills[i].credit
		check(kills[i].target.uid == fragile[i] and credit.instance == engines[i].key
			and credit.owner == owners[i].key and credit.seat == owners[i].seat, "kill credited to exact engine and Wayfarer")
	print("PULSE hp=", [victims[0].hp, victims[1].hp], " credits=", kills.map(func(e): return e.credit))
	g.set_coop_team(1)
	var expansion := g.make_relic(g._relic_def("r15"))
	expansion.activations = 1
	g.relics.append(expansion)
	check(g.frontline_limit() == 5, "owner expanded")
	g.set_coop_team(3)
	check(g.frontline_limit() == 4, "teammate has base capacity")
	var med := recruit(g, "hibisc")
	recruit(g, "greyy")
	g.open_recruit(8)
	var candidate: String = g.modal.choices.front()
	g.choose_recruit(candidate)
	check(g.modal.type == "retire" and g.modal.fronts.size() == 4, "local full squad opens replacement")
	g.retire_front(owners[0].key)
	check(g.modal.type == "retire" and owners[0].on_field, "foreign retire rejected")
	g.retire_front(med.key)
	check(not med.on_field and g.char_by_key[candidate].on_field and g.char_by_key[candidate].pos == g.coop_spawn(3), "replacement lands in owner's region")

func test_round_effects() -> void:
	var g := match_game([1, 4])
	for slot in g.coop_slots:
		g.set_coop_team(slot)
		var chen := recruit(g, "chen")
		chen.flags.chenA4 = 0
		chen.shield = 1 if slot == 4 else 4
		g.hand_discards_this_round["S"] = true
		g.turn_flags.fangWild = true
	g.start_round()
	var dealt := []
	for slot in g.coop_slots:
		var batch := g.take_coop_round_draw(slot)
		check(batch.size() == 4 and g.take_coop_round_draw(slot).is_empty(), "one four-card batch per seat")
		for card in batch:
			check(not dealt.has(card.id), "unique physical base card")
			dealt.append(card.id)
	check(g.take_prepared_cards(1).is_empty(), "Chen with four shields has no extra card")
	var bonus := g.take_prepared_cards(4)
	check(bonus.size() == 1 and bonus[0].suit == "D" and not dealt.has(bonus[0].id) and g.take_prepared_cards(4).is_empty(), "Chen bonus delivered once to owning seat")
	for slot in g.coop_slots:
		g.set_coop_team(slot)
		check(g.hand_discards_this_round.is_empty() and not g.turn_flags.fangWild, "both teams reset round flags")
		var snake := recruit(g, "snakek")
		snake._active.a5 = true
	var ally: Dictionary = g.team_char("chen", 1)
	g.give_shield(ally, 2)
	check(g.a5_queue.is_empty(), "other seat cannot consume defensive trigger")
	g.set_coop_team(1)
	check(g._open_a5_pick(ally), "recipient's team gets reaction")
	g.choose_shield_char(g.team_char("snakek", 4).key)
	check(g.pending != null, "cannot grant shield to foreign unit")
	g.choose_shield_char(g.team_char("snakek").key)
	check(g.team_char("snakek").shield == 2, "own target receives reaction")

func test_enemy_marks() -> void:
	var g := match_game([2, 4], 2)
	g.enemies.clear()
	g.round = 5
	var a: Dictionary = g.spawn_enemy("longmen_patrol", g.coop_spawn(2))
	var b: Dictionary = g.spawn_enemy("longmen_patrol", g.coop_spawn(4))
	a.hp = 60
	b.hp = 60
	for slot in g.coop_slots:
		g.set_coop_team(slot)
		var greyy := recruit(g, "greyy")
		g.pending = {"type":"tacticEnemy", "char":greyy}
		g.choose_tactic_enemy(a.uid if slot == 2 else b.uid)
	check(a.arc == null and b.arc.seat == 4, "the second operator replaces the only arc on the board")
	g.set_coop_team(2)
	g.damage_enemy(b, 1)
	check(b.arc == null and a.arc.seat == 4 and a.arc.bonus == 1 and g.arc_bonus == 0, "transfer increases only the owning operator's permanent damage")
	g.phase = "play"
	check(g.end_coop_personal_turn(2) and a.hp == 60 and b.hp == 59, "non-owner end leaves arc untouched")
	g.set_coop_team(4)
	check(g.end_coop_personal_turn(4) and a.hp == 58 and a.arc.seat == 4 and a.arc.bonus == 1, "owner end resolves transferred arc")
	g.begin_enemy_turn()
	check(g.phase == "enemy" and a.hp == 58 and b.hp == 59, "enemy phase does not repeat arc damage")
	for slot in g.coop_slots:
		g.set_coop_team(slot)
		var f := recruit(g, "folivo")
		f._active.a3 = true
		var car := recruit(g, "camera")
		g.damage_enemy(a, 1, {"source": car})
		g.damage_enemy(a, 1, {"source": car})
	check(a.vulnerable == 2 and a.folivo_marks.size() == 2, "each summoner may mark the enemy only once per round")

func test_team_effects() -> void:
	var roster := ROSTER.duplicate()
	roster[roster.find("snakek")] = "makiri"
	var g := match_game([1, 3], 1, roster)
	for slot in g.coop_slots:
		g.set_coop_team(slot)
		recruit(g, "hibisc")
		var makiri := recruit(g, "makiri")
		check(g.makiri_first_paid and g.pending_upgrades.size() == 2, "each Makiri receives first activation once")
		g.auto_assign_upgrades()
		g.refresh_char(makiri)
		check(g.pending_upgrades.is_empty(), "refresh cannot mint more activation rewards")
	g.set_coop_team(1)
	var owner: Dictionary = g.team_char("hibisc")
	var other: Dictionary = g.team_char("hibisc", 3)
	g._run_equip_tactic(owner, {"key":"eq_r16"})
	check(g.frontline_roles().all(func(c): return c.buffer == 1) and other.get("buffer", 0) == 0, "equipment buffers only its owner's frontline")
	g.core_hp = 9
	g.run_tactic(owner, {"key":"makiri_shared_heal"})
	check(g.core_hp == 11 and g.makiri_heal_round == g.round, "shared tactic heals the one core exactly once")
	g.set_coop_team(3)
	check(g.makiri_heal_round == -1 and g.used_tactic_types.is_empty(), "teammate still has its own tactic history")
	g.run_tactic(other, {"key":"makiri_shared_heal"})
	check(g.core_hp == 13, "second team can use its own shared heal")

func _initialize() -> void:
	test_deployment()
	test_session_deployment()
	test_duplicate_operators()
	test_summons_and_capacity()
	test_round_effects()
	test_enemy_marks()
	test_team_effects()
	print("CoopTeamTest: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
