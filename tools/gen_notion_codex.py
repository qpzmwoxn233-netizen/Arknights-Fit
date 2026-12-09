"""Generate the display-only catalog and the rule audit from the frozen public blocks."""
from difflib import SequenceMatcher
import json
import re

from collect_notion_codex import BASE, EVIDENCE


# Notion client maps a foreground to <color>.text.secondary, and teal to green.
# Colors are taken from its public stylesheet. See palette-source.json.
FG = dict(gray="#7d7a75", brown="#9f765a", orange="#d27b2d", yellow="#cb9434", teal="#50946e",
          blue="#387dc9", purple="#9a6bb4", pink="#c14c8a", red="#df665e", default="")
BG = dict(gray="#383836", brown="#45362d", orange="#53361f", yellow="#504425", teal="#263d30",
          blue="#233850", purple="#3c2d47", pink="#4e2b3c", red="#502c29", default="")
NUMERALS = "①②③④⑤"

# Each override matches the entry key and a unique piece of the original block.
# Refuse to reuse an override if the next collection no longer contains the expected text.
EDITS = [
    ("melan", "X+1  X+2  X+3", "X  X+1  X+2", "data.js melan.a3；CardDB._token_fits 限制 X 为 1～6，1/2/3 也可激活"),
    ("melan", "前后共三格", "距落点 1 以内的所有敌人", "Game._melan_a3_blast 按地图路径距离判定，通道也可波及"),
    ("melan", "等同本角色攻击力的伤害", "等同本角色攻击力加力量层数的伤害", "Game._melan_a3_blast、choose_tactic_dir，两个战术均加力量", 2),
    ("kroos", "⑤【三连发】", "⑤-S【三连发】", "正式提示词第五能力标号；保留此标题的原蓝色"),
    ("fang", "本角色此前调度过的次数", "本角色累计调度次数（含本次）", "Game.next_dispatch 先递增，run_tactic fang:a5 再向上取整"),
    ("rope", "〖CD〗X X", "〖CD〗X X+1 X+2", "data.js rope.a2 的 tokens，能力②使用三连号"),
    ("rope", "●对距离 ≥2 的敌人造成的伤害 +1", "●攻击距离 ≥2 的敌人时，造成的伤害 +1", "Game.perform_attack 在本次攻击的基础伤害上加 1"),
    ("rope", "与此前占领的都不同", "与本能力上次所占领的任务不同", "Game._finish_seq 比较 cmd_last_task，一个历史任务 ID"),
    ("glaze", "上一层或下一层", "不同楼层", "Game.effective_range 比较楼层是否不同，未限制相邻层"),
    ("platinum", "攻击任意个目标", "攻击任意数量的合法敌人", "Game.confirm_multi_attack 校验射程、存活和至少一个合法目标"),
    ("platinum", "所有角色共享升级区", "本队前线干员共享升级区", "Game._enable_shared_upgrade、_join_shared_upgrade；本席共享，排除召唤物，后续登场时接入"),
    ("makiri", "操控另一名角色", "操控本队另一名前线干员", "Game._assist_choices 使用本席 frontline_roles，排除召唤物"),
    ("makiri", "其他角色也视为拥有此战术", "本队其他前线干员也视为拥有此战术，全队每轮合计限用一次", "Game.available_tactics、run_tactic 共享 makiri_heal_round"),
    ("makiri", "操控所有角色执行占领", "操控本队所有前线干员依次执行占领", "Game.run_tactic makiri:a4 使用 frontline_roles"),
    ("makiri", "本局内所有角色执行过的战术种类", "本局内本队干员实际执行过的不同战术种类数", "Game._record_tactic、used_tactic_types 为分席去重集合"),
    ("wayfarer", "最多存在一个", "本队默认最多存在一个", "Game.floating_engine_profile、_floating_engines 按席计数"),
    *[("wayfarer", f"总点数为{n}的倍数", f"总点数为{n}的正倍数", "data.js wayfarer.a2～a5 同时要求 sumMin=1")
      for n in (3, 6, 9, 18)],
    ("folivo", "生成一个实体召唤物", "在本角色所在房间生成一个实体召唤物", "Game.run_tactic folivo:a1 以本角色坐标招募"),
    ("folivo", "场上最多存在两个", "本队场上最多存在两个", "Game._active_cameras 按席计数", 2),
    ("folivo", "场上最多存在三个", "本队场上最多存在三个", "Game.available_tactics 按席计算上限"),
    ("camera", "正常调度时无法执行占领行动", "正常调度时无法执行占领行动；本队同名摄影小车共享升级区", "data.js camera.a1、Game._init_coop_teams 的 upgrade_zones"),
    ("r1", "将牌堆顶的两张牌", "将升级牌堆顶的两张牌", "Game._run_equip_tactic eq_r1 调用 draw_upgrade(2)"),
    ("r2", "场上最多存在一个", "本队场上最多存在一个", "Game._recruit_yanyou 通过 team_char 查本席炎佑"),
    ("r8", "房间内的角色", "房间内的本队干员", "Game.damage_pct 对召唤物返回 0，藏品按席读取"),
    ("r11", "一名角色激活", "本队一名干员激活", "Game.on_ability_activated 排除召唤物"),
    ("r12", "一名角色移行后", "本队一名干员移行后", "Game.choose_move_target 排除召唤物"),
    ("r14", "所有角色获得 1 层力量", "本队所有前线干员本轮获得 1 层力量", "Game.after_relic 调用 frontline_roles 和 add_round_strength"),
    ("r16", "所有角色获得", "本队所有前线干员获得", "Game._run_equip_tactic eq_r16 遍历 frontline_roles"),
    ("r19", "获得 3 层力量", "本轮获得 3 层力量", "Game.damage_enemy 调用 add_round_strength"),
    ("r20", "所有角色造成的伤害", "本队所有干员造成的伤害", "Game.damage_pct 排除召唤物并读取本席层数"),
]


def rich_text(block):
    return "".join(s[0] for s in block["rich_text"])


def color(token, fg, bg):
    if token and token != "default":
        if token.endswith("_background"):
            bg = token.removesuffix("_background")
        else:
            fg = token
    return fg, bg


def inherited(block, records):
    chain = []
    while block and block["id"] not in chain:
        chain.append(block["id"])
        block = records.get(block.get("parent_id"))
    fg = bg = "default"
    for key in reversed(chain):
        fg, bg = color(records[key]["format"].get("block_color"), fg, bg)
    return fg, bg


def paragraph(block, records, kind, page):
    fg, bg = inherited(block, records)
    runs = []
    for index, segment in enumerate(block["rich_text"]):
        tags = {tag[0]: tag[1] if len(tag) > 1 else True for tag in segment[1]} if len(segment) > 1 else {}
        ink, paper = color(tags.get("h"), fg, bg)
        runs.append(dict(text=segment[0], fg=ink, bg=paper, fg_hex=FG[ink], bg_hex=BG[paper],
                         bold="b" in tags, italic="i" in tags, underline="_" in tags, strike="s" in tags,
                         code="c" in tags, link=tags.get("a", ""), source_run=index,
                         source_color=tags.get("h", "inherit")))
    return dict(kind=kind, page_id=page, block_id=block["id"], version=block["version"],
                block_color=block["format"].get("block_color", "inherit"), fg=fg, bg=bg, runs=runs)


def text(block):
    return "".join(r["text"] for r in block["runs"])


def edit_text(block, new):
    """Map unchanged characters to their original spans. Insertions inherit a neighboring source span."""
    runs = block["runs"]
    old = text(block)
    old_indices = [i for i, run in enumerate(runs) for _ in run["text"]]
    mapped = []
    for op, a, b, c, d in SequenceMatcher(None, old, new, autojunk=False).get_opcodes():
        if op == "equal":
            mapped.extend(old_indices[a:b])
        else:
            anchor = a if a < len(old) and a < b else max(0, a - 1)
            mapped.extend([old_indices[anchor]] * (d - c))
    result = []
    for ch, idx in zip(new, mapped, strict=True):
        if not result or result[-1]["source_run"] != runs[idx]["source_run"]:
            result.append(dict(runs[idx], text=""))
        result[-1]["text"] += ch
    block["runs"] = result


def entry(key, name, title):
    return dict(key=key, name=name, title=title, intro=[], groups=[])


def all_blocks(item):
    yield item["title"]
    yield from item["intro"]
    for group in item["groups"]:
        if group["title"]:
            yield group["title"]
        yield from group["blocks"]


def assemble(snapshot, game):
    records = snapshot["blocks"]
    pages = {rich_text(records[p]): records[p] for p in snapshot["reads"]}
    result = {"schema_version": 1, "palette": {"fg": FG, "bg": BG}, "characters": {}, "relics": {}}
    for unit in game["CHARACTERS"]:
        key, name = unit["key"], unit["name"]
        if key == "floating_engine":
            continue
        page, = [p for title, p in pages.items() if title.endswith("【" + name + "】")]
        pid = page["id"]
        item = entry(key, name, paragraph(page, records, "title", pid))
        into = item["intro"]
        for ident in page["content"]:
            src = records[ident]
            raw = rich_text(src)
            if not raw.strip():
                continue
            if src["type"] == "quote":
                i = len(item["groups"])
                assert raw.startswith(NUMERALS[i]), (name, raw)
                group = dict(key=unit["abilities"][i]["key"], title=paragraph(src, records, "title", pid), blocks=[])
                item["groups"].append(group)
                into = group["blocks"]
                continue
            if src["type"] == "sub_header":
                notes = dict(key="notes", title=paragraph(src, records, "meta", pid), blocks=[])
                item["groups"].append(notes)
                into = notes["blocks"]
                continue
            kind = "cd" if raw.startswith("〖CD") else ("meta" if into is item["intro"] or src["type"] in ("page", "sub_header") else "effect")
            part = paragraph(src, records, kind, pid)
            if src["type"] == "page":
                for run in part["runs"]:
                    run["link"] = "https://www.notion.so/" + ident.replace("-", "")
            into.append(part)
        assert [g["key"] for g in item["groups"] if g["key"] != "notes"] == [a["key"] for a in unit["abilities"]], key
        result["characters"][key] = item

    for group_page in ("◆1~10", "◆11~20"):
        page = pages[group_page]
        item = None
        for ident in page["content"]:
            src = records[ident]
            raw = rich_text(src)
            if not raw.strip() or src["type"] == "page":
                continue
            heading = re.fullmatch(r"◆(\d+)【(.+)】", raw)
            if heading:
                key = "r" + heading[1]
                assert key not in result["relics"] and src["type"] == "quote"
                item = entry(key, heading[2], paragraph(src, records, "title", page["id"]))
                result["relics"][key] = item
            else:
                assert item is not None
                if not item["groups"] or src["type"] == "quote":
                    title = paragraph(src, records, "title", page["id"]) if src["type"] == "quote" else None
                    item["groups"].append(dict(key="g" + str(len(item["groups"]) + 1), title=title, blocks=[]))
                    if title:
                        continue
                item["groups"][-1]["blocks"].append(paragraph(src, records, "cd" if raw.startswith("〖CD") else "effect", page["id"]))
    assert {r["key"]:r["name"] for r in game["RELICS"]} == {k:v["name"] for k,v in result["relics"].items()}
    return result


def apply_rules(result):
    changes = []
    for key, old, new, reason, *expected in EDITS:
        item = (result["characters"] if key in result["characters"] else result["relics"])[key]
        matches = [b for b in all_blocks(item) if old in text(b) and (not old.startswith("〖CD〗") or text(b) == old)]
        if len(matches) != (expected or [1])[0]:
            raise ValueError((key, old, [text(b) for b in matches]))
        for block in matches:
            before = text(block)
            # A new CD token repeats the blue X, with the original default separator.
            if key == "rope" and old == "〖CD〗X X":
                prefix, x, space, last = block["runs"]
                block["runs"] = [prefix, x, space, dict(last, text="X+1"), dict(space), dict(last, text="X+2")]
            else:
                edit_text(block, before.replace(old, new))
            changes.append(dict(key=key, block=block["block_id"], page=block["page_id"],
                                before=before, after=text(block), basis=reason))
    merged = {}
    for change in changes:
        ident = change["block"]
        if ident not in merged:
            merged[ident] = change.copy()
        else:
            merged[ident]["after"] = change["after"]
            merged[ident]["basis"] += " / " + change["basis"]
    return list(merged.values())


def main():
    snapshot = json.loads((EVIDENCE / "blocks.json").read_text("utf8"))
    game = json.loads((BASE / "godot/Scripts/GameData.gd").read_text("utf8").split(":=",1)[1])
    result = assemble(snapshot, game)
    changes = apply_rules(result)
    # Floating Engine has no independent source page or abilities. Cite Wayfarer's three actual base rules.
    source = result["characters"]["wayfarer"]["groups"][0]
    intro = [b for b in source["blocks"] if b["kind"] == "effect" and "浮游引擎" in text(b)]
    assert len(intro) == 3
    title = dict(intro[1], kind="title", runs=[dict(next(r for r in intro[1]["runs"] if "浮游引擎" in r["text"]), text="浮游引擎")])
    engine = entry("floating_engine", "浮游引擎", title)
    engine["intro"] = intro
    result["characters"]["floating_engine"] = engine
    assert set(result["characters"]) == {u["key"] for u in game["CHARACTERS"]}
    # One physical line per text span makes generated changes inspectable without a giant string literal.
    encoded = json.dumps(result, ensure_ascii=False, indent=1)
    encoded = re.sub(r'\{\n( +)"text": .*?\n\1"source_color": [^\n]+\n *\}', lambda m: json.dumps(json.loads(m[0]), ensure_ascii=False), encoded, flags=re.S)
    (BASE / "godot/Scripts/NotionCodexData.gd").write_text(
        'extends RefCounted\n## Generated by tools/gen_notion_codex.py from the recorded Notion blocks.\nconst DATA := ' + encoded + '\n', "utf8")
    (EVIDENCE / "differences.json").write_text(json.dumps(changes, ensure_ascii=False, indent=1) + "\n", "utf8")
    appendices = [
        "# Notion 与图鉴采用值",
        "",
        "按源块列出本地采用值。每行链接定位 Notion 原块；同一块内的多个差异合并展示。",
        "",
        "| 条目 | Notion 原文 | 图鉴采用值 | 核对依据 |",
        "| --- | --- | --- | --- |",
    ]
    for change in changes:
        key = change["key"]
        item = (result["characters"] if key in result["characters"] else result["relics"])[key]
        group = next((g["key"] for g in item["groups"] if any(
            b and b["block_id"] == change["block"] for b in [g["title"], *g["blocks"]])), "")
        suffix = NUMERALS[int(group[1:])-1] if group.startswith("a") else ""
        link = "https://www.notion.so/" + change["page"].replace("-", "") + "#" + change["block"].replace("-", "")
        appendices.append(f"| [{item['name']}{suffix}]({link}) | {change['before']} | {change['after']} | {change['basis']} |")
    appendices += [
        "", "## 原文标题的处理", "",
        "陈②和⑤的原文标题均为「赤霄」，游戏能力键 a2、a5 对应的内部名称分别为「赤霄·拔刀」「赤霄·绝影」。图鉴保留 Notion 的名称与片段，按能力键和序号分别显示「②【赤霄】」「⑤-S【赤霄】」。",
        "浮游引擎使用旅骨①原有名称与三个效果块，块链接回到旅骨页。摄影小车、炎佑使用各自的实体召唤物子页。",
    ]
    (EVIDENCE / "差异表.md").write_text("\n".join(appendices) + "\n", "utf8")
    for kind in ("characters","relics"):
        items=result[kind]; print(kind,len(items),"groups",sum(len(i["groups"]) for i in items.values()))
    print(len(changes), "local adjustments")


if __name__ == "__main__":
    main()
