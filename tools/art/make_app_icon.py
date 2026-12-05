"""ゲームアイコンの書き出し。python -I tools/art/make_app_icon.py
元画像 assets/ui/app_icon.png（1024、codex：docs/art/prompts/app_icon.md）から
  - assets/ui/app_icon.ico（Windows の exe・ウィンドウ用。256/128/64/48/32/24/16）
  - docs/readme/icon.jpg（README の見出し用 256）
を作る。16/24px は全体を縮めると人物がつぶれるので、顔に寄せて切り抜いてから縮める。"""
import os
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
src = Image.open(os.path.join(ROOT, "assets", "ui", "app_icon.png")).convert("RGBA")
w, h = src.size
face = src.crop((w // 8, h * 3 // 32, w * 7 // 8, h * 27 // 32))
imgs = []
for s in (256, 128, 64, 48, 32, 24, 16):
    base = face if s <= 24 else src
    imgs.append(base.resize((s, s), Image.LANCZOS))
ico = os.path.join(ROOT, "assets", "ui", "app_icon.ico")
imgs[0].save(ico, format="ICO", sizes=[(i.width, i.height) for i in imgs], append_images=imgs[1:])
jpg = os.path.join(ROOT, "docs", "readme", "icon.jpg")
src.resize((256, 256), Image.LANCZOS).convert("RGB").save(jpg, quality=92)
print("  ->", ico)
print("  ->", jpg)
