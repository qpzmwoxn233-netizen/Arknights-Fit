extends SceneTree
const Session := preload("res://Scripts/CoopSession.gd")
const Squads := preload("res://Scripts/SquadRules.gd")
var failures := 0
var receipts := []
var ticket := 0

func check(label: String, outcome: bool) -> void:
	receipts.append(label)
	print(("PASS " if outcome else "FAIL ") + label)
	if not outcome:
		failures += 1

func cell(x: int, y := 1) -> Dictionary:
	return {"x": x, "y": y}

func battlefield() -> Game:
	var g := Game.new()
	g.set_level(0)
	g.phase = "play"
	g.round = 1
	g.rooms.clear()
	g.enemies.clear()
	for y in range(1, 4):
		for x in range(1, 6):
			g.rooms.append({"x":x,"y":y,"name":"训练","tasks":[],"locked":false})
	g._index_rooms()
	return g

func zone(g: Game, c: Dictionary, ranks: Array, suits := ["S"]) -> void:
	c.upgrade.clear()
	for i in ranks.size():
		c.upgrade.append(Game.make_card({"r":ranks[i], "suit":suits[i % suits.size()]}))
	g._refresh_upgrade_zone(c)
	g.emit_changed()

func enemy(g: Game, pos: Dictionary) -> Dictionary:
	var e: Dictionary = g.spawn_enemy("slug", pos)
	e.hp = 50
	return e

func action(g: Game, c: Dictionary, kind: String) -> void:
	g.pending = {"type":"action", "char":c}
	g.do_action(kind)

func istina() -> void:
	var g := battlefield()
	g.recruit("istina", cell(2))
	g.recruit("kroos", cell(2))
	var c: Dictionary = g.team_char("istina")
	var ally: Dictionary = g.team_char("kroos")
	var e := enemy(g, cell(3))
	zone(g, c, [2,3])
	e.upgrade = [Game.make_card({"r":1}),Game.make_card({"r":4}),Game.make_card({"r":5})]
	e.shield = 2
	g.perform_attack(c, e)
	var blocked: bool = e.upgrade.size() == 3
	e.shield = 0
	g.perform_attack(c, e)
	check("真理① 射程2，全挡不弃，扣血弃1", c.stats.range == 2 and blocked and e.upgrade.size() == 2)
	zone(g, c, [1,2,6])
	g.perform_attack(c, e)
	check("真理④ 叠加①单次扣血弃2", e.upgrade.is_empty())
	g.draw_deck = [Game.make_card({"r":4}), Game.make_card({"r":5})]
	zone(g, c, [3,3,3])
	var granted: bool = g.choose_thaw(ally.key)
	var n: int = c.upgrade.size()
	g.refresh_char(c)
	zone(g, ally, [2,2,2])
	check("真理② 首次取堆顶2、传给所选同伴、同伴按自身CD激活", n == 5 and granted and ally.has_thaw and g.active(ally, "istina_thaw") and ally.upgrade.size() == 5)
	zone(g, c, [1,2,3])
	action(g, c, "tactic")
	g.choose_tactic("a3")
	var raised: bool = c.shield == 4
	var start_hp := g.core_hp
	var enemy_hp: int = e.hp
	g.damage_char(c, 3, e)
	var blocked_counter: bool = c.shield == 1 and e.hp == enemy_hp and g.core_hp == start_hp
	g.damage_char(c, 3, e)
	var counter: bool = c.shield == 0 and g.core_hp == start_hp - 2 and e.hp == enemy_hp - g.atk_of(c)
	var after_counter: int = e.hp
	g.damage_char(c, 1, e)
	check("真理③ +4防护；全挡0扣血无反击，部分抵消后扣2反击，无防护无反击", raised and blocked_counter and counter and e.hp == after_counter)
	c.shield = 1
	e.shield = 5
	g.damage_char(c, 2, e)
	check("真理③ 反击亦受目标防护", e.hp == after_counter and e.shield < 5)
	zone(g, c, [3,3,3,4,4,4])
	check("真理⑤ 同队干员保留原花色并增加♦♥", g.active(c,"a5") and g.char_suits(ally).has("D") and g.char_suits(ally).has("H") and g.char_suits(ally).has(ally.def.suit))

func yunji() -> void:
	var g := battlefield()
	g.recruit("yunji", cell(2))
	var c: Dictionary = g.team_char("yunji")
	var e := enemy(g, cell(3))
	var nearby := enemy(g, cell(3,2))
	var far := enemy(g, cell(5,3))
	action(g, c, "attack")
	g.choose_attack_target(e.uid)
	check("云迹① 普攻后3×3溅射1，框外0", e.hp == 48 and nearby.hp == 49 and far.hp == 50 and c.stats.range == 2)
	zone(g, c, [4,4])
	action(g, c, "move")
	g.choose_move_target(2,2)
	var extra: bool = g.pending != null and g.pending.type == "attackTarget"
	g.choose_attack_target(nearby.uid)
	check("云迹② 中列无通道跨层并追加攻击", extra and c.pos == cell(2,2) and nearby.hp == 47)
	zone(g, c, [1,3,5])
	action(g, c, "move")
	g.choose_move_target(2,3)
	var can_extend: bool = g.pending != null and g.pending.type == "yunjiStep"
	g.cancel()
	check("云迹④ 进入敌人格可停留", can_extend and c.pos == cell(3,2) and g.pending == null)
	c.pos = cell(2,2)
	action(g, c, "move")
	g.choose_move_target(2,3)
	check("云迹④ 可选择同向续移", g.choose_yunji_cell(2,4) and c.pos == cell(4,2))
	c.pos = cell(2)
	zone(g, c, [1,2,3])
	action(g, c, "tactic")
	g.choose_tactic("a3")
	var trace: Array = g.logs.filter(func(l): return l.text.begins_with("【紧急升空】"))
	var guard := 0
	while g.pending != null and guard < 12:
		guard += 1
		var p: Dictionary = g.pending
		match p.type:
			"attackTarget": g.choose_attack_target(p.targets[0].uid)
			"moveTarget": g.choose_move_target(p.targets[0].y,p.targets[0].x)
			"yunjiStep": g.cancel()
			_: break
	check("云迹③ 随机四个基础行动，可重复、无合法目标跳过并收尾", trace.size() == 1 and String(trace[0].text).split(" → ").size() == 4 and g.pending == null)
	c.pos = cell(2)
	g.enemies.clear()
	zone(g, c, [1,2,3,4,1,2,3,4], ["S","H","D","C"])
	var one := enemy(g, cell(2))
	var two := enemy(g, cell(2))
	var three := enemy(g, cell(3))
	var overlap := enemy(g, cell(2,2))
	var hits := []
	g.presentation.connect(func(ev):
		if ev.kind == "hit": hits.append(ev))
	action(g,c,"attack")
	var chosen := g.choose_yunji_cell(1,2)
	var reject := not g.choose_yunji_cell(1,2)
	var next := g.choose_yunji_cell(1,3)
	check("云迹⑤ 两个不同格、同格双敌各受直击、重叠溅射两次", chosen and reject and next and one.hp == 43 and two.hp == 43 and three.hp == 43 and overlap.hp == 44 and hits.size() == 11)
	check("云迹⑤ 11段命中仅首次实际扣血标记台词", hits.filter(func(ev): return ev.get("damage_voice", false)).size() == 1)
	g.enemies.clear()
	zone(g, c, [1,1,2,2,3,3,4,4], ["S","H","D","C"])
	action(g, c, "move")
	g.choose_move_target(2,2)
	check("云迹②⑤ 空场跨层追加攻击仍可选择两个空格", g.choose_yunji_cell(2,2) and g.choose_yunji_cell(2,3) and g.pending == null)

func request(s: Session, method: String, args: Dictionary, slot: int) -> String:
	ticket += 1
	return s.handle(slot, {"op":"battle_input","round_id":s.game.round,"turn_id":s.turn_id,"choice_revision":s.choice_revision,
		"action_id":"rules-%d" % ticket,"method":method,"args":args})

func wind() -> void:
	var solo := battlefield()
	var roster := ["fengxu","istina","yunji","melan","kroos","hibisc","rope","fang"]
	check("风絮模式 单人名册和预设拒绝，合作预设有效", not solo.char_by_key.has("fengxu") and not Squads.solo_valid(roster) and Squads.valid(roster))
	var s := Session.new()
	for slot in [1,2]:
		s.add_seat(slot, "角色%d" % slot)
		s.set_roster(slot, roster)
	if not s.start(1, "easy", 42):
		check("双席会话启动", false)
		return
	for slot in [1,2]:
		var offered: Array = s.view(slot).setup.map(func(v): return v.key)
		s.deploy(slot, offered.slice(0,2))
	var g := s.game
	# 固定横向通路及占领目标，避免关卡随机模块替换占领任务或锁住房间。
	for x in range(1,5):
		g.room(1,x).locked = false
	g.room(1,3).tasks = [{"id":"wind-occupy","name":"前哨","progress":0,"need":3,"done":false}]
	for unit in g.chars:
		unit.on_field = false
		unit.pos = null
	g.set_coop_team(2)
	g.recruit("2/kroos", cell(3))
	g.set_coop_team(1)
	g.recruit("1/fengxu", cell(2))
	var c: Dictionary = g.team_char("fengxu", 1)
	var ally: Dictionary = g.team_char("kroos", 2)
	var prev: int = s.hands[2].size()
	var owner_hand: int = s.hands[1].size()
	for i in 2:
		g.dispatch_queue = [c]
		g.phase = "dispatch"
		g.next_dispatch()
		g.do_action("skip")
	check("风絮① 房主调度两次，来宾仅获1张、本人不额外抽", s.hands[2].size() == prev + 1 and s.hands[1].size() == owner_hand)
	zone(g, c, [3,3,4,4,6], ["C"])
	g.core_hp = 5
	g.pending = {"type":"action","char":c}
	request(s, "do_action", {"kind":"tactic"},1)
	request(s, "choose_tactic", {"ability_key":"a2"},1)
	var canceled := request(s, "cancel", {}, 1).is_empty()
	check("风絮② 取消选人可复选，保留战术次数", canceled and g.pending.type == "tacticPick" and not g.tactic_used(c, c.def.abilities[1]) and not g.used_tactic_types.has("fengxu:a2"))
	request(s, "choose_tactic", {"ability_key":"a2"},1)
	var denied := not request(s,"choose_assist_target",{"char_key":ally.key},2).is_empty()
	var accepted := request(s,"choose_assist_target",{"char_key":ally.key},1).is_empty()
	var occupancy: bool = g.pending != null and g.pending.type == "occupyTarget"
	if occupancy:
		var task: Dictionary = g.pending.tasks[0]
		var before: int = task.progress
		request(s,"choose_occupy_task",{"task_id":task.id},1)
		occupancy = task.progress != before or task.done
	check("风絮② 主控席传送到客席角色并占领，拒绝越席操作", denied and accepted and c.pos == ally.pos and occupancy)
	check("风絮③ 位移后以两席在场角色计数，核心5→7", g.core_hp == 7)
	if g.modal != null and g.modal.type == "upgrade":
		g.auto_assign_upgrades()
	zone(g, c, [1,2,3], ["C"])
	g.pending = {"type":"action","char":c}
	request(s,"do_action",{"kind":"tactic"},1)
	request(s,"choose_tactic",{"ability_key":"a4"},1)
	var controlled := request(s,"choose_assist_target",{"char_key":ally.key},1).is_empty()
	var moved := []
	for i in 2:
		if g.pending == null or g.pending.type != "moveTarget":
			break
		var dest: Dictionary = g.pending.targets[0]
		if request(s,"choose_move_target",dest,1).is_empty():
			moved.append(ally.pos.duplicate())
	check("风絮④ 主控席为另一席角色选择两次移行", controlled and moved.size() == 2 and moved[0] != moved[1] and g.pending == null)
	c.pos = cell(2)
	ally.pos = cell(3)
	zone(g, c, [1,2,3,6], ["C"])
	g.core_hp = 5
	g.set_coop_team(2)
	g.recruit("2/yunji", cell(2))
	g.recruit("2/rope", cell(1))
	var flight: Dictionary = g.team_char("yunji", 2)
	var rope: Dictionary = g.team_char("rope", 2)
	zone(g, flight, [1,3,5])
	zone(g, rope, [1,3,5])
	g.set_coop_team(1)
	enemy(g, cell(3))
	var host_hand: int = s.hands[1].size()
	var guest_hand: int = s.hands[2].size()
	g.phase = "play"
	var cmd := request(s,"use_command",{"char_key":c.key,"ability_key":"a5"},1)
	var dir := request(s,"choose_tactic_dir",{"direction":"front"},1)
	var guest_view: Dictionary = s.view(2).battle
	check("风絮⑤ 向右使两席角色同移一格，来宾快照同步", cmd.is_empty() and dir.is_empty() and c.pos == cell(3) and ally.pos == cell(4) and guest_view.chars.any(func(u): return u.key == c.key and u.pos == cell(3)))
	if not cmd.is_empty() or not dir.is_empty():
		print("统领请求结果 ", cmd, " / ", dir)
	check("风絮⑤ 联动暗索，客席抽牌且主控手牌保持原数", s.hands[2].size() == guest_hand + 1 and s.hands[1].size() == host_hand)
	check("风絮⑤ 全员落位后按四名角色回血，核心5→9", g.core_hp == 9)
	var offered_step: bool = g.pending != null and g.pending.type == "yunjiStep" and g.pending.char.key == flight.key
	var accepted_step := request(s, "choose_yunji_cell", cell(4), 1)
	check("风絮⑤ 联动云迹，由主控席确认客席单位续移并收尾", offered_step and accepted_step.is_empty() and flight.pos == cell(4) and g.pending == null)

func _initialize() -> void:
	seed(120842)
	istina()
	yunji()
	wind()
	var g := battlefield()
	var mirror: Dictionary = g.team_char("kaleido")
	var cd: Dictionary = mirror.def.abilities[4].cd
	zone(g, mirror, [2,2,2,3])
	var rejected: bool = not CardDB.check(mirror.upgrade, cd).ok
	zone(g, mirror, [2,2,2,2], ["S","H","D","C"])
	check("镜匠⑤ 四张同点混花色生效；三张同点加异点无效", rejected and CardDB.check(mirror.upgrade, cd).ok)
	var expected := 25
	check("逐项执行完整",receipts.size() == expected)
	print("NewOperatorRulesTest ", receipts.size(), " checks, ", failures, " failures")
	quit(1 if failures > 0 else 0)
