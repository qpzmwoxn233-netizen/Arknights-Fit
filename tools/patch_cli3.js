const fs = require('fs');
const p = 'godot/Scripts/BattleScreen.gd';
let s = fs.readFileSync(p, 'utf8').replace(/\r\n/g, '\n');
const old = `	if args.get("chen", false) or args.get("kaleido", false) or args.get("chenkick", false):
		while game.phase == "setup" and not game.setup_choices.is_empty():
			game.finish_recruit(String(game.setup_choices[0].key))
		_refresh()
`;
if (!s.includes(old)) { console.error('MISS'); process.exit(1); }
const neu = `	if args.get("chen", false) or args.get("kaleido", false) or args.get("chenkick", false):
		if game.phase == "setup" and game.setup_choices.size() >= 2:
			var picks: Array = []
			for ch in game.setup_choices.slice(0, 2):
				picks.append(String(ch["key"]))
			game.begin_setup(picks)
		_refresh()
`;
s = s.replace(old, neu);
fs.writeFileSync(p, s.replace(/\n/g, '\r\n'), 'utf8');
console.log('ok');
