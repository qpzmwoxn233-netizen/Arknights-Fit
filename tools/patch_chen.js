// 把「陈」「镜匠」做进引擎：一次性补丁，跑完即删
const fs = require('fs');
const path = require('path');
const ROOT = path.resolve(__dirname, '..');
const GAME = path.join(ROOT, 'godot', 'Scripts', 'Game.gd');
const BATTLE = path.join(ROOT, 'godot', 'Scripts', 'BattleScreen.gd');
const CODEX = path.join(ROOT, 'godot', 'Scripts', 'CodexScreen.gd');

let src = fs.readFileSync(GAME, 'utf8');
let done = 0;

function sub(oldText, newText, note) {
  if (!src.includes(oldText)) {
    console.error('MISS: ' + note);
    console.error(oldText.slice(0, 120));
    process.exit(1);
  }
  src = src.replace(oldText, newText);
  done += 1;
}

// ---------- 1. 陈① 攻击力 -1 ----------
sub(
`	if k == "yanyou" and has.get("a2", false):
		rng += 2`,
`	if k == "yanyou" and has.get("a2", false):
		rng += 2
	if k == "chen" and has.get("a1", false):
		atk -= 1`,
'chen a1 atk -1');

// ---------- 2. 陈① 攻击额外一次 ----------
sub(
`	if c["key"] == "kroos":
		if active(c, "a4"):
			n += 1
		if active(c, "a5"):
			n += 1
	return n`,
`	if c["key"] == "kroos":
		if active(c, "a4"):
			n += 1
		if active(c, "a5"):
			n += 1
	# 陈①天赐之刃：本角色的攻击会额外造成一次伤害
	if c["key"] == "chen" and active(c, "a1"):
		n += 1
	return n`,
'chen a1 extra hit');

// ---------- 3. 镜匠⑤ 所有花色 ----------
sub(
`func char_suits(c: Dictionary) -> Array:
	var suits: Array = [c["def"]["suit"]]
	if c.get("equip", null) != null and c["equip"]["key"] == "r4":
		suits.append("C")
	return suits`,
`func char_suits(c: Dictionary) -> Array:
	var suits: Array = [c["def"]["suit"]]
	# 镜匠⑤「多面镜」：所有花色都是本角色的所属花色
	if String(c["key"]) == "kaleido" and active(c, "a5"):
		suits = ["S", "H", "C", "D"]
	if c.get("equip", null) != null and c["equip"]["key"] == "r4" and not suits.has("C"):
		suits.append("C")
	return suits`,
'kaleido a5 suits');

// ---------- 4. 陈④：下个回合开始前的 ♦ 牌 ----------
sub(
`	phase = "draw"
	for c in chars:
		if c["on_field"]:
			c["shield"] = 0`,
`	phase = "draw"
	# 陈④持刀格斗术：到我方下个回合开始前，若防护层数 < 4，随机获得一张 ♦ 调度牌
	for c in chars:
		if c["on_field"] and c["key"] == "chen" and int(c["flags"].get("chenA4", -1)) >= 0:
			var a4round := int(c["flags"]["chenA4"])
			c["flags"]["chenA4"] = -1
			if a4round < round and int(c["shield"]) < 4:
				var dcard = draw_card()
				if dcard != null:
					dcard["suit"] = "D"
					hand.append(dcard)
					log_line("【持刀格斗术】" + c["def"]["name"] + " 防护不足 4 层，获得 " + card_text(dcard) + "。", "good")
	for c in chars:
		if c["on_field"]:
			c["shield"] = 0`,
'chen a4 round check');

// ---------- 5. 镜匠①：调度后必须执行两个不同行动 ----------
sub(
`	pending = {"type": "action", "char": c}
	emit_changed()

func end_dispatch_char`,
`	# 镜匠①内心投影：一次调度内必须连续执行两个不同的行动
	if c["key"] == "kaleido" and active(c, "a1"):
		log_line("【内心投影】" + c["def"]["name"] + " 本次调度必须连续执行两个不同的行动。", "good")
		start_multi(c, 2, ["attack", "move", "occupy"], "内心投影", true)
		return
	pending = {"type": "action", "char": c}
	emit_changed()

func end_dispatch_char`,
'kaleido a1 dispatch');

// ---------- 6. start_multi 支持 distinct ----------
sub(
`func start_multi(c: Dictionary, times: int, allow: Array, tag: String) -> void:
	c["flags"]["multi"] = {"left": times, "allow": allow, "tag": tag}
	_multi_open(c)`,
`func start_multi(c: Dictionary, times: int, allow: Array, tag: String, distinct: bool = false) -> void:
	c["flags"]["multi"] = {"left": times, "allow": allow, "tag": tag, "distinct": distinct, "used": []}
	_multi_open(c)`,
'start_multi signature');

// ---------- 7. _multi_allows 处理 distinct ----------
sub(
`func _multi_allows(c: Dictionary, kind: String) -> bool:
	if kind == "skip":
		return true
	var m = c["flags"].get("multi", null)
	if m == null:
		return true
	return m["allow"].has(kind)`,
`func _multi_allows(c: Dictionary, kind: String) -> bool:
	if kind == "skip":
		return true
	var m = c["flags"].get("multi", null)
	if m == null:
		return true
	if not m["allow"].has(kind):
		return false
	# 「必须连续执行两个不同的行动」：已经用过的行动不能再选
	if bool(m.get("distinct", false)) and m["used"].has(kind):
		return false
	return true`,
'_multi_allows distinct');

// ---------- 8. do_action 记录已用行动 ----------
sub(
`	if not _multi_allows(c, kind):
		return
	if kind == "attack":`,
`	if not _multi_allows(c, kind):
		return
	var mrec = c["flags"].get("multi", null)
	if mrec != null and kind != "skip":
		mrec["used"].append(kind)
	if kind == "attack":`,
'do_action record multi used');

// ---------- 9. after_action：陈⑤ 拦截 + 镜匠① 结束扣血 ----------
sub(
`func after_action(c: Dictionary) -> void:
	# 攻击触发的「操控」后续效果（格雷伊① / 蛇屠箱① / 芙蓉③）`,
`func after_action(c: Dictionary) -> void:
	# 陈⑤赤霄·绝影：执行完一个战术后，操控攻击一次
	if c["flags"].get("chenA5", null) != null and not bool(c["flags"].get("chenA5atk", false)):
		_chen_a5_after_tactic(c)
		return
	# 攻击触发的「操控」后续效果（格雷伊① / 蛇屠箱① / 芙蓉③）`,
'after_action chen a5 guard');

sub(
`		c["flags"].erase("multi")
		log_line("【" + String(m["tag"]) + "】行动结束。", "dim")`,
`		c["flags"].erase("multi")
		log_line("【" + String(m["tag"]) + "】行动结束。", "dim")
		# 镜匠①：两个不同的行动做完后失去 1 点 HP
		if String(m["tag"]) == "内心投影":
			lose_hp(c, 1)
			if game_over:
				return`,
'after_action kaleido a1 hp');

// ---------- 10. run_tactic：陈②③④ / 镜匠③ ----------
sub(
`	if k == "snakek:a4":
		draw(4)
		give_shield(c, 8, c)
		log_line("【全垒打】抽 4 张调度牌，" + c["def"]["name"] + " 获得 8 层防护。", "good")
		after_action(c)
		return
	after_action(c)`,
`	if k == "snakek:a4":
		draw(4)
		give_shield(c, 8, c)
		log_line("【全垒打】抽 4 张调度牌，" + c["def"]["name"] + " 获得 8 层防护。", "good")
		after_action(c)
		return
	if k == "chen:a2":
		c["str"] = int(c["str"]) + 3
		c["str_round"] = round
		log_line("【赤霄·拔刀】" + c["def"]["name"] + " 本轮获得 3 层力量。", "good")
		after_action(c)
		return
	if k == "chen:a3":
		var kicks: Array = []
		for e in enemies:
			if distance(c["pos"], e["pos"]) <= 1:
				kicks.append(e)
		if kicks.is_empty():
			log_line("【鞘击】距离 1 以内没有敌人，直接进入移行。", "dim")
			var d0 := move_targets(c, 1)
			if d0.is_empty():
				after_action(c)
				return
			pending = {"type": "moveTarget", "char": c, "targets": d0, "free": true, "after": "chen_a3"}
			emit_changed()
			return
		pending = {"type": "chenKick", "char": c, "targets": kicks}
		emit_changed()
		return
	if k == "chen:a4":
		give_shield(c, 4, c)
		c["flags"]["chenA4"] = round
		log_line("【持刀格斗术】" + c["def"]["name"] + " 获得 4 层防护；下个回合开始前若防护 < 4，随机获得一张 ♦ 调度牌。", "good")
		after_action(c)
		return
	if k == "kaleido:a3":
		_kaleido_a3(c)
		return
	after_action(c)`,
'run_tactic new branches');

// ---------- 11. use_command：陈⑤ ----------
sub(
`	if key == "rope" and k == "a5":
		c["flags"]["cmd_a5"] = round`,
`	if key == "chen" and k == "a5":
		var left: Array = []
		for a in c["def"]["abilities"]:
			if String(a["key"]) == "a5" or not a.get("tactic", false):
				continue
			if active(c, String(a["key"])) and not tactic_used(c, a):
				left.append(String(a["key"]))
		c["flags"]["cmd_a5"] = round
		c["flags"]["chenA5"] = {"left": left}
		ability_activated.emit(c, ab)
		log_line("【赤霄·绝影】按任意顺序执行已激活的其他战术（剩余 " + str(left.size()) + " 个）。", "tactic")
		_chen_a5_open(c)
		return true
	if key == "rope" and k == "a5":
		c["flags"]["cmd_a5"] = round`,
'use_command chen a5');

// ---------- 12. 攻击目标：陈⑤ 攻击段 ----------
sub(
`	if tag == "melan_a5":
		_melan_a5_step(ch)
		return
	after_action(ch)`,
`	if tag == "melan_a5":
		_melan_a5_step(ch)
		return
	if tag == "chen_a5":
		_chen_a5_after_attack(ch)
		return
	after_action(ch)`,
'choose_attack_target chen a5');

// ---------- 13. 移行落点：陈③ ----------
sub(
`	if tag == "melan_a5":
		var seq: Dictionary = ch["flags"]["melanA5"]
		seq["stage"] = "attack"
		_melan_a5_open(ch)
		return`,
`	if tag == "melan_a5":
		var seq: Dictionary = ch["flags"]["melanA5"]
		seq["stage"] = "attack"
		_melan_a5_open(ch)
		return
	if tag == "chen_a3":
		after_action(ch)
		return`,
'choose_move_target chen a3');

// ---------- 14. cancel：新 pending 类型 ----------
sub(
`	if pending.get("multi", false):
		var cm: Dictionary = pending["char"]
		cm["flags"].erase("multi")
		pending = null
		end_dispatch_char()
		return`,
`	if pending.get("multi", false):
		var cm: Dictionary = pending["char"]
		cm["flags"].erase("multi")
		pending = null
		end_dispatch_char()
		return
	var ptc := String(pending.get("type", ""))
	if ptc == "chenKick":
		var ck: Dictionary = pending["char"]
		pending = null
		log_line("【鞘击】放弃击退。", "dim")
		after_action(ck)
		return
	if ptc == "chenA5":
		var ca: Dictionary = pending["char"]
		pending = null
		ca["flags"].erase("chenA5")
		log_line("【赤霄·绝影】结束。", "dim")
		emit_changed()
		return
	if ptc == "chenA5Attack":
		skip_chen_a5_attack()
		return`,
'cancel new pendings');

// ---------- 15. damage_char：镜匠② 受到伤害后获得防护 ----------
sub(
`	if dmg > 0:
		core_hp -= dmg
		log_line(c["def"]["name"] + " 受到 " + str(dmg) + " 点伤害，核心 HP " + str(maxi(0, core_hp)) + "/20。", "dmg")`,
`	if dmg > 0:
		core_hp -= dmg
		log_line(c["def"]["name"] + " 受到 " + str(dmg) + " 点伤害，核心 HP " + str(maxi(0, core_hp)) + "/20。", "dmg")
		# 镜匠②思维漫射：受到伤害后获得 4 层防护
		if String(c["key"]) == "kaleido" and active(c, "a2"):
			give_shield(c, 4, c)
			log_line("【思维漫射】" + c["def"]["name"] + " 获得 4 层防护。", "good")`,
'damage_char kaleido shield');

// ---------- 16. 追加新函数（放在 damage_char 之前） ----------
sub(
`func damage_char(c: Dictionary, amount: int, src = null) -> void:`,
`## 「失去 HP」：不吃防护、不吃缓冲、不是「受到伤害」
func lose_hp(c: Dictionary, n: int) -> void:
	if c == null or n <= 0:
		return
	core_hp -= n
	log_line("【失去 HP】" + c["def"]["name"] + " 失去 " + str(n) + " 点 HP，核心 HP " + str(maxi(0, core_hp)) + "/20。", "bad")
	if core_hp <= 0:
		core_hp = 0
		game_over = true
		phase = "over"
		log_line("✖ 核心 HP 归零，关卡失败。", "lose")
		emit_changed()
		return
	if String(c["key"]) == "kaleido":
		# ④无公差切割：失去 HP（非受到伤害）后，距离 3 以内随机一名敌人失去 3 点 HP
		if active(c, "a4"):
			_kaleido_cut(c)
		# ②思维漫射：失去 HP 后获得 4 层防护
		if active(c, "a2"):
			give_shield(c, 4, c)
			log_line("【思维漫射】" + c["def"]["name"] + " 获得 4 层防护。", "good")
	emit_changed()

## 镜匠④：距离 3 以内的随机一名敌人失去 3 点 HP
func _kaleido_cut(c: Dictionary) -> void:
	var cands: Array = []
	for e in enemies:
		if distance(c["pos"], e["pos"]) <= 3:
			cands.append(e)
	if cands.is_empty():
		return
	var e2: Dictionary = cands[randi() % cands.size()]
	true_damage_enemy(e2, 3)
	log_line("【无公差切割】" + e2["def"]["name"] + " 失去 3 点 HP。", "attack")

## 镜匠③：失去 1 点 HP，然后对前后共三格依次占领一次
func _kaleido_a3(c: Dictionary) -> void:
	lose_hp(c, 1)
	if game_over:
		return
	var n := 0
	var py := int(c["pos"]["y"])
	var px := int(c["pos"]["x"])
	for dx in [-1, 0, 1]:
		var r = room(py, px + dx)
		if r == null:
			continue
		for t in r.get("tasks", []):
			if int(t["progress"]) < int(t["need"]):
				_advance_task(c, t)
				n += 1
				break
	log_line("【半璀璨加工】依次占领前后三格，推进 " + str(n) + " 个任务。", "tactic")
	after_action(c)

## 推进一个任务（occupy_task 与镜匠③共用）
func _advance_task(c: Dictionary, t: Dictionary) -> void:
	t["progress"] = int(t["progress"]) + 1
	log_line("【占领】" + c["def"]["name"] + " 推进「" + t["name"] + "」 " + str(int(t["progress"])) + "/" + str(int(t["need"])) + "。", "occupy")
	if int(t["progress"]) >= int(t["need"]):
		log_line("「" + t["name"] + "」完成！", "good")
		t["done"] = true
		if t.get("infinite", false):
			t["progress"] = 0
			t["done"] = false
		give_task_reward(t.get("reward", null))
	emit_changed()

## 陈③鞘击：选中敌人后击退 1 格，然后操控移动 0~1 格
func choose_chen_kick(uid_: int) -> void:
	if pending == null or String(pending.get("type", "")) != "chenKick":
		return
	var c: Dictionary = pending["char"]
	var e = null
	for x in pending["targets"]:
		if int(x["uid"]) == uid_:
			e = x
			break
	pending = null
	if e != null:
		var ey := int(e["pos"]["y"])
		var ex := int(e["pos"]["x"])
		var dirx := 1
		if ex < int(c["pos"]["x"]):
			dirx = -1
		elif ex == int(c["pos"]["x"]):
			dirx = int(c.get("facing", 1))
		var nx := ex + dirx
		var blocked := false
		for other in enemies:
			if other != e and int(other["pos"]["y"]) == ey and int(other["pos"]["x"]) == nx:
				blocked = true
		if room(ey, nx) != null and not blocked:
			e["pos"] = {"y": ey, "x": nx}
			log_line("【鞘击】" + e["def"]["name"] + " 被击退至 " + pos_name(e["pos"]) + "。", "tactic")
		else:
			log_line("【鞘击】" + e["def"]["name"] + " 身后没有空格，未被击退。", "dim")
	var dests := move_targets(c, 1)
	if dests.is_empty():
		after_action(c)
		return
	pending = {"type": "moveTarget", "char": c, "targets": dests, "free": true, "after": "chen_a3"}
	emit_changed()

## 陈⑤赤霄·绝影：打开「选择一个战术执行」
func _chen_a5_open(c: Dictionary) -> void:
	var st = c["flags"].get("chenA5", null)
	if st == null:
		after_action(c)
		return
	var left: Array = st["left"]
	if left.is_empty():
		c["flags"].erase("chenA5")
		log_line("【赤霄·绝影】战术已全部执行完毕。", "tactic")
		after_action(c)
		return
	pending = {"type": "chenA5", "char": c, "left": left}
	emit_changed()

func choose_chen_a5_run(ab_key: String) -> void:
	if pending == null or String(pending.get("type", "")) != "chenA5":
		return
	var c: Dictionary = pending["char"]
	var st = c["flags"].get("chenA5", null)
	if st == null:
		return
	var left: Array = st["left"]
	if not left.has(ab_key):
		return
	left.erase(ab_key)
	var ab = null
	for a in c["def"]["abilities"]:
		if String(a["key"]) == ab_key:
			ab = a
			break
	if ab == null:
		return
	pending = null
	mark_tactic(c, ab)
	run_tactic(c, ab)

## 一个战术后：操控攻击一次
func _chen_a5_after_tactic(c: Dictionary) -> void:
	c["flags"]["chenA5atk"] = true
	var targets: Array = []
	for e in enemies:
		if can_attack(c, e):
			targets.append(e)
	if targets.is_empty():
		c["flags"]["chenA5atk"] = false
		_chen_a5_open(c)
		return
	log_line("【赤霄·绝影】操控攻击一次（点击敌人，或结束）。", "tactic")
	pending = {"type": "chenA5Attack", "char": c, "targets": targets}
	emit_changed()

func choose_chen_a5_attack(uid_: int) -> void:
	if pending == null or String(pending.get("type", "")) != "chenA5Attack":
		return
	var c: Dictionary = pending["char"]
	var e = null
	for x in pending["targets"]:
		if int(x["uid"]) == uid_:
			e = x
			break
	pending = null
	c["flags"]["chenA5atk"] = false
	if e != null:
		perform_attack(c, e)
	_chen_a5_open(c)

func skip_chen_a5_attack() -> void:
	if pending == null or String(pending.get("type", "")) != "chenA5Attack":
		return
	var c: Dictionary = pending["char"]
	pending = null
	c["flags"]["chenA5atk"] = false
	log_line("【赤霄·绝影】不攻击，继续。", "dim")
	_chen_a5_open(c)

func end_chen_a5() -> void:
	if pending == null or String(pending.get("type", "")) != "chenA5":
		return
	var c: Dictionary = pending["char"]
	pending = null
	c["flags"].erase("chenA5")
	log_line("【赤霄·绝影】结束。", "dim")
	emit_changed()

func damage_char(c: Dictionary, amount: int, src = null) -> void:`,
'lose_hp + chen/kaleido helpers');

// ---------- 17. occupy_task 复用 _advance_task ----------
sub(
`	if t == null or int(t["progress"]) >= int(t["need"]):
		return
	t["progress"] = int(t["progress"]) + 1
	log_line("【占领】" + c["def"]["name"] + " 推进「" + t["name"] + "」 " + str(int(t["progress"])) + "/" + str(int(t["need"])) + "。", "occupy")
	if int(t["progress"]) >= int(t["need"]):
		log_line("「" + t["name"] + "」完成！", "good")
		t["done"] = true
		if t.get("infinite", false):
			t["progress"] = 0
			t["done"] = false
		give_task_reward(t.get("reward", null))
	emit_changed()`,
`	if t == null or int(t["progress"]) >= int(t["need"]):
		return
	_advance_task(c, t)`,
'occupy_task reuse helper');

fs.writeFileSync(GAME, src, 'utf8');
console.log('Game.gd patched: ' + done + ' hunks');

// ============================ UI ============================
let b = fs.readFileSync(BATTLE, 'utf8');
let ui = 0;
function subb(oldText, newText, note) {
  if (!b.includes(oldText)) {
    console.error('MISS(UI): ' + note);
    process.exit(1);
  }
  b = b.replace(oldText, newText);
  ui += 1;
}

// 敌人点击：chenKick / chenA5Attack
subb(
`			if pt == "chainPick":
				game.choose_chain_enemy(int(e["uid"]))
				return`,
`			if pt == "chainPick":
				game.choose_chain_enemy(int(e["uid"]))
				return
			if pt == "chenKick":
				game.choose_chen_kick(int(e["uid"]))
				return
			if pt == "chenA5Attack":
				game.choose_chen_a5_attack(int(e["uid"]))
				return`,
'ui enemy click');

// 行动条：chenKick / chenA5 / chenA5Attack
subb(
`	elif type == "snakekMode":`,
`	elif type == "chenKick":
		action_bar.add_child(_hint_text("鞘击：点击距离 1 以内的敌人，将其击退 1 格"))
	elif type == "chenA5":
		action_bar.add_child(_hint_text("赤霄·绝影：按任意顺序执行已激活的战术"))
		for abk in p.get("left", []):
			var nm := ""
			for a in c["def"]["abilities"]:
				if String(a["key"]) == String(abk):
					nm = String(a["name"])
					break
			var tb := App.button(nm, 15, true)
			var keyk: String = String(abk)
			tb.pressed.connect(func(): game.choose_chen_a5_run(keyk))
			action_bar.add_child(tb)
		var eb := App.button("结束", 15)
		eb.pressed.connect(func(): game.end_chen_a5())
		action_bar.add_child(eb)
	elif type == "chenA5Attack":
		action_bar.add_child(_hint_text("赤霄·绝影：点击敌人攻击一名，或结束"))
		var eb2 := App.button("结束", 15)
		eb2.pressed.connect(func(): game.skip_chen_a5_attack())
		action_bar.add_child(eb2)
	elif type == "snakekMode":`,
'ui action bar');

// 取消按钮：chenA5 / chenA5Attack 自带结束按钮，不重复放「取消」
subb(
`	if type == "chainPick" or type == "shieldPick":
		pass`,
`	if type == "chainPick" or type == "shieldPick" or type == "chenA5" or type == "chenA5Attack" or type == "chenKick":
		pass`,
'ui cancel skip');

// 标签：专属
subb(
`			elif ab.get("command", false):
				tag = "统领"`,
`			elif ab.get("command", false):
				tag = "统领"
				if ab.get("exclusive", false):
					tag = "统领·专属"`,
'ui tag 统领专属');
subb(
`			elif ab.get("passive", false):
				tag = "被动"`,
`			elif ab.get("passive", false):
				tag = "被动"
				if ab.get("exclusive", false):
					tag = "专属"`,
'ui tag 专属');

fs.writeFileSync(BATTLE, b, 'utf8');
console.log('BattleScreen.gd patched: ' + ui + ' hunks');

let cd = fs.readFileSync(CODEX, 'utf8');
let ci = 0;
function subc(oldText, newText, note) {
  if (!cd.includes(oldText)) {
    console.error('MISS(CODEX): ' + note);
    process.exit(1);
  }
  cd = cd.replace(oldText, newText);
  ci += 1;
}
subc(
`	elif ab.get("command", false):
			tag = "统领"`,
`	elif ab.get("command", false):
			tag = "统领"
			if ab.get("exclusive", false):
				tag = "统领·专属"`,
'codex tag 统领专属');
subc(
`	elif ab.get("passive", false):
			tag = "被动"`,
`	elif ab.get("passive", false):
			tag = "被动"
			if ab.get("exclusive", false):
				tag = "专属"`,
'codex tag 专属');
fs.writeFileSync(CODEX, cd, 'utf8');
console.log('CodexScreen.gd patched: ' + ci + ' hunks');
