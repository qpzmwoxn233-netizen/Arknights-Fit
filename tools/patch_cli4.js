const fs = require('fs');
const p = 'godot/Scripts/BattleScreen.gd';
let s = fs.readFileSync(p, 'utf8').replace(/\r\n/g, '\n');
const anchor = `	if args.get("chenkick", false):`;
if (!s.includes(anchor)) { console.error('MISS'); process.exit(1); }
const add = `	if args.get("chena5", false):
		var c5: Dictionary = game.char_by_key.get("chen", {})
		if not c5.is_empty():
			c5["on_field"] = true
			if c5.get("pos", null) == null:
				c5["pos"] = {"y": 1, "x": 1}
			c5["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 3}, {"r": 3}]}))
			c5["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 1}, {"r": 2}, {"r": 5}]}))
			c5["upgrade"].append_array(game.craft_cards({"tokens": [{"r": 3}, {"r": 4}]}))
			c5["upgrade"].append_array(game.craft_cards({"allOf": [
				{"tokens": [{"r": 1}, {"r": 2}, {"r": 3}, {"r": 4}, {"r": 5}, {"r": 6}]},
				{"count": 6, "color": "red"},
			]}))
			game.refresh_char(c5)
			game.phase = "play"
			selected = {"type": "char", "ref": c5}
			game.use_command(c5, c5["def"]["abilities"][4])
			_refresh()
`;
s = s.replace(anchor, add + anchor);
// 让 --chena5 也自动完成选人
s = s.replace('if args.get("chen", false) or args.get("kaleido", false) or args.get("chenkick", false):',
              'if args.get("chen", false) or args.get("kaleido", false) or args.get("chenkick", false) or args.get("chena5", false):');
fs.writeFileSync(p, s.replace(/\n/g, '\r\n'), 'utf8');
console.log('ok');
