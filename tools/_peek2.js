const fs = require('fs');
function show(file, needle, before, after) {
  const b = fs.readFileSync(file, 'utf8').replace(/\r\n/g, '\n');
  const i = b.indexOf(needle);
  console.log('=== ' + file + ' @ ' + needle + ' ===');
  console.log(JSON.stringify(b.slice(Math.max(0, i - before), i + after)));
}
show('godot/Scripts/BattleScreen.gd', 'ab.get("command", false)', 260, 420);
show('godot/Scripts/BattleScreen.gd', 'elif type == "snakekMode"', 40, 300);
show('godot/Scripts/BattleScreen.gd', 'if type == "chainPick" or type == "shieldPick"', 40, 260);
show('godot/Scripts/CodexScreen.gd', 'ab.get("command", false)', 240, 400);
