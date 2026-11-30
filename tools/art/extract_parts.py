"""パーツ画（assets/characters/<id>/<id>_parts.png ほか）を 1 パーツずつの透過 PNG に切り出す。

  python -I tools/art/extract_parts.py --import <id> [--force]  # .cache/gen/<id>/battle_*.png を透過にして assets/ と docs/art/ に置く
  python -I tools/art/extract_parts.py --overview [id ...]  # rig.json の各シートの連結成分に番号を振った一覧を .cache/rig_preview/ に出す
  python -I tools/art/extract_parts.py [id ...]            # rig.json の "sheets" と各パーツの "pick" から切り出す

- アルファの連結成分（少し膨張させて髪の房などの小片をまとめる）を 1 パーツとみなす。
- rig.json の images[name] = [sheet, x, y]：そのシート座標を含む成分を name として書き出す。
  点を複数並べると（[sheet, x, y, x2, y2, ...]）それらの成分を 1 枚に合成する。
  末尾に "crop", x0, y0, x1, y1 を付けると、その矩形の中だけを切り出す（杖頭だけ別パーツにする等）。
- 出力：assets/characters/<id>/rig/<name>.png（成分の外接矩形＋余白 4px）と
  rig/parts.json（name → {size:[w,h], origin:[x,y] = シート上の左上}）。
- シートが MAGENTA 背景（codex 生成の生画像）の場合は #FF00FF からの色距離で透過にしてから使う（紫の衣装を残す）。
"""
import json, os, sys
import numpy as np
import cv2
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
UNITS = ["guardian", "healer", "wizard", "assassin", "archer", "slime"]
PAD = 4


def key_magenta_strict(im):
    """#FF00FF 背景を透過にする。内側は不透明のまま（紫の衣装を透かさない）、縁の 3px だけ
    「太い輪郭線（濃紺）と背景の混色」とみなしてアルファを推定し、背景色を差し引いて色を戻す。"""
    p = np.asarray(im.convert("RGB")).astype(np.float32)
    M = np.array([255.0, 0.0, 255.0], np.float32)
    d = np.sqrt(((p - M) ** 2).sum(-1))
    hard = (d > 90).astype(np.uint8)
    inner = cv2.distanceTransform(hard, cv2.DIST_L2, 3)
    soft = np.clip((d - 30.0) / 250.0, 0.0, 1.0)
    a = np.where(inner > 3.0, 1.0, soft)
    a = np.where(d < 30, 0.0, a)
    safe = np.maximum(a, 1e-3)[..., None]
    c = (p - (1.0 - a[..., None]) * M) / safe
    c = np.where(a[..., None] > 0.02, c, 0.0).clip(0, 255)
    out = np.dstack([c, a * 255.0]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def load_sheet(path):
    im = Image.open(path)
    if im.mode == "RGBA" and np.asarray(im)[..., 3].min() < 10:
        return im.convert("RGBA")
    return key_magenta_strict(im)


def components(im, dilate=3, min_area=400):
    a = np.asarray(im)[..., 3]
    mask = (a > 24).astype(np.uint8)
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (dilate, dilate))
    grown = cv2.dilate(mask, k)
    n, lab = cv2.connectedComponents(grown, connectivity=8)
    lab = lab * mask  # 元のアルファがある画素だけ
    comps = []
    for i in range(1, n):
        ys, xs = np.nonzero(lab == i)
        if len(xs) < min_area:
            continue
        comps.append({"id": i, "bbox": [int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1], "area": int(len(xs))})
    return lab, comps


def overview(uid, name, path):
    im = load_sheet(path)
    lab, comps = components(im)
    bg = Image.new("RGBA", im.size, (40, 40, 48, 255))
    bg.alpha_composite(im)
    arr = cv2.cvtColor(np.asarray(bg), cv2.COLOR_RGBA2BGR).copy()
    for c in comps:
        l, t, r, b = c["bbox"]
        cv2.rectangle(arr, (l, t), (r, b), (0, 255, 0), 2)
        cv2.putText(arr, "%d (%d,%d)" % (c["id"], (l + r) // 2, (t + b) // 2), (l + 2, t + 22), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 255, 255), 2)
    # 100px グリッド
    for x in range(0, im.width, 100):
        cv2.line(arr, (x, 0), (x, 8), (255, 255, 255), 1)
        cv2.putText(arr, str(x), (x + 2, 18), cv2.FONT_HERSHEY_SIMPLEX, 0.4, (255, 255, 255), 1)
    for y in range(0, im.height, 100):
        cv2.line(arr, (0, y), (8, y), (255, 255, 255), 1)
        cv2.putText(arr, str(y), (2, y - 2), cv2.FONT_HERSHEY_SIMPLEX, 0.4, (255, 255, 255), 1)
    out = os.path.join(ROOT, ".cache", "rig_preview", "parts_%s_%s.png" % (uid, name))
    os.makedirs(os.path.dirname(out), exist_ok=True)
    cv2.imwrite(out, arr)
    print(out, len(comps), "components")
    for c in comps:
        print("  ", c)


def extract(uid):
    cdir = os.path.join(ROOT, "assets", "characters", uid)
    rig = json.load(open(os.path.join(cdir, "rig.json"), encoding="utf-8"))
    sheets = {}
    for sname, rel in rig["sheets"].items():
        im = load_sheet(os.path.join(ROOT, rel))
        lab, _ = components(im)
        sheets[sname] = (im, lab)
    outdir = os.path.join(cdir, "rig")
    os.makedirs(outdir, exist_ok=True)
    meta = {}
    for pname in rig["images"]:
        pick = list(rig["images"][pname])
        crop = None
        if "crop" in pick:   # [..., "crop", x0, y0, x1, y1]：成分のうちこのシート矩形だけを切り出す
            ci = pick.index("crop")
            crop = [int(v) for v in pick[ci + 1:ci + 5]]
            pick = pick[:ci]
        sname = pick[0]
        im, lab = sheets[sname]
        ids = set()
        for k in range(1, len(pick), 2):
            v = int(lab[int(pick[k + 1]), int(pick[k])])
            if v == 0:
                raise SystemExit("%s/%s: pick (%s,%s) is empty" % (uid, pname, pick[k], pick[k + 1]))
            ids.add(v)
        sel = np.isin(lab, list(ids))
        if crop:
            box = np.zeros_like(sel)
            box[crop[1]:crop[3], crop[0]:crop[2]] = True
            sel &= box
        ys, xs = np.nonzero(sel)
        l, t = max(0, xs.min() - PAD), max(0, ys.min() - PAD)
        r, b = min(im.width, xs.max() + 1 + PAD), min(im.height, ys.max() + 1 + PAD)
        arr = np.asarray(im).copy()
        # 他の成分の画素を消す（膨張で拾った隣のパーツの縁を除く）
        keep = cv2.dilate(sel.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0
        arr[..., 3] = np.where(keep, arr[..., 3], 0)
        crop = Image.fromarray(arr[t:b, l:r], "RGBA")
        crop.save(os.path.join(outdir, pname + ".png"), optimize=True)
        meta[pname] = {"size": [int(r - l), int(b - t)], "origin": [int(l), int(t)], "sheet": sname}
    with open(os.path.join(outdir, "parts.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(meta, f, indent=1, ensure_ascii=False)
        f.write("\n")
    print(uid, len(meta), "parts ->", os.path.relpath(outdir, ROOT))


IMPORTS = [  # (.cache/gen/<id>/ の生成画像, 置き先)
    ("battle_parts_front.png", "assets/characters/{id}/{id}_parts_battle_front.png"),
    ("battle_parts_back.png", "assets/characters/{id}/{id}_parts_battle_back.png"),
    ("battle_front.png", "docs/art/characters/{id}_battle_front.png"),
    ("battle_back.png", "docs/art/characters/{id}_battle_back.png"),
]


def import_gen(uid, force):
    """codex の生成画像（MAGENTA 背景）を透過にして置く。既存ファイルは --force が無ければ上書きしない。"""
    for name, dst in IMPORTS:
        s = os.path.join(ROOT, ".cache", "gen", uid, name)
        d = os.path.join(ROOT, dst.format(id=uid))
        if not os.path.exists(s):
            continue
        if os.path.exists(d) and not force:
            print("  skip (exists)", os.path.relpath(d, ROOT))
            continue
        os.makedirs(os.path.dirname(d), exist_ok=True)
        key_magenta_strict(Image.open(s)).save(d, optimize=True)
        print("  ->", os.path.relpath(d, ROOT))


def main():
    args = sys.argv[1:]
    ids = [a for a in args if not a.startswith("--")]
    if "--import" in args:
        for uid in ids:
            import_gen(uid, "--force" in args)
        return
    if "--overview" in args:
        for uid in ids or UNITS:
            rp = os.path.join(ROOT, "assets", "characters", uid, "rig.json")
            if os.path.exists(rp):
                sheets = json.load(open(rp, encoding="utf-8"))["sheets"]
            else:
                sheets = {"front": "assets/characters/%s/%s_parts.png" % (uid, uid)}
            for sname, rel in sheets.items():
                overview(uid, sname, os.path.join(ROOT, rel))
        return
    for uid in (ids or UNITS):
        if os.path.exists(os.path.join(ROOT, "assets", "characters", uid, "rig.json")):
            extract(uid)


if __name__ == "__main__":
    main()
