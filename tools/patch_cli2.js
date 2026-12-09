const fs = require('fs');
const p = 'godot/Scripts/BattleScreen.gd';
let s = fs.readFileSync(p, 'utf8').replace(/\r\n/g, '\n');
const anchor = '	if args.get("chen", false):\n		var chen:';
if (!s.includes(anchor)) { console.error('MISS'); process.exit(1); }
const add = `	if args.get("chen", false) or args.get("kaleido", false) or args.get("chenkick", false):
		while game.phase == "setup" and not game.setup_choices.is_empty():
			game.finish_recruit(String(game.setup_choices[0]))
		_refresh()
`;
s = s.replace(anchor, add + anchor);
fs.writeFileSync(p, s.replace(/\n/g, '\r\n'), 'utf8');
console.log('ok');
