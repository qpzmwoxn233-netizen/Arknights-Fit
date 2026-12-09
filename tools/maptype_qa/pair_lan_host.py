"""Windows host only. A normal Android client supplies seat 2. No ADB access."""
import argparse
import json
from pathlib import Path
import tempfile
import time
from datetime import datetime

from run_lan import ROOT, Window, digest, ledger, occupy, play, queue_ids, shot, wait_for_award, write_transcript


def run(exe, ip, port, out, project=None, wait_guest_capture=False):
    out.mkdir(parents=True, exist_ok=False)
    work = Path(tempfile.mkdtemp(prefix="maptype-android-peer-"))
    h = Window("host", exe, project, work, out)
    started = datetime.now().isoformat()
    original_hash = digest(exe)
    phase = ""

    def stage(key, message):
        nonlocal phase
        phase = key
        status = dict(stage=key, instruction=message, bind=ip, port=port,
                      host_pid=h.proc.pid, time=datetime.now().isoformat())
        tmp = out / "stage.tmp"
        tmp.write_text(json.dumps(status, ensure_ascii=False, indent=2), encoding="utf-8")
        tmp.replace(out / "stage.json")
        print(key, message, flush=True)

    def wait(pred):
        # Human-paced. Detect a closed window or a lost guest instead of advancing.
        while not pred(h.state):
            if h.proc.poll() is not None:
                raise RuntimeError("Windows 房主窗口已退出")
            if any(s.get("takeover") or not s.get("online") for s in h.state.get("seats", {}).values()):
                raise RuntimeError("来宾已断开，本次配对中止")
            time.sleep(1)
            h.call("read")

    def gate(key, message):
        stage(key, message)
        token = out / "continue.txt"
        while True:
            if token.exists() and token.read_text(encoding="utf-8-sig").strip() == key:
                token.unlink()
                return
            if h.proc.poll() is not None:
                raise RuntimeError("Windows 房主窗口已退出")
            time.sleep(0.5)

    try:
        h.call("read")
        assert h.state["editor"] == bool(project)
        h.call("button", "局域网合作")
        h.call("form", "North", ip, port, 2, 0)
        h.call("button", "创建房间")
        h.until(lambda s: s.get("stage") == "lobby", "房主监听")
        if wait_guest_capture:
            shot(h, "waiting-for-guest")
        stage("join", "来宾输入 Windows 局域网 IPv4、端口和昵称，入房并确认默认八人队。")
        wait(lambda s: len(s.get("seats", {})) == 2 and s["seats"]["2"]["roster_ready"])
        guest = h.state["seats"]["2"]["name"]
        assert not h.state["seats"]["2"]["ai"]
        h.call("button","确认本席编队")
        shot(h,"lobby")
        h.call("start")
        h.until(lambda s: s.get("stage") == "setup","首发")
        h.call("operator","白金")
        h.call("operator","暗索")
        h.call("button","开始挑战")
        stage("deploy", "来宾选玫兰莎、暗索并开始挑战。截图 B 区唤醒第 1 次 0/2，稍候。")
        wait(lambda s: s.get("stage") == "planning")
        ledger(h,1,0,0)
        stage("first", "来宾打 ♠2，第一名干员占领 B 区唤醒，到 1/2 停手。")
        wait(lambda s: s["tasks"]["1"]["progress"] == 1)
        h.call("locator","teammate")
        shot(h,"first-progress")
        stage("second", "来宾截第 1 次 1/2，第二名干员也占领唤醒，停在三张奖励窗。")
        wait(lambda s: s["allocators"] == [2])
        wait_for_award(h,guest,2)
        ledger(h,1,1,0)
        shot(h,"guest-reward")
        play(h,"♠3")
        h.until(lambda s: queue_ids(s)==[1,2] and all(c[2]=="disabled" for c in s["hand"]), "忙时卡手")
        before = h.state
        assert not before["may_pass"] and before["end_enabled"] and "弃首张并结束本席出牌" not in before["action"]
        h.call("hand","first")
        assert h.state["hand"] == before["hand"] and h.state["requests_sent"] == before["requests_sent"]
        assert h.state["full_log"] == before["full_log"] and queue_ids(h.state) == [1,2]
        shot(h,"busy-card-click")
        h.call("button","结束出牌")
        h.until(lambda s: s["your_turn_ended"] and s["enemy_phases"] == 0, "本席先结束")
        shot(h,"ended-wait")
        gate("guest-one-left", "来宾截三张奖励，逐张分给玫兰莎、暗索，剩最后一张时截图并写继续标记 guest-one-left。")
        wait_for_award(h,guest,2)
        shot(h,"guest-last-wait")
        stage("finish-guest", "来宾把最后一张给玫兰莎。稍候，等待房主领奖。")
        wait(lambda s: not s["allocators"] and s["pending"] == "action")
        shot(h,"guest-settled")
        if wait_guest_capture:
            gate("guest-cleared", "来宾截第 2 次 0/2 与队列等待提示，写 guest-cleared。")
        h.call("locator","platinum")
        occupy(h,0)
        ledger(h,0,0,1)
        occupy(h,0)
        h.until(lambda s: len(s["upgrades"]) == 3, "房主领奖")
        shot(h,"host-reward")
        for remaining,nick in [(2,"白金"),(1,"暗索")]:
            h.call("operator",nick)
            h.until(lambda s: len(s["upgrades"]) == remaining, "本张分配已结清")
        shot(h,"host-last-card")
        gate("host-one-left", "来宾截图「等待 North（席位 1）分配升级牌」，写继续标记 host-one-left 后房主分最后一张。")
        h.call("operator","白金")
        h.until(lambda s: not s["queue"] and not s["allocators"] and s["round"] == 1, "房主奖励结清")
        assert h.state["enemy_phases"] == 0
        shot(h,"queue-empty")
        stage("idle-pass", "来宾截等待消失与「弃首张并结束本席出牌」，再点该按钮。")
        wait(lambda s: s["round"] == 2 and s["stage"] == "planning")
        assert h.state["enemy_phases"] == 1 and h.state["full_log"].count("—— 敌方回合 ——") == 1
        shot(h,"round-two")
        stage("repeat", "来宾截图战报，打 ♠4，第一名干员占领 B 区唤醒后停手。")
        wait(lambda s: s["tasks"]["1"]["completed"] == 1 and s["tasks"]["1"]["progress"] == 1)
        h.call("locator","teammate")
        ledger(h,1,1,1)
        shot(h,"repeat-1-of-2")
        stage("repeat-again", "来宾截第 2 次 1/2，第二名干员也占领唤醒，停在奖励窗。")
        wait(lambda s: s["allocators"] == [2])
        ledger(h,1,2,0)
        shot(h,"repeat-complete")
        if wait_guest_capture:
            gate("repeat-one-left", "来宾逐张分前两张，截剩最后一张后写 repeat-one-left。")
            h.call("read")
            wait_for_award(h,guest,2)
            shot(h,"repeat-last-wait")
        stage("finish-repeat","来宾分完剩余升级牌。")
        wait(lambda s: not s["allocators"] and not s["queue"])
        if wait_guest_capture:
            ledger(h,1,2,0)
            assert h.state["round"] == 2 and h.state["enemy_phases"] == 1
            assert not any("分配升级牌" in msg for msg in h.state["action"])
            assert h.state["full_log"].count("【合作队列 #3】%s 结算完成。" % guest) == 1
            h.call("read")
            h.until(lambda s: not s["s_cut_in_showing"], "S 级演出结束，战场可见")
            shot(h,"repeat-settled")
            gate("settled", "来宾截 B 区第 3 次 0/2 后写继续标记 settled。")
        assert original_hash == digest(exe)
        write_transcript(out/"host.jsonl")
        result = dict(exe=str(exe), sha256=original_hash, editor=h.state["editor"], version=h.state["version"], protocol=h.state["protocol"],
                      start=started, end=datetime.now().isoformat(), guest=guest, host_pid=h.proc.pid,
                      bind=ip,port=port,transport=h.state["transport"],guest_platform="由来宾独立记录")
        (out/"run.json").write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding="utf-8")
        stage("done","房主取证完成，Android 侧截图与版本由来宾记录。")
    except BaseException as exc:
        stage("interrupted",f"{phase} 阶段中止。{exc}")
        raise
    finally:
        h.close()


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    group = p.add_mutually_exclusive_group(required=True)
    group.add_argument("--exe", type=Path)
    group.add_argument("--engine", type=Path, help="仅用于 Windows 工程预演")
    p.add_argument("--ip", default="0.0.0.0")
    p.add_argument("--port", type=int, default=28649)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--wait-guest-capture", action="store_true", help="结清后等来宾截图，再关闭房主")
    args = p.parse_args()
    run((args.exe or args.engine).resolve(strict=True), args.ip, args.port, args.out.resolve(), ROOT/"godot" if args.engine else None, args.wait_guest_capture)
