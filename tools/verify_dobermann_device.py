"""Read back MuMu1's private APK. Pass --install APK for an in-place upgrade and --media for playback."""
import argparse
import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile
import time
import uuid

from build_maptype_private import ANDROID_VERSION_CODE, LAN_PROTOCOL, PACKAGE, SIGNER, VERSION, digest


SDK = Path(os.getenv("ANDROID_HOME") or Path(os.environ["LOCALAPPDATA"]) / "Android/Sdk")
MANAGER = Path(os.environ["ProgramFiles"]) / "Netease/MuMu/nx_main/MuMuManager.exe"
ADB = [SDK / "platform-tools/adb.exe", "-P", "5066"]
SERIAL = "127.0.0.1:16416"
PROOF = f"/sdcard/Android/data/{PACKAGE}/files/maptype-proof"


def run(*args, timeout=120):
    return subprocess.check_output(args, stderr=subprocess.STDOUT, timeout=timeout).decode("utf-8", errors="replace").strip()


def adb(*args):
    return run(*ADB, "-s", SERIAL, *args)


def save(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def require(condition, detail):
    if not condition:
        raise RuntimeError(detail)


def verify_signed(apk):
    signer = SDK / "build-tools/35.0.0/apksigner.bat"
    sig = run(signer, "verify", "--verbose", "--print-certs", apk)
    require(f"Signer #1 certificate SHA-256 digest: {SIGNER}" in sig and "Number of signers: 1" in sig
            and all(f"(APK Signature Scheme v{i}): true" in sig for i in (2, 3)), "Unexpected private APK signature")
    return sig


def installed(out, label):
    base = adb("shell", "pm", "path", PACKAGE).removeprefix("package:")
    require(base.startswith("/data/app/") and base.endswith("/base.apk") and "\n" not in base, base)
    device_hash = adb("shell", "sha256sum", base).split()[0]
    with tempfile.TemporaryDirectory(prefix="ak-dobermann-readback-") as temp:
        apk = Path(temp) / "base.apk"
        adb("pull", base, apk)
        local_hash = digest(apk)
        require(local_hash == device_hash, "Device and pulled APK hashes differ")
        (out / f"{label}-signature.txt").write_text(verify_signed(apk), encoding="utf-8")
    raw = adb("shell", "dumpsys", "package", PACKAGE)
    fields = {k: re.search(rf"^\s*{k}=(\S+(?: [0-9:]+)?)", raw, re.M)[1]
              for k in ("versionCode", "versionName", "primaryCpuAbi", "firstInstallTime", "lastUpdateTime")}
    fields.update(base=base, device_sha256=device_hash, pulled_sha256=local_hash, signer_sha256=SIGNER,
                  uid=adb("shell", "pm", "list", "packages", "-U", PACKAGE))
    save(out / f"{label}.json", fields)
    return fields


def media(out, component):
    batch = uuid.uuid4().hex
    request = PROOF + "/media.request"
    folder = PROOF + "/" + batch
    adb("shell", "am", "force-stop", PACKAGE)
    adb("shell", "mkdir", "-p", PROOF)
    adb("shell", "test", "!", "-e", request)
    token = out / "media.request"
    token.write_text(batch, encoding="ascii")
    adb("shell", f"printf %s {batch} > {request}")
    adb("shell", "am", "start", "-W", "-n", component)
    deadline = time.monotonic() + 600
    while time.monotonic() < deadline:
        if subprocess.run([*ADB, "-s", SERIAL, "shell", "test", "-s", folder + "/result.json"],
                          timeout=10).returncode == 0:
            break
        time.sleep(2)
    else:
        raise RuntimeError(f"Timed out waiting for {folder}/result.json")
    # Transfer UTF-8 screenshot names as archive entries across the Windows ADB boundary.
    raw = subprocess.check_output([*ADB, "-s", SERIAL, "exec-out", "tar", "-C", folder, "-cf", "-", "."], timeout=120)
    playback = out / "playback"
    playback.mkdir()
    with tarfile.open(fileobj=io.BytesIO(raw), encoding="utf-8") as archive:
        for item in archive:
            if item.isdir() and item.name in (".", "./"):
                continue
            name = item.name.removeprefix("./")
            require(item.isfile() and name == Path(name).name and name not in (".", ".."), item.name)
            with archive.extractfile(item) as src, (playback / name).open("xb") as dest:
                shutil.copyfileobj(src, dest)
    receipt = json.loads((out / "playback/result.json").read_text(encoding="utf-8"))
    require(receipt["version"] == VERSION and receipt["protocol"] == LAN_PROTOCOL
            and receipt["platform"] == "Android" and receipt["master_saved"] and receipt["passed"] > 0
            and receipt["failed"] == 0, "See device playback/result.json")
    require((out / "playback/master.wav").stat().st_size > 44, "Empty device mix")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("out", type=Path)
    p.add_argument("--install", type=Path)
    p.add_argument("--media", action="store_true")
    args = p.parse_args()
    if args.media and not args.install:
        p.error("--media needs the APK to match against the installed bytes")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    info = json.loads(run(MANAGER, "info", "-v", "1"))
    require(str(info["index"]) == "1" and info["name"] == "ArknightsFit-Maptype-QA" and not info["is_main"]
            and info["is_android_started"] and f"{info['adb_host_ip']}:{info['adb_port']}" == SERIAL, info)
    run(*ADB, "connect", SERIAL)
    require(adb("shell", "am", "get-current-user") == "0", "Unexpected Android user")
    save(out / "device.json", dict(instance=info["name"], index=1, serial=SERIAL, android=adb("shell", "getprop",
         "ro.build.version.release"), abi=adb("shell", "getprop", "ro.product.cpu.abilist")))
    before = installed(out, "before")
    if not args.install:
        print("Installed:", before["versionName"], before["device_sha256"])
        return
    apk = args.install.resolve(strict=True)
    expected = digest(apk)
    with tempfile.TemporaryDirectory(prefix="ak-release-install-") as temp:
        # SDK tools on Windows may fail to open the Unicode delivery path.
        install_apk = Path(temp) / "release.apk"
        shutil.copyfile(apk, install_apk)
        require(digest(install_apk) == expected, "Installation copy differs from delivery")
        badge = run(SDK / "build-tools/35.0.0/aapt.exe", "dump", "badging", install_apk)
        require(badge.startswith(f"package: name='{PACKAGE}' versionCode='{ANDROID_VERSION_CODE}' versionName='{VERSION}'")
                and "native-code: 'arm64-v8a'" in badge, "Unexpected package manifest")
        verify_signed(install_apk)
        response = adb("install", "-r", install_apk)
    require("Success" in response, response)
    after = installed(out, "after")
    require(after["device_sha256"] == expected and after["versionName"] == VERSION
            and after["versionCode"] == str(ANDROID_VERSION_CODE) and after["primaryCpuAbi"] == "arm64-v8a"
            and all(before[k] == after[k] for k in ("firstInstallTime", "uid")), "See before.json and after.json")
    save(out / "install.json", dict(apk=str(apk), sha256=expected, install=response))
    component = adb("shell", "cmd", "package", "resolve-activity", "--brief", PACKAGE).splitlines()[-1]
    require(component.startswith(PACKAGE + "/"), component)
    launch = adb("shell", "am", "start", "-W", "-n", component)
    require("Status: ok" in launch, launch)
    time.sleep(4)
    activity = adb("shell", "dumpsys", "activity", "activities")
    foreground = next(line.strip() for line in activity.splitlines() if "topResumedActivity=" in line and PACKAGE in line)
    save(out / "launch.json", dict(component=component, start=launch, foreground=foreground, pid=adb("shell", "pidof", PACKAGE)))
    with (out / "menu.png").open("wb") as image:
        subprocess.run([*ADB, "-s", SERIAL, "exec-out", "screencap", "-p"], stdout=image, check=True, timeout=20)
    if args.media:
        media(out, component)
    print("Installed and launched:", VERSION, expected)


if __name__ == "__main__":
    main()
