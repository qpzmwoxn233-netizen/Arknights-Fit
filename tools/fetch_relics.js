// 从 roguelike_topic_table.json 里反查每件藏品的 iconId，再从 torappu.prts.wiki 下载原图
const fs = require('fs');
const path = require('path');
const vm = require('vm');
const https = require('https');

const ROOT = 'D:\\游戏\\Arknights：无际纷争拟合';
const ROGUE = path.join(process.env.TEMP, 'rogue.json');
const OUT_G = path.join(ROOT, 'godot', 'Assets', 'Relics');
const OUT_W = path.join(ROOT, 'assets', 'relics');

const raw = JSON.parse(fs.readFileSync(ROGUE, 'utf8'));
const map = new Map();
(function walk(node) {
  if (!node || typeof node !== 'object') return;
  if (Array.isArray(node)) { node.forEach(walk); return; }
  if (typeof node.name === 'string' && typeof node.iconId === 'string' && node.iconId) {
    if (!map.has(node.name)) map.set(node.name, node.iconId);
  }
  Object.values(node).forEach(walk);
})(raw);
console.log('relic name entries:', map.size);

// 读 data.js 里的 20 件藏品
const sandbox = { window: {}, console };
vm.createContext(sandbox);
vm.runInContext(fs.readFileSync(path.join(ROOT, 'js', 'data.js'), 'utf8'), sandbox);
const relics = sandbox.window.DATA.RELICS;

const norm = (s) => String(s).replace(/[\s:：·・"“”'']/g, '');
const byNorm = new Map();
for (const [k, v] of map) byNorm.set(norm(k), v);

const result = [];
for (const r of relics) {
  const n = norm(r.name);
  let iconId = map.get(r.name) || byNorm.get(n);
  if (!iconId) {
    for (const [k, v] of byNorm) {
      if (k.includes(n) || n.includes(k)) { iconId = v; break; }
    }
  }
  result.push({ no: r.no, name: r.name, iconId: iconId || null });
}
console.log(result.map((x) => `◆${x.no} ${x.name} -> ${x.iconId}`).join('\n'));
fs.writeFileSync(path.join(ROOT, 'tools', 'relic_map.json'), JSON.stringify(result, null, 2), 'utf8');
