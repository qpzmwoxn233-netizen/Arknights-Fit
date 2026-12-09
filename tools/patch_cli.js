const fs = require('fs');
const p = 'godot/Scripts/BattleScreen.gd';
let s = fs.readFileSync(p, 'utf8').replace(/\r\n/g, '\n');

const anchor = `	if args.get("multi", false):`;
if (!s.includes(anchor)) { console.error('MISS multi anchor'); process.exit(1); }

const add = `	if args.get("chen", false):
		var chen: Dictionary = game.char_by_key.get("chen", {})
		if not chen.is_empty():
			chen["on_field"] = true
			if chen.get("pos", null) == null:
				chen["pos"] = {"y": 1, "x": 1}
			chen["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 3}, {"r": 3}]}))
			chen["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 1}, {"r": 2}, {"r": 5}]}))
			chen["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 4}]}))
			game.refresh_char(chen)
			selected = {"type": "char", "ref": chen}
			_refresh()
	if args.get("kaleido", false):
		var kal: Dictionary = game.char_by_key.get("kaleido", {})
		if not kal.is_empty():
			kal["on_field"] = true
			if kal.get("pos", null) == null:
				kal["pos"] = {"y": 1, "x": 1}
			kal["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 1}]}))
			kal["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 3}, {"r": 2}]}))
			kal["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 6}, {"r": 6}]}))
			kal["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 2}, {"r": 4}, {"r": 5}, {"r": 6}]}))
			game.refresh_char(kal)
			selected = {"type": "char", "ref": kal}
			_refresh()
	if args.get("chenkick", false):
		var ch2: Dictionary = game.char_by_key.get("chen", {})
		if not ch2.is_empty():
			ch2["on_field"] = true
			ch2["pos"] = {"y": 1, "x": 1}
			ch2["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 1}]}))
			game.refresh_char(ch2)
			game.phase = "dispatch"
			ch2["flags"]["dispatching"] = true
			game.pending = {"type": "action", "char": ch2}
			selected = {"type": "char", "ref": ch2}
			var e0 = game.enemies[0] if not game.enemies.is_empty() else null
			if e0 != null:
				e0["pos"] = {"y": 1, "x": 2}
			game.do_action("tactic")
			game.choose_tactic("a3")
			_refresh()

`;

s = s.replace(anchor, add + anchor);
fs.writeFileSync(p, s.replace(/\n/g, '\r\n'), 'utf8');
console.log('battle cli flags added');
