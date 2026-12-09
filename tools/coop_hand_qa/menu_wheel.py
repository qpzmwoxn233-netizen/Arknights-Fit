"""Run after snapshot.py godot NEW_DIRECTORY. Uses Windows Godot 4.5 and the player-31 ENet fixture."""
import argparse
from contextlib import ExitStack
from datetime import datetime
import json
from pathlib import Path
import shutil
import socket
import tempfile
import time

from pair import HERE, Peer
from snapshot import digest


def put(path, data):
    path.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf8")


def shot(peer, name):
    return peer.call("shot", name)


def room(host, guest, ip, port):
    for peer, nick in [(host, "North"), (guest, "South")]:
        assert peer.call("read")["screen"] == "menu"
        peer.call("button", "局域网合作")
        peer.call("form", nick, ip, port, 2, 0)
    host.call("button", "创建房间")
    host.until(lambda s: s.get("stage") == "lobby", "创建")
    guest.call("button", "连接")
    for peer in [guest, host]:
        peer.until(lambda s: s.get("seats") == 2, "两真人席位")
        assert peer.state["transport"] == "ENetMultiplayerPeer"
        peer.call("button", "确认本席编队")
    host.until(lambda s: s["start_enabled"], "编队确认")
    host.call("named", "CoopStartGame")
    for peer in [host, guest]:
        peer.until(lambda s: s.get("stage") == "setup", "部署")
        if peer is guest:
            peer.call("size", 960, 540)
        for unit in peer.state["setup"][:2]:
            peer.call("operator", unit["name"])
        peer.call("button", "开始挑战")
    for peer in [host, guest]:
        peer.until(lambda s: s.get("stage") == "planning", "开战")


def inspect_reader(peer, name, checks, touch=False):
    # Preserve the same turn and a nonempty moveTarget when exercising a selected action.
    baseline = shot(peer, name + "-battle")
    solo = baseline["screen"] == "battle"

    def check(label, ok):
        checks[name + "/" + label] = bool(ok)

    def stable(state):
        return (state["board"] == baseline["board"]
                and state.get("requests") == baseline.get("requests")
                and state.get("turn_id") == baseline.get("turn_id"))

    def wheel(pane, direction, count=1):
        state = peer.call("wheel", pane, direction, count)
        samples = state["input"]["samples"]
        checks.setdefault(name + "/逐格地图和行动", True)
        checks[name + "/逐格地图和行动"] &= stable(state) and all(b == baseline["board"] for b in samples)
        return state

    peer.call("named", "PauseBattle")
    menu = shot(peer, name + "-menu")
    labels = menu["menu_text"]
    if solo:
        check("单人冻结", "已暂停" in labels and menu["paused"] and menu["time_scale"] == 0)
    else:
        check("联机菜单", {"局内菜单", "联机回合继续计时"} <= set(labels)
              and any("LIVE" in label for label in labels)
              and not any(old in label for old in ("已暂停", "FROZEN", "PAUSED", "HALT") for label in labels)
              and not menu["paused"])
    peer.call("pause_button", "图鉴")
    peer.call("archive", "白金")
    before = shot(peer, name + "-before")
    page = before["reader"]
    check("白金页首", page["key"] == "platinum" and page["right"][0] == 0 and stable(before))
    first = wheel("right", "down")
    shot(peer, name + "-one")
    check("正文中央单格", first["input"]["over_map"] and first["reader"]["right"][0] > 0
          and first["reader"]["list"] == page["list"])
    top = wheel("right", "up", 2)
    check("反向滚回及越过页首", top["reader"]["right"][0] == 0)
    for _ in range(5):
        bottom = wheel("right", "down", 8)
        value, length, total = bottom["reader"]["right"]
        if value + length >= total - 1:
            break
    tail = shot(peer, name + "-tail")["reader"]
    x, y, width, height = tail["clip_px"]
    lx, ly, lw, lh = tail["last_px"]
    check("末行完整可见", total > length and value + length >= total - 1
          and "本队前线干员共享升级区" in tail["last"] and x-1 <= lx and lx+lw <= x+width+1
          and y-1 <= ly and ly+lh <= y+height+1)
    extra = wheel("right", "down")
    check("末尾额外一格", extra["reader"]["right"] == tail["right"] and extra["reader"]["list"] == page["list"])
    value, length, total = page["list"]
    if total > length:
        separate = wheel("list", "up" if value else "down")["reader"]
        check("名单单独滚动", separate["list"] != page["list"] and separate["right"] == tail["right"])
    if touch:
        reset = wheel("right", "up", 8)
        drag = peer.call("swipe", "right")
        shot(peer, name + "-swipe")
        check("桌面触摸事件滑动", stable(drag) and drag["input"]["over_map"]
              and drag["reader"]["right"][0] > reset["reader"]["right"][0])
    peer.call("pause_button", "← 返回")
    peer.call("pause_button", "继续游戏")
    closed = shot(peer, name + "-return")
    check("关闭后原地图和行动", not closed["menu"] and not closed["paused"] and stable(closed))
    if not solo:
        check("同回合继续计时", closed["turn_id"] == baseline["turn_id"]
              and 0 < closed["remaining_ms"] < baseline["remaining_ms"])
    zoomed = peer.call("wheel", "map", "down", 1)
    shot(peer, name + "-map-wheel")
    check("裸地图可缩放", zoomed["input"]["over_map"] and zoomed["board"]["zoom"] < closed["board"]["zoom"]
          and zoomed["board"]["action"] == baseline["board"]["action"])


def finish_game(host, guest, checks):
    limit = time.monotonic() + 260
    selected = False
    while time.monotonic() < limit:
        state = host.call("read")
        if state["stage"] == "over":
            break
        if state["stage"] not in ("planning", "settlement") or state["current_slot"] not in (1, 2):
            continue
        peer = [host, guest][state["current_slot"]-1]
        s = peer.call("read")
        if s["seat"] != s["current_slot"] or s["stage"] not in ("planning", "settlement"):
            continue
        buttons = s["buttons"]
        ready = [card for card in s["hand"] if card[2] == "ready"]
        if s["can_stop_auto"]:
            peer.call("button", "停止托管")
        elif s["modal"] == "upgrade":
            peer.call("button", "全部分配给随机角色")
        elif not selected and peer is guest and "移行" in buttons:
            peer.call("named", "Action_move")
            peer.until(lambda r: r["board"]["action"] == "moveTarget", "来宾已选择移行")
            inspect_reader(peer, "guest-move", checks)
            selected = True
        elif "取消" in buttons:
            peer.call("button", "取消")
        elif "待机" in buttons:
            peer.call("button", "待机")
        elif s["phase"] == "discard" and s["hand"]:
            peer.call("hand", "first")
        elif not selected and peer is guest and ready:
            peer.call("hand", ready[0][0])
        elif "结束个人回合" in buttons:
            peer.call("button", "结束个人回合")
        elif "弃首张并结束本席出牌" in buttons:
            peer.call("button", "弃首张并结束本席出牌")
    checks["来宾有已选移行的复跑"] = selected
    for peer in (host, guest):
        peer.until(lambda s: s.get("stage") == "over" and bool(s.get("receipt")), "自然终局")
        shot(peer, "settlement")
    note = "本局合成玉由房主档案结算。"
    checks["来宾结算原文"] = note in guest.state["receipt"]
    checks["房主实际入账"] = any("实际入账" in text for text in host.state["receipt"])
    checks["双端同一结算"] = (host.state["round"] == guest.state["round"]
                         and host.state["core_hp"] == guest.state["core_hp"] == 0
                         and all(any("核心崩解" in t for t in w.state["receipt"]) for w in [host, guest]))


def run_case(args, project, output, mode):
    checks = {}
    profiles = Path(tempfile.mkdtemp(prefix="wheel-profiles-"))
    out = Path(tempfile.mkdtemp(prefix=mode + "-", dir=output))
    print(out, flush=True)
    with ExitStack() as stack:
        roles = ["host", "guest"] if mode == "coop" else ["solo"]
        peers = []
        for role in roles:
            w = Peer(role, args.engine, project, profiles, out, driver="MenuWheel")
            peers.append(w)
            stack.callback(w.close)
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            sock.bind((args.ip if mode == "coop" else "127.0.0.1", 0))
            port = sock.getsockname()[1]
        put(out / "session.json", {"started":datetime.now().astimezone().isoformat(),
            "ip":args.ip, "port":port, "pids":[w.proc.pid for w in peers], "argv":[w.proc.args for w in peers],
            "driver_sha256":{p.name:digest(p) for p in driver_files()}})
        try:
            if mode == "coop":
                host, guest = peers
                room(host, guest, args.ip, port)
                inspect_reader(guest, "guest-watch", checks, touch=True)
                inspect_reader(host, "host-wide", checks)
                finish_game(host, guest, checks)
            else:
                w.call("solo")
                inspect_reader(w, "solo-wide", checks)
        finally:
            put(out / "checks.json", checks)
    failures = [name for name, passed in checks.items() if not passed]
    if failures:
        raise AssertionError(failures)


def driver_files():
    return [Path(__file__), HERE / "MenuWheel.gd", HERE / "pair.py",
            HERE.parent / "maptype_qa" / "LanViewport.gd", HERE.parent / "maptype_qa" / "run_lan.py"]


def verify_sources(src, snap, hashes):
    paths = {"project.godot", "export_presets.cfg"}
    for folder in ("Scripts", "Scenes", "Assets"):
        paths.update(p.relative_to(src).as_posix() for p in (src/folder).rglob("*") if p.is_file())
    if paths != set(hashes):
        raise RuntimeError("主工程输入清单已变更，请重新取样")
    for name, expected in hashes.items():
        if any(digest(folder / name) != expected for folder in [src, snap]):
            raise RuntimeError(f"主工程与快照不同，请重新取样：{name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshot", type=Path, help="new evidence directory produced by snapshot.py")
    parser.add_argument("--engine", type=Path, default=Path("D:/你的世界/Godot_v4.5-stable_win64.exe"))
    parser.add_argument("--ip", required=True, help="host adapter IPv4 from the lobby")
    parser.add_argument("--case", choices=["all", "coop", "solo"], default="all")
    args = parser.parse_args()
    output = args.snapshot.resolve()
    source = json.loads((output / "source.json").read_text(encoding="utf8"))
    project = Path(source["path"]).resolve()
    live = HERE.parent.parent / "godot"
    if project == live or not project.is_relative_to(Path(tempfile.gettempdir()).resolve()):
        raise ValueError("夹具只安装到新取样的临时工程")
    verify_sources(live, project, source["files"])
    folder = project / "HandQA"
    folder.mkdir(exist_ok=True)
    for path in driver_files():
        if path.suffix == ".gd":
            shutil.copyfile(path, folder/path.name)
    for mode in (["coop","solo"] if args.case == "all" else [args.case]):
        run_case(args, project, output, mode)
    verify_sources(live, project, source["files"])


if __name__ == "__main__":
    main()
