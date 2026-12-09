"""Read the public Notion operator/relic page trees into a replayable block snapshot."""
import concurrent.futures
import datetime as dt
import json
import time
import urllib.request
from pathlib import Path

BASE = Path(__file__).resolve().parents[1]
EVIDENCE = BASE / "godot/docs/evidence/notion-codex"
ROOTS = {"characters": "4226867b-7db2-8095-9e99-d1500ea937e8",
         "relics": "4286867b-7db2-80b9-8308-c6419f366fa4"}
ENDPOINT = "https://app.notion.com/api/v3/"


def post(method, args):
    req = urllib.request.Request(ENDPOINT + method, data=json.dumps(args).encode(),
                                 headers={"Content-Type": "application/json", "User-Agent": "Mozilla/5.0"})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(req, timeout=18) as response:
                return json.load(response)
        except OSError:
            if attempt == 2:
                raise
            time.sleep(1)


def extract(result):
    blocks = {}
    for key, record in result.get("recordMap", {}).get("block", {}).items():
        envelope = record["value"]
        value = envelope.get("value", envelope)
        if "type" not in value:
            continue
        block = {k: value[k] for k in ("id", "parent_id", "type", "content", "version", "last_edited_time") if k in value}
        block["rich_text"] = value.get("properties", {}).get("title", [])
        block["format"] = {k: v for k, v in value.get("format", {}).items()
                           if k in ("block_color", "transclusion_reference_pointer", "alias_pointer")}
        block["role"] = envelope.get("role", record.get("role"))
        blocks[key] = block
    return blocks


def load_page(page):
    blocks = extract(post("loadPageChunk", dict(pageId=page, limit=300, chunkNumber=0,
                                               cursor={"stack": []}, verticalColumns=False)))
    found = {}
    child_pages = set()
    frontier = [page]
    while frontier:
        missing = [key for key in frontier if key not in blocks]
        if missing:
            blocks.update(extract(post("syncRecordValues", {"requests": [
                {"table": "block", "id": key, "version": -1} for key in missing]})))
        following = []
        for key in frontier:
            if key in found:
                continue
            block = blocks[key]
            found[key] = block
            if key != page and block["type"] == "page":
                child_pages.add(key)
                continue
            following.extend(block.get("content", []))
            for run in block["rich_text"]:
                for tag in run[1] if len(run) > 1 else []:
                    if tag[0] == "p":
                        child_pages.add(tag[1])
        frontier = following
    return page, found, child_pages, dt.datetime.now().astimezone().isoformat(timespec="seconds")


def main():
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    snapshot = {"endpoint": ENDPOINT + "loadPageChunk", "roots": ROOTS, "reads": {}, "blocks": {}}
    pending = set(ROOTS.values())
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
        while pending:
            next_pages = set()
            for page, blocks, children, read_at in pool.map(load_page, sorted(pending)):
                snapshot["reads"][page] = read_at
                snapshot["blocks"].update(blocks)
                next_pages.update(children)
            pending = next_pages - snapshot["reads"].keys()
    (EVIDENCE / "blocks.json").write_text(json.dumps(snapshot, ensure_ascii=False, indent=1) + "\n", "utf8")
    print(len(snapshot["reads"]), "pages,", len(snapshot["blocks"]), "blocks")


if __name__ == "__main__":
    main()
