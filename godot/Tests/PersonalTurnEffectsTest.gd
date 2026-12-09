extends SceneTree

const Session := preload("res://Scripts/CoopSession.gd")
const Rules := preload("res://Scripts/CoopRules.gd")
const SEED := 24071
var checks := 0
var failures := 0
var finished_cases := 0
var request_id := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func make_game(slots: Array, level := 1) -> Game:
	var g := Game.new()
	g.coop_slots = slots.duplicate()
	g.setup_coop(level, SEED, "easy", slots.size(), Rules.DEFAULT_ROSTER)
	g.enemies.clear()
	return g

func recruit(g: Game, slot: int, key: String) -> Dictionary:
	g.set_coop_team(slot)
	var unit: Dictionary = g.team_char(key)
	g.recruit(unit.key)
	return unit

func place(g: Game, slot: int, ranks: Array, far_from: Dictionary = {}) -> Dictionary:
	var way := recruit(g, slot, "wayfarer")
	if not far_from.is_empty():
		for cell in g.rooms:
			var distance := g.distance(far_from, cell)
			if distance >= 5 and distance < Game.UNREACHABLE:
				way.pos = {"x":cell.x, "y":cell.y}
				break
	way.upgrade.clear()
	for rank in ranks:
		way.upgrade.append(g._make({"r":rank}))
	g.refresh_char(way)
	g.pending = {"type":"action", "char":way}
	g.do_action("tactic")
	g.choose_tactic("a1")
	check(g.choose_engine_cell(way.pos.y, way.pos.x), "拍岸放置进本席所在格")
	return g._floating_engines().back()

func end_seat(g: Game, slot: int) -> bool:
	g.set_coop_team(slot)
	g.begin_coop_personal_turn(slot)
	return g.end_coop_personal_turn(slot)

func test_deal_and_defence() -> void:
	var g := make_game([1, 2, 4], 2)
	var chen := recruit(g, 4, "chen")
	chen.flags.chenA4 = 0
	var snake := recruit(g, 2, "snakek")
	snake._active.merge({"a3":true, "a5":true}, true)
	var ally := recruit(g, 2, "fang")
	check(g.record_prepared_reward({"id":"relay", "region":1, "reward":{"t":"prepare", "n":3, "draw":2}}, 2), "整备登记到完成席")
	g.round = g.final_battle_round() - 1
	var before := g.draw_deck.size()
	var held := g._make({"r":6, "suit":"H"})
	g.hand = [held]
	g.start_round()
	var physical_ids := {}
	var extras := {}
	for slot in g.coop_slots:
		var base := g.take_coop_round_draw(slot)
		var extra := g.take_prepared_cards(slot)
		check(base.size() == 4, "每席四张基础牌")
		for card in base + extra:
			check(not physical_ids.has(card.id), "新发实体牌唯一")
			physical_ids[card.id] = slot
		extras[slot] = extra.size()
		if slot == 4:
			check(extra.size() == 1 and extra[0].suit == "D", "陈④只给自己一张方块")
		check(g.take_coop_round_draw(slot).is_empty() and g.take_prepared_cards(slot).is_empty(), "重取不重复发牌")
	check(extras == {1:0, 2:2, 4:1} and g.draw_deck.size() == before - 15 and g.hand == [held], "整备、陈④、基础和旧手牌分别核对")
	check(snake.shield == 4 and ally.shield == 0 and g.coop_team_state(2).pending == null, "后席已加防护但未打开选人")
	g.set_coop_team(1)
	g.begin_coop_personal_turn(1)
	var card: Dictionary = g.discard.back()
	for i in 2:
		g.hand.append(g._make({"r":card.rank, "suit":card.suit}))
		check(g.play_card(g.hand.size() - 1), "首席连续打出第%d张合法牌" % (i + 1))
	check(end_seat(g, 1) and not g.end_coop_personal_turn(1), "首席只能结束一次")
	g.set_coop_team(2)
	g.begin_coop_personal_turn(2)
	check(g.pending != null and g.pending.type == "shieldPick", "交给第二席才开放蛇屠箱⑤")
	g.begin_coop_personal_turn(2)
	g.choose_shield_char(ally.key)
	check(ally.shield == 4 and g.pending == null and g.a5_queue.is_empty(), "重复进席仍只授予一次防护")
	check(g.resolve_coop_card(g._make({"r":card.rank, "suit":"S"})), "选人后仍可继续出牌")
	print("deal round=", g.round, " base=[4,4,4] extra=", extras, " unique=", physical_ids.size(), " shields=", [snake.shield, ally.shield])
	finished_cases += 1

func test_pulses() -> void:
	var g := make_game([1, 2, 3, 4], 2)
	g.start_round()
	var weak := place(g, 1, [1])
	var strong := place(g, 3, [6, 6, 6], weak.pos)
	check(g.distance(weak.pos, strong.pos) >= 5, "隔离两个旅骨脉冲区")
	var events := []
	g.presentation.connect(func(event): events.append(event))
	var weak_hit: Dictionary = g.spawn_enemy("soldier", weak.pos)
	var strong_hit: Dictionary = g.spawn_enemy("soldier", strong.pos)
	var distant_pos: Dictionary = g.rooms.filter(func(r): return not r.get("locked", false) and g.distance(strong.pos, r) == 3 and g.distance(weak.pos, r) > 1).front()
	var distant: Dictionary = g.spawn_enemy("soldier", distant_pos)
	distant.hp = 40
	weak_hit.hp = 3
	strong_hit.hp = 9
	for turn in range(1, 4):
		check(end_seat(g, 1) and not g.end_coop_personal_turn(1), "弱脉冲每轮一次")
		check(weak_hit.hp == 3 - turn and strong_hit.hp == 9 - 3 * (turn - 1), "只结算弱引擎一伤")
		check(end_seat(g, 2) and weak.engine_age == turn and strong.engine_age == turn - 1, "中间席不触发两组引擎")
		check(end_seat(g, 3) and strong_hit.hp == 9 - 3 * turn and distant.hp == 40 - 3 * turn, "强引擎伤害三、范围三")
		check(end_seat(g, 4), "最后一席正常结束")
		g.begin_enemy_turn()
		g.begin_enemy_turn()
		check(g.phase == "enemy" and weak.engine_age == turn and strong.engine_age == turn, "敌方入口不重放个人末效果")
		print("pulse round=", g.round, " ages=", [weak.engine_age, strong.engine_age], " hp=", [weak_hit.hp, strong_hit.hp, distant.hp])
		if turn < 3:
			g.finish_enemy_turn()
	var kills: Array = events.filter(func(e): return e.kind == "kill")
	check(kills.size() == 2 and not weak.on_field and not strong.on_field, "第三次脉冲后两实例各销毁并各有一次击杀")
	for pair in [[weak, weak_hit], [strong, strong_hit]]:
		var credited: Array = kills.filter(func(e): return e.target.uid == pair[1].uid)
		check(credited.size() == 1 and credited[0].credit.seat == pair[0].seat and credited[0].credit.instance == pair[0].key and credited[0].credit.owner == g.team_char("wayfarer", pair[0].seat).key, "击杀记录含所属席、旅骨和引擎实例")
	print("pulse kills=", kills.map(func(e): return e.credit), " enemy_entries=", g.logs.filter(func(l): return l.text == "—— 敌方回合 ——").size())
	check(g.logs.filter(func(l): return l.text == "—— 敌方回合 ——").size() == 3, "三轮各只进入一次敌方")
	finished_cases += 1

func test_arc() -> void:
	var g := make_game([1, 2, 3])
	g.start_round()
	var a: Dictionary = g.spawn_enemy("soldier", g.coop_spawn(1))
	var b: Dictionary = g.spawn_enemy("soldier", g.coop_spawn(3))
	var events := []
	g.presentation.connect(func(e): events.append(e))
	for slot in [1, 3]:
		var grey := recruit(g, slot, "greyy")
		g.pending = {"type":"tacticEnemy", "char":grey}
		g.choose_tactic_enemy(a.uid if slot == 1 else b.uid)
	check(a.arc == null and b.arc.seat == 3, "两名格雷伊共用场上一个标记")
	g.set_coop_team(1)
	g.damage_enemy(b, 1)
	check(b.arc == null and a.arc.seat == 3 and a.arc.bonus == 1 and g.arc_bonus == 0, "受击转移保留来源席、仅标记者永久增伤")
	a.hp = 1
	a.shield = 1
	check(end_seat(g, 1) and end_seat(g, 2) and a.hp == 1 and a.shield == 1, "前两席结束不触发第三席弧光")
	check(end_seat(g, 3) and not g.enemies.has(a), "来源席弧光先抵一层防护，再结算一伤")
	var kill: Dictionary = events.filter(func(e): return e.kind == "kill").front()
	check(kill.credit.owner == "3/greyy" and kill.cause == "arc", "弧光击杀归标记者")
	g.begin_enemy_turn()
	check(g.logs.filter(func(l): return l.text.contains("· 结算") and l.text.contains("弧光单元")).size() == 1, "敌方入口不再结算弧光")
	print("arc owner=", kill.credit.owner, " cause=", kill.cause, " hp=", a.hp, " shield=", a.shield)
	finished_cases += 1

func make_session() -> Session:
	var s := Session.new()
	for slot in [1, 2, 3]:
		check(s.add_seat(slot, "席%d" % slot) and s.set_roster(slot, Rules.DEFAULT_ROSTER), "登记真人席与阵容")
	check(s.start(1, "easy", SEED), "房主创建三席局")
	for slot in s.game.coop_slots:
		var offered: Array = s.view(slot).setup
		check(s.deploy(slot, [offered[0].key, offered[1].key]), "由公开候选部署本席")
	s.game.enemies.clear()
	return s

func request(s: Session, method: String, args := {}) -> Dictionary:
	request_id += 1
	return {"op":"battle_input", "action_id":"test-%d" % request_id, "round_id":s.game.round,
		"turn_id":s.turn_id, "choice_revision":s.choice_revision, "method":method, "args":args}

func input(s: Session, method: String, args := {}) -> void:
	var result := s.handle(s.current_slot, request(s, method, args))
	check(result.is_empty(), "%s 席%d：%s" % [method, s.current_slot, result])

func contribute(s: Session, site: Dictionary) -> void:
	var actor: Dictionary = s.game.frontline_roles()[0]
	actor.pos = {"x":site.x, "y":site.y}
	var task: Dictionary = site.tasks.filter(func(t): return t.get("coop_kind") == "contribution").front()
	s.game.occupy_task(actor, task.id)

func setup_rewards(s: Session) -> Dictionary:
	var g := s.game
	var site: Dictionary = g.rooms.filter(func(r): return r.tasks.any(func(t): return t.get("coop_kind") == "contribution")).front()
	var task: Dictionary = site.tasks.filter(func(t): return t.get("coop_kind") == "contribution").front()
	task.need = 3
	task.reward.n = 5
	contribute(s, site)
	input(s, "end_play_phase")
	input(s, "end_play_phase")
	contribute(s, site)
	input(s, "end_play_phase")
	check(s.stage == "enemy" and s.enemy_rounds == 1, "三席只推进一次敌方阶段")
	s.advance()
	input(s, "end_play_phase")
	check(s.current_slot == 2 and g.round == 2, "第二轮第二席完成任务")
	contribute(s, site)
	contribute(s, site)
	g._award_contributors(task)
	check(task.completed == 1 and g.coop_reward_receipts.size() == 3 and g.coop_rewards.size() == 3, "任务重试与重复发奖无重复实体")
	check(s.view(2).battle.pending_upgrades.size() == 5 and s.view(1).battle.pending_upgrades.is_empty() and s.view(3).battle.pending_upgrades.is_empty(), "仅当前席显示其奖励")
	return g.coop_reward_receipts.duplicate(true)

func claim(s: Session, slot: int) -> void:
	var g := s.game
	check(s.current_slot == slot and g.coop_team == slot, "席%d在自己回合/结算领取" % slot)
	var actor: Dictionary = g.frontline_roles()[0]
	var ids: Array = g.coop_rewards[slot].map(func(item): return item.card.id)
	var received: Array = actor.upgrade.map(func(card): return card.id)
	var msg := request(s, "assign_upgrade", {"char_key":actor.key})
	check(s.handle(slot, msg).is_empty() and s.handle(slot, msg).is_empty(), "重复分配请求幂等")
	check(actor.upgrade.map(func(card): return card.id).count(ids[0]) == 1 and g.coop_rewards[slot].size() == ids.size() - 1, "重发只收一张奖励牌")
	for i in range(1, ids.size()):
		input(s, "assign_upgrade", {"char_key":actor.key})
	var allocated: Array = actor.upgrade.map(func(card): return card.id)
	for id in ids:
		check(not received.has(id) and allocated.count(id) == 1, "席%d升级区包含回执实体%d一次" % [slot, id])
	check(not g.coop_rewards.has(slot), "席%d领奖结清" % slot)

func test_rewards(mode: String) -> void:
	var s := make_session()
	var g := s.game
	var receipts := setup_rewards(s)
	claim(s, 2)
	if mode == "cross_round":
		input(s, "end_play_phase")
		claim(s, 3)
		input(s, "end_play_phase")
		s.advance()
		check(g.round == 3 and s.enemy_rounds == 2, "领奖不阻塞其他席，下一轮回到席一")
		claim(s, 1)
		check(s.stage == "planning" and s.current_slot == 1, "领完后可继续本席个人回合")
	else:
		var actor: Dictionary = g.frontline_roles()[0]
		var old_board := g.rooms
		if mode == "pulse":
			var engine := place(g, 2, [6, 6, 6])
			actor = g.team_char("wayfarer")
			var slug: Dictionary = g.spawn_enemy("slug", engine.pos)
			slug.hp = 1
		var boss: Dictionary = g.spawn_enemy("soldier", actor.pos, true, "", true)
		boss.hp = 1
		var survivor: Dictionary = g.spawn_enemy("soldier", actor.pos)
		survivor.hp = 10
		if mode == "attack":
			g.perform_attack(actor, boss)
			s.advance()
		else:
			input(s, "end_play_phase")
			check(g.coop_rewards.get(2, []).size() == 2, "脉冲先击败源石虫时两张掉落也进入结算")
		check(g.game_over and g.level_won and s.stage == "settlement" and s.enemy_rounds == 1, "%s 通关后保留领奖，不再进敌方" % mode)
		check(survivor.hp == 10 and is_same(g.rooms, old_board), "最后目标之后不再处理剩余敌人")
		claim(s, 1)
		if mode == "pulse":
			claim(s, 2)
		s.offline(3, 1000)
		s.tick_offline(1000)
		s.tick_offline(21001)
		check(s.seats[3].takeover and s.reconnect(3, 22000), "结算席超时托管可重连")
		var before: Array = g.coop_rewards[3].map(func(item): return item.card.id)
		for id in before:
			var remaining: int = g.coop_rewards.get(3, []).size()
			s.advance()
			check(g.coop_rewards.get(3, []).size() == remaining - 1, "托管每步只分配一张")
		var allocated: Array = []
		for unit in g.team_chars(3):
			if unit.on_field and not g.is_summon(unit):
				allocated.append_array(unit.upgrade.map(func(card): return card.id))
		for id in before:
			check(allocated.count(id) == 1, "结算托管单次分配，实体不重不漏")
		check(s.stage == "over", "全部受奖席处理完才结束")
	check(g.coop_reward_receipts == receipts and g.coop_rewards.is_empty(), "原协作发放回执稳定，待领取全部清空")
	print("reward ", mode, " round=", g.round, " enemy_entries=", s.enemy_rounds, " stage=", s.stage, " receipts=", receipts)
	finished_cases += 1

func test_board_interrupt(loss: bool) -> void:
	var g := make_game([1, 2])
	g.start_round()
	var engine := place(g, 1, [6, 6, 6])
	var first: Dictionary = g.spawn_enemy("soldier", engine.pos)
	first.hp = 1
	var later: Dictionary = g.spawn_enemy("soldier", engine.pos)
	later.hp = 10
	later.arc = {"seat":1, "bonus":8}
	var board := g.rooms
	# 用一次性变更观察器模拟末效果的嵌套结算，同步调用实际退场/切盘入口。
	g.changed.connect(func():
		if loss:
			g.lose_hp(g.team_char("wayfarer"), g.core_hp)
		else:
			g.enter_challenge_domain({"width":3, "depth":2, "carryEnemies":true}, null)
	, CONNECT_ONE_SHOT)
	check(end_seat(g, 1), "嵌套副作用不重入本席")
	check(later.hp == 10 and engine.engine_age == 1, "切盘或失败后，不再打下一只或触发旧盘弧光")
	check(g.game_over if loss else (g.in_challenge and not is_same(board, g.rooms)), "观察到真实终局或棋盘切换")
	print("interrupt loss=", loss, " board_changed=", not is_same(board, g.rooms), " over=", g.game_over, " survivor_hp=", later.hp)
	finished_cases += 1

func _run() -> void:
	test_deal_and_defence()
	test_pulses()
	test_arc()
	for mode in ["cross_round", "attack", "pulse"]:
		test_rewards(mode)
	test_board_interrupt(false)
	test_board_interrupt(true)
	check(finished_cases == 8, "all cases reached completion")
	print("PersonalTurnEffectsTest checks=", checks, " failures=", failures, " completed_cases=", finished_cases, " seed=", SEED)
	quit(int(failures > 0))
