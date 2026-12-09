const fs = require('fs');
const b = fs.readFileSync('godot/Scripts/BattleScreen.gd', 'utf8');
const i = b.indexOf('chainPick');
console.log(JSON.stringify(b.slice(i - 120, i + 260)));
