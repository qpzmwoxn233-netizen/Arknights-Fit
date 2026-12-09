const fs = require('fs');
const p = 'godot/Tests/EngineTest.gd';
let s = fs.readFileSync(p, 'utf8').replace(/\r\n/g, '\n');

const hook = `	print("== 统领 ==")
	_test_command()`;
if (!s.includes(hook)) { console.error('MISS hook'); process.exit(1); }
s = s.replace(hook, hook + `
	print("== 陈 / 镜匠 ==")
	_test_chen()
	_test_kaleido()`);

const tests = `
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
	c["upgrade"] = g.craft_cards({"tokens": [{"v": "X"}, {"v": "X"}]})
	g.refresh_char(c)
	ok(g.active(c, "a1"), "陈① 已激活")
	ok(g.atk_of(c) == 0, "陈① 攻击力 1 → 0")
	ok(g.hit_count(c) == 2, "陈① 攻击额外造成一次伤害")

	# ②赤霄·拔刀：本轮获得 3 层力量
	c["upgrade"].append_array(g.craft_cards({"tokens": [{"v": "X"}, {"v": "X"}, {"v": "X"}]}))
	g.refresh_char(c)
	ok(g.active(c, "a2"), "陈② 已激活")
	g.run_tactic(c, c["def"]["abilities"][1])
	ok(g.str_of(c) == 3, "陈② 获得 3 层力量")

	# ③鞘击：击退 1 格 → 操控移动 0~1 格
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
	ok(g.hand.size() == hand_before + 4, "陈④ 防护不足 4 层 → 下回合多一张 ♦ 牌")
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

	# ⑤多面镜：所有花色
	c["upgrade"] = g.craft_cards({"tokens": [{"v": "X"}, {"v": "X"}, {"v": "X"}, {"v": "X"}]})
	g.refresh_char(c)
	ok(g.active(c, "a5"), "镜匠⑤ 已激活")
	ok(g.char_suits(c).size() == 4, "镜匠⑤ 四种花色都是所属花色")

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
	ok(int(task0["progress"]) == 1, "镜匠③ 占领了所在格的任务")

	# ④无公差切割：失去 HP 后距离 3 内随机敌人掉 3 点
	c["upgrade"].append_array(g.craft_cards({"tokens": [{"r": 6}, {"r": 6}]}))
	g.refresh_char(c)
	ok(g.active(c, "a4"), "镜匠④ 已激活")
	var e2 = g.spawn_enemy("slug", {"y": 1, "x": 2})
	var ehp: int = int(e2["hp"])
	g.lose_hp(c, 1)
	ok(int(e2["hp"]) == ehp - 3, "镜匠④ 敌人失去 3 点 HP")

	# 角色池：两名新角色都在
	var pool: Array = []
	for x in g.chars:
		pool.append(String(x["key"]))
	ok(pool.has("chen") and pool.has("kaleido"), "新角色进入对局角色池")
`;

s = s.trimEnd() + '\n' + tests;
fs.writeFileSync(p, s.replace(/\n/g, '\r\n'), 'utf8');
console.log('tests appended');
