"""Compare the generated catalog with the captured block spans and all live game CD definitions."""
from collections import Counter
import hashlib
import json
import re

from gen_notion_codex import BASE, EVIDENCE, NUMERALS, all_blocks, rich_text, text


def load_gd(path):
    return json.loads(path.read_text("utf8").split(":=", 1)[1])


def spec_cd(spec):
    if spec.get("empty"):
        return "无"
    if "allOf" in spec or "anyOf" in spec:
        return ("+" if "allOf" in spec else "/").join(spec_cd(x) for x in spec.get("allOf", spec.get("anyOf", [])))
    if "sumMultiple" in spec:
        return ("正倍数" if spec.get("sumMin") else "倍数") + str(spec["sumMultiple"])
    if "sumMin" in spec:
        return "点数之和≥" + str(spec["sumMin"])
    if "count" in spec:
        if "suit" in spec:
            return str(spec["count"]) + "张" + {"C":"♣", "D":"♦", "S":"♠", "H":"♥"}[spec["suit"]]
        return str(spec["count"]) + "张" + {"black":"黑色牌","red":"红色牌"}.get(spec.get("color"), spec.get("cls","牌"))
    suits = Counter(tok["suit"] for tok in spec["tokens"] if set(tok) == {"suit"})
    if len(spec["tokens"]) == 8 and suits == dict.fromkeys("SHCD", 2):
        return "每种花色的牌各2张"
    tokens = []
    for tok in spec["tokens"]:
        if "v" in tok:
            tokens.append((str(tok["mul"]) if tok.get("mul",1) != 1 else "") + tok["v"]
                          + ("+" + str(tok["add"]) if tok.get("add") else ""))
        else:
            tokens.append(str(tok["r"] if "r" in tok else tok["cls"]))
    return " ".join(tokens)


def visible_cd(blocks):
    phrases = []
    for b in blocks:
        if b["kind"] != "cd":
            continue
        v = re.sub(r"^〖CD[①②]?〗", "", text(b))
        v = " ".join(v.replace("（获得即激活）", "").replace("CD①", "").replace("CD②", "").split())
        v = v.translate(str.maketrans("两三四五六九", "234569")).replace("\ufe0f", "")
        v = re.sub(r"\s*([＋/])\s*", lambda m: "+" if m[1] == "＋" else "/", v)
        v = v.replace("总点数为偶数", "倍数2").replace("张 ", "张")
        phrases.append(re.sub(r"总点数为(\d+)的(正?倍数)", r"\2\1", v))
    return "+".join(phrases)


def main():
    catalog_path = BASE / "godot/Scripts/NotionCodexData.gd"
    catalog = load_gd(catalog_path)
    game = load_gd(BASE / "godot/Scripts/GameData.gd")
    snapshot = json.loads((EVIDENCE / "blocks.json").read_text("utf8"))
    records = snapshot["blocks"]
    diffs = {d["block"]: d for d in json.loads((EVIDENCE / "differences.json").read_text("utf8"))}
    colors = json.loads((EVIDENCE / "palette-source.json").read_text("utf8"))
    for color, css in colors["dark_tokens"].items():
        expected = colors["game_overrides"].get(color, {}).get("game", css["fg"])
        assert catalog["palette"]["fg"][color] == expected
        assert catalog["palette"]["bg"][color] == css["bg"]
    rows = []
    seen = set()
    checks = Counter()
    for section, defs in [("characters", game["CHARACTERS"]), ("relics", game["RELICS"])]:
        assert {d["key"] for d in defs} == set(catalog[section])
        for d in defs:
            item = catalog[section][d["key"]]
            assert item["name"] == d["name"]
            groups = [g for g in item["groups"] if g["key"] != "notes"]
            abs_ = d["abilities"] if section == "characters" else [d]
            assert len(abs_) == len(groups)
            for i,(ab,g) in enumerate(zip(abs_,groups,strict=True)):
                cd = visible_cd(g["blocks"])
                assert cd == spec_cd(ab["cd"]), (item["name"], g["key"], cd, spec_cd(ab["cd"]))
                header = text(g["title"]) if g["title"] else text(item["title"])
                if section == "characters":
                    assert g["key"] == ab["key"]
                    prefix = NUMERALS[i] + ("-S" if i == 4 else "") + "【"
                    assert header.startswith(prefix) and header.count(prefix) == 1
                else:
                    assert header == f"◆{d['no']}【{d['name']}】"
                rows.append(dict(key=d["key"],group=g["key"],title=header,game_name=ab["name"],cd=cd,
                                 source_blocks=[b["block_id"] for b in g["blocks"]]))
            for block in all_blocks(item):
                ident = block["block_id"]
                raw = records[ident]
                assert block["version"] == raw["version"]
                seen.add(ident)
                if ident in diffs:
                    assert rich_text(raw) == diffs[ident]["before"] and text(block) == diffs[ident]["after"]
                elif d["key"] == "floating_engine" and block is item["title"]:
                    assert text(block) == "浮游引擎" and text(block) in rich_text(raw)
                else:
                    assert [r["text"] for r in block["runs"]] == [s[0] for s in raw["rich_text"]]
                lineage = []
                ancestor = raw
                while ancestor:
                    lineage.append(ancestor["format"].get("block_color", "inherit"))
                    ancestor = records.get(ancestor.get("parent_id"))
                for r in block["runs"]:
                    segment = raw["rich_text"][r["source_run"]]
                    tags = dict((t[0], t[1:] or [True]) for t in (segment[1] if len(segment)>1 else []))
                    ink = tags.get("h", ["inherit"])[0]
                    assert r["source_color"] == ink
                    tokens = [t for t in [ink,*lineage] if t not in ("inherit","default","default_background")]
                    fg = next((t for t in tokens if not t.endswith("_background")), "default")
                    bg = next((t[:-11] for t in tokens if t.endswith("_background")), "default")
                    assert r["fg"] == fg and r["fg_hex"] == catalog["palette"]["fg"][fg]
                    assert r["bg"] == bg and r["bg_hex"] == catalog["palette"]["bg"][bg]
                    for k,tag in [("bold","b"),("italic","i"),("underline","_"),("strike","s"),("code","c")]:
                        assert r[k] == (tag in tags), (item["key"],ident,k)
                    checks["runs"] += 1
                checks["blocks"] += 1
            checks["entries"] += 1
    assert diffs.keys() <= seen
    # Include every nonempty block of every selected detail page, except relic group pages' separate summon links.
    for section in ("characters","relics"):
        for key, item in catalog[section].items():
            if key == "floating_engine":
                continue
            p = records[item["title"]["page_id"]]
            for ident in p.get("content", []):
                b = records[ident]
                if b["rich_text"] and (section == "characters" or b["type"] != "page"):
                    assert ident in seen, ident
    platinum = catalog["characters"]["platinum"]
    assert platinum["groups"][0]["title"]["runs"][0]["fg"] == "blue"
    assert platinum["groups"][4]["title"]["runs"][0]["fg"] == "purple"
    assert all(r["fg"] == "yellow" and r["bold"] for b in all_blocks(platinum) for r in b["runs"]
               if r["text"] in ("核心能力","永恒"))
    assert {r["bg_hex"] for r in catalog["characters"]["yanyou"]["intro"][0]["runs"]} == {"#502c29"}
    assert any(r["fg"]=="yellow" and r["bold"] for r in catalog["characters"]["yanyou"]["intro"][0]["runs"])
    checks["cd_groups"] = len(rows)
    checks["unique_blocks"] = len(seen)
    checks["adjusted_blocks"] = len(diffs)
    out = dict(checks=checks, sha256=hashlib.sha256(catalog_path.read_bytes()).hexdigest(), groups=rows)
    (EVIDENCE / "coverage.json").write_text(json.dumps(out,ensure_ascii=False,indent=1)+"\n","utf8")
    print("OK",dict(checks),out["sha256"])


if __name__ == "__main__":
    main()
