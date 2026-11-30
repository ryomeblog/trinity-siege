"""頭＋胴の「真横の投影幅 ÷ 正面の幅」を rig.json とメッシュから計算する（MOTION_REVIEW_CR：55〜65% が目標）。

  python -I tools/art/side_ratio.py [id ...]

武器・髪・影は含めない（parts の name が head / torso のもの。帽子のつばは装備扱い）。
"""
import json, os, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
UNIT = 0.01
BODY = ("head", "torso")


def extents(path):
    xs, zs = [], []
    for line in open(path, encoding="utf-8"):
        if line.startswith("v "):
            _, x, y, z = line.split()
            xs.append(float(x)); zs.append(float(z))
    return min(xs), max(xs), min(zs), max(zs)


def ratio(uid):
    rig = json.load(open(os.path.join(ROOT, "assets", "characters", uid, "rig.json"), encoding="utf-8"))
    m = rig["model"]
    x0 = z0 = 1e9
    x1 = z1 = -1e9
    for p in m["parts"]:
        if p["name"] not in BODY:
            continue
        a, b, c, d = extents(os.path.join(ROOT, "assets", "characters", uid, "mesh", p["name"] + ".obj"))
        sc = float(p.get("scale", 1.0))
        w = (b - a) / UNIT * sc
        cx = float(p["at"][0])
        x0, x1 = min(x0, cx - w / 2), max(x1, cx + w / 2)
        z = float(p.get("z", 0.0))
        z0, z1 = min(z0, z + c / UNIT * sc), max(z1, z + d / UNIT * sc)
    if x1 <= x0:
        return None
    return (z1 - z0) / (x1 - x0), x1 - x0, z1 - z0


if __name__ == "__main__":
    for u in sys.argv[1:] or ["guardian", "wizard", "healer", "assassin", "archer"]:
        r = ratio(u)
        if r:
            print("%-9s side/front = %.2f  (front %.0f px, side %.0f px)" % (u, r[0], r[1], r[2]))
