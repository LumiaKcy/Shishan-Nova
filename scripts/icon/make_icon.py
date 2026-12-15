#!/usr/bin/env python3
"""狮山日日新 应用图标生成器：华农绿单色底 + 米色小篆「獅」。

  python3 make_icon.py [out_dir]

输出 SVG：
  icon_full.svg        圆形完整图标（传统 mipmap / 宣传图）
  icon_foreground.svg  自适应图标前景层（透明底，字缩进安全区）
  icon_monochrome.svg  Android 13+ 主题图标单色层（只看 alpha）
转 PNG 与写入 Flutter 资源见 render_icons.py。
"""
import sys
from pathlib import Path

GREEN = "#00712F"      # 华农绿
CREAM = "#EFE3C8"

C = 512.0              # 画布中心（1024 x 1024）
GLYPH_BOX = 600        # 完整图标里字框边长

# ---------------------------------------------------------------- 小篆「獅」
# 狮本作獅：左「犬」，右「師」（𠂤 + 帀）。坐标在 100x100 字框内，玉箸篆等粗圆笔。
SHI_STROKE = 6.6
SHI = [
    # 犬：耳、头颈与脊背（下端回勾）、前足、后足与尾
    "M27,5 Q33,8 33,16",
    "M5,13 Q18,1 20,16 L20,68 Q20,92 5,96",
    "M20,38 Q10,42 5,56",
    "M20,52 Q31,56 31,70 Q31,82 24,84",
    # 𠂤：左竖与上下两个右弧
    "M41,4 L41,94",
    "M41,7 C57,7 57,47 41,47",
    "M41,51 C57,51 57,93 41,93",
    # 帀：上横、中竖、圆肩门形
    "M63,7 L98,7",
    "M80.5,7 L80.5,96",
    "M64,96 L64,47 Q64,30 80.5,30 Q97,30 97,47 L97,96",
]

# 篆刻刀味：轻微位移让笔画边缘毛涩，不再是矢量的光滑线
KNIFE_FILTER = ('<filter id="knife" x="-5%" y="-5%" width="110%" height="110%">'
                '<feTurbulence type="fractalNoise" baseFrequency="0.045" numOctaves="2" seed="7"/>'
                '<feDisplacementMap in="SourceGraphic" scale="7" xChannelSelector="R" '
                'yChannelSelector="G"/></filter>')


def glyph(color, box=GLYPH_BOX):
    s = box / 100
    x0 = C - box / 2
    strokes = "".join(f'<path d="{d}"/>' for d in SHI)
    return (f'<g filter="url(#knife)"><g transform="translate({x0:.1f},{x0:.1f}) scale({s:.4f})" '
            f'fill="none" stroke="{color}" stroke-width="{SHI_STROKE}" stroke-linecap="round" '
            f'stroke-linejoin="round">{strokes}</g></g>')


def svg(body, transform=None, bg=None):
    inner = "\n  ".join(body)
    if transform:
        inner = f'<g transform="{transform}">\n  {inner}\n  </g>'
    if bg:
        inner = f'<rect width="1024" height="1024" fill="{bg}"/>\n  ' + inner
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" '
            f'viewBox="0 0 1024 1024">\n  {inner}\n</svg>\n')


# 自适应图标：108dp 画布，安全区直径 66dp；字框 600 → 约 39dp，对角也在安全区内
FG_SCALE = 39 / 108 * 1024 / GLYPH_BOX
FG_TRANSFORM = f"translate({C},{C}) scale({FG_SCALE:.4f}) translate({-C},{-C})"


def build(name, bg=None):
    defs = f"<defs>{KNIFE_FILTER}</defs>"
    if name == "icon_full":
        return svg([defs, f'<circle cx="{C}" cy="{C}" r="512" fill="{GREEN}"/>', glyph(CREAM)], bg=bg)
    if name == "icon_foreground":
        return svg([defs, glyph(CREAM)], FG_TRANSFORM, bg)
    if name == "icon_monochrome":
        return svg([defs, glyph("#FFFFFF")], FG_TRANSFORM, bg)
    raise ValueError(name)


def main(out_dir):
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    for name in ("icon_full", "icon_foreground", "icon_monochrome"):
        (out / f"{name}.svg").write_text(build(name), encoding="utf-8")
    print("wrote SVGs to", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).parent / "out")
