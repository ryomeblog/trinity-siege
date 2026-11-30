"""カード UI とステータスアイコンの生成画像（.cache/gen/cards_ui, .cache/gen/stat_icons）を assets/ に加工する。

  python -I tools/art/process_cards.py

- プロンプト：docs/art/prompts/cards_ui.md / stat_icons.md（codex image_gen、MAGENTA 背景）
- マゼンタのクロマキーは process_assets.py と同じ処理
- カード枠は内側の窓もマゼンタ（透過の穴）。窓の位置を assets/ui/cards/frame_layout.json に書き出す
- アイコンシートは 4×3 の等分グリッドを切り分ける
- 飾り（docs/art/prompts/ui_ornaments.md）→ assets/ui/frames/、背景（screen_bg.md）→ assets/ui/bg/*.jpg
"""
import json, os, sys
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from process_assets import key_magenta, trim, fit, save, ROOT, GEN  # noqa: E402

OUT_CARDS = os.path.join(ROOT, "assets", "ui", "cards")
OUT_ICONS = os.path.join(ROOT, "assets", "ui", "icons")
ICON_NAMES = [
    "stat_hp", "stat_atk_phys", "stat_atk_magic", "stat_heal",
    "stat_interval", "stat_speed", "stat_range", "stat_target_ground",
    "stat_target_building", "stat_target_ally", "stat_count", "stat_resist",
]


def window_rect(im):
    """透過の穴（カード枠の内窓）：中心から上下左右に透明が続く範囲。"""
    a = np.asarray(im.getchannel("A"))
    h, w = a.shape
    cx, cy = w // 2, int(h * 0.42)
    def run(xs, ys):
        n = 0
        for x, y in zip(xs, ys):
            if a[y, x] > 40:
                break
            n += 1
        return n
    left = cx - run(range(cx, -1, -1), [cy] * (cx + 1))
    right = cx + run(range(cx, w), [cy] * (w - cx))
    top = cy - run([cx] * (cy + 1), range(cy, -1, -1))
    bottom = cy + run([cx] * (h - cy), range(cy, h))
    return [left / w, top / h, right / w, bottom / h]


def cards():
    layout = {}
    for name, max_w, max_h in [("frame_gold", 480, 640), ("frame_silver", 480, 640), ("frame_royal", 480, 640),
                               ("slot_empty", 480, 640), ("cost_gem", 160, 160), ("hand_tray", 1600, 400)]:
        p = os.path.join(GEN, "cards_ui", name + ".png")
        if not os.path.exists(p):
            print("  (missing)", p)
            continue
        im = key_magenta(Image.open(p))
        im = fit(trim(im, 2), max_w, max_h)
        save(im, os.path.join(OUT_CARDS, name + ".png"))
        if name.startswith("frame_"):
            layout[name] = {"size": [im.width, im.height], "window": [round(v, 4) for v in window_rect(im)]}
    if layout:
        path = os.path.join(OUT_CARDS, "frame_layout.json")
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            json.dump(layout, f, indent="\t")
            f.write("\n")
        print("  ->", os.path.relpath(path, ROOT), layout)


def icons():
    p = os.path.join(GEN, "stat_icons", "sheet.png")
    if not os.path.exists(p):
        print("  (missing)", p)
        return
    sheet = key_magenta(Image.open(p))
    cw, ch = sheet.width // 4, sheet.height // 3
    for i, name in enumerate(ICON_NAMES):
        x, y = (i % 4) * cw, (i // 4) * ch
        im = trim(sheet.crop((x, y, x + cw, y + ch)), 4)
        # 正方形に余白を足して中央へ
        s = max(im.width, im.height)
        sq = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        sq.paste(im, ((s - im.width) // 2, (s - im.height) // 2))
        save(fit(sq, 128, 128), os.path.join(OUT_ICONS, name + ".png"))


ROLE_NAMES = ["role_tank", "role_healer", "role_area", "role_assassin", "role_archer", "role_swarm", "state_adopted", "state_destroyed"]


TOWER_NAMES = ["tower_side", "tower_center", "tower_main", "tower_lock", "icon_versus", "icon_round", "marker_destroyed", "icon_speed"]


def role_icons(job="role_icons", names=None):
    """役割・状態アイコン（docs/art/prompts/role_icons.md / tower_icons.md、4×2 のシート）。"""
    names = names or ROLE_NAMES
    p = os.path.join(GEN, job, "sheet.png")
    if not os.path.exists(p):
        print("  (missing)", p)
        return
    sheet = key_magenta(Image.open(p))
    cw, ch = sheet.width // 4, sheet.height // 2
    for i, name in enumerate(names):
        x, y = (i % 4) * cw, (i // 4) * ch
        im = trim(sheet.crop((x, y, x + cw, y + ch)), 4)
        s = max(im.width, im.height)
        sq = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        sq.paste(im, ((s - im.width) // 2, (s - im.height) // 2))
        save(fit(sq, 128, 128), os.path.join(OUT_ICONS, name + ".png"))


def single_icons():
    """1 枚もののアイコン（docs/art/prompts/stat_icon_footprint.md）。"""
    for job, name in [("stat_icon_footprint", "stat_footprint")]:
        p = os.path.join(GEN, job, "icon.png")
        if not os.path.exists(p):
            print("  (missing)", p)
            continue
        im = trim(key_magenta(Image.open(p)), 4)
        s = max(im.width, im.height)
        sq = Image.new("RGBA", (s, s), (0, 0, 0, 0))
        sq.paste(im, ((s - im.width) // 2, (s - im.height) // 2))
        save(fit(sq, 128, 128), os.path.join(OUT_ICONS, name + ".png"))


def ornaments():
    """UI の飾り（panel_frame は 9-slice 用）。"""
    for name, max_w, max_h in [("panel_frame", 512, 512), ("nameplate", 1200, 300), ("ribbon_red", 2048, 256), ("result_band", 1600, 400)]:
        p = os.path.join(GEN, "ui_orn", name + ".png")
        if not os.path.exists(p):
            print("  (missing)", p)
            continue
        im = fit(trim(key_magenta(Image.open(p)), 0), max_w, max_h)
        save(im, os.path.join(ROOT, "assets", "ui", "frames", name + ".png"))


def backgrounds():
    """画面の背景（不透明。1920x1080 に cover で切り出す）。"""
    jobs = {"screen_bg": ["bg_home", "bg_deck", "bg_result_win", "bg_result_lose"],
            "screen_bg2": ["bg_leader", "bg_vs", "bg_settings", "bg_history"],
            "screen_bg3": ["bg_challenge", "bg_final_win", "bg_final_lose", "bg_final_draw"]}
    for job, name in [(j, n) for j, ns in jobs.items() for n in ns]:
        p = os.path.join(GEN, job, name + ".png")
        if not os.path.exists(p):
            print("  (missing)", p)
            continue
        im = Image.open(p).convert("RGB")
        tw, th = 1920, 1080
        s = max(tw / im.width, th / im.height)
        im = im.resize((round(im.width * s), round(im.height * s)), Image.LANCZOS)
        x, y = (im.width - tw) // 2, (im.height - th) // 2
        im = im.crop((x, y, x + tw, y + th))
        out = os.path.join(ROOT, "assets", "ui", "bg", name + ".jpg")
        os.makedirs(os.path.dirname(out), exist_ok=True)
        im.save(out, quality=90)
        print("  ->", os.path.relpath(out, ROOT), im.size)


if __name__ == "__main__":
    cards()
    icons()
    role_icons()
    role_icons("tower_icons", TOWER_NAMES)
    single_icons()
    ornaments()
    backgrounds()
