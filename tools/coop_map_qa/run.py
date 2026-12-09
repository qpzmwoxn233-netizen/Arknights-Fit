"""Two independent rendered Godot processes on an imported copy of the project."""
import argparse
from contextlib import ExitStack
import json
from pathlib import Path
import shutil
import socket
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "coop_hand_qa"))
from pair import Peer


def enter(host, guest, ip, port):
    for peer, nick in ((host, "North"), (guest, "South")):
        peer.call("profile", nick)
        peer.call("button", "局域网合作")
        peer.call("form", nick, ip, port, 2, 0)
    host.call("button", "创建房间")
    host.until(lambda s: s["stage"] == "lobby", "lobby")
    guest.call("button", "连接")
    for peer in (guest, host):
        peer.until(lambda s: s["seats"] == 2, "two seats")
        peer.call("squad")
        peer.call("button", "确认本席编队")
    host.until(lambda s: s["ready"], "ready")
    host.call("start_seed")
    for peer in (host, guest):
        peer.until(lambda s: s["stage"] == "setup", "deployment")
        peer.call("operator", "旅骨")
        peer.call("operator", "玫兰莎")
        peer.call("button", "开始挑战")
    for peer in (host, guest):
        peer.until(lambda s: s["stage"] == "planning", "battle")
        assert peer.state["transport"] == "ENetMultiplayerPeer"


def slug_case(host, guest, scenario):
    # start, goal, owning seat, expected landing, initial distance (-1 = no target)
    start, goal, seat, landing, distance = {
        "slug": (5, 8, 2, 6, 3),
        "same": (6, 8, 1, 7, 2),
        "attack": (5, 6, 2, 5, 1),
        "locked": (3, 6, 1, 3, -1),
    }[scenario]
    host.call("arrange", "slug", start, goal, seat)
    for peer in (host, guest):
        peer.call("focus", landing)
        state = peer.call("shot", "slug-start")
        assert state["drawn"][f"e:{state['received'][0][0]}"] == [start, 1]
    initial = host.state["host"]["slugs"][0]
    assert initial["target"] == (f"{seat}/wayfarer" if distance >= 0 else "")
    assert initial["distance"] == distance and initial["facing"] == -1
    for peer in (host, guest):
        peer.until(lambda s: s.get("end_enabled",False), "owner can end turn")
        caption = next((s for s in peer.state["labels"] if s.startswith("弃首张并")), peer.state["end"])
        peer.call("button", caption)
    for peer in (host, guest):
        peer.until(lambda s: s["round"] == 2, "enemy turn finished")
        state = peer.call("shot", "slug-finish")
        uid, pos, facing = state["received"][0]
        assert [pos["x"], pos["y"], facing] == [landing, 1, 1 if landing != start else -1]
        assert state["drawn"][f"e:{uid}"] == [landing, 1]
    final = host.state["host"]["slugs"][0]
    assert final["distance"] == distance - int(landing != start)
    assert len(host.state["host"]["moves"]) == int(landing != start)
    assert len(host.state["host"]["attacks"]) == int(scenario == "attack")


def engine_case(host, guest, header):
    host.call("arrange", "engine")
    for i, (peer, target, far) in enumerate(((host, 8, 9), (guest, 3, 2)), 1):
        peer.call("hand", "♥4")
        peer.until(lambda s: s["choice"] == "action", "dispatch")
        assert peer.state["actor"] == f"{i}/wayfarer"
        peer.call("named", "Action_tactic")
        peer.until(lambda s: s["choice"] == "tacticPick", "tactic buttons rendered")
        peer.call("named", "Tactic_a1")
        peer.until(lambda s: s["choice"] == "enginePlace", "engine selection")
        peer.call("focus", far)
        peer.call("cell", far)
        assert peer.state["hit"]["requests_after"] == peer.state["hit"]["requests_before"]
        peer.call("invalid_wire", far)
        host.call("read")
        host.until(lambda s: len(s["host"]["receipts"]) == 2*i-1, "invalid wire receipt")
        authority = host.state["host"]
        assert authority["receipts"][-1]["result"] and not authority["units"][f"{i}/wayfarer"]["used"]
        assert len([c for c in authority["units"].values() if "serial" in c]) == i-1
        peer.call("focus", target)
        state = peer.call("shot", f"engine-{i}-targets")
        assert [target,1] in state["highlights"] and [far,1] not in state["highlights"]
        assert state["headers"][f"{target},1"] == header
        assert state["targets"] == authority["targets"] and authority["actor"] == state["actor"] == f"{i}/wayfarer"
        peer.call("cell", target)
        key = f"{i}/floating_engine_{i}"
        for observer in (host, guest):
            observer.until(lambda s: key in s.get("units",{}), "engine committed and received")
            observer.call("focus", target)
            state = observer.call("shot", f"engine-{i}-placed")
            engine = state["units"][key]
            assert [engine["pos"]["x"],engine["pos"]["y"],engine["seat"],engine["serial"]] == [target,1,i,i]
            assert state["drawn"]["c:"+key] == [target,1] and state["units"][f"{i}/wayfarer"]["used"]
            assert [key,i,i,engine["pos"]] in state["received_engines"]
        receipt = host.state["host"]["receipts"][-1]
        assert receipt["slot"] == i and receipt["args"] == {"x":target,"y":1} and receipt["result"] == ""
        assert host.state["host"]["units"][key] == guest.state["units"][key]
        if i == 1 and host.state["current"]:
            host.until(lambda s: s["end_enabled"], "first personal turn settled")
            host.call("button", host.state["end"])
            guest.until(lambda s: s["current"] == 2 and s["end_enabled"], "guest personal turn")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("case", choices=["slug", "same", "attack", "locked", "engine"])
    parser.add_argument("--ip", required=True)
    parser.add_argument("--engine", type=Path, default=Path("D:/你的世界/Godot_v4.5-stable_win64.exe"))
    parser.add_argument("--before", action="store_true", help="expect the original movement label")
    args = parser.parse_args()
    project, out = args.project.resolve(), args.out.resolve()
    if project == HERE.parent.parent / "godot":
        parser.error("use an isolated imported project copy")
    out.mkdir(parents=True, exist_ok=False)
    drivers = project / "HandQA"
    drivers.mkdir(exist_ok=True)
    for src in (HERE / "MapPeer.gd", HERE.parent / "maptype_qa/LanViewport.gd"):
        dst = drivers / src.name
        if not dst.exists() or dst.read_bytes() != src.read_bytes():
            shutil.copyfile(src, dst)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.bind((args.ip, 0))
        port = sock.getsockname()[1]
    with tempfile.TemporaryDirectory(prefix="map-peer-") as work, ExitStack() as stack:
        peers = []
        for role in ("host","guest"):
            peer = Peer(role, args.engine, project, Path(work), out, driver="MapPeer")
            stack.callback(peer.close)
            peers.append(peer)
        enter(*peers, args.ip, port)
        if args.case == "engine":
            engine_case(*peers, "移行目标" if args.before else "引擎落点")
        else:
            slug_case(*peers, args.case)
        result = dict(case=args.case, ip=args.ip, port=port, pids=[p.proc.pid for p in peers],
                      version=peers[0].state["protocol"], passed=True)
        (out / "result.json").write_text(json.dumps(result,indent=2),encoding="utf8")
        print(result)


if __name__ == "__main__":
    main()
