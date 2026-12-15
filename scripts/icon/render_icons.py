#!/usr/bin/env python3
"""把 make_icon.py 的 SVG 渲染成 PNG，并可写入 Flutter Android 资源。

  python3 render_icons.py            # 只出预览到 out/
  python3 render_icons.py --install  # 同时写入 android/.../res

依赖 macOS 自带 qlmanage（WebKit 渲染 SVG）与 Pillow。qlmanage 不保留透明，
所以每层各渲染一次黑底、一次白底，再由两者之差反推 alpha。
"""
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image, ImageChops

import make_icon as icon

HERE = Path(__file__).resolve().parent
OUT = HERE / "out"
RES = HERE.parents[1] / "android/app/src/main/res"
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def ql(svg_text, tmp, tag):
    src = Path(tmp) / f"{tag}.svg"
    src.write_text(svg_text, encoding="utf-8")
    subprocess.run(["qlmanage", "-t", "-s", "1024", "-o", tmp, str(src)],
                   check=True, capture_output=True)
    return Image.open(Path(tmp) / f"{tag}.svg.png").convert("RGB")


def render(name, tmp):
    on_black = ql(icon.build(name, bg="#000000"), tmp, name + "_k")
    on_white = ql(icon.build(name, bg="#FFFFFF"), tmp, name + "_w")
    # alpha = 1 - (白底 - 黑底)；颜色 = 黑底 / alpha
    diff = ImageChops.subtract(on_white, on_black).convert("L")
    alpha = diff.point(lambda v: 255 - v)
    rgba = on_black.copy()
    px, pa = rgba.load(), alpha.load()
    for y in range(rgba.height):
        for x in range(rgba.width):
            a = pa[x, y]
            if 0 < a < 255:
                r, g, b = px[x, y]
                px[x, y] = tuple(min(255, c * 255 // a) for c in (r, g, b))
    rgba.putalpha(alpha)
    return rgba


ADAPTIVE = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>
</adaptive-icon>
"""
COLORS = """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">{}</color>
</resources>
"""


def main(install):
    icon.main(OUT)
    with tempfile.TemporaryDirectory() as tmp:
        layers = {n: render(n, tmp) for n in ("icon_full", "icon_foreground", "icon_monochrome")}
    for n, im in layers.items():
        im.save(OUT / f"{n}.png")
    if not install:
        return
    for d, k in DENSITIES.items():
        folder = RES / f"mipmap-{d}"
        folder.mkdir(exist_ok=True)
        layers["icon_full"].resize((round(48 * k),) * 2, Image.LANCZOS).save(folder / "ic_launcher.png")
        for n, res in (("icon_foreground", "ic_launcher_foreground"),
                       ("icon_monochrome", "ic_launcher_monochrome")):
            layers[n].resize((round(108 * k),) * 2, Image.LANCZOS).save(folder / f"{res}.png")
    (RES / "mipmap-anydpi-v26").mkdir(exist_ok=True)
    (RES / "mipmap-anydpi-v26/ic_launcher.xml").write_text(ADAPTIVE, encoding="utf-8")
    (RES / "values/ic_launcher_colors.xml").write_text(COLORS.format(icon.GREEN), encoding="utf-8")
    print("installed into", RES)


if __name__ == "__main__":
    main("--install" in sys.argv)
