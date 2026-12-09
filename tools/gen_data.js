// 把 tools/data.js 转成 Godot 可直接加载的数据文件
// 用法: node tools/gen_data.js
const fs = require('fs');
const path = require('path');
const vm = require('vm');

const root = path.resolve(__dirname, '..');
const src = fs.readFileSync(path.join(__dirname, 'data.js'), 'utf8');

const sandbox = { window: {}, console };
sandbox.window.window = sandbox.window;
vm.createContext(sandbox);
vm.runInContext(src, sandbox);

const DATA = sandbox.window.DATA;
if (!DATA) { console.error('DATA not found'); process.exit(1); }

// 头像路径改写
const mapAvatar = (p) => {
  if (!p) return '';
  const m = /assets\/avatars\/(.+)$/.exec(p);
  return m ? `res://Assets/Avatars/${m[1]}` : p;
};
for (const c of DATA.CHARACTERS) c.avatar = mapAvatar(c.avatar);

Object.assign(DATA.ENEMIES, require('./longspring_enemies.js'));
const json = JSON.stringify(DATA, null, 1)
  .replace('"LEVELS": {', '"LEVELS": {\n  "3": Longspring.LEVEL,');

const gd = `class_name GameData
extends RefCounted
## 由 tools/gen_data.js 从 tools/data.js 自动生成，请勿手改。

const Longspring := preload("res://Scripts/Longspring.gd")

const DATA := ${json}
`;

fs.writeFileSync(path.join(root, 'godot', 'Scripts', 'GameData.gd'), gd, 'utf8');
console.log('wrote GameData.gd', gd.length, 'chars', DATA.CHARACTERS.length,
  'relics', DATA.RELICS.length, 'enemies', Object.keys(DATA.ENEMIES).length);
