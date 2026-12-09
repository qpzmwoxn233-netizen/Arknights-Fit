const fs = require('fs');
const p = 'godot/Tests/EngineTest.gd';
let s = fs.readFileSync(p, 'utf8').replace(/\r\n/g, '\n');

const hook = `	_test_chen()
	_test_kaleido()`;
if (!s.includes(hook)) { console.error('MISS hook'); process.exit(1); }
s = s.replace(hook, hook + `
	_test_new_flows()`);

const tests = `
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
`;
s = s.trimEnd() + '\n' + tests;
fs.writeFileSync(p, s.replace(/\n/g, '\r\n'), 'utf8');
console.log('flow tests appended');
