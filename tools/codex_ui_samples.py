"""Pair original Notion spans with unscaled crops from CodexArchiveTest screenshots."""
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / "godot/docs/evidence/notion-codex"
FONTS = ROOT / "godot/Assets/Fonts"
ROWS = [
    ("platinum", "blue", "白金① · 标题"),
    ("platinum", "yellow", "白金① · 核心能力"),
    ("platinum-S", "purple", "白金⑤ · 标题"),
    ("platinum-S", "yellow", "白金⑤ · 永恒"),
    ("r18", "blue", "◆18 · 藏品名"),
    ("r18-effect", "red", "◆18 · 效果"),
    ("yanyou", "red_background", "炎佑 · 继承块背景"),
]


def read(path):
    return json.loads(path.read_text(encoding="utf-8"))


def original(block, palette, width, fonts):
    line = 34
    default = "#e9e7e2"
    glyphs = []
    x = y = 0
    for text, *formatting in block["rich_text"]:
        attrs = dict((attr[0], attr[1:]) for attr in (formatting[0] if formatting else []))
        colors = [block.get("format", {}).get("block_color", ""), *attrs.get("h", [])]
        fg, bg = default, None
        for color in colors:
            if color.endswith("_background"):
                bg = palette[color.removesuffix("_background")]["bg"]
            elif color in palette:
                fg = palette[color]["fg"]
            elif color == "default":
                fg = default
        font = fonts["bold" if "b" in attrs else "regular"]
        for char in text:
            step = font.getlength(char)
            if char == "\n" or x + step > width:
                x = 0
                y += line
            if char != "\n":
                glyphs.append((x, y, step, char, font, fg, bg))
                x += step
    image = Image.new("RGB", (width, y + line), "#15191e")
    draw = ImageDraw.Draw(image)
    for x, y, step, char, font, fg, bg in glyphs:
        if bg:
            draw.rectangle((x, y, x + step - 1, y + line - 1), fill=bg)
        draw.text((x, y + line * .49), char, font=font, fill=fg, anchor="lm")
    return image


def sheet(layout_file, raw, palette, fonts):
    run = read(layout_file)
    if run["errors"]:
        raise ValueError(f"{layout_file}: {run['errors']}")
    folder = layout_file.parent
    samples = {(s["file"], s["color"]): s for s in run["samples"]}
    rows = []
    for shot, color, label in ROWS:
        pieces = []
        for entrance in ("menu", "pause"):
            sample = samples[(f"{entrance}-{shot}.png", color)]
            x, y, w, h = sample["rect"]
            with Image.open(folder / sample["file"]) as image:
                pieces.append(image.crop((x, y, x + w, y + h)))
        source = raw[sample["block"]]
        rows.append((label, original(source, palette, 440, fonts), *pieces))
    widths = [max(row[i].width for row in rows) for i in (1, 2, 3)]
    left = [20, widths[0] + 36, widths[0] + widths[1] + 52]
    heights = [max(piece.height for piece in row[1:]) + 40 for row in rows]
    canvas = Image.new("RGB", (left[-1] + widths[2] + 20, 98 + sum(heights)), "#161a20")
    draw = ImageDraw.Draw(canvas)
    draw.text((20, 12), f"源码图鉴    {run['viewport']}   /   {run['scale']}%", font=fonts["bold"], fill="#ebe9e2")
    for x, name in zip(left, ("Notion 原始片段重排", "主菜单 · 游戏原图裁片", "局内暂停 · 游戏原图裁片")):
        draw.text((x, 54), name, font=fonts["regular"], fill="#c7cdd5")
    top = 94
    for row, height in zip(rows, heights):
        draw.line((20, top, canvas.width - 20, top), fill="#40505f")
        draw.text((20, top + 3), row[0], font=fonts["caption"], fill="#b9b4a8")
        for x, piece in zip(left, row[1:]):
            canvas.paste(piece, (x, top + 30))
        top += height
    canvas.save(folder / "对照.png")


if __name__ == "__main__":
    blocks = read(EVIDENCE / "blocks.json")["blocks"]
    colors = read(EVIDENCE / "palette-source.json")["dark_tokens"]
    faces = {k: ImageFont.truetype(str(FONTS / f"SourceHanSerifCN-{face}.otf"), px)
             for k, face, px in (("regular", "Regular", 22), ("bold", "Bold", 22), ("caption", "Regular", 16))}
    for layout in sorted((EVIDENCE / "ui").glob("*/layout.json")):
        sheet(layout, blocks, colors, faces)
