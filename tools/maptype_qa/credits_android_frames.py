"""Capture the normal APK framebuffer during a credits_pair.py run. Select frames after visual review."""
import argparse
from collections import deque
from datetime import datetime
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
import subprocess
import time

from PIL import Image, ImageDraw

from android_lan_guest import ADB, PACKAGE, SERIAL
from run_lan import digest


LABELS = [f"seat{slot}-{kind}" for slot in (1, 2) for kind in ("ability_banner", "kill", "s_activation")]


def save_json(path, data):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    tmp.replace(path)


def adb(*args):
    return subprocess.check_output([*ADB, *args], timeout=15)


def state(out):
    value = json.loads((out / "stage.json").read_text(encoding="utf-8"))
    if value["stage"] == "interrupted":
        raise RuntimeError(value["instruction"])
    return value["stage"]


def verify_device(out, apk):
    offered = json.loads((out / "run.json").read_text(encoding="utf-8"))["offered_apk_sha256"]
    if digest(apk) != offered:
        raise RuntimeError("来宾采集和 Windows 房主指定了不同的 APK")
    paths = adb("shell", "pm", "path", PACKAGE).decode().splitlines()
    if len(paths) != 1 or not paths[0].startswith("package:/"):
        raise RuntimeError(f"Expected the single installed private APK, got {paths}")
    installed = paths[0].removeprefix("package:").strip()
    actual = adb("shell", "sha256sum", installed).decode().split()[0]
    if offered != actual:
        raise RuntimeError("已装 APK 与指定冻结文件 SHA-256 不同")
    activity = adb("shell", "dumpsys", "activity", "activities").decode(errors="replace")
    if not any(PACKAGE in line and "topResumedActivity=" in line for line in activity.splitlines()):
        raise RuntimeError("请先在 MuMu1 前台打开本次私测 APK")
    save_json(out / "installed-apk.json", dict(package=PACKAGE, serial=SERIAL, server_port=5066,
              apk=str(apk), installed=installed, sha256=actual, verified=datetime.now().astimezone().isoformat()))


def save_frames(folder, frames):
    folder.mkdir()
    sheet = Image.new("RGB", (4 * 320, ((len(frames) + 3) // 4) * 202), "black")
    draw = ImageDraw.Draw(sheet)
    records = []
    for i, (stamp, pixels) in enumerate(frames):
        name = f"{i:03d}.png"
        (folder / name).write_bytes(pixels)
        with Image.open(BytesIO(pixels)) as image:
            image.thumbnail((320, 180))
            x, y = (i % 4) * 320, (i // 4) * 202
            sheet.paste(image.convert("RGB"), (x, y + 20))
            draw.text((x + 4, y + 3), name, fill="white")
        records.append(dict(file=name, captured=stamp, sha256=sha256(pixels).hexdigest()))
    sheet.save(folder / "contact.jpg", quality=91)
    save_json(folder / "frames.json", records)


def capture(out, apk, label):
    if state(out) != "arm-" + label:
        raise RuntimeError("房主尚未准备指定席位和类别")
    verify_device(out, apk)
    folder = out / ("frames-" + label)
    marker = out / ("ready-" + label)
    if folder.exists() or marker.exists():
        raise FileExistsError(f"该阶段已有取证记录 {label}")
    frames = deque(maxlen=64)
    end = time.monotonic() + 900
    stop = None
    while time.monotonic() < end:
        pixels = adb("exec-out", "screencap", "-p")
        with Image.open(BytesIO(pixels)) as im:
            if im.format != "PNG" or im.width <= im.height:
                raise ValueError(f"Unexpected framebuffer: {im.format}, {im.size}")
            im.verify()
        frames.append((datetime.now().astimezone().isoformat(timespec="milliseconds"), pixels))
        if not marker.exists():
            marker.touch(exist_ok=False)
        stage = state(out)
        if stage == "capture-" + label and stop is None:
            stop = time.monotonic() + 1.4
        if stage not in ("arm-" + label, "play-" + label, "capture-" + label):
            raise RuntimeError(f"房主阶段异常 {stage}")
        if stop is not None and time.monotonic() >= stop:
            save_frames(folder, frames)
            print(folder / "contact.jpg")
            return
        time.sleep(0.07)
    raise TimeoutError(f"等待房主触发 {label} 超时")


def select(out, label, index):
    if state(out) != "capture-" + label:
        raise RuntimeError("房主尚未等待这张 Android 截图")
    folder = out / ("frames-" + label)
    records = json.loads((folder / "frames.json").read_text(encoding="utf-8"))
    if not 0 <= index < len(records):
        raise ValueError("帧编号超出范围")
    frame = records[index]
    raw = (folder / frame["file"]).read_bytes()
    if sha256(raw).hexdigest() != frame["sha256"]:
        raise ValueError("候选帧校验失败")
    path = out / ("android-" + label + ".png")
    if path.exists():
        raise FileExistsError(path)
    save_json(out / ("selection-" + label + ".json"), frame)
    tmp = path.with_suffix(".part")
    tmp.write_bytes(raw)
    tmp.replace(path)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    ops = parser.add_subparsers(required=True, dest="mode")
    for mode in ["capture", "select"]:
        cmd = ops.add_parser(mode)
        cmd.add_argument("--out", type=Path, required=True)
        cmd.add_argument("--label", choices=LABELS, required=True)
        if mode == "capture":
            cmd.add_argument("--apk", type=Path, required=True)
        else:
            cmd.add_argument("--frame", type=int, required=True)
    args = parser.parse_args()
    if args.mode == "capture":
        capture(args.out, args.apk.resolve(strict=True), args.label)
    else:
        select(args.out, args.label, args.frame)
