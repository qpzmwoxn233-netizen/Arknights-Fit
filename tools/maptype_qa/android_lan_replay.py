"""Drive the APK from a fresh seed-3 setup screen after it joins the paired Windows host."""
import argparse
from datetime import datetime
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import time


def run(guest, host, review=None):
    def wait_for(stage):
        end = time.monotonic() + 55
        current = ""
        while time.monotonic() < end:
            try:
                current = json.loads((host / "stage.json").read_text(encoding="utf-8"))["stage"]
            except (FileNotFoundError, PermissionError):
                time.sleep(0.15)
                continue
            if current == stage:
                return
            if current == "interrupted":
                raise RuntimeError((host / "stage.json").read_text(encoding="utf-8"))
            time.sleep(0.4)
        raise TimeoutError(f"Expected {stage}, last host stage {current}")

    def release(stage):
        wait_for(stage)
        token = host / "continue.tmp"
        token.write_text(stage, encoding="utf-8")
        token.replace(host / "continue.txt")

    wait_for("deploy")
    guest("05-setup")
    guest("06-picked", "568,152", "719,151", "wait=0.75")
    guest("07-planning", "481,491", "wait=2")
    wait_for("first")
    guest("09-after-play", "356,470", "wait=1.5")
    guest("11-first-1of2", "549,366", "wait=1.4", "296,154", "wait=1.6")
    wait_for("second")
    guest("12-guest-reward", "542,369", "wait=1.4", "295,153", "wait=1.6")
    wait_for("guest-one-left")
    guest("13-guest-two-left", "407,136", "wait=1.2")
    guest("14-guest-last", "530,135", "wait=1.2")
    release("guest-one-left")
    wait_for("finish-guest")
    guest("15-guest-cleared", "408,136", "wait=1.2")
    wait_for("guest-cleared")
    guest("15b-queue-busy")
    release("guest-cleared")
    wait_for("host-one-left")
    guest("16-wait-for-North")
    guest("17-A-repeat0-wait", "123,77", "wait=1.2")
    release("host-one-left")
    wait_for("idle-pass")
    guest("18-idle-pass", "wait=1.2")
    guest("19-enemy-phase", "894,370", "wait=1.5")
    wait_for("repeat")
    guest("20-B-round-two", "101,77", "wait=1.2")
    guest("21-repeat-play", "591,460", "wait=1.3")
    guest("22-repeat-1of2", "549,369", "wait=1.4", "296,154", "wait=1.5")
    wait_for("repeat-again")
    guest("23-repeat-reward", "541,368", "wait=1.4", "296,154", "wait=1.5")
    wait_for("repeat-one-left")
    guest("24a-repeat-two-left", "407,136", "wait=1.2")
    guest("24b-repeat-last", "530,135", "wait=1.2")
    if review:
        review("24b-repeat-last", "剩 1 张升级牌，来宾仍在分配窗")
    release("repeat-one-left")
    wait_for("finish-repeat")
    guest("24c-repeat-allocate-last", "408,136", "wait=1.2")
    wait_for("settled")
    guest("25-third-cycle-0of2", "wait=1.2")
    if review:
        review("25-third-cycle-0of2", "战场已恢复，B 区唤醒第 3 次 0/2，战报含队列 #3 结算完成")
    release("settled")
    wait_for("done")


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--out", required=True, type=Path)
    p.add_argument("--host", required=True, type=Path)
    p.add_argument("--guided", action="store_true",
                   help="按本局安卓原图逐次选点，目视核对最后一张和结清画面后释放房主")
    args = p.parse_args()
    driver = Path(__file__).with_name("android_lan_guest.py")

    def record(label, *actions):
        subprocess.run([sys.executable, "-B", str(driver), str(args.out), label, *actions], check=True)

    def audit(label, **fields):
        row = dict(time=datetime.now().astimezone().isoformat(), step=label, **fields)
        with (args.out / "screen-review.jsonl").open("a", encoding="utf-8") as f:
            f.write(json.dumps(row, ensure_ascii=False) + "\n")

    def guided_capture(label, *actions):
        for i, action in enumerate(actions, start=1):
            if action.startswith("wait="):
                time.sleep(float(action[5:]))
                continue
            source = f"{label}-before-{i}"
            record(source)
            frame = args.out / (source + ".png")
            print(f"{label} 第 {i} 步，打开 {frame.resolve()}。输入原图中的 x y。", flush=True)
            while True:
                fields = input().split()
                if len(fields) == 2 and all(s.isascii() and s.isdecimal() for s in fields):
                    x, y = map(int, fields)
                    if 0 <= x < 1280 and 0 <= y < 720:
                        break
                print("请输入 1280×720 原图内的两个像素坐标，用空格分隔。", flush=True)
            audit(label, source=frame.name, sha256=hashlib.sha256(frame.read_bytes()).hexdigest(),
                  selected_pixel=[x, y])
            record(f"{label}-tap-{i}", f"pixel={x},{y}")
        record(label)

    def review(label, expected):
        attempt = 0
        frame = args.out / (label + ".png")
        while True:
            print(f"核对 {frame.resolve()}：{expected}。输入 ok 放行，输入 again 重新截屏。", flush=True)
            answer = input().strip()
            if answer == "ok":
                audit(label, accepted=frame.name, sha256=hashlib.sha256(frame.read_bytes()).hexdigest(),
                      observed=expected)
                return
            if answer == "again":
                attempt += 1
                name = f"{label}-review-{attempt}"
                record(name)
                frame = args.out / (name + ".png")

    run(guided_capture if args.guided else record, args.host, review if args.guided else None)
