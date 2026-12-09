const fs = require('fs');

function patch(p, pairs, crlf = true) {
  let s = fs.readFileSync(p, 'utf8');
  if (crlf) s = s.replace(/\r\n/g, '\n');
  for (const [a, b] of pairs) {
    if (!s.includes(a)) { console.error('MISS in ' + p + ': ' + a.slice(0, 40)); process.exit(1); }
    s = s.replace(a, b);
  }
  if (crlf) s = s.replace(/\n/g, '\r\n');
  fs.writeFileSync(p, s, 'utf8');
  console.log('patched ' + p);
}

patch('godot/README.md', [
  ['│  ├─ Avatars/            9 张头像（8 名干员 + 炎佑）',
   '│  ├─ Avatars/            11 张头像（10 名干员 + 炎佑）'],
  ['├─ Tests/EngineTest.gd    引擎自测（60 项断言）',
   '├─ Tests/EngineTest.gd    引擎自测（134 项断言）'],
  ['| **朝向箭头** | 棋子朝前/朝后一侧边缘画黄色三角 |',
   `| **朝向箭头** | 棋子朝前/朝后一侧边缘画黄色三角 |
| **陈 / 镜匠** | 陈 5 能力：天赐之刃(-1 攻 + 额外一次攻击)、赤霄·拔刀(3 力量)、鞘击(击退 + 操控移行)、持刀格斗术(4 防护 + 下回合补 ♦)、赤霄·绝影(统领·专属：任意顺序执行其他战术，每次后操控攻击)；镜匠 5 能力：内心投影(两次不同行动 + 失 1 HP)、思维漫射(受伤后 4 防护)、半璀璨加工(失 1 HP + 前后三格占领)、无公差切割(失 HP 后随机敌人 -3)、"多面镜"(四花色都是所属花色) |
| **失去 HP** | 新概念：\`lose_hp(c, n)\` 直接扣核心 HP，**不经过防护/缓冲**，供镜匠①③ 使用 |
| **多段行动去重** | \`start_multi(c, times, allow, tag, distinct)\`，distinct=true 时同一基础行动整段只能用一次（镜匠①） |`],
  ['--demo              跳过四选二，直接带两名角色开局',
   `--demo              跳过四选二，直接带两名角色开局
--chen              陈上场并激活①~③，选中看详情
--kaleido           镜匠上场并激活①~④，选中看详情
--chenkick          陈发动鞘击，停在选敌阶段
--chena5            陈发动赤霄·绝影，停在战术选择`],
]);

patch('godot/docs/01-架构与引擎.md', [
  ['## 操控（Notion 新关键词）',
   `## 失去 HP（新概念）

\`lose_hp(c, n)\` 不走 \`damage_char\`：直接扣 \`core_hp\`，**不吃防护、不吃缓冲**，是「支付代价」而不是「受到伤害」。

\`\`\`gdscript
if int(m["tag"]) == "内心投影":      # 镜匠① 两段行动后
    lose_hp(c, 1)
\`\`\`

挂在这条链上的被动：镜匠④\u300c无公差切割\u300d（\`lose_hp\` 后距离 3 内随机敌人 -3）、镜匠②\u300c思维漫射\u300d（\`damage_char\` 与 \`lose_hp\` 之后都 +4 防护）。

## 统领型能力的状态机（以陈⑤为例）

统领能力自己不能靠 \`after_action\` 收尾，单独用一组 pending：

\`\`\`
use_command → pending {type:"chenA5", left:[...]}
  choose_chen_a5_run(k) → mark_tactic + run_tactic
    run_tactic 末尾 after_action()
      after_action 第一分支：chenA5 存在且未在攻击 → _chen_a5_after_tactic
        → pending {type:"chenA5Attack"}
          choose_chen_a5_attack / skip → _chen_a5_open
            left 非空 → pending chenA5；left 空 → erase + after_action（正常收尾）
\`\`\`

要点：\`after_action\` 的第一行必须让位给这套状态机（\`chenA5atk\` 防止攻击后的回调再次触发自己）；中途取消用 \`cancel()\` 的 \`chenA5\` 分支清标记。

## 多段行动的「不同类」约束

\`start_multi(c, times, allow, tag, distinct)\`：\`distinct == true\` 时把已用的基础行动记进 \`m["used"]\`，\`_multi_allows\` 会拒绝重复类（镜匠①\u300c必须执行两个不同的行动\u300d）。待机不记入 \`used\`。

## 操控（Notion 新关键词）`],
]);
