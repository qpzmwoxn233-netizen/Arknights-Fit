"""Record normal Android guest inputs and screenshots on the dedicated MuMu instance."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import time
from datetime import datetime

from PIL import Image

SERIAL = "127.0.0.1:16416"
PACKAGE = "org.rhodesfit.frontiers.maptypeprivate"
ADB = [str(Path(os.environ["LOCALAPPDATA"]) / "Android/Sdk/platform-tools/adb.exe"),
       "-P", "5066", "-s", SERIAL]


def run(*args):
    return subprocess.check_output([*ADB, *map(str, args)], stderr=subprocess.STDOUT).decode(errors="replace").strip()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    parser.add_argument("label")
    parser.add_argument("actions", nargs="*")
    opts = parser.parse_args()
    if not re.fullmatch(r"[\w-]+", opts.label):
        parser.error("Expected a screenshot label")
    opts.out.mkdir(parents=True, exist_ok=True)
    shot = opts.out / (opts.label + ".png")
    if shot.exists():
        raise FileExistsError(shot)
    activity = run("shell", "dumpsys", "activity", "activities")
    if not any(PACKAGE in line and "topResumedActivity=" in line for line in activity.splitlines()):
        raise RuntimeError("Test APK is not foreground on dedicated device")
    with (opts.out / "inputs.jsonl").open("a", encoding="utf-8") as audit:
        def emit(**row):
            print(json.dumps(dict(time=datetime.now().astimezone().isoformat(), serial=SERIAL,
                                  step=opts.label, **row), ensure_ascii=False), file=audit, flush=True)

        for a in opts.actions:
            if a == "select-all":
                args = ["keycombination", "113", "29"]
            elif a.startswith("key="):
                args = ["keyevent", str(int(a[4:]))]
            elif a.startswith("text=") and re.fullmatch(r"[a-zA-Z0-9.]+", a[5:]):
                args = ["text", a[5:]]
            elif a.startswith("wait="):
                time.sleep(float(a[5:]))
                continue
            elif a.startswith("pixel="):
                x, y = map(int, a[6:].split(","))
                if not (0 <= x < 1280 and 0 <= y < 720):
                    raise ValueError(a)
                args = ["tap", x, y]
            else:
                pts = [int(i) for i in a.split(",")]
                if len(pts) not in (2, 4) or any(not 0 <= n < (960, 540)[i % 2] for i, n in enumerate(pts)):
                    raise ValueError(a)
                args = ["tap" if len(pts) == 2 else "swipe", *[round(n * 4 / 3) for n in pts]]
                if len(pts) == 4:
                    args.append(420)
            run("shell", "input", *args)
            emit(logical=a, adb_input=args)
            time.sleep(0.45)

        remote = "/data/local/tmp/ak-lan-guest-screen.png"
        run("shell", "screencap", "-p", remote)
        run("pull", remote, str(shot))
        with Image.open(shot) as im:
            if im.size != (1280, 720):
                raise RuntimeError(f"Unexpected capture size {im.size}")
            im.convert("RGB").resize((960, 540)).save(Path(tempfile.gettempdir()) / "ak-lan-guest-preview.jpg", quality=93)
        emit(screenshot=shot.name, sha256=hashlib.sha256(shot.read_bytes()).hexdigest())


if __name__ == "__main__":
    main()
