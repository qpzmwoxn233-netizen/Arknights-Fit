"""Check the two Windows LAN runs and their per-avatar input receipts."""
import argparse
import hashlib
import json
import re
from pathlib import Path

from PIL import Image


def lines(path):
    return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines()]


def audit(out):
    run = json.loads((out/"run.json").read_text(encoding="utf-8"))
    exe = Path(run["exe"])
    manifest = {name: value for value, name in (
        line.split(None, 1) for line in (exe.parent/"SHA256SUMS.txt").read_text(encoding="utf-8").splitlines())}
    with exe.open("rb") as f:
        checksum = hashlib.file_digest(f, "sha256").hexdigest()
    assert manifest[exe.name] == run["sha256"] == checksum
    proof = {"exe": str(exe), "sha256": checksum, "roles": {}, "avatar_checks": []}
    for role in ("host","guest","ai-host","ai-guest"):
        entries = lines(out/(role+".jsonl"))
        last = entries[-1]
        assert Path(last["exe"]).samefile(exe) and not last["editor"]
        assert last["transport"] == "ENetMultiplayerPeer" and last["port"] != 24687
        assert last["round"] == 2 and last["stage"] == "planning"
        assert all(not r["error"] for r in entries)
        assert last["full_log"].count("—— 敌方回合 ——") == 1
        if role.startswith("ai-"):
            assert last["seats"]["3"]["ai"] and not last["seats"]["3"]["takeover"]
        else:
            assert last["tasks"]["1"]["completed"] == 2 and last["tasks"]["1"]["progress"] == 0
        snapshots = [r for r in entries if r["command"][0] == "shot"]
        for r in snapshots:
            with Image.open(out/(role+"-"+r["command"][1]+".jpg")) as frame:
                frame.load()
                assert frame.size == (1440,828)
        checks = [r["locator_hit"] for r in entries if r["command"][0] == "locator"]
        assert checks
        for hit in checks:
            btn, = [c for c in hit["candidates"] if c["name"] == hit["name"]]
            for candidate in hit["candidates"]:
                assert not candidate["text"] and not any(candidate["labels"]) and candidate["icon"]
            assert hit["pressed"] and hit["same_avatar"] and hit["unit_key"] == hit["actor"]
            assert hit["position"] in hit["tooltip"] and hit["expected_name"] in hit["tooltip"]
            assert f'席位 {hit["expected_seat"]}' in hit["accessible_name"]
            assert hit["requests_before"] == hit["requests_after"]
            y,x = hit["position"].split("-")
            assert hit["focused_cell"] == f"({x}, {y})"
            assert hit["room_center_visible"] and hit["bounded_error"] <= 2.0
            proof["avatar_checks"].append({"role":role, **{k:hit[k] for k in
                ("requested","actor","name","tooltip","pressed","same_avatar","before_offset","center_offset","bounded_error",
                 "position","focused_cell","room_center_visible","requests_before","requests_after")}, "button":btn})
        diag = {}
        for suffix in (".log",".console"):
            content = (out/(role+suffix)).read_text(encoding="utf-8")
            assert "Godot Engine" in content
            diag[suffix] = [s for s in content.splitlines() if re.search(r"tween|^(?:SCRIPT ERROR|ERROR|WARNING):",s,re.I)]
        proof["roles"][role] = {"pid":last["pid"],"ip":last["address"],"port":last["port"],"protocol":last["protocol"],
            "version":last["version"],"screenshots":len(snapshots),"enemy_phases_in_log":1,"diagnostics":diag}
    (out/"avatar-audit.json").write_text(json.dumps(proof,ensure_ascii=False,indent=2),encoding="utf-8")
    print(checksum, len(proof["avatar_checks"]), "verified locator clicks")
    for role, result in proof["roles"].items():
        print(role, result)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    audit(parser.parse_args().out)
