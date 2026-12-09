const fs = require('fs');
const path = require('path');
const ROOT = path.resolve(__dirname, '..');

function patchFile(rel, subs) {
  const p = path.join(ROOT, rel);
  const raw = fs.readFileSync(p, 'utf8');
  const crlf = raw.includes('\r\n');
  let s = raw.replace(/\r\n/g, '\n');
  let n = 0;
  for (const [oldT, newT, note] of subs) {
    if (!s.includes(oldT)) {
      console.error('MISS ' + rel + ': ' + note);
      process.exit(1);
    }
    s = s.replace(oldT, newT);
    n += 1;
  }
  if (crlf) s = s.replace(/\n/g, '\r\n');
  fs.writeFileSync(p, s, 'utf8');
  console.log(rel + ' patched: ' + n + ' hunks');
}

patchFile('godot/Scripts/BattleScreen.gd', [
  // 敌人点击：鞘击 / 绝影攻击段
  [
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
    'enemy click',
  ],
  // 能力标签：专属
  [
`		elif ab.get("tactic", false):
			tag = "战术"
		var h := HBoxContainer.new()`,
`		elif ab.get("tactic", false):
			tag = "战术"
		if ab.get("exclusive", false):
			tag = "专属" if tag == "" else tag + "·专属"
		var h := HBoxContainer.new()`,
    'tag exclusive',
  ],
  // 行动条：策士/镜匠相关
  [
`	elif type == "snakekMode":
		action_bar.add_child(_hint_text("蛇屠箱②：选择结算方式"))`,
`	elif type == "chenKick":
		action_bar.add_child(_hint_text("鞘击：点击距离 1 以内的敌人，将其击退 1 格"))
	elif type == "chenA5":
		action_bar.add_child(_hint_text("赤霄·绝影：按任意顺序执行已激活的战术"))
		for abk in p.get("left", []):
			var mname := ""
			for a2 in c["def"]["abilities"]:
				if String(a2["key"]) == String(abk):
					mname = String(a2["name"])
					break
			var tb := App.button(mname, 15, true)
			var keyk: String = String(abk)
			tb.pressed.connect(func(): game.choose_chen_a5_run(keyk))
			action_bar.add_child(tb)
		var eb0 := App.button("结束", 15)
		eb0.pressed.connect(func(): game.end_chen_a5())
		action_bar.add_child(eb0)
	elif type == "chenA5Attack":
		action_bar.add_child(_hint_text("赤霄·绝影：点击敌人攻击一名，或结束"))
		var eb1 := App.button("结束", 15)
		eb1.pressed.connect(func(): game.skip_chen_a5_attack())
		action_bar.add_child(eb1)
	elif type == "snakekMode":
		action_bar.add_child(_hint_text("蛇屠箱②：选择结算方式"))`,
    'action bar',
  ],
  // 取消按钮去重
  [
`	if type == "chainPick" or type == "shieldPick":
		pass`,
`	if type == "chainPick" or type == "shieldPick" or type == "chenA5" or type == "chenA5Attack" or type == "chenKick":
		pass`,
    'cancel skip',
  ],
]);

patchFile('godot/Scripts/CodexScreen.gd', [
  [
`		elif ab.get("tactic", false):
			tag = "战术"
		if tag != "":`,
`		elif ab.get("tactic", false):
			tag = "战术"
		if ab.get("exclusive", false):
			tag = "专属" if tag == "" else tag + "·专属"
		if tag != "":`,
    'codex tag',
  ],
]);
