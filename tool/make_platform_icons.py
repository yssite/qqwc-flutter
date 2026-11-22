"""从 assets/brand/logo.png 生成 Windows (.ico)、iOS 与 macOS 的应用图标。

用法：python tool/make_platform_icons.py
"""

from __future__ import annotations

import os
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
MASTER = os.path.join(ROOT, "assets", "brand", "logo.png")
BG_COLOR = (10, 12, 17)  # #0A0C11


def flatten_rgb(im: Image.Image, size: int) -> Image.Image:
    """生成无透明通道的 RGB 图标（Apple iOS 要求 AppIcon 不含 alpha）。"""
    resized = im.resize((size, size), Image.LANCZOS)
    canvas = Image.new("RGB", (size, size), BG_COLOR)
    canvas.paste(resized, (0, 0), resized)
    return canvas


def main() -> None:
    master = Image.open(MASTER).convert("RGBA")

    # 1. Windows app_icon.ico
    win_ico = os.path.join(ROOT, "windows", "runner", "resources", "app_icon.ico")
    if os.path.isdir(os.path.dirname(win_ico)):
        master.save(
            win_ico,
            format="ICO",
            sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
        )
        print("Wrote", win_ico)

    # 2. iOS AppIcon.appiconset
    ios_dir = os.path.join(ROOT, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
    ios_icons = [
        ("Icon-App-20x20@1x.png", 20),
        ("Icon-App-20x20@2x.png", 40),
        ("Icon-App-20x20@3x.png", 60),
        ("Icon-App-29x29@1x.png", 29),
        ("Icon-App-29x29@2x.png", 58),
        ("Icon-App-29x29@3x.png", 87),
        ("Icon-App-40x40@1x.png", 40),
        ("Icon-App-40x40@2x.png", 80),
        ("Icon-App-40x40@3x.png", 120),
        ("Icon-App-60x60@2x.png", 120),
        ("Icon-App-60x60@3x.png", 180),
        ("Icon-App-76x76@1x.png", 76),
        ("Icon-App-76x76@2x.png", 152),
        ("Icon-App-83.5x83.5@2x.png", 167),
        ("Icon-App-1024x1024@1x.png", 1024),
    ]
    if os.path.isdir(ios_dir):
        for fname, px in ios_icons:
            flatten_rgb(master, px).save(os.path.join(ios_dir, fname))
        print("Wrote", len(ios_icons), "iOS icons to", ios_dir)

    # 3. macOS AppIcon.appiconset
    macos_dir = os.path.join(ROOT, "macos", "Runner", "Assets.xcassets", "AppIcon.appiconset")
    macos_icons = [
        ("app_icon_16.png", 16),
        ("app_icon_32.png", 32),
        ("app_icon_64.png", 64),
        ("app_icon_128.png", 128),
        ("app_icon_256.png", 256),
        ("app_icon_512.png", 512),
        ("app_icon_1024.png", 1024),
    ]
    if os.path.isdir(macos_dir):
        for fname, px in macos_icons:
            master.resize((px, px), Image.LANCZOS).save(os.path.join(macos_dir, fname))
        print("Wrote", len(macos_icons), "macOS icons to", macos_dir)


if __name__ == "__main__":
    main()
