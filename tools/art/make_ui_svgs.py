"""UI の SVG（ロゴ・紋章・魔法陣・アイコン 20 種）を生成する。python -I tools/art/make_ui_svgs.py
アイコンは白（#FFFFFF）の線で描く。Godot 側で modulate して色を付ける。"""
import math, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
UI = os.path.join(ROOT, "assets", "ui")
os.makedirs(os.path.join(UI, "icons"), exist_ok=True)

def write(path, body):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(body)
    print("  ->", os.path.relpath(path, ROOT).replace("\\", "/"))

GOLD = "#E8C77A"; LIGHT = "#FFF1C9"

# emblem: outer triangle outline + filled inner triangle
write(os.path.join(UI, "emblem.svg"), f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120" width="240" height="240">
<polygon points="60,6 114,108 6,108" fill="none" stroke="{GOLD}" stroke-width="6" stroke-linejoin="round"/>
<polygon points="60,44 86,92 34,92" fill="{GOLD}"/>
<line x1="60" y1="6" x2="60" y2="30" stroke="{LIGHT}" stroke-width="2"/>
</svg>
''')

# logo: emblem + wordmark as outlined shapes would need the font; keep text but convert-ready (Cinzel)
write(os.path.join(UI, "logo.svg"), f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 900 160" width="1800" height="320">
<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{LIGHT}"/><stop offset="1" stop-color="{GOLD}"/></linearGradient></defs>
<g transform="translate(10,14)">
<polygon points="66,4 128,124 4,124" fill="none" stroke="url(#g)" stroke-width="7" stroke-linejoin="round"/>
<polygon points="66,50 96,106 36,106" fill="url(#g)"/>
</g>
<text x="170" y="112" font-family="Cinzel, serif" font-weight="800" font-size="84" letter-spacing="10" fill="url(#g)">TRINITY SIEGE</text>
<rect x="172" y="128" width="700" height="2" fill="{GOLD}" opacity=".6"/>
</svg>
''')

# magic circle (UI background)
parts = []
c = 500
for r, w, dash in ((480, 6, None), (440, 3, "4 22"), (310, 5, None), (200, 3, None)):
    parts.append(f'<circle cx="{c}" cy="{c}" r="{r}" stroke-width="{w}"' + (f' stroke-dasharray="{dash}"' if dash else "") + "/>")
for k in range(48):
    a = k / 48 * 2 * math.pi; r1, r2 = 440, (420 if k % 4 else 400)
    parts.append(f'<line x1="{c + r1 * math.cos(a):.1f}" y1="{c + r1 * math.sin(a):.1f}" x2="{c + r2 * math.cos(a):.1f}" y2="{c + r2 * math.sin(a):.1f}" stroke-width="3"/>')
tri = " ".join(f"{c + 430 * math.cos(a):.1f},{c + 430 * math.sin(a):.1f}" for a in (-math.pi / 2, math.pi / 6, 5 * math.pi / 6))
tri2 = " ".join(f"{c + 430 * math.cos(a):.1f},{c + 430 * math.sin(a):.1f}" for a in (math.pi / 2, -math.pi / 6, 7 * math.pi / 6))
parts.append(f'<polygon points="{tri}" stroke-width="6"/>')
parts.append(f'<polygon points="{tri2}" stroke-width="2" opacity=".6"/>')
for k in range(6):
    a = k / 6 * 2 * math.pi - math.pi / 2; x, y = c + 255 * math.cos(a), c + 255 * math.sin(a)
    parts.append(f'<polygon points="{x:.1f},{y - 18:.1f} {x + 15.6:.1f},{y + 9:.1f} {x - 15.6:.1f},{y + 9:.1f}" stroke-width="3"/>')
write(os.path.join(UI, "magic_circle.svg"), f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000" width="1000" height="1000"><g fill="none" stroke="{GOLD}">' + "".join(parts) + "</g></svg>\n")

# icons (24x24, white stroke)
S = 'fill="none" stroke="#FFFFFF" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"'
F = 'fill="#FFFFFF"'
icons = {
    "back": f'<path {S} d="M15 5 8 12l7 7"/>',
    "settings": f'<g {S}><circle cx="12" cy="12" r="3.2"/><path d="M12 2.5v3M12 18.5v3M2.5 12h3M18.5 12h3M5.3 5.3l2.1 2.1M16.6 16.6l2.1 2.1M5.3 18.7l2.1-2.1M16.6 7.4l2.1-2.1"/></g>',
    "pause": f'<g {F}><rect x="6" y="5" width="4" height="14" rx="1"/><rect x="14" y="5" width="4" height="14" rx="1"/></g>',
    "play": f'<polygon {F} points="7,4.5 19.5,12 7,19.5"/>',
    "step_back": f'<g {F}><rect x="5" y="5" width="2.6" height="14"/><polygon points="19,5 9,12 19,19"/></g>',
    "step_forward": f'<g {F}><polygon points="5,5 15,12 5,19"/><rect x="16.4" y="5" width="2.6" height="14"/></g>',
    "speed": f'<g {F}><polygon points="3,6 11,12 3,18"/><polygon points="11,6 19,12 11,18"/></g>',
    "close": f'<path {S} d="M6 6l12 12M18 6 6 18"/>',
    "replay": f'<g {S}><path d="M4 12a8 8 0 1 0 2.4-5.7"/><path d="M4 4v4.5h4.5"/></g>',
    "history": f'<g {S}><circle cx="12" cy="12" r="8.5"/><path d="M12 7v5l3.5 2"/></g>',
    "deck": f'<g {S}><rect x="4" y="6" width="11" height="14" rx="1.5"/><path d="M8 3.5h10.5a1.5 1.5 0 0 1 1.5 1.5v12.5"/></g>',
    "challenge": f'<g {S}><path d="M12 3 21 20H3z"/><path d="M12 9v5"/><circle cx="12" cy="17" r=".6" fill="#FFFFFF"/></g>',
    "cost_gem": f'<polygon {F} points="12,2 20,8 20,16 12,22 4,16 4,8"/>',
    "attempt": f'<polygon {F} points="12,3 21.5,20 2.5,20"/>',
    "tower_alive": f'<g {S}><path d="M7 21V9l-2-2V3h3v2h2V3h4v2h2V3h3v4l-2 2v12z"/><path d="M10.5 21v-4h3v4"/></g>',
    "tower_broken": f'<g {S}><path d="M7 21v-8l2-3 2 2 2-4 2 3 2-1v11z"/><path d="M4 21h16"/></g>',
    "lane": f'<g {S}><path d="M5 21 8 3M12 21V3M19 21 16 3"/></g>',
    "warning": f'<g {S}><path d="M12 3.5 21.5 20h-19z"/><path d="M12 9.5v5"/><circle cx="12" cy="17.2" r=".6" fill="#FFFFFF"/></g>',
    "check": f'<path {S} d="m5 12.5 4.5 4.5L19 7.5"/>',
    "sound": f'<g {S}><path d="M4 9.5h3.5L12 5v14l-4.5-4.5H4z"/><path d="M15.5 9a4 4 0 0 1 0 6M18 6.5a7.5 7.5 0 0 1 0 11"/></g>',
    "star": f'<polygon {S} points="12,3.3 14.35,9.56 21.04,9.86 15.8,14.04 17.58,20.49 12,16.8 6.42,20.49 8.2,14.04 2.96,9.86 9.65,9.56"/>',
    "star_filled": f'<polygon {F} stroke="#FFFFFF" stroke-width="1.8" stroke-linejoin="round" points="12,3.3 14.35,9.56 21.04,9.86 15.8,14.04 17.58,20.49 12,16.8 6.42,20.49 8.2,14.04 2.96,9.86 9.65,9.56"/>',
    "trash": f'<g {S}><path d="M4 6.5h16M9.5 6.5V4h5v2.5"/><path d="M6 6.5l1 14h10l1-14"/><path d="M10 10.5v6.5M14 10.5v6.5"/></g>',
}
for name, body in icons.items():
    write(os.path.join(UI, "icons", f"{name}.svg"), f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="96" height="96">{body}</svg>\n')
