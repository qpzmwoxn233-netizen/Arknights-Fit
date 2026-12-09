"""Two independent game windows, real ENet. Run with Python 3 from any directory."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time
from datetime import datetime


HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
PASS = "弃首张并结束本席出牌"


class Window:
    def __init__(self, role, exe, project, work, evidence):
        self.role = role
        self.work = work / role
        self.work.mkdir()
        self.index = 0
        self.state = {}
        self.audit = (evidence / (role + ".jsonl")).open("w", encoding="utf-8")
        self.engine = (evidence / (role + ".console")).open("wb")
        args = [str(exe)]
        if project:
            args.extend(["--path", str(project)])
        args.extend(["--single-window", "--resolution", "1440x828", "--position", "-3600,80",
                     "--audio-driver", "Dummy", "--max-fps", "40", "--log-file",
                     str(evidence / (role + ".log")), "--script", str(HERE / "LanViewport.gd"),
                     "--", str(self.work), str(evidence), role])
        self.proc = subprocess.Popen(args, cwd=self.work, stdout=self.engine, stderr=subprocess.STDOUT,
                                     creationflags=subprocess.CREATE_NO_WINDOW)

    def call(self, *args):
        prefix = self.work / f"{self.index:04}"
        self.index += 1
        tmp = prefix.with_suffix(".tmpcmd")
        tmp.write_text(json.dumps(args, ensure_ascii=False), encoding="utf-8")
        tmp.replace(prefix.with_suffix(".cmd"))
        if args[0] == "quit":
            return
        path = prefix.with_suffix(".json")
        end = time.monotonic() + (100 if self.index == 1 else 35)
        while True:
            try:
                reply = path.read_text(encoding="utf-8")
                if reply:
                    self.state = json.loads(reply)
                    break
            except (FileNotFoundError, PermissionError):
                pass
            if self.proc.poll() is not None or time.monotonic() > end:
                raise RuntimeError(f"{self.role} {args} 无响应，退出码 {self.proc.poll()}")
            time.sleep(0.05)
        row = dict(time=datetime.now().isoformat(timespec="milliseconds"), command=args, **self.state)
        self.audit.write(json.dumps(row, ensure_ascii=False) + "\n")
        self.audit.flush()
        if self.state["error"]:
            raise AssertionError(f"{self.role} {args} {self.state['error']}")
        return self.state

    def until(self, pred, description, timeout=15):
        end = time.monotonic() + timeout
        while not pred(self.state):
            if time.monotonic() > end:
                raise AssertionError(f"{self.role} {description}")
            self.call("read")

    def close(self):
        try:
            if self.proc.poll() is None:
                self.call("quit")
                self.proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            self.proc.terminate()
            self.proc.wait(timeout=5)
        self.engine.close()
        self.audit.close()


def shot(w, name):
    w.call("shot", name)


def ledger(w, region, completed, progress):
    def exact(s):
        t = s["tasks"][str(region)]
        return (t["completed"] == completed and t["progress"] == progress and
                f"可重复 · 第 {completed+1} 次" in t["labels"] and f"{progress} / 2" in t["labels"])
    w.until(exact, f"任务卡 {region=} {completed=} {progress=}")


def wait_for_award(w, nick, slot):
    w.until(lambda s: f"等待 {nick}（席位 {slot}） 分配升级牌" in s["action"] and
            s["allocators"] == [slot] and not s["modal"], "旁观席等待归属")


def occupy(w, region):
    w.until(lambda s: s["pending"] == "action" and "占领" in s["action"], "占领按钮")
    w.call("button", "占领")
    w.until(lambda s: s["pending"] == "occupyTarget", "任务选择")
    w.call("task", region)


def queue_ids(s):
    return [item["sequence"] for item in s["queue"]]


def play(w, name):
    assert any(c[0] == name and c[2] == "ready" for c in w.state["hand"]), (name, w.state["hand"])
    w.call("hand", name)


def room(host, guest, ip, port, ai):
    for w, nick in [(host, "North"), (guest, "South")]:
        w.call("read")
        w.call("button", "局域网合作")
        w.until(lambda s: s["screen"] == "coop", "主菜单进入联机")
        w.call("form", nick, ip, port, 3 if ai else 2, int(ai))
    host.call("button", "创建房间")
    host.until(lambda s: s.get("stage") == "lobby", "监听")
    guest.call("button", "连接")
    for w in (host, guest):
        w.until(lambda s: len(s.get("seats", {})) == (3 if ai else 2), "双端入房")
        assert w.state["transport"] == "ENetMultiplayerPeer" and w.state["address"] == ip
        assert w.state["pid"] == w.proc.pid
    assert host.proc.pid != guest.proc.pid
    if ai:
        assert all(w.state["seats"]["3"]["ai"] for w in (host, guest))
    for w in (guest, host):
        w.call("button", "确认本席编队")
    for w in (host, guest):
        w.until(lambda s: all(t["roster_ready"] for t in s["seats"].values()), "各席确认自己的编队")
        assert len(set(w.state["roster"])) == 8
        shot(w, "lobby")
    assert host.state["start_enabled"]
    if ai:
        host.call("named", "CoopStartGame")
    else:
        host.call("start")
    for w, first in [(host, "白金"), (guest, "玫兰莎")]:
        w.until(lambda s: s.get("stage") == "setup", "首发选择")
        assert "切尔诺伯格" in w.state["level_name"]
        names = [x["name"] for x in w.state["setup"]][:2] if ai else [first, "暗索"]
        for nick in names:
            w.call("operator", nick)
        assert len(w.state["picked"]) == 2
        w.call("button", "开始挑战")
    for w in (host, guest):
        w.until(lambda s: s.get("stage") == "planning" and s["round"] == 1, "实战第 1 轮")
        if ai:
            assert all(s["deployed"] for s in w.state["seats"].values())
            assert sorted(c[1] for c in w.state["fronts"]) == [1,1,2,2,3,3]
            shot(w, "ai-deployed")


def awakening(h, g):
    for w in (h,g):
        ledger(w,1,0,0)
    shot(g,"initial")
    play(g,"♠2")
    occupy(g,1)
    ledger(g,1,0,1)
    shot(g,"first-progress")
    occupy(g,1)
    g.until(lambda s: s["modal"] == "upgrade" and len(s["upgrades"]) == 3, "来宾三张升级牌")
    wait_for_award(h,"South",2)
    h.call("locator","teammate")
    for w in (h,g):
        ledger(w,1,1,0)
        shot(w,"guest-reward")
    play(h,"♠3")
    h.until(lambda s: queue_ids(s) == [1,2] and all(c[2] == "disabled" for c in s["hand"]), "两张 FIFO 入队且房主卡手")
    assert PASS not in h.state["action"] and h.state["end_enabled"] and not h.state["may_pass"]
    before = h.state
    h.call("hand","first")
    assert h.state["hand"] == before["hand"] and h.state["full_log"] == before["full_log"]
    assert h.state["requests_sent"] == before["requests_sent"]
    assert not h.state["your_turn_ended"] and queue_ids(h.state) == [1,2]
    shot(h,"busy-card-click")
    h.call("button","结束出牌")
    h.until(lambda s: s["your_turn_ended"] and s["end"] == "本席已结束出牌", "忙时先结束")
    assert h.state["enemy_phases"] == 0
    shot(h,"ended-wait")
    for n, nick in enumerate(["玫兰莎","暗索","玫兰莎"]):
        wait_for_award(h,"South",2)
        if n == 2:
            shot(h,"guest-last-wait")
        g.call("operator",nick)
        g.until(lambda s: len(s["upgrades"]) == 2-n,"来宾逐张分配")
    h.until(lambda s: not s["allocators"] and s["pending"] == "action", "恢复房主队首")
    assert not any("分配升级牌" in a for a in h.state["action"])
    h.call("locator","platinum")
    occupy(h,0)
    ledger(h,0,0,1)
    occupy(h,0)
    h.until(lambda s: s["modal"] == "upgrade" and len(s["upgrades"]) == 3, "房主三张升级牌")
    wait_for_award(g,"North",1)
    g.call("locator","teammate")
    for w in (h,g):
        ledger(w,0,1,0)
        shot(w,"host-reward")
    for n,nick in enumerate(["白金","暗索","白金"]):
        wait_for_award(g,"North",1)
        if n == 2:
            shot(g,"host-last-wait")
        h.call("operator",nick)
        h.until(lambda s: len(s["upgrades"]) == 2-n,"房主逐张分配")
    g.until(lambda s: PASS in s["action"] and not s["allocators"] and not s["queue"],"队列结清恢复弃牌")
    assert g.state["round"] == 1 and g.state["may_pass"] and not g.state["your_turn_ended"]
    assert all(c[2]=="pass" for c in g.state["hand"])
    first_card = g.state["hand"][0][0]
    assert f"首张为 {first_card}，弃置后结束本席出牌" in g.state["action"], g.state["action"]
    assert not any("高亮" in label or "分配升级牌" in label for label in g.state["action"])
    shot(g,"idle-pass")
    h.call("read")
    assert h.state["enemy_phases"] == 0
    discarded = g.state["hand"][0][0]
    g.call("button",PASS)
    for w in (h,g):
        w.until(lambda s: s["round"] == 2 and s["stage"] == "planning", "敌方阶段结清")
        log = w.state["full_log"]
        assert sum(x == "—— 敌方回合 ——" for x in log) == 1
        indices = [next(i for i,x in enumerate(log) if key in x) for key in
                   ["#1】South 打出", "#2】North 打出", "North 结束本轮", "#1】South 结算完成",
                    "#2】North 结算完成", "South 弃置 " + discarded, "—— 敌方回合 ——"]]
        assert indices == sorted(indices)
        shot(w,"round-two")
    assert h.state["enemy_phases"] == 1
    g.call("locator","rope")
    play(g,"♠4")
    occupy(g,1)
    for w in (g,h):
        if w is h:
            h.call("locator","teammate")
        ledger(w,1,1,1)
        shot(w,"repeat-1-of-2")
    # A second legal occupation also tests the second completion, and a third allocation cycle.
    occupy(g,1)
    g.until(lambda s: len(s["upgrades"]) == 3, "第二次完成的三张奖励")
    wait_for_award(h,"South",2)
    for w in (h,g):
        ledger(w,1,2,0)
        shot(w,"repeat-complete")
    g.call("button","全部分配给随机角色")
    for w in (h,g):
        w.until(lambda s: not s["queue"] and not s["allocators"] and s["round"] == 2,"续推队列结清")
        ledger(w,1,2,0)
        shot(w,"repeat-settled")
    for w in (h,g):
        w.until(lambda s: s["fx"] and not any(s["fx"][field] for field in
                ("s_active","paused_for_cut_in","banner","banner_queue","s_queue","ability_tween_running")),
                "演出与能力横幅全部结束", timeout=45)
        ledger(w,1,2,0)
        shot(w,"repeat-map-after-fade")


def ai_round(h, g):
    for w in (h,g):
        own = next(c for c in w.state["fronts"] if c[1] == w.state["slot"])
        w.call("named", "FitTacticalMap")
        w.call("locator", own[0].split("/",1)[1])
        shot(w,"ai-own-locator")
    h.call("button","结束出牌")
    h.until(lambda s: s["your_turn_ended"] and s["round"] == 1, "三席房主先结束")
    assert h.state["enemy_phases"] == 0
    g.call("button","结束出牌")
    for w in (h,g):
        w.until(lambda s: s["round"] == 2 and s["stage"] == "planning", "三席共同进入第 2 轮", timeout=40)
        assert w.state["full_log"].count("—— 敌方回合 ——") == 1
        shot(w,"ai-round-two")
    assert h.state["enemy_phases"] == 1


def digest(p):
    with p.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def write_transcript(trace):
    entries = [json.loads(line) for line in trace.read_text(encoding="utf-8").splitlines()]
    last = entries[-1]
    lines = [f'{last["exe"]}  PID {last["pid"]}  editor={last["editor"]}',
             f'{last["version"]}  ENet 协议 {last["protocol"]}  {last["address"]}:{last["port"]}  席 {last["slot"]}',
             "", "各截图对应的本席界面"]
    for entry in entries:
        if entry["command"][0] != "shot":
            continue
        lines.append(f'{entry["time"]}  {entry["command"][1]}  {entry["stage"]}  第 {entry.get("round","—")} 轮')
        if "tasks" in entry:
            for task in entry["tasks"].values():
                lines.append(f'  {task["id"]}  {" · ".join(task["labels"])}')
            lines.append("  队列 " + str(queue_ids(entry)) + "  分配席 " + str(entry["allocators"]))
            lines.append("  手牌 " + "  ".join(f'{c[0]}#{c[1]}({c[2]})' for c in entry["hand"]))
            lines.append("  升级牌 " + "  ".join(f'{c[0]}#{c[1]}' for c in entry["upgrades"]))
            lines.append("  " + " / ".join(entry["action"]))
            lines.append("  " + entry["end"] + (" · 可用" if entry["end_enabled"] else " · 不可用"))
    lines.extend(["", "本席最终战报", *last["full_log"]])
    trace.with_name(trace.stem + "-record.txt").write_text("\n".join(lines)+"\n", encoding="utf-8")


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    group = ap.add_mutually_exclusive_group(required=True)
    group.add_argument("--engine", type=Path)
    group.add_argument("--exe", type=Path)
    ap.add_argument("--ip", required=True)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--awakening-only", action="store_true", help="仅复跑两席唤醒，含演出淡出后观察")
    args = ap.parse_args()
    exe = (args.engine or args.exe).resolve(strict=True)
    work = Path(tempfile.mkdtemp(prefix="maptype-lan-"))
    out = work / "evidence"
    out.mkdir()
    print(work, flush=True)
    stamp = dict(exe=str(exe), sha256=digest(exe), project=str(ROOT/"godot") if args.engine else None,
                 start=datetime.now().isoformat(), ip=args.ip, rooms=[])
    for ai in ([False] if args.awakening_only else [False, True]):
        with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as reservation:
            reservation.bind((args.ip,0))
            port = reservation.getsockname()[1]
        assert port != 24687
        windows = []
        try:
            for role in ("host","guest"):
                windows.append(Window(("ai-" if ai else "")+role,exe,stamp["project"],work,out))
            h,g = windows
            room(h,g,args.ip,port,ai)
            if ai:
                ai_round(h,g)
            else:
                awakening(h,g)
            stamp["rooms"].append(dict(ai=ai,port=port,pids=[h.proc.pid,g.proc.pid],
                                       protocol=h.state["protocol"],version=h.state["version"],editor=h.state["editor"]))
            assert all(w.state["editor"] == bool(args.engine) for w in windows)
            assert all(Path(w.state["exe"]).samefile(exe) for w in windows)
        except Exception:
            for w in windows:
                try:
                    shot(w, "interrupted")
                except Exception:
                    pass
            raise
        finally:
            for w in reversed(windows):
                w.close()
    assert stamp["sha256"] == digest(exe)
    for role in ("host","guest","ai-host","ai-guest"):
        trace = out / (role + ".jsonl")
        if trace.exists():
            write_transcript(trace)
    stamp["end"] = datetime.now().isoformat()
    (out/"run.json").write_text(json.dumps(stamp,ensure_ascii=False,indent=2),encoding="utf-8")
    shutil.copytree(out, args.out)
    print(args.out, flush=True)


if __name__ == "__main__":
    main()
