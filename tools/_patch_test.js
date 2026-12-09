const fs = require('fs');
const p = 'Tests/EngineTest.gd';
let s = fs.readFileSync(p, 'utf8');
const old = `	f5["dispatched"] = 2`;
if (!s.includes(old)) { console.log('MISS dispatched'); process.exit(1); }
s = s.replace(old, `	f5["dispatched"] = 6`);
fs.writeFileSync(p, s);
console.log('ok');
