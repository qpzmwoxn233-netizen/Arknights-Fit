/* ============================================================
   data.js — 角色 / 能力 / 藏品 / 敌人 / 关卡 数据
   数据均来自《无际纷争·拟合》规则书（2026-12 修订版）
   ============================================================ */
(function (global) {
  'use strict';

  var T = function () { // token 简写
    return Array.prototype.slice.call(arguments);
  };
  var X = function (add, mul) { return { v: 'X', add: add || 0, mul: mul || 1 }; };
  var Y = function (add) { return { v: 'Y', add: add || 0 }; };
  var Z = function (add) { return { v: 'Z', add: add || 0 }; };
  var R = function (r) { return { r: r }; };
  var CLS = function (c) { return { cls: c }; };

  /* ============================ 角色 ============================ */
  var CHARACTERS = [
    {
      key: 'melan', name: '玫兰莎', suit: 'S', cls: '近卫', avatar: 'assets/avatars/char_208_melan.png',
      title: '锋刃',
      abilities: [
        { key: 'a1', name: '制式拔刀剑', core: true, cd: { tokens: [X()] }, passive: true,
          desc: ['攻击力 +1'] },
        { key: 'a2', name: '刻苦训练', unlimited: true, cd: { tokens: [R(6)] }, passive: true,
          desc: ['无限升级：每激活一次，攻击力 +1'] },
        { key: 'a3', name: '前突斩', tactic: true, cd: { tokens: [X(), X(1), X(2)] },
          desc: ['战术：移动 1~2 格', '然后对所在的前后共三个房间造成等同攻击力的伤害'] },
        { key: 'a4', name: '拔刀斩', tactic: true, cd: { tokens: [X(), X(), X()] },
          desc: ['战术：选前或后', '对该方向直线上所有敌人造成等同攻击力的伤害'] },
        { key: 'a5', name: '跃步连环斩', tactic: true, high: true, cd: { tokens: [R(1), R(2)] },
          desc: ['高能战术（弃置这组牌）', '操控触发三次：移行，攻击'] }
      ]
    },
    {
      key: 'kroos', name: '克洛丝', suit: 'D', cls: '狙击', avatar: 'assets/avatars/char_124_kroos.png',
      title: '轻弩',
      abilities: [
        { key: 'a1', name: '轻型弩箭', core: true, cd: { tokens: [X(), X(1)] }, passive: true,
          desc: ['攻击距离 +1'] },
        { key: 'a2', name: '战术翻滚', command: true, cd: { tokens: [X(), X()] },
          desc: ['统领：本角色操控移行一次'] },
        { key: 'a3', name: '矫捷身手', cd: { tokens: [X(), X(1), X(2)] }, passive: true,
          desc: ['本角色移动后操控攻击一次'] },
        { key: 'a4', name: '二连发', cd: { tokens: [R(1), R(1)] }, passive: true,
          desc: ['本角色的攻击额外造成一次伤害'] },
        { key: 'a5', name: '三连发', cd: { tokens: [R(6), R(6)] }, prereq: 'a4', passive: true,
          desc: ['前置能力：④', '本角色的攻击再额外造成一次伤害'] }
      ]
    },
    {
      key: 'fang', name: '芬', suit: 'C', cls: '先锋', avatar: 'assets/avatars/char_123_fang.png',
      title: '前进者',
      abilities: [
        { key: 'a1', name: '前进者长枪', core: true, command: true, cd: { tokens: [X(), X()] },
          desc: ['统领：将一张牌当♣牌使用'] },
        { key: 'a2', name: '支援号令', cd: { tokens: [R(1), R(3), R(6)] },
          desc: ['每回合本角色首次调度后，将牌堆顶一张牌选择加入另一名角色的升级区'] },
        { key: 'a3', name: '指挥统领', tactic: true, cd: { tokens: [X(), X(), X(1), X(2)] },
          desc: ['战术：操控占领两次'] },
        { key: 'a4', name: '轻量化行军', cd: { count: 3, color: 'red' },
          desc: ['首次激活时，将牌堆顶两张牌加入本角色的升级区'] },
        { key: 'a5', name: '“藏锋”战术协调设备', tactic: true,
          cd: { allOf: [{ tokens: [R(1), R(2), R(3), R(4), R(5), R(6)] }, { count: 9 }] },
          desc: ['战术：操控执行 X 次任意基础行动', 'X 为本角色此前调度过的次数/3，向上取整'] }
      ]
    },
    {
      key: 'hibisc', name: '芙蓉', suit: 'H', cls: '医疗', avatar: 'assets/avatars/char_120_hibisc.png',
      title: '战地医师',
      abilities: [
        { key: 'a1', name: '医用源石器械', core: true, cd: { tokens: [R(1)] },
          desc: ['本角色攻击后，恢复 2 点 HP'] },
        { key: 'a2', name: '治疗力提升', cd: { tokens: [R(1), R(1)] },
          desc: ['能力①额外恢复 2 点 HP'] },
        { key: 'a3', name: '盈满活力', cd: { count: 2, color: 'red' },
          desc: ['本角色攻击一名敌人后，再操控执行一次基础行动', '对每名敌人只能发动一次'] },
        { key: 'a4', name: '芙蓉营养餐', cd: { tokens: [R(6)] },
          desc: ['本角色恢复 HP 后，本轮获得 X 层力量（X = 实际恢复值），下轮不保留'] },
        { key: 'a5', name: '“MAX健康”喷雾', tactic: true,
          cd: { allOf: [{ tokens: [X(), X(), X()] }, { count: 4, color: 'red' }] },
          desc: ['战术：选前三格或后三格', '恢复 X 点 HP（X = 其中我方角色数 ×(攻击力+力量层数)）'] }
      ]
    },
    {
      key: 'rope', name: '暗索', suit: 'S', cls: '特种', avatar: 'assets/avatars/char_236_rope.png',
      title: '钩爪',
      abilities: [
        { key: 'a1', name: '抛线钩爪', core: true, cd: { tokens: [X(), X(1)] }, passive: true,
          desc: ['攻击距离 +1', '对距离 ≥2 的敌人攻击造成的伤害 +1'] },
        { key: 'a2', name: '链式抓取', cd: { tokens: [X(), X(1), X(2)] },
          desc: ['攻击敌人后，本角色可以跳跃到其后方的房间（若可能）'] },
        { key: 'a3', name: '动能加速', cd: { count: 3, color: 'black' },
          desc: ['本角色位置改变后，抽一张调度牌'] },
        { key: 'a4', name: '饭卡保管', cd: { tokens: [X(), X(), X()] },
          desc: ['对距离 ≥2 的敌人造成伤害后，本轮内：', '其失去 1 层力量，本角色获得 1 层力量'] },
        { key: 'a5', name: '“狼蛛”复式套索工具', command: true, sequential: true, cd: { count: 5, color: 'black' },
          desc: ['统领：本角色依次操控执行：攻击，移行，占领', '若占领的任务与此能力此前占领的都不同，刷新此能力'] }
      ]
    },
    {
      key: 'glaze', name: '安比尔', suit: 'D', cls: '狙击', avatar: 'assets/avatars/char_302_glaze.png',
      title: '狙击铳',
      abilities: [
        { key: 'a1', name: '巧克力栓动狙击铳', core: true, cd: { tokens: [X(), X(1), X(2)] },
          desc: ['攻击距离 +2，攻击力 +3', '仅能在点数为 5~6 的调度中攻击'] },
        { key: 'a2', name: '高操控式短铳管', cd: { tokens: [R(1), R(1)] },
          desc: ['攻击距离 -1', '能力①改为「点数 4~6」'] },
        { key: 'a3', name: '高速尖头源石弹', cd: { tokens: [R(6), R(6)] }, passive: true,
          desc: ['攻击力 +4'] },
        { key: 'a4', name: '热成像高倍瞄准镜', cd: { count: 3, color: 'red' }, passive: true,
          desc: ['攻击距离 +1', '攻击不同楼层的敌人时攻击距离再 +1'] },
        { key: 'a5', name: '“福音”单发弹夹改件', cd: { count: 6, color: 'red' },
          desc: ['攻击力 +4', '每回合只能攻击一次', '攻击无视敌人的防护'] }
      ]
    },
    {
      key: 'greyy', name: '格雷伊', suit: 'C', cls: '术师', avatar: 'assets/avatars/char_253_greyy.png',
      title: '电磁',
      abilities: [
        { key: 'a1', name: '电流源石权杖', core: true, cd: { tokens: [X(), X(1)] },
          desc: ['攻击一名敌人后，再操控对其距离 3 以内的另一名敌人造成等量伤害'] },
        { key: 'a2', name: '电解性触碰', cd: { tokens: [X(), X()] },
          desc: ['对一名敌人造成伤害后，本轮内其失去 1 点力量'] },
        { key: 'a3', name: '电流互感', cd: { count: 3, color: 'black' },
          desc: ['对一名敌人实际造成伤害后，操控占领距离该敌人 1 以内的一个任务'] },
        { key: 'a4', name: '静电场', tactic: true, cd: { tokens: [X(), X(1), X(2)] },
          desc: ['战术：依次操控攻击本层所有敌人（即使攻击距离不够）'] },
        { key: 'a5', name: '“弧光”电磁传导设备', tactic: true, cd: { tokens: [CLS('A'), CLS('A'), CLS('A'), CLS('A')] },
          desc: ['战术：选择一名敌人获得【弧光单元】（场上最多一个）', '你的回合结束时，持有者受到 1 点伤害', '持有者受到非【弧光单元】的伤害后，把【弧光单元】转移给随机一名其他敌人，然后本能力造成的伤害永久 +1'] }
      ]
    },
    {
      key: 'snakek', name: '蛇屠箱', suit: 'H', cls: '重装', avatar: 'assets/avatars/char_150_snakek.png',
      title: '棒球',
      abilities: [
        { key: 'a1', name: '棒球接力', core: true, cd: { tokens: [CLS('B'), CLS('B')] },
          desc: ['本角色攻击后，选择一名我方角色获得 2 层防护'] },
        { key: 'a2', name: '合金升级', cd: { tokens: [R(6), R(6)] }, passive: true,
          desc: ['攻击力 +2', '攻击时可以改为不造成伤害，本次能力①额外增加等同伤害值的防护'] },
        { key: 'a3', name: '壳状防御', cd: { tokens: [X(), X(), X()] },
          desc: ['你的回合开始时，本角色获得 4 层防护'] },
        { key: 'a4', name: '全垒打', tactic: true, limited: true, cd: { count: 5, cls: 'B' },
          desc: ['限定战术：抽四张调度牌，本角色获得 8 层防护'] },
        { key: 'a5', name: '甲板棒球双人联合赛', cd: { sumMin: 25 },
          desc: ['一名角色不因此能力获得防护时，', '你可以令另一名角色获得等量防护'] }
      ]
    },
    {
      key: 'chen', name: '陈', suit: 'D', cls: '近卫', avatar: 'assets/avatars/char_010_chen.png',
      title: '赤霄',
      abilities: [
        { key: 'a1', name: '天赐之刃', core: true, passive: true, cd: { tokens: [X(), X(), X(1)] },
          desc: ['攻击力 -1', '本角色的攻击会额外造成一次伤害'] },
        { key: 'a2', name: '赤霄·拔刀', tactic: true, cd: { tokens: [X(), X(), X()] },
          desc: ['战术：本轮内本角色获得 3 层力量'] },
        { key: 'a3', name: '鞘击', tactic: true, cd: { tokens: [R(1)] },
          desc: ['战术：将距离 1 以内的一名敌人击退 1 格', '然后操控本角色移动 0~1 格'] },
        { key: 'a4', name: '持刀格斗术', tactic: true, cd: { tokens: [CLS('A'), CLS('A'), CLS('A')] },
          desc: ['战术：本角色获得 4 层防护', '然后到我方下个回合开始前，若本角色防护层数 <4，随机获得一张 ♦ 调度牌'] },
        { key: 'a5', name: '赤霄·绝影', command: true, exclusive: true,
          cd: { allOf: [{ tokens: [R(1), R(2), R(3), R(4), R(5), R(6)] }, { count: 6, color: 'red' }] },
          desc: ['统领：按任意顺序操控执行本角色已激活的所有其他战术', '本角色执行一次战术后操控攻击一次'] }
      ]
    },
    {
      key: 'kaleido', name: '镜匠', suit: 'S', cls: '重装', avatar: 'assets/avatars/char_4169_caledo.png',
      title: '镜面',
      abilities: [
        { key: 'a1', name: '内心投影', core: true, cd: { tokens: [R(1)] },
          desc: ['本角色在一次调度内可连续操控执行两个不同的行动', '完成两个行动后失去 1 点 HP；完成一次后可待机，待机不触发这点 HP 损失'] },
        { key: 'a2', name: '思维漫射', passive: true, cd: { tokens: [X(), X()] },
          desc: ['本角色受到伤害或失去 HP 后，获得 4 层防护'] },
        { key: 'a3', name: '半璀璨加工', tactic: true, cd: { tokens: [X(), X(1), X(2)] },
          desc: ['战术：失去 1 点 HP', '对前后共三格依次操控占领一次；每格选择一个任务，先结算该任务奖励再继续。'] },
        { key: 'a4', name: '无公差切割', passive: true, cd: { tokens: [R(6), R(6)] },
          desc: ['本角色失去 HP（非受到伤害）后，距离 3 以内的随机一名敌人失去 3 点 HP'] },
        { key: 'a5', name: '“多面镜”', passive: true, exclusive: true, cd: { tokens: [X(), X(), X(), X()] },
          desc: ['所有花色都是本角色的所属花色'] }
      ]
    },
    {
      key: 'folivo', name: '稀音', suit: 'C', cls: '辅助', avatar: 'assets/avatars/folivo.png',
      title: '摄影师',
      abilities: [
        { key: 'a1', name: '摄影小队', core: true, tactic: true, cd: { tokens: [R(2)] },
          desc: ['战术：在本角色所在房间生成一个实体召唤物【摄影小车】（场上最多存在两个）'] },
        { key: 'a2', name: '主观运作', tactic: true, cd: { tokens: [R(3)] },
          desc: ['战术：操控一个【摄影小车】执行一个基础行动（包括占领）'] },
        { key: 'a3', name: '全息摄像', cd: { tokens: [R(4)] },
          desc: ['一名敌人受到【摄影小车】的伤害后，本轮内获得 1 层易伤（每名敌人每轮限一次）'] },
        { key: 'a4', name: '额外业务', cd: { tokens: [R(5)] },
          desc: ['能力①的摄影小车数量上限改为三个'] },
        { key: 'a5', name: '改良镜头', command: true, cd: { tokens: [R(6)] },
          desc: ['无限统领：弃置一张本回合尚未弃置该花色的调度牌，操控所有【摄影小车】执行攻击'] }
      ]
    },
    {
      key: 'makiri', name: '松桐', suit: 'H', cls: '先锋', avatar: 'assets/avatars/makiri.png',
      title: '局中人',
      abilities: [
        { key: 'a1', name: '入场安排', core: true, cd: { tokens: [X(), X(0, 2)] },
          desc: ['首次激活此能力时，抽两张升级牌'] },
        { key: 'a2', name: '借手一搏', tactic: true, cd: { tokens: [X(), X(), X(0, 2), X(0, 3)] },
          desc: ['战术：操控另一名角色执行一项基础行动'] },
        { key: 'a3', name: '慢手有筹', tactic: true, cd: { sumMultiple: 2 },
          desc: ['战术：恢复 2 点 HP；其他角色也视为拥有此战术', '全队每回合合计最多发动一次'] },
        { key: 'a4', name: '万手成局', tactic: true, high: true, cd: { anyOf: [{ tokens: [R(1)] }, { tokens: [R(6)] }] },
          desc: ['高能战术：操控所有角色依次执行占领（不含召唤物）'] },
        { key: 'a5', name: '“浮世”神灵降生之时', command: true, cd: { sumMultiple: 6 },
          desc: ['无限统领：调度本角色。', '每局最多发动 X 次；X 为本局所有角色实际执行过的不同战术种类（含藏品战术）'] }
      ]
    },
    {
      key: 'platinum', name: '白金', suit: 'S', cls: '狙击', avatar: 'assets/avatars/platinum.tres',
      title: '天马',
      abilities: [
        { key: 'a1', name: '箭在弦上', core: true, unlimited: true, cd: { tokens: [CLS('A')] },
          desc: ['无限升级：每层攻击力 +1。', '一次攻击结算后，随机弃置当时升级区内一半牌（向下取整），只弃一次。'] },
        { key: 'a2', name: '天马视域', unlimited: true, eternal: true, cd: { tokens: [CLS('B')] },
          desc: ['无限升级、永恒：每层攻击距离 +1，保留本局曾达到的最高层数。'] },
        { key: 'a3', name: '掷棋在局', command: true, repeatCommand: true, cd: { tokens: [R(1)] },
          desc: ['无限统领：出牌阶段，弃置升级区内一张点数为 5 的牌，把牌堆顶两张牌加入自己的升级区。'] },
        { key: 'a4', name: '逐光矢雨', eternal: true, cd: { tokens: [X(), X(1), X(2), X(3)] },
          desc: ['永恒：一次攻击可以选择任意数量的合法敌人。'] },
        { key: 'a5', name: '无衣之袍，无胄之盟', eternal: true, cd: { tokens: [X(), X(), X(), X(), X(1)] },
          desc: ['永恒：所有角色共享升级区，但不共享能力或装备。'] }
      ]
    },
    {
      key: 'wayfarer', name: '旅骨', suit: 'H', cls: '辅助', avatar: 'assets/avatars/wayfarer.tres',
      title: '浮游引擎',
      abilities: [
        { key: 'a1', name: '拍岸', core: true, tactic: true, cd: { tokens: [X()] },
          desc: ['战术：在距离 3 以内的一格生成一个【浮游引擎】，默认场上最多 1 个。'] },
        { key: 'a2', name: '惊帆', cd: { sumMultiple: 3, sumMin: 1 }, desc: ['【浮游引擎】伤害 +1。'] },
        { key: 'a3', name: '触礁', cd: { sumMultiple: 6, sumMin: 1 }, desc: ['【浮游引擎】的伤害范围改为距离 2 以内。'] },
        { key: 'a4', name: '座浅', cd: { sumMultiple: 9, sumMin: 1 }, desc: ['【浮游引擎】上限 +1。'] },
        { key: 'a5', name: '蚀梦', cd: { sumMultiple: 18, sumMin: 1 }, desc: ['【浮游引擎】上限再 +1，伤害再 +1，范围改为距离 3 以内。'] }
      ]
    },
    {
      key: 'istina', name: '真理', suit: 'D', cls: '辅助', avatar: 'assets/avatars/istina.png', title: '青年近卫军',
      abilities: [
        { key: 'a1', name: '青年近卫军', core: true, cd: { tokens: [X(), X(1)] }, desc: ['攻击距离+1。', '本角色对一名单位造成伤害后，随机弃置其升级区内的一张牌。'] },
        { key: 'a2', name: '解冻', cd: { tokens: [X(), X(), X()] }, desc: ['首次激活此能力时，将牌堆顶两张牌加入本角色的升级区。', '然后选择一名未拥有本能力的本队其他角色也获得本能力。'] },
        { key: 'a3', name: '十二把椅子', tactic: true, cd: { tokens: [X(), X(1), X(2)] }, desc: ['战术：获得4层防护。', '本角色受到伤害后，如果失去了防护层数，则对伤害来源造成等同本角色攻击力的伤害。'] },
        { key: 'a4', name: '静静的顿河', cd: { tokens: [R(1), R(6)] }, desc: ['能力①额外弃置目标一张牌。'] },
        { key: 'a5', name: '真理孑然', cd: { tokens: [X(), X(), X(), Y(), Y(), Y()] }, desc: ['本队所有角色的所属花色都加入♦和♥。'] }
      ]
    },
    {
      key: 'fengxu', name: '风絮', suit: 'C', cls: '医疗', coopOnly: true, avatar: 'assets/avatars/fengxu.png', title: '行崖客',
      abilities: [
        { key: 'a1', name: '行崖客', core: true, cd: { tokens: [X(), X()] }, desc: ['每回合限一次，本角色被调度后，其他玩家各抽一张调度牌。'] },
        { key: 'a2', name: '何处着', tactic: true, cd: { tokens: [X(), X(), X(1), X(1)] }, desc: ['战术：选择传送到其他玩家的一名角色所在格子，然后占领。'] },
        { key: 'a3', name: '任平生', cd: { tokens: [R(6)] }, desc: ['本角色位置改变后，恢复X点HP。', 'X=3×3范围内所有玩家角色的数量。'] },
        { key: 'a4', name: '且徐行', tactic: true, cd: { tokens: [X(), X(1), X(2)] }, desc: ['战术：操控任意玩家的一名角色移行两次。'] },
        { key: 'a5', name: '青萍之末，微澜之间', command: true, cd: { count: 3, suit: 'C' }, desc: ['统领：选择左或右，所有玩家的所有角色朝该方向移动1格。'] }
      ]
    },
    {
      key: 'yunji', name: '云迹', suit: 'C', cls: '特种', avatar: 'assets/avatars/yunji.png', title: '源石动力空气炮',
      abilities: [
        { key: 'a1', name: '源石动力空气炮', cd: { empty:true }, desc: ['攻击距离+1。', '本角色攻击目标后，对目标周围3×3范围内所有敌人造成1点伤害。'] },
        { key: 'a2', name: '低空乱流', cd: { tokens: [X(), X()] }, desc: ['本角色移行时可以在没有楼层通道的格子进行Y轴移动。', '本角色Y轴位置改变后，攻击一次。'] },
        { key: 'a3', name: '紧急升空', tactic: true, cd: { tokens: [X(), X(1), X(2)] }, desc: ['战术：以随机顺序随机执行四个基础行动（可能重复）。'] },
        { key: 'a4', name: '掠空飞翎', cd: { count: 3, color: 'black' }, desc: ['本角色移动到一个有敌人的格子后，可以再向相同方向移动1格。'] },
        { key: 'a5', name: '“飓风”对流层气象聚能炮', cd: { tokens: ['S','H','C','D'].flatMap(suit => [{suit}, {suit}]) }, desc: ['本角色攻击时改为选择两个不同的攻击范围内的格子。', '对每格内所有敌人造成等同攻击力的伤害，每个选中格触发一次能力①。', '能力①的1点伤害改为3点。'] }
      ]
    },
    {
      key: 'floating_engine', name: '浮游引擎', cls: '召唤物', token: true, dynamic: true, summonType: 'fictional',
      avatar: 'assets/avatars/floating_engine.png', title: '浮游引擎', abilities: []
    },
    {
      key: 'camera', name: '摄影小车', suit: 'C', cls: '召唤物', avatar: 'assets/avatars/camera.png',
      title: '移动摄影器', token: true, summonType: 'physical', maxInstances: 3,
      abilities: [
        { key: 'a1', name: '快门！', core: true, cd: { empty: true },
          desc: ['本单位正常调度时不能占领；同名召唤物共享升级区'] },
        { key: 'a2', name: '反侦查设备', cd: { tokens: [X(), X(1), X(2)] },
          desc: ['我方回合开始时，自己获得 2 层防护（每辆摄影小车独立结算）'] },
        { key: 'a3', name: '强化镜片', cd: { tokens: [R(6), R(6), R(6)] },
          desc: ['攻击力 +3'] }
      ]
    },
    {
      key: 'yanyou', name: '炎佑', suit: 'D', cls: '术师', avatar: 'assets/avatars/yanyou.png',
      title: '炎佑', token: true, summonType: 'physical',
      abilities: [
        { key: 'a1', name: '炎息', core: true, cd: { empty: true },
          desc: ['本角色不占用前线上限', '本角色造成的所有伤害改为施加等量层数的点燃'] },
        { key: 'a2', name: '照烛', cd: { tokens: [X(), X(), X()] },
          desc: ['攻击距离 +2', '本角色攻击时可选择射程内任意数量的敌人，对每名选定目标攻击一次'] }
      ]
    }
  ];

  /* ============================ 藏品 ============================ */
  var RELICS = [
    { key: 'r1', no: 1, name: '一串钱伥', equip: true, cd: { tokens: [X(), X(), X()] },
      desc: ['装备', '战术：将牌堆顶的两张升级牌加入本角色的升级区'] },
    { key: 'r2', no: 2, name: '天师锦囊', cd: { tokens: [R(6), R(6), R(6)] },
      desc: ['首次激活时生成一个实体召唤物【炎佑】（场上最多一个）'] },
    { key: 'r3', no: 3, name: '襁褓白泽', cd: { empty: true },
      desc: ['你每次招募时，额外增加一个随机角色选项，不限携带名单'] },
    { key: 'r4', no: 4, name: '桂花杯：识梅', equip: true, cd: { tokens: [X(), X(1), X(2), X(3), X(4)] },
      desc: ['装备', '本角色的所属花色添加 ♣'] },
    { key: 'r5', no: 5, name: '桂花杯：方窥', equip: true, cd: { tokens: [X(), X(1), X(2), X(3), X(4)] },
      desc: ['装备', '本角色的所属花色添加 ♦'] },
    { key: 'r6', no: 6, name: '桂花杯：桃染', equip: true, cd: { tokens: [X(), X(1), X(2), X(3), X(4)] },
      desc: ['装备', '本角色的所属花色添加 ♥'] },
    { key: 'r7', no: 7, name: '桂花杯：墨黑', equip: true, cd: { tokens: [X(), X(1), X(2), X(3), X(4)] },
      desc: ['装备', '本角色的所属花色添加 ♠'] },
    { key: 'r8', no: 8, name: '封神榜', cd: { empty: true },
      desc: ['在【招募位域】房间内的角色造成的所有伤害增加 100%'] },
    { key: 'r9', no: 9, name: '长明灯引', cd: { count: 2, color: 'red' },
      desc: ['本局内首名招募的干员攻击力 +100%'] },
    { key: 'r10', no: 10, name: '留春', equip: true, cd: { tokens: [R(1), R(1)] },
      desc: ['装备', '限定战术：复制本角色升级区内的所有牌到调度区'] },
    { key: 'r11', no: 11, name: '叙拉古人的愤怒', cd: { empty: true },
      desc: ['一名角色激活一个能力后，其本回合内攻击力 +100%'] },
    { key: 'r12', no: 12, name: '果腹', cd: { empty: true },
      desc: ['一名角色移行后，若你手牌中没有该角色花色的牌，其可再执行一次其他基础行动'] },
    { key: 'r13', no: 13, name: '复得之轮', cd: { empty: true },
      desc: ['一件装备类藏品被移除后，你再获得一件相同藏品'] },
    { key: 'r14', no: 14, name: '悲伤的红', cd: { empty: true },
      desc: ['你获得一件藏品后，所有角色获得 1 层力量'] },
    { key: 'r15', no: 15, name: '薄行囊', cd: { tokens: [R(1)] },
      desc: ['前线上限 +1'] },
    { key: 'r16', no: 16, name: '药枚', equip: true, cd: { tokens: [X(), X(1), X(2)] },
      desc: ['装备', '限定战术：所有角色获得 1 层缓冲'] },
    { key: 'r17', no: 17, name: '剑锤', equip: true, cd: { tokens: [R(6)] },
      desc: ['装备', '本角色所有能力的 CD 增加两张 X', '攻击力 +100%，获得的防护层数 +100%'] },
    { key: 'r18', no: 18, name: '古堡的子嗣', equip: true, cd: { tokens: [X(), X(), X()] },
      desc: ['装备', '本角色攻击距离变为 0', '受到自身攻击距离以外的敌人伤害变为 1'] },
    { key: 'r19', no: 19, name: '厄运火杆', equip: true, cd: { tokens: [R(6), R(6)] },
      desc: ['装备', '攻击距离 +2', '本角色击败一名敌人后，获得 3 层力量'] },
    { key: 'r20', no: 20, name: '璀璨悲泣', unlimited: true, cd: { count: 5, cls: 'B' },
      desc: ['无限升级：所有角色造成的伤害 +100%（每激活一次）'] }
  ];

  /* ============================ 敌人 ============================ */
  var ENEMIES = {
    soldier: {
      key: 'soldier', name: '整合运动士兵', hp: 15, atk: 3, upgrade: 3,
      actions: [{ name: '突袭斩', desc: '朝最近的角色移动 1 格，然后攻击最近一名距离 ≤1 的角色' }],
      abilities: [
        { key: 'e1', name: '刀刃磨砺', cd: { tokens: [X(), X(1), X(2)] }, desc: '攻击力 +3' },
        { key: 'e2', name: '连环斩', cd: { tokens: [X(), X(), X(), X()] }, desc: '攻击造成三次伤害' }
      ]
    },
    slug: {
      key: 'slug', name: '源石虫', hp: 8, atk: 2, upgrade: 2,
      actions: [
        { name: '撞击', desc: '攻击最近的一名距离 ≤1 的角色，然后终止' },
        { name: '调动', desc: '朝最近的一名角色移动 1 格' }
      ],
      abilities: [
        { key: 'e1', name: '外壳硬化', cd: { tokens: [X(), X()] }, desc: '攻击后获得 2 层防护' },
        { key: 'e2', name: '尖刺升级', unlimited: true, cd: { tokens: [R(6)] }, desc: '攻击力 +1' }
      ]
    },
    longmen_patrol: {
      key: 'longmen_patrol', name: '机动巡查员', hp: 8, atk: 2, range: 1, upgrade: 2, ai: 'pursuit', attackShield: 1,
      e1Effects: { atk: 1, extraApproach: 1, attackShield: 2 },
      actions: [{ name: '接敌', desc: '追近 1 格，再攻击距离 1 内最近的角色一次。执行攻击后获得 1 层防护。' }],
      abilities: [{ key: 'e1', name: '紧急接敌', cd: { tokens: [R(1), R(1)] }, desc: '攻击力 +1。追近后若射程内仍无目标，再追近 1 格。执行攻击后额外获得 2 层防护（共 3 层）。' }]
    },
    longmen_crossbow: {
      key: 'longmen_crossbow', name: '游弩哨兵', hp: 7, atk: 2, range: 2, upgrade: 2, ai: 'ranged',
      e1Effects: { atk: 1, range: 1 },
      actions: [{ name: '游弩', desc: '若射程内没有目标，先追近 1 格；随后对射程内最近的角色攻击一次。' }],
      abilities: [{ key: 'e1', name: '上弦', cd: { tokens: [X(), X(1)] }, desc: '攻击力 +1、攻击距离 +1；警戒半径不变。' }]
    },
    longmen_guard: {
      key: 'longmen_guard', name: '封控盾卫', hp: 12, atk: 2, range: 1, upgrade: 2, ai: 'guard', advanceShield: 3,
      e1Effects: { atk: 1, advanceShield: 2, attackShield: 3 },
      actions: [{ name: '封控', desc: '若距离 1 内有目标则攻击一次；否则追近 1 格并获得 3 层防护。' }],
      abilities: [{ key: 'e1', name: '盾阵', cd: { tokens: [X(), X()] }, desc: '攻击力 +1。追近时额外获得 2 层防护（共 5 层）；执行攻击后获得 3 层防护。' }]
    },
    longmen_boss: {
      key: 'longmen_boss', name: '封控指挥官「灰闸」', hp: 36, atk: 5, range: 1, upgrade: 3, ai: 'gray_gate',
      e1Effects: { atk: 2, barrage: 2 },
      barrage: { base: 6, criticalBase: 8, length: 3, criticalLength: 4, criticalTargets: 2, aftermath: 3 },
      actions: [
        { name: '追缉', desc: '追近 1 格，再攻击距离 1 内最近的角色一次。' },
        { name: '封线预告', desc: '锁定当前位置及朝目标方向最多两格，基础伤害 6。预告时若 HP 不超过一半，射线多标一格、基础伤害提高至 8，并追加一个可打击房间。' },
        { name: '清场', desc: '攻击标记区内距预告起点最近的一名角色；半血预告至多攻击两名，必须位于不同房间。伤害各自受缓冲与防护减免；随后追近 1 格。' }
      ],
      abilities: [
        { key: 'e1', name: '封港指令', cd: { tokens: [X(), X(1), X(2)] }, desc: '普通追缉攻击力 +2；新清场预告的基础伤害 +2，已经锁定的预告不变。' },
        { key: 'e2', name: '重炮余震', cd: { count: 4, color: 'black' }, desc: '新封线预告附带余震。清场后，标记格内所有我方单位各受到 3 点伤害（受缓冲和防护减免），不受清场人数和房间上限限制。已锁定的预告不变。' }
      ]
    }
  };

  /* ============================ 关卡 ============================ */
  // 关卡 0：罗德岛训练室。六个无限任务组成的沙盒，没有通关条件：
  // winOnSoldier=false 表示击败整合运动士兵不判定通关（只有核心 HP 归零算失败）；
  // allowLeaveChallenge=true 表示挑战领域可主动返回（挑战领域内没有任务，否则进去就出不来）；
  // slugDrop=false 表示源石虫不强开 1-4、不掉升级牌（那是切尔诺伯格的关卡脚本）。
  var LEVEL_TRAINING = {
    id: 0,
    name: '罗德岛训练室',
    floors: 1,
    winOnSoldier: false,
    allowLeaveChallenge: true,
    slugDrop: false,
    rooms: [
      // 训练室001 是招募位域（recruit:true）：开局两名角色由此登场，后续招募也从这里进场
      { y: 1, x: 1, name: '训练室001', recruit: true,
        tasks: [
          { id: 'recruit_all', name: '无限任务：招募', need: 1, infinite: true, reward: { t: 'recruitAll' } },
          { id: 'relic_all', name: '无限任务：藏品', need: 1, infinite: true, reward: { t: 'relicAll' } },
          { id: 'logistics', name: '无限任务：后勤', need: 1, infinite: true, reward: { t: 'logistics' } }
        ] },
      { y: 1, x: 2, name: '训练室002',
        tasks: [
          { id: 'spawn_all', name: '无限任务：敌人', need: 1, infinite: true, reward: { t: 'spawnAll' } },
          { id: 'heal_all', name: '无限任务：恢复', need: 1, infinite: true, reward: { t: 'healAll' } },
          { id: 'challenge', name: '无限任务：挑战', need: 1, infinite: true,
            reward: { t: 'challenge', domain: { depth: 2, width: 5, carryEnemies: true } } }
        ] }
    ],
    timeWheel: []
  };

  var LEVEL_CHERNOBORG = {
    id: 1,
    name: '切尔诺伯格',
    floors: 1,
    difficulty: {
      normal: { desc: '源石虫 HP +2；整合运动士兵 HP +5、升级值 +1。', enemies: { slug: { hp: 2 }, soldier: { hp: 5, upgrade: 1 } } },
      hard: { desc: '源石虫 HP +4、攻击 +1；整合运动士兵 HP +9、攻击 +1、升级值 +2。', enemies: { slug: { hp: 4, atk: 1 }, soldier: { hp: 9, atk: 1, upgrade: 2 } } }
    },
    rooms: [
      { y: 1, x: 1, name: '石棺', recruit: true,
        tasks: [{ id: 'wake', name: '唤醒', need: 2, infinite: true, reward: { t: 'upgrade', n: 3 } }] },
      { y: 1, x: 2, name: '尘烟小径',
        tasks: [{ id: 'rescue', name: '救助伤员', need: 3, reward: { t: 'recruit' } }] },
      { y: 1, x: 3, name: '废墟街道', spawns: ['slug'] },
      { y: 1, x: 4, name: '灰色公园', locked: true,
        tasks: [{ id: 'clear', name: '清理障碍', need: 2, infinite: true, reward: { t: 'upgrade', n: 4 } }] },
      { y: 1, x: 5, name: '落红之树',
        tasks: [{ id: 'fruit', name: '摘取果实', need: 1, reward: { t: 'relic' } }] }
    ],
    timeWheel: [{
      round: 10, name: '险路恶敌',
      desc: '进入挑战领域 1-5（1 层 × 5 室，与主地图互不通行），登场【整合运动士兵】',
      domain: { depth: 1, width: 5 }
    }]
  };

  // 龙门外环：与 Notion 已确认的 2.龙门外环 设计对应，首末列沿用通用跨层图。
  var LEVEL_LONGMEN = {
    id: 2, name: '龙门外环', floors: 5,
    difficulty: {
      normal: { desc: '巡查员、哨兵和盾卫 HP +2；灰闸 HP +6、升级值 +1。', enemies: { longmen_patrol: { hp: 2 }, longmen_crossbow: { hp: 2 }, longmen_guard: { hp: 2 }, longmen_boss: { hp: 6, upgrade: 1 } } },
      hard: { desc: '巡查员、哨兵和盾卫 HP +4、攻击及升级值各 +1；灰闸 HP +10、攻击 +1、升级值 +2，清场基础伤害 +1。', enemies: {
        longmen_patrol: { hp: 4, atk: 1, upgrade: 1 }, longmen_crossbow: { hp: 4, atk: 1, upgrade: 1 }, longmen_guard: { hp: 4, atk: 1, upgrade: 1 },
        longmen_boss: { hp: 10, atk: 1, upgrade: 2, barrage: 1 }
      } }
    },
    continuousMap: true, dormantStart: true, winOnSoldier: false, slugDrop: false,
    landingSites: [{ y: 2, x: 1 }, { y: 2, x: 5 }, { y: 4, x: 1 }, { y: 4, x: 5 }],
    landingTask: { id: 'longmen_landing', name: '清点接驳仓', need: 2, limit: 2, reward: { t: 'upgrade', n: 3 } },
    rooms: (function () {
      var names = [
        ['北西坡道', '断桥哨位', '高架武备库', '维修平台', '北东坡道'],
        ['西北接驳口', '西弹药坪', '空载转盘', '东弹药坪', '东北接驳口'],
        ['西接应站', '西管制线', '应急中继站', '东管制线', '东接应站'],
        ['西南接驳口', '西急救棚', '疏散通道', '东急救棚', '东南接驳口'],
        ['南西坡道', '积水隔间', '沉箱仓', '水闸哨位', '南东坡道']
      ];
      var rooms = [];
      names.forEach(function (row, y) {
        row.forEach(function (name, x) { rooms.push({ y: y + 1, x: x + 1, name: name, tasks: [] }); });
      });
      function at(y,x) { return rooms[(y - 1) * 5 + x - 1]; }
      [2, 4].forEach(function(x) {
        at(2,x).tasks.push({ id: 'longmen_ammo_' + x, name: '转运备用弹药', need: 1, limit: 2, reward: { t: 'ammo', draw: 2, upgrade: 1 } });
        at(4,x).tasks.push({ id: 'longmen_medic_' + x, name: '恢复急救站', need: 1, limit: 2, reward: { t: 'heal', n: 2 } });
      });
      [1, 5].forEach(function(x) {
        at(3,x).tasks.push({ id: 'longmen_recruit_' + x, name: '接应失联小队', need: 3, reward: { t: 'recruit' } });
      });
      at(1,2).spawns = ['longmen_crossbow'];
      at(5,4).spawns = ['longmen_crossbow'];
      at(1,3).spawns = [{ key: 'longmen_guard', tag: 'north_guard' }];
      at(5,3).spawns = [{ key: 'longmen_guard', tag: 'south_guard' }];
      at(3,3).spawns = [{ key: 'longmen_patrol', tag: 'relay_patrol' }];
      at(1,3).tasks.push({ id: 'longmen_armory', name: '拆封高架武备库', need: 2,
        guard: 'north_guard', guardName: '1-3 的初始封控盾卫', reward: { t: 'relic' } });
      at(5,3).tasks.push({ id: 'longmen_salvage', name: '吊运沉箱器材', need: 2,
        guard: 'south_guard', guardName: '5-3 的初始封控盾卫', reward: { t: 'upgrade', n: 4 } });
      at(3,3).tasks.push({ id: 'longmen_relay', name: '重启应急中继', need: 2,
        guard: 'relay_patrol', guardName: '3-3 的初始机动巡查员', reward: { t: 'prepare', n: 2, draw: 1, round: 14 } });
      return rooms;
    })(),
    timeWheel: [
      { round: 7, name: '警报试鸣', desc: 'T11 两个外层停止接取任务；管制层可能出现已警戒的增援。',
        reinforcement: { key: 'longmen_patrol', spots: [{ y: 3, x: 2 }, { y: 3, x: 4 }], minDistance: 2 } },
      { round: 11, name: '封锁雾', desc: '第 1、5 层未完成任务冻结，楼层仍可通行，不扣血。', freezeFloors: [1, 5] },
      { round: 14, name: '灰闸落下', desc: '全队进入封港闸廊，击败封控指挥官「灰闸」才算通关。',
        domain: { depth: 1, width: 5, name: '封港闸廊', finalBattle: true }, spawn: 'longmen_boss' }
    ]
  };

  // 多关卡：key 为关卡编号（字符串）。LEVEL 保留为默认关卡 = 切尔诺伯格，
  // 使老的 {"level": 1} 传参与 LEVEL 引用继续成立。
  var LEVELS = {
    '0': LEVEL_TRAINING,
    '1': LEVEL_CHERNOBORG,
    '2': LEVEL_LONGMEN
  };

  global.DATA = {
    CHARACTERS: CHARACTERS,
    RELICS: RELICS,
    ENEMIES: ENEMIES,
    LEVELS: LEVELS,
    LEVEL: LEVEL_CHERNOBORG
  };
})(typeof window !== 'undefined' ? window : globalThis);
