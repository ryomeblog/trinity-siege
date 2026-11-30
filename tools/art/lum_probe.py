"""静止画のグレースケール明度（0–255）を領域ごとに測る（BATTLE_REVIEW_CR_2 の明度目標の確認用）。

  python -I tools/art/lum_probe.py .cache/shots/x.png name:x,y,w,h [name:x,y,w,h ...]

各領域の平均と、中央値・標準偏差を出す。座標は画像のピクセル。
"""
import sys
import numpy as np
from PIL import Image


def main():
    im = np.asarray(Image.open(sys.argv[1]).convert("L")).astype(np.float32)
    for spec in sys.argv[2:]:
        name, r = spec.split(":")
        x, y, w, h = (int(v) for v in r.split(","))
        a = im[y:y + h, x:x + w]
        print(f"{name:10s} mean {a.mean():6.1f}  median {np.median(a):6.1f}  std {a.std():5.1f}")


if __name__ == "__main__":
    main()
