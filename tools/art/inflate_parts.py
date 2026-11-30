"""パーツ画（表・裏）を膨らませて閉じた 3D メッシュにする（ユニットの 3D 表示用）。

  python -I tools/art/inflate_parts.py <id> [...]

入力：assets/characters/<id>/rig.json の model.parts（front/back の画像名・thick）と、
      extract_parts.py が切り出した assets/characters/<id>/rig/<画像名>.png・parts.json。
出力：assets/characters/<id>/mesh/<part>.obj（パーツ 1 つ = 閉じたメッシュ 1 つ）と
      assets/characters/<id>/mesh/<id>_atlas.png（全パーツの表・裏を詰めたテクスチャ）。

- 表の画像のアルファ（シルエット）の内側を格子で三角形分割し、縁からの距離 d に応じて ±Z に押し出す：
  depth = thick × dmax × sqrt(d / dmax)（dmax = パーツ内の最大距離）。縁は表と裏が同じ頂点で閉じる。
- 表面は表の画像、裏面は裏の画像（左右反転して表のシルエットの外接矩形に合わせ、アルファは表のものを使う）。
- 座標：1 シート px = 0.01（メッシュ単位）、x 右・y 上・z 手前。原点はパーツ画のシート座標 (0,0)。
  リグ（view/battle/unit3d）が pivot を引いて置く。法線は奥行きの勾配から求めて滑らかにする。
- 輪郭は描画時にアルファで切る（alpha scissor）。格子はシルエットより少し広く取る。
- parts[].trim_dim（0〜1）：そのパーツの金縁の輝度を下げる（BATTLE_REVIEW_CR_3：胴の細い金縁 −25%）。
"""
import json, math, os, sys
import numpy as np
import cv2
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
UNIT = 0.01
CELLS = 16          # 長辺あたりの格子数（頂点数の目安）
PAD = 2             # アトラス内の各画像の余白（px）


def load(cdir, name):
    return np.asarray(Image.open(os.path.join(cdir, "rig", name + ".png")).convert("RGBA")).astype(np.float32)


def fill_rgb(img, mask):
    """mask 外の画素の色を最も近い不透明画素の色で埋める（ミップマップや裏の位置ずれで縁に背景色が出ないように）。"""
    known = mask.astype(bool)
    if not known.any():
        return img[..., :3].copy()
    src = (~known).astype(np.uint8)
    _, lab = cv2.distanceTransformWithLabels(src, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    ys, xs = np.nonzero(known)
    # ラベルは既知画素（距離 0 の画素）ごとに 1 から振られる（走査順）
    table = np.zeros((lab.max() + 1, 3), np.float32)
    table[lab[ys, xs]] = img[ys, xs, :3]
    return table[lab]


def dim_gold(img, amount):
    """金色の縁（色相 35〜60°・彩度と明度が高い画素）の輝度を amount だけ下げる（細い金縁が光りすぎないように）。"""
    rgb = img[..., :3].clip(0, 255).astype(np.uint8)
    hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV).astype(np.float32)
    h, sat, v = hsv[..., 0] * 2.0, hsv[..., 1] / 255.0, hsv[..., 2] / 255.0
    m = ((h >= 35) & (h <= 60) & (sat > 0.35) & (v > 0.55)).astype(np.float32)
    m = cv2.GaussianBlur(m, (3, 3), 0)
    out = img.copy()
    out[..., :3] = img[..., :3] * (1.0 - amount * m[..., None])
    return out


def aligned_back(front, back):
    """裏の画像を左右反転し、表のシルエットの外接矩形に合わせて表の画素格子に写す。"""
    fa = front[..., 3] > 127
    ys, xs = np.nonzero(fa)
    fx0, fx1, fy0, fy1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    ba = back[..., 3] > 127
    ys2, xs2 = np.nonzero(ba)
    bx0, bx1, by0, by1 = xs2.min(), xs2.max() + 1, ys2.min(), ys2.max() + 1
    crop = back[by0:by1, bx0:bx1][:, ::-1]
    cm = ba[by0:by1, bx0:bx1][:, ::-1]
    crop_rgb = fill_rgb(crop, cm)
    rs = cv2.resize(crop_rgb, (int(fx1 - fx0), int(fy1 - fy0)), interpolation=cv2.INTER_AREA)
    out = np.zeros_like(front)
    out[fy0:fy1, fx0:fx1, :3] = rs
    out[..., :3] = fill_rgb(out, np.pad(np.ones((fy1 - fy0, fx1 - fx0), bool), ((fy0, out.shape[0] - fy1), (fx0, out.shape[1] - fx1))))
    out[..., 3] = front[..., 3]
    return out


def pack(images, scale):
    """[(key, rgba)] を棚詰めで 1 枚に。戻り値：atlas(np), {key: (x, y, w, h, sx, sy)}（sx = 縮小率）。"""
    items = []
    for key, im in images:
        h, w = im.shape[:2]
        nw, nh = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
        items.append((key, cv2.resize(im, (nw, nh), interpolation=cv2.INTER_AREA), w, h))
    items.sort(key=lambda it: -it[1].shape[0])
    for size in (512, 1024, 2048, 4096):
        x = y = rowh = 0
        place = {}
        ok = True
        for key, im, w, h in items:
            ih, iw = im.shape[:2]
            if x + iw + PAD * 2 > size:
                x = 0
                y += rowh
                rowh = 0
            if y + ih + PAD * 2 > size:
                ok = False
                break
            place[key] = (x + PAD, y + PAD, iw, ih, iw / w, ih / h)
            x += iw + PAD * 2
            rowh = max(rowh, ih + PAD * 2)
        if ok:
            atlas = np.zeros((size, size, 4), np.float32)
            for key, im, w, h in items:
                px, py, iw, ih = place[key][:4]
                atlas[py:py + ih, px:px + iw] = im
            return atlas, place
    raise SystemExit("atlas too large")


def build_mesh(front, thick, origin, uv_front, uv_back, atlas_size):
    h, w = front.shape[:2]
    mask = (front[..., 3] > 127).astype(np.uint8)
    dist = cv2.distanceTransform(mask, cv2.DIST_L2, 5)
    dmax = max(1.0, float(dist.max()))
    depth = thick * dmax * np.sqrt(np.clip(dist / dmax, 0, 1))
    depth = cv2.GaussianBlur(depth, (0, 0), max(1.0, dmax * 0.06))
    step = max(3.0, max(w, h) / CELLS)
    nx, ny = int(math.ceil(w / step)) + 1, int(math.ceil(h / step)) + 1
    cover = cv2.dilate(mask, np.ones((int(step * 2) | 1, int(step * 2) | 1), np.uint8))
    gx = np.minimum(np.arange(nx) * step, w - 1)
    gy = np.minimum(np.arange(ny) * step, h - 1)
    inside = np.zeros((ny, nx), bool)
    for j in range(ny):
        for i in range(nx):
            inside[j, i] = cover[int(gy[j]), int(gx[i])] > 0
    # 勾配（法線用）
    dzdx = cv2.Sobel(depth, cv2.CV_32F, 1, 0, ksize=5) / 32.0
    dzdy = cv2.Sobel(depth, cv2.CV_32F, 0, 1, ksize=5) / 32.0
    idx = -np.ones((ny, nx), int)
    V, N, UVf, UVb = [], [], [], []
    for j in range(ny):
        for i in range(nx):
            if not inside[j, i]:
                continue
            x, y = gx[i], gy[j]
            d = float(depth[int(y), int(x)])
            gxv, gyv = float(dzdx[int(y), int(x)]), float(dzdy[int(y), int(x)])
            idx[j, i] = len(V)
            V.append((x, y, d))
            # 画像の y は下向き、メッシュの y は上向き
            n = np.array([-gxv, gyv, 1.0])
            N.append(n / np.linalg.norm(n))
            UVf.append(((uv_front[0] + x * uv_front[4]) / atlas_size, (uv_front[1] + y * uv_front[5]) / atlas_size))
            UVb.append(((uv_back[0] + x * uv_back[4]) / atlas_size, (uv_back[1] + y * uv_back[5]) / atlas_size))
    quads = []
    for j in range(ny - 1):
        for i in range(nx - 1):
            a, b, c, d = idx[j, i], idx[j, i + 1], idx[j + 1, i + 1], idx[j + 1, i]
            if min(a, b, c, d) >= 0:
                quads.append((a, b, c, d))
    # 縁（格子の外周に接する頂点）は厚み 0 にして表裏を一致させる
    border = set()
    for j in range(ny):
        for i in range(nx):
            if idx[j, i] < 0:
                continue
            for dj, di in ((0, 1), (1, 0), (0, -1), (-1, 0)):
                jj, ii = j + dj, i + di
                if jj < 0 or ii < 0 or jj >= ny or ii >= nx or idx[jj, ii] < 0:
                    border.add(idx[j, i])
    nv = len(V)
    lines = ["# inflated part (tools/art/inflate_parts.py)"]
    ox, oy = origin
    for k, (x, y, d) in enumerate(V):
        dd = 0.0 if k in border else d
        lines.append("v %.4f %.4f %.4f" % ((ox + x) * UNIT, -(oy + y) * UNIT, dd * UNIT))
    for k, (x, y, d) in enumerate(V):
        dd = 0.0 if k in border else d
        lines.append("v %.4f %.4f %.4f" % ((ox + x) * UNIT, -(oy + y) * UNIT, -dd * UNIT))
    for u, v in UVf:
        lines.append("vt %.5f %.5f" % (u, 1.0 - v))
    for u, v in UVb:
        lines.append("vt %.5f %.5f" % (u, 1.0 - v))
    for n in N:
        lines.append("vn %.4f %.4f %.4f" % (n[0], n[1], n[2]))
    for n in N:
        lines.append("vn %.4f %.4f %.4f" % (-n[0], -n[1], -n[2]))
    # 表：反時計回り（+z から見て）。画像の y 下向き → メッシュでは上下反転しているので a,d,c / a,c,b
    for a, b, c, d in quads:
        for tri in ((a, d, c), (a, c, b)):
            lines.append("f " + " ".join("%d/%d/%d" % (t + 1, t + 1, t + 1) for t in tri))
    for a, b, c, d in quads:
        for tri in ((a, c, d), (a, b, c)):
            lines.append("f " + " ".join("%d/%d/%d" % (t + 1 + nv, t + 1 + nv, t + 1 + nv) for t in tri))
    return "\n".join(lines) + "\n", nv * 2, len(quads) * 4


def run(uid):
    cdir = os.path.join(ROOT, "assets", "characters", uid)
    rig = json.load(open(os.path.join(cdir, "rig.json"), encoding="utf-8"))
    meta = json.load(open(os.path.join(cdir, "rig", "parts.json"), encoding="utf-8"))
    model = rig["model"]
    imgs = []
    fronts = {}
    for p in model["parts"]:
        f = load(cdir, p["front"])
        if p.get("trim_dim"):
            f = dim_gold(f, float(p["trim_dim"]))
        fronts[p["name"]] = f
        imgs.append((p["name"] + "/f", np.dstack([fill_rgb(f, f[..., 3] > 127), f[..., 3]])))
        if p.get("back"):
            b = aligned_back(f, load(cdir, p["back"]))
            if p.get("trim_dim"):
                b = dim_gold(b, float(p["trim_dim"]))
        else:
            b = f[:, ::-1].copy()
            b = b[:, ::-1]
        imgs.append((p["name"] + "/b", b))
    atlas, place = pack(imgs, float(model.get("atlas_scale", 0.5)))
    size = atlas.shape[0]
    mdir = os.path.join(cdir, "mesh")
    os.makedirs(mdir, exist_ok=True)
    Image.fromarray(atlas.clip(0, 255).astype(np.uint8), "RGBA").save(os.path.join(mdir, uid + "_atlas.png"), optimize=True)
    total_v = total_t = 0
    for p in model["parts"]:
        name = p["name"]
        org = meta[p["front"]]["origin"]
        obj, nv, nt = build_mesh(fronts[name], float(p.get("thick", 0.5)), org, place[name + "/f"], place[name + "/b"], size)
        with open(os.path.join(mdir, name + ".obj"), "w", encoding="utf-8", newline="\n") as fh:
            fh.write(obj)
        total_v += nv
        total_t += nt
    print("%s: %d parts, %d verts, %d tris, atlas %dx%d" % (uid, len(model["parts"]), total_v, total_t, size, size))


if __name__ == "__main__":
    for u in sys.argv[1:]:
        run(u)
