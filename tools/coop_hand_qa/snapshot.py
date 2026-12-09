"""Freeze the game inputs for reproducible independent Godot QA."""
import argparse
from datetime import datetime
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("project",type=Path)
    args.add_argument("evidence",type=Path)
    args.add_argument("--engine",type=Path,default=Path("D:/你的世界/Godot_v4.5-stable_win64.exe"))
    opt = args.parse_args()
    dst = Path(tempfile.mkdtemp(prefix="coop-hand-candidate-")) / "godot"
    dst.mkdir()
    opt.evidence.mkdir(parents=True,exist_ok=False)
    files = [opt.project / p for p in ("project.godot","export_presets.cfg")]
    for folder in ("Scripts","Assets","Scenes"):
        files.extend(p for p in (opt.project/folder).rglob("*") if p.is_file())
    output = {}
    for src in files:
        path = src.relative_to(opt.project)
        (dst/path).parent.mkdir(parents=True,exist_ok=True)
        shutil.copy2(src,dst/path)
        output[path.as_posix()] = digest(dst/path)
    changed = [str(p) for p in files if digest(p)!=output[p.relative_to(opt.project).as_posix()]]
    stamp = {"time":datetime.now().astimezone().isoformat(),"path":str(dst),"files":output,"changed_during_copy":changed}
    (opt.evidence/"source.json").write_text(json.dumps(stamp,ensure_ascii=False,indent=2),encoding="utf8")
    if changed: raise RuntimeError(("source changed while copying",changed))
    print(dst,flush=True)
    with (opt.evidence/"import.log").open("wb") as log:
        subprocess.run([opt.engine,"--headless","--path",dst,"--import"],stdout=log,stderr=subprocess.STDOUT,check=True)


if __name__ == "__main__":
    main()
