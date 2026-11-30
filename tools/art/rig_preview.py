"""tools/unit_preview.gd の連番画像から GIF とコマ並べ（contact sheet）を作る。

  python -I tools/art/rig_preview.py <id> [--fps 15]

出力：.cache/rig_preview/<id>_<clip>.gif と .cache/rig_preview/<id>_<clip>_strip.png（コマを横に並べたもの）。
"""
import glob, os, re, sys
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))


def main():
    uid = sys.argv[1]
    fps = 15
    if "--fps" in sys.argv:
        fps = int(sys.argv[sys.argv.index("--fps") + 1])
    d = os.path.join(ROOT, ".cache", "rig_preview", uid)
    clips = {}
    for p in sorted(glob.glob(os.path.join(d, "*_[0-9][0-9][0-9].png"))):
        m = re.match(r"(.+)_(\d{3})\.png$", os.path.basename(p))
        clips.setdefault(m.group(1), []).append(p)
    for clip, files in clips.items():
        frames = [Image.open(f).convert("RGB") for f in files]
        out = os.path.join(ROOT, ".cache", "rig_preview", "%s_%s.gif" % (uid, clip))
        frames[0].save(out, save_all=True, append_images=frames[1:], duration=int(1000 / fps), loop=0, optimize=False)
        # コマ並べ（最大 12 コマ、縮小）
        step = max(1, len(frames) // 12)
        pick = frames[::step][:12]
        w, h = pick[0].size
        s = 0.5
        strip = Image.new("RGB", (int(w * s) * len(pick), int(h * s)))
        for i, f in enumerate(pick):
            strip.paste(f.resize((int(w * s), int(h * s)), Image.LANCZOS), (int(w * s) * i, 0))
        strip.save(os.path.join(ROOT, ".cache", "rig_preview", "%s_%s_strip.png" % (uid, clip)))
        print(out, len(frames), "frames")


if __name__ == "__main__":
    main()
