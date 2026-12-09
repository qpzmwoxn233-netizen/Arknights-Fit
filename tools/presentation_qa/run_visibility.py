"""Rendered Windows clients, actual ENet, per-player PCM taps on the normal audio mixer."""
import argparse
from array import array
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import wave

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
QA = ROOT / "tools/maptype_qa"
sys.path.insert(0, str(QA))
from run_lan import Window


class Peer(Window):
    def __init__(self, role, engine, work, out):
        self.role = role
        self.work = work / role
        self.work.mkdir()
        self.index = 0
        self.state = {}
        self.audit = (out / (role + ".jsonl")).open("w", encoding="utf-8")
        self.engine = (out / (role + ".console")).open("wb")
        args = [engine, "--path", ROOT / "godot", "--single-window", "--audio-driver", "WASAPI",
                "--resolution", "1120x650", "--position", "32,32" if role != "guest" else "690,190",
                "--max-fps", "50", "--log-file", out / (role + ".log"), "--script", work / "VisibilityViewport.gd",
                "--", self.work, out, role]
        self.proc = subprocess.Popen(args, stdout=self.engine, stderr=subprocess.STDOUT, cwd=self.work,
                                     creationflags=subprocess.CREATE_NO_WINDOW)


def each(peers, *args):
    with ThreadPoolExecutor(len(peers)) as pool:
        return list(pool.map(lambda w: w.call(*args), peers))


def pcm(path):
    # Preserve the actual PCM. Trim leading/trailing silence only after measuring the full interval.
    with wave.open(str(path), "rb") as wav:
        params = wav.getparams()
        assert params.sampwidth == 2
        samples = array("h", wav.readframes(params.nframes))
    peak = max(map(abs, samples), default=0)
    if peak:
        first = next(i for i, v in enumerate(samples) if v)
        last = len(samples) - next(i for i, v in enumerate(reversed(samples)) if v)
        block = params.nchannels
        start = max(0, first // block - 1024) * block
        end = (last // block + 1025) * block
        with wave.open(str(path), "wb") as wav:
            wav.setparams(params)
            wav.writeframes(samples[start:end].tobytes())
    else:
        path.unlink()  # The measured peak and full duration of each silent track are in the report.
    return {"peak_pcm16": peak, "frames_measured": params.nframes, "rate": params.framerate,
            "clip": path.name if peak else None}


def exercise(peers, slot, kind, out):
    host = peers[0]
    tag = f"seat{slot}-{kind}"
    for w in peers:
        w.until(lambda s: s["idle"], "前一个演出结束", timeout=35)
    each(peers, "arm", tag)
    batch = host.call("trigger", slot, kind)["authority"]
    if slot:
        first_revision = host.state["revision"]
        host.call("refresh")
        for w in peers:
            w.until(lambda s: s["revision"] > first_revision, "后续全量快照")
    for w in peers:
        w.call("read")
        w.until(lambda s: s["idle"], "队列与声音均播放完毕", timeout=30)
    each(peers, "finish")
    result = {"slot": slot, "case": kind, "events": batch, "observers": {}}
    for w in peers:
        s = w.state
        owner = slot == 0 or slot == s["seat"]
        ui = s["ui"]
        audio = {key: pcm(out / f"{w.role}-{tag}-{key}.wav") for key in ("effects", "upgrade", "kill")}
        rows = {}
        for e in batch:
            name = e["kind"]
            deliveries = [x for x in s["events"] if x["event_id"] == e["id"]]
            if name in ("ability_banner", "s_activation"):
                assert len(deliveries) == int(owner), (w.role, e, deliveries)
                logs = [x for x in s["logs"] if x["event_id"] == e["id"]]
                if slot:
                    assert e["credit"]["seat"] == slot and len(logs) == 1, (w.role, e, logs)
                    line = logs[0]["text"]
                    assert s["visible_log"].splitlines().count(line) == sum(x["text"] == line for x in s["logs"]), line
                rows[e["id"]] = {"kind": name, "delivered": len(deliveries), "log": logs}
            elif name in ("kill", "attack", "hit", "tactic"):
                assert len(deliveries) == 1
                rows[e["id"]] = {"kind": name, "delivered": 1}
                if name != "kill":
                    assert name + "/" + e["id"] in ui, (w.role, name, ui)
                else:
                    delay = ui["kill_sound"][0]["ms"] - deliveries[0]["ms"]
                    rows[e["id"]]["kill_sound_after_receive_ms"] = delay
                    if not owner:
                        assert delay < 1000 and not ui.get("occupied_s_queue"), (w.role, delay, ui)
        banners = sum(e["kind"] == "ability_banner" for e in batch)
        s_count = sum(e["kind"] == "s_activation" for e in batch)
        kills = sum(e["kind"] == "kill" for e in batch)
        if kind == "ordinary":
            assert (banners >= 1 if slot == 3 else banners == 1) and not s_count and not kills
        else:
            # Platinum's S shares upgrade cards across her AI team. Each newly activated
            # operator has its own event ID and first-activation key.
            s_owners = [e["credit"]["owner"] for e in batch if e["kind"] == "s_activation"]
            assert len(set(s_owners)) == s_count and kills == 1
            assert (s_count >= 1 if slot == 3 else s_count == 1)
        for cue, expected in {"banner": banners * owner, "portrait": s_count * owner,
                              "upgrade_sound": s_count * owner, "kill_card": kills, "kill_sound": kills}.items():
            assert len(ui.get(cue, [])) == expected, (w.role, tag, cue, expected, ui, batch)
        for cue in ("banner", "portrait", "kill_card"):
            for observation in ui.get(cue, []):
                if slot:
                    assert observation["value"].startswith(f"{slot}号席 · "), observation
        assert bool(audio["upgrade"]["peak_pcm16"]) == bool(s_count and owner)
        assert bool(audio["kill"]["peak_pcm16"]) == bool(kills)
        if kind == "ordinary":
            assert audio["effects"]["peak_pcm16"] == 0, audio
        result["observers"][w.role] = {"pid":s["pid"], "driver":s["audio_driver"], "renderer":s["renderer"],
                                        "version":s["version"], "ui":ui, "by_event":rows, "audio":audio}
    print(tag, "PASS", flush=True)
    return result


def run(args):
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    report = []
    with tempfile.TemporaryDirectory(prefix="presentation-") as tmp:
        work = Path(tmp)
        shutil.copy(QA / "LanViewport.gd", work)
        shutil.copy(HERE / "VisibilityViewport.gd", work)
        for roles in (["solo"], ["host", "guest"]):
            peers = []
            try:
                for role in roles:
                    peers.append(Peer(role, args.engine, work, out))
                host = peers[0]
                each(peers, "read")
                if len(peers) == 1:
                    for button in ["开始挑战", "进入"]:
                        host.call("button", button)
                    host.call("solo_roster")
                    host.call("button", "开始挑战")
                    slots = [0]
                else:
                    guest = peers[1]
                    with socket.socket(type=socket.SOCK_DGRAM) as sock:
                        sock.bind(("127.0.0.1", 0))
                        port = sock.getsockname()[1]
                    each(peers, "button", "局域网合作")
                    for w, nick in [(host,"North"),(guest,"South")]:
                        w.call("form", nick, "0.0.0.0" if w is host else "127.0.0.1", port, 3, 1)
                    host.call("button","创建房间")
                    guest.call("button","连接")
                    for w in peers:
                        w.until(lambda s: len(s["seats"]) == 3, "真实三席房间")
                        assert w.state["transport"] == "ENetMultiplayerPeer" and w.state["pid"] == w.proc.pid
                    assert host.proc.pid != guest.proc.pid
                    each(peers, "roster")
                    host.until(lambda s: all(t["roster_ready"] for t in s["seats"].values()), "两套含松桐名单")
                    host.call("seed_start")
                    slots = [1, 2, 3]
                for w in peers:
                    w.until(lambda s: s.get("phase") == "setup", "首发")
                    w.call("pick_front")
                    w.call("button","开始挑战")
                for w in peers:
                    w.until(lambda s: s.get("phase") == "play", "出牌阶段")
                host.call("prepare")
                each(peers, "monitor")
                for slot in slots:
                    for kind in ("ordinary", "same-batch"):
                        report.append(exercise(peers, slot, kind, out))
                        (out / "progress.json").write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
            finally:
                for w in peers:
                    try:
                        if w.proc.poll() is None:
                            w.call("stop_audio")
                    finally:
                        w.close()
    (out / "result.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    (out / "progress.json").unlink()
    for role in ("solo", "host", "guest"):
        unused = out / (role + "-presentation.jsonl")
        if unused.stat().st_size == 0:
            unused.unlink()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--engine", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    run(parser.parse_args())
