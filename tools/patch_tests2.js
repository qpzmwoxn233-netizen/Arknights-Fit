const fs = require('fs');
const p = 'godot/Tests/EngineTest.gd';
let s = fs.readFileSync(p, 'utf8');

function sub(oldT, newT, note) {
  if (!s.includes(oldT)) { console.error('MISS: ' + note); process.exit(1); }
  s = s.replace(oldT, newT);
}

// 陈①：用固定点数 3 的两张牌，避免随机出 6 触发「泛用升级 +1 攻击力」
sub(
  'c["upgrade"] = g.craft_cards({"tokens": [{"v": "X"}, {"v": "X"}]})\r\n\tg.refresh_char(c)\r\n\tok(g.active(c, "a1"), "陈① 已激活")',
  'c["upgrade"] = g.craft_cards({"tokens": [{"r": 3}, {"r": 3}]})\r\n\tg.refresh_char(c)\r\n\tok(g.active(c, "a1"), "陈① 已激活")',
  'chen a1 fixed ranks');

// 陈③：先清空场上敌人，保证身后没有阻挡
sub(
  '\t# ③鞘击：击退 1 格 → 操控移动 0~1 格\r\n\tvar e = g.spawn_enemy("slug", {"y": 1, "x": 2})',
  '\t# ③鞘击：击退 1 格 → 操控移动 0~1 格\r\n\tg.enemies.clear()\r\n\tvar e = g.spawn_enemy("slug", {"y": 1, "x": 2})',
  'clear enemies before kick');

fs.writeFileSync(p, s, 'utf8');
console.log('test patch ok');
