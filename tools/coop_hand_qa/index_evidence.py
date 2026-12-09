"""Index paired, rendered frames and check read-model delivery against the host."""
import argparse
import csv
import json
from pathlib import Path


def shots(folder, role):
    rows = {}
    with (folder / (role+".jsonl")).open(encoding="utf8") as src:
        for line in src:
            item = json.loads(line)
            if item["command"][0] == "shot":
                rows[item["command"][1]] = item
    return rows


def join(ids):
    return ",".join(map(str,ids))


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("output",type=Path)
    ap.add_argument("folders",type=Path,nargs="+")
    args = ap.parse_args()
    header = ["source","room","checkpoint","role","pid","slot","address","port","round","revision","queue_seq","head",
              "queue","ended","authority_ids","received_ids","model_ids","card_nodes","screen_intersection",
              "legal_ready_ids","pending","modal","chat","pause","font_percent","viewport_px","fan_rect_px","image"]
    rows = []
    for folder in args.folders:
        host,guest = (shots(folder,name) for name in ("host","guest"))
        for label in dict.fromkeys([*host,*guest]):
            for role,entry in (("host",host.get(label)),("guest",guest.get(label))):
                if not entry: continue
                q = entry.get("layers",{})
                a = host.get(label,{}).get("layers",{})
                auth = a.get("authority",{})
                # An offline guest has no active battle. Never join different revisions.
                seat = auth.get("seats",{}).get(str(q.get("slot")),{}) if q.get("revision")==a.get("revision") else {}
                ids = q.get("view_ids",[])
                if "view_ids" in q and seat:
                    assert ids==seat["stored"]==seat["view"]==seat["battle"]==q["battle_ids"]==q["model_ids"],(folder,label,role)
                    if role=="guest" and "sent" in seat: assert seat["sent"]==ids
                path = folder / (role+"-"+label+".jpg")
                assert path.is_file(),path
                rows.append([folder.parent.name,folder.name,label,role,entry["pid"],q.get("slot"),entry["address"],entry["port"],q.get("round"),
                             q.get("revision"),q.get("seq"),auth.get("head"),json.dumps(q.get("queue",[])),q.get("ended"),
                             join(seat.get("stored",[])),join(ids),join(q.get("model_ids",[])),join(q.get("node_ids",[])),
                             join(q.get("on_screen",[])),join(c[1] for c in entry.get("hand",[]) if c[2]=="ready"),
                             entry.get("pending"),entry.get("modal"),q.get("chat"),q.get("pause"),q.get("font_percent",100),
                             join(q.get("viewport_px",[])),join(round(x,2) for x in q.get("fan_rect",[])),
                             path.resolve().relative_to(args.output.parent.resolve()).as_posix()])
    with args.output.open("w",encoding="utf-8-sig",newline="") as out:
        writer = csv.writer(out,delimiter="\t")
        writer.writerow(header)
        writer.writerows(rows)
    print(f"{len(rows)} screenshot records checked")


if __name__ == "__main__":
    main()
