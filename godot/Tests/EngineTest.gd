extends SceneTree
## 引擎自测：不依赖界面，直接驱动 Game，跑随机对局找运行时异常。
## 用法：godot --headless --path <proj> --script res://Tests/EngineTest.gd

const Glossary := preload("res://Scripts/UnitGlossary.gd")
const TaskBrief := preload("res://Scripts/TaskBrief.gd")

var fails := 0
var checks := 0

func ok(cond: bool, name: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("  [FAIL] ", name)

func _initialize() -> void:
	print("== CD 匹配 ==")
	_test_cd()
	print("== 开局 / 招募 ==")
	_test_setup()
	_test_dispatch_progress()
	print("== 随机对局 ==")
	_test_games(12)
	print("== 战术 / 高能 ==")
	_test_tactic()
	print("== 时间之轮 T10 ==")
	_test_wheel()
	print("== 泛用升级 / 基础行动不限次 ==")
	_test_generic6()
	_test_multi_action()
	print("== 敌人力量 ==")
	_test_enemy_str()
	print("== 干员规则同步回归 ==")
	_test_greyy_remote()
	_test_greyy_arc()
	_test_yanyou_multi()
	_test_round_strength_reset()
	_test_fang_support()
	_test_kroos_move_attack()
	print("== 统领 ==")
	_test_command()
	print("== 陈 / 镜匠 ==")
	_test_chen()
	_test_kaleido()
	_test_kaleido_occupy_sequence()
	_test_new_flows()
	print("== 取消后流程必须继续 ==")
	_test_cancel_continue()
	print("== 蛇屠箱 ②/⑤ 玩家选择 ==")
	_test_snakek_choice()
	print("== 藏品升级区 ==")
	_test_relics()
	_test_relic_upgrade_assign()
	_test_equip_exclusive()
	_test_upgrade_targets()
	_test_notion_relic_changes()
	print("== 稀音 / 松桐 ==")
	_test_folivo()
	_test_makiri()
	print("== 安比尔跨层射程 ==")
	_test_glaze_range()
	print("== 关卡 0 罗德岛训练室 ==")
	_test_level0()
	_test_floor_routes()
	_test_level0_games(3)
	print("== 关键词 / 任务详情 ==")
	_test_glossary_and_task_details()
	print("== 关卡 2 龙门外环 ==")
	_test_longmen_landing()
	_test_longmen_tasks()
	_test_longmen_alert()
	_test_longmen_enemy_upgrades()
	_test_longmen_wheel()
	_test_longmen_boss()
	_test_longmen_boss_aftermath()
	_test_summon_targets()
	_test_difficulty()
	print("\n结果：%d 项检查，%d 失败" % [checks, fails])
	quit(0 if fails == 0 else 1)

func _test_glossary_and_task_details() -> void:
	var g := Game.new()
	var m: Dictionary = g.char_by_key["melan"]
	var terms := Glossary.collect(m)
	ok(terms.has("高能战术") and terms.has("操控") and terms.has("无限升级") and terms.has("核心能力"), "未激活能力的已显示规则也收进词栏")
	ok(not terms.has("点燃"), "不显示未提及、也未实际附着的状态")
	terms = Glossary.collect({"def": {"desc": ["调度区、调度区", "限定战术"]}, "burn": 2})
	ok(terms.size() == 3 and terms.has("点燃") and not terms.has("调度") and not terms.has("战术"), "召唤物可以复用词栏，重复词去重、复合词优先")
	var slug: Dictionary = g.enemies[0]
	terms = Glossary.collect(slug)
	ok(terms.has("终止") and terms.has("移动") and terms.has("防护") and terms.has("距离"), "敌人的行动和能力也参与识别")
	terms = Glossary.collect({"description": "失去 HP，抽两张调度牌。"})
	ok(terms.has("失去 HP") and terms.has("调度牌") and not terms.has("HP"), "说明复合规则词，不拆成泛用词条")
	ok(TaskBrief.requirement({"need": 3, "progress": 1}).contains("1 / 3"), "详情展示任务实际需求和进度")
	for level in [0, 1, 2]:
		g.set_level(level)
		for r in g.rooms:
			for task in r["tasks"]:
				ok(not TaskBrief.reward(task["reward"]).contains("暂无"), "任务有明确奖励：" + task["name"])
	ok(TaskBrief.reward({"t": "challenge", "domain": {"depth": 3, "width": 4, "carryEnemies": true}}).contains("1-4"), "挑战奖励详情读取当前地图尺寸，不写死转场位置")

## 往对局里放一件藏品；was_active=true 时直接标成已激活（省去凑牌型的麻烦）
func _give_relic(g: Game, key: String, was_active: bool) -> Dictionary:
	var r: Dictionary = g.make_relic(g._relic_def(key))
	g.relics.append(r)
	if was_active:
		assert(not r.get("equip", false), "装备必须使用持有者的牌来激活")
		r["activations"] = 1
		g._refresh_all_chars()
	return r

## 激活安比尔的能力组合：①=连号 2/3/4（避开 ② 的 1）；②=两张 1；
## ④=三张红色（2♥/2♦/3♥，不含 1，免得顺手点亮 ②）
func _glaze_cards(g: Game, has_a2: bool, has_a4: bool) -> Array:
	var out: Array = g.craft_cards({"tokens": [{"r": 2, "suit": "S"}, {"r": 3, "suit": "C"}, {"r": 4, "suit": "S"}]})
	if has_a2:
		out.append_array(g.craft_cards({"tokens": [{"r": 1, "suit": "C"}, {"r": 1, "suit": "S"}]}))
	if has_a4:
		out.append_array(g.craft_cards({"tokens": [{"r": 2, "suit": "H"}, {"r": 2, "suit": "D"}, {"r": 3, "suit": "H"}]}))
	return out

func _test_generic6() -> void:
	var g := Game.new()
	g.begin_setup(["melan", "kroos"])
	var c = g.char_by_key["melan"]
	var before: int = g.atk_of(c)
	c["upgrade"].append({"id": "t6s", "rank": 6, "suit": "S"})
	g.refresh_char(c)
	# 玫兰莎的 a2（CD 6 无限升级，攻+1）与泛用升级（每张 6 攻+1）叠算
	ok(g.atk_of(c) == before + 2, "升级区一张 6 → 攻击力 +2（无限升级 +1、泛用 +1）")
	c["upgrade"].append({"id": "t6h", "rank": 6, "suit": "H"})
	g.refresh_char(c)
	ok(g.atk_of(c) == before + 4, "升级区两张 6 → 攻击力 +4")

func _test_multi_action() -> void:
	var g := Game.new()
	g.begin_setup(["melan", "kroos"])
	g.hand = [
		{"id": "x1", "rank": 3, "suit": "S"},
		{"id": "x2", "rank": 3, "suit": "S"},
	]
	g.discard = [{"id": "x0", "rank": 3, "suit": "S"}]
	var first := g.play_card(0, false)
	ok(first and g.phase == "dispatch", "第一张牌进入调度")
	var c1 = g.pending["char"] if g.pending != null else null
	g.do_action("skip")
	var second := g.play_card(0, false)
	ok(second and g.phase == "dispatch", "同一回合第二张牌也能调度")
	var c2 = g.pending["char"] if g.pending != null else null
	ok(c1 != null and c2 != null and c1["key"] == c2["key"], "同一角色一回合内可被调度两次")
	if c2 != null:
		g.do_action("skip")

func _test_command() -> void:
	# 克洛丝②战术翻滚：统领，出牌阶段一次
	var g := Game.new()
	g.begin_setup(["melan", "kroos"])
	var k: Dictionary = g.char_by_key["kroos"]
	k["upgrade"] = g.craft_cards({"tokens": [{"v": "X"}, {"v": "X"}]})
	g.refresh_char(k)
	ok(g.active(k, "a2"), "克洛丝战术翻滚已激活")
	ok(g.can_use_command(k, k["def"]["abilities"][1]), "出牌阶段可发动统领")
	var ok_use := g.use_command(k, k["def"]["abilities"][1])
	ok(ok_use and g.pending != null and String(g.pending["type"]) == "moveTarget", "统领把角色置于移行选格")
	if g.pending != null and g.pending["targets"].size() > 0:
		var t = g.pending["targets"][0]
		g.choose_move_target(int(t["y"]), int(t["x"]))
	ok(g.phase == "play" and g.pending == null, "统领移行后仍在出牌阶段、不占调度")
	ok(not g.can_use_command(k, k["def"]["abilities"][1]), "同一种统领本阶段不可再次发动")

	# 芬①前进者长枪：发动后进入选牌状态，选中的牌当♣打出
	var g2 := Game.new()
	g2.begin_setup(["melan", "fang"])
	var f: Dictionary = g2.char_by_key["fang"]
	ok(g2.active(f, "a1"), "芬核心已激活（自带核心升级牌）")
	g2.discard = [{"id": "d0", "rank": 3, "suit": "C"}]
	g2.hand = [{"id": "h1", "rank": 5, "suit": "S"}]
	g2.phase = "play"
	ok(not g2.has_legal_play(), "未发动统领时 5♠ 无法当♣打出")
	var used := g2.use_command(f, f["def"]["abilities"][0])
	ok(used and String(g2.pending["type"]) == "wildPick", "发动统领后进入选牌状态")
	ok(g2.pick_wild_card(0), "选中的 5♠ 当作♣打出成功")
	ok(g2.hand.is_empty(), "该牌进入弃牌堆")
	var last_card: Dictionary = g2.discard[g2.discard.size() - 1]
	ok(String(last_card["suit"]) == "S", "进入弃牌堆后花色恢复为原来的♠")
	ok(g2.phase == "dispatch", "出牌后进入调度阶段")

	# 芬①：当♣也打不出去时应撤销发动、牌留在手里
	var g4 := Game.new()
	g4.begin_setup(["melan", "fang"])
	var f4: Dictionary = g4.char_by_key["fang"]
	g4.discard = [{"id": "e0", "rank": 3, "suit": "H"}]
	g4.hand = [{"id": "e1", "rank": 5, "suit": "S"}]
	g4.phase = "play"
	ok(g4.use_command(f4, f4["def"]["abilities"][0]), "再次发动统领")
	ok(not g4.pick_wild_card(0), "当♣也无法打出")
	ok(g4.hand.size() == 1, "牌留在调度区")
	ok(g4.pending == null and int(f4["flags"].get("cmd_a1", -1)) != g4.round, "撤销了这次统领发动")

	# 芬⑤藏锋：多段基础行动必须由玩家逐段选择
	var g5 := Game.new()
	g5.begin_setup(["melan", "fang"])
	var f5: Dictionary = g5.char_by_key["fang"]
	f5["upgrade"].append_array(g5.craft_cards({"allOf": [
		{"tokens": [{"r": 1}, {"r": 2}, {"r": 3}, {"r": 4}, {"r": 5}, {"r": 6}]},
		{"count": 9},
	]}))
	g5.refresh_char(f5)
	ok(g5.active(f5, "a5"), "藏锋已激活")
	f5["dispatched"] = 6
	f5["flags"]["dispatching"] = true
	g5.phase = "dispatch"
	g5.pending = {"type": "action", "char": f5}
	g5.do_action("tactic")
	ok(String(g5.pending["type"]) == "tacticPick", "进入战术选择")
	g5.choose_tactic("a5")
	ok(String(g5.pending["type"]) == "action" and bool(g5.pending.get("multi", false)), "藏锋第一段等玩家选择")
	var mv_targets := g5.move_targets(f5)
	if mv_targets.size() > 0:
		var mt = mv_targets[0]
		g5.do_action("move")
		g5.choose_move_target(int(mt["y"]), int(mt["x"]))
		ok(String(g5.pending["type"]) == "action" and bool(g5.pending.get("multi", false)), "第一段结束后继续等玩家选择")
	ok(g5.available_actions(f5).size() <= 4, "藏锋只给出基础行动选项")

	# 暗索⑤狼蛛：统领 → 依次攻击/移行/占领
	var g3 := Game.new()
	g3.begin_setup(["melan", "rope"])
	var r: Dictionary = g3.char_by_key["rope"]
	r["upgrade"].append_array(g3.craft_cards({"count": 5, "color": "black"}))
	g3.refresh_char(r)
	ok(g3.active(r, "a5"), "狼蛛已激活")
	var ab5: Dictionary = r["def"]["abilities"][4]
	ok(g3.can_use_command(r, ab5), "狼蛛可发动")
	var used3 := g3.use_command(r, ab5)
	ok(used3, "狼蛛统领发动成功")
	ok(g3.pending != null or g3.phase != "play", "狼蛛进入序列执行")
	# 逐步取消，序列应能收尾且不崩
	var guard := 0
	while g3.pending != null and guard < 8:
		g3.cancel()
		guard += 1
	ok(g3.phase == "play" or g3.phase == "over", "序列结束后状态合法")

func _test_wheel() -> void:
	var g := Game.new()
	var keys: Array = []
	for c in g.setup_choices:
		keys.append(c["key"])
	g.begin_setup([keys[0], keys[1]])
	g.round = 9
	g.start_round()
	ok(g.in_challenge, "T10 触发挑战领域")
	ok(g.rooms.size() == 5, "挑战领域 5 个房间")
	var empty_tasks := true
	for r in g.rooms:
		if not r.get("tasks", []).is_empty():
			empty_tasks = false
	ok(empty_tasks, "挑战领域房间没有任务")
	var soldier = null
	for e in g.enemies:
		if String(e["key"]) == "soldier":
			soldier = e
	ok(soldier != null, "士兵在挑战领域登场")
	if soldier != null:
		g.damage_enemy(soldier, 99, {})
		ok(not g.in_challenge, "击败士兵后离开挑战领域")
		ok(g.level_won, "关卡完成")

func C(rank: int, suit: String) -> Dictionary:
	return {"id": "t%d%s" % [rank, suit], "rank": rank, "suit": suit}

func tok(v: String, add: int = 0) -> Dictionary:
	return {"v": v, "add": add, "mul": 1}

func _test_cd() -> void:
	var spec := {"tokens": [tok("X"), tok("X", 1), tok("X", 2)]}
	ok(CardDB.check([C(3, "S"), C(4, "H"), C(5, "C")], spec)["ok"], "X X+1 X+2 连续三张")
	ok(not CardDB.check([C(3, "S"), C(5, "H"), C(6, "C")], spec)["ok"], "X X+1 X+2 断号不成立")
	ok(CardDB.check([C(6, "S"), C(6, "H"), C(6, "C")], {"tokens": [{"r": 6}, {"r": 6}, {"r": 6}]})["ok"], "6 6 6")
	ok(not CardDB.check([C(6, "S"), C(5, "H")], {"tokens": [{"r": 6}, {"r": 6}]})["ok"], "6 6 不足")
	ok(not CardDB.check([C(2, "S"), C(2, "H")], {"tokens": [{"cls": "B"}, {"cls": "B"}]})["ok"], "B B 不接受 2")
	ok(CardDB.check([C(4, "S"), C(5, "H")], {"tokens": [{"cls": "B"}, {"cls": "B"}]})["ok"], "B B（4 5）")
	ok(CardDB.check([C(1, "H"), C(3, "D"), C(6, "H")], {"count": 3, "color": "red"})["ok"], "三张红牌")
	ok(not CardDB.check([C(1, "S"), C(3, "D")], {"count": 3, "color": "red"})["ok"], "红牌不足")
	ok(CardDB.check([C(6, "S"), C(6, "H"), C(6, "D"), C(5, "C"), C(2, "S")], {"sumMin": 25})["ok"], "点数和 ≥25")
	var unlimited := {"tokens": [{"r": 6}], "unlimited": true}
	var sixes: Array = []
	for i in 5:
		sixes.append(C(6, "S"))
	ok(CardDB.count_matches(sixes, unlimited) == 5, "无限升级计数 5")
	var both := {"allOf": [{"tokens": [{"r": 1}, {"r": 2}, {"r": 3}]}, {"count": 3}]}
	ok(CardDB.check([C(1, "S"), C(2, "H"), C(3, "C")], both)["ok"], "CD①+CD② 可重叠")
	ok(CardDB.text({"tokens": [tok("X"), tok("X", 1)]}) != "", "CD 文本非空")

func _test_setup() -> void:
	var g := Game.new()
	ok(g.setup_choices.size() == 4, "开局四选")
	ok(g.phase == "setup", "初始 phase=setup")
	var keys: Array = []
	for c in g.setup_choices:
		keys.append(c["key"])
	g.begin_setup([keys[0], keys[1]])
	ok(g.phase == "play", "开局后进入 play")
	ok(g.front_chars().size() == 2, "两名角色在场")
	ok(g.core_hp == 20, "核心 HP 20")
	ok(g.hand.size() == 4, "首轮抽 4")
	for c in g.front_chars():
		var cores: Array = c.def.abilities.filter(func(ab): return ab.get("core", false))
		ok(cores.is_empty() or g.active(c, cores[0].key), "招募激活定义中指定的核心能力")

func _test_dispatch_progress() -> void:
	var g := _longmen()
	g.enemies.clear()
	g.discard = [C(3, "D")]
	g.hand = [C(2, "H"), C(3, "H"), C(3, "C"), C(3, "S")]
	ok(not g.play_card(0) and g.dispatch_progress == 0 and g.hand.size() == 4, "无效出牌不改变调度进度或手牌")
	ok(g.play_card(1) and g.dispatch_progress == 1 and g.phase == "play", "成功打出同点数牌且无人响应：累计一层")
	ok(g.play_card(1) and g.dispatch_progress == 2, "第二次无人响应累计至两层")
	ok(g.play_card(1) and g.pending != null and g.dispatch_progress == 2, "有人响应不会累计或清空调度进度")
	g.do_action("skip")
	ok(g.dispatch_progress == 2 and g.phase == "play", "被调度后待机不累计进度")
	g.hand = [C(4, "H")]
	g.draw_deck = [C(5, "C"), C(1, "S"), C(2, "S"), C(3, "D"), C(4, "C")]
	ok(g.stuck_pass(0) and g.dispatch_progress == 2, "无牌可打而弃牌过牌，不增加进度")
	_finish_longmen_enemy(g)
	ok(g.round == 2 and g.hand.size() == 4 and g.dispatch_progress == 2, "下轮抽 4 张，保留调度进度")
	ok(g.play_card(0) and g.dispatch_progress == 0 and g.hand.size() == 4 and g.hand.back() == C(5, "C"), "满三层立即清零并补一张调度牌")
	ok(g.play_card(3) and g.dispatch_progress == 1, "奖励牌可继续出牌，开启下一轮累计")
	g.new_game(0)
	ok(g.dispatch_progress == 0, "新开一局重置调度进度")

	g = _longmen(0, ["fang", "melan"])
	var fang: Dictionary = g.char_by_key["fang"]
	fang["upgrade"] = g.craft_cards(fang["def"]["abilities"][0]["cd"])
	g.refresh_char(fang)
	g.pending = {"type": "wildPick", "char": fang}
	g.discard = [C(2, "C")]
	g.hand = [C(6, "H")]
	ok(g.pick_wild_card(0) and g.pending != null and g.pending["char"] == fang and g.dispatch_progress == 0, "芬统领按实际响应花色计算，不会误判无人调度")

func _test_games(n: int) -> void:
	var total_rounds := 0
	var wins := 0
	var stuck := 0
	var inv := 0
	for i in n:
		var g := Game.new()
		var keys: Array = []
		for c in g.setup_choices:
			keys.append(c["key"])
		g.begin_setup([keys[0], keys[1]])
		var guard := 0
		var last_sig := ""
		var same := 0
		while g.phase != "over" and g.round <= 45 and guard < 40000:
			guard += 1
			# 不变量：调度阶段必须有一项待玩家处理的选择，否则界面没有任何按钮
			if g.phase == "dispatch" and g.pending == null:
				inv += 1
				if inv <= 3:
					print("  [不变量] 调度阶段 pending 为空（界面上没有可用按钮）")
					for li in range(maxi(0, g.logs.size() - 5), g.logs.size()):
						print("      log: " + str(g.logs[li].get("text", "")))
			var sig := "%s|%s|%d|%d" % [g.phase, str(g.pending["type"]) if g.pending != null else "-", g.hand.size(), g.round]
			if sig == last_sig:
				same += 1
				if same > 400:
					stuck += 1
					print("  [卡死] 第 %d 局停在 phase=%s pending=%s" % [i, g.phase, str(g.pending["type"]) if g.pending != null else "null"])
					for li in range(maxi(0, g.logs.size() - 6), g.logs.size()):
						print("      log: " + str(g.logs[li].get("text", "")))
					print("      enemies=%d queue=%d plan=%d over=%s won=%s" % [g.enemies.size(), g.enemy_queue.size(), g.enemy_plan.size(), str(g.game_over), str(g.level_won)])
					break
			else:
				last_sig = sig
				same = 0
			if not _drive(g):
				break
		total_rounds += g.round
		if g.level_won:
			wins += 1
	ok(stuck == 0, "无卡死")
	ok(inv == 0, "调度阶段不会出现 pending 为空的空转状态")
	print("  平均轮数 %.1f，通关 %d/%d" % [float(total_rounds) / float(n), wins, n])

func _drive(g: Game) -> bool:
	if g.phase in ["play", "dispatch"]:
		if not g.pending_upgrades.is_empty():
			g.auto_assign_upgrades()
			return true
		if _resolve_modal(g):
			return true
	match g.phase:
		"play":
			if g.pending != null:
				return _resolve(g)
			for i in g.hand.size():
				if g.can_play(g.hand[i], null):
					g.play_card(i)
					return true
			# 芬的通配：把一张牌当作 ♣ 打出
			if g.has_legal_play():
				for i in g.hand.size():
					g.play_card(i, true)
					if g.phase != "play" or g.discard.size() > 0:
						return true
			g.end_play_phase()
			return true
		"dispatch":
			if g.pending == null:
				g.end_dispatch_char()
				return true
			var p: Dictionary = g.pending
			if String(p["type"]) == "action":
				var acts: Array = g.available_actions(p["char"])
				for want in ["attack", "occupy", "move", "skip"]:
					for a in acts:
						if a["kind"] == want and a["ok"]:
							g.do_action(want)
							return true
				g.do_action("skip")
				return true
			return _resolve(g)
		"discard":
			g.discard_card(0)
			return true
		"enemy":
			g.enemy_step()
			return true
		"setup":
			return false
		"over":
			return false
	return false

func _resolve(g: Game) -> bool:
	var p: Dictionary = g.pending
	match String(p["type"]):
		"yunjiCells", "yunjiStep":
			for target in p.targets:
				if not p.get("picked", []).has(target):
					g.choose_yunji_cell(target.y, target.x)
					break
		"attackTarget":
			g.choose_attack_target(p["targets"][0]["uid"])
		"attackMulti":
			for e in p["targets"]:
				g.choose_attack_target(e["uid"])
			g.confirm_multi_attack()
		"remoteOccupy":
			var target: Dictionary = p["targets"][0]
			g.choose_remote_occupy(target["pos"], target["task"]["id"])
		"fangSupport":
			g.choose_fang_support(p["targets"][0]["key"])
		"assistPick":
			g.choose_assist_target(p["targets"][0]["key"])
		"cameraDiscard":
			for i in g.hand.size():
				if g.pick_camera_discard(i):
					break
		"chainPick":
			g.choose_chain_enemy(p["enemies"][0]["uid"])
		"moveTarget":
			var t: Dictionary = p["targets"][0]
			g.choose_move_target(int(t["y"]), int(t["x"]))
		"occupyTarget":
			g.choose_occupy_task(p["tasks"][0]["id"])
		"tacticPick":
			g.choose_tactic(p["tactics"][0]["key"])
		"tacticDir":
			g.choose_tactic_dir("front")
		"tacticEnemy":
			g.choose_tactic_enemy(g.enemies[0]["uid"])
		"snakekMode":
			g.choose_snakek_mode("damage")
		"shieldPick":
			var ex := String(p.get("exclude", ""))
			var pick_key := ""
			for x in g.front_chars():
				if String(x["key"]) != ex:
					pick_key = String(x["key"])
					break
			if pick_key == "":
				g.skip_choice()
			else:
				g.choose_shield_char(pick_key)
		_:
			g.cancel()
	return true

func _test_tactic() -> void:
	var g := Game.new()
	var keys: Array = []
	for c in g.setup_choices:
		keys.append(c["key"])
	g.begin_setup([keys[0], keys[1]])
	# 给首位角色塞满升级牌，检查激活与无限升级
	var c: Dictionary = g.front_chars()[0]
	var made: Array = g.craft_cards({"count": 12})
	c["upgrade"].append_array(made)
	g.refresh_char(c)
	ok(c["upgrade"].size() >= 12, "升级区可扩容")
	var any_active := false
	for ab in c["def"]["abilities"]:
		if g.active(c, ab["key"]):
			any_active = true
	ok(any_active, "至少激活一个能力")

	# ---- 装备藏品：留春（◆10）必须给装备者一个限定战术
	var g6 := Game.new()
	g6.begin_setup(["melan", "kroos"])
	var m6: Dictionary = g6.char_by_key["melan"]
	m6["equip"] = _give_relic(g6, "r10", false)
	m6["upgrade"].append_array(g6.craft_cards(m6["equip"]["cd"]))
	g6.refresh_char(m6)
	var tacs: Array = g6.available_tactics(m6)
	var has_liuchun := false
	for t in tacs:
		if String(t.get("key", "")) == "eq_r10":
			has_liuchun = true
	ok(has_liuchun, "留春为装备者提供限定战术")
	var up_before: int = m6["upgrade"].size()
	var hand_before: int = g6.hand.size()
	m6["flags"]["dispatching"] = true
	g6.phase = "dispatch"
	g6.pending = {"type": "action", "char": m6}
	g6.do_action("tactic")
	ok(String(g6.pending["type"]) == "tacticPick", "留春进入战术选择")
	g6.choose_tactic("eq_r10")
	ok(g6.hand.size() == hand_before + up_before, "留春复制全部升级牌到调度区")

	# ---- 桂花杯：识梅（◆4）：只给装备者本人添加 ♣（@后老文案「前后三格」已作废）
	var g7 := Game.new()
	g7.begin_setup(["melan", "rope"])
	var m7: Dictionary = g7.char_by_key["melan"]
	m7["equip"] = _give_relic(g7, "r4", false)
	m7["upgrade"].append_array(g7.craft_cards(m7["equip"]["cd"]))
	g7.refresh_char(m7)
	var near: Dictionary = g7.char_by_key["rope"]
	var y7 := int(m7["pos"]["y"])
	var x7 := int(m7["pos"]["x"])
	ok(g7.char_suits(m7).has("C"), "识梅为装备者本人添加 ♣")
	near["pos"] = {"y": y7, "x": x7 + 3}
	ok(not g7.char_suits(near).has("C"), "识梅不再覆盖前后三格（旧文案已作废）")
	near["pos"] = {"y": y7, "x": x7}

	# ---- 果腹（◆12）：移行后手牌无该花色 → 追加基础行动
	var g8 := Game.new()
	g8.begin_setup(["melan", "kroos"])
	_give_relic(g8, "r12", true)
	g8.hand = [{"suit": "D", "rank": 2}, {"suit": "D", "rank": 3}, {"suit": "D", "rank": 4}]
	var m8: Dictionary = g8.char_by_key["melan"]
	m8["flags"]["dispatching"] = true
	g8.phase = "dispatch"
	g8.pending = {"type": "moveTarget", "char": m8, "targets": g8.move_targets(m8)}
	g8.choose_move_target(1, 2)
	ok(g8.pending != null and g8.pending.get("assist_title", "") == "果腹" and m8["flags"].get("guofu_running", false), "果腹触发追加基础行动")
	g8.do_action("skip")
	ok(g8.phase == "play" and not m8["flags"].has("guofu_running"), "果腹待机不中断原调度流程")

	# ---- 缓冲：先于防护抵扣伤害
	var g9 := Game.new()
	g9.begin_setup(["melan", "kroos"])
	var m9: Dictionary = g9.char_by_key["melan"]
	m9["buffer"] = 2
	var hp0: int = g9.core_hp
	g9.damage_char(m9, 3, null)
	ok(g9.core_hp == hp0, "缓冲完全抵消一次伤害")
	ok(int(m9["buffer"]) == 1, "缓冲消耗一层")
	g9.damage_char(m9, 3, null)
	ok(g9.core_hp == hp0, "第二层缓冲再抵消一次")
	ok(int(m9["buffer"]) == 0, "缓冲被耗尽")
	g9.damage_char(m9, 3, null)
	ok(g9.core_hp == hp0 - 3, "缓冲耗尽后正常掉血")

	# ---- 克洛丝③ CD 为 X X+1 X+2，且移动后可自选攻击目标
	var k9: Dictionary = g9.char_by_key["kroos"]
	var cd3: Dictionary = k9["def"]["abilities"][2]["cd"]
	ok(cd3["tokens"].size() == 3 and int(cd3["tokens"][2].get("add", 0)) == 2, "克洛丝③ CD 为 X X+1 X+2")

	# ---- 操控：蛇屠箱① 攻击后由玩家选择获得防护的角色
	var g10 := Game.new()
	g10.begin_setup(["melan", "kroos"])
	var s10: Dictionary = g10.char_by_key["melan"]
	s10["shield"] = 0
	g10.choice_queue.append({"kind": "shield", "char": s10, "amount": 2})
	g10.after_action(s10)
	ok(g10.pending != null and String(g10.pending.get("type", "")) == "shieldPick", "蛇屠箱①进入选择防护目标状态")
	g10.choose_shield_char("kroos")
	ok(int(g10.char_by_key["kroos"]["shield"]) >= 2, "被选中的角色获得防护")


## ------------------------------------------------------------------ 藏品升级区

func _test_relics() -> void:
	# ---- 规则 54：藏品获得时未激活，凑齐〖CD〗后才生效
	var g := Game.new()
	g.begin_setup(["melan", "kroos"])
	var m: Dictionary = g.char_by_key["melan"]
	var r19: Dictionary = _give_relic(g, "r19", false)
	m["equip"] = r19
	g.refresh_char(m)
	var rng0: int = int(m["stats"]["range"])
	ok(not g.relic_active(r19), "厄运火杆获得时未激活")
	ok(not g.has_relic("r19"), "未激活藏品的 has_relic 为 false")
	ok(rng0 == 1, "未激活的厄运火杆不提供射程")
	m["upgrade"] = g.craft_cards({"tokens": [{"r": 6, "suit": "S"}]})
	g.refresh_char(m)
	ok(not g.relic_active(r19), "一张 6 不足以激活厄运火杆")
	m["upgrade"].append(Game.make_card({"r": 6, "suit": "H"}))
	g.refresh_relic(r19)
	ok(g.relic_active(r19), "厄运火杆凑齐 ⑥⑥ 后激活")
	ok(g.has_relic("r19"), "激活后 has_relic 为 true")
	ok(int(m["stats"]["range"]) == rng0 + 2, "激活后厄运火杆提供射程 +2")
	ok(g.equip_relic(m) == r19, "激活后 equip_relic 返回该藏品")

	# ---- 一件牌只能参与一次激活：两张 ⑥ 只够激活一次
	ok(g.relic_count("r19") == 1, "两张 ⑥ 只激活一次")
	ok(g.relic_max_activations(r19) == 1, "厄运火杆最多激活 1 次")

	# ---- 无限升级（◆20 璀璨悲泣）：5 张 → 1 次，10 张 → 2 次
	var g2 := Game.new()
	g2.begin_setup(["melan", "kroos"])
	var r20: Dictionary = _give_relic(g2, "r20", false)
	ok(g2.relic_max_activations(r20) == -1, "璀璨悲泣为无限升级")
	var mk: Dictionary = g2.char_by_key["melan"]
	var pct0: int = g2.damage_pct(mk)
	ok(not g2.has_relic("r20"), "璀璨悲泣未激活时无加成")
	r20["upgrade"].append_array(g2.craft_cards({"count": 5, "cls": "B"}))
	g2.refresh_relic(r20)
	ok(g2.relic_count("r20") == 1, "5 张达标牌 → 激活 1 次")
	ok(g2.damage_pct(mk) == pct0 + 100, "璀璨悲泣 1 次 → 伤害 +100%")
	r20["upgrade"].append_array(g2.craft_cards({"count": 5, "cls": "B"}))
	g2.refresh_relic(r20)
	ok(g2.relic_count("r20") == 2, "10 张达标牌 → 激活 2 次（两张牌各算一次）")
	ok(g2.damage_pct(mk) == pct0 + 200, "璀璨悲泣 2 次 → 伤害 +200%")

	# ---- 装备类战术的激活门槛：◆10 留春未激活时不出现在战术里
	var g3 := Game.new()
	g3.begin_setup(["melan", "kroos"])
	var m3: Dictionary = g3.char_by_key["melan"]
	var r10: Dictionary = _give_relic(g3, "r10", false)
	m3["equip"] = r10
	var has_eq := false
	for t in g3.available_tactics(m3):
		if String(t.get("key", "")) == "eq_r10":
			has_eq = true
	ok(not has_eq, "留春未激活 → 不提供战术")
	ok(g3.equip_tactic(m3).is_empty(), "留春未激活 → equip_tactic 为空")
	m3["upgrade"].append_array(g3.craft_cards({"tokens": [{"r": 1, "suit": "S"}, {"r": 1, "suit": "H"}]}))
	g3.refresh_relic(r10)
	var has_eq2 := false
	for t in g3.available_tactics(m3):
		if String(t.get("key", "")) == "eq_r10":
			has_eq2 = true
	ok(has_eq2, "留春激活 → 战术出现")

	# ---- ◆4~◆7 桂花杯：装备者的所属花色添加对应花色（@后老文案全部作废）
	# [藏品, 追加花色, 装备者] —— 装备者的本色故意不等于追加花色
	var cups := [["r4", "C", "melan"], ["r5", "D", "melan"], ["r6", "H", "melan"], ["r7", "S", "kroos"]]
	for row in cups:
		var gk := Game.new()
		gk.begin_setup(["melan", "kroos"])
		var rk := String(row[0])
		var want := String(row[1])
		var holder: Dictionary = gk.char_by_key[String(row[2])]
		var other: Dictionary = gk.char_by_key["kroos" if String(row[2]) == "melan" else "melan"]
		var rc: Dictionary = _give_relic(gk, rk, false)
		holder["equip"] = rc
		gk.refresh_char(holder)
		var other_before: int = gk.char_suits(other).size()
		ok(not gk.char_suits(holder).has(want), rk + " 未激活 → 所属花色不含 " + want)
		holder["upgrade"].append_array(gk.craft_cards(rc["cd"]))
		gk.refresh_relic(rc)
		ok(gk.char_suits(holder).has(want), rk + " 激活 → 装备者所属花色含 " + want)
		ok(gk.char_suits(other).size() == other_before, rk + " 只影响装备者")

	# 旧◆6 文案（♥ 角色被调度 → 再调度装备者）已作废：不应再有追加调度
	var g6 := Game.new()
	g6.begin_setup(["melan", "hibisc"])
	var h6: Dictionary = g6.char_by_key["hibisc"]
	var m6: Dictionary = g6.char_by_key["melan"]
	var rc6: Dictionary = _give_relic(g6, "r6", false)
	m6["equip"] = rc6
	m6["upgrade"].append_array(g6.craft_cards(rc6["cd"]))
	g6.refresh_relic(rc6)
	g6.dispatch_queue = [h6]
	g6.next_dispatch()
	ok(not g6.dispatch_queue.has(m6), "桃染不再追加调度（旧文案已作废）")
	if g6.pending != null:
		g6.do_action("skip")

	# ---- ◆13 复得之轮：装备类藏品被移除后（换装）再获得一件相同藏品
	var g5 := Game.new()
	g5.begin_setup(["melan", "kroos"])
	_give_relic(g5, "r13", true)
	var m5: Dictionary = g5.char_by_key["melan"]
	g5.choose_relic("r19")
	var first: Dictionary = g5.modal["relic"]
	m5["upgrade"].append_array(g5.craft_cards(first["cd"]))
	g5.choose_equip_target("melan")
	ok(g5.relic_count("r19") == 1, "凑齐持有者 CD 后激活旧装备")
	g5.choose_relic("r10")
	var n_before: int = g5.relics.size()
	g5.choose_equip_target("melan")
	ok(g5.relics.size() == n_before and not g5.relics.any(func(r): return is_same(r, first)), "换装移除装备 → 复得之轮再给一份同款藏品")
	ok(g5.relic_count("r19") == 0 and not g5.relic_active(first), "摘下装备后立即失活")
	var copy: Dictionary = g5.relics.back()
	ok(not g5.relic_active(copy), "复得的新藏品是未激活状态")
	var wearer: Dictionary = g5.char_by_key["kroos"]
	wearer["upgrade"].append_array(g5.craft_cards(copy["cd"]))
	ok(g5.modal != null and is_same(g5.modal["relic"], copy), "复得时给有空装备槽的干员新装备选择")
	g5.choose_equip_target("kroos")
	ok(g5.relic_count("r19") == 1 and g5.relic_holder(first).is_empty() and is_same(g5.relic_holder(copy), wearer), "同编号副本只读取自己的持有者")

## ---------------------------------------------------------- 升级牌 → 藏品升级区

## 装备不单独收牌；持有者升级区凑齐、失去牌型都会影响装备效果。
func _test_relic_upgrade_assign() -> void:
	var g := Game.new()
	g.begin_setup(["melan", "kroos"])
	var m: Dictionary = g.char_by_key["melan"]
	var r18: Dictionary = _give_relic(g, "r18", false)
	m["equip"] = r18
	m["upgrade"] = []
	g.refresh_char(m)
	ok(is_same(g.relic_zone(r18), m["upgrade"]), "装备和持有者读的是同一个升级数组")
	ok(not g.relic_active(r18), "古堡的子嗣获得时未激活")
	ok(g.equip_relic(m).is_empty(), "未激活 → equip_relic 返回空（对照）")
	ok(int(m["stats"]["range"]) == 1, "未激活 → 攻击距离不变（对照）")

	var cards: Array = g.craft_cards(r18["cd"])
	ok(cards.size() == 3, "◆18 的 CD 是三张 X")
	for card in cards:
		g.pending_upgrades.append({"card": card, "assigned": null})
	g.modal = {"type": "upgrade"}
	g.assign_upgrade_to_relic("r18")
	ok(g.pending_upgrades.size() == 3 and not r18.has("upgrade"), "装备拒绝独立收牌，不消耗待分配牌")
	for i in range(1, 3):
		g.assign_upgrade("melan")
		ok(not g.relic_active(r18), "放了 " + str(i) + " 张，还没凑齐")
	ok(g.pending_upgrades.size() == 1, "前 2 张已进入升级区")
	g.assign_upgrade("melan")
	ok(g.relic_active(r18), "凑齐 X X X → 藏品激活")
	ok(g.equip_relic(m) == r18, "激活后 equip_relic 返回该藏品")
	ok(int(m["stats"]["range"]) == 0, "◆18 激活 → 攻击距离变为 0")
	ok(g.pending_upgrades.is_empty() and g.modal == null, "牌发完 → modal 关闭")

	m["upgrade"].pop_back()
	g.refresh_char(m)
	ok(not g.has_relic("r18") and int(m["stats"]["range"]) == 1, "角色失去构成 CD 的牌 → 装备失活并撤销射程效果")

	# 无限升级藏品（◆20 璀璨悲泣）激活后仍可继续放牌
	var g2 := Game.new()
	g2.begin_setup(["melan", "kroos"])
	var r20: Dictionary = _give_relic(g2, "r20", false)
	for card in g2.craft_cards({"count": 5, "cls": "B"}):
		g2.pending_upgrades.append({"card": card, "assigned": null})
	g2.modal = {"type": "upgrade"}
	for i in 5:
		g2.assign_upgrade_to_relic("r20")
	ok(g2.relic_count("r20") == 1, "5 张达标牌 → 璀璨悲泣激活 1 次")
	g2.pending_upgrades.append({"card": g2.craft_cards({"count": 5, "cls": "B"})[0], "assigned": null})
	g2.assign_upgrade_to_relic("r20")
	ok(g2.pending_upgrades.is_empty(), "无限升级藏品激活后仍能继续放牌")

## 同一件装备类藏品不能同时挂在两名角色身上
func _test_equip_exclusive() -> void:
	var g := Game.new()
	g.begin_setup(["melan", "kroos"])
	var m: Dictionary = g.char_by_key["melan"]
	var k: Dictionary = g.char_by_key["kroos"]
	g.choose_relic("r19")
	var r19: Dictionary = g.modal["relic"]
	g.choose_equip_target("fang")
	ok(g.modal != null and g.relic_holder(r19).is_empty(), "不能给不在候选中的角色装备")
	m["upgrade"].append_array(g.craft_cards(r19["cd"]))
	g.choose_equip_target("melan")
	ok(int(m["stats"]["range"]) == 3, "厄运火杆读取玫兰莎的牌，射程 3")
	ok(g.modal == null, "装备完毕 → modal 关闭")
	g.choose_equip_target("kroos")
	ok(k["equip"] == null and is_same(m["equip"], r19), "获得流程结束后不能给已有装备换人")

## upgrade_targets()：角色在前、未激活藏品在后
func _test_upgrade_targets() -> void:
	var g := Game.new()
	g.begin_setup(["melan", "kroos"])
	_give_relic(g, "r19", false)     # 未激活的装备类藏品 → 不单独放牌
	_give_relic(g, "r11", false)     # 未激活的非装备藏品 → 同样可以攒牌
	_give_relic(g, "r15", true)      # 已激活的普通藏品 → 不列
	_give_relic(g, "r20", true)      # 无限升级藏品 → 可以一直放牌
	var t: Array = g.upgrade_targets()
	var chars := 0
	var relic_keys: Array = []
	var first_relic := -1
	for i in t.size():
		var e: Dictionary = t[i]
		ok(bool(e.get("done", true)) == false, "upgrade_targets 的 done 恒为 false（" + String(e["key"]) + "）")
		ok(not String(e.get("name", "")).is_empty(), "upgrade_targets 元素有名字（" + String(e["key"]) + "）")
		if String(e["kind"]) == "char":
			chars += 1
			ok(first_relic < 0, "角色排在藏品之前")
		else:
			ok(String(e["kind"]) == "relic", "藏品目标的 kind 是 relic")
			if first_relic < 0:
				first_relic = i
			relic_keys.append(String(e["key"]))
	ok(chars == 2, "upgrade_targets 列出场上 2 名角色")
	ok(not relic_keys.has("r19"), "装备不提供独立分牌目标")
	ok(relic_keys.has("r11"), "未激活的非装备藏品也可攒牌")
	ok(not relic_keys.has("r15"), "已激活的普通藏品不列")
	ok(relic_keys.has("r20"), "已激活的无限升级藏品仍列出")

## ------------------------------------------------------------------ 安比尔跨层射程

func _test_glaze_range() -> void:
	# 2 层挑战领域：安比尔在 y=1，敌人在 y=2（跨层距离 5 格）
	var g := Game.new()
	g.begin_setup(["glaze", "kroos"])
	g.enter_challenge_domain({"depth": 2, "width": 5}, null)
	var gl: Dictionary = g.char_by_key["glaze"]
	ok(gl["on_field"], "安比尔在场")
	gl["pos"] = {"y": 1, "x": 3}
	gl["last_rank"] = 6
	var same: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 1})
	var cross: Dictionary = g.spawn_enemy("soldier", {"y": 2, "x": 3})
	cross["pos"] = {"y": 2, "x": 3}
	ok(g.distance(gl["pos"], cross["pos"]) == 5, "跨层目标距离 5")
	ok(g.distance(gl["pos"], same["pos"]) == 2, "同层目标距离 2")

	# 只有 ①：射程 3，跨层打不到
	gl["upgrade"] = _glaze_cards(g, false, false)
	g.refresh_char(gl)
	ok(g.active(gl, "a1") and not g.active(gl, "a4"), "只激活 ①")
	ok(int(gl["stats"]["range"]) == 3, "① → 射程 3")
	ok(not g.can_attack(gl, cross), "① 跨层距离 5 → 打不到")

	# ①+②：射程 2
	ok(g.atk_of(gl) == 4, "安比尔①攻击力 1 + 3 = 4")
	gl["upgrade"].append({"id": -550, "rank": 1, "suit": "C"})
	g.refresh_char(gl)
	ok(not g.active(gl, "a2"), "安比尔②仅有一张 1 不激活")
	gl["upgrade"] = _glaze_cards(g, true, false)
	g.refresh_char(gl)
	ok(g.active(gl, "a2"), "①+② 激活")
	ok(int(gl["stats"]["range"]) == 2, "①+② → 射程 2")
	ok(not g.can_attack(gl, cross), "①+② 跨层距离 5 → 打不到")

	# ①+④：基础射程 4，跨层 +1 = 5 → 能打到（这是用户说的「攻击范围不正常」）
	gl["upgrade"] = _glaze_cards(g, false, true)
	g.refresh_char(gl)
	ok(g.active(gl, "a4"), "④ 激活")
	ok(int(gl["stats"]["range"]) == 4, "①+④ → 基础射程 4")
	ok(g.effective_range(gl, cross["pos"]) == 5, "④ 让跨层有效射程 +1（4 → 5）")
	ok(g.can_attack(gl, cross), "①+④ 跨层距离 5 → 能打到")

	# ①+②+④：基础射程 3，跨层 +1 = 4 → 距离 5 仍打不到
	gl["upgrade"] = _glaze_cards(g, true, true)
	g.refresh_char(gl)
	ok(int(gl["stats"]["range"]) == 3, "①+②+④ → 基础射程 3")
	ok(g.effective_range(gl, cross["pos"]) == 4, "①+②+④ 跨层有效射程 4")
	ok(not g.can_attack(gl, cross), "①+②+④ 跨层距离 5 → 仍打不到")

	# 同层不受跨层加成影响
	ok(g.effective_range(gl, same["pos"]) == 3, "同层不享受跨层加成")

	# ◆18 古堡的子嗣「攻击距离变为 0」+ ④ 跨层：0 + 1 = 1
	var g2 := Game.new()
	g2.begin_setup(["glaze", "kroos"])
	var gl2: Dictionary = g2.char_by_key["glaze"]
	gl2["upgrade"] = _glaze_cards(g2, false, true)
	g2.refresh_char(gl2)
	gl2["equip"] = _give_relic(g2, "r18", false)
	gl2["upgrade"].append_array(g2.craft_cards(gl2["equip"]["cd"]))
	g2.refresh_char(gl2)
	ok(int(gl2["stats"]["range"]) == 0, "古堡的子嗣把射程压到 0")
	var cross2: Dictionary = g2.spawn_enemy("soldier", {"y": 1, "x": 3})
	cross2["pos"] = {"y": 2, "x": 3}
	gl2["pos"] = {"y": 1, "x": 3}
	ok(g2.effective_range(gl2, cross2["pos"]) == 1, "射程 0 + 跨层 +1 = 1")

func _test_enemy_str() -> void:
	var g := Game.new()
	g.begin_setup(["greyy", "fang"])
	while g.phase == "setup" and not g.setup_choices.is_empty():
		g.finish_recruit(String(g.setup_choices[0]))
	var gy = g.char_by_key.get("greyy", null)
	ok(gy != null, "格雷伊在场")
	if gy == null:
		return
	var e = g.enemies[0] if not g.enemies.is_empty() else null
	ok(e != null, "有敌人")
	if e == null:
		return
	# 固定空升级区，覆盖未激活的分支。
	gy["upgrade"].clear()
	g.refresh_char(gy)
	g.damage_enemy(e, 1, {"source": gy})
	ok(int(e.get("str", 0)) == 0, "a2 未激活时不减力量")
	var a2: Dictionary = gy["def"]["abilities"][1]["cd"]
	ok(CardDB.check(_ranks([3, 3]), a2)["ok"] and not CardDB.check(_ranks([1, 5]), a2)["ok"], "格雷伊②的 X X 必须是两张同点数牌")
	gy["upgrade"].append_array(g.craft_cards(a2))
	g.refresh_char(gy)
	ok(g.active(gy, "a2"), "a2 已激活")
	g.damage_enemy(e, 1, {"source": gy})
	ok(int(e["str"]) == -1, "a2 让敌人失去 1 点力量")
	var before := int(e["hp"])
	# 敌人攻击力应当被力量抵消 1
	var atk_before := int(e.get("atkEff", e["atk"])) + int(e.get("str", 0))
	ok(atk_before == int(e["atk"]) - 1, "敌人实际攻击力 -1")
	# 新一轮开始时清零
	g.start_round()
	ok(int(e.get("str", 0)) == 0, "新回合敌人力量清零")
	ok(int(e["hp"]) == before - 2 or int(e["hp"]) == before, "敌人 HP 未被误改")

## ------------------------------------------------------------------ 陈 / 镜匠

func _test_chen() -> void:
	var g := Game.new()
	g.begin_setup(["chen", "melan"])
	while g.phase == "setup" and not g.setup_choices.is_empty():
		g.finish_recruit(String(g.setup_choices[0]))
	var c = g.char_by_key.get("chen", null)
	ok(c != null and c["on_field"], "陈已上场")
	if c == null:
		return

	# ①天赐之刃：攻击力 -1，攻击额外一次
	c["upgrade"] = g.craft_cards({"tokens": [{"r": 3}, {"r": 3}]})
	g.refresh_char(c)
	ok(not g.active(c, "a1"), "陈① 两张同点数牌不能激活")
	c["upgrade"].append({"id": "chen_next", "rank": 4, "suit": "S"})
	g.refresh_char(c)
	ok(g.active(c, "a1"), "陈① 用 X X X+1 激活")
	ok(g.atk_of(c) == 0, "陈① 攻击力 1 → 0")
	ok(g.hit_count(c) == 2, "陈① 攻击额外造成一次伤害")

	# ②赤霄·拔刀：本轮获得 3 层力量
	c["upgrade"].append_array(g.craft_cards({"tokens": [{"v": "X"}, {"v": "X"}, {"v": "X"}]}))
	g.refresh_char(c)
	ok(g.active(c, "a2"), "陈② 已激活")
	g.run_tactic(c, c["def"]["abilities"][1])
	ok(g.str_of(c) == 3, "陈② 获得 3 层力量")

	# ③鞘击：击退 1 格 → 操控移动 0~1 格
	g.enemies.clear()
	var e = g.spawn_enemy("slug", {"y": 1, "x": 2})
	var uid := int(e["uid"]) if e != null else -1
	c["upgrade"].append_array(g.craft_cards({"tokens": [{"r": 1}]}))
	g.refresh_char(c)
	ok(g.active(c, "a3"), "陈③ 已激活")
	c["pos"] = {"y": 1, "x": 1}
	g.run_tactic(c, c["def"]["abilities"][2])
	ok(g.pending != null and String(g.pending["type"]) == "chenKick", "陈③ 进入选敌阶段")
	if g.pending != null and String(g.pending["type"]) == "chenKick":
		g.choose_chen_kick(uid)
	ok(e != null and int(e["pos"]["x"]) == 3, "陈③ 把敌人击退 1 格")
	ok(g.pending != null and String(g.pending["type"]) == "moveTarget", "陈③ 之后进入移行选择")
	if g.pending != null and String(g.pending["type"]) == "moveTarget" and not g.pending["targets"].is_empty():
		var t = g.pending["targets"][0]
		g.choose_move_target(int(t["y"]), int(t["x"]))
	ok(g.pending == null, "陈③ 结算完毕")

	# ④持刀格斗术：4 层防护 + 下回合护甲不足给 ♦ 牌
	c["upgrade"].append_array(g.craft_cards({"tokens": [{"cls": "A"}, {"cls": "A"}, {"cls": "A"}]}))
	g.refresh_char(c)
	ok(g.active(c, "a4"), "陈④ 已激活")
	c["shield"] = 0
	g.run_tactic(c, c["def"]["abilities"][3])
	ok(int(c["shield"]) == 4, "陈④ 获得 4 层防护")
	c["shield"] = 2
	var hand_before: int = g.hand.size()
	g.start_round()
	ok(g.hand.size() == hand_before + 5, "陈④ 防护不足 4 层 → 下回合多一张 ♦ 牌")
	ok(int(c["flags"].get("chenA4", -1)) == -1, "陈④ 标记已结算")

	# ⑤赤霄·绝影：统领，按顺序执行已激活战术 + 每次后攻击
	var g2 := Game.new()
	g2.begin_setup(["chen", "melan"])
	while g2.phase == "setup" and not g2.setup_choices.is_empty():
		g2.finish_recruit(String(g2.setup_choices[0]))
	var c2 = g2.char_by_key["chen"]
	c2["upgrade"] = g2.craft_cards({"tokens": [{"v": "X"}, {"v": "X"}, {"v": "X"}]})
	c2["upgrade"].append_array(g2.craft_cards({"allOf": [
		{"tokens": [{"r": 1}, {"r": 2}, {"r": 3}, {"r": 4}, {"r": 5}, {"r": 6}]},
		{"count": 6, "color": "red"},
	]}))
	g2.refresh_char(c2)
	ok(g2.active(c2, "a5"), "陈⑤ 已激活")
	var ab5: Dictionary = c2["def"]["abilities"][4]
	ok(g2.can_use_command(c2, ab5), "陈⑤ 可发动统领")
	ok(g2.available_tactics(c2).all(func(ab): return ab["key"] != "a5"), "陈⑤只列在出牌阶段统领，不再作为调度战术空耗行动")
	g2.use_command(c2, ab5)
	ok(g2.pending != null and String(g2.pending["type"]) == "chenA5", "陈⑤ 进入战术选择")
	if g2.pending != null and String(g2.pending["type"]) == "chenA5":
		var left: Array = g2.pending["left"]
		ok(left.has("a2") and left.has("a3") and left.has("a4"), "陈⑤ 列出已激活的其他战术")
		ok(not left.has("a5"), "陈⑤ 不含自身")
		g2.choose_chen_a5_run("a2")
	ok(g2.str_of(c2) == 3, "陈⑤ 执行了赤霄·拔刀")
	# 没有敌人时：战术用完 → 结束统领，回到出牌阶段
	if g2.pending != null and (String(g2.pending["type"]) == "chenA5" or String(g2.pending["type"]) == "chenA5Attack"):
		g2.end_chen_a5()
	ok(c2["flags"].get("chenA5", null) == null, "陈⑤ 结束后清理状态")

func _test_kaleido() -> void:
	var g := Game.new()
	g.begin_setup(["kaleido", "melan"])
	while g.phase == "setup" and not g.setup_choices.is_empty():
		g.finish_recruit(String(g.setup_choices[0]))
	var c = g.char_by_key.get("kaleido", null)
	ok(c != null and c["on_field"], "镜匠已上场")
	if c == null:
		return

	# ⑤多面镜：四张同点，非四个不同点；成功后四种花色均可调度。
	for ranks in [[1,2,3,4], [4,4,4,5], [4,4,4,4]]:
		c["upgrade"] = []
		for i in 4:
			c["upgrade"].append(Game.make_card({"r": ranks[i], "suit": Game.SUITS[i]}))
		g.refresh_char(c)
		ok(g.active(c, "a5") == (ranks == [4,4,4,4]), "镜匠⑤判定 %s" % [str(ranks)])
	for suit in Game.SUITS:
		g.phase = "play"
		g.pending = null
		g.modal = null
		g.hand = [Game.make_card({"r": 4, "suit": suit})]
		g.discard = [Game.make_card({"r": 4, "suit": "S"})]
		ok(g.play_card(0) and g.phase == "dispatch" and g.pending != null and (g.pending.get("char", {}).get("key", "") == "kaleido" or g.dispatch_queue.has(c)), "镜匠⑤ 打出 %s 后实际进入调度" % suit)
		g.dispatch_queue.clear()

	# ①内心投影：两个不同行动 + 失去 1 点 HP
	var g1 := Game.new()
	g1.begin_setup(["kaleido", "melan"])
	while g1.phase == "setup" and not g1.setup_choices.is_empty():
		g1.finish_recruit(String(g1.setup_choices[0]))
	var k = g1.char_by_key["kaleido"]
	k["upgrade"] = g1.craft_cards({"tokens": [{"r": 1}]})
	g1.refresh_char(k)
	ok(g1.active(k, "a1"), "镜匠① 已激活")
	g1.spawn_enemy("slug", {"y": 1, "x": 2})
	k["pos"] = {"y": 1, "x": 1}
	g1.dispatch_queue.push_back(k)
	g1.next_dispatch()
	ok(g1.pending != null and String(g1.pending["type"]) == "action", "镜匠① 调度后要求选行动")
	var hp_before: int = g1.core_hp
	g1.do_action("attack")
	if g1.pending != null and String(g1.pending["type"]) == "attackTarget":
		g1.choose_attack_target(int(g1.pending["targets"][0]["uid"]))
	ok(g1.pending != null and String(g1.pending["type"]) == "action", "第一个行动后继续要求第二个行动")
	ok(not g1._multi_allows(k, "attack"), "镜匠① 不能重复同一个行动")
	g1.cancel()
	if g1.pending != null and String(g1.pending["type"]) == "action":
		g1.do_action("move")
	if g1.pending != null and String(g1.pending["type"]) == "moveTarget" and not g1.pending["targets"].is_empty():
		var t = g1.pending["targets"][0]
		g1.choose_move_target(int(t["y"]), int(t["x"]))
	ok(g1.core_hp == hp_before - 1, "镜匠① 两个行动后失去 1 点 HP")

	# ②思维漫射：受到伤害后获得 4 层防护
	c["upgrade"].append_array(g.craft_cards({"tokens": [{"v": "X"}, {"v": "X"}]}))
	g.refresh_char(c)
	ok(g.active(c, "a2"), "镜匠② 已激活")
	c["shield"] = 0
	g.damage_char(c, 3)
	ok(int(c["shield"]) == 4, "镜匠② 受到伤害后获得 4 层防护")

	# ③半璀璨加工：失去 1 点 HP 并占领前后三格
	c["upgrade"].append_array(g.craft_cards({"tokens": [{"v": "X"}, {"v": "X", "add": 1}, {"v": "X", "add": 2}]}))
	g.refresh_char(c)
	ok(g.active(c, "a3"), "镜匠③ 已激活")
	var task0 = g.room(1, 1)["tasks"][0]
	task0["progress"] = 0
	var hp2: int = g.core_hp
	c["pos"] = {"y": 1, "x": 1}
	g.run_tactic(c, c["def"]["abilities"][2])
	ok(g.core_hp == hp2 - 1, "镜匠③ 失去 1 点 HP")
	g.choose_remote_occupy(c["pos"], task0["id"])
	ok(int(task0["progress"]) == 1, "镜匠③ 占领了所在格的任务")
	g.skip_choice()

	# ④无公差切割：失去 HP 后距离 3 内随机敌人掉 3 点
	c["upgrade"].append_array(g.craft_cards({"tokens": [{"r": 6}, {"r": 6}]}))
	g.refresh_char(c)
	ok(g.active(c, "a4"), "镜匠④ 已激活")
	g.enemies.clear()
	var e2 = g.spawn_enemy("slug", {"y": 1, "x": 2})
	var ehp: int = int(e2["hp"])
	g.lose_hp(c, 1)
	ok(int(e2["hp"]) == ehp - 3, "镜匠④ 敌人失去 3 点 HP")

	# 角色池：两名新角色都在
	var pool: Array = []
	for x in g.chars:
		pool.append(String(x["key"]))
	ok(pool.has("chen") and pool.has("kaleido"), "新角色进入对局角色池")

func _test_kaleido_occupy_sequence() -> void:
	var g := Game.new()
	g.set_level(0)
	g.begin_setup(["kaleido", "kroos"])
	var c: Dictionary = g.char_by_key["kaleido"]
	c["upgrade"] = [C(1, "S"), C(2, "C"), C(3, "H")]
	g.refresh_char(c)
	g.discard = [C(1, "S")]
	g.hand = [C(2, "S")]
	ok(g.play_card(0) and g.available_actions(c).any(func(a): return a["kind"] == "tactic"), "真实出牌调度后镜匠①没有把已激活战术挡掉")
	g.do_action("tactic")
	g.cancel()
	ok(g._multi_allows(c, "tactic"), "取消战术选择后可重新选择，不会占掉一种行动")
	g.do_action("tactic")
	g.choose_tactic("a2")
	ok(_pick_type(g) == "tacticPick" and g.core_hp == 20, "战术选择状态不能越权发动被动能力")
	g.choose_tactic("a3")
	ok(_pick_type(g) == "remoteOccupy" and g.core_hp == 19 and g.pending["targets"].size() == 3, "③只扣一次 HP，且本格由玩家选择而非自动选第一项")
	ok(not g.can_choose_occupy(g.room(1, 2), "spawn_all"), "序列尚未到第二格不能提前选")
	g.choose_remote_occupy(g.room(1, 1), "logistics")
	ok(g.pending_upgrades.size() == 10 and g.modal.get("type") == "upgrade", "可选后勤，不走默认招募")
	g.choose_remote_occupy(g.room(1, 2), "spawn_all")
	ok(g.pending_upgrades.size() == 10 and g.modal.get("type") == "upgrade" and g.pending["origin"]["x"] == 2, "升级奖励未分配完不能覆盖弹窗或消耗第二格")
	g.auto_assign_upgrades()
	g.choose_remote_occupy(g.room(1, 2), "spawn_all")
	ok(g.modal.get("at") == {"y":1,"x":2} and c["pos"]["x"] == 1 and _pick_type(g) == "action", "完成第二格后其奖励在目标格生成，镜匠不移动并回到第二次行动")
	g.cancel_modal()
	ok(not g._multi_allows(c, "tactic") and g._multi_allows(c, "move"), "战术只计作一个行动，后续只能选不同类型")
	g.do_action("skip")
	ok(g.pending == null and g.phase == "play" and g.core_hp == 19, "只完成战术再待机，不额外损失内心投影的 HP")

	# 同一序列触发换图，应停止处理旧房间但继续行动链。
	g.start_round()
	c["pos"] = {"y": 1, "x": 2}
	g.discard = [C(1, "S")]
	g.hand = [C(2, "S")]
	g.play_card(0)
	g.do_action("tactic")
	g.choose_tactic("a3")
	g.skip_choice()
	g.choose_remote_occupy(g.room(1, 2), "challenge")
	ok(g.in_challenge and _pick_type(g) == "action" and c["pos"] == {"y":1,"x":1}, "跳过一格并进入挑战领域后安全收尾，不沿用旧房间目标")

func _test_new_flows() -> void:
	# ---- 陈⑤ 完整链路：执行战术 → 操控攻击（无敌人时自动跳过）→ 继续 → 结束
	var g := Game.new()
	g.begin_setup(["chen", "melan"])
	while g.phase == "setup" and not g.setup_choices.is_empty():
		g.finish_recruit(String(g.setup_choices[0]["key"]))
	var c = g.char_by_key["chen"]
	c["upgrade"] = g.craft_cards({"allOf": [
		{"tokens": [{"r": 3}, {"r": 3}]},
		{"tokens": [{"r": 1}, {"r": 2}, {"r": 5}]},
		{"tokens": [{"r": 3}, {"r": 4}]},
		{"tokens": [{"r": 1}, {"r": 2}, {"r": 3}, {"r": 4}, {"r": 5}, {"r": 6}]},
		{"count": 6, "color": "red"},
	]})
	g.refresh_char(c)
	ok(g.active(c, "a1") and g.active(c, "a2") and g.active(c, "a3") and g.active(c, "a4") and g.active(c, "a5"), "陈 五项能力全部激活")
	g.enemies.clear()
	g.use_command(c, c["def"]["abilities"][4])
	ok(g.pending != null and String(g.pending["type"]) == "chenA5", "陈⑤ 打开战术选择")
	if g.pending != null and String(g.pending["type"]) == "chenA5":
		g.choose_chen_a5_run("a2")
	ok(g.str_of(c) == 3, "陈⑤ 执行赤霄·拔刀后获得力量")
	ok(g.tactic_used(c, c["def"]["abilities"][1]), "陈⑤ 执行过的战术被标记")
	ok(g.pending != null and String(g.pending["type"]) == "chenA5", "无敌人时攻击被跳过，回到战术选择")
	if g.pending != null and String(g.pending["type"]) == "chenA5":
		ok(not g.pending["left"].has("a2"), "已执行的战术从列表移除")
		g.choose_chen_a5_run("a4")
	ok(int(c["shield"]) == 4, "陈⑤ 执行持刀格斗术获得 4 层防护")
	ok(g.pending != null and String(g.pending["type"]) == "chenA5", "持刀格斗术后仍可继续")
	g.end_chen_a5()
	ok(g.pending == null, "陈⑤ 结束后清空 pending")
	ok(g.phase == "play", "陈⑤ 结束后仍在出牌阶段")

	# ---- 陈③：没有敌人时直接进入移行
	var g2 := Game.new()
	g2.begin_setup(["chen", "melan"])
	while g2.phase == "setup" and not g2.setup_choices.is_empty():
		g2.finish_recruit(String(g2.setup_choices[0]["key"]))
	var c2 = g2.char_by_key["chen"]
	c2["upgrade"] = g2.craft_cards({"tokens": [{"r": 1}]})
	g2.refresh_char(c2)
	g2.enemies.clear()
	c2["pos"] = {"y": 1, "x": 3}
	g2.run_tactic(c2, c2["def"]["abilities"][2])
	ok(g2.pending != null and String(g2.pending["type"]) == "moveTarget", "陈③ 无敌人时直接选移行")
	if g2.pending != null and String(g2.pending["type"]) == "moveTarget":
		ok(not g2.pending["targets"].is_empty(), "陈③ 有可选落点")
		g2.cancel()

	# ---- 镜匠①：待机会清掉标记，不扣 HP
	var g3 := Game.new()
	g3.begin_setup(["kaleido", "melan"])
	while g3.phase == "setup" and not g3.setup_choices.is_empty():
		g3.finish_recruit(String(g3.setup_choices[0]["key"]))
	var k = g3.char_by_key["kaleido"]
	k["upgrade"] = g3.craft_cards({"tokens": [{"r": 1}]})
	g3.refresh_char(k)
	g3.dispatch_queue.push_back(k)
	g3.next_dispatch()
	ok(g3.pending != null and String(g3.pending["type"]) == "action", "镜匠① 调度后进入行动选择")
	var hp0: int = g3.core_hp
	g3.do_action("skip")
	ok(g3.core_hp == hp0, "镜匠① 待机不扣 HP")
	ok(k["flags"].get("multi", null) == null, "镜匠① 待机清掉多段标记")
	g3.dispatch_queue.append(k)
	g3.next_dispatch()
	g3.do_action("move")
	g3.cancel()
	g3.do_action("move")
	ok(_pick_type(g3) == "moveTarget", "镜匠取消选格不计作一个不同的行动")
	g3.choose_move_target(1, 2)
	ok(_pick_type(g3) == "action" and g3.core_hp == hp0, "镜匠完成第一个行动尚不失去 HP")
	g3.do_action("skip")
	ok(g3.pending == null and g3.core_hp == hp0, "镜匠执行一个行动再待机，不扣 HP")

## 玩家取消一个「需要选择」的效果后，流程必须继续推进（否则界面上没有任何可用按钮 → 卡死）。
## 回归：陈③鞘击击退后选择「不移动」会让角色永远停在 dispatching，游戏卡死。
func _test_cancel_continue() -> void:
	# ---- 陈③鞘击：击退后「不移动」→ 必须结束调度、回到出牌阶段
	var g := Game.new()
	g.begin_setup(["chen", "melan"])
	var c: Dictionary = g.char_by_key["chen"]
	c["upgrade"] = g.craft_cards({"tokens": [{"r": 1}]})
	g.refresh_char(c)
	ok(g.active(c, "a3"), "鞘击：已激活")
	g.enemies.clear()
	c["pos"] = {"y": 1, "x": 1}
	var e = g.spawn_enemy("slug", {"y": 1, "x": 2})
	g.dispatch_queue = [c]
	g.phase = "dispatch"
	g.next_dispatch()
	ok(g.pending != null and String(g.pending["type"]) == "action", "鞘击：陈进入调度")
	g.do_action("tactic")
	g.choose_tactic("a3")
	ok(String(g.pending["type"]) == "chenKick", "鞘击：进入选敌")
	g.choose_chen_kick(int(e["uid"]))
	ok(String(g.pending["type"]) == "moveTarget" and bool(g.pending.get("free", false)), "鞘击：击退后等玩家选择是否移动")
	g.cancel()
	ok(g.pending == null, "鞘击：选择不移动 → pending 清空")
	ok(not bool(c["flags"].get("dispatching", false)), "鞘击：选择不移动 → 调度标记清除")
	ok(g.phase == "play", "鞘击：选择不移动 → 回到出牌阶段（不卡死）")
	g.discard = [{"id": "cz0", "rank": 3, "suit": "S"}]
	g.hand = [{"id": "cz1", "rank": 3, "suit": "H"}]
	ok(g.play_card(0, false), "鞘击：不移动后仍能继续出牌")
	if g.pending != null:
		g.do_action("skip")

	# ---- 陈③鞘击：没有敌人、直接进移行时「不移动」也一样
	var g1 := Game.new()
	g1.begin_setup(["chen", "melan"])
	var c1: Dictionary = g1.char_by_key["chen"]
	c1["upgrade"] = g1.craft_cards({"tokens": [{"r": 1}]})
	g1.refresh_char(c1)
	g1.enemies.clear()
	c1["pos"] = {"y": 1, "x": 2}
	c1["flags"]["dispatching"] = true
	g1.phase = "dispatch"
	g1.run_tactic(c1, c1["def"]["abilities"][2])
	ok(String(g1.pending["type"]) == "moveTarget", "鞘击：无敌人时直接选移行")
	g1.cancel()
	ok(g1.pending == null and g1.phase == "play", "鞘击：无敌人时选择不移动 → 回到出牌阶段")

	# ---- 玫兰莎③前突斩：取消落点 → 原地结算并结束调度
	var g2 := Game.new()
	g2.begin_setup(["melan", "kroos"])
	var m2: Dictionary = g2.char_by_key["melan"]
	m2["upgrade"].append_array(g2.craft_cards({"tokens": [{"v": "X"}, {"v": "X", "add": 1}, {"v": "X", "add": 2}]}))
	g2.refresh_char(m2)
	ok(g2.active(m2, "a3"), "前突斩：已激活")
	g2.enemies.clear()
	m2["pos"] = {"y": 1, "x": 3}
	g2.spawn_enemy("slug", {"y": 1, "x": 2})
	m2["flags"]["dispatching"] = true
	g2.phase = "dispatch"
	g2.run_tactic(m2, m2["def"]["abilities"][2])
	ok(String(g2.pending["type"]) == "moveTarget", "前突斩：先选落点")
	g2.cancel()
	ok(g2.pending == null and g2.phase == "play", "前突斩：取消落点 → 原地结算并回到出牌阶段")

	# ---- 玫兰莎⑤跃步连环斩：取消移行 → 进入本段攻击；取消攻击 → 进入下一段
	var g3 := Game.new()
	g3.begin_setup(["melan", "kroos"])
	var m3: Dictionary = g3.char_by_key["melan"]
	g3.enemies.clear()
	m3["pos"] = {"y": 1, "x": 1}
	g3.spawn_enemy("slug", {"y": 1, "x": 2})
	m3["flags"]["melanA5"] = {"left": 3, "stage": "move"}
	g3._melan_a5_open(m3)
	ok(String(g3.pending["type"]) == "moveTarget", "跃步连环斩：先选移行")
	g3.cancel()
	ok(String(g3.pending["type"]) == "attackTarget", "跃步连环斩：取消移行 → 进入攻击段")
	g3.cancel()
	ok(String(g3.pending["type"]) == "moveTarget" and int(m3["flags"]["melanA5"]["left"]) == 2, "跃步连环斩：取消攻击 → 跳到下一段")

	# ---- 暗索⑤狼蛛：任何一环被取消，序列都要往下走，且不能残留 cmd_seq
	var g4 := Game.new()
	g4.begin_setup(["melan", "rope"])
	var r4: Dictionary = g4.char_by_key["rope"]
	r4["upgrade"].append_array(g4.craft_cards({"count": 5, "color": "black"}))
	g4.refresh_char(r4)
	ok(g4.active(r4, "a5"), "狼蛛：已激活")
	g4.enemies.clear()
	r4["pos"] = {"y": 1, "x": 1}
	g4.spawn_enemy("slug", {"y": 1, "x": 2})
	g4.use_command(r4, r4["def"]["abilities"][4])
	ok(String(g4.pending["type"]) == "attackTarget", "狼蛛：第一步攻击")
	g4.cancel()
	ok(int(r4["flags"]["cmd_seq"]["step"]) == 1, "狼蛛：取消攻击 → 跳到移行")
	var guard := 0
	while g4.pending != null and guard < 8:
		g4.cancel()
		guard += 1
	ok(guard < 8, "狼蛛：连续取消不会死循环")
	ok(r4["flags"].get("cmd_seq", null) == null, "狼蛛：全部取消后不残留 cmd_seq")
	ok(g4.pending == null and g4.phase == "play", "狼蛛：全部取消后回到出牌阶段")

	# ---- 普通调度：取消攻击目标 → 回到行动选择（可以改选别的行动）
	var g5 := Game.new()
	g5.begin_setup(["melan", "kroos"])
	var m5: Dictionary = g5.char_by_key["melan"]
	g5.enemies.clear()
	m5["pos"] = {"y": 1, "x": 1}
	g5.spawn_enemy("slug", {"y": 1, "x": 2})
	m5["flags"]["dispatching"] = true
	g5.phase = "dispatch"
	g5.pending = {"type": "action", "char": m5}
	g5.do_action("attack")
	ok(String(g5.pending["type"]) == "attackTarget", "普通攻击：进入选目标")
	g5.cancel()
	ok(String(g5.pending["type"]) == "action", "普通攻击：取消目标 → 回到行动选择（不卡死）")
	g5.do_action("skip")
	ok(g5.pending == null and g5.phase == "play", "普通攻击：取消后仍能待机收尾")

	# ---- 多段基础行动：取消落点 → 回到行动选择，且多段标记还在
	var g6 := Game.new()
	g6.begin_setup(["melan", "fang"])
	var f6: Dictionary = g6.char_by_key["fang"]
	g6.enemies.clear()
	f6["pos"] = {"y": 1, "x": 3}
	f6["flags"]["dispatching"] = true
	g6.phase = "dispatch"
	g6.start_multi(f6, 2, ["attack", "move", "occupy"], "藏锋")
	ok(String(g6.pending["type"]) == "action", "藏锋：多段开始")
	g6.do_action("move")
	ok(String(g6.pending["type"]) == "moveTarget", "藏锋：选移行落点")
	g6.cancel()
	ok(String(g6.pending["type"]) == "action" and f6["flags"].get("multi", null) != null, "藏锋：取消落点 → 回到行动选择，多段标记保留")
	g6.do_action("skip")
	ok(g6.pending == null and f6["flags"].get("multi", null) == null and g6.phase == "play", "藏锋：取消后待机可正常收尾")

## 蛇屠箱②/⑤：该由玩家选的目标不再自动选
func _test_snakek_choice() -> void:
	# ---- ②合金升级：转为防护时由玩家选目标
	var g := Game.new()
	g.begin_setup(["snakek", "kroos"])
	var s = g.char_by_key["snakek"]
	var k = g.char_by_key["kroos"]
	s["upgrade"] = g.craft_cards({"tokens": [{"r": 6}, {"r": 6}]})
	g.refresh_char(s)
	ok(g.active(s, "a2"), "蛇屠箱② 已激活")
	var gain := 2 + g.atk_of(s) + g.str_of(s)
	var kb := int(k["shield"])
	g.perform_attack(s, g.enemies[0], {"shieldMode": true})
	ok(g.choice_queue.size() == 1 and String(g.choice_queue[0].get("tag", "")) == "合金升级", "② 转为防护时排队等玩家选择")
	g.after_action(s)
	ok(g.pending != null and String(g.pending["type"]) == "shieldPick" and String(g.pending.get("tag", "")) == "合金升级", "② 打开玩家选择防护目标")
	g.choose_shield_char("kroos")
	ok(int(k["shield"]) == kb + gain, "② 玩家选中的角色获得防护")

	# ---- ⑤：由玩家选择「另一名角色」获得等量防护
	var g2 := Game.new()
	g2.begin_setup(["snakek", "kroos"])
	var s2 = g2.char_by_key["snakek"]
	var k2 = g2.char_by_key["kroos"]
	s2["upgrade"] = g2.craft_cards({"tokens": [{"r": 6}, {"r": 6}, {"r": 6}, {"r": 6}, {"r": 6}]})
	g2.refresh_char(s2)
	ok(g2.active(s2, "a5"), "蛇屠箱⑤ 已激活（点数之和≥25）")
	s2["flags"]["dispatching"] = true
	g2.phase = "dispatch"
	g2.give_shield(k2, 3, s2)
	ok(g2.a5_queue.size() == 1, "⑤ 触发后进入待玩家选择队列")
	ok(String(g2.a5_queue[0].get("exclude", "")) == "kroos", "⑤ 排除刚获得防护的角色")
	g2.after_action(s2)
	ok(g2.pending != null and String(g2.pending["type"]) == "shieldPick" and bool(g2.pending.get("a5", false)), "⑤ 打开玩家选择（而非自动给第一个其他角色）")
	g2.choose_shield_char("kroos")
	ok(g2.pending != null, "⑤ 不能选刚刚获得防护的那名")
	var sb := int(s2["shield"])
	g2.choose_shield_char("snakek")
	ok(int(s2["shield"]) == sb + 3, "⑤ 玩家选中的角色获得等量防护")
	ok(g2.a5_queue.is_empty(), "⑤ 队列已清空")
	ok(g2.pending == null, "⑤ 选择结束后回到空闲")

	# ---- ③ 在回合开始给防护时，⑤ 应在回合开始就打开选择（不用等第一次行动）
	var g4 := Game.new()
	g4.begin_setup(["snakek", "kroos"])
	var s4 = g4.char_by_key["snakek"]
	s4["upgrade"] = g4.craft_cards({"tokens": [{"r": 1}, {"r": 1}, {"r": 1}, {"r": 6}, {"r": 6}, {"r": 6}, {"r": 6}, {"r": 6}]})
	g4.refresh_char(s4)
	ok(g4.active(s4, "a3") and g4.active(s4, "a5"), "③⑤ 同时激活")
	g4.start_round()
	ok(g4.pending != null and bool(g4.pending.get("a5", false)) and String(g4.pending.get("exclude", "")) == "snakek", "③ 触发⑤ 后回合开始即打开选择")

	# ---- 实战链路：攻击 → ① 选人 → ⑤ 再选「另一名」
	var g3 := Game.new()
	g3.begin_setup(["snakek", "kroos"])
	var s3 = g3.char_by_key["snakek"]
	var k3 = g3.char_by_key["kroos"]
	s3["upgrade"] = g3.craft_cards({"tokens": [{"r": 4}, {"r": 5}, {"r": 6}, {"r": 6}, {"r": 6}]})
	g3.refresh_char(s3)
	ok(g3.active(s3, "a1") and g3.active(s3, "a5"), "①⑤ 同时激活")
	g3.dispatch_queue.push_back(s3)
	g3.next_dispatch()
	g3.perform_attack(s3, g3.enemies[0], {})
	var atk_key := ""
	for l in g3.logs:
		if String(l.get("cls", "")) == "attack":
			atk_key = String(l.get("key", ""))
	ok(atk_key == "snakek", "攻击日志携带角色 key（用于专属音效）：" + atk_key)
	g3.after_action(s3)
	ok(g3.pending != null and String(g3.pending["type"]) == "shieldPick" and String(g3.pending.get("tag", "")) == "棒球接力", "① 攻击后打开玩家选择")
	var k3b := int(k3["shield"])
	g3.choose_shield_char("kroos")
	ok(int(k3["shield"]) == k3b + 2, "① 玩家选中的角色获得 2 层防护")
	ok(g3.pending != null and bool(g3.pending.get("a5", false)) and String(g3.pending.get("exclude", "")) == "kroos", "⑤ 紧接打开第二次选择并排除刚获得者")
	var s3b := int(s3["shield"])
	g3.choose_shield_char("snakek")
	ok(int(s3["shield"]) == s3b + 2, "⑤ 另一名角色获得等量防护")
	ok(g3.pending == null and g3.phase == "play", "链路结束后正常回到回合阶段")

# ================================================================ 关卡 0：罗德岛训练室

## 弹窗型奖励：测试里自动选第一个候选（界面上由玩家点选）
func _resolve_modal(g: Game) -> bool:
	if g.modal == null:
		return false
	var m: Dictionary = g.modal
	match String(m.get("type", "")):
		"thawTransfer":
			return g.choose_thaw(m.choices[0])
		"pickAll":
			var ch: Array = m.get("choices", [])
			if ch.size() > 0:
				g.choose_pick_all(String(ch[0]))
				return true
			g.cancel_modal()
		"retire":
			var fs: Array = m.get("fronts", [])
			if fs.size() > 0:
				g.retire_front(String(fs[0]))
				return true
		"equip":
			var ef: Array = m.get("fronts", [])
			if ef.size() > 0:
				g.choose_equip_target(String(ef[0]))
				return true
		"relic":
			var rc: Array = m.get("choices", [])
			if rc.size() > 0:
				g.choose_relic(String(rc[0]))
				return true
		"recruit":
			var rr: Array = m.get("choices", [])
			if rr.size() > 0:
				g.choose_recruit(String(rr[0]))
				return true
	return false

func _test_floor_routes() -> void:
	var g := Game.new()
	g.set_level(0)
	g.begin_setup(["melan", "kroos"])
	var c: Dictionary = g.char_by_key["melan"]
	ok(g.move_targets(c) == [{"y": 1, "x": 2}], "单层训练室没有跨层邻格")
	c["pos"] = {"y": 1, "x": 2}
	g.occupy_task(c, "challenge")
	var stairs := {"y": 2, "x": 1}
	ok(g.in_challenge and g.move_targets(c).has(stairs), "训练室挑战：1-1 可以移行到 2-1")
	c["facing"] = -1
	c["flags"]["dispatching"] = true
	g.phase = "dispatch"
	g.pending = {"type": "action", "char": c}
	g.do_action("move")
	g.choose_move_target(2, 2)
	ok(c["pos"] == {"y": 1, "x": 1} and g.pending != null, "拒绝点选不在一步范围内的异层格")
	g.choose_move_target(2, 1)
	ok(c["pos"] == stairs and c["facing"] == -1, "合法跨层移行保留左右朝向")
	ok(g.move_targets(c).has({"y": 1, "x": 1}), "1-1 和 2-1 可双向通行")
	ok(g.move_targets(c, 2).has({"y": 1, "x": 2}), "两步技能可跨层后水平移动")
	c["pos"] = {"y": 2, "x": 5}
	ok(g.move_targets(c).has({"y": 1, "x": 5}), "右端最后一格也能跨层")
	c["pos"] = {"y": 2, "x": 3}
	ok(not g.move_targets(c).has({"y": 1, "x": 3}), "中间房间不能直接跨层")
	ok(g.distance({"y": 1, "x": 4}, {"y": 2, "x": 4}) == 3, "距离按右端通道的最短路径计算")
	g.leave_challenge_domain()
	ok(not g.has_floor_passage(c["pos"]) and g.room(2, 1) == null, "退出后恢复单层地图拓扑")

	g.enter_challenge_domain({"depth": 3, "width": 4}, null)
	ok(g.distance({"y": 1, "x": 4}, {"y": 3, "x": 4}) == 2, "宽度不是 5 时也能从末格逐层走")
	g.room(2, 4)["locked"] = true
	ok(g.distance({"y": 1, "x": 4}, {"y": 3, "x": 4}) == 8, "锁住右端后绕行左端")
	g.room(2, 1)["locked"] = true
	ok(g.distance({"y": 1, "x": 4}, {"y": 3, "x": 4}) == Game.UNREACHABLE, "两个通道都锁住后不可达")
	g.leave_challenge_domain()

	g.enter_challenge_domain({"depth": 2, "width": 5}, null)
	c["pos"] = {"y": 2, "x": 4}
	g.char_by_key["kroos"]["pos"] = {"y": 2, "x": 1}
	var enemy: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 4})
	g.begin_enemy_turn()
	g.enemy_step()
	ok(enemy["pos"] == {"y": 1, "x": 5}, "敌人选跨层距离最近的角色，先走向右端通道")
	g.enemy_step()
	g.begin_enemy_turn()
	g.enemy_step()
	ok(enemy["pos"] == {"y": 2, "x": 5}, "敌人下一轮沿右端通道跨层")
	var hp := g.core_hp
	g.enemy_step()
	ok(g.core_hp < hp, "跨层抵达后能攻击相邻角色")
	c["pos"] = {"y": 1, "x": 1}
	g.char_by_key["kroos"]["pos"] = {"y": 1, "x": 3}
	g.enemies.clear()
	var slug: Dictionary = g.spawn_enemy("slug", stairs)
	hp = g.core_hp
	g.begin_enemy_turn()
	g.enemy_step()
	ok(g.core_hp < hp and slug["pos"] == stairs and g.enemy_plan.is_empty(), "源石虫能隔一格楼层通道攻击并终止")

func _test_level0() -> void:
	# ---------------- 关卡数据 ----------------
	var g := Game.new()
	g.set_level(0)
	ok(g.level_id == 0, "关卡 0：level_id=0")
	ok(String(g.LEVEL["name"]) == "罗德岛训练室", "关卡 0：名称")
	ok(g.rooms.size() == 2, "关卡 0：只有 2 个房间")
	var r1 = g.room(1, 1)
	var r2 = g.room(1, 2)
	ok(r1 != null and String(r1["name"]) == "训练室001", "关卡 0：1-1 训练室001")
	ok(r2 != null and String(r2["name"]) == "训练室002", "关卡 0：1-2 训练室002")
	ok(r1 != null and bool(r1.get("recruit", false)), "关卡 0：1-1 是招募位域（补充判断）")
	var all_inf := true
	var need1 := true
	var task_cnt := 0
	for r in [r1, r2]:
		task_cnt += r["tasks"].size()
		for t in r["tasks"]:
			if not bool(t.get("infinite", false)):
				all_inf = false
			if int(t["need"]) != 1:
				need1 = false
	ok(task_cnt == 6, "关卡 0：六个任务")
	ok(all_inf, "关卡 0：六个任务都是无限任务")
	ok(need1, "关卡 0：六个任务需求都是 1")
	ok(g.LEVEL.get("timeWheel", []).is_empty(), "关卡 0：没有时间之轮")
	ok(not bool(g.LEVEL.get("winOnSoldier", true)), "关卡 0：击败士兵不判定通关")
	ok(not bool(g.LEVEL.get("slugDrop", true)), "关卡 0：源石虫不掉升级牌")

	g.begin_setup(["melan", "kroos"])
	ok(g.phase == "play", "关卡 0：开局进入 play")
	ok(g.front_chars().size() == 2, "关卡 0：两名角色在场")
	var c1: Dictionary = g.char_by_key["melan"]
	var c2: Dictionary = g.char_by_key["kroos"]
	ok(int(c1["pos"]["y"]) == 1 and int(c1["pos"]["x"]) == 1, "关卡 0：开局角色在 1-1 训练室001")

	# ---------------- 无限任务：恢复（可重复） ----------------
	g.core_hp = 5
	g.occupy_task(c1, "heal_all")
	ok(g.core_hp == 5, "占位校验：不在 1-2 不能推进 1-2 的任务")
	c1["pos"] = {"y": 1, "x": 2}
	g.occupy_task(c1, "heal_all")
	ok(g.core_hp == g.core_max, "无限任务：恢复 → 核心 HP 回满")
	var t_heal = null
	for t in g.room(1, 2)["tasks"]:
		if String(t["id"]) == "heal_all":
			t_heal = t
	ok(t_heal != null and int(t_heal["progress"]) == 0 and not bool(t_heal["done"]), "无限任务：恢复后进度归零可再做")
	g.core_hp = 3
	g.occupy_task(c1, "heal_all")
	ok(g.core_hp == g.core_max, "无限任务：恢复第二次完成依然生效（可重复）")

	# ---------------- 无限任务：后勤（抽十张调度 + 十张升级） ----------------
	g.hand = []
	g.pending_upgrades = []
	g.modal = null
	g.occupy_task(c2, "logistics")
	ok(g.hand.size() == 10, "无限任务：后勤 → 抽十张调度牌（不被手牌上限 8 截断）")
	ok(g.pending_upgrades.size() == 10, "无限任务：后勤 → 十张升级牌待分配")
	ok(g.modal != null and String(g.modal.get("type", "")) == "upgrade", "无限任务：后勤 → 打开升级分配弹窗")
	g.auto_assign_upgrades()
	ok(g.pending_upgrades.is_empty() and g.modal == null, "无限任务：后勤 → 升级牌分配完毕")

	# ---------------- 无限任务：招募（全量选择，玩家全权决定） ----------------
	g.modal = null
	g.occupy_task(c2, "recruit_all")
	ok(g.modal != null and String(g.modal.get("type", "")) == "pickAll" and String(g.modal.get("kind", "")) == "char",
		"无限任务：招募 → 打开全量选择（不是自动挑）")
	var cch: Array = g.modal.get("choices", [])
	var solo_roster := preload("res://Scripts/SquadRules.gd").candidates().filter(func(role): return not role.get("coopOnly", false))
	ok(cch.size() == solo_roster.size() - 2 and not cch.has("fengxu") and not cch.has("camera") and not cch.has("camera_2") and not cch.has("floating_engine"), "无限任务：单人可招募名册排除已在场两名、合作专属和召唤物")
	ok(not cch.has("melan") and not cch.has("kroos"), "无限任务：招募候选不含已在场角色")
	ok(cch.has("fang") and cch.has("chen") and cch.has("glaze"), "无限任务：招募候选包含全部后备角色")
	g.choose_pick_all("fang")
	ok(bool(g.char_by_key["fang"]["on_field"]), "无限任务：招募 → 选中的角色加入前线")
	var fp: Dictionary = g.char_by_key["fang"]["pos"]
	ok(int(fp["y"]) == 1 and int(fp["x"]) == 1, "无限任务：招募 → 新角色登场于招募位域 1-1")
	ok(g.modal == null, "无限任务：招募 → 选择后弹窗关闭")

	# ---------------- 无限任务：藏品（全量选择） ----------------
	g.occupy_task(c2, "relic_all")
	ok(g.modal != null and String(g.modal.get("kind", "")) == "relic", "无限任务：藏品 → 打开全量选择")
	var rch: Array = g.modal.get("choices", [])
	ok(rch.size() == 20, "无限任务：藏品候选 = 全部 20 件")
	var pick_key := ""
	for k in rch:
		for rdef in GameData.DATA["RELICS"]:
			if String(rdef["key"]) == String(k) and not bool(rdef.get("equip", false)):
				pick_key = String(k)
				break
		if pick_key != "":
			break
	ok(pick_key != "", "无限任务：藏品候选里有非装备藏品")
	g.choose_pick_all(pick_key)
	ok(g.relics.size() == 1, "无限任务：藏品 → 获得一件")
	g.modal = null
	g.occupy_task(c2, "relic_all")
	var left := -1
	if g.modal != null:
		left = (g.modal.get("choices", []) as Array).size()
	ok(left == 19, "无限任务：藏品 → 已拥有的不再出现（第二次 19 件）")
	g.cancel_modal()
	ok(g.modal == null, "无限任务：藏品 → 可以放弃本次选择（奖励作废）")

	# ---------------- 无限任务：敌人（全量选择，可重复刷） ----------------
	c2["pos"] = {"y": 1, "x": 2}
	ok(g.enemies.is_empty(), "关卡 0：开局没有敌人")
	g.occupy_task(c2, "spawn_all")
	ok(g.modal != null and String(g.modal.get("kind", "")) == "enemy", "无限任务：敌人 → 打开全量选择")
	var ech: Array = g.modal.get("choices", [])
	ok(ech == g.DATA["ENEMIES"].keys() and ech.has(Game.Longspring.BOSS), "无限任务：敌人候选包含新增敌人在内的全部类型")
	g.choose_pick_all("slug")
	ok(g.enemies.size() == 1, "无限任务：敌人 → 生成一名敌人")
	var e1: Dictionary = g.enemies[0]
	ok(int(e1["pos"]["y"]) == 1 and int(e1["pos"]["x"]) == 2, "无限任务：敌人 → 生成到任务所在格 1-2")
	g.occupy_task(c2, "spawn_all")
	g.choose_pick_all("slug")
	ok(g.enemies.size() == 2, "无限任务：敌人 → 同一任务可重复刷出敌人")

	# ---------------- 无限任务：挑战（2 层 × 5 列 + 敌人转移） ----------------
	g.occupy_task(c2, "challenge")
	ok(g.in_challenge, "无限任务：挑战 → 进入挑战领域")
	ok(g.rooms.size() == 10, "无限任务：挑战 → 2 层 × 5 列 = 10 个房间")
	var ys := {}
	var xs := {}
	for r in g.rooms:
		ys[int(r["y"])] = true
		xs[int(r["x"])] = true
	ok(ys.size() == 2, "无限任务：挑战 → 2 层")
	ok(xs.size() == 5, "无限任务：挑战 → 5 列")
	ok(g.room(2, 5) != null, "无限任务：挑战 → 存在 2-5 格")
	ok(g.enemies.size() == 2, "无限任务：挑战 → 主地图敌人全部被转移")
	var moved := true
	for e in g.enemies:
		if int(e["pos"]["y"]) != 1 or int(e["pos"]["x"]) != 5:
			moved = false
	ok(moved, "无限任务：挑战 → 敌人都在第 1 行第 5 格")
	var fronts_at_start := true
	for c in g.front_chars():
		if int(c["pos"]["y"]) != 1 or int(c["pos"]["x"]) != 1:
			fronts_at_start = false
	ok(fronts_at_start, "无限任务：挑战 → 角色从 1-1 出发")
	ok(not g.level_won and not g.game_over, "无限任务：挑战 → 训练室没有通关判定")

	g.leave_challenge_domain("主动返回")
	ok(not g.in_challenge and g.rooms.size() == 2, "无限任务：挑战 → 可主动返回训练室")
	var back_pos := true
	for e in g.enemies:
		if int(e["pos"]["y"]) != 1 or int(e["pos"]["x"]) != 2:
			back_pos = false
	ok(back_pos, "无限任务：挑战 → 敌人回到主地图原位 1-2")

	# 再次进入并在挑战领域里击杀：敌人不该在主地图复活
	g.occupy_task(c2, "challenge")
	ok(g.in_challenge and g.enemies.size() == 2, "无限任务：挑战 → 可重复进入")
	var pu_before: int = g.pending_upgrades.size()
	g.damage_enemy(g.enemies[0], 99, {})
	ok(g.enemies.size() == 1, "训练室：挑战领域里可以击杀敌人")
	ok(g.pending_upgrades.size() == pu_before, "训练室：击杀源石虫不掉升级牌（不触发切尔诺伯格脚本）")
	g.leave_challenge_domain("主动返回")
	ok(g.enemies.size() == 1, "训练室：挑战领域里被击败的敌人不会在主地图复活")

	# 整合运动士兵：训练室不判定通关
	g.occupy_task(c2, "spawn_all")
	g.choose_pick_all("soldier")
	var sol = null
	for e in g.enemies:
		if String(e["key"]) == "soldier":
			sol = e
	ok(sol != null, "训练室：可以刷出整合运动士兵")
	if sol != null:
		g.damage_enemy(sol, 99, {})
	ok(not g.game_over and not g.level_won and g.phase != "over", "训练室：击败整合运动士兵不判定通关")

	# ---------------- 切尔诺伯格未受影响 ----------------
	var g2 := Game.new()
	ok(g2.level_id == 1 and g2.rooms.size() == 5, "默认关卡仍是切尔诺伯格 1-5")
	ok(String(g2.LEVEL["name"]) == "切尔诺伯格", "默认关卡名不变")
	ok(bool(g2.LEVEL.get("slugDrop", true)) and bool(g2.LEVEL.get("winOnSoldier", true)), "切尔诺伯格保留源石虫/士兵关卡脚本")
	g2.set_level(99)
	ok(g2.level_id == 1 and g2.rooms.size() == 5, "未知关卡编号被忽略")
	var g3 := Game.new()
	g3.set_level(0)
	g3.set_level(1)
	ok(g3.level_id == 1 and g3.rooms.size() == 5, "关卡切换回切尔诺伯格")

## 关卡 0 随机对局：无限任务反复完成不会卡死
func _test_level0_games(n: int) -> void:
	var stuck := 0
	var rewards := {}
	for i in n:
		var g := Game.new()
		g.set_level(0)
		var keys: Array = []
		for c in g.setup_choices:
			keys.append(c["key"])
		g.begin_setup([keys[0], keys[1]])
		var guard := 0
		while g.phase != "over" and g.round <= 20 and guard < 20000:
			guard += 1
			if not _drive(g):
				break
		if guard >= 20000:
			stuck += 1
		for li in g.logs:
			var txt := String(li.get("text", ""))
			for tag in ["无限任务：招募", "无限任务：藏品", "无限任务：后勤", "无限任务：敌人", "无限任务：恢复", "无限任务：挑战"]:
				if txt.find(tag) >= 0:
					rewards[tag] = true
	ok(stuck == 0, "关卡 0：随机对局无卡死")
	ok(rewards.size() > 0, "关卡 0：随机对局确实在完成无限任务")

## ---- Notion 干员规则同步回归 ----
func _pick_type(g: Game) -> String:
	return String(g.pending.get("type", "")) if g.pending != null else ""

func _test_greyy_remote() -> void:
	var g := Game.new()
	g.begin_setup(["greyy", "melan"])
	g.enemies.clear()
	var c: Dictionary = g.char_by_key["greyy"]
	c["upgrade"].append_array(g.craft_cards(c["def"]["abilities"][2]["cd"]))
	g.refresh_char(c)
	ok(g.active(c, "a1") and g.active(c, "a3"), "格雷伊①③已激活")
	var e: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 2})
	var other: Dictionary = g.spawn_enemy("slug", {"y": 1, "x": 3})
	e["shield"] = 20
	g.damage_enemy(e, 1, {"source": c})
	ok(g.choice_queue.is_empty() and e["shield"] == 19, "完全格挡不触发电流互感")
	e["shield"] = 0
	g.pending = {"type": "action", "char": c}
	g.do_action("attack")
	g.choose_attack_target(e["uid"])
	ok(_pick_type(g) == "remoteOccupy" and g.can_choose_occupy(e["pos"], "rescue"), "普攻可从受伤敌人的坐标选择任务")
	ok(not g.can_choose_occupy(g.room(1, 4), "clear"), "不选远处锁定任务")
	g.choose_remote_occupy(g.room(1, 4), "rescue")
	ok(_pick_type(g) == "remoteOccupy", "错误的房间或任务不消耗选择")
	g.choose_remote_occupy(e["pos"], "rescue")
	var rescue: Dictionary = g.room(1, 2)["tasks"][0]
	ok(rescue["progress"] == 1 and c["pos"]["x"] == 1, "远程占领实际推进任务、不移动格雷伊")
	ok(_pick_type(g) == "chainPick", "占领后继续结算格雷伊①连锁")
	other["hp"] = 1
	g.choose_chain_enemy(other["uid"])
	ok(not g.enemies.has(other) and _pick_type(g) == "remoteOccupy", "连锁击杀仍以敌人最后坐标触发③")
	g.auto_assign_upgrades()
	g.cancel()
	ok(g.pending == null and g.choice_queue.is_empty(), "取消占领不回滚攻击且不会卡住下一次调度")
	g.run_tactic(c, c["def"]["abilities"][3])
	ok(_pick_type(g) == "attackTarget", "静电场仅有一名敌人也要手选")
	g.choose_attack_target(e.uid)
	ok(_pick_type(g) == "remoteOccupy", "同层静电场造成伤害也触发③")
	g.cancel()
	g.damage_enemy(e, 1, {"source": c})
	g.enter_challenge_domain({"depth": 2, "width": 5}, null)
	g.after_action(c)
	ok(g.pending == null and g.choice_queue.is_empty(), "换域后舍弃旧地图上的占领选择")
	var task: Dictionary = {"id": "floor", "name": "楼层测试", "progress": 0, "need": 1, "done": false, "reward": {"t": "spawnAll"}}
	g.room(2, 1)["tasks"].append(task)
	var cross: Dictionary = g.spawn_enemy("slug", {"y": 1, "x": 1})
	g.damage_enemy(cross, 1, {"source": c})
	g.after_action(c)
	ok(g.can_choose_occupy(g.room(2, 1), "floor"), "通道相邻的下一层任务也在距离 1 内")
	g.choose_remote_occupy(g.room(2, 1), "floor")
	ok(task["done"] and g.modal != null and g.modal.get("at") == {"y": 2, "x": 1}, "依赖房间的远程任务奖励落在任务所在地")
	g.modal = null
	var boss: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 1})
	g.damage_enemy(boss, 99, {"source": c})
	g.after_action(c)
	ok(g.phase == "over" and g.pending == null, "击杀通关不弹出已失效的占领选择")

func _test_greyy_arc() -> void:
	var g := Game.new()
	g.set_level(0)
	g.begin_setup(["greyy", "melan"])
	g.enemies.clear()
	var c: Dictionary = g.char_by_key["greyy"]
	var a4: Dictionary = c["def"]["abilities"][3]
	var a5: Dictionary = c["def"]["abilities"][4]
	ok(not CardDB.check(_ranks([1, 2]), a4["cd"])["ok"] and CardDB.check(_ranks([1, 2, 3]), a4["cd"])["ok"], "静电场 CD 为三张连续点数")
	ok(not CardDB.check(_ranks([1, 1, 2]), a5.cd).ok and not CardDB.check(_ranks([1, 2, 3, 4]), a5.cd).ok and CardDB.check(_ranks([1, 1, 2, 3]), a5.cd).ok, "弧光 CD 为四张 A 档（1～3）")
	c["upgrade"].assign(_ranks([1, 1, 2, 3]))
	g.refresh_char(c)
	var a: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 1})
	var b: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 2})
	g.pending = {"type": "action", "char": c}
	g.do_action("tactic")
	g.choose_tactic("a5")
	g.choose_tactic_enemy(a["uid"])
	ok(a["arc"] != null and b["arc"] == null, "⑤通过合法 CD 和选敌流程放置标记")
	g.damage_enemy(a, 1, {"source": c})
	ok(a["str"] == -1 and a["arc"] == null and b["arc"]["bonus"] == 1, "格雷伊②减本轮力量；非弧光伤害转移标记并永久增伤")
	b["shield"] = 2
	g.damage_enemy(b, 1, {"source": c})
	ok(b["shield"] == 1 and b["arc"] != null, "完全防护的伤害不转移弧光")
	g.begin_enemy_turn()
	ok(b["hp"] == 14 and a["arc"] == null and b["arc"]["bonus"] == 1, "我方回合末结算弧光，先过防护；弧光自身的伤害不会引起转移")
	g.true_damage_enemy(b, 1, false)
	ok(a["arc"] == null and b["arc"] != null, "直接失去 HP 不算非弧光伤害")
	g.true_damage_enemy(b, 1)
	ok(a["arc"]["bonus"] == 2 and b["arc"] == null, "其他无来源伤害也能转移弧光")
	g.start_round()
	g.run_tactic(c, a5)
	g.choose_tactic_enemy(b["uid"])
	ok(a["arc"] == null and b["arc"]["bonus"] == 2, "再次放置弧光不会复制标记或清除永久增伤")
	g.kill_enemy(a)
	g.damage_enemy(b, 1)
	ok(b["arc"]["bonus"] == 2, "没有其他存活敌人时，弧光留在原目标")

func _test_yanyou_multi() -> void:
	var g := Game.new()
	g.set_level(0)
	g.begin_setup(["melan", "kroos"])
	g.enter_challenge_domain({"depth": 1, "width": 5}, null)
	g.recruit("yanyou", g.rooms[0])
	var c: Dictionary = g.char_by_key["yanyou"]
	var e: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 2})
	var other: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 4})
	var far: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 5})
	g.pending = {"type": "action", "char": c}
	g.do_action("attack")
	ok(_pick_type(g) == "attackTarget", "未激活照烛时只能单选")
	g.cancel()
	c["upgrade"].append_array(g.craft_cards({"tokens": [{"r": 3}, {"r": 3}, {"r": 3}]}))
	g.refresh_char(c)
	e["shield"] = 20
	var hp: int = e["hp"]
	g.do_action("attack")
	g.confirm_multi_attack()
	ok(_pick_type(g) == "attackMulti" and g.pending["targets"].size() == 2, "必须选择目标才能确认，且仅高亮射程内敌人")
	g.choose_attack_target(e["uid"])
	g.cancel()
	ok(_pick_type(g) == "action" and e["hp"] == hp and e["burn"] == 0 and e["shield"] == 20, "取消多选不消耗攻击或状态")
	g.do_action("attack")
	g.choose_attack_target(far["uid"])
	g.choose_attack_target(e["uid"])
	g.choose_attack_target(e["uid"])
	ok(g.pending["picked"].is_empty(), "射程外不进列表，同目标再次点击取消")
	g.choose_attack_target(e["uid"])
	g.choose_attack_target(other["uid"])
	g.confirm_multi_attack()
	ok(g.pending == null and e["burn"] == 1 and other["burn"] == 1 and far["burn"] == 0, "一次攻击按选中的多目标分别结算，每名一次")
	ok(e["hp"] == hp and e["shield"] == 19 and other["hp"] == other["maxHp"] - 1, "点燃消耗防护而不直接穿盾")
	e["shield"] = 1
	g.damage_enemy(e, 1, {"source": c})
	ok(e["burn"] == 2 and e["hp"] == hp - 1 and e["shield"] == 0, "点燃按当前总层数结算，再由防护减免")
	e["buffer"] = 1
	e["shield"] = 2
	g.damage_enemy(e, 1, {"source": c})
	ok(e["burn"] == 3 and e["buffer"] == 0 and e["hp"] == hp - 1 and e["shield"] == 2, "缓冲优先于防护抵消点燃，但不清除层数")

func _test_round_strength_reset() -> void:
	var g := Game.new()
	g.set_level(0)
	g.begin_setup(["hibisc", "chen"])
	var c: Dictionary = g.char_by_key["hibisc"]
	var chen: Dictionary = g.char_by_key["chen"]
	c["upgrade"].append({"id": -700, "rank": 6, "suit": "C"})
	g.refresh_char(c)
	g.core_hp = g.core_max - 4
	var enemy: Dictionary = g.spawn_enemy("soldier", c["pos"])
	enemy["hp"] = 40
	g.perform_attack(c, enemy)
	ok(g.core_hp == g.core_max - 2 and g.str_of(c) == 2, "芙蓉①治疗 2；④按实际恢复量加力量")
	g.heal_core(4, c)
	g.heal_core(2, c)
	ok(g.str_of(c) == 4, "本轮可累加，满血的溢出治疗不产生力量")
	g.run_tactic(chen, chen["def"]["abilities"][1])
	g.start_round()
	ok(g.str_of(c) == 0 and c["str"] == 0 and g.str_of(chen) == 0, "开新轮清除所有角色的本轮力量缓存")
	g.core_hp -= 3
	g.heal_core(1)
	ok(g.str_of(c) == 0, "无来源治疗不触发芙蓉④")
	g.perform_attack(c, enemy)
	g.run_tactic(chen, chen["def"]["abilities"][1])
	ok(g.str_of(c) == 2 and g.str_of(chen) == 3, "下轮重新获得力量不会使旧层数复活")
	c["str_round"] = g.round - 1
	c["str"] = 99
	g.add_round_strength(c, 1)
	ok(g.str_of(c) == 1, "统一力量写入口主动忽略过期状态")
	c["upgrade"].append({"id": -701, "rank": 1, "suit": "C"})
	g.refresh_char(c)
	g.core_hp = g.core_max - 5
	g.perform_attack(c, enemy)
	ok(g.core_hp == g.core_max - 1 and g.str_of(c) == 5, "芙蓉①②叠加为恢复 4 HP，④累计 4 层")

	# 同用本轮力量的来源：暗索④、◆14、◆19。
	g.enter_challenge_domain({"depth": 1, "width": 5}, null)
	g.recruit("rope", g.room(1, 1))
	var rope: Dictionary = g.char_by_key["rope"]
	rope["upgrade"].append_array(g.craft_cards({"tokens": [{"r": 6}, {"r": 6}, {"r": 6}]}))
	rope["equip"] = _give_relic(g, "r19", false)
	g.refresh_char(rope)
	var r14 := _give_relic(g, "r14", true)
	var foe: Dictionary = g.spawn_enemy("soldier", g.room(1, 3))
	foe["shield"] = 20
	g.perform_attack(rope, foe)
	ok(g.str_of(rope) == 0 and foe["str"] == 0, "暗索④在伤害被完全格挡时不发动")
	foe["shield"] = 0
	# ②可能在被格挡的攻击后也跳位。重置测试站位，保证下一击仍在距离 2。
	g.move_char(rope, {"y": 1, "x": 1}, true)
	g.perform_attack(rope, foe)
	ok(g.str_of(rope) == 1 and foe["str"] == -1, "暗索④实际在距离 2 造成伤害后转移本轮力量")
	g.after_relic(r14)
	ok(g.str_of(rope) == 2, "悲伤的红与暗索④可在本轮叠加")
	g.start_round()
	g.move_char(rope, {"y": 1, "x": 1}, true)
	var defeated: Dictionary = g.spawn_enemy("soldier", g.room(1, 2))
	defeated["hp"] = 1
	g.perform_attack(rope, defeated)
	ok(g.str_of(rope) == 3 and foe["str"] == 0, "下轮厄运火杆击败奖励不复活旧层数；敌方本轮负力量也清空")
	g.after_relic(r14)
	ok(g.str_of(rope) == 4, "装备奖励和藏品奖励只叠加本轮新增的力量")


func _test_fang_support() -> void:
	var g := Game.new()
	g.set_level(0)
	g.begin_setup(["fang", "melan"])
	var c: Dictionary = g.char_by_key["fang"]
	var target: Dictionary = g.char_by_key["melan"]
	var upgrade_size := g.upg_deck.size()
	c["upgrade"] = g.craft_cards({"tokens": [{"r": 1, "suit": "H"}, {"r": 3, "suit": "D"}, {"r": 2, "suit": "H"}, {"r": 2, "suit": "S"}]})
	var a4_cards := [{"id": -710, "rank": 4, "suit": "C"}, {"id": -711, "rank": 6, "suit": "C"}]
	g.draw_deck = [{"id": -712, "rank": 4, "suit": "H"}, {"id": -713, "rank": 3, "suit": "S"}] + a4_cards
	g.refresh_char(c)
	ok(g.active(c, "a4") and c["upgrade"].slice(-2) == [a4_cards[1], a4_cards[0]], "芬④仅取调度牌堆顶两张到自己的升级区")
	ok(g.active(c, "a2") and g.active(c, "a3"), "芬④拿到的牌即时补齐了②的 1 3 6 和③的 X X X+1 X+2")
	g.refresh_char(c)
	ok(g.draw_deck.size() == 2 and g.upg_deck.size() == upgrade_size, "芬④只在首次激活触发，不从升级牌堆抽取")
	g.phase = "dispatch"
	g.dispatch_queue.append_array([c, target])
	g.next_dispatch()
	ok(_pick_type(g) == "action", "芬②在首次调度完成后结算，而不是在行动前")
	g.do_action("skip")
	ok(_pick_type(g) == "fangSupport" and g.pending["card"]["id"] == -713, "芬②取当前牌堆顶一张牌等待分配")
	var old_size: int = c["upgrade"].size()
	g.choose_fang_support("fang")
	g.cancel()
	ok(_pick_type(g) == "fangSupport" and c["upgrade"].size() == old_size, "芬②不能分给自己，也不会丢弃待选牌")
	g.choose_fang_support("melan")
	ok(target["upgrade"].back()["id"] == -713 and _pick_type(g) == "action" and g.pending["char"] == target, "分配给他人后继续原有调度队列")
	g.do_action("skip")
	g.dispatch_queue.append(c)
	g.next_dispatch()
	g.do_action("skip")
	ok(g.pending == null and g.draw_deck.size() == 1, "芬本轮后续调度不重复发动②")
	g.start_round()
	g.draw_deck.append({"id": -714, "rank": 2, "suit": "C"})
	g.dispatch_queue.append(c)
	g.next_dispatch()
	g.do_action("skip")
	ok(_pick_type(g) == "fangSupport", "芬到下一轮的首次调度再次发动②")
	g.choose_fang_support("melan")

func _test_kroos_move_attack() -> void:
	var g := Game.new()
	g.set_level(0)
	g.begin_setup(["kroos", "melan"])
	var c: Dictionary = g.char_by_key["kroos"]
	c["upgrade"].append_array(g.craft_cards({"tokens": [{"r": 3}, {"r": 3}, {"r": 4}, {"r": 5}, {"r": 6}, {"r": 6}]}))
	g.refresh_char(c)
	ok(g.active(c, "a3") and not g.active(c, "a5"), "克洛丝③三连点激活，⑤即使有两张 6 仍要等前置④")
	c["upgrade"].append_array(g.craft_cards({"tokens": [{"r": 1}, {"r": 1}]}))
	g.refresh_char(c)
	ok(g.active(c, "a4") and g.active(c, "a5") and g.hit_count(c) == 3, "克洛丝④两张 1、⑤两张 6 后三连发")
	var e: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 2})
	var command: Dictionary = c["def"]["abilities"][1]
	ok(g.use_command(c, command), "克洛丝发动统领战术翻滚")
	g.choose_move_target(1, 2)
	ok(_pick_type(g) == "attackTarget" and g.pending.get("after") == "kroos_a3", "统领移动也触发矫捷身手")
	g.cancel()
	ok(g.pending == null and g.phase == "play" and c["pos"]["x"] == 2, "取消统领的追加攻击仍保留移动并返回出牌")
	g.phase = "dispatch"
	g.dispatch_queue.append(c)
	g.next_dispatch()
	g.do_action("move")
	g.choose_move_target(1, 1)
	ok(_pick_type(g) == "attackTarget" and c["pos"]["x"] == 1, "同一轮第二次移动仍可发动③")
	e["hp"] = 30
	var damage := g.atk_of(c)
	g.choose_attack_target(e["uid"])
	ok(e["hp"] == 30 - 3 * damage and g.pending == null and g.phase == "play", "追加攻击使用正常三连发并完成原调度")

func _longmen(seed_value: int = 0, team: Array = ["melan", "kroos"]) -> Game:
	var g := Game.new()
	g.set_level(2, seed_value)
	g.begin_setup(team)
	return g

func _test_longmen_landing() -> void:
	var g := Game.new()
	var seen := {}
	for n in 64:
		g.set_level(2, n)
		var cell := g.pos_name(g.landing_pos)
		if seen.has(cell):
			continue
		seen[cell] = n
		ok(g.rooms.size() == 25 and g.enemies.size() == 5, "落点 %s：25 格与五名初始敌人" % cell)
		ok(g.rooms.filter(func(r): return r.get("recruit", false)).size() == 1 and g.pos_name(g.recruit_room()) == cell, "只有该落点为招募位域")
		var tasks: Array = g.recruit_room()["tasks"]
		ok(tasks.size() == 1 and tasks[0]["id"] == "longmen_landing", "落点拥有且只拥有一个接驳仓")
		var closest := Game.UNREACHABLE
		for e in g.enemies:
			closest = mini(closest, g.distance(g.landing_pos, e["pos"]))
		ok(closest == {"2-1":2, "2-5":3, "4-1":3, "4-5":2}.get(cell, -1), "落点路径距离符合草案：" + cell)
		g.begin_setup(["melan", "kroos"])
		ok(g.front_chars().all(func(c): return c["pos"] == g.landing_pos), "起始双干员同格")
		ok(g.enemies.all(func(e): return not e["alerted"]), "落地不会唤醒初始敌人")
	ok(seen.size() == 4 and seen.keys().all(func(k): return k in ["2-1", "2-5", "4-1", "4-5"]), "四个有效随机落点均可达到")
	for cell in seen:
		g.set_level(2, seen[cell])
		ok(g.pos_name(g.landing_pos) == cell and g.map_seed == seen[cell], "重放落点种子 " + cell)
	ok(g.distance(g.room(2, 1), g.room(3, 1)) == 1 and g.distance(g.room(2, 5), g.room(3, 5)) == 1, "两端都有楼梯")
	ok(g.distance(g.room(2, 3), g.room(3, 3)) == 5, "中列必须绕到端点")

func _test_longmen_tasks() -> void:
	var g := _longmen(0, ["greyy", "kaleido"])
	var c: Dictionary = g.char_by_key["greyy"]
	var depot: Dictionary = g.recruit_room()["tasks"][0]
	for i in 2:
		g.occupy_task(c, depot["id"])
		ok(depot["progress"] == 1 and g.pending_upgrades.is_empty(), "接驳仓每份需要两次占领")
		g.occupy_task(c, depot["id"])
		ok(depot["completed"] == i + 1 and g.pending_upgrades.size() == 3, "接驳仓每份给 3 张升级牌")
		g.auto_assign_upgrades()
	g.occupy_task(c, depot["id"])
	ok(not g.task_available(depot) and g.pending_upgrades.is_empty(), "接驳仓两份后不可重复占领")
	var west: Dictionary = g.room(2, 2)["tasks"][0]
	var east: Dictionary = g.room(2, 4)["tasks"][0]
	g.move_char(c, g.room(2, 2), true)
	var hand := g.hand.size()
	for i in 2:
		g.occupy_task(c, west["id"])
		ok(g.hand.size() == hand + (i + 1) * 2 and g.pending_upgrades.size() == 1, "备用弹药每份立刻摸 2 调度并获得 1 升级")
		g.auto_assign_upgrades()
	g.occupy_task(c, west["id"])
	ok(g.hand.size() == hand + 4 and g.pending_upgrades.is_empty() and west["done"] and east["completed"] == 0, "弹药两份后截止，两侧容量独立")
	var med: Dictionary = g.room(4, 2)["tasks"][0]
	g.move_char(c, g.room(4, 2), true)
	g.occupy_task(c, med["id"])
	g.core_hp = 13
	g.occupy_task(c, med["id"])
	g.occupy_task(c, med["id"])
	ok(g.core_hp == 15 and med["done"], "急救满血照扣次数；每份恢复 2 HP")
	var recruit_job: Dictionary = g.room(3, 1)["tasks"][0]
	g.move_char(c, g.room(3, 1), true)
	for i in 3:
		g.occupy_task(c, recruit_job["id"])
	ok(g.modal != null and g.modal["type"] == "recruit" and recruit_job["done"], "接应站三点后给一次常规招募")
	g.choose_recruit(g.modal["choices"][0])
	if not g.pending_upgrades.is_empty():
		g.auto_assign_upgrades()
	ok(g.front_chars().size() == 3 and g.front_chars().all(func(c2): return c2 == c or c2["pos"] == g.landing_pos), "增援在出生点招募位域部署")
	var relay: Dictionary = g.room(3, 3)["tasks"][0]
	var guard: Dictionary = g.enemies.filter(func(e): return e["spawnTag"] == "relay_patrol")[0]
	guard["pos"] = {"y": 3, "x": 4}
	g.move_char(c, g.room(3, 3), true)
	g.occupy_task(c, relay["id"])
	ok(not g.task_available(relay) and relay["progress"] == 0, "守卫移开不能解锁任务")
	var other: Dictionary = g.spawn_enemy("longmen_patrol", g.room(3, 3))
	g.true_damage_enemy(other, 50)
	ok(not g.task_available(relay), "击败同类非指定敌人不能解锁")
	g.true_damage_enemy(guard, 50)
	ok(g.task_available(relay), "击败指定守卫解锁其任务")
	var candidates := g._remote_occupy_targets({"y":3, "x":4})
	ok(candidates.any(func(o): return o["task"] == relay), "已解锁任务可被格雷伊远程推进")
	g._open_choice({"kind":"remoteOccupy", "char":c, "origin":{"y":3,"x":4}, "rooms":g.rooms})
	g.choose_remote_occupy({"y":3,"x":3}, relay["id"])
	g.occupy_task(c, relay["id"])
	ok(relay["done"] and g.prepared_reward.get("n") == 2, "远程和普通占领统一结算中继")

func _finish_longmen_enemy(g: Game) -> void:
	var budget := 100
	while g.phase == "enemy" and budget > 0:
		budget -= 1
		g.enemy_step()

func _test_longmen_alert() -> void:
	var g := _longmen(0, ["melan", "yanyou"])
	var e: Dictionary = g.enemies[0]
	var start: Dictionary = e["pos"].duplicate()
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(g.core_hp == 20 and e["pos"] == start and e["upgrade"].is_empty() and e["actIdx"] == 0, "未警戒敌人不移动、不攻击、不升级")
	e["shield"] = 3
	g.damage_enemy(e, 2)
	ok(not e["alerted"] and e["shield"] == 1, "完全格挡不会唤醒敌人")
	g.true_damage_enemy(e, 1, false)
	ok(not e["alerted"], "纯失去 HP 不触发警戒")
	g.damage_enemy(e, 1, {"source":g.char_by_key["yanyou"]})
	ok(not e["alerted"] and e["burn"] == 1, "点燃被完全格挡也不警戒")
	g.damage_enemy(e, 1, {"source":g.char_by_key["yanyou"]})
	ok(e["alerted"] and g.enemies.filter(func(foe): return foe["alerted"]).size() == 1, "点燃实际扣血唤醒且不传染")
	var arc: Dictionary = g.enemies[1]
	arc["arc"] = {"bonus":0}
	g.begin_enemy_turn()
	ok(arc["alerted"] and not g.active_enemy_turn.has(arc), "弧光在队列建立后唤醒，不插队")
	_finish_longmen_enemy(g)
	ok(arc["upgrade"].is_empty() and e["upgrade"].size() == 2, "已警戒每轮升级两张；迟到警戒者不会在本轮升级")
	var cross: Dictionary = g.spawn_enemy("longmen_crossbow", g.room(3, 1), false)
	var c: Dictionary = g.char_by_key["melan"]
	g.move_char(c, g.room(2, 2), true)
	ok(not cross["alerted"], "距离 2 不警戒，即使身处射程内")
	g.move_char(c, g.room(2, 1), true)
	ok(cross["alerted"], "隔层楼梯邻接能唤醒敌人")
	g.move_char(c, g.room(2, 2), true)
	ok(cross["alerted"], "离开后仍保持警戒")

	g = _longmen()
	g.enemies.clear()
	for ally in g.front_chars(): g.move_char(ally, g.room(2, 1), true)
	cross = g.spawn_enemy("longmen_crossbow", g.room(3, 2))
	var patrol: Dictionary = g.spawn_enemy("longmen_patrol", g.room(3, 1))
	var guard: Dictionary = g.spawn_enemy("longmen_guard", g.room(4, 1))
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(cross["pos"] == {"y":3,"x":2} and patrol["pos"] == {"y":2,"x":1}, "游弩射程内原地射击，巡查沿楼梯追近再攻击")
	ok(guard["pos"] == {"y":3,"x":1} and guard["shield"] == 3 and patrol["shield"] == 1 and g.core_hp == 16, "盾卫追近加盾但不追加攻击")
	cross["upgrade"] = g.craft_cards({"tokens":[{"r":2},{"r":3}]})
	g.refresh_enemy(cross)
	ok(g.enemy_range(cross) == 3 and cross["atkEff"] == 3, "游弩升级同时加强射程和攻击力")
	g.enemies = [cross]
	for ally in g.front_chars(): g.move_char(ally, g.room(1, 1), true)
	cross["pos"] = {"y":5,"x":1}
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(cross["pos"] == {"y":4,"x":1} and g.core_hp == 13, "升级游弩射程外沿楼梯追近，入射程立刻射击")

func _test_longmen_enemy_upgrades() -> void:
	var g := _longmen()
	g.enemies.clear()
	for ally in g.front_chars(): g.move_char(ally, g.room(2, 1), true)
	var patrol: Dictionary = g.spawn_enemy("longmen_patrol", g.room(5, 1))
	patrol["upgrade"] = [C(1, "S"), C(1, "H")]
	g.refresh_enemy(patrol)
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(patrol["hp"] == 8 and patrol["atkEff"] == 3 and patrol["pos"] == {"y":3,"x":1} and patrol["shield"] == 3 and g.core_hp == 17, "巡查升级可两步跨层追击，攻击力与盾均增强")
	patrol["pos"] = {"y":4,"x":1}
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(patrol["pos"] == {"y":3,"x":1}, "巡查第一次追近已进射程就不再走第二格")
	g.enemies.clear()
	var guard: Dictionary = g.spawn_enemy("longmen_guard", g.room(4, 1))
	guard["upgrade"] = [C(2, "C"), C(2, "D")]
	g.refresh_enemy(guard)
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(guard["hp"] == 12 and guard["pos"] == {"y":3,"x":1} and guard["shield"] == 5 and g.core_hp == 14, "盾卫升级追近给五层防护，仍不在同一行动追击")
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(guard["shield"] == 3 and g.core_hp == 11, "升级盾卫攻击力为 3，命中后重新获得三层防护")
	g.enemies.clear()
	var cross: Dictionary = g.spawn_enemy("longmen_crossbow", g.room(5, 1))
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(cross["hp"] == 7 and cross["pos"] == {"y":4,"x":1} and g.core_hp == 9, "未升级游弩也能移动后在两格射程内开火")
	cross["pos"] = {"y":5,"x":5}
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(g.core_hp == 9, "游弩追近后仍超出射程不攻击")

func _test_longmen_wheel() -> void:
	for mode in 3:
		var g := _longmen()
		var left: Dictionary = g.room(3, 2) if mode == 2 else g.room(3, 1) if mode == 1 else g.room(3, 3)
		var right: Dictionary = g.room(3, 4) if mode == 2 else left
		g.move_char(g.char_by_key["melan"], left, true)
		g.move_char(g.char_by_key["kroos"], right, true)
		# 同距且都合法：让队伍位于 2-3，与两个内列候选的路径距离相等。
		if mode == 0:
			for c in g.front_chars(): g.move_char(c, g.room(2, 3), true)
		g.round = 6
		g.start_round()
		ok(g.wheel_fired.has(7) and g.enemies.size() == (5 if mode == 2 else 6), "T7 投放数量：%d" % mode)
		if mode != 2:
			ok(g.enemies[-1]["pos"] == {"y":3,"x":2 if mode == 0 else 4} and g.enemies[-1]["alerted"], "T7 同距看西，距近跳过，增援已警戒")
		g.round = 6
		g.start_round()
		ok(g.enemies.size() == (5 if mode == 2 else 6), "T7 不重复投放")

	var g := _longmen()
	var outer: Dictionary = g.room(1, 3)["tasks"][0]
	var inside: Dictionary = g.room(2, 2)["tasks"][0]
	g.round = 10
	g.start_round()
	ok(outer["frozen"] and not inside["frozen"] and not g.task_available(outer) and g.core_hp == 20, "T11 冻结外层未完成任务，不扣血")
	ok(g.distance(g.room(2, 1), g.room(1, 3)) == 3, "冻结不封路")
	ok(TaskBrief.requirement(outer).contains("T11") and TaskBrief.requirement(outer).contains("初始封控盾卫"), "详情明确守卫与截止")
	var c: Dictionary = g.char_by_key["melan"]
	var card: Dictionary = c["upgrade"][0]
	var relic := _give_relic(g, "r14", false)
	var hand := g.hand.duplicate()
	g.core_hp = 12
	g.round = 12
	g.start_round()
	ok(g.round == 13 and not g.in_challenge, "第 13 轮尚留在主图发育")
	hand = g.hand.duplicate()
	g.give_task_reward({"t":"prepare", "n":2, "draw":1, "round":14})
	g.dispatch_progress = 2
	g.round = 13
	g.start_round()
	ok(g.rooms.size() == 5 and g.in_challenge and g.battlefield_name() == "封港闸廊" and g.parked == null, "T14 进入不可退出的独立 1×5 地图")
	ok(g.enemies.size() == 1 and g.enemies[0]["key"] == "longmen_boss" and g.enemies[0]["pos"] == {"y":1,"x":5}, "清空原图敌人、灰闸在 1-5")
	ok(g.front_chars().all(func(a): return a["pos"] == {"y":1,"x":1}), "所有干员转入 Boss 房 1-1")
	ok(g.core_hp == 14 and g.hand.size() == hand.size() + 5 and g.hand.slice(0, hand.size()) == hand and g.dispatch_progress == 2, "中继先结算：回血 2、额外摸 1；手牌和调度进度保留")
	ok(c["upgrade"].has(card) and g.relics.has(relic) and g.prepared_reward.is_empty(), "升级区与藏品保留，整备只结算一次")
	var prepare := -1
	var first_draw := -1
	for i in g.logs.size():
		if g.logs[i]["text"].contains("结算临战整备"):
			prepare = i
		if prepare >= 0 and g.logs[i]["cls"] == "draw":
			first_draw = i
			break
	ok(prepare >= 0 and first_draw > prepare and g.logs[first_draw]["text"].count("、") == 0 and g.logs[first_draw + 1]["text"].count("、") == 3, "整备抽牌先于轮初常规抽牌")
	g.leave_challenge_domain()
	ok(g.in_challenge and not g.level_won, "转场未判胜，也不能退出")

func _test_longmen_boss() -> void:
	var g := _longmen(0, ["chen", "melan"])
	g.round = 13
	g.start_round()
	ok(g.hand.size() == 8 and g.core_hp == 20, "未招募、无中继也可以转场；只摸常规牌")
	var boss: Dictionary = g.enemies[0]
	ok(boss["hp"] == 36 and boss["atk"] == 5, "强化版 Boss 初始 HP 36、攻击力 5")
	var first: Dictionary = g.char_by_key["melan"]
	var chen: Dictionary = g.char_by_key["chen"]
	g.upg_deck = []
	for i in 18:
		g.upg_deck.append(C(6, "D"))
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(boss["pos"] == {"y":1,"x":4} and boss["actIdx"] == 1 and boss["upgrade"].size() == 3, "灰闸第 1 轮追近、升级 3")
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(boss["warning"]["cells"] == [{"y":1,"x":4},{"y":1,"x":3},{"y":1,"x":2}] and boss["warning"]["base"] == 6 and boss["warning"]["maxTargets"] == 1, "灰闸亮起第一阶段固定三格预告")
	boss["pos"] = {"y":1,"x":5}
	g.damage_enemy(boss, 18)
	ok(boss["hp"] == 18 and boss["warning"]["base"] == 6 and boss["warning"]["maxTargets"] == 1 and boss["warning"]["cells"][0]["x"] == 4, "灰闸位移、跨半血不会改变已锁定的格子、伤害或打击数")
	boss["upgrade"] = [C(2, "H"), C(3, "D"), C(4, "C")]
	g.refresh_enemy(boss)
	ok(boss["atkEff"] == 7 and boss["warning"]["base"] == 6, "灰闸升级强化追缉，但不修改已锁定的预告")
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(g.core_hp == 20 and g.enemy_warnings().is_empty(), "离开预告格后的清场落空")
	boss["pos"] = {"y":1,"x":4}
	boss["actIdx"] = 4
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(boss["warning"]["base"] == 10 and boss["warning"]["maxTargets"] == 2 and boss["warning"]["cells"].size() == 4, "升级后半血预告伤害 10，扩成四格、最多击两处")
	g.move_char(first, g.room(1, 3), true)
	g.move_char(chen, g.room(1, 2), true)
	first["shield"] = 2
	chen["buffer"] = 1
	boss["str"] = 1
	g.begin_enemy_turn()
	g.enemy_step()
	ok(g.core_hp == 11 and first["shield"] == 0 and chen["buffer"] == 0, "半血清场打击两个不同房间，各自处理力量、防护与缓冲")
	_finish_longmen_enemy(g)
	g.move_char(first, g.room(1, 2), true)
	boss["pos"] = {"y":1, "x":4}
	g._boss_warn(boss)
	g._boss_fire(boss)
	ok(g.core_hp == 1, "两名干员在同一预告格时不会吃两次清场")
	g._boss_warn(boss)
	boss["hp"] = 1
	g.add_round_strength(chen, 2)
	g.pending = {"type":"chenA5Attack", "char":chen, "targets":[boss]}
	chen["flags"]["chenA5"] = {"left":["a2"]}
	g.choose_chen_a5_attack(boss["uid"])
	ok(g.level_won and g.game_over and g.phase == "over" and g.pending == null and g.enemy_warnings().is_empty() and boss["warning"].is_empty(), "陈⑤击败灰闸：终局立即结束，消除预告与追加行动")
	g = _longmen()
	g.round = 13
	g.start_round()
	g.core_hp = 1
	first = g.front_chars()[0]
	boss = g.enemies[0]
	g.move_char(first, g.room(1, 4), true)
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(g.game_over and not g.level_won and g.core_hp == 0, "灰闸战中核心归零判负")

func _test_longmen_boss_aftermath() -> void:
	var g := _longmen()
	g.round = 13
	g.start_round()
	var boss: Dictionary = g.enemies[0]
	var first: Dictionary = g.front_chars()[0]
	var second: Dictionary = g.front_chars()[1]
	g.upg_deck = [C(1, "C"), C(1, "S"), C(1, "H"), C(1, "D"), C(1, "S"), C(1, "C")]
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(not g.enemy_active(boss, "e2"), "灰闸升级不足四张黑牌时未开启余震")
	g.begin_enemy_turn()
	_finish_longmen_enemy(g)
	ok(g.enemy_active(boss, "e2") and boss["warning"]["aftermath"] == 0, "正常升级发牌激活余震，但不改变已发布的预告")
	g.move_char(first, g.room(1, 3), true)
	g.move_char(second, g.room(1, 3), true)
	g._boss_warn(boss)
	ok(boss["warning"]["aftermath"] == 3 and boss["warning"]["maxTargets"] == 1, "激活后新预告锁定 3 点余震，不改变主炮的房间打击上限")
	g._boss_fire(boss)
	ok(g.core_hp == 8, "同格两人只吃一次主炮，各吃独立的 3 点余震")
	g.core_hp = 20
	g._boss_warn(boss)
	g.move_char(second, g.room(1, 5), true)
	first["shield"] = 7
	second["buffer"] = 1
	g._boss_fire(boss)
	ok(g.core_hp == 18 and first["shield"] == 0 and second["buffer"] == 1, "防护按两段分别扣除，走出预告格可同时避开主炮与余震")
	g.move_char(second, g.room(1, 2), true)
	g._boss_warn(boss)
	first["shield"] = 9
	g._boss_fire(boss)
	ok(second["buffer"] == 0 and g.core_hp == 18, "缓冲可抵挡余震，超出主炮房间上限的角色也会受余震")


func _test_summon_targets() -> void:
	var g := _longmen()
	g.enemies.clear()
	g.recruit("camera", g.room(2, 1))
	var car: Dictionary = g.char_by_key["camera"]
	g.recruit("yanyou", g.room(4, 1))
	var flame: Dictionary = g.char_by_key["yanyou"]
	g.recruit("camera_2", g.room(3, 1))
	var fiction: Dictionary = g.char_by_key["camera_2"]
	# 预留类型当前没有实装角色，用临时定义验证规则，不修改共享模板。
	fiction["def"] = fiction["def"].duplicate()
	fiction["def"]["summonType"] = "fictional"
	for c in g.frontline_roles():
		g.move_char(c, g.room(3, 5), true)
	ok(Glossary.collect(car).has("实体召唤物") and Glossary.collect(fiction).has("虚构召唤物"), "词栏区分实体与虚构召唤物")
	ok(g.frontline_roles().size() == 2 and g._enemy_targets().size() == 4 and g._enemy_targets().has(flame), "小车和炎佑可被选中，但都不计入前线")
	var patrol: Dictionary = g.spawn_enemy("longmen_patrol", {"y": 3, "x": 2}, false)
	ok(not patrol["alerted"] and g._enemy_target(patrol) == car, "同层更近的虚构召唤物不触发警戒，也不成为寻路目标")
	g.move_char(car, g.room(3, 1), true)
	ok(patrol["alerted"], "实体摄影小车进入 1 格警戒半径后唤醒敌人")
	g.move_char(car, g.room(2, 1), true)
	g.begin_enemy_turn()
	g.enemy_step()
	ok(patrol["pos"] == {"y": 3, "x": 1}, "敌人向跨层通道移动，追击实体召唤物")
	g.enemy_step()
	ok(g.core_hp == 18, "敌人攻击实体摄影小车，扣除共享核心 HP")
	var gate: Dictionary = g.spawn_enemy("longmen_boss", {"y": 3, "x": 1})
	gate["warning"] = {"cells": [flame["pos"], fiction["pos"]], "origin": gate["pos"], "base": 4, "maxTargets": 1, "aftermath": 1}
	flame["shield"] = 4
	g._boss_fire(gate)
	ok(flame["shield"] == 0 and g.core_hp == 16, "主炮跳过更近的虚构目标并命中炎佑；余震波及两类召唤物，各扣核心 1 点")
	g.lose_hp(fiction, 1)
	ok(g.core_hp == 15, "虚构召唤物直接失去 HP 也扣除核心")

func _test_difficulty() -> void:
	var g := Game.new()
	ok(g.difficulty == "easy" and g.enemies[0]["hp"] == 8, "关卡 1 默认简单，源石虫维持原版")
	for mode in ["normal", "hard"]:
		g.set_level(1, -1, mode)
		var hard: bool = mode == "hard"
		ok(g.difficulty == mode and g.enemies[0]["hp"] == (12 if hard else 10) and g.enemies[0]["atk"] == (3 if hard else 2), "切尔诺伯格根据难度生成源石虫：" + mode)
		g.begin_setup(["melan", "kroos"])
		g.round = 9
		g.start_round()
		var boss: Dictionary = g.enemies[0]
		ok(g.in_challenge and boss["key"] == "soldier" and boss["hp"] == (24 if hard else 20) and boss["def"]["upgrade"] == (5 if hard else 4), "T10 挑战领域生成对应难度 Boss：" + mode)
	var easy := _longmen(41)
	for mode in ["normal", "hard"]:
		g.set_level(2, 41, mode)
		var hard: bool = mode == "hard"
		ok(g.landing_pos == easy.landing_pos and g.rooms.size() == easy.rooms.size() and g.LEVEL["timeWheel"] == easy.LEVEL["timeWheel"], "龙门的难度不改变同种子落点、地图和时间之轮：" + mode)
		for i in g.enemies.size():
			var e: Dictionary = g.enemies[i]
			var original: Dictionary = easy.enemies[i]
			ok(e["hp"] == original["hp"] + (4 if hard else 2) and e["atkEff"] == original["atkEff"] + int(hard) and e["def"]["upgrade"] == 2 + int(hard) and not e["alerted"], "龙门不同难度的初始敌人倍率及休眠规则：" + mode)
		g.begin_setup(["melan", "kroos"])
		g.round = 13
		g.start_round()
		var gate: Dictionary = g.enemies[0]
		ok(g.final_boss_uid == gate["uid"] and gate["hp"] == (46 if hard else 42) and gate["atkEff"] == (6 if hard else 5), "T14 生成对应难度灰闸：" + mode)
		g._boss_warn(gate)
		ok(gate["warning"]["base"] == (7 if hard else 6), "灰闸清场预告按难度锁定实际基础伤害：" + mode)
		g.begin_enemy_turn()
		g.finish_enemy_turn()
		ok(gate["upgrade"].size() == (5 if hard else 4), "敌方回合结算使用相应难度的升级速度：" + mode)
	ok(easy.enemies[0]["def"]["upgrade"] == 2 and GameData.DATA["ENEMIES"]["longmen_boss"]["barrage"]["base"] == 6, "高难度不会改写简单难度或全局敌人模板")
	g.set_level(0, -1, "hard")
	ok(g.difficulty == "easy", "训练室不接受难度强化")
	g.set_level(2, 41, "unknown")
	ok(g.difficulty == "easy" and g.enemies[0]["hp"] == easy.enemies[0]["hp"], "无效难度安全回退到简单")

func _ranks(points: Array, suit: String = "C") -> Array:
	var cards: Array = []
	for n in points:
		cards.append(Game.make_card({"r": n, "suit": suit}))
	return cards

func _test_folivo() -> void:
	var g := Game.new()
	g.set_level(0)
	g.begin_setup(["folivo", "kroos"])
	var f: Dictionary = g.char_by_key["folivo"]
	f["upgrade"].append_array(_ranks([3, 4, 5, 6]))
	g.refresh_char(f)
	for i in 3:
		g.start_round()
		g.hand = _ranks([2])
		g.discard = _ranks([2])
		ok(g.play_card(0), "稀音：通过出牌流程调度")
		g.do_action("tactic")
		g.choose_tactic("a1")
		for step in 4:
			if g.pending == null:
				break
			g.do_action("skip")
	var cars := g.front_chars().filter(g.is_camera)
	ok(cars.size() == 3 and g.frontline_roles().size() == 2, "三辆车是独立单位且不占前线")
	if cars.size() != 3:
		return
	ok(not g.available_tactics(f).any(func(a): return a["key"] == "a1"), "车满不能浪费动作继续召唤")
	ok(g.upgrade_targets().filter(func(x): return x["key"].begins_with("camera")).size() == 1, "三辆车只显示一个分牌目标")
	var a: Dictionary = cars[0]
	var b: Dictionary = cars[1]
	ok(is_same(a["upgrade"], b["upgrade"]) and is_same(b["upgrade"], cars[2]["upgrade"]), "同名实例共享同一个牌区")
	g.pending_upgrades = _ranks([1, 2, 3, 6, 6, 6]).map(func(card): return {"card": card})
	g.modal = {"type": "upgrade"}
	for i in 6:
		g.assign_upgrade("camera")
	ok(cars.all(func(car): return g.atk_of(car) == 7 and g.active(car, "a2")), "共用牌区的三连与三个 6 同步激活；泛用 +3 和强化 +3")
	g.start_round()
	ok(int(f["shield"]) == 0 and cars.all(func(car): return int(car["shield"]) == 2), "反侦查设备每辆各得 2 层防护，不给稀音")
	g.pending = {"type": "action", "char": a}
	g.do_action("occupy")
	ok(g.pending["type"] == "action", "摄影车普通调度不能占领")
	g.pending = {"type": "action", "char": f}
	g.do_action("tactic")
	g.choose_tactic("a2")
	g.cancel()
	ok(g.pending == null and not g.used_tactic_types.has("folivo:a2"), "取消选车不会记作已执行的战术种类")
	f["on_field"] = false
	a["shield"] = 9
	g.start_round()
	ok(cars.all(func(car): return int(car["shield"]) == 2), "稀音不在场时每辆车仍独立刷新，不叠加上一轮的防护")
	f["on_field"] = true
	g.pending = {"type": "action", "char": f}
	g.do_action("tactic")
	g.choose_tactic("a2")
	g.choose_assist_target(b["key"])
	g.do_action("occupy")
	g.choose_occupy_task("recruit_all")
	ok(g.modal != null and g.modal["kind"] == "char", "稀音②可以让车完成带奖励的占领")
	g.cancel_modal()
	ok(g.pending == null and g.assist.is_empty(), "关闭占领奖励后回到原流程")
	var target: Dictionary = g.spawn_enemy("soldier", {"y":1,"x":1})
	target["hp"] = 60
	target["shield"] = 8
	g.perform_attack(a, target)
	ok(int(target.get("vulnerable", 0)) == 0 and target["hp"] == 60, "被防护全吸收的车攻击不挂易伤")
	g.hand = _ranks([1, 2], "H") + _ranks([3], "D")
	var cmd: Dictionary = f["def"]["abilities"][4]
	ok(g.use_command(f, cmd) and g.pick_camera_discard(0), "稀音⑤能弃置不遵循出牌匹配的牌")
	for i in 3:
		g.do_action("attack")
		g.choose_attack_target(target["uid"])
	ok(g.pending == null and target["hp"] == 38 and target["vulnerable"] == 1, "三车逐次攻击：6、8、8，易伤同一敌人一轮一次")
	ok(g.use_command(f, cmd) and not g.pick_camera_discard(0) and g.pick_camera_discard(1), "再次发动允许新花色、拒绝本轮弃过的花色")
	for i in 3:
		g.do_action("skip")
	ok(not g.can_use_command(f, cmd) and g.dispatch_progress == 0 and g.hand.size() == 1, "弃牌不算调度或调度进度")
	g.start_round()
	ok(int(target["vulnerable"]) == 0 and g.can_camera_discard(g.hand[0]), "新一轮重置易伤和弃牌记录")
	g.choose_relic("r10")
	ok(g.modal != null and not g.modal["fronts"].has("camera") and not g.modal["fronts"].has("camera_2"), "召唤物不接受装备")

func _test_makiri() -> void:
	var g := Game.new()
	g.set_level(0)
	g.begin_setup(["makiri", "hibisc"])
	var m: Dictionary = g.char_by_key["makiri"]
	var h: Dictionary = g.char_by_key["hibisc"]
	ok(CardDB.check(m["upgrade"], m["def"]["abilities"][0]["cd"])["ok"] and m["upgrade"].size() == 2, "松桐核心发出正确 X/2X")
	ok(g.modal != null and g.pending_upgrades.size() == 2, "松桐入场奖励正常打开分牌")
	g.assign_upgrade("hibisc")
	g.assign_upgrade("hibisc")
	m["upgrade"] = _ranks([1, 2, 3, 1])
	g.refresh_char(m)
	ok(g.active(m, "a2") and not g.active(m, "a3"), "同点数 X 及奇数和正确判断")
	m["upgrade"] = _ranks([1, 2, 3])
	g.refresh_char(m)
	ok(not g.active(m, "a2") and g.active(m, "a3") and g.active(m, "a5"), "缺重复 X 不激活②，偶数与 6 的倍数正确激活")
	var cmd: Dictionary = m["def"]["abilities"][4]
	ok(not g.can_use_command(m, cmd), "没有执行过战术时松桐不能额外调度")
	g.core_hp = 12
	g.pending = {"type": "action", "char": h}
	g.do_action("tactic")
	g.choose_tactic("makiri_shared_heal")
	ok(g.core_hp == 14 and not g.available_tactics(m).any(func(a): return a["key"] == "a3"), "共享治疗回 2 HP，其他人本轮不能重复用")
	ok(g.used_tactic_types.size() == 1 and g.use_command(m, cmd), "实际战术种类提供一次真调度")
	g.do_action("skip")
	ok(g.phase == "play" and not g.can_use_command(m, cmd), "⑤用尽局内次数，流程正确返还")
	g.start_round()
	ok(g.available_tactics(m).any(func(a): return a["key"] == "a3") and not g.can_use_command(m, cmd), "新轮只刷新治疗，不刷新统领已用次数")
	m["upgrade"] = _ranks([1, 2, 3, 1, 1])
	g.refresh_char(m)
	g.pending = {"type": "action", "char": m}
	g.do_action("tactic")
	g.choose_tactic("a2")
	g.choose_assist_target("hibisc")
	ok(g.pending["char"] == h and not g.available_actions(h).any(func(x): return x["key"] == "tactic"), "②操控另一角色但只能基础行动")
	g.do_action("skip")
	g.pending = {"type": "action", "char": m}
	g.do_action("tactic")
	g.choose_tactic("a4")
	ok(m["upgrade"].size() == 4 and g.pending["char"] == h, "④支付一张 1 或 6 并按前线顺序结算")
	g.do_action("occupy")
	g.choose_occupy_task("recruit_all")
	ok(g.modal != null and g.pending == null and g.assist.get("waiting", false), "④先等待占领奖励，不能跳过弹窗")
	g.choose_pick_all("fang")
	ok(g.pending != null and g.pending["char"] == m, "选择并真正招募以后才继续结算下一人")
	g.do_action("occupy")
	g.choose_occupy_task("logistics")
	ok(g.modal != null and g.pending_upgrades.size() == 10, "第二人的奖励同样完整")
	g.auto_assign_upgrades()
	ok(g.assist.is_empty() and g.pending == null and g.used_tactic_types.has("makiri:a4"), "分牌完毕恢复出牌，本次战术计一种")
	g.recruit("makiri", g.recruit_room())
	ok(g.pending_upgrades.is_empty(), "同一局重新登场不可重复领取入场奖励")

func _test_notion_relic_changes() -> void:
	var g := Game.new()
	g.begin_setup(["melan", "kroos"])
	g.set_roster(["melan", "kroos"])
	var m: Dictionary = g.char_by_key["melan"]
	for no in [3, 8, 11, 12, 13, 14]:
		var key := "r%d" % no
		g.choose_relic(key)
		ok(g.has_relic(key), "Notion 无 CD 藏品获得即激活：" + key)
	ok(g.str_of(m) == 1, "悲伤的红自己获得时也触发")
	g.open_recruit(2)
	ok(g.modal != null and g.modal["choices"].size() == 1 and not g.roster.has(g.modal["choices"][0]), "白泽在携带名单没有剩余时也给额外候选")
	g.modal = null
	g.choose_relic("r1")
	m["upgrade"].append_array(_ranks([3, 3, 3]))
	g.choose_equip_target("melan")
	var top_two := g.upg_deck.slice(-2)
	var hand_size := g.hand.size()
	g.pending = {"type": "action", "char": m}
	g.do_action("tactic")
	g.choose_tactic("eq_r1")
	ok(top_two.all(func(c): return m["upgrade"].has(c)) and g.hand.size() == hand_size and not m["flags"].has("cdOverride"), "一串钱伥结算两张升级牌，不改 CD 或调度牌")
	ok(g.used_tactic_types.has("eq_r1"), "装备战术也计入松桐统领的战术种类")
	var e: Dictionary = g.spawn_enemy("soldier", {"y": 1, "x": 1})
	g.damage_enemy(e, 3, {"source": m})
	ok(e["hp"] == 9 and g.damage_pct(m) == 100, "封神榜翻倍最终伤害，不直接改攻击力")
	g.choose_relic("r9")
	g.choose_relic("r15")
	for n in [4, 6]:
		g.pending_upgrades.append({"card": Game.make_card({"r": n, "suit": "H"})})
	g.assign_upgrade_to_relic("r9")
	ok(not g.has_relic("r9"), "长明灯引一张红牌不点亮")
	g.assign_upgrade_to_relic("r9")
	ok(g.has_relic("r9"), "长明灯引两张红牌点亮")
	g.pending_upgrades.append({"card": Game.make_card({"r": 1})})
	g.assign_upgrade_to_relic("r15")
	ok(g.frontline_limit() == 5, "薄行囊一张点数 1 即加一个前线名额")

	var k: Dictionary = g.char_by_key["kroos"]
	g.choose_relic("r17")
	k["upgrade"].append(Game.make_card({"r": 6}))
	g.choose_equip_target("kroos")
	var before := int(k["shield"])
	g.give_shield(k, 2, m)
	ok(k["shield"] == before + 4, "剑锤按防护接收者翻倍")
	var makiri: Dictionary = g.char_by_key["makiri"]
	var core: Dictionary = makiri["def"]["abilities"][0]["cd"]
	ok(not CardDB.check(_ranks([2, 3]), core)["ok"], "2X 必须整除，不能把 3 舍入为 2×2")
	var mod := CardDB.add_pair({"sumMultiple": 6})
	ok(not CardDB.check(_ranks([1, 2, 3]), mod)["ok"] and CardDB.check(_ranks([2, 2, 2]), mod)["ok"], "剑锤对整区和牌型也要求额外对子")
	var high_cd := CardDB.add_pair({"anyOf": [{"tokens":[{"r":1}]}, {"tokens":[{"r":6}]}]})
	ok(not CardDB.check(_ranks([1, 1]), high_cd)["ok"] and CardDB.check(_ranks([1, 3, 3]), high_cd)["picks"].size() == 3, "剑锤高能支付使用扩展牌型且不重复用牌")
	g.recruit("kaleido", g.recruit_room())
	var mirror: Dictionary = g.char_by_key["kaleido"]
	g.hand = _ranks([2], "S")
	g.discard = _ranks([2], "S")
	g.play_card(0)
	g.do_action("skip") # 先跳过同花色的玫兰莎。
	g.do_action("move")
	g.choose_move_target(1, 2)
	ok(g.pending != null and g.pending.get("assist_title", "") == "果腹", "果腹能在镜匠多段行动内部发动")
	g.do_action("skip")
	ok(g.pending != null and mirror["flags"].get("multi", {}).get("left", -1) == 1, "果腹追加不覆盖镜匠的下一动作")
	g.do_action("skip")
