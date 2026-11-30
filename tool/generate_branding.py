#!/usr/bin/env python3
"""生成 QuickEFI 品牌图标。

设计：圆角方形蓝→青渐变底，白色字母 Q（圆环 + 右下斜尾），
环内一枚白色闪电，表达“快速启动”。

所有尺寸都由同一套 1024 归一化坐标绘制，每个尺寸独立 4× 超采样后
LANCZOS 缩小，避免小图标发虚。运行：

    python tool/generate_branding.py

依赖：Pillow、numpy。
"""

from __future__ import annotations

import json
import os
import re

import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

BRAND_START = (45, 125, 255)   # #2D7DFF
BRAND_END = (34, 199, 232)     # #22C7E8
WHITE = (255, 255, 255, 255)
SUPERSAMPLE = 4

# 1024 画布上的几何参数
TILE_RADIUS = 224
Q_CENTER = (512.0, 500.0)
Q_OUTER = 336.0
Q_STROKE = 128.0
TAIL_START = (704.0, 692.0)
TAIL_END = (808.0, 796.0)
BOLT = [
    (532.0, 406.0),
    (464.0, 514.0),
    (510.0, 514.0),
    (484.0, 598.0),
    (578.0, 484.0),
    (528.0, 484.0),
]


def gradient(size: int) -> Image.Image:
    """对角线性渐变（左上 → 右下）。"""
    y, x = np.mgrid[0:size, 0:size]
    t = (x + y) / max(1, 2 * (size - 1))
    channels = []
    for start, end in zip(BRAND_START, BRAND_END):
        channels.append((start + (end - start) * t).astype(np.uint8))
    alpha = np.full((size, size), 255, dtype=np.uint8)
    return Image.fromarray(
        np.dstack([channels[0], channels[1], channels[2], alpha]), "RGBA"
    )


def _round_rect_mask(size: int, radius: float, supersample: int) -> Image.Image:
    big = size * supersample
    mask = Image.new("L", (big, big), 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle(
        [0, 0, big - 1, big - 1],
        radius=max(0, round(radius * big / 1024.0)),
        fill=255,
    )
    return mask.resize((size, size), Image.Resampling.LANCZOS)


def _transform(point, scale: float, center=(512.0, 512.0)):
    return (
        center[0] + (point[0] - center[0]) * scale,
        center[1] + (point[1] - center[1]) * scale,
    )


def _draw_mark(size: int, content_scale: float = 1.0) -> Image.Image:
    """白色 Q + 闪电，返回透明底 RGBA。"""
    big = size * SUPERSAMPLE
    unit = big / 1024.0
    layer = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)

    center = _transform(Q_CENTER, content_scale)
    outer = Q_OUTER * content_scale
    stroke = Q_STROKE * content_scale

    def px(value: float) -> int:
        return max(1, int(round(value * unit)))

    cx, cy = center[0] * unit, center[1] * unit
    r = outer * unit
    draw.ellipse(
        [cx - r, cy - r, cx + r, cy + r],
        outline=WHITE,
        width=px(stroke),
    )

    start = _transform(TAIL_START, content_scale)
    end = _transform(TAIL_END, content_scale)
    x1, y1 = start[0] * unit, start[1] * unit
    x2, y2 = end[0] * unit, end[1] * unit
    draw.line([(x1, y1), (x2, y2)], fill=WHITE, width=px(stroke))
    cap = px(stroke) / 2.0
    for x, y in ((x1, y1), (x2, y2)):
        draw.ellipse([x - cap, y - cap, x + cap, y + cap], fill=WHITE)

    bolt = [_transform(point, content_scale) for point in BOLT]
    draw.polygon([(x * unit, y * unit) for x, y in bolt], fill=WHITE)

    return layer.resize((size, size), Image.Resampling.LANCZOS)


def render(size: int, *, rounded: bool = True, content_scale: float = 1.0) -> Image.Image:
    background = gradient(size)
    mark = _draw_mark(size, content_scale)

    result = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    if rounded:
        result.paste(
            background,
            (0, 0),
            _round_rect_mask(size, TILE_RADIUS, SUPERSAMPLE),
        )
    else:
        result.paste(background, (0, 0))
    result.alpha_composite(mark)
    return result


def save(image: Image.Image, relative_path: str) -> None:
    path = os.path.join(ROOT, relative_path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    image.save(path)
    print("wrote", relative_path, image.size)


SVG = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
  <defs>
    <linearGradient id="quickefi-bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#2D7DFF"/>
      <stop offset="1" stop-color="#22C7E8"/>
    </linearGradient>
  </defs>
  <rect width="1024" height="1024" rx="{TILE_RADIUS}" fill="url(#quickefi-bg)"/>
  <g fill="none" stroke="#FFFFFF" stroke-width="{int(Q_STROKE)}" stroke-linecap="round">
    <circle cx="{Q_CENTER[0]:g}" cy="{Q_CENTER[1]:g}" r="{Q_OUTER:g}"/>
    <path d="M{TAIL_START[0]:g} {TAIL_START[1]:g} L{TAIL_END[0]:g} {TAIL_END[1]:g}"/>
  </g>
  <path d="M{' L'.join(f'{x:g} {y:g}' for x, y in BOLT)} Z" fill="#FFFFFF"/>
</svg>
"""


def write_svg() -> None:
    path = os.path.join(ROOT, "assets/branding/quickefi-logo.svg")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(SVG)
    print("wrote assets/branding/quickefi-logo.svg")


def main() -> None:
    write_svg()

    master = render(1024)
    save(master, "assets/branding/quickefi-logo.png")

    # Flutter 运行时图标（窗口标题与关于页）
    save(render(60), "assets/data/Icon-App-60x60.png")
    save(render(120), "assets/data/2.0x/Icon-App-60x60.png")
    save(render(180), "assets/data/3.0x/Icon-App-60x60.png")

    # Windows ICO：多尺寸
    ico = render(256)
    ico_path = os.path.join(ROOT, "windows/runner/resources/app_icon.ico")
    ico.save(
        ico_path,
        format="ICO",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )
    print("wrote windows/runner/resources/app_icon.ico")

    # macOS appiconset
    for size in (16, 32, 64, 128, 256, 512, 1024):
        save(
            render(size),
            f"macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{size}.png",
        )

    # iOS appiconset：按 Contents.json 的文件名推导尺寸
    ios_dir = os.path.join(ROOT, "ios/Runner/Assets.xcassets/AppIcon.appiconset")
    with open(os.path.join(ios_dir, "Contents.json"), encoding="utf-8") as handle:
        contents = json.load(handle)
    for entry in contents.get("images", []):
        filename = entry.get("filename")
        if not filename:
            continue
        match = re.match(r"Icon-App-([\d.]+)x([\d.]+)@(\d)x\.png", filename)
        if not match:
            continue
        size = round(float(match.group(1)) * int(match.group(3)))
        save(render(size), f"ios/Runner/Assets.xcassets/AppIcon.appiconset/{filename}")

    # Android mipmap
    for folder, size in (
        ("mdpi", 48),
        ("hdpi", 72),
        ("xhdpi", 96),
        ("xxhdpi", 144),
        ("xxxhdpi", 192),
    ):
        save(
            render(size),
            f"android/app/src/main/res/mipmap-{folder}/ic_launcher.png",
        )

    # Web
    save(render(32), "web/favicon.png")
    save(render(192), "web/icons/Icon-192.png")
    save(render(512), "web/icons/Icon-512.png")
    save(
        render(192, rounded=False, content_scale=0.76),
        "web/icons/Icon-maskable-192.png",
    )
    save(
        render(512, rounded=False, content_scale=0.76),
        "web/icons/Icon-maskable-512.png",
    )


if __name__ == "__main__":
    main()
