# Builds every ArrowKeys icon file from the one source drawing, assets/ArrowKeys.svg:
#   assets/ArrowKeys.icns       Mac app (Apple's icon grid: 824 of 1024 pixels, with its drop shadow). The keycap takes
#                               macOS's icon shape, which macOS 26 and later clip every app icon to: its own corners
#                               would lose the wall at the bottom
#   assets/ArrowKeys.png        Windows Store tiles (packaging/store/export-icons.py) and the Mac installer sidebar
#   assets/ArrowKeys.ico        Windows installer, shortcuts and tray
#   docs/images/icon-256.webp   README and the website's link preview
#   docs/images/favicon-64.webp the website's tab icon and header
# The menu bar icon, assets/ArrowKeysMenuTemplate.svg, is drawn apart (on the measures Ambitype and HotkeyAI use for
# theirs) and used as it is.
# Needs macOS (AppKit draws the SVG) and Pillow. Usage: python3 tools/icons/build-icons.py
import os, re, shutil, subprocess, sys, tempfile

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SOURCE = os.path.join(ROOT, "assets", "ArrowKeys.svg")
FLAT_INSET = 0.03       # Windows and the web: the keycap nearly fills the square
MAC_INSET = 100 / 1024  # Apple's macOS icon grid


def main() -> None:
    with tempfile.TemporaryDirectory() as work:
        rasterizer = os.path.join(work, "rasterize")
        subprocess.run(["swiftc", "-O", os.path.join(ROOT, "tools", "icons", "rasterize.swift"), "-o", rasterizer],
                       check=True)

        # The Mac icon draws the keycap itself, in macOS's shape and the SVG's colors, and the arrows over it.
        svg = open(SOURCE, encoding="utf-8").read()
        face = re.search(r'id="arrowkeys-face" fill="(#[0-9A-Fa-f]{6})"', svg)[1]
        wall = re.search(r'id="arrowkeys-edge" fill="(#[0-9A-Fa-f]{6})"', svg)[1]
        arrows = os.path.join(work, "arrows.svg")
        with open(arrows, "w", encoding="utf-8") as f:
            f.write(re.sub(r'<g id="arrowkeys-keycap">.*?</g>', "", svg, flags=re.S))

        def render(pixels: int, inset: float, shadow: bool = False, mac: bool = False) -> Image.Image:
            out = os.path.join(work, f"{pixels}-{inset}-{shadow}-{mac}.png")
            shape = ["squircle", face, wall] if mac else []
            subprocess.run([rasterizer, arrows if mac else SOURCE, out, str(pixels), str(inset), "1" if shadow else "0",
                            *shape], check=True)
            return Image.open(out).convert("RGBA")

        render(1024, FLAT_INSET).save(os.path.join(ROOT, "assets", "ArrowKeys.png"), optimize=True)

        # Each Windows size is drawn at its own size, so the small ones stay sharp. One pixel of margin per 32 (at least
        # one), as HotkeyAI's and Ambitype's tray icons have: the three keycaps are as big in the notification area.
        sizes = (16, 20, 24, 32, 40, 48, 64, 128, 256)
        icons = [render(n, max(1, round(n / 32)) / n) for n in sizes]
        icons[-1].save(os.path.join(ROOT, "assets", "ArrowKeys.ico"), sizes=[(n, n) for n in sizes],
                       append_images=icons[:-1])

        iconset = os.path.join(work, "ArrowKeys.iconset")
        os.mkdir(iconset)
        for points in (16, 32, 128, 256, 512):
            for scale in (1, 2):
                name = f"icon_{points}x{points}{'@2x' if scale == 2 else ''}.png"
                render(points * scale, MAC_INSET, shadow=True, mac=True).save(os.path.join(iconset, name))
        subprocess.run(["iconutil", "-c", "icns", iconset, "-o", os.path.join(ROOT, "assets", "ArrowKeys.icns")],
                       check=True)

        images = os.path.join(ROOT, "docs", "images")
        render(256, FLAT_INSET).save(os.path.join(images, "icon-256.webp"), lossless=True, method=6)
        render(64, FLAT_INSET).save(os.path.join(images, "favicon-64.webp"), lossless=True, method=6)


if __name__ == "__main__":
    if sys.platform != "darwin" or not shutil.which("swiftc"):
        sys.exit("Run this on a Mac with the Xcode command line tools.")
    main()
