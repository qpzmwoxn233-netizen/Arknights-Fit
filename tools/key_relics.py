# 把藏品图标的白底抠掉并裁边，供深色 UI 使用
import sys, os
from PIL import Image

root = r"D:\游戏\Arknights：无际纷争拟合"
dirs = [os.path.join(root, "godot", "Assets", "Relics"), os.path.join(root, "assets", "relics")]

def key(path):
    im = Image.open(path).convert("RGBA")
    px = im.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            m = min(r, g, b)
            if m >= 244:
                px[x, y] = (r, g, b, 0)
            elif m >= 214:
                # 软过渡
                px[x, y] = (r, g, b, int(a * (244 - m) / 30.0))
    bbox = im.getbbox()
    if bbox:
        pad = 2
        bbox = (max(0, bbox[0] - pad), max(0, bbox[1] - pad),
                min(w, bbox[2] + pad), min(h, bbox[3] + pad))
        im = im.crop(bbox)
    return im

for d in dirs:
    if not os.path.isdir(d):
        continue
    for fn in sorted(os.listdir(d)):
        if not fn.lower().endswith(".png"):
            continue
        p = os.path.join(d, fn)
        out = key(p)
        out.save(p)
        print("keyed", d.split(os.sep)[-1], fn, out.size)
