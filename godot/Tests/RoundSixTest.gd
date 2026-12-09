extends SceneTree

const Portraits := preload("res://Scripts/SPortraitAssets.gd")
const FX := preload("res://Scripts/BattleFxStyle.gd")
const Squads := preload("res://Scripts/SquadRules.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	call_deferred("_run")

func ok(yes: bool, message: String) -> void:
	if yes:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", message)

func card(rank: int) -> Dictionary:
	return Game.make_card({"r": rank, "suit": "S"})

func zone(unit: Dictionary, g: Game, ranks: Array) -> void:
	unit["upgrade"].assign(ranks.map(card))
	g._refresh_upgrade_zone(unit)

func field() -> Game:
	seed(61891)
	var g := Game.new()
	g.set_level(0)
	g.enemies.clear()
	g.rooms = []
	for y in range(1, 3):
		for x in range(1, 6):
			g.rooms.append({"x": x, "y": y, "name": "测试", "locked": false, "tasks": []})
	g._index_rooms()
	g.phase = "play"
	g.round = 1
	return g

func place(g: Game, actor: Dictionary, at: Dictionary) -> bool:
	g.phase = "dispatch"
	g.pending = {"type": "action", "char": actor}
	g.do_action("tactic")
	g.choose_tactic("a1")
	return g.choose_engine_cell(at.y, at.x)

func _cd_patterns() -> void:
	var cases := [
		[[3,3,3,3,4], true], [[3,3,3,3], false], [[3,3,3,3,5], false],
		[[6,6,6,6,1], false], [[3,3,3,4], false], [[1,4,4,4,4,5,6], true]
	]
	for row in cases:
		var g := field()
		g.recruit("platinum")
		var p: Dictionary = g.char_by_key.platinum
		var cd: Dictionary = p.def.abilities[4].cd
		var cards: Array = []
		for rank in row[0]:
			cards.append(Game.make_card({"r": rank, "suit": Game.SUITS[cards.size() % 4]}))
		var match_: Dictionary = CardDB.check(cards, cd)
		ok(match_.ok == row[1], "白金⑤：%s → %s" % [str(row[0]), row[1]])
		p.upgrade.assign(cards)
		g._refresh_upgrade_zone(p)
		ok(g.active(p, "a5") == row[1] and g.shared_upgrade_enabled == row[1], "新局白金⑤共享区 %s" % str(row[0]))
		if match_.ok:
			var ids := {}
			for pick in match_.picks:
				ids[pick.id] = true
			ok(ids.size() == 5, "白金⑤匹配五张不同实体牌")
		ok(CardDB.text(cd).split(" ", false) == PackedStringArray(["X", "X", "X", "X", "X+1"]), "白金⑤速查 CD 为 X X X X X+1")

func _white_stats() -> void:
	var g := field()
	g.recruit("platinum", {"x": 2, "y": 1})
	var p: Dictionary = g.char_by_key.platinum
	ok(g.count_of(p, "a1") == 1 and g.atk_of(p) == 2, "A 核心保证一张 A 档，提供 +1 攻击")
	zone(p, g, [1, 2, 3])
	ok(g.count_of(p, "a1") == 3 and not g.active(p, "a5"), "1,2,3 激活三层 A，不触发白金⑤")
	zone(p, g, [4, 4, 5, 5])
	ok(p.stats.range == 5 and g.count_of(p, "a2") == 4, "B 档 4/5，每张一次，初始距离 1")
	zone(p, g, [])
	g.refresh_char(p)
	g.refresh_char(p)
	ok(p.stats.range == 5 and g.count_of(p, "a2") == 4, "白金②记最高层，刷新不累计且移牌不退")
	zone(p, g, [1, 2, 3, 4])
	ok(g.active(p, "a4") and not g.active(p, "a5") and not g.shared_upgrade_enabled, "四连号单独激活白金④，不共享")
	zone(p, g, [1, 4, 4, 4, 4, 5, 6])
	ok(g.active(p, "a4") and g.active(p, "a5"), "区内有杂牌，四张 4 与一张 5 仍能激活白金⑤")
	zone(p, g, [1, 4, 4, 4, 6])
	ok(g.atk_of(p) == 3, "起始 1 + 一张 A 档 + 一张 6 的泛用升级 = 3")
	var e: Dictionary = g.spawn_enemy("slug", p.pos)
	var f: Dictionary = g.spawn_enemy("slug", p.pos)
	e.hp = 50
	f.hp = 50
	var ref: Dictionary = g.discard.back()
	var attacks := []
	g.presentation.connect(func(ev):
		if ev.kind == "attack": attacks.append(ev))
	g.pending = {"type": "action", "char": p}
	g.do_action("attack")
	g.choose_attack_target(e.uid)
	g.cancel()
	ok(attacks.is_empty() and p.upgrade.size() == 5, "取消攻击不入弃牌堆或发攻击事件")
	g.do_action("attack")
	g.choose_attack_target(e.uid)
	g.choose_attack_target(f.uid)
	g.confirm_multi_attack()
	ok(e.hp == 47 and f.hp == 47 and attacks.size() == 2, "同一事务中两个目标都吃同一攻击数值")
	ok(p.upgrade.size() == 3 and g.discard.size() == 3 and is_same(g.discard.back(), ref), "奇数五张弃 2；加入弃牌堆不改变响应顶牌")
	ok(g.active(p, "a4") and g.active(p, "a5"), "弃牌不让永恒掉线")
	zone(p, g, [1, 2, 4, 4])
	g.perform_attack(p, e)
	ok(p.upgrade.size() == 2, "单体攻击的偶数四张弃 2")
	var abundant: Array = []
	abundant.resize(16)
	abundant.fill(1)
	zone(p, g, abundant)
	ok(g.count_of(p, "a1") == 16, "共享区有大量 A 档时不受历史 12 层上限截断")

func _white_command_and_share() -> void:
	var g := field()
	g.recruit("platinum", {"x": 2, "y": 1})
	var p: Dictionary = g.char_by_key.platinum
	var ab: Dictionary = p.def.abilities[2]
	zone(p, g, [2, 5, 5])
	ok(not g.can_use_command(p, ab), "有支付牌但没 CD 1，不能发动")
	zone(p, g, [1, 5, 5])
	var first: Dictionary = p.upgrade[1]
	var second: Dictionary = p.upgrade[2]
	var top := card(1)
	g.draw_deck = [card(1), card(2), card(1), top]
	var n_hand := g.hand.size()
	var events := []
	g.presentation.connect(func(ev): events.append(ev))
	ok(g.use_command(p, ab), "CD 满足开启统领支付选择")
	ok(not g.choose_platinum_payment(p.upgrade[0].id) and p.upgrade.size() == 3 and events.is_empty(), "不能支付 1，不能在选择时播发动")
	g.cancel()
	ok(not g.choose_platinum_payment(first.id) and events.is_empty(), "取消后旧点击无效")
	ok(g.use_command(p, ab) and g.choose_platinum_payment(first.id), "支付 5 后从牌堆入区")
	ok(p.upgrade.has(top) and g.discard.has(first) and g.hand.size() == n_hand and g.phase == "play", "堆顶进入升级区、支付入弃牌、无抽手牌或调度")
	ok(not g.choose_platinum_payment(first.id), "重复提交不能二次扣牌")
	ok(g.use_command(p, ab) and g.choose_platinum_payment(second.id), "同一阶段可再统领一次")
	ok(events.filter(func(ev): return ev.kind == "command").size() == 2, "只发两次实际统领事件")
	g.draw_deck.clear()
	g.discard.assign([card(1)])
	zone(p, g, [1, 5])
	ok(not g.can_use_command(p, ab), "牌堆不能给足两张时不开放提交")
	g = field()
	g.recruit("platinum")
	g.recruit("hibisc")
	p = g.char_by_key.platinum
	var h: Dictionary = g.char_by_key.hibisc
	zone(h, g, [5])
	var saved: Dictionary = h.upgrade[0]
	var equip := g.make_relic(g._relic_def("r1"))
	h.equip = equip
	var s_events := []
	g.presentation.connect(func(ev):
		if ev.kind == "s_activation" and ev.actor.key == "platinum": s_events.append(ev))
	zone(p, g, [1, 3, 6])
	ok(not g.shared_upgrade_enabled and not is_same(p.upgrade, h.upgrade) and s_events.is_empty(), "1,3,6 不启动共享区或播 S")
	p.upgrade.clear()
	for suit in Game.SUITS:
		p.upgrade.append(Game.make_card({"r": 3, "suit": suit}))
	p.upgrade.append(card(4))
	g._refresh_upgrade_zone(p)
	ok(g.shared_upgrade_enabled and is_same(p.upgrade, h.upgrade) and p.upgrade.size() == 6 and p.upgrade.has(saved), "四花色同点 3 加一张 4 启动一次，共享区真实合并")
	ok(is_same(g.relic_zone(equip), p.upgrade) and p.equip == null, "装备归芙蓉独有，但读取同一批牌")
	ok(g.upgrade_targets().filter(func(t): return t.kind == "char").size() == 1, "分配面板只有一个共享入口")
	g.pending_upgrades = [{"card": card(2)}]
	g.assign_upgrade("hibisc")
	ok(p.upgrade.size() == 7 and s_events.size() == 1 and not h.def.abilities.has(ab), "分配写入一次，S 演出只触发一次")
	p.on_field = false
	p.pos = null
	g.recruit("wayfarer")
	var after := g.shared_upgrade_cards.size()
	g.recruit("platinum")
	ok(g.shared_upgrade_cards.size() == after and is_same(g.char_by_key.wayfarer.upgrade, p.upgrade) and s_events.size() == 1, "白金退场共享仍在；回归不补发核心牌或 S 演出")
	g.new_game()
	ok(not g.shared_upgrade_enabled and g.shared_upgrade_cards.is_empty(), "重开不保留共享或永恒层")

func _wayfarer() -> void:
	var g := field()
	g.recruit("wayfarer", {"x": 1, "y": 1})
	var p: Dictionary = g.char_by_key.wayfarer
	zone(p, g, [])
	ok(g.floating_engine_profile() == {"count": 0, "cap": 1, "damage": 1, "range": 1}, "空区从 0/1/1/1 起，不激活正倍数")
	for row in [[3, 1, 2, 1], [6, 1, 2, 2], [9, 2, 2, 1], [18, 3, 3, 3]]:
		zone(p, g, [3, 6] if row[0] == 9 else ([6, 6, 6] if row[0] == 18 else [row[0]]))
		var profile := g.floating_engine_profile()
		ok(profile.cap == row[1] and profile.damage == row[2] and profile.range == row[3], "旅骨整区点数：%d" % row[0])
	var events := []
	g.presentation.connect(func(ev): events.append(ev))
	ok(not place(g, p, {"x": 5, "y": 1}) and events.is_empty(), "越出距离 3 的格子禁止选择，不播战争音效")
	g.cancel()
	ok(g.pending.type == "tacticPick" and g._floating_engines().is_empty(), "取消回战术列表，不生成")
	ok(place(g, p, {"x": 4, "y": 1}), "最远距离 3 的格子可放置")
	var a: Dictionary = g._floating_engines()[0]
	ok(not a.has("upgrade") and not a.def.has("suit") and g.char_suits(a).is_empty() and g.frontline_roles().size() == 1, "引擎无升级区/花色，不计前线")
	ok(not g._enemy_targets().has(a) and not g.can_attack(a, g.spawn_enemy("slug", p.pos)), "敌方不可直接选中、引擎不可执行攻击行动")
	g.pending_upgrades = [{"card": card(2)}]
	g.assign_upgrade(a.key)
	ok(g.pending_upgrades.size() == 1, "引擎不收升级牌")
	g.pending_upgrades.clear()
	var e: Dictionary = g.spawn_enemy("slug", a.pos)
	e.hp = 23
	e.shield = 2
	var hp := g.core_hp
	g.phase = "play"
	g.begin_enemy_turn()
	g.begin_enemy_turn()
	ok(a.engine_age == 1 and e.hp == 22 and g.core_hp == hp, "首脉冲受防护且重入不重复；受损不扣核心")
	g.round += 1
	ok(place(g, p, {"x": 4, "y": 1}), "同房间可有另一个实例，没有占格规则")
	var b: Dictionary = g._floating_engines()[1]
	ok(a.key != b.key and a.engine_age == 1 and b.engine_age == 0, "两实例各自计龄，ID 不复用")
	zone(p, g, [3])
	ok(g.floating_engine_targets(p).is_empty() and g._floating_engines().size() == 2, "降低上限不追加放置、不自动删除已有实例")
	zone(p, g, [6, 6, 6])
	g.damage_char(b, 1, e)
	ok(g.core_hp == hp - 1 and b.engine_age == 0, "引擎实际受范围伤害扣共享核心，独立于脉冲受损")
	g.phase = "play"
	g.begin_enemy_turn()
	ok(a.engine_age == 2 and b.engine_age == 1 and e.hp == 16, "第二轮同一敌人可被两个引擎分别命中")
	g.round += 1
	var before := g.run_lmd
	e.hp = 3
	g.phase = "play"
	g.begin_enemy_turn()
	ok(not a.on_field and b.on_field and b.engine_age == 2 and not g.enemies.has(e) and g.run_lmd > before, "第三次先杀再消失，其他引擎仍结算")
	ok(events.filter(func(ev): return ev.kind == "kill" and ev.target.uid == e.uid).size() == 1, "一个敌人只发一次击杀事件")
	g.enter_challenge_domain({"width": 3, "depth": 2}, null)
	ok(not b.on_field and g._floating_engines().is_empty() and not g.char_by_key.has(b.key), "换图不把引擎带入新棋盘")
	g.leave_challenge_domain()
	ok(g._floating_engines().is_empty(), "回原图不复活已清理引擎")

func _wayfarer_boss() -> void:
	var g := field()
	g.set_level(2, 41)
	g.recruit("wayfarer")
	var p: Dictionary = g.char_by_key.wayfarer
	g.enter_challenge_domain({"name": "测试领域", "width": 5, "depth": 1, "finalBattle": true}, {"spawn": "longmen_boss"})
	zone(p, g, [6, 6, 6])
	var boss: Dictionary = g.enemies[0]
	boss.hp = 3
	var extra: Dictionary = g.spawn_enemy("slug", boss.pos)
	extra.hp = 9
	g.round = 14
	ok(place(g, p, {"x": 3, "y": 1}), "终战棋盘可以生成自己的引擎")
	var outcomes := []
	g.run_ended.connect(func(n, win): outcomes.append([n, win]))
	g.phase = "play"
	g.begin_enemy_turn()
	g.begin_enemy_turn()
	g.emit_changed()
	ok(g.game_over and g.level_won and extra.hp == 9 and outcomes.size() == 1, "脉冲击杀终战 Boss 后立即停止余伤且只结算一次")

func _roster_and_assets() -> void:
	var roster := ["platinum", "wayfarer", "melan", "kroos", "fang", "hibisc", "rope", "glaze"]
	ok(Squads.valid(roster), "新角色纳入八人手选、预设合法列表")
	var invalid := roster.duplicate()
	invalid[0] = "floating_engine"
	ok(not Squads.valid(invalid), "浮游引擎不能选择携带")
	var g := field()
	g.set_roster(roster)
	g.open_recruit(99)
	ok(g.modal.choices.has("platinum") and g.modal.choices.has("wayfarer") and not g.modal.choices.has("floating_engine"), "新角色按携带名单进入招募候选")
	var blockers := Portraits.release_blockers()
	for def in Squads.candidates():
		var key: String = def.key
		ok(Portraits.ENTRIES.has(key) and key in FX.PLAYER_KEYS, key + " 有稳定立绘路径、独立演出注册")
		if not Portraits.RELEASE_APPROVALS.has(key):
			var expected := key + " · 缺少立绘分发许可"
			ok(Array(blockers).any(func(reason): return reason.begins_with(expected)), key + " 未授权时，禁止将文字回退当发行通过")
		if Portraits.ELITE_ZERO_AVATARS.has(key):
			ok(def.avatar == Portraits.ELITE_ZERO_AVATARS[key][0], key + " 使用单独的精英零头像资源")
			if not Portraits.AVATAR_APPROVALS.has(key):
				var expected := key + " · 缺少精英零头像分发许可"
				ok(Array(blockers).any(func(reason): return reason.begins_with(expected)), key + " 精英零头像须单独通过发行检查")

func _run() -> void:
	_cd_patterns()
	_white_stats()
	_white_command_and_share()
	_wayfarer()
	_wayfarer_boss()
	_roster_and_assets()
	print("RoundSixTest: %d passed, %d failed" % [passed, failed])
	quit(int(failed > 0))
