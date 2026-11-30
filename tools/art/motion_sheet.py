"""連番キャプチャ（capture_screen.gd --frames）を GIF とコンタクトシートにまとめる（動きの確認用）。

  python -I tools/art/motion_sheet.py .cache/motion/a [--crop x,y,w,h] [--cols 6] [--scale 0.5] [--fps 30]

<prefix>_000.png … を読み、<prefix>.gif と <prefix>_sheet.png を書き出す。
"""
import glob, sys
from PIL import Image


def main():
    prefix = sys.argv[1]
    crop = None
    cols = 6
    scale = 0.5
    fps = 10.0
    a = sys.argv[2:]
    for i, v in enumerate(a):
        if v == "--crop":
            crop = tuple(int(x) for x in a[i + 1].split(","))
        elif v == "--cols":
            cols = int(a[i + 1])
        elif v == "--scale":
            scale = float(a[i + 1])
        elif v == "--fps":
            fps = float(a[i + 1])
    files = sorted(glob.glob(prefix + "_[0-9][0-9][0-9].png"))
    if not files:
        print("no frames")
        return
    frames = []
    for f in files:
        im = Image.open(f).convert("RGB")
        if crop:
            x, y, w, h = crop
            im = im.crop((x, y, x + w, y + h))
        im = im.resize((max(1, int(im.width * scale)), max(1, int(im.height * scale))), Image.LANCZOS)
        frames.append(im)
    frames[0].save(prefix + ".gif", save_all=True, append_images=frames[1:], duration=int(1000 / fps), loop=0)
    w, h = frames[0].size
    rows = (len(frames) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * w, rows * h))
    for i, f in enumerate(frames):
        sheet.paste(f, ((i % cols) * w, (i // cols) * h))
    sheet.save(prefix + "_sheet.png")
    print(prefix + ".gif", prefix + "_sheet.png", len(frames), "frames")


if __name__ == "__main__":
    main()
