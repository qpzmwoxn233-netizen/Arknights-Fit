"""Godot 4.5 private round. Default builds a candidate EXE; --final builds both from a fresh snapshot."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import zipfile
from maptype_qa.verify_packages import verify

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
VERSION = re.search(r'^config/version="(1\.0\.\d+)"$', (ROOT / "godot/project.godot").read_text(encoding="utf-8"), re.M)[1]
ANDROID_VERSION_CODE = int(re.search(r'^version/code=(\d+)$', (ROOT / "godot/export_presets.cfg").read_text(encoding="utf-8"), re.M)[1])
LAN_PROTOCOL = 10
PACKAGE = "org.rhodesfit.frontiers.maptypeprivate"
PRIVATE = Path("Assets/Presentation/SAbilityTest")
SIGNER = "5a21aa8b226d969f71d2f6ffb3b0a9c564fdabed46beb242df523a80ce3b7c60"


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def read(path):
    return path.read_text(encoding="utf-8-sig")


def save(path, value):
    path.write_text(value, encoding="utf-8", newline="\n")


def require(ok, message):
    if not ok:
        raise RuntimeError(message)


def run(args, log, allowed_errors=(), **options):
    with log.open("wb") as out:
        subprocess.run([str(a) for a in args], stdout=out, stderr=subprocess.STDOUT,
                       check=True, timeout=300, **options)
    body = read(log)
    errors = [line for line in body.splitlines() if line.startswith("ERROR:") and line not in allowed_errors]
    require("SCRIPT ERROR:" not in body and not errors,
            f"See {log}")
    return body


def snapshot(stage, logs):
    game = stage / "godot"
    source = ROOT / "godot"
    paths = [Path("project.godot"), Path("export_presets.cfg")]
    for name in ["Assets", "Scenes", "Scripts", "Tests", ".local_audio", ".local_portraits"]:
        paths.extend(p.relative_to(source) for p in (source / name).rglob("*") if p.is_file())
    inputs = [(source / rel, game / rel) for rel in paths]
    inputs.extend((ROOT / "tools" / name, stage / "tools" / name)
                  for name in ["gen_data.js", "data.js", "longspring_enemies.js", "build_maptype_private.py",
                               "maptype_qa/PackageMedia.gd", "maptype_qa/AndroidPrivateCheck.gd",
                               "maptype_qa/CognitionPackage.gd"])
    hashes = {}
    for src, dest in inputs:
        dest.parent.mkdir(exist_ok=True, parents=True)
        shutil.copyfile(src, dest)
        hashes[dest.relative_to(stage).as_posix()] = digest(dest)
    for src, dest in inputs:
        require(digest(src) == hashes[dest.relative_to(stage).as_posix()], f"Source changed: {src}")
    for name in ["Assets", "Scenes", "Scripts", "Tests", ".local_audio", ".local_portraits"]:
        require({p.relative_to(source) for p in (source / name).rglob("*") if p.is_file()} ==
                {p for p in paths if p.parts[0] == name}, f"Source file list changed: {name}")
    save(logs / "source-sha256.json", json.dumps(hashes, ensure_ascii=False, indent=1, sort_keys=True))
    data = game / "Scripts/GameData.gd"
    before = read(data)
    run(["node", stage / "tools/gen_data.js"], logs / "generated-data.log")
    require(read(data) == before, "GameData.gd differs from generator; reconcile the source first")
    require(f'config/version="{VERSION}"' in read(game / "project.godot"), "Unexpected config/version")
    preset = read(game / "export_presets.cfg")
    for field in ["application/file_version", "application/product_version"]:
        require(f'{field}="{VERSION}"' in preset, f"Windows {field} differs from the game version")
    require(re.search(rf"^const VERSION := {LAN_PROTOCOL}$", read(game / "Scripts/CoopSession.gd"), re.M),
            "Unexpected LAN protocol")
    return game


def collect_kill_portraits(game):
    registry = read(game / "Scripts/KillPortraitManifest.gd")
    entries = json.loads(registry.split("const ENTRIES := ", 1)[1])
    data = json.loads(read(game / "Scripts/GameData.gd").split("const DATA := ", 1)[1].replace("Longspring.LEVEL", "null"))
    roster = {c["key"]: c["name"] for c in data["CHARACTERS"] if not c.get("token")}
    require(entries.keys() == roster.keys(),
            f"Kill registry: missing={sorted(roster.keys()-entries.keys())} extra={sorted(entries.keys()-roster.keys())}")
    report = []
    for key, name in roster.items():
        row = entries[key]
        require(row["original_file"] == f"立绘_{name}_1.png" and row["name"] == name, f"Wrong E0 file: {key}")
        raw = game / row["source"]
        require(digest(raw) == row["source_sha256"], f"Wrong kill source: {raw}")
        path = PRIVATE / "Kill" / f"{key}.png"
        require(row["private_path"] == "res://" + path.as_posix(), f"Wrong kill import: {key}")
        with Image.open(raw) as source:
            left, top, right, bottom = row["crop_ltrb"]
            # A few originals already touch the upper PNG edge. Pillow supplies
            # transparent RGBA above y=0 for the small amount of headroom recorded.
            require(list(source.size) == row["size_px"] and 0 <= left < right <= source.width
                    and top < bottom <= source.height and 0 < bottom
                    and top >= -0.08 * (bottom - top), f"Invalid crop: {key}")
            crop = source.convert("RGBA").crop((left, top, right, bottom))
            alpha = crop.getchannel("A")
            require(alpha.getbbox(), f"Empty kill portrait: {key}")
            # Godot's lossless texture importer can bleed RGB into transparent fringes.
            pixels = Image.new("RGBA", crop.size)
            pixels.paste(crop, mask=alpha.point(lambda a: 255 if a == 255 else 0))
            pixels.putalpha(alpha)
            require(hashlib.sha256(pixels.tobytes()).hexdigest() == row["pixel_sha256"], f"Wrong crop pixels: {key}")
            dest = game / path
            dest.parent.mkdir(parents=True, exist_ok=True)
            crop.save(dest)
            settings = dest.with_suffix(".png.import")
            if settings.exists():
                body = read(settings)
                require("mipmaps/generate=" in body, f"Missing mipmap setting: {settings}")
                if "mipmaps/generate=false" in body:
                    save(settings, body.replace("mipmaps/generate=false", "mipmaps/generate=true"))
            else:
                save(settings, '[remap]\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\nmipmaps/generate=true\n')
        report.append(f"kill {key}: {row['original_file']} {row['source_sha256']} {row['crop_ltrb']} -> {path} {digest(dest)}")
    return report


def private_assets(game, logs):
    art = game / ".local_portraits"
    output = game / PRIVATE
    sources = json.loads(read(art / "sources.json"))
    script = read(game / "Scripts/SPortraitAssets.gd")
    keys = re.findall(r'^\s*"([^"]+)": \[ART \+', script, re.M)
    roster = json.loads(read(game / "Scripts/GameData.gd").split("const DATA := ", 1)[1].replace("Longspring.LEVEL", "null"))["CHARACTERS"]
    operators = {row["key"] for row in roster if not row.get("token")}
    require(set(keys) == operators and len(keys) == len(operators), "S portrait registry differs from operator roster")
    max_side = int(re.search(r"MAX_LOCAL_SIDE := (\d+)", script)[1])
    report = collect_kill_portraits(game)
    portrait_index = json.loads(read(game / "Scripts/KillPortraitManifest.gd").split("const ENTRIES := ", 1)[1])
    cognition = read(game / "Scripts/Cognition.gd")
    recruits = set(json.loads(re.search(r"BOX_POOL := (\[.*?\])", cognition)[1]))
    recruits.update(re.findall(r'"operator": "([^"]+)"', cognition))
    require(recruits == {p.stem for p in (output / "Recruit").glob("*.png")}, "Incomplete cognition portrait roster")
    source_log = []
    for key in sorted(recruits):
        row = portrait_index[key]
        raw = game / row["source"]
        dest = output / "Recruit" / f"{key}.png"
        with Image.open(raw) as original, Image.open(dest) as shipped:
            rgba = original.convert("RGBA")
            bounds = rgba.getchannel("A").getbbox()
            expected = rgba.crop(bounds)
            expected.thumbnail((1100, 1100), Image.Resampling.LANCZOS)
            require(expected.size == shipped.size and expected.tobytes() == shipped.convert("RGBA").tobytes(),
                    f"Recruitment art does not match elite zero: {key}")
        source_log.append({"key": key, "operator_page": row["operator_page"], "file_page": row["file_page"],
                           "original_file": row["original_file"], "size": row["size_px"], "sha256": digest(raw),
                           "crop": bounds, "import_size": expected.size, "import_sha256": digest(dest)})
    save(logs / "recruit-portrait-sources.json", json.dumps(source_log, ensure_ascii=False, indent=2))
    for key in keys:
        record = sources[key]["s_activation"]
        raw = art / f"s_{key}.png"
        require(record["file"] == raw.name and digest(raw) == record["sha256"], str(raw))
        with Image.open(raw) as image:
            rgba = image.convert("RGBA")
            bounds = rgba.getchannel("A").getbbox()
            require(bounds, f"Empty art: {key}")
            trimmed = rgba.crop(bounds)
            trimmed.thumbnail((max_side, max_side), Image.Resampling.LANCZOS)
            trimmed.save(output / f"{key}.png")
            report.append(f"{key}: {raw.name} {bounds} -> {trimmed.size}")
    for who, record in sources.items():
        if "avatar" not in record:
            continue
        avatar = record["avatar"]
        require(digest(output / avatar["file"]) == avatar["sha256"], who)
        if "crop_px" in avatar:
            crop = ", ".join(map(str, avatar["crop_px"]))
            require(f"region = Rect2({crop})" in read(output / f"avatar_{who}.tres"), who)
        else:
            crop = avatar["crop_ltrb"]
            with Image.open(art / avatar["source"]) as source:
                expected = source.convert("RGBA").crop(crop).resize(tuple(avatar["size"]), Image.Resampling.LANCZOS)
            with Image.open(output / avatar["file"]) as saved:
                require(expected.tobytes() == saved.convert("RGBA").tobytes(), f"Wrong avatar crop: {who}")
        report.append(f"{who}: {avatar['original_file']} {crop}")
    voice = json.loads(read(game / "Assets/Audio/OperatorVoices.json"))
    require(set(voice) == operators - {"yanyou"}, "Voice roster differs from playable voiced operators")
    for who, row in voice.items():
        for kind in ("select", "damage"):
            require(len({clip["sha256"] for clip in row["clips"][kind]}) == 2 and len(row["clips"][kind]) == 2, f"{who}/{kind}")
        for kind, clips in row["clips"].items():
            for clip in clips:
                name = clip["file"]
                require(digest(output / name) == clip["sha256"], name)
                report.append(f"{who}/{kind}: {name} {clip['title']} {clip['source']}")
    icon = sources["floating_engine"]
    require(digest(output / icon["file"]) == icon["sha256"], "Skill icon hash")
    activation = json.loads(read(game / ".local_audio/sources.json"))["s_activation"]
    raw = game / ".local_audio" / activation["file"]
    require(digest(raw) == activation["sha256"], "Upgrade sound hash")
    shutil.copyfile(raw, output / raw.name)
    save(logs / "private-sources.log", "\n".join(report + [icon["original_file"], raw.name]))


def configure(game):
    p = game / "project.godot"
    app = 'config/name="无际纷争·拟合"'
    require(app in read(p), "Project name missing")
    save(p, read(p).replace(app, app + '\nconfig/use_custom_user_dir=true\n'
                            'config/custom_user_dir_name="ArknightsFit-Maptype-Private"'))
    qa = game / "PrivateQA"
    qa.mkdir()
    for file in ("PackageMedia.gd", "AndroidPrivateCheck.gd", "CognitionPackage.gd"):
        shutil.copyfile(game.parent / "tools/maptype_qa" / file, qa / file)
    shutil.copyfile(game / "Tests/LongspringCampaign.gd", qa / "LongspringCampaign.gd")
    # Append after Profiles, on which the opt-in Android media check depends.
    setting = 'Profiles="*res://Scripts/Profiles.gd"'
    require(read(p).count(setting) == 1, "Unexpected Profiles autoload")
    save(p, read(p).replace(setting, setting + '\nPrivateMediaCheck="*res://PrivateQA/AndroidPrivateCheck.gd"'))
    p = game / "export_presets.cfg"
    body = read(p)
    for old, new, count in [
        ('custom_features=""', 'custom_features="private_portrait_test"', 2),
        ("Assets/Presentation/SAbilityTest/*,", "", 2),
        ('package/unique_name="org.rhodesfit.frontiers"', f'package/unique_name="{PACKAGE}"', 1),
        ('package/name="无际纷争·拟合"', 'package/name="无际纷争·拟合（长泉镇私测）"', 1),
    ]:
        require(body.count(old) == count, f"Check private preset conversion: {old}")
        body = body.replace(old, new)
    require(body.count(".local_audio/*,.local_portraits/*") == 2 and "permissions/internet=true" in body,
            "Check raw source exclusions and network permission")
    save(p, body)


def android(stage, game, logs, godot, credentials):
    sdk = Path(os.getenv("ANDROID_HOME") or Path(os.environ["LOCALAPPDATA"]) / "Android/Sdk")
    bt = sdk / "build-tools/35.0.0"
    key = credentials / "round6-rework-private.p12"
    password = credentials / "private-signing-password.txt"
    require(key.is_file() and password.is_file(), "Private rework signing files unavailable")
    unsigned = stage / "unsigned.apk"
    aligned = stage / "aligned.apk"
    apk = stage / f"Arknights-Fit-{VERSION}-arm64.apk"
    run([godot, "--headless", "--path", game, "--export-release", "Android APK", unsigned],
        logs / "android-export.log", allowed_errors=(
            "ERROR: No project icon specified. Please specify one in the Project Settings under Application -> Config -> Icon",))
    run([bt / "zipalign.exe", "-P", "16", "-f", "4", unsigned, aligned], logs / "align.log")
    signer = bt / "apksigner.bat"
    run([signer, "sign", "--ks", key, "--ks-key-alias", "round6-rework", "--ks-pass",
         f"file:{password}", "--v4-signing-enabled", "false", "--out", apk, aligned], logs / "sign.log")
    sig = run([signer, "verify", "--verbose", "--print-certs", apk], logs / "signature.log")
    require(SIGNER in sig and all(f"v{i} scheme (APK Signature Scheme v{i}): true" in sig for i in [2, 3]),
            "Private certificate or v2/v3 signature mismatch")
    run([bt / "zipalign.exe", "-c", "-P", "16", "4", apk], logs / "verify-alignment.log")
    badge = run([bt / "aapt.exe", "dump", "badging", apk], logs / "apk-badging.log")
    for term in [f"name='{PACKAGE}'", f"versionName='{VERSION}'", f"versionCode='{ANDROID_VERSION_CODE}'",
                 "native-code: 'arm64-v8a'", "android.permission.INTERNET"]:
        require(term in badge, f"APK manifest missing {term}")
    with zipfile.ZipFile(apk) as z:
        require(z.testzip() is None, "APK CRC error")
        names = z.namelist()
        require(not any('/.local_audio/' in n or '/.local_portraits/' in n for n in names), "Raw source in APK")
        for resource in (game / PRIVATE).rglob("*"):
            if resource.suffix not in (".png", ".mp3", ".ogg", ".tres"):
                continue
            base = "assets/" + resource.relative_to(game).as_posix()
            remap = base + (".remap" if resource.suffix == ".tres" else ".import")
            targets = re.findall(rb'^path(?:\.\w+)?="res://([^"]+)"', z.read(remap), re.M)
            require(targets and all(z.getinfo("assets/" + t.decode()).file_size for t in targets), remap)
    return apk


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.getenv("GODOT_EXE") or "D:/你的世界/Godot_v4.5-stable_win64.exe")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--final", action="store_true", help="Use after the user's source freeze")
    group.add_argument("--prepare-only", action="store_true", help="Import and validate an isolated snapshot")
    group.add_argument("--rehearse-android", action="store_true", help="Also test signing; keep APK in TEMP")
    parser.add_argument("--credentials", type=Path,
                        default=Path(tempfile.gettempdir()) / "ak-round6-private-44fbda6c/rework")
    args = parser.parse_args()
    stage = Path(tempfile.mkdtemp(prefix="ak-maptype-"))
    logs = stage / "logs"
    logs.mkdir()
    print(f"Stage: {stage}", flush=True)
    game = snapshot(stage, logs)
    private_assets(game, logs)
    configure(game)
    # On a clean import Godot loads the custom theme before its font has been imported.
    config = game / "project.godot"
    configured = read(config)
    try:
        save(config, re.sub(r'^theme/custom=.*$', '', configured, flags=re.M))
        initial_import = [args.godot, "--headless", "--path", game, "--import"]
        try:
            run(initial_import, logs / "import-first.log")
        except subprocess.CalledProcessError as error:
            boot_log = read(logs / "import-first.log")
            if (error.returncode != 0xC0000005 or "[ DONE ] loading_editor_layout" not in boot_log
                    or "CrashHandlerException" not in boot_log):
                raise
            run(initial_import, logs / "import-retry.log")
    finally:
        save(config, configured)
    run([args.godot, "--headless", "--path", game, "--import"], logs / "import.log")
    changed = [game / "project.godot", game / "export_presets.cfg", *sorted((game / "PrivateQA").glob("*.gd")),
               *sorted(p for p in (game / PRIVATE).rglob("*") if p.is_file())]
    save(logs / "prepared-private-inputs.json", json.dumps(
        {p.relative_to(game).as_posix(): digest(p) for p in changed}, ensure_ascii=False, indent=1))
    if args.prepare_only:
        return
    exe = stage / f"Arknights-Fit-{VERSION}-x64.exe"
    run([args.godot, "--headless", "--path", game, "--export-release", "Windows x64", exe],
        logs / "windows-export.log")
    outputs = [exe]
    apk = None
    if args.final or args.rehearse_android:
        apk = android(stage, game, logs, args.godot, args.credentials)
        if args.final:
            outputs.append(apk)
    verify(exe, apk, logs, kill_gallery=args.final, version=VERSION)
    publish(stage, game, logs, outputs, args.final)


def publish(stage, game, logs, outputs, final):
    label = "双端冻结" if final else "试玩候选"
    dest = ROOT / "dist" / f"{VERSION}-{label}-{stage.name.removeprefix('ak-maptype-')}"
    dest.mkdir()
    for p in outputs:
        shutil.copyfile(p, dest / p.name)
        require(digest(dest / p.name) == digest(p), p.name)
    shutil.copyfile(game / "Assets/Fonts/SourceHanSerif-LICENSE.txt", dest / "SourceHanSerif-LICENSE.txt")
    save(dest / "SHA256SUMS.txt", "".join(f"{digest(p)}  {p.name}\n" for p in outputs))
    shutil.copytree(logs, dest / "验收")
    print(f"Delivery: {dest}", flush=True)


if __name__ == "__main__":
    main()
