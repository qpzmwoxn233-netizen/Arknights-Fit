"""Rendered Godot seed-3 ENet hand audit. Takes an isolated, imported source checkout."""
import argparse
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import time
from datetime import datetime

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "maptype_qa"))
from run_lan import Window
from branches import run_branch


class Peer(Window):
    def __init__(self, role, engine, project, temp, out, driver="HandPeer"):
        self.role = role
        self.work = temp / role
        self.work.mkdir()
        self.index = 0
        self.state = {}
        self.audit = (out / (role + ".jsonl")).open("w", encoding="utf8")
        self.engine = (out / (role + ".console")).open("wb")
        args = [engine, "--path", project, "--single-window", "--position", "-3600,80",
                "--resolution", "1280x736", "--audio-driver", "Dummy", "--max-fps", "50",
                "--log-file", out / (role + ".log"), "--script", f"res://HandQA/{driver}.gd",
                "--", self.work, out, role]
        startup = subprocess.STARTUPINFO()
        startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        startup.wShowWindow = 4  # SW_SHOWNOACTIVATE
        self.proc = subprocess.Popen([str(a) for a in args], cwd=self.work,
                                     env=os.environ | {"APPDATA": str(self.work)}, startupinfo=startup,
                                     stdout=self.engine, stderr=subprocess.STDOUT, creationflags=subprocess.CREATE_NO_WINDOW)


def room(h, g, ip, port):
    for w, name in [(h, "North"), (g, "South")]:
        w.call("profile", name)
        w.call("button", "局域网合作")
        w.call("form", name, ip, port, 2, 0)
    h.call("button", "创建房间")
    h.until(lambda s: s.get("stage") == "lobby", "room")
    g.call("button", "连接")
    for w in [g, h]:
        w.until(lambda s: len(s.get("seats", {})) == 2, "two seats")
        w.call("squad")
        w.call("button", "确认本席编队")
    h.until(lambda s: s["start_enabled"], "ready")
    for w in [h,g]:
        w.until(lambda s: len(s.get("roster", [])) == 8, "roster confirmed in seat snapshot")
        assert w.state["transport"] == "ENetMultiplayerPeer" and w.state["editor"]
        assert w.state["roster"][0] == ("melan" if w is h else "chen")
    h.call("start")
    for w in [h, g]:
        w.until(lambda s: s.get("stage") == "setup", "opening deployment")
        w.call("operator", "白金")
        w.call("operator", w.state["alternatives"][0])
        w.call("button", "开始挑战")
    for w in [h, g]:
        w.until(lambda s: s.get("stage") == "planning", "round one")


def record(h, g, label):
    for w in [h, g]:
        s = w.call("shot", label)
        q = s["layers"]
        print(label, w.role, "v", q["revision"], "ids", q.get("view_ids"), "visible", q.get("on_screen"), flush=True)
    for w in [h,g]:
        q = w.state["layers"]
        if "view_ids" in q:
            assert q["view_ids"] == q["battle_ids"] == q["model_ids"] == q["spec_ids"] == q["node_ids"] == q["on_screen"], (label,w.role,q)
    assert h.state["layers"]["revision"] == g.state["layers"]["revision"], label
    seats = h.state["layers"]["authority"]["seats"]
    for w in [h,g]:
        seat = seats[str(w.state["slot"])]
        assert seat["stored"] == seat["view"] == seat["battle"] == w.state["layers"]["view_ids"], (label,seat)
    assert seats["2"]["sent"] == g.state["layers"]["view_ids"]


def play(w, spade=False, drag=False):
    hand = w.call("read")["hand"]
    card = next(c for c in hand if c[2] == "ready" and (not spade or c[0].startswith("♠")))
    w.call("drag", card[1]) if drag else w.call("hand", card[0])
    return card[1]


def finish_choice(w):
    w.until(lambda s: s.get("pending") == "action", "owner action")
    w.call("named", "Action_skip")


def fixed(h, g, ip, port, reverse):
    record(h, g, "01-opening")
    first, second = (g,h) if reverse else (h,g)
    initial = {w.role:w.state["layers"]["view_ids"] for w in [h,g]}
    a = play(first, True)
    first.until(lambda s:s["pending"] == "action", "held choice")
    record(h,g,"02-head")
    b = play(second, True, drag=True)
    h.until(lambda s:len(s["queue"]) == 2, "tail accepted")
    record(h,g,"03-tail")
    for w, removed in [(first,a),(second,b)]:
        assert w.state["layers"]["view_ids"] == [i for i in initial[w.role] if i != removed]
    for w in [first,second]:
        w.call("button","结束出牌")
    record(h,g,"04-ended")
    finish_choice(first)
    second.until(lambda s:s.get("pending") == "action", "head handed over")
    record(h,g,"05-handoff")
    before = g.state["layers"]
    g.call("drop")
    h.until(lambda s:not s["seats"]["2"]["online"], "guest disconnected")
    g.call("resume",ip,port)
    g.until(lambda s:s.get("network") == "connected" and s.get("round") == 1, "guest resumed")
    record(h,g,"06-resumed")
    after = g.state["layers"]
    for k in ["view_ids","queue","ended","choice_revision"]:
        assert before[k] == after[k], (k,before,after)
    finish_choice(second)
    for w in [h,g]:
        w.until(lambda s:s.get("round") == 2 and s["stage"]=="planning","next round")
    record(h,g,"07-round2")
    assert h.state["enemy_phases"]==1
    for w in [h,g]:
        assert not w.state["queue"] and not w.state["your_turn_ended"]
        assert [(i["slot"],i["card"],i["sequence"],i["state"]) for i in w.state["last_queue"]] == [
            (first.state["slot"],a,1,"已结算"),(second.state["slot"],b,2,"已结算")]
        now = w.state["layers"]["view_ids"]
        old = [i for i in initial[w.role] if i not in [a,b]]
        assert now[:len(old)] == old and len(now)==len(old)+4
    st = second if any(c[2]=="ready" for c in second.state["hand"]) else first
    prior = st.state["layers"]["view_ids"]
    card = play(st,drag=True)
    record(h,g,"08-round2-play")
    assert h.state["layers"]["seq"]==3
    assert st.state["layers"]["view_ids"] == [i for i in prior if i!=card]


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("project",type=Path)
    ap.add_argument("out",type=Path)
    ap.add_argument("--engine",type=Path,default=Path("D:/你的世界/Godot_v4.5-stable_win64.exe"))
    ap.add_argument("--reverse",action="store_true")
    ap.add_argument("--ip",required=True,help="IPv4 listed in the game host interface picker")
    ap.add_argument("--case",choices=["fixed","ai","domain","layout","empty","reward","overflow","overflow-no-shake","overflow-150","attack","attack-v22","attack-tall","attack-no-shake"],default="fixed")
    args=ap.parse_args()
    project=args.project.resolve()
    if project == HERE.parent.parent / "godot":
        ap.error("Supply an isolated copy of the source project")
    out=args.out.resolve()
    out.mkdir(parents=True,exist_ok=False)
    test=project/"HandQA"
    test.mkdir(exist_ok=True)
    for src in [HERE/"HandPeer.gd", HERE.parent/"maptype_qa/LanViewport.gd"]:
        if not (test/src.name).exists() or src.read_bytes() != (test/src.name).read_bytes():
            dest = test / (src.name + "." + str(os.getpid()))
            shutil.copyfile(src,dest)
            for attempt in range(20):
                try:
                    dest.replace(test/src.name)
                    break
                except PermissionError:
                    if (test/src.name).exists() and src.read_bytes() == (test/src.name).read_bytes():
                        dest.unlink()
                        break
                    if attempt == 19: raise
                    time.sleep(0.1)
    temp=Path(tempfile.mkdtemp(prefix="hand-lan-"))
    with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as sock:
        sock.bind((args.ip,0))
        port=sock.getsockname()[1]
    peers=[]
    try:
        for role in ["host","guest"]:
            peers.append(Peer(role,args.engine,project,temp,out))
        h,g=peers
        print("PAIR",project,port,h.proc.pid,g.proc.pid,flush=True)
        room(h,g,args.ip,port)
        if args.case == "fixed":
            fixed(h,g,args.ip,port,args.reverse)
        else:
            run_branch(args.case,h,g,record)
        print("PASS",out,flush=True)
    except Exception:
        for w in peers:
            if w.state:
                try: w.call("shot","stopped")
                except Exception: pass
        raise
    finally:
        for w in reversed(peers):w.close()


if __name__=="__main__":
    main()
