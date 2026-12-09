"""Audit a delivered EXE and, optionally, the exported Godot assets in a signed APK."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import zipfile


QA = Path(__file__).resolve().parent


def verify(exe, apk, evidence, kill_gallery=False, version=None):
    stage = Path(tempfile.mkdtemp(prefix="ak-maptype-audit-"))
    evidence.mkdir(exist_ok=True, parents=True)
    runners = [("exe", exe, [])]
    if apk:
        # A bare Windows release template mounts only original assets/* payloads.
        # This can verify Godot decoding; Android installation and playback need a device.
        pack = stage / "from-apk.zip"
        with zipfile.ZipFile(apk) as source, zipfile.ZipFile(pack, "w") as target:
            for entry in source.namelist():
                if entry.startswith("assets/") and not entry.endswith("/"):
                    target.writestr(entry.removeprefix("assets/"), source.read(entry))
        template = Path(os.environ["APPDATA"]) / "Godot/export_templates/4.5.stable/windows_release_x86_64.exe"
        runners.append(("apk-assets-desktop", template, ["--main-pack", pack]))
    for label, runtime, flags in runners:
        log = evidence / (label + "-mapping.log")
        user = stage / label
        user.mkdir()
        package = apk if flags else exe
        with package.open("rb") as f:
            sha = hashlib.file_digest(f, "sha256").hexdigest()
            print(label, package, sha, flush=True)
        frames = evidence / label
        if kill_gallery:
            frames.mkdir(exist_ok=True)
            (frames / "package.json").write_text(json.dumps(
                {"runtime": label, "file": str(package), "sha256": sha},
                ensure_ascii=False, indent=2), encoding="utf-8")
        args = [runtime, *flags, "--fixed-fps", "30", "--resolution", "960x552",
                "--audio-driver", "Dummy", "--log-file", log, "--quit-after", "8000" if kill_gallery else "600",
                "--script", QA / "RunPackage.gd", "--", "res://PrivateQA/PackageMedia.gd", frames]
        if kill_gallery:
            args.append("kill-gallery")
        subprocess.run(args, cwd=stage, env=os.environ | {"APPDATA": str(user)},
                       check=True, timeout=240 if kill_gallery else 65, stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
        body = log.read_text(encoding="utf-8")
        if not ("PACKAGE MEDIA:" in body and " passed, 0 failed" in body
                and "SCRIPT ERROR:" not in body and "ERROR:" not in body
                and (version is None or f"PASS version {version} and protocol " in body)):
            raise RuntimeError(f"Package audit failed: {log}")
        resources = evidence / (label + "-dobermann-resources.log")
        subprocess.run([runtime, *flags, "--resolution", "640x360", "--position", "-3600,80",
                        "--audio-driver", "Dummy", "--log-file", resources, "--quit-after", "300",
                        "--script", QA / "DobermannResources.gd"], cwd=stage,
                       env=os.environ | {"APPDATA": str(user)}, check=True, timeout=45)
        result = resources.read_text(encoding="utf-8")
        if "DOBERMANN RESOURCES: 10 decoded" not in result or "ERROR:" in result:
            raise RuntimeError(f"Teaching or trophy asset audit failed: {resources}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("exe", type=Path)
    parser.add_argument("evidence", type=Path)
    parser.add_argument("--apk", type=Path)
    parser.add_argument("--kill-gallery", action="store_true", help="Render every real kill and the same-game Platinum S in each supplied pack")
    args = parser.parse_args()
    verify(args.exe.resolve(), args.apk.resolve() if args.apk else None, args.evidence.resolve(), args.kill_gallery)
