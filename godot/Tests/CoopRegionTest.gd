extends SceneTree
## Godot --headless --path godot --script res://Tests/CoopRegionTest.gd

const Rules := preload("res://Scripts/CoopRules.gd")
const SEATS := [[4], [1, 4], [1, 3, 4], [1, 2, 3, 4]]
var checks := 0
var failures := 0

func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		printerr("FAIL ", label)

func coop(level: int, n: int, mode: String, run_seed := 72431) -> Game:
	var g := Game.new()
	g.coop_slots = SEATS[n - 1].duplicate()
	g.setup_coop(level, run_seed, mode, n, Rules.DEFAULT_ROSTER)
	return g

func _initialize() -> void:
	for level in [1, 2]:
		for mode in Game.DIFFICULTIES:
			var solo := Game.new()
			solo.set_level(level, 72431, mode)
			for n in range(1, 5):
				check_board(coop(level, n, mode), solo, n)
		for reverse in [false, true]:
			check_encounter(level, reverse)
	for same_owner in [true, false]:
		check_preparation(same_owner)
	check_round_events()
	check_park()
	check_task_seeds()
	check_pursuit()
	check_engine_seams()
	print("CoopRegionTest checks=%d failures=%d" % [checks, failures])
	quit(1 if failures or checks < 1000 else 0)

func check_board(g: Game, solo: Game, n: int) -> void:
	check(g.rooms.size() == solo.rooms.size() * n, "区域格数")
	check(g.enemies.size() == solo.enemies.size() * n, "模板敌人数")
	check(g.core_max == 20 * n and g.core_hp == g.core_max, "开局共享核心")
	var ids := {}
	var height: int = solo.LEVEL.floors
	var expected := {}
	for region in n:
		var offset := Vector2i((region % 2) * 5, (region >> 1) * height)
		for edge in solo.map_links():
			expected[[edge[0] + offset, edge[1] + offset]] = true
		var pos := g.coop_spawn(g.coop_slots[region])
		check(g.room_of(pos).region == region and g.room_of(pos).recruit, "稀疏席号出生")
		check(g._cell(pos) == solo._cell(solo.recruit_room()) + offset, "同种子合法落点")
		var contributions := 0
		var modules := 0
		for source in solo.rooms:
			var r: Dictionary = g.room(source.y + offset.y, source.x + offset.x)
			check(r.region == region and r.name == source.name and r.get("locked", false) == source.get("locked", false), "本地地形")
			for t in r.tasks:
				check(not ids.has(t.id) and t.region == region, "任务 ID 唯一")
				ids[t.id] = true
				match t.get("coop_kind", ""):
					"module":
						modules += 1
						check(g.distance(pos, r) < Game.UNREACHABLE and t.limit == 2, "可达模块")
					"contribution":
						contributions += 1
						check(g.distance(pos, r) < Game.UNREACHABLE and t.need >= 2 and t.need <= n and t.contributors == [], "本任务的 K")
					_:
						check(source.tasks.any(func(s): return s.id == t.template_id and s.need == t.need and s.reward == t.reward), "独立原任务")
		check(modules == 1 and contributions == int(n > 1), "每区附加任务数")
		for i in solo.enemies.size():
			var original: Dictionary = solo.enemies[i]
			var copy: Dictionary = g.enemies[region * solo.enemies.size() + i]
			check(copy.region == region and copy.def == original.def and copy.hp == original.hp and copy.atkEff == original.atkEff and copy.alerted == original.alerted, "同难度初始敌人")
	if n >= 2:
		for y in range(1, height + 1):
			expected[[Vector2i(5, y), Vector2i(6, y)]] = true
	if n >= 3:
		for x in ([1, 5, 6, 10] if n == 4 else [1, 5]):
			expected[[Vector2i(x, height), Vector2i(x, height + 1)]] = true
	if n == 4:
		for y in range(height + 1, height * 2 + 1):
			expected[[Vector2i(5, y), Vector2i(6, y)]] = true
	var links := g.map_links()
	check(links.size() == expected.size() and links.all(func(edge): return expected.has(edge)), "模板楼梯与全部跨区边逐条对照")
	if n == 3:
		check(g.room(height + 1, 6) == null and g.distance(g.coop_spawn(1), {"x":6, "y":height + 1}) == Game.UNREACHABLE, "右下空区不可达")
	var wheel: Dictionary = g.LEVEL.timeWheel.back()
	g.enter_challenge_domain(wheel.domain, wheel)
	solo.enter_challenge_domain(wheel.domain, wheel)
	check(g.enemies.size() == n and g.rooms.size() == n * 5 and g.boss_targets.size() == n, "领域独立尺寸与目标数")
	for e in g.enemies:
		check(e.def == solo.enemies[0].def and g.is_boss_target(e.uid), "同难度 Boss 行动表、属性和专属参数")
	check(g.rooms.all(func(r): return r.tasks.all(func(t): return t.get("coop_kind") == "module")), "领域只留模块")
	# 下一席数的对照仍使用同难度、同种子的单人主图。
	solo.new_game(72431)

func check_encounter(level: int, reverse: bool) -> void:
	var g := coop(level, 2, "normal")
	for s in g.coop_slots:
		check(g.deploy_coop_team(s, Rules.DEFAULT_ROSTER, ["melan", "fang"]), "两个席都部署")
		g.team_char("melan", s).pos = g.coop_spawn(4 if s == 1 else 1)
	g.round = g.final_battle_round() - 1
	g.start_round()
	for s in g.coop_slots:
		check(g.team_char("melan", s).pos == g.coop_spawn(s), "跨区后按所有者落入领域")
	var ended := []
	g.run_ended.connect(func(_money, won): ended.append(won))
	var first: Dictionary = g.enemies[1 if reverse else 0]
	var last: Dictionary = g.enemies[0 if reverse else 1]
	if level == 1:
		var decoy: Dictionary = g.spawn_enemy("soldier", first.pos)
		g.kill_enemy(decoy)
		check(not g.level_won and not g.is_boss_target(decoy.uid), "同定义非目标士兵不触发通关")
	else:
		for e in g.enemies:
			var aim: Dictionary = g.team_char("melan", g.coop_slots[e.region])
			aim.pos = {"x":int(e.pos.x) - 1, "y":int(e.pos.y)}
		first.hp = 1
		for e in g.enemies:
			g._boss_warn(e)
		check(g.enemy_warnings().size() == 2 and first.warning.boss_uid != last.warning.boss_uid, "每只灰闸有独立预警")
		check(first.warning.cells.size() == 4 and last.warning.cells.size() == 3 and first.warning.base > last.warning.base, "两只灰闸分别按自身血线预警")
		var saved: Dictionary = last.warning.duplicate(true)
		var hp := g.core_hp
		g._boss_fire(first)
		check(g.core_hp < hp and first.warning.is_empty() and last.warning == saved, "单只开火命中目标并保留另一只预警")
	g.true_damage_enemy(first, 999)
	g.leave_challenge_domain("测试提前退域")
	check(g.in_challenge and not g.check_win() and g.is_boss_target(last.uid) and ended.is_empty(), "首杀保留领域及存活目标")
	g.true_damage_enemy(last, 999)
	g.kill_enemy(last)
	g.emit_changed()
	check(g.level_won and g.check_win() and ended == [true], "最后一杀只结算一次")
	check(g.in_challenge == (level == 2), "切尔诺伯格最后一杀退域／龙门封港留域")

func check_preparation(same_owner: bool) -> void:
	var g := coop(2, 2, "easy")
	for slot in g.coop_slots:
		g.deploy_coop_team(slot, Rules.DEFAULT_ROSTER, ["melan", "fang"])
	for region in 2:
		var slot: int = g.coop_slots[0 if same_owner else region]
		g.set_coop_team(slot)
		var actor: Dictionary = g.team_char("melan")
		var r: Dictionary = g.room(3, 3 + 5 * region)
		var task: Dictionary = r.tasks[0]
		var guard: Dictionary = g.enemies.filter(func(e): return e.spawnTag == task.guard)[0]
		g.kill_enemy(guard)
		check(not task.guardLocked and (region == 1 or g.room(3, 8).tasks[0].guardLocked), "守卫只解锁出生区的中继")
		actor.pos = guard.pos
		g.occupy_task(actor, task.id)
		g.occupy_task(actor, task.id)
		check(task.done and g.prepared_receipts.has(task.id) and not g.record_prepared_reward(task, slot), "完成席登记、重复登记拒绝")
	g.core_hp = 30
	g.round = 13
	var deck_before := g.draw_deck.size()
	g.start_round()
	var wheel: Dictionary = g.LEVEL.timeWheel.back()
	g.enter_challenge_domain(wheel.domain, wheel)
	check(g.boss_targets.size() == 2 and g.core_hp == 34 and deck_before - g.draw_deck.size() == 2 + 2 * Game.ROUND_DRAW, "T14 双席轮抽，重复转场只兑现两笔整备")
	var a := g.take_prepared_cards(1)
	var b := g.take_prepared_cards(4)
	check(a.size() == (2 if same_owner else 1) and b.size() == (0 if same_owner else 1), "两笔整备按各自完成席发牌")
	var base := g.take_coop_round_draw(1) + g.take_coop_round_draw(4)
	check(g.take_prepared_cards(1).is_empty() and g.take_prepared_cards(4).is_empty() and base.size() == 2 * Game.ROUND_DRAW and base.all(func(card): return card not in a and card not in b), "重取为空，两席轮抽未混入整备")
	var cards := a + b
	check(cards[0].id != cards[1].id and g.prepared_receipts.values().all(func(r): return r.redeemed and r.cards.size() == 1), "两笔收据可核验实体牌")

func check_round_events() -> void:
	var g := coop(2, 4, "easy")
	g.round = 6
	g.start_round()
	g.round = 6
	g.start_round()
	for region in 4:
		var extra := g.enemies.filter(func(e): return e.region == region and e.alerted)
		check(extra.size() == 1 and g.room_of(extra[0].pos).local_y == 3, "每区一次已警戒增援")
	g.round = 10
	g.start_round()
	for r in g.rooms:
		for t in r.tasks:
			check(t.frozen == (r.local_y in [1, 5]), "冻结按本地层")
	check(g.logs.filter(func(l): return l.text.begins_with("【时间之轮 T7】")).size() == 1, "同一时间之轮只播报一次")

func check_park() -> void:
	var g := coop(1, 2, "easy")
	var slug: Dictionary = g.enemies[1]
	slug.pos = {"x":3, "y":1}
	g.kill_enemy(slug)
	check(not g.room(1, 9).locked and g.room(1, 4).locked and g._neighbors(Vector2i(8, 1)).has(Vector2i(9, 1)), "虫跨区死亡仍解锁原区，通行边同步")
	g.module_uses[0] = 1
	g.enter_challenge_domain({"depth":2, "width":3, "carryEnemies":true}, null)
	check(g.rooms.size() == 12 and g.room(1, 4).tasks[0].region == 1, "自定义领域使用自身宽高")
	g.kill_enemy(g.enemies[0])
	g.module_uses[0] = 2
	g.leave_challenge_domain()
	check(not g.room(1, 4).locked and g.enemies.is_empty(), "转移的源石虫在领域阵亡，返回后保留原区解锁")
	var module: Dictionary = g.room(1, 1).tasks.filter(func(t): return t.get("coop_kind") == "module")[0]
	check(module.completed == 2 and module.done, "可返回的领域同步主图模块次数")

func check_task_seeds() -> void:
	var seen := {}
	var different := false
	for run_seed in range(5):
		var values: Array = []
		for repeat in 2:
			var g := coop(1, 4, "easy", run_seed)
			var needs := []
			for r in g.rooms:
				for t in r.tasks:
					if t.get("coop_kind") == "contribution":
						needs.append(t.need)
						seen[t.need] = true
			if repeat == 0:
				values = needs
				different = different or needs.any(func(k): return k != needs[0])
			else:
				check(values == needs, "同种子全部实例的 K 可复现")
	check(seen.size() == 3 and different, "四席各任务独立抽取，样本覆盖 K=2、3、4")

func pos(x: int, y := 1) -> Dictionary:
	return {"x":x, "y":y}

func check_pursuit() -> void:
	# The slug faces left in each case. Only one operator is deployed.
	for scenario in [
		["same", 1, 6, 8, 7], ["cross", 4, 5, 8, 6],
		["in_range", 4, 5, 6, 5], ["locked", 1, 3, 6, 3],
		["dormant", 1, 6, 8, 6], ["soldier", 4, 5, 8, 6],
	]:
		var label: String = scenario[0]
		var g := coop(1, 2, "easy")
		var c: Dictionary = g.team_char("wayfarer", scenario[1])
		c.on_field = true
		c.pos = pos(scenario[3])
		g.start_round()
		var e: Dictionary = g.spawn_enemy("soldier" if label == "soldier" else "slug", pos(scenario[2]))
		g.enemies.assign([e])
		e.facing = -1
		e.alerted = label != "dormant"
		var d := g.distance(e.pos, c.pos)
		var plan := g.build_enemy_plan(e)
		var target = g._enemy_target(e)
		check((target == null) if label == "locked" else is_same(target,c), label + " 唯一可达目标")
		for slot in g.coop_slots:
			g.set_coop_team(slot)
			g.hand = g.take_coop_round_draw(slot)
			g.begin_coop_personal_turn(slot)
			check(g.end_coop_personal_turn(slot), label + " 正常结算席位 %d" % slot)
		g.begin_enemy_turn()
		check(g.phase == "enemy", label + " 已进入敌方阶段")
		if label == "dormant":
			check(plan.is_empty() and g.enemy_queue.is_empty(), "未警戒且未接敌")
		else:
			g.enemy_step()
			if label == "in_range":
				check(g.enemy_plan.is_empty() and g.logs.any(func(l): return l.cls == "enemyAttack"), "命中后终止")
			elif label != "soldier":
				check(g.enemy_plan == [{"t":"approach"}], label + " 未命中后仍有一步逼近")
				g.enemy_step()
		check(e.pos == pos(scenario[4]), label + " 实际落格")
		if scenario[4] != scenario[2]:
			check(g.distance(e.pos,c.pos) == d - 1 and e.facing == 1, label + " 距离减少一且转向")
		print("pursuit ", label, " seat=", c.seat, " target=", c.key if target != null else "none",
			" plan=", plan, " from=", pos(scenario[2]), " to=", e.pos, " distance=", d, " -> ", g.distance(e.pos,c.pos))

func check_engine_seams() -> void:
	var g := coop(1, 3, "easy")
	var roster := preload("res://Tests/CognitionFixture.gd").HISTORICAL_ROSTER
	for slot in g.coop_slots:
		check(g.deploy_coop_team(slot, roster, ["wayfarer","melan"]), "各席独立旅骨")
	g.phase = "play"
	var c: Dictionary = g.team_char("wayfarer",1)
	c.pos = pos(5)
	# A(5,1) -> C(5,2) is a real stair. There is no floor edge at x=3.
	check(g._neighbors(Vector2i(5,1)).has(Vector2i(5,2)) and not g._neighbors(Vector2i(3,1)).has(Vector2i(3,2)), "有效楼梯与非楼梯列")
	check(g.floating_engine_targets(c).has(pos(5,2)) and g.move_targets(c).has(pos(5,2)), "部署与普通移行共享跨区楼梯")
	check(g.move_targets(c).has(pos(6)) and not g.move_targets(c).has(pos(7)), "普通移行跨接缝一步")
	for slot in [1,3]:
		g.set_coop_team(slot)
		c = g.team_char("wayfarer",slot)
		c.pos = pos(5 if slot == 1 else 6)
		var dest := pos(8 if slot == 1 else 3)
		var far := pos(9 if slot == 1 else 2)
		g.room(1,4).locked = false
		g.room(1,9).locked = false
		check(g.distance(c.pos,dest) == 3 and g.distance(c.pos,far) == 4, "逐席三格和四格通路")
		var ab: Dictionary = c.def.abilities[0]
		g.pending = {"type":"action","char":c}
		g.do_action("tactic")
		g.choose_tactic("a1")
		check(g.pending.type == "enginePlace" and g.pending.targets.has(dest) and not g.pending.targets.has(far), "拍岸选格")
		var serial := g.floating_engine_serial
		check(not g.choose_engine_cell(far.y,far.x), "四格拒绝")
		var door: Dictionary = g.room(1,7 if slot == 1 else 4)
		door.locked = true
		check(not g.floating_engine_targets(c).has(dest) and not g.choose_engine_cell(dest.y,dest.x), "选格后关门复核")
		check(g.floating_engine_profile(slot).count == 0 and g.floating_engine_serial == serial and not g.tactic_used(c,ab), "拒绝保留数量、序号和次数")
		door.locked = false
		check(g.choose_engine_cell(dest.y,dest.x), "开门后原选择有效")
		var profile := g.floating_engine_profile(slot)
		check(profile.count == 1 and profile.cap == 1 and g.floating_engine_targets(c).is_empty() and g.tactic_used(c,ab), "独立次数和本席上限")
		check(not g.choose_engine_cell(dest.y,dest.x), "重复提交无效")
		var unit: Dictionary = g.team_chars(slot).filter(g.is_floating_engine)[0]
		check(unit.pos == dest and unit.key == "%d/floating_engine_%d" % [slot,serial+1], "跨区放置保留实例 ID 和所有席")
		print("engine seat=", slot, " caster=", c.key, " from=", c.pos, " dest=", dest, " id=", unit.key, " profile=", profile)
	g.set_coop_team(4)
	c = g.team_char("wayfarer",4)
	c.pos = pos(3)
	g.pending = {"type":"action","char":c}
	g.do_action("tactic")
	g.choose_tactic("a1")
	check(g.distance(c.pos,pos(5,2)) == 3 and g.pending.targets.has(pos(5,2)), "沿 3,1 → 4,1 → 5,1 → 5,2 到达楼梯对侧")
	check(not g.pending.targets.has(pos(3,2)), "正下方没有楼梯，不能按直线距离放置")
	check(g.choose_engine_cell(2,5) and g.team_chars(4).filter(g.is_floating_engine)[0].pos == pos(5,2), "第三席正常提交跨层落点")
