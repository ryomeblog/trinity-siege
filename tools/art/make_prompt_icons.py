"""コントローラーのボタン表示アイコンと称号バッジを PNG で生成する。python -I tools/art/make_prompt_icons.py"""
import os
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "ui", "prompts")
os.makedirs(OUT, exist_ok=True)
FONT = os.path.join(ROOT, "assets", "fonts", "Oswald-Variable.ttf")
S = 512  # draw large, downsample to 128

def font(px):
    f = ImageFont.truetype(FONT, px)
    try:
        f.set_variation_by_axes([700])
    except Exception:
        pass
    return f

def save(im, name):
    im.resize((128, 128), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))
    print("  -> assets/ui/prompts/%s.png" % name)

def face_button(letter, color):
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    d.ellipse([16, 16, S - 16, S - 16], fill=(11, 18, 34, 235), outline=color, width=26)
    f = font(300); bb = d.textbbox((0, 0), letter, font=f)
    d.text(((S - (bb[2] - bb[0])) / 2 - bb[0], (S - (bb[3] - bb[1])) / 2 - bb[1]), letter, font=f, fill=(244, 241, 234, 255))
    return im

def shoulder(label):
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    d.rounded_rectangle([16, 120, S - 16, S - 120], radius=80, fill=(11, 18, 34, 235), outline=(232, 199, 122, 255), width=22)
    f = font(190); bb = d.textbbox((0, 0), label, font=f)
    d.text(((S - (bb[2] - bb[0])) / 2 - bb[0], (S - (bb[3] - bb[1])) / 2 - bb[1]), label, font=f, fill=(244, 241, 234, 255))
    return im

def dpad():
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(im); w = 150
    for box in ([(S - w) / 2, 24, (S + w) / 2, S - 24], [24, (S - w) / 2, S - 24, (S + w) / 2]):
        d.rounded_rectangle(box, radius=30, fill=(11, 18, 34, 235), outline=(232, 199, 122, 255), width=20)
    c = S / 2
    for dx, dy in ((0, -1), (0, 1), (-1, 0), (1, 0)):
        x, y = c + dx * 170, c + dy * 170
        pts = [(x + dx * 40 - dy * 0, y + dy * 40 - dx * 0), (x - dy * 40 - dx * 20, y + dx * 40 - dy * 20), (x + dy * 40 - dx * 20, y - dx * 40 - dy * 20)]
        d.polygon(pts, fill=(244, 241, 234, 255))
    return im

def small_button(kind):
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    d.rounded_rectangle([60, 140, S - 60, S - 140], radius=116, fill=(11, 18, 34, 235), outline=(232, 199, 122, 255), width=20)
    if kind == "start":
        for y in (210, 256, 302):
            d.rectangle([180, y - 10, 332, y + 10], fill=(244, 241, 234, 255))
    else:
        d.rectangle([170, 200, 290, 280], outline=(244, 241, 234, 255), width=18)
        d.rectangle([220, 240, 340, 320], fill=(244, 241, 234, 255))
    return im

save(face_button("A", (111, 227, 168, 255)), "btn_a")
save(face_button("B", (255, 61, 94, 255)), "btn_b")
save(face_button("X", (95, 211, 255, 255)), "btn_x")
save(face_button("Y", (232, 199, 122, 255)), "btn_y")
save(shoulder("LB"), "btn_lb")
save(shoulder("RB"), "btn_rb")
save(shoulder("LT"), "btn_lt")
save(shoulder("RT"), "btn_rt")
save(dpad(), "btn_dpad")
save(small_button("start"), "btn_start")
save(small_button("select"), "btn_select")

# achievement / title badge (triangle medal, gold) and locked variant
for name, col, alpha in (("title_badge", (232, 199, 122), 255), ("title_badge_locked", (120, 130, 150), 200)):
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    d.polygon([(256, 30), (482, 440), (30, 440)], fill=(11, 18, 34, 240), outline=col + (alpha,), width=26)
    d.polygon([(256, 170), (356, 360), (156, 360)], fill=col + (alpha,))
    d.line([(150, 470), (362, 470)], fill=col + (alpha,), width=18)
    im.resize((256, 256), Image.LANCZOS).save(os.path.join(ROOT, "assets", "ui", name + ".png"))
    print("  -> assets/ui/%s.png" % name)
