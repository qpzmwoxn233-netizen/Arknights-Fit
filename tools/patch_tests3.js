const fs = require('fs');
const p = 'godot/Tests/EngineTest.gd';
let s = fs.readFileSync(p, 'utf8');
const oldT = '	var e2 = g.spawn_enemy("slug", {"y": 1, "x": 2})\r\n	var ehp: int = int(e2["hp"])';
const newT = '	g.enemies.clear()\r\n	var e2 = g.spawn_enemy("slug", {"y": 1, "x": 2})\r\n	var ehp: int = int(e2["hp"])';
if (!s.includes(oldT)) { console.error('MISS'); process.exit(1); }
fs.writeFileSync(p, s.replace(oldT, newT), 'utf8');
console.log('ok');
