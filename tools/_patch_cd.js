const fs = require('fs');
const p = 'js/data.js';
let s = fs.readFileSync(p, 'utf8');
function rep(a, b) {
  if (!s.includes(a)) { console.log('MISS: ' + a.slice(0, 60)); return; }
  s = s.replace(a, b);
}
// 克洛丝③ CD: X X+1 X+2 X+4 -> X X+1 X+2 X+3
rep("cd: { tokens: [X(0), X(1), X(2), X(4)] }", "cd: { tokens: [X(0), X(1), X(2), X(3)] }");
fs.writeFileSync(p, s);
console.log('done');
