"""Platinum credits on two real LAN clients. Android mode drives only Windows."""
import argparse
from datetime import datetime
import json
from pathlib import Path
import subprocess
import tempfile
import time

from run_lan import HERE, Window, digest


class CreditWindow(Window):
    def __init__(self, role, exe, work, evidence):
        self.role = role
        self.work = work / role
        self.work.mkdir()
        self.index = 0
        self.state = {}
        self.audit = (evidence / (role + ".jsonl")).open("w", encoding="utf-8")
        self.engine = (work / (role + ".console")).open("wb")
        args = [str(exe), "--single-window", "--resolution", "1440x828", "--position", "-3600,80",
                "--audio-driver", "Dummy", "--max-fps", "40", "--log-file", str(evidence / (role + ".log")),
                "--script", str(HERE / "CreditsViewport.gd"), "--", str(self.work), str(evidence), role]
        self.proc = subprocess.Popen(args, cwd=self.work, stdout=self.engine, stderr=subprocess.STDOUT,
                                     creationflags=subprocess.CREATE_NO_WINDOW)


def write(path, data):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    tmp.replace(path)


def run(exe, apk, ip, port, out):
    out.mkdir(parents=True, exist_ok=False)
    work = Path(tempfile.mkdtemp(prefix="platinum-credit-pair-"))
    clients = []
    report = dict(start=datetime.now().astimezone().isoformat(), exe=str(exe), exe_sha256=digest(exe),
                  offered_apk=str(apk) if apk else None, offered_apk_sha256=digest(apk) if apk else None,
                  work=str(work), ip=ip, port=port, seed=4, results=[])
    write(out / "run.json", report)

    def stage(name, text):
        print(name, text, flush=True)
        write(out / "stage.json", dict(stage=name, instruction=text, ip=ip, port=port))

    def wait(w, test, label, timeout=55):
        end = time.monotonic() + timeout if timeout is not None else None
        while not test(w.state):
            if any(s.get("ai") or not s.get("online") for s in w.state.get("seats", {}).values()):
                raise RuntimeError("对端掉线或 AI 接管")
            if end is not None and time.monotonic() >= end:
                raise TimeoutError(f"{w.role}: {label}, state={w.state.get('stage')}, pending={w.state.get('pending')}, modal={w.state.get('modal')}, receipt={w.state.get('receipt')}")
            w.call("read")

    def deploy(w):
        wait(w, lambda s: s.get("stage") == "setup", "首发面板")
        if not {"白金","克洛丝"} <= {c["name"] for c in w.state["setup"]}:
            raise RuntimeError(f"固定种子首发不符：{w.state['setup']}")
        for name in ("白金", "克洛丝"):
            w.call("operator", name)
        if len(w.state["picked"]) != 2:
            raise RuntimeError("两名首发未被选中")
        w.call("button", "开始挑战")

    try:
        stage("room", "建立独立测试房间")
        host = CreditWindow("host", exe, work, out)
        clients.append(host)
        guest = None
        if not apk:
            guest = CreditWindow("guest", exe, work, out)
            clients.append(guest)
        for w in clients:
            w.call("read")
            if w.state["editor"] or w.state["pid"] != w.proc.pid:
                raise RuntimeError("预期独立导出 EXE 进程")
            w.call("button", "局域网合作")
            w.call("credits-form", "NorthPlatinum" if w is host else "SouthPlatinum", ip, port)
        host.call("button", "创建房间")
        wait(host, lambda s: s.get("stage") == "lobby", "开房")
        stage("join", "来宾通过局域网 IP 加入，确认默认八人队。")
        if guest:
            guest.call("button", "连接")
            wait(guest, lambda s: len(s.get("seats", {})) == 2, "加入")
            guest.call("button", "确认本席编队")
        host.call("button", "确认本席编队")
        wait(host, lambda s: s.get("start_enabled") and len(s["seats"]) == 2, "两席确认", None if apk else 55)
        report.update(version=host.state["version"], protocol=host.state["protocol"],
                      transport=host.state["transport"], seats=host.state["seats"],
                      pids={w.role:w.proc.pid for w in clients})
        if report["protocol"] != 6 or report["transport"] != "ENetMultiplayerPeer":
            raise RuntimeError("需要 ENet 协议 6")
        host.call("credits-start")
        stage("deploy", "来宾选白金、克洛丝并点开始挑战。")
        for w in clients:
            deploy(w)
        wait(host, lambda s: s.get("stage") == "planning", "两席首发", 900 if apk else 55)
        if sorted(c[0] for c in host.state["fronts"] if c[0].endswith("/platinum")) != ["1/platinum","2/platinum"]:
            raise RuntimeError("未部署两席白金")
        # A stage is complete only when both viewports have supplied their actual frame.
        for slot in (1, 2):
            for kind in ("ability_banner", "kill", "s_activation"):
                label = f"seat{slot}-{kind}"
                owner = host if slot == 1 else guest
                if apk:
                    marker = out / ("ready-" + label)
                    stage("arm-" + label, f"启动 Android 连续截帧 capture --label {label}，首帧到达后自动放行。")
                    wait(host, lambda _: marker.is_file(), "来宾开始取证", 900)
                for w in clients:
                    w.call("arm", slot, kind)
                host.call("fixture", slot, kind)
                fixture = host.state["fixture"]
                action = "点击攻击，再点白金所在房间中 1 HP 的机动巡查员" if kind == "kill" else "在升级分配窗点白金"
                stage("play-" + label, f"{slot}号席{action}。两端取演出清晰帧。")
                if owner:
                    if kind == "kill":
                        wait(owner, lambda s: s.get("pending") == "action", "调度白金")
                        owner.call("button", "攻击")
                        wait(owner, lambda s: s.get("pending") == "attackTarget", "等待目标")
                        owner.call("target", fixture["uid"])
                    else:
                        wait(owner, lambda s: bool(s.get("upgrades")), "升级分配")
                        owner.call("operator", "白金")
                seen = {}
                for w in clients:
                    wait(w, lambda s: bool(s.get("receipt")), label, 900 if apk else 55)
                    receipt = w.state["receipt"]
                    if receipt.get("save_error") != 0:
                        raise RuntimeError(str(receipt))
                    seen[w.role] = dict(**receipt, sha256=digest(out / receipt["file"]))
                if guest and any(seen["host"][key] != seen["guest"][key] for key in
                                 ("event_id", "credit", "actor", "target", "title", "text", "kind")):
                    raise RuntimeError("两端事件或实际显示的署名不同")
                host.call("read")
                outcome = host.state["outcome"]
                if kind == "kill":
                    if outcome["target_present"] or seen["host"]["target"]["uid"] != fixture["uid"]:
                        raise RuntimeError("未击败夹具目标")
                elif not outcome["a5" if kind == "s_activation" else "a2"]:
                    raise RuntimeError("升级效果未在权威引擎中激活")
                if apk:
                    frame = out / ("android-" + label + ".png")
                    inspect = "核对标识、能力名、白金激活说明及底部唯一的完整署名" if kind == "s_activation" else "核对角色和完整署名"
                    stage("capture-" + label, f"{inspect}（{seen['host']['text']}），用 select 提交原始清晰帧。")
                    wait(host, lambda _: frame.is_file() and frame.stat().st_size > 0, "Android 取证", 900)
                    selection = out / ("selection-" + label + ".json")
                    chosen = json.loads(selection.read_text(encoding="utf-8"))
                    installed = json.loads((out / "installed-apk.json").read_text(encoding="utf-8"))
                    frame_hash = digest(frame)
                    if chosen["sha256"] != frame_hash or installed["sha256"] != report["offered_apk_sha256"]:
                        raise RuntimeError("Android 原始帧或已装 APK 与配对回执不符")
                    seen["android"] = dict(file=frame.name, sha256=frame_hash, source="常规 APK 原始帧，人工核对署名",
                                           installed_apk=installed["sha256"], selection=selection.name)
                report["results"].append(dict(slot=slot, kind=kind, fixture=fixture, outcome=outcome, views=seen))
                write(out / "run.json", report)
        if digest(exe) != report["exe_sha256"] or (apk and digest(apk) != report["offered_apk_sha256"]):
            raise RuntimeError("运行期间成品文件发生变化")
        for w in clients:
            w.call("finish")
        report["end"] = datetime.now().astimezone().isoformat()
        stage("done", "六项演出取证完成")
    except BaseException as exc:
        report["error"] = str(exc)
        stage("interrupted", str(exc))
        raise
    finally:
        write(out / "run.json", report)
        for w in reversed(clients):
            w.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--exe", required=True, type=Path)
    parser.add_argument("--apk", type=Path, help="Android 手动来宾模式。记录提供的 APK，不访问设备")
    parser.add_argument("--ip", required=True, help="Windows 绑定的具体 IPv4 地址")
    parser.add_argument("--port", type=int, default=31947)
    parser.add_argument("--out", required=True, type=Path, help="新建证据目录")
    opts = parser.parse_args()
    run(opts.exe.resolve(strict=True), opts.apk.resolve(strict=True) if opts.apk else None,
        opts.ip, opts.port, opts.out.resolve())
