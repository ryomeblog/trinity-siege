"""戦闘ビジュアル刷新（2026-11）の codex 生成画像（.cache/gen/<job>/）を assets/ に加工する。何度実行してもよい（あるものだけ処理）。

  python -I tools/art/process_battle_art.py

- MAGENTA 背景 → 透過（process_assets.key_magenta と同じ処理）＋余白の切り詰め
- BLACK 背景の白い VFX → RGB 白・アルファ = 明るさ（色はシェーダーで付ける）
- タイル画像はそのまま縮小コピー
既存の資材は上書きしない（新しいフォルダ assets/towers/lumia/、assets/arena/field/、assets/arena/props/、assets/vfx/fx/ に出す）。
"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, os.path.dirname(__file__))
from process_assets import key_magenta, trim, fit, save, ROOT  # noqa: E402

GEN = os.path.join(ROOT, ".cache", "gen")
A = lambda *p: os.path.join(ROOT, "assets", *p)


def src(job, name):
    p = os.path.join(GEN, job, name)
    return p if os.path.exists(p) else None


def keyed(job, name, out, max_w, max_h, margin=6):
    s = src(job, name)
    if not s:
        return
    save(fit(trim(key_magenta(Image.open(s)), margin), max_w, max_h), out)


def tile(job, name, out, w, h):
    s = src(job, name)
    if not s:
        return
    save(Image.open(s).convert("RGB").resize((w, h), Image.LANCZOS), out)


def glow(job, name, out, size=512, gamma=1.0):
    s = src(job, name)
    if not s:
        return
    im = Image.open(s).convert("RGB")
    a = np.asarray(im).astype(np.float32) / 255.0
    lum = a.max(axis=2)
    # 黒の持ち上がり（圧縮ノイズ）を切る
    lum = np.clip((lum - 0.03) / 0.97, 0, 1) ** gamma
    # 端は 0 に（ビルボードの四角い縁が出ないように）
    h, w = lum.shape
    yy, xx = np.mgrid[0:h, 0:w]
    m = np.minimum.reduce([xx, yy, w - 1 - xx, h - 1 - yy]).astype(np.float32)
    lum *= np.clip(m / (0.03 * w), 0, 1)
    out_a = np.dstack([np.ones_like(lum), np.ones_like(lum), np.ones_like(lum), lum])
    img = Image.fromarray((out_a * 255).astype(np.uint8), "RGBA").resize((size, size), Image.LANCZOS)
    save(img, out)


def gray(job, name, out, size=512):
    s = src(job, name)
    if not s:
        return
    save(Image.open(s).convert("L").resize((size, size), Image.LANCZOS), out)


def main():
    # 塔（ルミア）：v3（DESIGN_REVIEW_CR のシルエット別 3 種＋可動部品）
    T = lambda n: A("towers", "lumia", n)
    for st in ["intact", "damaged", "ruin"]:
        keyed("v3_tower_side", f"side_{st}.png", T(f"side_{st}.png"), 768, 1024)
        # 中央塔は v4（低い二重環＋回転機構、BATTLE_REVIEW_CR_2）。無ければ v3
        if src("v4_center", f"center_{st}.png"):
            keyed("v4_center", f"center_{st}.png", T(f"center_{st}.png"), 1024, 768)
        else:
            keyed("v3_tower_center", f"center_{st}.png", T(f"center_{st}.png"), 1024, 768)
        keyed("v3_tower_main", f"main_{st}.png", T(f"main_{st}.png"), 1536, 1024)
    keyed("v3_tower_side", "side_sight.png", T("side_sight.png"), 512, 512)
    if src("v4_center", "center_rotor.png"):
        keyed("v4_center", "center_rotor.png", T("center_rotor.png"), 512, 512)
    else:
        keyed("v3_tower_center", "center_rotor.png", T("center_rotor.png"), 512, 512)
    # 橋の敷居と側面の影（v4）
    s = src("v4_bridge", "bridge_sill.png")
    if s:
        save(fit(trim(key_magenta(Image.open(s)), 2), 1024, 256), A("arena", "field", "bridge_sill.png"))
    glow("v4_bridge", "bridge_side_shadow.png", A("arena", "field", "bridge_shadow.png"), 512)
    keyed("v3_tower_main", "core_main.png", T("core_main.png"), 640, 640)
    # 戦場
    F = lambda n: A("arena", "field", n)
    tile("v3_arena", "ground_soil.png", F("ground_soil.png"), 1024, 1024)
    tile("v3_arena", "path_strip.png", F("path_strip.png"), 512, 1536)
    tile("v3_arena", "water_deep.png", F("water_deep.png"), 1024, 1024)
    tile("v3_arena", "riverbank.png", F("riverbank.png"), 1536, 512)
    for i in (1, 2, 3):
        s = src("v3_arena", f"bridge_{i}.png")
        if s:  # 橋は画像の縦横比のまま（切り詰めない）
            save(key_magenta(Image.open(s)).resize((1024, 512), Image.LANCZOS), F(f"bridge_{i}.png"))
    keyed("v3_arena", "tower_base.png", F("tower_base.png"), 1024, 1024, 0)
    tile("arena_tiles", "border_stone.png", F("border_stone.png"), 1536, 512)
    tile("arena_tiles", "outer_ground.png", F("outer_ground.png"), 1024, 1024)
    s = src("v3_props", "backdrop.png")
    if s:
        save(Image.open(s).convert("RGB").resize((2560, 1440), Image.LANCZOS), F("backdrop.png"))
    for p in ["flag", "balustrade", "stone_lantern"]:
        keyed("v3_props", f"{p}.png", A("arena", "props", f"{p}.png"), 640, 800)
    # VFX
    X = lambda n: A("vfx", "fx", n)
    for n in ["slash_heavy", "cross_slash", "magic_circle", "arcane_orb", "shock_ring", "light_column", "beam", "starburst"]:
        glow("vfx_a", f"{n}.png", X(f"{n}.png"), 1024 if n == "magic_circle" else 512)
    for n in ["feather", "arrow_bolt", "soul_wisp", "light_shard", "ground_crack", "dust_puff", "splat", "sparkle"]:
        glow("vfx_b", f"{n}.png", X(f"{n}.png"), 512)
    s = src("vfx_b", "debris.png")
    if s:  # 3x3 のシート。格子を保つため切り詰めない
        save(key_magenta(Image.open(s)).resize((768, 768), Image.LANCZOS), X("debris.png"))
    for n in ["spark", "glow_dot", "flare", "light_rays", "smoke", "mist", "blob_shadow", "light_pool"]:
        glow("vfx_c", f"{n}.png", X(f"{n}.png"), 256 if n in ["spark", "glow_dot"] else 512)
    gray("vfx_c", "noise_tile.png", X("noise_tile.png"), 512)
    for n in ["faction_sigil", "sigil_ring", "heal_arc"]:
        glow("v3_vfx", f"{n}.png", X(f"{n}.png"), 512)


if __name__ == "__main__":
    main()
