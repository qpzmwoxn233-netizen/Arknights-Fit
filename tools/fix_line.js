const fs = require('fs');
const p = 'godot/Scripts/BattleScreen.gd';
let s = fs.readFileSync(p, 'utf8');
const bad = 'game.finish_recruit(String(game.setup_choices[0][" key]))';
const good = 'game.finish_recruit(String(game.setup_choices[0].key))';
if (!s.includes(bad)) { console.error('MISS bad'); process.exit(1); }
s = s.replace(bad, good);
fs.writeFileSync(p, s, 'utf8');
console.log('fixed');
