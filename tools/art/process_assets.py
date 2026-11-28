"""生成画像（.cache/gen）を資材（assets/）に加工する。何度実行してもよい（あるものだけ処理する）。

  python -I tools/art/process_assets.py            # 生成画像の加工＋手続き生成テクスチャ
  python -I tools/art/process_assets.py --no-proc  # 生成画像の加工のみ

- MAGENTA 背景（#FF00FF）をクロマキーで透過にし、余白を切り詰める
- ユニットの立ち絵から仮のスプライトシート（手続きアニメーション）と顔アイコンを作る
- VFX・ノイズのテクスチャは numpy で手続き生成する（白基調。色はシェーダーで付ける）
"""
import json, math, os, shutil, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageEnhance

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GEN = os.path.join(ROOT, ".cache", "gen")
A = lambda *p: os.path.join(ROOT, "assets", *p)

def ensure(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    return path

def src(job, name):
    p = os.path.join(GEN, job, name)
    return p if os.path.exists(p) else None

# ---------------------------------------------------------------- chroma key
def key_magenta(img):
    a = np.asarray(img.convert("RGB")).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    # "magentaness": high R and B, low G
    m = np.minimum(r, b) - g
    alpha = 1.0 - np.clip((m - 40.0) / (150.0 - 40.0), 0, 1)
    # despill only near the cut-out edge (within ~4px of background), so genuine violet/pink inside stays
    bg = Image.fromarray(((alpha < 0.5) * 255).astype(np.uint8), "L").filter(ImageFilter.MaxFilter(9))
    near = np.asarray(bg) > 0
    spill = np.clip(np.minimum(r, b) - g, 0, None)
    rr = np.where(near, r - spill, r)
    bb = np.where(near, b - spill, b)
    # semi-transparent edge pixels: also fade alpha by remaining magenta-ness
    alpha = np.where(near, alpha * (1.0 - np.clip(spill / 255.0, 0, 1) * 0.6), alpha)
    out = np.dstack([rr, g, bb, alpha * 255]).clip(0, 255).astype(np.uint8)
    im = Image.fromarray(out, "RGBA")
    # shrink alpha by 1px to remove fringe
    al = im.getchannel("A").filter(ImageFilter.MinFilter(3))
    im.putalpha(al)
    return im

def trim(im, margin=8):
    bbox = im.getchannel("A").point(lambda v: 255 if v > 12 else 0).getbbox()
    if not bbox:
        return im
    l, t, r, b = bbox
    return im.crop((max(0, l - margin), max(0, t - margin), min(im.width, r + margin), min(im.height, b + margin)))

def fit(im, max_w, max_h):
    s = min(max_w / im.width, max_h / im.height, 1.0)
    return im.resize((max(1, round(im.width * s)), max(1, round(im.height * s))), Image.LANCZOS)

def save(im, path):
    im.save(ensure(path), optimize=True)
    print("  ->", os.path.relpath(path, ROOT).replace("\\", "/"), im.size)

def keyed(job, name, path, max_w, max_h):
    s = src(job, name)
    if not s:
        return None
    im = fit(trim(key_magenta(Image.open(s))), max_w, max_h)
    save(im, path)
    return im

def copy_resized(job, name, path, w, h):
    s = src(job, name)
    if not s:
        return None
    im = Image.open(s).convert("RGB")
    # cover-crop to the target aspect
    tr = w / h
    if im.width / im.height > tr:
        nw = round(im.height * tr); x = (im.width - nw) // 2; im = im.crop((x, 0, x + nw, im.height))
    else:
        nh = round(im.width / tr); y = (im.height - nh) // 2; im = im.crop((0, y, im.width, y + nh))
    im = im.resize((w, h), Image.LANCZOS)
    save(im, path)
    return im

# ---------------------------------------------------------------- sprite sheets (仮)
CELL = 256
MOTIONS = {
    "guardian": "idle/walk/attack/hit/death/victory",
    "healer": "idle/walk/heal/hit/death/victory",
    "wizard": "idle/walk/cast/attack/hit/death/victory",
    "assassin": "idle/run/attack/tp_out/tp_in/special/hit/death/victory",
    "archer": "idle/walk/attack/triple_shot/hit/death/victory",
    "slime": "idle/move/attack/hit/death",
}
FRAMES = {"idle": 4, "walk": 6, "run": 6, "move": 6, "attack": 6, "cast": 6, "heal": 6, "special": 8,
          "triple_shot": 6, "hit": 3, "death": 6, "victory": 4, "tp_out": 5, "tp_in": 5}

def frame(still, motion, i, n):
    """still: RGBA fitted to ~CELL*0.86 tall. Returns a CELL x CELL frame (feet at bottom center)."""
    t = i / max(1, n - 1)
    sx = sy = 1.0; rot = 0.0; dx = dy = 0.0; alpha = 1.0; tint = None; bright = 1.0
    if motion == "idle":
        sy = 1.0 - 0.025 * math.sin(t * math.pi); sx = 1.0 + 0.012 * math.sin(t * math.pi)
    elif motion in ("walk", "run", "move"):
        ph = i / n * 2 * math.pi
        dy = -abs(math.sin(ph)) * (10 if motion == "run" else 6); rot = math.sin(ph) * (4 if motion != "move" else 0)
        if motion == "move": sy = 1.0 - 0.08 * abs(math.sin(ph)); sx = 1.0 + 0.06 * abs(math.sin(ph))
    elif motion in ("attack", "special", "triple_shot"):
        k = math.sin(t * math.pi)
        rot = -8 + 22 * t if t > 0.3 else -8 * (t / 0.3)
        dx = 18 * k if t > 0.3 else -8 * (t / 0.3)
        if motion == "special": bright = 1.0 + 0.6 * k
    elif motion in ("cast", "heal"):
        k = math.sin(t * math.pi); sy = 1.0 + 0.04 * k; dy = -6 * k; bright = 1.0 + 0.45 * k
    elif motion == "hit":
        dx = -10 * math.sin(t * math.pi); tint = (255, 90, 90) if i == 0 else None; bright = 1.4 if i == 0 else 1.0
    elif motion == "death":
        rot = 70 * t; dy = 20 * t; alpha = 1.0 - t
    elif motion == "victory":
        dy = -22 * math.sin(t * math.pi); sy = 1.0 + 0.04 * math.sin(t * math.pi)
    elif motion in ("tp_out", "tp_in"):
        k = t if motion == "tp_out" else 1 - t
        sx = 1.0 - 0.9 * k; sy = 1.0 + 0.25 * k; alpha = 1.0 - k; bright = 1.0 + k
    im = still
    if bright != 1.0:
        rgb = ImageEnhance.Brightness(im.convert("RGB")).enhance(bright); rgb.putalpha(im.getchannel("A")); im = rgb
    if tint:
        ov = Image.new("RGBA", im.size, tint + (110,)); ov.putalpha(im.getchannel("A").point(lambda v: v * 110 // 255)); im = Image.alpha_composite(im, ov)
    w, h = max(1, round(im.width * sx)), max(1, round(im.height * sy))
    im = im.resize((w, h), Image.LANCZOS)
    pad = Image.new("RGBA", (w * 2, h * 2), (0, 0, 0, 0)); pad.paste(im, (w // 2, h // 2))
    pad = pad.rotate(-rot, resample=Image.BICUBIC, center=(w, h + h // 2))  # rotate around feet
    if alpha < 1.0:
        pad.putalpha(pad.getchannel("A").point(lambda v: int(v * alpha)))
    cell = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    ox = CELL // 2 - w + round(dx); oy = CELL - 4 - (h + h // 2) + round(dy)
    cell.alpha_composite(pad, (max(-pad.width, ox), oy)) if ox >= 0 and oy >= 0 else cell.paste(pad, (ox, oy), pad)
    return cell

def sprite_sheet(uid, view):
    s = src(uid, f"{view}.png")
    if not s:
        return None
    still = trim(key_magenta(Image.open(s)), 2)
    still = fit(still, CELL * 0.82, CELL * 0.86) if uid != "slime" else fit(still, CELL * 0.5, CELL * 0.45)
    motions = MOTIONS[uid].split("/")
    cols = max(FRAMES[m] for m in motions)
    sheet = Image.new("RGBA", (cols * CELL, len(motions) * CELL), (0, 0, 0, 0))
    meta = {"cell": [CELL, CELL], "fps": 12, "origin": "bottom_center", "provisional": True, "motions": {}}
    for row, m in enumerate(motions):
        n = FRAMES[m]
        for i in range(n):
            sheet.alpha_composite(frame(still, m, i, n), (i * CELL, row * CELL))
        meta["motions"][m] = {"row": row, "frames": n, "loop": m in ("idle", "walk", "run", "move")}
    path = A("characters", uid, f"{uid}_{view}.png")
    save(sheet, path)
    with open(ensure(path.replace(".png", ".json")), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
    return still

def face_from_still(uid):
    s = src(uid, "front.png")
    if not s:
        return
    im = trim(key_magenta(Image.open(s)), 0)
    if uid == "slime":
        box = (0, 0, im.width, im.height)
    else:
        top = im.crop((0, 0, im.width, int(im.height * 0.42)))
        bb = top.getchannel("A").point(lambda v: 255 if v > 40 else 0).getbbox() or (0, 0, top.width, top.height)
        cx = (bb[0] + bb[2]) // 2; size = int(im.height * 0.36); cy = int(im.height * 0.2)
        box = (cx - size // 2, max(0, cy - size // 2), cx + size // 2, max(0, cy - size // 2) + size)
    face = im.crop(box)
    sq = Image.new("RGBA", (max(face.size),) * 2, (0, 0, 0, 0)); sq.paste(face, ((sq.width - face.width) // 2, (sq.height - face.height) // 2))
    save(sq.resize((256, 256), Image.LANCZOS), A("characters", uid, f"{uid}_face.png"))

# ---------------------------------------------------------------- procedural textures
def tile_noise(size, scale, octaves=4, seed=0):
    rng = np.random.default_rng(seed); out = np.zeros((size, size)); amp = 1.0; tot = 0
    fy = np.fft.fftfreq(size)[:, None]; fx = np.fft.fftfreq(size)[None, :]; fr = np.sqrt(fx * fx + fy * fy)
    for o in range(octaves):
        cutoff = scale * (2 ** o) / size
        filt = np.exp(-(fr / max(cutoff, 1e-6)) ** 2)
        n = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((size, size))) * filt))
        n = (n - n.mean()) / (n.std() + 1e-9)
        out += n * amp; tot += amp; amp *= 0.5
    out /= tot
    return (out - out.min()) / (out.max() - out.min())

def white_alpha(alpha):
    a = (np.clip(alpha, 0, 1) * 255).astype(np.uint8)
    rgb = np.full(a.shape + (3,), 255, np.uint8)
    return Image.fromarray(np.dstack([rgb, a]), "RGBA")

def grid(size):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    c = (size - 1) / 2
    return (x - c) / c, (y - c) / c

def procedural():
    S = 512
    x, y = grid(S); r = np.sqrt(x * x + y * y); th = np.arctan2(y, x)
    save(white_alpha(np.exp(-(r / 0.45) ** 2)), A("vfx", "soft_particle.png"))
    star = np.maximum(np.exp(-(np.abs(x) / 0.04) ** 1.2) * np.exp(-(np.abs(y) / 0.7) ** 2), np.exp(-(np.abs(y) / 0.04) ** 1.2) * np.exp(-(np.abs(x) / 0.7) ** 2))
    save(white_alpha(np.maximum(star, np.exp(-(r / 0.12) ** 2))), A("vfx", "spark.png"))
    rays = (0.5 + 0.5 * np.cos(th * 6)) ** 18 * np.exp(-r * 1.6)
    save(white_alpha(np.clip(np.exp(-(r / 0.1) ** 2) * 1.2 + np.exp(-(r / 0.5) ** 2) * 0.35 + rays, 0, 1)), A("vfx", "flare.png"))
    ring = np.exp(-((r - 0.75) / 0.06) ** 2) + 0.4 * np.exp(-((r - 0.75) / 0.18) ** 2)
    save(white_alpha(np.clip(ring, 0, 1)), A("vfx", "shockwave_ring.png"))
    lr = (0.5 + 0.5 * np.cos(th * 14 + np.sin(th * 3) * 2)) ** 6 * np.clip(1 - r, 0, 1) ** 1.5
    save(white_alpha(np.clip(lr, 0, 1)), A("vfx", "light_rays.png"))
    # slash arc (crescent)
    arc = np.exp(-((r - 0.7) / (0.12 * np.clip((th + 1.2) / 2.4, 0.05, 1))) ** 2) * ((th > -1.2) & (th < 1.2)) * np.clip((th + 1.2) / 1.2, 0, 1)
    save(white_alpha(np.clip(arc * 1.3, 0, 1)), A("vfx", "slash_arc.png"))
    # light pillar 256x1024
    yy, xx = np.mgrid[0:1024, 0:256].astype(np.float32); px = (xx - 127.5) / 127.5; py = yy / 1023
    save(white_alpha(np.exp(-(px / 0.35) ** 2) * (py ** 0.7) + 0.6 * np.exp(-(px / 0.08) ** 2) * py), A("vfx", "light_pillar.png"))
    # arrow trail 1024x128
    yy, xx = np.mgrid[0:128, 0:1024].astype(np.float32); px = xx / 1023; py = (yy - 63.5) / 63.5
    save(white_alpha(np.exp(-(py / (0.08 + 0.5 * px)) ** 2) * px ** 1.5), A("vfx", "arrow_trail.png"))
    # noise / mist / smoke
    n = tile_noise(S, 6, 5, 1); save(Image.fromarray((n * 255).astype(np.uint8), "L").convert("RGBA"), A("vfx", "noise_perlin.png"))
    m = tile_noise(S, 3, 4, 2); save(white_alpha(np.clip((m - 0.35) * 2.2, 0, 1) * np.exp(-(r / 0.8) ** 4)), A("vfx", "mist.png"))
    sm = tile_noise(S, 5, 4, 3); save(white_alpha(np.clip(sm * 1.4 - 0.2, 0, 1) * np.exp(-(r / 0.6) ** 2)), A("vfx", "smoke.png"))
    # magic circle with triangle (drawn large, downsampled)
    big = 2048; im = Image.new("L", (big, big), 0); d = ImageDraw.Draw(im); c = big / 2
    for rad, w in ((0.97, 14), (0.9, 6), (0.62, 10), (0.4, 6)):
        d.ellipse([c - rad * c, c - rad * c, c + rad * c, c + rad * c], outline=255, width=w)
    for k in range(72):
        a = k / 72 * 2 * math.pi; r1, r2 = 0.9 * c, (0.86 if k % 3 else 0.8) * c
        d.line([c + r1 * math.cos(a), c + r1 * math.sin(a), c + r2 * math.cos(a), c + r2 * math.sin(a)], fill=255, width=6)
    tri = [(c + 0.88 * c * math.cos(a), c + 0.88 * c * math.sin(a)) for a in (-math.pi / 2, math.pi / 6, 5 * math.pi / 6)]
    d.polygon(tri, outline=255, width=12)
    tri2 = [(c + 0.88 * c * math.cos(a), c + 0.88 * c * math.sin(a)) for a in (math.pi / 2, -math.pi / 6, 7 * math.pi / 6)]
    d.polygon(tri2, outline=180, width=6)
    for k in range(12):
        a = k / 12 * 2 * math.pi; px_, py_ = c + 0.76 * c * math.cos(a), c + 0.76 * c * math.sin(a); s = 26
        d.polygon([(px_, py_ - s), (px_ + s * 0.87, py_ + s * 0.5), (px_ - s * 0.87, py_ + s * 0.5)], outline=255, width=5)
    mc = np.asarray(im.filter(ImageFilter.GaussianBlur(2)).resize((1024, 1024), Image.LANCZOS)).astype(np.float32) / 255
    save(white_alpha(mc), A("vfx", "magic_circle_ground.png"))
    # triangle rune
    im = Image.new("L", (512, 512), 0); d = ImageDraw.Draw(im)
    d.polygon([(256, 40), (476, 420), (36, 420)], outline=255, width=18); d.polygon([(256, 170), (360, 350), (152, 350)], fill=255)
    d.line([(256, 40), (256, 420)], fill=160, width=6)
    save(white_alpha(np.asarray(im.filter(ImageFilter.GaussianBlur(1.5))).astype(np.float32) / 255), A("vfx", "triangle_rune.png"))
    # shards atlas 2x2
    im = Image.new("L", (512, 512), 0); d = ImageDraw.Draw(im); rng = np.random.default_rng(7)
    for qx in (0, 256):
        for qy in (0, 256):
            pts = [(qx + 128 + rng.uniform(40, 100) * math.cos(a), qy + 128 + rng.uniform(40, 100) * math.sin(a)) for a in sorted(rng.uniform(0, 2 * math.pi, 5))]
            d.polygon(pts, fill=255)
    save(white_alpha(np.asarray(im).astype(np.float32) / 255), A("vfx", "shard.png"))
    # slime splash droplets
    im = Image.new("L", (512, 512), 0); d = ImageDraw.Draw(im)
    for k in range(14):
        a = rng.uniform(0, 2 * math.pi); dist = rng.uniform(40, 200); s = rng.uniform(10, 34)
        cx, cy = 256 + dist * math.cos(a), 256 + dist * math.sin(a); d.ellipse([cx - s, cy - s, cx + s, cy + s], fill=255)
    d.ellipse([196, 196, 316, 316], fill=255)
    save(white_alpha(np.asarray(im.filter(ImageFilter.GaussianBlur(3))).astype(np.float32) / 255), A("vfx", "slime_splash.png"))
    # arena noises (tileable)
    w = tile_noise(512, 10, 4, 11); save(Image.fromarray((w * 255).astype(np.uint8), "L"), A("arena", "water_noise.png"))
    cl = tile_noise(1024, 4, 6, 12); save(Image.fromarray((np.clip((cl - 0.3) * 1.8, 0, 1) * 255).astype(np.uint8), "L"), A("arena", "cloud_noise.png"))

# ---------------------------------------------------------------- main
def main():
    print("[units]")
    for uid in MOTIONS:
        for view in ("front", "back"):
            sprite_sheet(uid, view)
        face_from_still(uid)
        keyed(uid, "parts.png", A("characters", uid, f"{uid}_parts.png"), 2048, 2048)
        copy_resized(uid, "card.png", A("cards", f"card_{uid}.png"), 768, 1024)
        if src(uid, "concept.png"):
            shutil.copyfile(src(uid, "concept.png"), ensure(os.path.join(ROOT, "docs", "art", "characters", f"{uid}_sheet.png")))
            print("  -> docs/art/characters/%s_sheet.png" % uid)
    copy_resized("assassin", "cutin.png", A("characters", "assassin", "assassin_cutin.png"), 1600, 400)
    print("[lumia]")
    copy_resized("lumia", "card.png", A("cards", "card_lumia.png"), 768, 1024)
    # lumia2 = ミニスカート版で作り直した全身立ち絵（オーナー決定 2026-11-28）
    keyed("lumia2" if src("lumia2", "keyart.png") else "lumia", "keyart.png", A("leaders", "lumia", "keyart.png"), 1200, 1800)
    keyed("lumia", "pose_vs.png", A("leaders", "lumia", "pose_vs.png"), 1100, 1450)
    keyed("lumia", "pose_victory.png", A("leaders", "lumia", "pose_victory.png"), 1100, 1450)
    if src("lumia", "card.png"):
        c = Image.open(src("lumia", "card.png")).convert("RGB"); W, H = c.size
        cx, cy, s = int(W * 0.53), int(H * 0.27), int(W * 0.40)
        save(c.crop((cx - s // 2, cy - s // 2, cx + s // 2, cy + s // 2)).resize((256, 256), Image.LANCZOS), A("leaders", "lumia", "face.png"))
    print("[towers]")
    for k in ("side", "center", "main"):
        for st in ("intact", "damaged", "ruin"):
            keyed("towers", f"{k}_{st}.png", A("towers", f"{k}_{st}.png"), 640, 640)
    keyed("towers", "bridge.png", A("arena", "bridge.png"), 512, 768)
    print("[misc]")
    copy_resized("misc", "ground_grass.png", A("arena", "ground_grass.png"), 1024, 1024)
    copy_resized("misc", "lane_stone.png", A("arena", "lane_stone.png"), 1024, 1024)
    s = src("misc", "backdrop.png")
    if s:
        save(Image.open(s).convert("RGB"), A("arena", "backdrop.png"))
    for rk in ("beginner", "bronze", "silver", "gold", "platinum", "master"):
        im = keyed("misc", f"rank_{rk}.png", A("ui", "ranks", f"{rk}.png"), 256, 256)
    for ld in ("ancient_wizard", "shadow_lord", "beast_king", "iron_emperor"):
        keyed("misc", f"sil_{ld}.png", A("leaders", ld, "silhouette.png"), 800, 1200)
    if "--no-proc" not in sys.argv:
        print("[procedural]")
        procedural()

if __name__ == "__main__":
    main()
