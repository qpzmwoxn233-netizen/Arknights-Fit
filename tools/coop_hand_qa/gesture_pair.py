"""Seed-3 check for a legal card that stays in flight while another seat plays."""
import argparse
from contextlib import ExitStack
from pathlib import Path
import shutil
import socket
import tempfile

from pair import HERE, Peer, record, room


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("project", type=Path, help="Isolated, imported project copy")
    parser.add_argument("out", type=Path)
    parser.add_argument("--ip", required=True)
    parser.add_argument("--engine", type=Path, default=Path("D:/你的世界/Godot_v4.5-stable_win64.exe"))
    parser.add_argument("--before", action="store_true", help="Verify the symptomatic build")
    parser.add_argument("--invalidated", action="store_true", help="Hold the heart five that becomes illegal")
    parser.add_argument("--pause", action="store_true", help="Open the local pause menu during a drag")
    args = parser.parse_args()
    project = args.project.resolve()
    if project == HERE.parent.parent / "godot":
        parser.error("Use an isolated project copy")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    drivers = project / "HandQA"
    drivers.mkdir(exist_ok=True)
    for src in [HERE / "GesturePeer.gd", HERE / "HandPeer.gd", HERE.parent / "maptype_qa/LanViewport.gd"]:
        shutil.copyfile(src, drivers / src.name)
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        sock.bind((args.ip, 0))
        port = sock.getsockname()[1]
    with tempfile.TemporaryDirectory(prefix="hand-gesture-") as work, ExitStack() as cleanup:
        peers = []
        for role in ("host", "guest"):
            peer = Peer(role, args.engine, project, Path(work), out, driver="GesturePeer")
            cleanup.callback(peer.close)
            peers.append(peer)
        host, guest = peers
        room(host, guest, args.ip, port)
        record(host, guest, "01-opening")
        held = 20 if args.invalidated else 80
        host.call("hold_card", held)
        assert host.state["held_id"] == held
        if args.pause:
            host.call("key", 4194305)  # Godot KEY_ESCAPE
            host.call("shot", "02-paused")
            assert host.state["layers"]["pause"]
            host.call("release_card")
            record(host, guest, "03-released")
            assert host.state["layers"]["seq"] == int(args.before)
            return
        guest.call("hand", "♠2")
        host.until(lambda s: s.get("layers", {}).get("top") == 61, "guest played spade two")
        record(host, guest, "02-updated")
        assert (["♥5", 20, "disabled"] if args.invalidated else ["♠3", 80, "ready"]) in host.state["hand"]
        cancelled = args.before or args.invalidated
        assert host.state["held_id"] == (-1 if cancelled else held)
        prior_requests = host.state["requests_sent"]
        host.call("release_card")
        record(host, guest, "03-released")
        for peer in peers:
            assert [q[2] for q in peer.state["layers"]["queue"]] == ([61] if cancelled else [61, held])
        assert host.state["requests_sent"] == prior_requests + int(not cancelled)
        print("Gesture cancelled" if cancelled else "Held card played exactly once")


if __name__ == "__main__":
    main()
