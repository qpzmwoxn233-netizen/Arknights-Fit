// PRTS 默认编号顺序 257–287。这里的数值采用本作的房间、行动与实体升级牌规则。
const rows = [
  ['R1', '畸变体傀儡', 4, 1, 'split', {child:'R14', count:2}],
  ['R2', '变异沙地兽', 3, 1, 'split', {child:'R14', count:2}],
  ['R3', '变异沙地兽α', 4, 1, 'split', {child:'R15', count:2}],
  ['R4', '变异岩蛛', 4, 1, 'split', {child:'R14', count:3}],
  ['R5', '变异岩蛛α', 5, 1, 'split', {child:'R15', count:3}],
  ['R6', '变异巨岩蛛', 6, 1, 'brood', {child:'R14', count:4}],
  ['R7', '变异巨岩蛛α', 7, 1, 'brood', {child:'R15', count:4}],
  ['R8', '源石畸变体', 7, 2, 'brute'],
  ['R9', '源石畸变体α', 8, 2, 'brute'],
  ['R10', '“红标”根除者', 4, 2, 'sniper'],
  ['R11', '“红标”精英根除者', 6, 2, 'sniper'],
  ['R12', '“红标”渗透者', 5, 1, 'decoy', {image:'R16'}],
  ['R13', '“红标”精英渗透者', 6, 2, 'decoy', {image:'R17'}],
  ['R14', '畸变赘生物', 1, 1, 'mite'],
  ['R15', '畸变恶性瘤', 2, 1, 'mite'],
  ['R16', '全息幻影', 2, 1, 'image'],
  ['R17', '全息幻影MK2', 3, 1, 'image'],
  ['PG3', '战术猎犬', 3, 1, 'hound'],
  ['PG4', '战术猎犬pro', 4, 2, 'hound'],
  ['PD1', '战术弩手', 4, 1, 'bow', {first:'PS1'}],
  ['PD2', '战术弩手组长', 5, 2, 'bow', {first:'PS2'}],
  ['PD3', '战术防御者', 6, 1, 'guard', {half:'PS3'}],
  ['PD4', '战术防御者组长', 7, 1, 'guard', {half:'PS4'}],
  ['PG5', '反装甲步兵', 5, 2, 'grenadier'],
  ['PG6', '反装甲步兵组长', 6, 2, 'grenadier'],
  ['PD5', '战争幽灵', 8, 2, 'ghost', {first:'PS1', half:'PS3'}],
  ['PD6', '传奇战争幽灵', 25, 2, 'ghost', {first:'PS2', half:'PS4'}],
  ['PS1', '破片', 3, 0, 'frag'],
  ['PS2', '破片U型', 4, 0, 'frag'],
  ['PS3', '铁砧', 3, 0, 'anvil'],
  ['PS4', '铁砧B型', 4, 0, 'anvil'],
];
const names = Object.fromEntries(rows.map(([key, name]) => [key, name]));
function rule(key, role, spec) {
  switch (role) {
    case 'brood':
    case 'split':
      return (role === 'brood' ? '每次偶数次行动前在本格分裂一个。' : '') +
        `死亡在本格分裂 ${spec.count} 个${names[spec.child]}，每区至多 6 个分裂物，下轮起行动。`;
    case 'brute': return '每轮前进一格，攻击距离 1 内的一名干员。';
    case 'sniper': return '距其超过一格无法普攻锁定。每轮优先射击距离 3 内首层沙道上的干员，无目标则移近一格，仅能近攻。';
    case 'decoy': return `首次实际受伤且存活时在本格制造${names[spec.image]}。幻影存在时只能在距离 1 内普攻本体，击破幻影即解除。`;
    case 'image': return '固定在召出格，每轮攻击距离 1 内的一人。击破解除本体掩护；本体死亡时消散。';
    case 'mite': return '每轮移近一格并攻击；同格命中后消散。' + (key === 'R15' ? '同格时使目标失去一层防护。' : '');
    case 'hound': return '前进一格后攻击，可用房间距离避开追击。';
    case 'bow': return `首次攻击在本格呼叫${names[spec.first]}。援机下一敌方轮开始行动。`;
    case 'guard': return `首次存活降至半血以下时在本格呼叫${names[spec.half]}。距援机两格以上可切断保护。`;
    case 'ghost': return `首次攻击在本格呼叫${names[spec.first]}。首次存活降至半血以下呼叫${names[spec.half]}，各限一次。幽灵在场时铁砧可在行动前追随友军一格。`;
    case 'grenadier': return '首次行动标记最近干员的房间，下次行动轰击格内所有干员（基础 2）。此后每轮前进一格并近攻。';
    case 'frag': return '首轮标记最近干员的房间，下轮两次轰击标记格内所有干员，每次基础 1。第一发前各移除一层防护。提前移开或击毁即可避开。第四次行动后撤离。';
    case 'anvil': return `在场期间，距离 1 内同区其他地面敌人每次普通伤害减 1（同类不叠加）。每次行动为其恢复 ${key === 'PS4' ? 2 : 1} HP，第四次行动后撤离。`;
  }
}
module.exports = Object.fromEntries(rows.map(([key, name, hp, atk, role, spec = {}]) => {
  const effects = {hound:'extraApproach', bow:'range', guard:'attackShield', anvil:'heal', frag:'barrage', grenadier:'barrage'};
  const effect = effects[role] || 'atk';
  const upgrades = {extraApproach:['疾行','仍在射程外时额外前进一格'], range:['校准','射程 +1'], attackShield:['架盾','普攻后获得 1 层防护'], heal:['维修','每次恢复量 +1'], barrage:['装药','下一次预告的基础伤害 +1'], atk:['强击','普攻 +1']};
  const [ability, desc] = upgrades[effect];
  const cd = ['split','hound','mite','image'].includes(role) ? {tokens:[{color:'red'}]} : {tokens:[{v:'X'},{v:'X'}]};
  return [key,{key,name,hp,atk,role,...spec,range:['bow','ghost'].includes(role)?2:1,upgrade:['ghost','brood','anvil','frag'].includes(role)?2:1,
    ai:role==='bow'?'ranged':'pursuit',e1Effects:{[effect]:1},actions:[{name:'行动',desc:rule(key,role,spec)}],
    abilities:[{key:'e1',name:ability,desc,cd}]}];
}));
